# SPDX-License-Identifier: GPL-3.0-or-later
"""Run only on the private Xvfb and session bus provided by the test wrapper."""

import os
import select
import socket
import subprocess
import sys
import time
from pathlib import Path
from unittest.mock import patch

if (
    Path(__file__).resolve() != Path("/compat/desktop/test-ax.py")
    or Path.home() != Path("/home/guest")
    or os.getenv("USER") != "guest"
    or os.getenv("DISPLAY") != ":99"
    or Path("/run/dbus/system_bus_socket").exists()
):
    sys.exit("Requires private test sandbox")
sys.path.insert(0, "/compat/desktop")

import ax
import child
import desktop
from ax import Atspi, Bridge, GLib, Gtk


def fixture():
    window = Gtk.Window(title="Single application AX fixture")
    button = Gtk.Button(label="Activate")
    window.add(button)

    def pressed(widget):
        if widget.get_label() == "Activate":
            widget.set_label("Activated")
        else:
            print("revoke", flush=True)

    button.connect("clicked", pressed)
    window.show_all()
    window.present()
    button.grab_focus()

    # Xvfb has no window manager. Give this fixture focus once selected.
    def present(*_):
        if sys.stdin.readline() == "present\n":
            window.present()
            button.grab_focus()
        return False

    GLib.io_add_watch(sys.stdin, GLib.PRIORITY_DEFAULT, GLib.IO_IN, present)
    Gtk.main()


def check_diagnostic():
    client, server = socket.socketpair(type=socket.SOCK_SEQPACKET)
    with client, server:
        client.sendall(ax.REQUEST.pack(b"A", b"P", 0, 0, b""))
        client.sendall(b"R")
        client.shutdown(socket.SHUT_WR)
        desktop.serve(server, interactive=False)
        assert client.recv(81) == ax.reply(ax.DENIED)
        assert (
            not desktop.REPLY.unpack(client.recv(desktop.REPLY.size))[1]
            & desktop.GRANTED
        )


def check_lifetime():
    # Keep a verified socket open beyond the launch command. Use this test
    # process as the client so it can also verify cleanup after run returns.
    bundle = "/Volumes/SystemRoot/compat/TestAX.app"
    with socket.socket(socket.AF_UNIX, socket.SOCK_SEQPACKET) as peer:
        peer.settimeout(4)

        def launch(command, *, env, check):
            assert env["DARLING_WORKSPACE_BUNDLE"] == bundle
            peer.connect(
                env["DARLING_WORKSPACE_DESKTOP"].removeprefix("/Volumes/SystemRoot")
            )
            peer.sendall(b"P")
            assert len(peer.recv(1024)) == desktop.REPLY.size
            return subprocess.CompletedProcess(command, 0)

        with patch.object(child.subprocess, "run", launch):
            assert child.run(sys.executable, bundle, ["test-launch"]) == 0
        assert peer.recv(1) == b""
    print("Expect two unconfirmed connections for commands without a child")
    assert child.run(sys.executable, bundle, ["/usr/bin/true"]) == 7
    assert child.run(sys.executable, bundle, ["/usr/bin/false"]) == 1


def check_nested_lifetime():
    # The parent can open the same tool repeatedly. Each process receives a
    # new connection, with no remembered permissions or input portal.
    bundle = "/Volumes/SystemRoot/compat/TestAX.app"
    endpoint = None

    def launch(command, *, env, check):
        nonlocal endpoint
        assert env["DARLING_WORKSPACE_BUNDLE"] == bundle
        endpoint = Path(
            env["DARLING_WORKSPACE_DESKTOP"].removeprefix("/Volumes/SystemRoot")
        )
        for _ in range(2):
            with socket.socket(socket.AF_UNIX, socket.SOCK_SEQPACKET) as peer:
                peer.settimeout(4)
                peer.connect(str(endpoint))
                for op in (b"L", b"P", b"R"):
                    peer.sendall(op)
                    assert desktop.REPLY.unpack(peer.recv(1024))[1] == 0
                peer.sendall(ax.REQUEST.pack(b"A", b"T", 0, 0, b""))
                assert peer.recv(81) == ax.reply(ax.DENIED)
        return subprocess.CompletedProcess(command, 0)

    with patch.object(child.subprocess, "run", launch):
        assert child.run(sys.executable, bundle, ["test-launch"], nested=True) == 0
    assert endpoint and not endpoint.exists()


def check_wrong_peer():
    with child.endpoint("/Volumes/SystemRoot/compat/TestAX.app") as (listener, _):
        path = listener.getsockname()
        with socket.socket(socket.AF_UNIX, socket.SOCK_SEQPACKET) as other:
            other.connect(path)
            try:
                with child.accept_child(
                    listener, "/compat/TestAX.app/Contents/MacOS/TestAX"
                ):
                    raise AssertionError("Unexpected peer accepted")
            except PermissionError:
                assert not Path(path).exists()


def test(app, workspace):
    Atspi.init()
    for _ in range(100):
        while GLib.MainContext.default().pending():
            GLib.MainContext.default().iteration(False)
        if any(
            o.get_process_id() == app.pid for o in ax.children(Atspi.get_desktop(0))
        ):
            break
        time.sleep(0.05)
    else:
        sys.exit("No fixture on private accessibility bus")
    bridge = Bridge()
    assert not bridge.current()
    # Only the sandbox has no logind. Exercise the real chooser and permission
    # callbacks for the child created above. Nothing in desktop.py auto-grants.
    desktop.local_session = lambda: True
    ax.Bridge = lambda: bridge
    selected = revoked = False

    def choose():
        nonlocal selected, revoked
        if bridge.choice and not selected:
            assert bridge.choice.get_active() == -1
            index = next(
                i
                for i, candidate in enumerate(bridge.candidates)
                if candidate[0] == app.pid
            )
            bridge.choice.set_active(index)
            bridge.dialog.response(Gtk.ResponseType.ACCEPT)
            selected = bridge.current() and bridge.pid == app.pid
            app.stdin.write(b"present\n")
            app.stdin.flush()
            print("Fixture selected", selected)
        if selected and select.select([app.stdout], [], [], 0)[0]:
            assert app.stdout.readline() == b"revoke\n"
            bridge.dialog.response(Gtk.ResponseType.CLOSE)
            revoked = not bridge.current() and not bridge.objects
            print("Fixture revoked", revoked)
            return False
        return True

    GLib.timeout_add(50, choose)
    if workspace:
        with (
            child.endpoint("/Volumes/SystemRoot/compat/TestAX.app") as (
                listener,
                options,
            ),
            subprocess.Popen(
                [
                    "/compat/darling",
                    "exec",
                    "/compat/test-ax",
                    "--workspace",
                    str(app.pid),
                ],
                env={**os.environ, **options},
            ) as guest,
            child.accept_child(
                listener, "/compat/TestAX.app/Contents/MacOS/TestAX"
            ) as channel,
        ):
            desktop.serve(channel)
            assert guest.wait(timeout=15) == 0
    else:
        direct(app)
    assert selected and revoked


def direct(app):
    client, server = socket.socketpair(type=socket.SOCK_SEQPACKET)
    with (
        client,
        server,
        subprocess.Popen(
            ["/compat/darling", "exec", "/compat/test-ax", str(app.pid)],
            stdin=client,
            env={**os.environ, "DARLING_DESKTOP_STDIN": "1"},
        ) as guest,
    ):
        client.close()
        desktop.serve(server)
        status = guest.wait(timeout=5)
        if status:
            sys.exit(status)


if __name__ == "__main__":
    if len(sys.argv) > 1:
        fixture()
    else:
        Path("/home/guest/.local/share").mkdir(parents=True)
        check_wrong_peer()
        check_diagnostic()
        check_lifetime()
        check_nested_lifetime()
        for workspace in (False, True):
            print("Testing workspace launch" if workspace else "Testing direct launch")
            with subprocess.Popen(
                [sys.executable, "-I", __file__, "fixture"],
                stdin=subprocess.PIPE,
                stdout=subprocess.PIPE,
            ) as app:
                try:
                    test(app, workspace)
                finally:
                    app.terminate()
                    subprocess.run(["/compat/stop"], check=True)
