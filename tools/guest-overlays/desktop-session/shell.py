# SPDX-License-Identifier: GPL-3.0-or-later
"""MacnCheez Desktop session shell. All IPC is scoped to the nested compositor."""

import json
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

import finder
from apps import (
    CATALOG,
    DATA,
    FINDER,
    HOME,
    STORE,
    TERMINAL,
    TEXTEDIT,
    bundle_info,
    install_bundle,
    quit_guest,
    registry,
)
from art import PALETTES, icon, wallpaper

HERE = Path(__file__).resolve().parent
SESSION = Path(os.environ["MC_SESSION"])
SETTINGS = DATA / "settings.json"
Edge = Layer.Edge
BOTH = (Edge.LEFT, Edge.RIGHT)
DEFAULTS = {
    "wallpaper": "Solstice",
    "dark": False,
    "size": 54,
    "clock24": True,
    "desktop": True,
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
        except (OSError, ValueError, RuntimeError, sp.SubprocessError) as exc:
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
            self.prefs["size"] = min(72, max(36, self.prefs["size"]))
        except (OSError, ValueError, AttributeError):
            pass
        self.theme = Gtk.Settings.get_default()
        self.theme.set_property("gtk-theme-name", "Adwaita")
        self.theme.set_property("gtk-icon-theme-name", "Papirus")
        self.theme.set_property("gtk-application-prefer-dark-theme", self.prefs["dark"])
        css = Gtk.CssProvider()
        css.load_from_path(str(HERE / "style.css"))
        Gtk.StyleContext.add_provider_for_screen(Gdk.Screen.get_default(), css, 800)
        self.running, self.internal, self.views, self.owners = {}, {}, {}, {}
        self.mapped, self.refreshers = set(), {}
        self.busy, self.apps = set(), registry()
        self.active = self.pending = self.wall_cache = None
        self.started = {}
        self.build_background()
        self.build_panel()
        self.dock = layer("dock", Layer.Layer.TOP, [Edge.BOTTOM])
        Layer.set_margin(self.dock, Edge.BOTTOM, 10)
        self.build_dock()
        self.update()
        Thread(target=self.watch, daemon=True).start()
        GLib.timeout_add_seconds(1, self.tick)
        GLib.unix_signal_add(GLib.PRIORITY_DEFAULT, signal.SIGUSR1, self.spotlight)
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
        if FINDER in self.running:
            finder.publish(self.apps)
        self.build_dock()
        for refresh in list(self.refreshers.values()):
            refresh()

    def set_pref(self, key, value):
        self.prefs[key] = value
        temp = SETTINGS.with_suffix(".tmp." + str(os.getpid()))
        temp.write_text(json.dumps(self.prefs))
        temp.replace(SETTINGS)
        if key == "dark":
            self.theme.set_property("gtk-application-prefer-dark-theme", value)
        if key in ("size", "dark"):
            self.build_dock()
        self.shortcuts.set_visible(self.prefs["desktop"])
        self.canvas.queue_draw()
        self.tick()

    def build_background(self):
        self.back = layer(
            "wallpaper", Layer.Layer.BACKGROUND, [*BOTH, Edge.TOP, Edge.BOTTOM], False
        )
        overlay = Gtk.Overlay()
        self.canvas = Gtk.DrawingArea()
        self.canvas.connect("draw", self.paint)
        overlay.add(self.canvas)
        self.shortcuts = box(True, 12, 20)
        self.shortcuts.set_margin_top(52)
        self.shortcuts.set_halign(Gtk.Align.END)
        self.shortcuts.set_valign(Gtk.Align.START)
        for key, name, art in [
            ("apps", "Applications", "view-app-grid-symbolic"),
            (FINDER, "Finder", "system-file-manager"),
        ]:
            if key != "apps" and FINDER not in self.apps:
                continue
            tile = box(True, 3)
            add(tile, image(key, art, 48))
            add(tile, Gtk.Label(label=name))
            item = add(self.shortcuts, button(tile, lambda k=key: self.open(k)))
            item.set_name("desktop-icon")
        overlay.add_overlay(self.shortcuts)
        self.back.add(overlay)
        self.back.connect(
            "size-allocate",
            lambda *_: self.build_dock() if hasattr(self, "dock") else None,
        )
        self.back.show_all()
        self.shortcuts.set_visible(self.prefs["desktop"])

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

        def popup(_, event):
            menu = Gtk.Menu()
            for item in items():
                if item is None:
                    menu.append(Gtk.SeparatorMenuItem())
                else:
                    name, fn = item
                    entry = Gtk.MenuItem(label=name)
                    if fn:
                        entry.connect("activate", lambda _, action=fn: action())
                    else:
                        entry.set_sensitive(False)
                    menu.append(entry)
            menu.attach_to_widget(trigger, None)
            menu.connect("selection-done", lambda m: GLib.idle_add(m.destroy))
            menu.show_all()
            menu.popup_at_widget(
                trigger, Gdk.Gravity.SOUTH_WEST, Gdk.Gravity.NORTH_WEST, event
            )
            return True

        trigger.connect("button-press-event", popup)
        return trigger

    def build_panel(self):
        self.top = layer("panel", Layer.Layer.TOP, [*BOTH, Edge.TOP])
        panel = box()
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
        add(
            panel,
            button(
                Gtk.Image.new_from_icon_name("preferences-system-symbolic", 1),
                lambda: self.open("settings"),
                tip="System Settings",
            ),
        )
        self.clock = label("")
        add(
            panel,
            self.menu(
                self.clock,
                lambda: [
                    (datetime.now().strftime("%A, %d %B %Y"), None),
                    ("Clock Settings…", lambda: self.open("settings")),
                ],
            ),
        )
        self.tick()
        self.top.add(panel)
        self.top.show_all()

    def tick(self):
        self.clock.set_text(
            datetime.now().strftime(
                "%a %d %b    %H:%M" if self.prefs["clock24"] else "%a %d %b    %I:%M %p"
            )
        )
        starting = [
            self.apps[k].name
            for k in self.running
            if k in self.apps
            and k not in self.mapped
            and GLib.get_monotonic_time() - self.started[k] < 60_000_000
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
                if code and key not in self.mapped and key in self.apps:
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
            ("Minimize     Alt M", self.minimize if self.active else None),
            ("Full Screen     Alt F10", self.fullscreen if self.active else None),
        ]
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
        with sp.Popen(
            [
                "swaymsg",
                "-m",
                "-r",
                "-t",
                "subscribe",
                '["window","output","shutdown"]',
            ],
            stdout=sp.PIPE,
            stderr=sp.DEVNULL,
        ) as stream:
            for _ in stream.stdout:
                if not self.pending:
                    self.pending = GLib.timeout_add(45, self.update)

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

    def update(self):
        self.pending = None
        try:
            tree = json.loads(
                sp.check_output(["swaymsg", "-r", "-t", "get_tree"], timeout=2)
            )
        except (sp.SubprocessError, ValueError):
            return self.stop()
        self.views = {v["id"]: v for v in windows(tree)}
        self.owners = {i: self.owner(v) for i, v in self.views.items()}
        self.mapped.update(self.owners.values())
        self.active = next((i for i, v in self.views.items() if v["focused"]), None)
        app = self.apps.get(self.owners.get(self.active))
        self.current.set_text(
            app.name
            if app
            else self.views.get(self.active, {}).get("app_id") or "Finder"
        )
        self.build_dock()
        return False

    dock_state = None

    def build_dock(self):
        pins = [
            FINDER,
            "apps",
            TEXTEDIT,
            "roblox",
            "deepseek",
            TERMINAL,
            "store",
            "settings",
        ]
        pins = [k for k in pins if k in self.apps]
        active = set(self.owners.values()) | set(self.running)
        extra = [k for k in self.apps if k in active and k not in pins]
        width = self.back.get_allocated_width()
        if width < 100:
            width = 900
        size = min(self.prefs["size"], max(24, (width - 72) // len(pins + extra) - 8))
        state = (pins, extra, active, size, self.prefs["dark"])
        if self.dock_state == state:
            return
        self.dock_state = state
        if self.dock.get_child():
            self.dock.get_child().destroy()
        row = box()
        row.set_name("dock")
        if self.prefs["dark"]:
            style(row, "dark")
        for key in pins + extra:
            if key == "store" or (extra and key == extra[0]):
                add(row, Gtk.Separator(orientation=Gtk.Orientation.VERTICAL))
            app = self.apps[key]
            tile = box(True)
            add(tile, image(key, app.icon, size))
            dot = style(Gtk.Box(halign=Gtk.Align.CENTER), "dot")
            if key in active:
                style(dot, "active")
            add(tile, dot)
            add(row, button(tile, lambda k=key: self.open(k), tip=app.name))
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
        if key in self.running:
            if (
                key not in self.mapped
                and GLib.get_monotonic_time() - self.started[key] < 45_000_000
            ):
                self.message(
                    "Starting application",
                    "The app is still opening. Its first launch can take a little longer.",
                )
            elif (
                key in self.apps and self.apps[key].kind == "macOS" and key != "roblox"
            ):
                if self.message(
                    "Quit " + self.apps[key].name + "?",
                    "The app is running without a visible window. Quit its MacnCheez session? Unsaved changes will be lost.",
                    "Quit",
                ):
                    process = self.running[key]
                    background(lambda: quit_guest(key, process), self.stopped)
            else:
                self.message(
                    "Already running",
                    "This app is running. Use the Window menu to select a window.",
                )
            return
        if key in ("apps", "search"):
            self.app_grid(key)
        elif key == "settings":
            self.settings()
        elif key == "store":
            self.store()
        elif key in self.apps:
            self.launch(key, self.apps[key].command)

    def stopped(self, result, error):
        if error:
            self.message("Couldn’t quit the application", error)
        return False

    def launch(self, key, command):
        self.mapped.discard(key)
        try:
            env = os.environ.copy()
            env.pop("DPREFIX", None)
            if key == FINDER:
                command = ["python3", "-Es", HERE / "finder.py"]
            self.started[key] = GLib.get_monotonic_time()
            self.running[key] = sp.Popen(
                command, env=env, stdin=sp.DEVNULL, stdout=sp.DEVNULL, stderr=sp.DEVNULL
            )
        except OSError as exc:
            self.message("Launch failed", str(exc))
        self.build_dock()

    def spotlight(self):
        self.open("search")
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

    def quit(self):
        if self.busy:
            self.message(
                "Installation in progress",
                "Wait for the current installation to finish.",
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
            "Alt Space     Search applications\nAlt Tab         Switch windows\nAlt M            Minimize to the Dock\n"
            "Alt F4           Close window\nAlt F10         Toggle fullscreen\n"
            "Alt + drag with left or right mouse to move or resize.\n\n"
            "Ctrl Alt Esc releases the pointer and leaves fullscreen.\n"
            "Ctrl Alt Shift Esc ends the entire desktop session.",
        )

    def window(self, key, width, height):
        window = Gtk.Window(title=self.apps[key].name)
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

    def app_grid(self, key):
        self.apps = registry()
        search = key == "search"
        window, body = self.window(key, 660 if search else 810, 360 if search else 544)
        entry = add(body, Gtk.SearchEntry(placeholder_text="Search applications"))
        scroll = add(body, Gtk.ScrolledWindow(), True)
        scroll.set_policy(Gtk.PolicyType.NEVER, Gtk.PolicyType.AUTOMATIC)
        flow = Gtk.FlowBox(
            selection_mode=Gtk.SelectionMode.NONE,
            homogeneous=True,
            valign=Gtk.Align.START,
        )
        flow.set_min_children_per_line(1)
        flow.set_max_children_per_line(6)
        scroll.add(flow)
        results = []

        def select(k):
            window.destroy()
            self.open(k)

        def refresh(*_):
            results.clear()
            for item in flow.get_children():
                item.destroy()
            for k, app in sorted(
                self.apps.items(), key=lambda pair: pair[1].name.casefold()
            ):
                if (
                    k in ("apps", "search")
                    or entry.get_text().casefold() not in app.name.casefold()
                ):
                    continue
                results.append(k)
                tile = box(True, 4)
                add(tile, image(k, app.icon, 54))
                title = add(tile, Gtk.Label(label=app.name))
                title.set_max_width_chars(15)
                title.set_ellipsize(Pango.EllipsizeMode.END)
                add(
                    tile,
                    style(
                        Gtk.Label(
                            label=app.note
                            if app.kind == app.note
                            else "Limited graphics"
                        ),
                        "muted",
                    ),
                )
                flow.add(
                    style(
                        button(
                            tile,
                            lambda app_key=k: select(app_key),
                            tip=app.name + " · " + app.note,
                        ),
                        "tile",
                    )
                )
            flow.show_all()

        self.refreshers[key] = refresh
        entry.connect("changed", refresh)
        entry.connect("activate", lambda *_: results and select(results[0]))
        refresh()
        window.show_all()
        entry.grab_focus()

    def choose(self, title, folder=False):
        dialog = Gtk.FileChooserDialog(
            title=title,
            transient_for=self.internal.get("store" if folder else "settings"),
            action=Gtk.FileChooserAction.SELECT_FOLDER
            if folder
            else Gtk.FileChooserAction.OPEN,
        )
        dialog.add_buttons(
            "Cancel", Gtk.ResponseType.CANCEL, "Choose", Gtk.ResponseType.OK
        )
        dialog.set_current_folder(
            str(
                HOME / "Downloads" if folder and (HOME / "Downloads").is_dir() else HOME
            )
        )
        if not folder:
            filt = Gtk.FileFilter()
            filt.add_pixbuf_formats()
            dialog.add_filter(filt)
        value = dialog.get_filename() if dialog.run() == Gtk.ResponseType.OK else None
        dialog.destroy()
        return value

    def settings(self):
        window, body = self.window("settings", 620, 480)
        add(body, label("Appearance", "title"))
        for title, key in [
            ("Dark appearance", "dark"),
            ("Show desktop icons", "desktop"),
            ("24-hour clock", "clock24"),
        ]:
            row = add(body, style(box(), "entrycard"))
            add(row, label(title), True)
            switch = add(row, Gtk.Switch(active=self.prefs[key]))
            switch.connect(
                "notify::active", lambda sw, _, k=key: self.set_pref(k, sw.get_active())
            )
        row = add(body, style(box(False, 24), "entrycard"))
        add(row, label("Dock size"))
        slider = add(
            row, Gtk.Scale.new_with_range(Gtk.Orientation.HORIZONTAL, 36, 72, 2), True
        )
        slider.set_draw_value(False)
        slider.set_value(self.prefs["size"])
        slider.connect(
            "value-changed", lambda s: self.set_pref("size", int(s.get_value()))
        )
        row = add(body, box())
        add(row, label("Wallpaper", "subtitle"), True)

        def choose_wallpaper():
            path = self.choose("Choose Wallpaper")
            if path:
                self.set_pref("wallpaper", path)

        add(row, button("Choose Photo…", choose_wallpaper))
        previews = add(body, box(False, 8))
        for name in PALETTES:
            tile = box(True, 6)
            add(tile, Gtk.Image.new_from_pixbuf(wallpaper(name, 144, 82)))
            add(tile, Gtk.Label(label=name))
            add(
                previews,
                button(tile, lambda n=name: self.set_pref("wallpaper", n)),
                True,
            )
        window.show_all()

    def import_app(self):
        chosen = self.choose("Select a trusted .app folder", True)
        if not chosen:
            return
        bundle = Path(chosen)
        if not bundle_info(bundle):
            self.message(
                "Choose an application",
                "Select a Mac .app folder with an Intel 64-bit or universal executable.",
            )
        elif self.message(
            "Install " + bundle.name + "?",
            "Copy this bundle to ~/Applications. Only install software you trust. Apps can access your files when launched.",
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
                self.message("Couldn’t install the app", error)
            elif key not in STORE:
                self.message("Application installed", str(result))
            self.reload_apps()
            return False

        background(task, finished)

    def get_app(self, key):
        name = STORE[key][0]
        bundle = CATALOG / (name + ".app")
        if self.message(
            "Install " + name + "?",
            "Install the local MacnCheez AppKit bundle in ~/Applications. It will run with your file permissions.",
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
    desktop = Desktop()
    Gtk.main()
