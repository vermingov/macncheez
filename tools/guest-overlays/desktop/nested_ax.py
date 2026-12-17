# SPDX-License-Identifier: GPL-3.0-or-later
"""Window metadata and focus for one user-selected app on MacnCheez Desktop."""

import json
import os
import socket
import stat
import struct
import subprocess as sp
from pathlib import Path


def scope():
    """Pin the private session and both sockets. Never guess a display or IPC path."""
    runtime = Path(os.getenv("XDG_RUNTIME_DIR", ""))
    directory = Path(os.getenv("MC_SESSION", ""))
    display = os.getenv("WAYLAND_DISPLAY", "")
    ipc = Path(os.getenv("SWAYSOCK", ""))
    ready = directory / "ready"
    if (
        not runtime.is_absolute()
        or directory.parent != runtime
        or not directory.name.startswith("mcd-")
        or not display.startswith("wayland-")
        or Path(display).name != display
        or ipc.parent != runtime
        or os.getenv("GDK_BACKEND") != "wayland"
        or "WAYLAND_SOCKET" in os.environ
        or os.getenv("DISPLAY")
    ):
        raise ValueError("Invalid nested display")
    identity = []
    for path, kind in (
        (directory, stat.S_ISDIR),
        (ready, stat.S_ISREG),
        (runtime / display, stat.S_ISSOCK),
        (ipc, stat.S_ISSOCK),
    ):
        info = path.lstat()
        if info.st_uid != os.getuid() or not kind(info.st_mode):
            raise ValueError("Invalid session endpoint")
        if path == directory and info.st_mode & 0o077:
            raise ValueError("Session directory must be private")
        identity.append((path, info.st_dev, info.st_ino))
    if ready.read_text().splitlines() != [display, str(ipc)]:
        raise ValueError("Nested display changed")
    return identity


def peer(path):
    with socket.socket(socket.AF_UNIX) as sock:
        sock.settimeout(1)
        sock.connect(str(path))
        credentials = sock.getsockopt(socket.SOL_SOCKET, socket.SO_PEERCRED, 12)
        return struct.unpack("iII", credentials)


def windows(node):
    if node.get("name") == "__i3_scratch" and node.get("type") == "workspace":
        return
    pid, app, key = node.get("pid"), node.get("app_id"), node.get("id")
    if (
        node.get("type") in ("con", "floating_con")
        and type(pid) is int
        and 0 < pid < 2**31
        and pid != os.getpid()
        and isinstance(app, str)
        and app.strip()
        and type(key) is int
        and 0 < key < 2**32
    ):
        yield node
    for child in node.get("nodes", []) + node.get("floating_nodes", []):
        yield from windows(child)


ERRORS = (
    OSError,
    sp.SubprocessError,
    KeyError,
    TypeError,
    ValueError,
    OverflowError,
    AttributeError,
    struct.error,
)


class Bridge:
    def __init__(self, session_ok):
        self.session_ok = session_ok
        self.scope = scope()
        display, self.ipc = (item[0] for item in self.scope[-2:])
        binaries = Path(os.getenv("MACNCHEEZ_ROOT", "")) / "desktop-bin"
        self.swaymsg = binaries / "swaymsg"
        pid, uid, _ = peer(self.ipc)
        if (
            not binaries.is_absolute()
            or uid != os.getuid()
            or self.ipc.name != f"sway-ipc.{uid}.{pid}.sock"
            or not Path(f"/proc/{pid}/exe").samefile(binaries / "sway")
            or peer(display)[:2] != (pid, uid)
            or self.scope != scope()
        ):
            raise ValueError("Not a MacnCheez compositor")
        # ax imports Gtk, which may initialize the display on import.
        import ax

        self.ax = ax
        self.prompted = False
        self.dialog = self.choice = None
        self.close()

    def close(self):
        self.pid = 0
        self.app = None
        self.ids = set()
        self.candidates = []
        if self.dialog:
            self.dialog.destroy()
        self.dialog = self.choice = self.message = None

    def request(self, *args):
        if self.scope != scope():
            raise ValueError("Session ended")
        data = sp.check_output(
            [self.swaymsg, "-s", self.ipc, "-r", *args],
            stdin=sp.DEVNULL,
            stderr=sp.DEVNULL,
            timeout=1,
        )
        return json.loads(data)

    def current(self):
        if not self.pid:
            return {}
        try:
            views = {
                w["id"]: w
                for w in windows(self.request("-t", "get_tree"))
                if (w["pid"], w["app_id"]) == (self.pid, self.app)
            }
            # Require continuity even if Linux recycles a PID between checks.
            if self.ids.intersection(views):
                self.ids = set(views)
                return views
        except ERRORS:
            pass
        self.close()
        return {}

    def check_session(self):
        try:
            if self.session_ok() and self.scope == scope():
                self.current()
                return
        except ERRORS:
            pass
        self.close()

    def prompt(self):
        if self.prompted:
            return
        self.prompted = True
        Gtk = self.ax.Gtk
        if not Gtk.init_check()[0]:
            return
        tree = self.request("-t", "get_tree")
        dialog = self.dialog = Gtk.Dialog(title="MacnCheez Desktop accessibility")
        dialog.add_button("Cancel", Gtk.ResponseType.CANCEL)
        dialog.add_button("Share app", Gtk.ResponseType.ACCEPT)
        dialog.set_default_response(Gtk.ResponseType.CANCEL)
        dialog.set_response_sensitive(Gtk.ResponseType.ACCEPT, False)
        body = dialog.get_content_area()
        body.set_border_width(18)
        body.set_spacing(12)
        self.message = Gtk.Label(
            label="Allow the connected Mac app to read window titles, positions,\n"
            "sizes and focus, and bring windows forward for one app?"
        )
        body.add(self.message)
        self.choice = Gtk.ComboBoxText()
        body.add(self.choice)
        seen = set()
        for w in windows(tree):
            app = (w["pid"], w["app_id"])
            if app in seen:
                continue
            seen.add(app)
            self.candidates.append((*app, w["id"]))
            label = " ".join(w["app_id"].split())[:48]
            title = " ".join((w.get("name") or "").split())[:64]
            self.choice.append_text(f"{label} (PID {w['pid']}) — {title}")
        if not self.candidates:
            body.add(Gtk.Label(label="No application windows available"))
            self.choice.set_sensitive(False)
        self.choice.connect(
            "changed",
            lambda box: dialog.set_response_sensitive(
                Gtk.ResponseType.ACCEPT, box.get_active() >= 0
            ),
        )
        dialog.connect("response", self.respond)
        dialog.show_all()

    def respond(self, dialog, response):
        Gtk = self.ax.Gtk
        if self.pid or response != Gtk.ResponseType.ACCEPT:
            self.close()
            return
        index = self.choice.get_active()
        if not 0 <= index < len(self.candidates) or not self.session_ok():
            self.close()
            return
        pid, app, key = self.candidates[index]
        self.pid, self.app, self.ids = pid, app, {key}
        if not self.current():
            return
        # Mapping a second dialog can steal focus after the guest's first AXRaise.
        self.choice.destroy()
        self.choice = None
        self.candidates.clear()
        label = " ".join(app.split())[:48]
        self.message.set_text(
            f"Sharing window details and focus for\n{label} (PID {pid})"
        )
        dialog.get_widget_for_response(Gtk.ResponseType.ACCEPT).hide()
        dialog.get_widget_for_response(Gtk.ResponseType.CANCEL).set_label(
            "Stop sharing"
        )
        dialog.resize(1, 1)

    def dispatch(self, packet):
        a = self.ax
        try:
            op, verb, pid, key, raw = a.REQUEST.unpack(packet)
            if op != b"A" or verb == b"H":
                return a.reply(a.CANNOT)
            name = raw.partition(b"\0")[0].decode("ascii")
            if verb in (b"P", b"T") and (pid or key or name):
                return a.reply(a.INVALID)
            if not self.pid:
                if verb == b"P":
                    self.prompt()
                return a.reply(a.DENIED)
            views = self.current()
            if not views:
                return a.reply(a.DENIED)
            if verb in (b"P", b"T"):
                return a.reply()
            if (pid, key) != (0, 0) and (pid != self.pid or (key and key not in views)):
                return a.reply(a.INVALID)
            if verb in (b"G", b"N"):
                return self.attributes(pid, key, views, name if verb == b"G" else None)
            if verb == b"L":
                return a.names(["AXRaise"] if key else [])
            if key and name == "AXRaise":
                if verb == b"D":
                    return a.text("Bring window to front")
                if verb == b"A":
                    result = self.request(f"[con_id={key} pid={pid}] focus")
                    if len(result) == 1 and result[0].get("success") is True:
                        return a.reply()
                    return a.reply(a.CANNOT)
            return a.reply(a.ACTION)
        except ERRORS:
            self.close()
            return a.reply(a.CANNOT)

    def attributes(self, pid, key, views, name):
        a = self.ax
        focused = next((k for k, w in views.items() if w.get("focused")), None)

        def ref(k):
            if k is None:
                return a.reply(a.NO_VALUE)
            return a.reply(
                kind=a.NODE, pid=self.pid, count=1, data=struct.pack("<Q", k)
            )

        if not pid:
            attrs = {
                "AXRole": a.text("AXSystemWide"),
                "AXFocusedApplication": ref(0 if focused else None),
                "AXFocusedUIElement": ref(focused),
            }
        elif not key:
            items = a.reply(
                kind=a.NODES,
                pid=pid,
                count=len(views),
                data=struct.pack(f"<{len(views)}Q", *views),
            )
            attrs = {
                "AXRole": a.text("AXApplication"),
                "AXTitle": a.text(self.app),
                "AXChildren": items,
                "AXWindows": items,
                "AXFocusedWindow": ref(focused),
                "AXFocusedUIElement": ref(focused),
                "AXFrontmost": a.reply(kind=a.BOOLEAN, count=focused is not None),
            }
        else:
            window = views[key]
            rect = window["rect"]
            bar = window["deco_rect"]["height"]
            attrs = {
                "AXRole": a.text("AXWindow"),
                "AXTitle": a.text(window.get("name")),
                "AXParent": ref(0),
                "AXFocused": a.reply(kind=a.BOOLEAN, count=key == focused),
                "AXPosition": a.reply(
                    kind=a.POINT, data=struct.pack("<dd", rect["x"], rect["y"] - bar)
                ),
                "AXSize": a.reply(
                    kind=a.SIZE,
                    data=struct.pack("<dd", rect["width"], rect["height"] + bar),
                ),
            }
        return a.names(attrs) if name is None else attrs.get(name, a.reply(a.ATTRIBUTE))
