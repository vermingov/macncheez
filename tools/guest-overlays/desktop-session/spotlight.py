# SPDX-License-Identifier: GPL-3.0-or-later
"""Keyboard-first search overlay for applications, files and desktop actions."""

from functools import partial

from gi.repository import Gdk, GLib, Gtk, Pango
from gi.repository import GtkLayerShell as Layer

from apps import HOME, web_address
from art import icon
from surface import TARGETS
from documents import FOLDERS, file_list, preview


def name_label(title, style):
    result = Gtk.Label(label=title, xalign=0)
    result.set_ellipsize(Pango.EllipsizeMode.MIDDLE)
    result.get_style_context().add_class(style)
    return result


def category(key, app):
    group = app.category
    if isinstance(group, str) and group.startswith("public.app-category."):
        group = group.rsplit(".", 1)[-1]
        if group.endswith("games"):
            return "Games"
        if group == "developer-tools":
            return "Developer"
        if group in ("productivity", "business", "finance"):
            return "Productivity"
        if group == "utilities":
            return "Utilities"
    if key == "roblox" or app.icon == "chess":
        return "Games"
    if app.icon in ("utilities-terminal", "utilities-log-viewer"):
        return "Developer"
    if key in ("store", "settings") or app.icon in (
        "system-file-manager", "preferences-system", "accessories-calculator"
    ):
        return "Utilities"
    return "Other"


class Apps(Gtk.Box):
    """Spotlight's apps view. Keep the text entry focused while browsing."""

    def __init__(self, search, width, height):
        super().__init__(orientation=Gtk.Orientation.VERTICAL, spacing=8)
        self.search = search
        self.set_name("apps-browser")
        self.set_no_show_all(True)
        self.selected = 0
        self.keys = []
        self.tiles = []
        self.group = "All"
        self.pictures = {}
        self.columns = max(2, min(6, (width - 100) // 105))
        bar = Gtk.Box(spacing=4)
        self.pack_start(bar, False, False, 0)
        self.tabs = Gtk.Box(spacing=2)
        tabs = Gtk.ScrolledWindow()
        tabs.set_policy(Gtk.PolicyType.AUTOMATIC, Gtk.PolicyType.NEVER)
        tabs.add(self.tabs)
        bar.pack_start(tabs, True, True, 0)
        self.views = {}
        self.listing = False
        for mode, title, symbol in (
            (False, "Grid", "view-grid-symbolic"),
            (True, "List", "view-list-symbolic"),
        ):
            button = Gtk.Button(can_focus=False, tooltip_text=title)
            button.add(Gtk.Image.new_from_icon_name(symbol, Gtk.IconSize.MENU))
            button.connect("clicked", self.view, mode)
            self.views[mode] = button
            bar.pack_start(button, False, False, 0)
        self.scroll = Gtk.ScrolledWindow()
        self.scroll.set_policy(Gtk.PolicyType.NEVER, Gtk.PolicyType.AUTOMATIC)
        self.available = max(90, min(438, height - 280))
        self.pack_start(self.scroll, True, True, 0)
        self.grid = Gtk.Grid(column_homogeneous=True, column_spacing=4, row_spacing=4)
        self.grid.set_valign(Gtk.Align.START)
        self.scroll.add(self.grid)

    def view(self, _, listing):
        self.listing = listing
        self.search.refresh()

    def change(self, _, group):
        self.group = group
        self.search.refresh()

    @staticmethod
    def mark(button, selected):
        style = button.get_style_context()
        if selected:
            style.add_class("selected")
        else:
            style.remove_class("selected")

    def refresh(self, query):
        desktop = self.search.desktop
        choices = [
            (key, app, category(key, app))
            for key, app in desktop.apps.items()
            if key not in ("search", "apps")
        ]
        groups = ["All"] + sorted({group for _, _, group in choices})
        if self.group not in groups:
            self.group = "All"
        for tab in self.tabs.get_children():
            tab.destroy()
        for group in groups:
            tab = Gtk.Button(label=group, can_focus=False)
            tab.connect("clicked", self.change, group)
            self.mark(tab, self.group == group)
            self.tabs.pack_start(tab, False, False, 0)
        for mode, button in self.views.items():
            self.mark(button, mode == self.listing)
        self.selected = 0
        self.keys.clear()
        self.tiles.clear()
        for tile in self.grid.get_children():
            tile.destroy()
        self.scroll.get_vadjustment().set_value(0)
        self.stride = 1 if self.listing else self.columns
        rows = (len(choices) + self.stride - 1) // self.stride
        # Keep the panel stable while typing, even when just one tile matches.
        natural = min(332, rows * 56 - 4) if self.listing else rows * 108 - 4
        self.scroll.set_size_request(-1, min(self.available, max(152, natural)))
        size = 34 if self.listing else 60
        choices.sort(key=lambda t: (
            t[1].name.casefold() != query,
            not t[1].name.casefold().startswith(query), t[1].name.casefold()
        ))
        for key, app, group in choices:
            if self.group not in ("All", group) or not all(
                word in app.name.casefold() for word in query.split()
            ):
                continue
            index = len(self.keys)
            self.keys.append(key)
            tile = Gtk.Button(can_focus=False, tooltip_text=app.name + " · " + app.note)
            tile.get_style_context().add_class("app-cell")
            tile.get_accessible().set_name(app.name)
            tile.connect("clicked", self.run, index)
            desktop.canvas.source(tile, key, activate=partial(self.run, None, index))
            tile.connect("drag-begin", self.search.drag, True)
            tile.connect("drag-end", self.search.drag, False)
            content = Gtk.Box(
                orientation=Gtk.Orientation.HORIZONTAL if self.listing else Gtk.Orientation.VERTICAL,
                spacing=8,
            )
            tile.add(content)
            art = (key, app.icon, size)
            if art not in self.pictures:
                self.pictures[art] = icon(*art)
            content.pack_start(Gtk.Image.new_from_pixbuf(self.pictures[art]), False, False, 0)
            title = name_label(app.name, "app-name")
            title.set_max_width_chars(32 if self.listing else 12)
            title.set_xalign(0 if self.listing else 0.5)
            title.set_ellipsize(Pango.EllipsizeMode.END)
            content.pack_start(title, True, True, 0)
            if self.listing:
                content.pack_end(name_label(group, "muted"), False, False, 0)
            self.grid.attach(tile, index % self.stride, index // self.stride, 1, 1)
            self.tiles.append(tile)
        if not self.keys:
            self.grid.attach(Gtk.Label(label="No Applications Found", margin=24), 0, 0, 1, 1)
        else:
            self.mark(self.tiles[0], True)
            if len(self.tiles) < self.stride:
                self.grid.attach(Gtk.Box(), self.stride - 1, 0, 1, 1)
        for child in self.get_children():
            child.show_all()
        self.show()

    def move(self, delta):
        if not self.tiles:
            return
        self.mark(self.tiles[self.selected], False)
        self.selected = max(0, min(len(self.tiles) - 1, self.selected + delta))
        tile = self.tiles[self.selected]
        self.mark(tile, True)
        a = tile.get_allocation()
        self.scroll.get_vadjustment().clamp_page(a.y, a.y + a.height)

    def run(self, _, index=None):
        if self.keys:
            key = self.keys[self.selected if index is None else index]
            self.search.window.destroy()
            GLib.idle_add(lambda: (self.search.desktop.open(key), False)[1])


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
        outside.drag_dest_set(Gtk.DestDefaults.ALL, TARGETS, Gdk.DragAction.COPY)
        outside.connect("drag-data-received", self.drop)
        self.overlay = overlay
        pane = Gtk.Box(
            orientation=Gtk.Orientation.VERTICAL,
            spacing=12,
            halign=Gtk.Align.CENTER,
            valign=Gtk.Align.START,
        )
        width = desktop.back.get_allocated_width()
        height = desktop.back.get_allocated_height()
        self.pane = pane
        self.top = max(26, min(190, height // 7))
        pane.set_margin_top(self.top)
        overlay.add_overlay(pane)
        top = Gtk.Box(spacing=10)
        pane.pack_start(top, False, False, 0)
        self.entry = Gtk.SearchEntry()
        self.entry.set_name("spot-search")
        self.entry.set_width_chars(4)
        self.entry.set_size_request(max(80, min(width - 325, 484)), 60)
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
            symbol = Gtk.Image.new_from_icon_name(art, Gtk.IconSize.LARGE_TOOLBAR)
            symbol.set_pixel_size(26)
            button.add(symbol)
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
        self.apps = Apps(self, width, height)
        pane.pack_start(self.apps, False, False, 0)
        self.window.show_all()
        self.entry.grab_focus()
        self.refresh()
        if desktop.theme.get_property("gtk-enable-animations"):
            self.started = GLib.get_monotonic_time()
            pane.set_opacity(0.7)
            pane.add_tick_callback(self.reveal)

    def reveal(self, pane, clock):
        t = min(1, max(0, clock.get_frame_time() - self.started) / 140000)
        remaining = (1 - t) ** 3
        pane.set_margin_top(self.top + round(7 * remaining))
        pane.set_opacity(1 - 0.3 * remaining)
        return t < 1

    def drag(self, _, ctx, dragging):
        self.overlay.set_overlay_pass_through(self.pane, dragging)
        self.pane.set_opacity(0 if dragging else 1)

    def drop(self, *args):
        self.desktop.canvas.drop(*args)
        GLib.idle_add(self.window.destroy)

    def cleanup(self, *_):
        self.closed = True
        self.desktop.search = None

    def change(self, mode):
        self.scope = mode if mode != self.scope else None
        self.refresh()
        self.entry.grab_focus()

    def key(self, _, event):
        k = event.keyval
        if self.scope == "Applications":
            step = self.apps.stride
            arrows = {Gdk.KEY_Up: -step, Gdk.KEY_Down: step}
            if not self.apps.listing and not self.entry.get_text():
                arrows.update({Gdk.KEY_Left: -1, Gdk.KEY_Right: 1})
            if k in arrows:
                self.apps.move(arrows[k])
                return True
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
        if self.scope == "Applications":
            self.apps.run(None)
            return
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
                    lambda: file_list([HOME / folder for folder in FOLDERS]),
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
        self.entry.set_placeholder_text(
            "Search Apps" if self.scope == "Applications" else self.scope or "Spotlight Search"
        )
        for row in self.list.get_children():
            row.destroy()
        self.match = []
        if self.scope == "Applications":
            self.scroll.hide()
            self.apps.refresh(query)
            return
        self.apps.hide()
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
