# SPDX-License-Identifier: GPL-3.0-or-later
"""Synthetic nested AX checks. No system desktop, user bus or real inputs."""

import json
import os
import socket
import struct
import sys
import tempfile
import unittest
from pathlib import Path
from unittest.mock import patch

import desktop
import nested_ax


def window(key, pid=111, app="Editor", focused=False):
    return {
        "type": "floating_con",
        "id": key,
        "pid": pid,
        "app_id": app,
        "focused": focused,
        "name": f"Document {key}",
        "rect": {"x": -11, "y": 50, "width": 240, "height": 160},
        "deco_rect": {"height": 27},
    }


class NestedAX(unittest.TestCase):
    def setUp(self):
        base = Path(self.enterContext(tempfile.TemporaryDirectory()))
        allowed = base / "mcd-test"
        allowed.mkdir(mode=0o700)
        self.ready = allowed / "ready"
        self.ipc = base / f"sway-ipc.{os.getuid()}.{os.getpid()}.sock"
        self.display = base / "wayland-7"
        for path in (self.ipc, self.display):
            self.enterContext(socket.socket(socket.AF_UNIX)).bind(str(path))
        self.ready.write_text(f"{self.display.name}\n{self.ipc}\n")
        (base / "desktop-bin").mkdir()
        (base / "desktop-bin" / "sway").symlink_to(sys.executable)
        self.enterContext(
            patch.dict(
                os.environ,
                {
                    "HOME": str(base),
                    "GDK_BACKEND": "wayland",
                    "XDG_RUNTIME_DIR": str(base),
                    "MACNCHEEZ_ROOT": str(base),
                    "MC_SESSION": str(allowed),
                    "WAYLAND_DISPLAY": self.display.name,
                    "SWAYSOCK": str(self.ipc),
                },
                clear=True,
            )
        )
        self.peer = self.enterContext(
            patch.object(
                nested_ax, "peer", return_value=(os.getpid(), os.getuid(), os.getgid())
            )
        )
        self.local = True
        self.bridge = nested_ax.Bridge(lambda: self.local)
        self.a = self.bridge.ax
        self.gtk = self.enterContext(patch.object(self.a, "Gtk"))
        self.gtk.init_check.return_value = (True, [])
        self.gtk.ComboBoxText.return_value.get_active.return_value = -1
        self.addCleanup(self.bridge.close)
        self.views = [
            window(4, focused=True),
            window(5),
            window(6, pid=222),
            window(7, app="Different"),
            window(8, pid=os.getpid()),
            window("9; exit"),
            window(10, pid=-1),
            window(11, app=""),
        ]
        self.tree = {
            "nodes": [
                {"floating_nodes": self.views},
                {"type": "workspace", "name": "__i3_scratch", "nodes": [window(12)]},
            ]
        }
        self.commands = []

        def ipc(command, **kwargs):
            self.assertEqual(
                command[:4], [base / "desktop-bin/swaymsg", "-s", self.ipc, "-r"]
            )
            if command[4:] == ["-t", "get_tree"]:
                return json.dumps(self.tree).encode()
            self.commands.append(command[4:])
            return b'[{"success": true}]'

        self.enterContext(patch.object(nested_ax.sp, "check_output", side_effect=ipc))

    def request(self, verb, pid=0, key=0, name=""):
        return self.bridge.dispatch(
            self.a.REQUEST.pack(b"A", verb.encode(), pid, key, name.encode())
        )

    def choose(self):
        self.assertEqual(self.request("P"), self.a.reply(self.a.DENIED))
        self.assertEqual(
            self.bridge.candidates,
            [(111, "Editor", 4), (222, "Editor", 6), (111, "Different", 7)],
        )
        self.assertEqual(self.request("T"), self.a.reply(self.a.DENIED))
        self.bridge.choice.get_active.return_value = 0

    def share(self):
        self.choose()
        self.bridge.respond(self.bridge.dialog, self.gtk.ResponseType.ACCEPT)
        self.assertEqual(self.request("T"), self.a.reply())

    def test_denial_and_explicit_choice(self):
        denied = self.a.reply(self.a.DENIED)
        self.assertEqual(self.request("T"), denied)
        self.assertEqual(self.request("G", 111, 4, "AXTitle"), denied)
        self.assertIsNone(self.bridge.dialog)
        self.assertEqual(self.request("P"), denied)
        self.bridge.respond(self.bridge.dialog, self.gtk.ResponseType.ACCEPT)
        self.assertEqual(self.request("P"), denied)
        self.assertIsNone(self.bridge.dialog)
        self.assertFalse(self.commands)

    def test_changed_while_choosing(self):
        self.choose()
        self.views[0] = window(4, 333)
        self.bridge.respond(self.bridge.dialog, self.gtk.ResponseType.ACCEPT)
        self.assertIsNone(self.bridge.dialog)
        self.assertEqual(self.request("T"), self.a.reply(self.a.DENIED))

    def test_selected_attributes_only(self):
        self.share()
        a = self.a

        def node(key):
            return a.reply(kind=a.NODE, pid=111, count=1, data=struct.pack("<Q", key))

        self.assertEqual(self.request("G", name="AXFocusedApplication"), node(0))
        self.assertEqual(self.request("G", 111, 0, "AXFocusedWindow"), node(4))
        self.assertEqual(self.request("G", 111, 4, "AXParent"), node(0))
        self.assertEqual(self.request("G", 111, 4, "AXTitle"), a.text("Document 4"))
        self.assertEqual(
            self.request("G", 111, 4, "AXPosition"),
            a.reply(kind=a.POINT, data=struct.pack("<dd", -11, 23)),
        )
        self.assertEqual(
            self.request("G", 111, 4, "AXSize"),
            a.reply(kind=a.SIZE, data=struct.pack("<dd", 240, 187)),
        )
        self.assertEqual(
            self.request("G", 111, 0, "AXWindows"),
            a.reply(kind=a.NODES, pid=111, count=2, data=struct.pack("<QQ", 4, 5)),
        )
        self.views[0]["focused"], self.views[2]["focused"] = False, True
        self.assertEqual(
            self.request("G", name="AXFocusedApplication"), a.reply(a.NO_VALUE)
        )
        self.assertEqual(
            self.request("G", 111, 0, "AXFrontmost"), a.reply(kind=a.BOOLEAN)
        )
        self.assertEqual(self.request("G", 111, 4, "AXValue"), a.reply(a.ATTRIBUTE))

    def test_only_raise_current_windows_of_selected_app(self):
        self.share()
        a = self.a
        for pid, key in [(0, 4), (222, 6), (111, 6), (111, 7), (111, 12), (111, 999)]:
            self.assertEqual(self.request("G", pid, key, "AXTitle"), a.reply(a.INVALID))
            self.assertEqual(self.request("A", pid, key, "AXRaise"), a.reply(a.INVALID))
        self.assertEqual(self.request("L", 111, 5), a.names(["AXRaise"]))
        self.assertEqual(self.request("A", 111, 5, "AXPress"), a.reply(a.ACTION))
        self.assertEqual(self.request("A", 111, 5, "AXRaise; exit"), a.reply(a.ACTION))
        self.assertEqual(self.request("H"), a.reply(a.CANNOT))
        self.assertEqual(self.request("A", 111, 5, "AXRaise"), a.reply())
        self.views.remove(window(5))
        self.assertEqual(self.request("A", 111, 5, "AXRaise"), a.reply(a.INVALID))
        self.assertEqual(self.commands, [["[con_id=5 pid=111] focus"]])

    def test_revoke_after_app_lost_even_if_pid_reused(self):
        self.share()
        self.views[:] = [window(101)]
        self.bridge.check_session()
        self.assertIsNone(self.bridge.dialog)
        self.assertEqual(
            self.request("A", 111, 101, "AXRaise"), self.a.reply(self.a.DENIED)
        )
        self.assertFalse(self.commands)

    def test_lock_revokes(self):
        self.share()
        self.local = False
        self.bridge.check_session()
        self.local = True
        self.assertEqual(self.request("P"), self.a.reply(self.a.DENIED))
        self.assertIsNone(self.bridge.dialog)

    def test_stop_cannot_be_undone_by_guest(self):
        self.share()
        self.bridge.respond(self.bridge.dialog, self.gtk.ResponseType.CANCEL)
        self.assertIsNone(self.bridge.dialog)
        self.assertEqual(self.request("P"), self.a.reply(self.a.DENIED))
        self.assertEqual(
            self.request("G", 111, 4, "AXTitle"), self.a.reply(self.a.DENIED)
        )
        self.assertEqual(
            self.request("A", 111, 4, "AXRaise"), self.a.reply(self.a.DENIED)
        )
        self.assertFalse(self.commands)
        self.gtk.Dialog.assert_called_once()

    def test_invalid_requests_never_prompt(self):
        self.assertEqual(self.bridge.dispatch(b"A"), self.a.reply(self.a.CANNOT))
        self.assertEqual(self.request("P", pid=111), self.a.reply(self.a.INVALID))
        self.assertEqual(self.request("P", key=4), self.a.reply(self.a.INVALID))
        self.assertEqual(
            self.request("P", name="AXRaise"), self.a.reply(self.a.INVALID)
        )
        self.gtk.Dialog.assert_not_called()

    def test_context_mismatch_never_retargets(self):
        self.share()
        self.ipc.rename(self.ipc.with_suffix(".old"))
        self.enterContext(socket.socket(socket.AF_UNIX)).bind(str(self.ipc))
        self.assertEqual(
            self.request("A", 111, 5, "AXRaise"), self.a.reply(self.a.DENIED)
        )
        self.assertIsNone(self.bridge.dialog)
        self.assertFalse(self.commands)

    def test_reject_unsafe_session_before_gtk(self):
        for key in (
            "WAYLAND_SOCKET",
            "DISPLAY",
            "SWAYSOCK",
            "GDK_BACKEND",
            "WAYLAND_DISPLAY",
        ):
            with (
                self.subTest(key=key),
                patch.dict(os.environ, {key: "host"}),
                self.assertRaises(ValueError),
            ):
                nested_ax.Bridge(lambda: True)
        self.peer.side_effect = [(os.getpid(), os.getuid(), 1), (42, os.getuid(), 1)]
        with self.assertRaises(ValueError):
            nested_ax.Bridge(lambda: True)
        self.ready.write_text(f"wayland-0\n{self.ipc}\n")
        with self.assertRaises(ValueError):
            nested_ax.scope()
        self.ready.write_text(f"{self.display.name}\n{self.ipc}\n")
        self.ready.parent.chmod(0o755)
        with self.assertRaises(ValueError):
            nested_ax.scope()

    def test_nested_helper_denies_locked_session_and_host_portal(self):
        client, server = socket.socketpair(type=socket.SOCK_SEQPACKET)
        with (
            client,
            server,
            patch.object(desktop, "Permission") as portal,
            patch.object(desktop, "local_session", return_value=False),
        ):
            client.sendall(self.a.REQUEST.pack(b"A", b"P", 0, 0, b""))
            client.sendall(b"P")
            client.sendall(b"R")
            client.shutdown(socket.SHUT_WR)
            desktop.serve(server, nested=True)
            self.assertEqual(client.recv(81), self.a.reply(self.a.DENIED))
            for _ in range(2):
                self.assertEqual(
                    desktop.REPLY.unpack(client.recv(desktop.REPLY.size))[1], 0
                )
            portal.assert_not_called()
            self.gtk.Dialog.assert_not_called()


if __name__ == "__main__":
    unittest.main()
