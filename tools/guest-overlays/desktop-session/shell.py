# SPDX-License-Identifier: GPL-3.0-or-later
"""MacnCheez Desktop session shell. All IPC is scoped to the nested compositor."""

import json
import math
import os
import signal
import subprocess as sp
from datetime import datetime
from pathlib import Path
from threading import Thread

import gi

gi.require_version("Gtk", "3.0")
gi.require_version("Gdk", "3.0")
gi.require_version("GtkLayerShell", "0.1")
from gi.repository import Gdk, GLib, Gtk, Pango
from gi.repository import GtkLayerShell as Layer

import app_data
import desktop_proxy
import finder
import frame_theme
import notifications
import preferences
from apps import (
    CATALOG,
    DATA,
    FINDER,
    HOME,
    STORE,
    TERMINAL,
    TEXTEDIT,
    WEB,
    app_prefix,
    bundle_info,
    guest_installs,
    install_bundle,
    launch_options,
    open_in_browser,
    open_in_guest,
    quit_guest,
    registry,
)
from arrange import POSITIONS, Arrangement
from art import icon, wallpaper
from disk_image import install_image
from documents import stack
from overview import Overview
from spotlight import Search
from surface import Surface
from web_portal import LinkPortal

HERE = Path(__file__).resolve().parent
SESSION = Path(os.environ["MC_SESSION"])
SETTINGS = DATA / "settings.json"
Edge = Layer.Edge
BOTH = (Edge.LEFT, Edge.RIGHT)
DEFAULTS = {
    "wallpaper": "Glacier",
    "dark": False,
    "browser": WEB,
    "size": 44,
    "clock24": True,
    "desktop": True,
    "shortcuts": ["apps", FINDER],
    "dock": [
        FINDER,
        "apps",
        WEB,
        TEXTEDIT,
        "roblox",
        "deepseek",
        TERMINAL,
        "store",
        "settings",
    ],
    "positions": {},
    "icon_size": 56,
    "snap": False,
    "reveal": True,
    "panel_bg": False,
    "accent": "Blue",
    "accessibility": {},
    "controls": ["dark", "desktop", "snap", "panel_bg", "size", "icon_size"],
}


def style(widget, name):
    widget.get_style_context().add_class(name)
    return widget


def box(vertical=False, spacing=0, margin=0):
    return Gtk.Box(
        orientation=Gtk.Orientation.VERTICAL
        if vertical
        else Gtk.Orientation.HORIZONTAL,
        spacing=spacing,
        margin=margin,
    )


def add(parent, child, expand=False):
    parent.pack_start(child, expand, expand, 0)
    return child


def label(text, css=None):
    item = Gtk.Label(label=text, xalign=0)
    return style(item, css) if css else item


def button(content, action, css="flat", tip=None):
    widget = style(Gtk.Button(), css)
    widget.add(label(content) if isinstance(content, str) else content)
    widget.connect("clicked", lambda *_: action())
    if tip:
        widget.set_tooltip_text(tip)
    return widget


def image(key, source, size):
    return Gtk.Image.new_from_pixbuf(icon(key, source, size))


def hand(widget):
    def ready(button):
        button.get_event_window().set_cursor(
            Gdk.Cursor.new_from_name(button.get_display(), "pointer")
        )

    widget.connect("realize", ready)


class DockIcon(Gtk.DrawingArea):
    # Grow into the existing padding. Neither the hit boxes nor the compositor's
    # reserved work area should move underneath an approaching pointer.
    def __init__(self, key, source, size, trigger, row_icons):
        super().__init__()
        self.size = size
        self.pixbuf = icon(key, source, size + 12)
        self.set_size_request(size + 14, size + 12)
        self.level = self.target = self.lift = 0
        self.last = self.launch_time = None
        self.ticking = False
        self.connect("draw", self.paint)
        hand(trigger)
        index = len(row_icons)
        row_icons.append(self)
        trigger.add_events(Gdk.EventMask.POINTER_MOTION_MASK)
        for signal in ("enter-notify-event", "motion-notify-event"):
            trigger.connect(signal, self.hover, row_icons, index)
        for signal in ("leave-notify-event", "drag-begin"):
            trigger.connect(signal, self.hover, row_icons, None)

    def animate(self):
        if not self.ticking:
            self.ticking = True
            self.last = GLib.get_monotonic_time()
            self.add_tick_callback(self.step)

    @staticmethod
    def hover(trigger, event, icons, index):
        # Measure in tile widths. The same pointer location gives the same
        # profile on both sides of the boundary between two buttons.
        if index is not None:
            center = index + event.x / max(1, trigger.get_allocated_width()) - 0.5
        for position, item in enumerate(icons):
            target = 0
            if index is not None:
                distance = abs(position - center)
                phase = min(1, max(0, (distance - 0.35) / 1.3))
                target = (1 + math.cos(math.pi * phase)) / 2
            if item.target != target:
                item.target = target
                item.animate()
        return False

    def bounce(self):
        self.launch_time = GLib.get_monotonic_time()
        self.animate()

    def step(self, _, clock):
        now = clock.get_frame_time()
        elapsed = max(0, now - self.last)
        self.last = now
        if not self.get_settings().get_property("gtk-enable-animations"):
            self.level = self.lift = 0
            self.launch_time = None
            self.ticking = False
        else:
            self.level += (self.target - self.level) * (1 - math.exp(-elapsed / 40000))
            if abs(self.target - self.level) < 0.01:
                self.level = self.target
            if self.launch_time is not None:
                t = max(0, now - self.launch_time) / 400000
                self.lift = 4 * t * (1 - t) if t < 1 else 0
                if t >= 1:
                    self.launch_time = None
            self.ticking = self.launch_time is not None or self.level != self.target
        self.queue_draw()
        return self.ticking

    def paint(self, _, cr):
        scale = (self.size + self.level * 10 * (1 - self.lift)) / max(
            self.pixbuf.get_width(), self.pixbuf.get_height()
        )
        x = (self.get_allocated_width() - self.pixbuf.get_width() * scale) / 2
        y = self.get_allocated_height() - self.pixbuf.get_height() * scale
        cr.translate(round(x), round(y - 12 * self.lift))
        cr.scale(scale, scale)
        Gdk.cairo_set_source_pixbuf(cr, self.pixbuf, 0, 0)
        cr.paint()


def layer(name, level, anchors, reserve=True):
    window = style(Gtk.Window(), "shell")
    window.set_visual(window.get_screen().get_rgba_visual())
    Layer.init_for_window(window)
    Layer.set_namespace(window, "macncheez-" + name)
    Layer.set_layer(window, level)
    for edge in anchors:
        Layer.set_anchor(window, edge, True)
    if reserve:
        Layer.auto_exclusive_zone_enable(window)
    else:
        Layer.set_exclusive_zone(window, -1)
    return window


def ipc(command):
    sp.run(["swaymsg", "-q", command], timeout=2, check=False, stderr=sp.DEVNULL)


def windows(node, hidden=False):
    hidden = hidden or node.get("name") == "__i3_scratch"
    if node.get("app_id") is not None or node.get("shell"):
        yield dict(node, hidden=hidden)
    for child in node.get("nodes", []) + node.get("floating_nodes", []):
        yield from windows(child, hidden)


def background(job, done):
    def worker():
        try:
            result = job()
        except (
            OSError,
            ValueError,
            TypeError,
            RuntimeError,
            sp.SubprocessError,
        ) as exc:
            GLib.idle_add(done, None, str(exc))
        else:
            GLib.idle_add(done, result, None)

    Thread(target=worker, daemon=True).start()


class Desktop:
    def __init__(self):
        DATA.mkdir(parents=True, exist_ok=True)
        self.prefs = DEFAULTS.copy()
        try:
            prefs = json.loads(SETTINGS.read_text())
            for key, value in DEFAULTS.items():
                if type(prefs.get(key)) is type(value):
                    self.prefs[key] = prefs[key]
            self.prefs["icon_size"] = min(80, max(40, self.prefs["icon_size"]))
            self.prefs["size"] = min(72, max(36, self.prefs["size"]))
        except (OSError, ValueError, AttributeError):
            pass
        if not self.prefs["browser"]:
            self.prefs["browser"] = WEB
        self.theme = Gtk.Settings.get_default()
        self.theme.set_property("gtk-theme-name", "Adwaita")
        self.theme.set_property("gtk-icon-theme-name", "Papirus")
        self.theme.set_property("gtk-application-prefer-dark-theme", self.prefs["dark"])
        css = Gtk.CssProvider()
        css.load_from_path(str(HERE / "style.css"))
        Gtk.StyleContext.add_provider_for_screen(Gdk.Screen.get_default(), css, 800)
        preferences.apply_theme(self)
        ipc(frame_theme.command(self.prefs["dark"]))
        self.changing_appearance = False
        self.search = self.overview = None
        self.notifications = notifications.Center(self)
        self.running, self.internal, self.views, self.owners = {}, {}, {}, {}
        self.mapped, self.refreshers = set(), {}
        self.pending_links = {}
        self.busy, self.apps = set(), registry()
        self.frame_apps = {
            key
            for key, prefs in launch_options().items()
            if isinstance(prefs, dict) and prefs.get("desktop_frame") is True
        }
        self.install_snapshot = None
        self.scanning = False
        self.portal = LinkPortal(self)
        self.active = self.pending = self.wall_cache = None
        self.started = {}
        self.reopening = {}
        self.hidden = []
        self.arrangement = Arrangement()
        self.build_background()
        self.build_panel()
        self.dock = layer("dock", Layer.Layer.TOP, [Edge.BOTTOM])
        Layer.set_margin(self.dock, Edge.BOTTOM, 10)
        self.dock.connect("size-allocate", lambda *_: self.canvas.queue_draw())
        self.build_dock()
        self.update()
        Thread(target=self.watch, daemon=True).start()
        GLib.timeout_add_seconds(1, self.tick)
        GLib.unix_signal_add(GLib.PRIORITY_DEFAULT, signal.SIGUSR1, self.spotlight)
        GLib.unix_signal_add(
            GLib.PRIORITY_DEFAULT, signal.SIGUSR2, self.mission_control
        )
        GLib.unix_signal_add(GLib.PRIORITY_DEFAULT, signal.SIGTERM, self.stop)
        (SESSION / "pid").write_text(str(os.getpid()))

    def stop(self):
        for window in Gtk.Window.list_toplevels():
            if isinstance(window, Gtk.Dialog):
                window.response(Gtk.ResponseType.CANCEL)
        GLib.idle_add(Gtk.main_quit)
        return False

    def reload_apps(self):
        self.apps = registry()
        if getattr(self, "_settings_view", None):
            self._settings_view.refresh_apps()
        if FINDER in self.running:
            finder.publish(self.apps)
        self.build_dock()
        for refresh in list(self.refreshers.values()):
            refresh()
        if self.search is not None:
            self.search.refresh()
        self.canvas.queue_draw()

    def scan_installs(self):
        # Also sample once after Finder or the terminal exits. An installer may publish
        # its bundle and close the shell between two ticks.
        if self.scanning:
            return
        watching = TERMINAL in self.running or FINDER in self.running
        if not watching and self.install_snapshot is None:
            return
        self.scanning = True

        def finished(snapshot, error):
            self.scanning = False
            if error is None:
                changed = snapshot != self.install_snapshot
                self.install_snapshot = snapshot if watching else None
                if changed:
                    self.reload_apps()
            return False

        background(lambda: list(guest_installs()), finished)

    def write_prefs(self):
        temp = SETTINGS.with_suffix(".tmp." + str(os.getpid()))
        temp.write_text(json.dumps(self.prefs))
        temp.replace(SETTINGS)

    def sync_appearance(self):
        dark = self.prefs["dark"]
        ipc(frame_theme.command(dark))
        targets = [
            (key, self.running[key])
            for key in (FINDER, WEB, TERMINAL)
            if key in self.running
        ]
        if self.changing_appearance or not targets:
            return
        self.changing_appearance = True

        def done(_, error):
            self.changing_appearance = False
            if self.prefs["dark"] != dark:
                self.sync_appearance()
            elif error:
                self.notifications.post(
                    "Appearance",
                    "Couldn’t update the application appearance",
                    "settings",
                )
            return False

        def apply():
            for key, process in targets:
                if process.poll() is None:
                    prefix = finder.PREFIX if key == FINDER else app_prefix(key)
                    if (prefix / ".init.pid").is_file():
                        finder.set_appearance(dark, prefix)

        background(apply, done)

    def set_pref(self, key, value):
        self.prefs[key] = value
        self.write_prefs()
        if key == "browser" and FINDER in self.running:
            app = self.apps.get(value)

            def updated(_, error):
                if error:
                    self.notifications.post(
                        "Default web browser", "Couldn’t update Finder", FINDER
                    )
                return False

            background(lambda: finder.set_browser(app), updated)
        if key == "panel_bg":
            self.panel_style()
        if key == "desktop" and not value:
            self.canvas.cancel()
            self.canvas.model.selection.clear()
        if key == "dark":
            self.theme.set_property("gtk-application-prefer-dark-theme", value)
            self.sync_appearance()
        if key in ("size", "dark"):
            self.build_dock()
        self.canvas.queue_draw()
        self.tick()
        preferences.sync(self)

    def build_background(self):
        self.back = layer(
            "wallpaper", Layer.Layer.BACKGROUND, [*BOTH, Edge.TOP, Edge.BOTTOM], False
        )
        Layer.set_keyboard_mode(self.back, Layer.KeyboardMode.ON_DEMAND)
        self.canvas = Surface(self)
        self.back.add(self.canvas)
        self.back.connect(
            "size-allocate",
            lambda *_: self.build_dock() if hasattr(self, "dock") else None,
        )
        self.back.show_all()

    def paint(self, area, cr):
        w, h = area.get_allocated_width(), area.get_allocated_height()
        key = self.prefs["wallpaper"], w, h
        if not self.wall_cache or key != self.wall_cache[0]:
            self.wall_cache = key, wallpaper(*key)
        Gdk.cairo_set_source_pixbuf(cr, self.wall_cache[1], 0, 0)
        cr.paint()

    def menu(self, content, items):
        trigger = Gtk.Button()
        trigger.add(label(content) if isinstance(content, str) else content)

        def make_menu(rows):
            menu = Gtk.Menu()
            for item in rows:
                if item is None:
                    menu.append(Gtk.SeparatorMenuItem())
                else:
                    name, fn = item
                    entry = Gtk.MenuItem(label=name)
                    if isinstance(fn, list):
                        entry.set_submenu(make_menu(fn))
                    elif fn:
                        entry.connect("activate", lambda _, action=fn: action())
                    else:
                        entry.set_sensitive(False)
                    menu.append(entry)
            return menu

        def popup(_, event):
            menu = make_menu(items())
            menu.attach_to_widget(trigger, None)
            menu.connect("selection-done", lambda m: GLib.idle_add(m.destroy))
            menu.show_all()
            menu.popup_at_widget(
                trigger, Gdk.Gravity.SOUTH_WEST, Gdk.Gravity.NORTH_WEST, event
            )
            return True

        trigger.connect("button-press-event", popup)
        return trigger

    def panel_style(self):
        ctx = self.panel.get_style_context()
        if self.prefs["panel_bg"]:
            ctx.add_class("backed")
        else:
            ctx.remove_class("backed")

    def build_panel(self):
        self.top = layer("panel", Layer.Layer.TOP, [*BOTH, Edge.TOP])
        self.panel = panel = box()
        self.panel_style()
        panel.set_name("panel")
        logo = image("", str(HERE / "macncheez-desktop.svg"), 21)
        add(
            panel,
            self.menu(
                logo,
                lambda: [
                    ("About MacnCheez Desktop", self.about),
                    None,
                    ("System Settings…", lambda: self.open("settings")),
                    ("App Store…", lambda: self.open("store")),
                    None,
                    ("Quit MacnCheez Desktop…", self.quit),
                ],
            ),
        )
        self.current = label("Finder")
        self.current.set_name("current")
        self.current.set_max_width_chars(20)
        self.current.set_ellipsize(Pango.EllipsizeMode.END)
        add(panel, self.menu(self.current, self.app_menu))
        add(
            panel,
            self.menu(
                "File",
                lambda: [
                    ("TextEdit", lambda: self.open(TEXTEDIT)),
                    ("Applications", lambda: self.open("apps")),
                    ("Install Application…", self.import_app),
                    ("Install from Disk Image…", self.import_image),
                    None,
                    (
                        "Close Window     Alt F4",
                        self.close_active if self.active else None,
                    ),
                ],
            ),
        )
        add(
            panel,
            self.menu(
                "Edit",
                lambda: [
                    (
                        "Select All",
                        self.canvas.select_all if self.prefs["desktop"] else None,
                    ),
                    (
                        "Open Selection",
                        self.canvas.open_selection
                        if self.canvas.model.selection
                        else None,
                    ),
                    (
                        "Remove from Desktop",
                        self.canvas.remove if self.canvas.model.selection else None,
                    ),
                ],
            ),
        )
        add(
            panel,
            self.menu(
                "View",
                lambda: [
                    ("Clean Up", self.canvas.arrange),
                    ("Sort by Name", lambda: self.canvas.arrange(True)),
                    None,
                    (
                        "Hide Desktop Icons"
                        if self.prefs["desktop"]
                        else "Show Desktop Icons",
                        lambda: self.set_pref("desktop", not self.prefs["desktop"]),
                    ),
                    (
                        "Show All Windows" if self.hidden else "Show Desktop",
                        self.show_desktop,
                    ),
                ],
            ),
        )
        add(
            panel,
            self.menu(
                "Go",
                lambda: [
                    ("Finder", lambda: self.open(FINDER)),
                    ("Applications", lambda: self.open("apps")),
                    ("iTerm", lambda: self.open(TERMINAL)),
                ],
            ),
        )
        add(panel, self.menu("Window", self.window_menu))
        add(panel, self.menu("Help", lambda: [("Keyboard Shortcuts", self.about)]))
        add(panel, box(), True)
        self.status = add(panel, label(""))
        self.status.set_ellipsize(Pango.EllipsizeMode.END)
        self.status.set_max_width_chars(32)
        add(
            panel,
            button(
                Gtk.Image.new_from_icon_name("system-search-symbolic", 1),
                self.spotlight,
                tip="Spotlight   Alt Space",
            ),
        )
        quick = style(Gtk.Button(), "flat")
        quick.add(image("center", "", 19))
        quick.set_tooltip_text("Control Center")
        quick.connect("clicked", lambda w: preferences.control_center(self, w))
        add(panel, quick)
        self.clock = label("")
        clock = style(Gtk.Button(), "flat")
        clock.add(self.clock)
        clock.set_tooltip_text("Notification Center")
        clock.connect("clicked", lambda w: self.notifications.show(w))
        add(panel, clock)
        self.tick()
        self.top.add(panel)
        self.top.show_all()

    def starting(self, key):
        return (
            key not in self.mapped
            and key in self.started
            and GLib.get_monotonic_time() - self.started[key] < 60_000_000
        )

    def tick(self):
        self.clock.set_text(
            datetime.now().strftime(
                "%a %d %b    %H:%M" if self.prefs["clock24"] else "%a %d %b    %I:%M %p"
            )
        )
        self.scan_installs()
        starting = [
            self.apps[k].name
            for k in self.running
            if k in self.apps and self.starting(k)
        ]
        self.status.set_text("Opening " + ", ".join(starting) + "…" if starting else "")
        if FINDER in self.running:
            for k in finder.requests(self.apps):
                self.open(k)
        for key, proc in list(self.running.items()):
            code = proc.poll()
            if code is not None:
                del self.running[key]
                self.started.pop(key, None)
                self.pending_links.pop(key, None)
                if code and key not in self.mapped and key in self.apps:
                    self.notifications.post("Launch failed", self.apps[key].name, key)
                    self.message(
                        self.apps[key].name + " couldn’t start",
                        "Close any other instance and try again. This app may require unsupported macOS features.",
                    )
                self.build_dock()
        return True

    def app_menu(self):
        if self.active:
            return [
                ("Minimize Window", self.minimize),
                ("Close Window", self.close_active),
            ]
        return [
            ("Applications", lambda: self.open("apps")),
            ("System Settings", lambda: self.open("settings")),
        ]

    def window_menu(self):
        items = [
            ("Mission Control    Ctrl ↑", self.mission_control),
            ("Toggle Background App Menu    Alt F9", lambda: ipc("mc_menu toggle")),
            ("Minimize     Alt M", self.minimize if self.active else None),
            ("Full Screen     Alt F10", self.fullscreen if self.active else None),
        ]
        active = self.views.get(self.active)
        if active and active.get("pid") != os.getpid():
            items.append(
                (
                    "Restore Window Controls",
                    lambda: ipc(frame_theme.restore(active["id"], center=True)),
                )
            )
        if active and not active["fullscreen_mode"]:
            moves = [(name, lambda mode=name: self.tile(mode)) for name in POSITIONS]
            pair = self.arrangement.pair(self.active)
            if pair:
                moves.append(None)
                moves.extend(
                    (name, lambda mode=name: self.tile(mode, pair))
                    for name in self.arrangement.pairs
                )
            items.append(
                (
                    "Move & Resize",
                    moves
                    + [
                        None,
                        (
                            "Return to Previous Size",
                            (lambda: self.tile("Restore"))
                            if self.active in self.arrangement.previous
                            else None,
                        ),
                    ],
                )
            )
        items.append(
            ("Show All Windows" if self.hidden else "Show Desktop", self.show_desktop)
        )
        if self.views:
            items.append(None)
        for vid, view in self.views.items():
            items.append(
                (
                    ("◦  " if view["hidden"] else "")
                    + (view.get("name") or view.get("app_id") or "Window")[:40],
                    lambda i=vid: self.focus(i),
                )
            )
        return items

    def tile(self, mode, pair=None):
        # A window may close or change focus while the submenu is open.
        if pair and pair != self.arrangement.pair(self.active):
            return
        command = self.arrangement.move(self.views.get(self.active), mode)
        if command:
            ipc(command)

    def show_desktop(self):
        # Only restore windows this action hid. Preserve preexisting minimized apps.
        if self.hidden:
            commands = [
                f"[con_id={i}] scratchpad show"
                for i in self.hidden
                if self.views.get(i, {}).get("hidden")
            ]
            self.hidden = []
        else:
            self.hidden = [
                i
                for i, v in self.views.items()
                if not v["hidden"] and not v["fullscreen_mode"]
            ]
            self.hidden.sort(key=lambda i: i == self.active)
            commands = [f"[con_id={i}] move scratchpad" for i in self.hidden]
        if commands:
            ipc("; ".join(commands))

    def focus(self, vid):
        if vid in self.views:
            ipc(
                f"[con_id={vid}] "
                + ("scratchpad show" if self.views[vid]["hidden"] else "focus")
            )

    def minimize(self):
        if self.active:
            ipc(f"[con_id={self.active}] move scratchpad")

    def fullscreen(self):
        if self.active:
            ipc(f"[con_id={self.active}] fullscreen toggle")

    def close_active(self):
        if self.active:
            ipc(f"[con_id={self.active}] kill")

    def watch(self):
        from threading import Event

        queued = Event()

        def changed():
            # Only the main loop owns the pending timer and tree state.
            queued.clear()
            if self.reading_tree:
                self.tree_changed = True
            elif self.pending is None:
                self.pending = GLib.timeout_add(45, self.update)
            return False

        def reconnect():
            Thread(target=self.watch, daemon=True).start()
            return False

        # Sway emits a first tick once subscribed, covering any changes
        # between the initial snapshot and connection, or during a reconnect.
        try:
            with sp.Popen(
                [
                    "swaymsg",
                    "-m",
                    "-r",
                    "-t",
                    "subscribe",
                    '["window","output","tick"]',
                ],
                stdout=sp.PIPE,
                stderr=sp.DEVNULL,
            ) as stream:
                for event in stream.stdout:
                    if b"macncheez-launcher" in event:
                        try:
                            tick = json.loads(event)
                        except ValueError:
                            continue
                        if tick == {"first": False, "payload": "macncheez-launcher"}:
                            GLib.idle_add(self.toggle_launcher)
                            continue
                    if not queued.is_set():
                        queued.set()
                        GLib.idle_add(changed)
        except OSError:
            pass
        # Reconnect only while GTK is running. The supervisor handles a
        # compositor exit, which can also close the subscription pipe.
        GLib.timeout_add_seconds(2, reconnect)

    def owner(self, view):
        title = view.get("name") or ""
        appid = view.get("app_id") or ""
        if view.get("pid") == os.getpid():
            return next(
                (k for k, w in self.internal.items() if w.get_title() == title), None
            )
        aliases = {
            "RobloxPlayer": "roblox",
            "Roblox": "roblox",
            "DeepSeek Harness": "deepseek",
        }
        if appid in aliases:
            return aliases[appid]
        for k in self.running:
            if k in self.apps and self.apps[k].executable == appid:
                return k
        for k, app in self.apps.items():
            if appid == k or appid.casefold() == app.name.casefold():
                return k
        return None

    def verify_frame(self, vid):
        # A client can renegotiate its decoration after the first configure.
        # Sway does not always publish a window event for that transition.
        view = self.views.get(vid)
        if view and not view.get("hidden") and not view.get("fullscreen_mode"):
            # Reassert the frame once. Border changes may be silent, so
            # even a cached "normal" value is insufficient here.
            ipc(f"[con_id={vid}] border normal 1")
        return False

    def update(self, snapshot=None, error=None):
        if snapshot is None and error is None:
            self.pending = None
            self.reading_tree = True
            self.tree_changed = False

            def read_tree():
                tree = json.loads(
                    sp.check_output(
                        ["swaymsg", "-r", "-t", "get_tree"],
                        timeout=2,
                        stderr=sp.DEVNULL,
                    )
                )
                if not isinstance(tree, dict) or not isinstance(
                    tree.get("nodes"), list
                ):
                    raise TypeError("Invalid compositor tree")
                return tree

            background(read_tree, self.update)
            return False

        self.reading_tree = False
        if error is None:
            try:
                views = {v["id"]: v for v in windows(snapshot)}
                self.arrangement.update(snapshot, views)
            except (ValueError, KeyError, TypeError, AttributeError) as exc:
                error = exc
        if error is not None:
            # A transient IPC failure must not discard the last good tree or
            # end the desktop. Incoming events share this one retry timer.
            self.tree_delay = min(4000, 2 * getattr(self, "tree_delay", 125))
            self.pending = GLib.timeout_add(self.tree_delay, self.update)
            return False
        self.tree_delay = 125
        if self.tree_changed:
            self.pending = GLib.timeout_add(45, self.update)
        previous = self.views
        self.views = views
        if self.overview is not None and set(self.overview.ids) != self.views.keys():
            self.overview.window.destroy()
        self.hidden = [i for i in self.hidden if self.views.get(i, {}).get("hidden")]
        self.owners = {i: self.owner(v) for i, v in self.views.items()}
        # Only apply the launch preference to new top-level windows or
        # transitions to client decorations. Respect subsequent fullscreen.
        for vid, key in self.owners.items():
            if key in self.frame_apps and frame_theme.needs_frame(
                views[vid], previous.get(vid)
            ):
                ipc(frame_theme.restore(vid))
                if vid not in previous:
                    GLib.timeout_add(2200, self.verify_frame, vid)
        self.mapped.update(self.owners.values())
        for key in self.pending_links.keys() & self.mapped:
            url = self.pending_links.pop(key)
            if self.prefs["browser"] == key:
                self.browse(url)
        self.active = next((i for i, v in self.views.items() if v.get("focused")), None)
        app = self.apps.get(self.owners.get(self.active))
        self.current.set_text(
            app.name
            if app
            else "Quick Look"
            if self.owners.get(self.active) == "preview"
            else self.views.get(self.active, {}).get("app_id") or "Finder"
        )
        self.build_dock()
        return False

    dock_state = None

    def change_dock(self, key, target=None, remove=False):
        if key == FINDER or key not in self.apps or key == target:
            return False
        pins = self.dock_keys()
        index = pins.index(target) if target in pins else len(pins)
        if key in pins:
            pins.remove(key)
        if not remove:
            pins.insert(max(1, index), key)
        self.prefs["dock"] = pins
        self.write_prefs()
        self.build_dock()
        return False

    def dock_keys(self):
        keys = [FINDER, *self.prefs["dock"]]
        return list(
            dict.fromkeys(k for k in keys if isinstance(k, str) and k in self.apps)
        )

    def build_dock(self):
        pins = self.dock_keys()
        active = set(self.owners.values()) | set(self.running)
        extra = [k for k in self.apps if k in active and k not in pins]
        width = self.back.get_allocated_width()
        if width < 100:
            width = 900
        size = min(
            self.prefs["size"], max(24, (width - 96) // (len(pins + extra) + 2) - 14)
        )
        state = (pins, extra, active, size, self.prefs["dark"])
        if self.dock_state == state:
            return
        self.dock_state = state
        if self.dock.get_child():
            self.dock.get_child().destroy()
        row = box()
        row.set_name("dock")
        self.dock_icons = {}
        row_icons = []
        if self.prefs["dark"]:
            style(row, "dark")
        for key in pins + extra:
            if extra and key == extra[0]:
                add(row, Gtk.Separator(orientation=Gtk.Orientation.VERTICAL))
            app = self.apps[key]
            tile = box(True)
            trigger = button(tile, lambda k=key: self.open(k), tip=app.name)
            self.dock_icons[key] = add(tile, DockIcon(key, app.icon, size, trigger, row_icons))
            dot = style(Gtk.Box(halign=Gtk.Align.CENTER), "dot")
            if key in active:
                style(dot, "active")
            add(tile, dot)
            add(row, self.canvas.source(trigger, key, dock=True))
        add(row, Gtk.Separator(orientation=Gtk.Orientation.VERTICAL))
        for key, name, base in [
            ("downloads", "Downloads", HOME / "Downloads"),
            ("trash", "Trash", HOME / ".Trash"),
        ]:
            tile = box(True)
            trigger = style(Gtk.Button(), "flat")
            add(tile, DockIcon(key, "", size, trigger, row_icons))
            add(tile, style(Gtk.Box(halign=Gtk.Align.CENTER), "dot"))
            trigger.set_tooltip_text(name)
            trigger.add(tile)
            trigger.connect(
                "clicked",
                lambda w, folder=base, title=name: stack(
                    self, w, folder, title, background
                ),
            )
            add(row, trigger)
        self.dock.add(row)
        self.dock.show_all()

    def open(self, key):
        for vid, app_key in self.owners.items():
            if app_key == key:
                self.focus(vid)
                return
        if key in self.internal:
            self.internal[key].present()
            return
        process = self.running.get(key)
        if process is not None:
            if process.poll() is None:
                # An app may start without a window or outlive its last one.
                # Ignore repeated clicks during startup. After that, an
                # explicit click can send a reopen event in the same guest.
                app = self.apps.get(key)
                if (
                    (key in self.mapped or (key in self.started and not self.starting(key)))
                    and app
                    and app.bundle
                    and key.startswith("/")
                    and self.reopening.get(key) is not process
                ):
                    self.reopening[key] = process

                    def finished(_, error):
                        if self.reopening.get(key) is process:
                            del self.reopening[key]
                        if error and self.running.get(key) is process:
                            self.notifications.post(
                                "Couldn’t reopen application", app.name, key
                            )
                        return False

                    background(lambda: open_in_guest(app), finished)
                return
            del self.running[key]
            self.started.pop(key, None)
            self.pending_links.pop(key, None)
        if key in ("apps", "search", "store", "settings") and key in self.dock_icons:
            self.dock_icons[key].bounce()
        if key == "search":
            self.spotlight()
        elif key == "apps":
            self.app_grid()
        elif key == "settings":
            self.open_settings()
        elif key == "store":
            self.store()
        elif key in self.apps:
            self.launch(key, self.apps[key].command)

    def quit_app(self, key):
        process = self.running.get(key)
        if (
            process is not None
            and key in self.apps
            and self.message(
                "Quit " + self.apps[key].name + "?",
                "Quit its MacnCheez session? Unsaved changes will be lost.",
                "Quit",
            )
            and self.running.get(key) is process
        ):
            background(lambda: quit_guest(key, process), self.stopped)

    def stopped(self, result, error):
        if error:
            self.message("Couldn’t quit the application", error)
        return False

    def browse(self, url):
        key = self.prefs["browser"]
        app = self.apps.get(key)
        if not app or not app.handles_web:
            self.open_settings("desktop")
            return
        process = self.running.get(key)
        if process is not None and process.poll() is not None:
            del self.running[key]
            self.started.pop(key, None)
            self.pending_links.pop(key, None)
            process = None
        if process is None:
            self.launch(key, (*app.command, url))
            return
        # Until the first window maps there may be no Launch Services
        # receiver. Keep the latest destination for the single view.
        if (
            key not in self.mapped
            and GLib.get_monotonic_time() - self.started[key] < 45_000_000
        ):
            self.pending_links[key] = url
            return
        for vid, app_key in self.owners.items():
            if app_key == key:
                self.focus(vid)
                break
        background(lambda: open_in_browser(app, url), self.browsed)

    def browsed(self, _, error):
        if error:
            self.notifications.post(
                "Couldn’t open web address", "Check the default browser", "settings"
            )
        return False

    def launch(self, key, command):
        self.mapped.discard(key)
        try:
            env = os.environ.copy()
            if env.get(desktop_proxy.ACTIVE):
                app_data.check_session_network(key)
            env.pop("DPREFIX", None)
            env["MACNCHEEZ_SESSION_MENU"] = "screen"
            env["MACNCHEEZ_URL_SOCKET"] = "/Volumes/SystemRoot" + str(
                self.portal.endpoint
            )
            # Each guest profile can ask for its default browser before
            # requesting that Launch Services open a link.
            env.pop("MACNCHEEZ_WEB_BUNDLE", None)
            browser = self.apps.get(self.prefs["browser"])
            if (
                browser
                and browser.handles_web
                and browser.bundle
                and browser.bundle.is_dir()
            ):
                env["MACNCHEEZ_WEB_BUNDLE"] = "/Volumes/SystemRoot" + str(
                    browser.bundle.resolve()
                )
            if key in (FINDER, WEB, TERMINAL):
                env["MACNCHEEZ_APPEARANCE"] = "dark" if self.prefs["dark"] else "light"
            if key == FINDER:
                env["MACNCHEEZ_WEB_HANDLER"] = self.prefs["browser"]
                command = ["python3", "-Es", HERE / "finder.py"]
            self.started[key] = GLib.get_monotonic_time()
            self.running[key] = sp.Popen(
                command, env=env, stdin=sp.DEVNULL, stdout=sp.DEVNULL, stderr=sp.DEVNULL
            )
        except (ValueError, OSError) as exc:
            self.notifications.post("Launch failed", self.apps[key].name, key)
            self.message("Launch failed", str(exc))
        self.build_dock()
        if key in self.running and key in self.dock_icons:
            self.dock_icons[key].bounce()

    def mission_control(self):
        if self.search is not None:
            self.search.window.destroy()
        if self.overview is not None:
            self.overview.window.destroy()
        else:
            self.overview = Overview(self, layer, ipc)
        return True

    def spotlight(self):
        if self.overview is not None:
            self.overview.window.destroy()
        if self.search is not None:
            self.search.window.destroy()
        else:
            self.apps = registry()
            self.search = Search(self, layer, background)
        return True

    def message(self, title, detail, confirm=None):
        dialog = Gtk.MessageDialog(
            transient_for=self.internal.get(self.owners.get(self.active)),
            modal=True,
            text=title,
            message_type=Gtk.MessageType.QUESTION if confirm else Gtk.MessageType.INFO,
        )
        dialog.format_secondary_text(detail)
        if confirm:
            dialog.add_button("Cancel", Gtk.ResponseType.CANCEL)
        dialog.add_button(confirm or "OK", Gtk.ResponseType.OK)
        ok = dialog.run() == Gtk.ResponseType.OK
        dialog.destroy()
        return ok

    def clear_app_data(self, key):
        app = self.apps.get(key)
        if not app or not app_data.available(key, app) or key in self.busy:
            return
        if key in self.running:
            self.message("Quit " + app.name + " first", app_data.BUSY)
            return
        if not self.message(
            f"Clear data for {app.name}?",
            "This permanently removes local app databases, preferences, cookies, "
            "caches and saved sign-ins from this app’s private Library. "
            "Unsynced changes may be lost. This cannot be undone.\n\n" + str(app.bundle),
            "Clear App Data",
        ):
            return
        if key in self.running or key in self.busy or self.apps.get(key) != app:
            return
        self.busy.add(key)

        def finished(changed, error):
            self.busy.discard(key)
            if error:
                self.message("Couldn’t finish clearing app data", error)
            else:
                self.message(app.name, "App data cleared." if changed else "No app data to clear.")
            return False

        background(lambda: app_data.clear(key), finished)

    def quit(self):
        if self.busy:
            self.message(
                "App changes in progress",
                "Wait for the current operation to finish.",
            )
        elif self.message(
            "Quit MacnCheez Desktop?",
            "This closes the desktop and its applications. Save your work first.",
            "Quit",
        ):
            self.stop()

    def about(self):
        self.message(
            "MacnCheez Desktop",
            "A desktop for macOS applications running through MacnCheez.\n\n"
            "Alt Space     Spotlight\nCtrl ↑            Mission Control\nAlt F9           Background app menu\nAlt Tab         Switch windows\nAlt M            Minimize to the Dock\n"
            "Alt F4           Close window\nAlt F10         Toggle fullscreen\n"
            "Alt + drag with left or right mouse to move or resize.\n\n"
            "Ctrl Alt Esc releases the pointer and leaves fullscreen.\n"
            "Ctrl Alt Shift Esc ends the entire desktop session.",
        )

    def window(self, key, width, height, title=None):
        window = Gtk.Window(title=title or self.apps[key].name)
        self.internal[key] = window
        header = Gtk.HeaderBar(title=window.get_title())
        controls = box(False, 8)
        for color, tip, action in [
            ("red", "Close", window.destroy),
            ("amber", "Minimize", self.minimize),
            ("green", "Full Screen", self.fullscreen),
        ]:
            control = style(Gtk.Button(), "traffic")
            control.set_valign(Gtk.Align.CENTER)
            hand(control)
            control.set_name(color)
            control.set_tooltip_text(tip)
            control.connect("clicked", lambda _, fn=action: fn())
            add(controls, control)
        header.pack_start(controls)
        window.set_titlebar(header)
        window.set_default_size(width, height)
        window.connect(
            "key-press-event",
            lambda w, e: w.destroy() if e.keyval == Gdk.KEY_Escape else False,
        )
        window.connect(
            "destroy",
            lambda *_: (self.internal.pop(key, None), self.refreshers.pop(key, None)),
        )
        content = box(True, 12, 18)
        content.set_margin_top(4)
        window.add(content)
        return window, content

    def toggle_launcher(self):
        if self.search is not None and self.search.scope == "Applications":
            self.search.window.destroy()
        else:
            self.open("apps")
        return False

    def app_grid(self):
        if self.overview is not None:
            self.overview.window.destroy()
        self.apps = registry()
        if self.search is not None:
            self.search.window.destroy()
        self.search = Search(self, layer, background, scope="Applications")

    def choose(self, title, folder=False, disk=False):
        dialog = Gtk.FileChooserDialog(
            title=title,
            transient_for=self.internal.get("store" if folder or disk else "settings"),
            action=Gtk.FileChooserAction.SELECT_FOLDER
            if folder
            else Gtk.FileChooserAction.OPEN,
        )
        dialog.add_buttons(
            "Cancel", Gtk.ResponseType.CANCEL, "Choose", Gtk.ResponseType.OK
        )
        dialog.set_current_folder(
            str(
                HOME / "Downloads"
                if (folder or disk) and (HOME / "Downloads").is_dir()
                else HOME
            )
        )
        if not folder:
            filt = Gtk.FileFilter()
            if disk:
                filt.set_name("Mac disk images (.dmg)")
                filt.add_pattern("*.[dD][mM][gG]")
            else:
                filt.add_pixbuf_formats()
            dialog.add_filter(filt)
        value = dialog.get_filename() if dialog.run() == Gtk.ResponseType.OK else None
        dialog.destroy()
        return value

    def open_settings(self, page=None):
        preferences.settings(self, page)

    def import_image(self):
        chosen = self.choose("Select a trusted disk image", disk=True)
        if not chosen:
            return
        image = Path(chosen)
        if self.message(
            "Install from " + image.name + "?",
            "Copy the app into MacnCheez Applications without launching it. Only install software you trust.",
            "Install",
        ):
            self.install(str(image), lambda: install_image(image))

    def import_app(self):
        chosen = self.choose("Select a trusted .app folder", True)
        if not chosen:
            return
        bundle = Path(chosen)
        if not bundle_info(bundle):
            self.message(
                "Choose an application",
                "Select a Mac .app folder with an Intel 64-bit or Apple Silicon executable.",
            )
        elif self.message(
            "Install " + bundle.name + "?",
            "Copy this bundle to MacnCheez Applications. Only install software you trust. Apps can access your files when launched.",
            "Install",
        ):
            self.install(str(bundle), lambda: install_bundle(bundle))

    def install(self, key, task):
        if key in self.busy:
            return
        self.busy.add(key)
        if "store" in self.refreshers:
            self.refreshers["store"]()

        def finished(result, error):
            self.busy.remove(key)
            if error:
                self.notifications.post("Couldn’t install the app", error)
                self.message("Couldn’t install the app", error)
            elif key not in STORE:
                self.message("Application installed", str(result))
            self.reload_apps()
            if not error:
                appkey = str(Path(result).resolve())
                self.notifications.post(
                    "Application installed", Path(result).stem, appkey
                )
            return False

        background(task, finished)

    def get_app(self, key):
        name = STORE[key][0]
        bundle = CATALOG / (name + ".app")
        if self.message(
            "Install " + name + "?",
            "Install the local MacnCheez AppKit bundle in MacnCheez Applications. It will run with your file permissions.",
            "Install",
        ):
            self.install(key, lambda: install_bundle(bundle))

    def store(self):
        window, body = self.window("store", 720, 580)
        head = add(body, box(False, 14))
        add(head, image("store", "", 54))
        titles = add(head, box(True, 2), True)
        add(titles, label("MacnCheez App Store", "title"))
        add(
            titles,
            label("Get MacnCheez utilities or install a trusted Mac app.", "muted"),
        )
        add(head, button("Install .dmg…", self.import_image))
        add(head, button("Install .app…", self.import_app, "primary"))
        search = add(
            body,
            Gtk.SearchEntry(placeholder_text="Search the catalog and installed apps"),
        )
        notice = add(body, label("", "muted"))
        scroll = add(body, Gtk.ScrolledWindow(), True)
        scroll.set_policy(Gtk.PolicyType.NEVER, Gtk.PolicyType.AUTOMATIC)
        items = box(True, 8)
        scroll.add(items)

        def refresh(*_):
            for item in items.get_children():
                item.destroy()
            notice.set_text(
                "Installing…   "
                + ", ".join(
                    STORE[k][0] if k in STORE else Path(k).name for k in self.busy
                )
                if self.busy
                else "MacnCheez utilities  ·  macOS  ·  Available offline"
            )

            def card(k, name, desc, art):
                if search.get_text().casefold() not in (name + " " + desc).casefold():
                    return
                row = add(items, style(box(False, 16), "entrycard"))
                add(row, image(k, art, 44))
                info = add(row, box(True, 3), True)
                add(info, label(name, "subtitle"))
                add(info, label(desc, "muted"))
                if k in self.apps:
                    add(row, button("Open", lambda: self.open(k), "primary"))
                elif k in self.busy:
                    add(row, Gtk.Spinner(active=True))
                else:
                    add(row, button("Get", lambda: self.get_app(k), "primary"))

            for k, (name, desc, art) in STORE.items():
                if bundle_info(CATALOG / (name + ".app")):
                    card(k, name, desc, art)
            add(items, label("Installed Mac applications", "subtitle"))
            for k, app in self.apps.items():
                if app.kind == "macOS" and k not in STORE:
                    card(
                        k,
                        app.name,
                        "macOS  ·  "
                        + (app.note if app.note != app.kind else "MacnCheez runtime"),
                        app.icon,
                    )
            items.show_all()

        self.refreshers["store"] = refresh
        search.connect("search-changed", refresh)
        refresh()
        window.show_all()


if __name__ == "__main__":
    GLib.set_prgname("macncheez-shell")
    initial_app = os.environ.pop("MACNCHEEZ_START_APP", None)
    desktop = Desktop()
    if initial_app in desktop.apps:
        GLib.idle_add(desktop.open, initial_app)
    try:
        Gtk.main()
    finally:
        desktop.portal.close()
