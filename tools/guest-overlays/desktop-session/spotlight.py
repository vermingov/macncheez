# SPDX-License-Identifier: GPL-3.0-or-later
"""Keyboard-first search overlay for applications, files and desktop actions."""

from functools import partial
from pathlib import Path

from gi.repository import Gdk, GLib, Gtk, Pango
from gi.repository import GtkLayerShell as Layer

from apps import web_address
from art import icon
from documents import FOLDERS, file_list, preview


def name_label(title, style):
    result = Gtk.Label(label=title, xalign=0)
    result.set_ellipsize(Pango.EllipsizeMode.MIDDLE)
    result.get_style_context().add_class(style)
    return result


class Search:
    def __init__(self, desktop, layer, background, scope=None):
        self.desktop = desktop
        self.background = background
        self.scope = scope
        self.files = None
        self.match = []
        self.closed = False
        self.window = layer(
            "spotlight",
            Layer.Layer.OVERLAY,
            [Layer.Edge.TOP, Layer.Edge.LEFT, Layer.Edge.RIGHT, Layer.Edge.BOTTOM],
            False,
        )
        Layer.set_keyboard_mode(self.window, Layer.KeyboardMode.EXCLUSIVE)
        self.window.connect("destroy", self.cleanup)
        self.window.connect("key-press-event", self.key)
        overlay = Gtk.Overlay()
        self.window.add(overlay)
        outside = Gtk.EventBox()
        outside.set_name("search-scrim")
        outside.connect("button-press-event", lambda *_: self.window.destroy())
        overlay.add(outside)
        pane = Gtk.Box(
            orientation=Gtk.Orientation.VERTICAL,
            spacing=12,
            halign=Gtk.Align.CENTER,
            valign=Gtk.Align.START,
        )
        width = desktop.back.get_allocated_width()
        height = desktop.back.get_allocated_height()
        pane.set_margin_top(max(46, height // 5))
        overlay.add_overlay(pane)
        top = Gtk.Box(spacing=10)
        pane.pack_start(top, False, False, 0)
        self.entry = Gtk.SearchEntry()
        self.entry.set_name("spot-search")
        self.entry.set_size_request(max(170, min(width - 250, 438)), 60)
        self.entry.connect("changed", self.refresh)
        self.entry.connect("activate", self.run)
        self.entry.connect("key-press-event", self.key)
        top.pack_start(self.entry, True, True, 0)
        self.filters = {}
        for i, (name, art) in enumerate(
            [
                ("Applications", "view-app-grid-symbolic"),
                ("Files", "folder-symbolic"),
                ("Actions", "system-run-symbolic"),
            ],
            1,
        ):
            button = Gtk.Button()
            button.set_tooltip_text(f"{name}     Ctrl {i}")
            button.set_can_focus(False)
            button.get_style_context().add_class("search-filter")
            button.add(Gtk.Image.new_from_icon_name(art, Gtk.IconSize.LARGE_TOOLBAR))
            button.connect("clicked", lambda w, mode=name: self.change(mode))
            top.pack_start(button, False, False, 0)
            self.filters[name] = button
        self.list = Gtk.ListBox(
            selection_mode=Gtk.SelectionMode.SINGLE, activate_on_single_click=True
        )
        self.list.set_name("search-results")
        self.list.connect("row-activated", self.run)
        self.scroll = Gtk.ScrolledWindow()
        self.scroll.set_policy(Gtk.PolicyType.NEVER, Gtk.PolicyType.AUTOMATIC)
        self.scroll.set_propagate_natural_height(True)
        self.scroll.set_max_content_height(
            max(84, min(470, height - pane.get_margin_top() - 165))
        )
        self.scroll.set_name("search-list")
        self.scroll.add(self.list)
        self.scroll.set_no_show_all(True)
        pane.pack_start(self.scroll, False, False, 0)
        self.window.show_all()
        self.entry.grab_focus()
        self.refresh()

    def cleanup(self, *_):
        self.closed = True
        self.desktop.search = None

    def change(self, mode):
        self.scope = mode if mode != self.scope else None
        self.refresh()
        self.entry.grab_focus()

    def key(self, _, event):
        k = event.keyval
        if k == Gdk.KEY_Escape:
            self.window.destroy()
        elif k in (Gdk.KEY_Down, Gdk.KEY_Up):
            row = self.list.get_selected_row()
            if row:
                index = max(
                    0,
                    min(
                        len(self.match) - 1,
                        row.get_index() + (1 if k == Gdk.KEY_Down else -1),
                    ),
                )
                row = self.list.get_row_at_index(index)
                self.list.select_row(row)
                a = row.get_allocation()
                self.scroll.get_vadjustment().clamp_page(a.y, a.y + a.height)
        elif (
            event.state
            & (
                Gdk.ModifierType.CONTROL_MASK
                | Gdk.ModifierType.SUPER_MASK
                | Gdk.ModifierType.META_MASK
            )
            and Gdk.KEY_1 <= k <= Gdk.KEY_3
        ):
            self.change(tuple(self.filters)[k - Gdk.KEY_1])
        else:
            return False
        return True

    def run(self, _, row=None):
        row = row or self.list.get_selected_row()
        if row and 0 <= row.get_index() < len(self.match):
            action = self.match[row.get_index()]
            self.window.destroy()
            GLib.idle_add(lambda: (action(), False)[1])

    def scanned(self, paths, error):
        if not self.closed:
            self.files = paths or []
            self.refresh()
        return False

    def results(self, query):
        d = self.desktop
        choices = []
        address = self.entry.get_text().strip()
        browser = d.apps.get(d.prefs.get("browser"))
        if (
            self.scope in (None, "Actions")
            and browser
            and browser.handles_web
            and web_address(address)
        ):
            # Keep URL paths, fragments and query strings case-sensitive.
            return [
                (
                    address,
                    "Open in " + browser.name,
                    d.prefs["browser"],
                    browser.icon,
                    partial(d.browse, address),
                )
            ]

        def include(name, sub, key, art, action, category):
            if self.scope and category != self.scope:
                return
            normalized = name.casefold()
            if not all(word in normalized for word in query.split()):
                return
            score = (
                normalized != query,
                not normalized.startswith(query),
                category == "Files",
                normalized,
            )
            choices.append((score, (name, sub, key, art, action)))

        for key, app in d.apps.items():
            if key not in ("search", "apps"):
                include(
                    app.name,
                    "Application",
                    key,
                    app.icon,
                    partial(d.open, key),
                    "Applications",
                )
        for name, action in [
            ("Show All Windows" if d.hidden else "Show Desktop", d.show_desktop),
            ("Open Applications", partial(d.open, "apps")),
            ("Clean Up Desktop", d.canvas.arrange),
            (
                "Turn Off Dark Mode" if d.prefs["dark"] else "Turn On Dark Mode",
                partial(d.set_pref, "dark", not d.prefs["dark"]),
            ),
            (
                "Hide Desktop Icons" if d.prefs["desktop"] else "Show Desktop Icons",
                partial(d.set_pref, "desktop", not d.prefs["desktop"]),
            ),
            ("Change Wallpaper", partial(d.open_settings, "wallpaper")),
        ]:
            include(name, "Action", "", "system-run", action, "Actions")
        for vid, view in d.views.items():
            title = view.get("name") or view.get("app_id") or "Window"
            include(
                "Switch to " + title,
                "Window",
                "",
                "preferences-system-windows",
                partial(d.focus, vid),
                "Actions",
            )
        if self.scope in (None, "Files"):
            if self.files is None:
                self.files = False
                self.background(
                    lambda: file_list([Path.home() / folder for folder in FOLDERS]),
                    self.scanned,
                )
            for path in self.files or []:
                include(
                    path.name,
                    "Quick Look   ·   " + str(path.parent),
                    "",
                    "text-x-generic",
                    partial(preview, d, path),
                    "Files",
                )
        choices.sort(key=lambda t: t[0])
        return [item for _, item in choices[:60]]

    def refresh(self, *_):
        if self.closed:
            return
        query = self.entry.get_text().strip().casefold()
        for name, button in self.filters.items():
            style = button.get_style_context()
            if name == self.scope:
                style.add_class("selected")
            else:
                style.remove_class("selected")
        self.entry.set_placeholder_text(self.scope or "Spotlight Search")
        for row in self.list.get_children():
            row.destroy()
        self.match = []
        if not query and not self.scope:
            self.scroll.hide()
            return
        for title, sub, key, art, action in self.results(query):
            row = Gtk.Box(spacing=12, margin=7)
            row.pack_start(
                Gtk.Image.new_from_pixbuf(icon(key, art, 36)), False, False, 0
            )
            row.pack_start(name_label(title, "match"), True, True, 0)
            detail = name_label(sub, "muted")
            detail.set_max_width_chars(23)
            row.pack_start(detail, False, False, 0)
            self.list.add(row)
            self.match.append(action)
        if self.match:
            self.list.select_row(self.list.get_row_at_index(0))
        else:
            self.list.add(
                Gtk.Label(
                    label="Searching…" if self.files is False else "No Results",
                    margin=16,
                )
            )
        self.list.show_all()
        self.scroll.show()
