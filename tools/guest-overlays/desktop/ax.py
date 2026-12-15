# SPDX-License-Identifier: GPL-3.0-or-later
"""HIServices accessibility requests scoped to one explicitly shared Linux app."""

import math
import os
import struct
import time

import gi

gi.require_version("Atspi", "2.0")
gi.require_version("Gtk", "3.0")
from gi.repository import Atspi, GLib, Gtk

REQUEST = struct.Struct("<cc2xiQ64s")
HEADER = struct.Struct("<iIiI")
EMPTY, TEXT, BOOLEAN, NODE, NODES, NAMES, POINT, SIZE = range(8)
INVALID, CANNOT, ATTRIBUTE, ACTION, DENIED, NO_VALUE = (
    -25202,
    -25204,
    -25205,
    -25206,
    -25211,
    -25212,
)
WINDOWS = (Atspi.Role.FRAME, Atspi.Role.DIALOG, Atspi.Role.WINDOW)
ROLES = {
    Atspi.Role.APPLICATION: "AXApplication",
    **dict.fromkeys(WINDOWS, "AXWindow"),
    Atspi.Role.BUTTON: "AXButton",
    Atspi.Role.LABEL: "AXStaticText",
    Atspi.Role.STATIC: "AXStaticText",
    Atspi.Role.PANEL: "AXGroup",
    Atspi.Role.FILLER: "AXGroup",
    Atspi.Role.SECTION: "AXGroup",
}
MAX_NODES = 4096


def reply(error=0, kind=EMPTY, pid=0, count=0, data=b""):
    if len(data) > 65535 - HEADER.size or count > MAX_NODES:
        return HEADER.pack(CANNOT, 0, 0, 0)
    return HEADER.pack(error, kind, pid, count) + data


def text(value):
    return reply(kind=TEXT, data=value.encode()) if value else reply(NO_VALUE)


def names(items):
    return reply(
        kind=NAMES, count=len(items), data=b"".join(s.encode() + b"\0" for s in items)
    )


def children(obj):
    count = obj.get_child_count()
    if not 0 <= count <= MAX_NODES:
        raise ValueError("Oversized or unavailable child list")
    for i in range(count):
        item = obj.get_child_at_index(i)
        if item is not None:
            yield item


def state(obj, flag):
    return obj.get_state_set().contains(flag)


def enabled(obj):
    return state(obj, Atspi.StateType.ENABLED) and state(obj, Atspi.StateType.SENSITIVE)


def press_index(obj):
    if obj.get_role() == Atspi.Role.BUTTON and obj.is_action():
        for i in range(min(obj.get_n_actions(), 32)):
            if obj.get_action_name(i) in ("click", "press"):
                return i
    return None


class Bridge:
    def __init__(self):
        self.dialog = self.choice = self.root = None
        self.prompted = False
        self.candidates = []
        self.pid = 0
        self.ids = {}
        self.objects = {}

    def close(self):
        self.root = None
        self.pid = 0
        self.ids.clear()
        self.objects.clear()
        self.candidates.clear()
        if self.dialog:
            self.dialog.destroy()
        self.dialog = self.choice = None

    def current(self):
        if not self.root:
            return False
        try:
            if (
                self.root.get_process_id() == self.pid
                and not state(self.root, Atspi.StateType.DEFUNCT)
                and self.root in children(Atspi.get_desktop(0))
            ):
                return True
        except (GLib.Error, ValueError, TypeError):
            pass
        self.close()
        return False

    def prompt(self):
        if self.prompted:
            return
        self.prompted = True
        if not Gtk.init_check()[0]:
            return
        Atspi.init()
        Atspi.set_timeout(600, 1500)
        self.dialog = Gtk.Dialog(title="Darling accessibility")
        self.dialog.add_button("Cancel", Gtk.ResponseType.CANCEL)
        self.dialog.add_button("Share app", Gtk.ResponseType.ACCEPT)
        self.dialog.set_default_response(Gtk.ResponseType.CANCEL)
        self.dialog.set_response_sensitive(Gtk.ResponseType.ACCEPT, False)
        body = self.dialog.get_content_area()
        body.set_border_width(18)
        body.set_spacing(12)
        body.add(
            Gtk.Label(
                label="Allow the connected Mac app to read labels and press buttons\n"
                "in all windows of one Linux application?"
            )
        )
        self.choice = Gtk.ComboBoxText()
        body.add(self.choice)
        self.choice.connect(
            "changed",
            lambda box: self.dialog.set_response_sensitive(
                Gtk.ResponseType.ACCEPT, box.get_active() >= 0
            ),
        )
        self.dialog.connect("response", self.respond)
        self.dialog.show_all()
        for app in children(Atspi.get_desktop(0)):
            try:
                pid = app.get_process_id()
                if (
                    pid <= 0
                    or pid == os.getpid()
                    or app.get_role() != Atspi.Role.APPLICATION
                ):
                    continue
                name = " ".join((app.get_name() or "Application").split())[:80]
                label = f"{name} (PID {pid})"
                self.candidates.append((pid, app, label))
                self.choice.append_text(label)
            except GLib.Error:
                continue
        if not self.candidates:
            self.choice.append_text("No accessible applications found")
            self.choice.set_sensitive(False)

    def respond(self, dialog, response):
        index = self.choice.get_active()
        if response != Gtk.ResponseType.ACCEPT or not 0 <= index < len(self.candidates):
            self.close()
            return
        pid, app, label = self.candidates[index]
        self.close()
        self.pid, self.root = pid, app
        if not self.current():
            return
        self.dialog = Gtk.Dialog(title="Darling accessibility")
        self.dialog.add_button("Stop sharing", Gtk.ResponseType.CLOSE)
        self.dialog.set_default_response(Gtk.ResponseType.CLOSE)
        body = self.dialog.get_content_area()
        body.set_border_width(18)
        body.add(Gtk.Label(label=f"Sharing labels and button actions for\n{label}"))
        self.dialog.connect("response", lambda *_: self.close())
        self.dialog.show_all()

    def allowed(self, obj):
        return obj is not None and (
            obj == self.root
            or (
                obj.get_application() == self.root
                and obj.get_role() in ROLES
                and not state(obj, Atspi.StateType.DEFUNCT)
            )
        )

    def handle(self, obj):
        if obj == self.root:
            return 0
        if obj not in self.ids:
            if len(self.ids) >= MAX_NODES:
                raise ValueError("Too many references")
            key = len(self.ids) + 1
            self.ids[obj] = key
            self.objects[key] = obj
        return self.ids[obj]

    def references(self, items, single=False):
        keys = [self.handle(obj) for obj in items if self.allowed(obj)]
        if single and not keys:
            return reply(NO_VALUE)
        return reply(
            kind=NODE if single else NODES,
            pid=self.pid,
            count=len(keys),
            data=struct.pack(f"<{len(keys)}Q", *keys),
        )

    def windows(self):
        return [
            w
            for w in children(self.root)
            if self.allowed(w) and w.get_role() in WINDOWS
        ]

    def active_window(self):
        return next(
            (w for w in self.windows() if state(w, Atspi.StateType.ACTIVE)), None
        )

    def focused_element(self):
        window = self.active_window()
        if window is None:
            return reply(NO_VALUE)
        deadline = time.monotonic() + 1
        pending = [window]
        seen = set()
        while pending:
            if len(seen) >= MAX_NODES or time.monotonic() > deadline:
                return reply(CANNOT)
            obj = pending.pop()
            if obj in seen or not self.allowed(obj):
                continue
            seen.add(obj)
            if state(obj, Atspi.StateType.FOCUSED):
                return self.references([obj], single=True)
            pending.extend(children(obj))
            if len(pending) > MAX_NODES:
                return reply(CANNOT)
        return reply(NO_VALUE)

    def hit(self, start, raw):
        x, y = (math.floor(v) for v in struct.unpack_from("<ff", raw))
        if min(x, y) < -(2**31) or max(x, y) >= 2**31:
            return reply(NO_VALUE)
        screen = Atspi.CoordType.SCREEN
        targets = self.windows() if start == self.root else [start]
        # Never query the desktop or a window outside the selected process.
        for obj in sorted(targets, key=lambda w: not state(w, Atspi.StateType.ACTIVE)):
            if not obj.is_component() or not state(obj, Atspi.StateType.SHOWING):
                continue
            if not obj.contains(x, y, screen):
                continue
            for _ in range(64):
                child = obj.get_accessible_at_point(x, y, screen)
                if child is None or child == obj:
                    return self.references([obj], single=True)
                if not self.allowed(child) or not child.is_component():
                    return reply(NO_VALUE)
                obj = child
            return reply(CANNOT)
        return reply(NO_VALUE)

    def attributes(self, obj):
        result = ["AXRole", "AXTitle", "AXChildren", "AXEnabled", "AXFocused"]
        if obj == self.root:
            result.extend(
                ["AXWindows", "AXFocusedWindow", "AXFocusedUIElement", "AXFrontmost"]
            )
        else:
            result.append("AXParent")
            if obj.is_component():
                result.extend(["AXPosition", "AXSize"])
        return result

    def read(self, obj, key):
        if key not in self.attributes(obj):
            return reply(ATTRIBUTE)
        if key == "AXRole":
            return text(ROLES[obj.get_role()])
        if key == "AXTitle":
            return text(obj.get_name())
        if key == "AXChildren":
            return self.references(children(obj))
        if key == "AXParent":
            return self.references([obj.get_parent()], single=True)
        if key == "AXWindows":
            return self.references(self.windows())
        if key == "AXFocusedWindow":
            return self.references([self.active_window()], single=True)
        if key == "AXFocusedUIElement":
            return self.focused_element()
        if key == "AXFrontmost":
            return reply(kind=BOOLEAN, count=self.active_window() is not None)
        if key == "AXEnabled":
            return reply(kind=BOOLEAN, count=enabled(obj))
        if key == "AXFocused":
            return reply(kind=BOOLEAN, count=state(obj, Atspi.StateType.FOCUSED))
        bounds = obj.get_extents(Atspi.CoordType.SCREEN)
        if not bounds or min(bounds.width, bounds.height) < 0:
            return reply(NO_VALUE)
        if key == "AXPosition":
            if min(bounds.x, bounds.y) <= -2147483648:
                return reply(NO_VALUE)
            return reply(kind=POINT, data=struct.pack("<dd", bounds.x, bounds.y))
        return reply(kind=SIZE, data=struct.pack("<dd", bounds.width, bounds.height))

    def dispatch(self, packet):
        try:
            op, verb, pid, key, raw = REQUEST.unpack(packet)
            if op != b"A":
                return reply(CANNOT)
            name = "" if verb == b"H" else raw.partition(b"\0")[0].decode("ascii")
            if not self.current():
                if verb == b"P":
                    self.prompt()
                return reply(DENIED)
            if verb in (b"P", b"T"):
                return reply()
            if verb == b"H" and not key and pid in (0, self.pid):
                return self.hit(self.root, raw)
            if pid == 0 and not key:
                if verb == b"N":
                    return names(
                        ["AXRole", "AXFocusedApplication", "AXFocusedUIElement"]
                    )
                if verb == b"G" and name == "AXRole":
                    return text("AXSystemWide")
                if verb == b"G" and name == "AXFocusedUIElement":
                    return self.focused_element()
                if verb == b"G" and name == "AXFocusedApplication":
                    return self.references(
                        [self.root if self.active_window() else None], single=True
                    )
                return reply(ATTRIBUTE if verb == b"G" else ACTION)
            obj = self.root if not key else self.objects.get(key)
            if pid != self.pid or not self.allowed(obj):
                return reply(INVALID)
            if verb == b"H":
                return self.hit(obj, raw)
            if verb == b"N":
                return names(self.attributes(obj))
            if verb == b"G":
                return self.read(obj, name)
            index = press_index(obj)
            if verb == b"L":
                return names(["AXPress"] if index is not None else [])
            if index is None or name != "AXPress":
                return reply(ACTION)
            if verb == b"D":
                return text(
                    obj.get_action_description(index) or obj.get_action_name(index)
                )
            if verb == b"A":
                if not enabled(obj) or not state(obj, Atspi.StateType.SHOWING):
                    return reply(CANNOT)
                return reply(0 if obj.do_action(index) else CANNOT)
            return reply(ACTION)
        except (
            GLib.Error,
            KeyError,
            TypeError,
            ValueError,
            OverflowError,
            struct.error,
        ):
            return reply(CANNOT)
