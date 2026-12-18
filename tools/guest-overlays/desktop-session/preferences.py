# SPDX-License-Identifier: GPL-3.0-or-later
"""Settings and Control Center share the desktop's preferences, scoped to this session."""

import os
from pathlib import Path

import gi

gi.require_version("Gtk", "3.0")
gi.require_version("Gdk", "3.0")
from gi.repository import Gdk, GLib, GObject, Gtk, Pango

import app_data
import desktop_proxy
from art import PALETTES, svg, wallpaper

COLORS = {
    "Blue": "#146be4",
    "Purple": "#8746bc",
    "Pink": "#cd2e76",
    "Red": "#d13936",
    "Orange": "#b95103",
    "Green": "#138444",
    "Graphite": "#646976",
}

# Page names are stable so context menus can open a specific pane.
PAGES = {
    "accessibility": (
        "Accessibility",
        "preferences-desktop-accessibility-symbolic",
        "display text size larger motion contrast transparency animations",
    ),
    "appearance": (
        "Appearance",
        "display-brightness-symbolic",
        "color accent theme light dark mode",
    ),
    "applications": ("Applications", "view-grid-symbolic", "clear reset app data storage"),
    "desktop": (
        "Desktop & Dock",
        "video-display-symbolic",
        "icon size click wallpaper reveal grid snap shortcuts browser web default",
    ),
    "menu": (
        "Menu Bar",
        "view-more-horizontal-symbolic",
        "clock time 24 hour background transparent",
    ),
    "network": ("Network", "network-wired-symbolic", "proxy socks5 http connect internet"),
    "wallpaper": (
        "Wallpaper",
        "image-x-generic-symbolic",
        "picture photo image background",
    ),
}

# Include only controls local to this desktop. The nested compositor doesn't own
# the host's network, screen brightness or audio devices.
QUICK = {
    "dark": ("Dark Mode", "weather-clear-night-symbolic"),
    "desktop": ("Show Icons", "view-grid-symbolic"),
    "snap": ("Snap to Grid", "view-list-symbolic"),
    "panel_bg": ("Bar Tint", "view-more-horizontal-symbolic"),
    "clock24": ("24-Hour", "alarm-symbolic"),
    "reveal": ("Click to Show", "user-desktop-symbolic"),
    "size": ("Dock Size", None),
    "icon_size": ("Icon Size", None),
}
RANGES = {"size": (36, 72), "icon_size": (40, 80)}


ACCESS = {
    "contrast": "Increase contrast",
    "opaque": "Reduce transparency",
    "large": "Larger text",
    "motion": "Reduce motion",
}
ACCESS_CSS = {
    "opaque": """
        #panel { background: #243856; }
        #panel.backed { background: #101725; }
        #dock { background: #e4edf6; }
        #dock.dark, #pref-center { background: #202c3e; }
        #spot-search, .search-filter:not(.selected), #search-list, #apps-browser { background: @theme_base_color; }
    """,
    "contrast": """
        .pref-group, .entrycard, .pref-side, .pref-row switch, entry, menu, button.primary {
            box-shadow: inset 0 0 0 1px alpha(@theme_fg_color,.6);
        }
        .pref-nav row:selected, button.primary { font-weight: bold; }
        .muted, #pref-center .pref-state { opacity: 1; }
        #panel { background: #172439; }
        #panel.backed { background: #05070b; }
        #pref-center button, #pref-center .pref-scale { border-color: alpha(white,.7); }
        .pref-side entry:focus { box-shadow: inset 0 0 0 2px @theme_selected_bg_color; }
    """,
    "large": """
        label, entry:not(#spot-search), textview, #panel label { font-size: 15px; }
        .title { font-size: 26px; }
        headerbar .title { font-size: 16px; }
        .subtitle, .pref-heading { font-size: 17px; }
        .pref-title { font-size: 19px; }
        #pref-center .pref-key, #pref-center .pref-state, #pref-center button.pref-action label,
        .muted, .tile label { font-size: 14px; }
    """,
}


def apply_theme(desktop):
    """Accent colors only apply to the MacnCheez shell process."""
    if not hasattr(desktop, "_settings_css"):
        desktop._default_motion = desktop.theme.get_property("gtk-enable-animations")
        css = Gtk.CssProvider()
        css.load_from_path(str(Path(__file__).with_suffix(".css")))
        Gtk.StyleContext.add_provider_for_screen(Gdk.Screen.get_default(), css, 810)
        desktop._settings_css = Gtk.CssProvider()
        Gtk.StyleContext.add_provider_for_screen(
            Gdk.Screen.get_default(), desktop._settings_css, 820
        )
    accent = COLORS.get(desktop.prefs.get("accent"), COLORS["Blue"])
    access = frozenset(
        k for k in ACCESS if desktop.prefs["accessibility"].get(k) is True
    )
    if getattr(desktop, "_theme_state", None) == (accent, access):
        return
    desktop._theme_state = (accent, access)
    desktop.theme.set_property(
        "gtk-enable-animations", desktop._default_motion and "motion" not in access
    )
    rules = f"""button.primary, .pref-nav row:selected, switch:checked,
        scale highlight, selection, menuitem:hover, .search-filter.selected {{
            background: {accent}; color: white; text-shadow: none;
        }}
        .pref-selected {{ box-shadow: inset 0 0 0 2px {accent}; }}
        .pref-quick:checked image {{ color: {accent}; }}
        button.primary:hover {{ background: shade({accent},.87); }}
        """
    rules += "".join(css for key, css in ACCESS_CSS.items() if key in access)
    desktop._settings_css.load_from_data(rules.encode())


def sync(desktop):
    """Reflect changes made through menus or other controls without writing them back."""
    apply_theme(desktop)
    for name in ("_settings_view", "_quick_view"):
        view = getattr(desktop, name, None)
        if view:
            view.update()


def _style(widget, name):
    widget.get_style_context().add_class(name)
    return widget


def _selected(widget, selected):
    context = widget.get_style_context()
    if selected:
        context.add_class("pref-selected")
    else:
        context.remove_class("pref-selected")


def _box(vertical=False, spacing=0, **kwargs):
    return Gtk.Box(
        orientation=Gtk.Orientation.VERTICAL
        if vertical
        else Gtk.Orientation.HORIZONTAL,
        spacing=spacing,
        **kwargs,
    )


def _label(text, style=None, **kwargs):
    widget = Gtk.Label(label=text, xalign=0, **kwargs)
    return _style(widget, style) if style else widget


def _button(content, action, style="flat", name=None):
    item = _style(Gtk.Button(), style)
    item.add(_label(content) if isinstance(content, str) else content)
    if name:
        item.get_accessible().set_name(name)
        item.set_tooltip_text(name)
    item.connect("clicked", lambda *_: action())
    return item


def _symbol(name):
    return Gtk.Image.new_from_icon_name(name, Gtk.IconSize.MENU)


def _group(parent, *rows):
    section = _style(_box(True), "pref-group")
    for pos, (text, control) in enumerate(rows):
        if pos:
            section.add(Gtk.Separator())
        row = _style(_box(spacing=10), "pref-row")
        row.add(_label(text, hexpand=True))
        row.add(control)
        control.get_accessible().set_name(text)
        section.add(row)
    parent.add(section)


class _Bindings:
    def __init__(self, desktop):
        self.desktop = desktop
        self.prefs = desktop.prefs
        self.readers = []

    def update(self):
        for reader in self.readers:
            reader()

    def change(self, key, value):
        if self.prefs[key] == value:
            return
        if key == "icon_size":
            self.desktop.canvas.size(value)
        else:
            self.desktop.set_pref(key, value)

    def toggle(self, key):
        switch = Gtk.Switch(valign=Gtk.Align.CENTER)

        def refresh():
            value = (
                self.prefs["accessibility"].get(key) is True
                if key in ACCESS
                else self.prefs[key]
            )
            switch.set_active(value)

        def changed(widget, _):
            value = widget.get_active()
            if key in ACCESS:
                self.change(
                    "accessibility", {**self.prefs["accessibility"], key: value}
                )
            else:
                self.change(key, value)

        self.readers.append(refresh)
        switch.connect("notify::active", changed)
        return switch

    def slider(self, key):
        row = _box(spacing=8)
        scale = Gtk.Scale.new_with_range(Gtk.Orientation.HORIZONTAL, *RANGES[key], 2)
        scale.set_draw_value(False)
        scale.set_size_request(148, -1)
        scale.get_accessible().set_name(QUICK[key][0])
        value = _label("", "muted", width_chars=5)
        row.pack_start(scale, True, True, 0)
        row.add(value)

        def refresh():
            scale.set_value(self.prefs[key])
            value.set_text(f"{self.prefs[key]} px")

        self.readers.append(refresh)
        scale.connect("value-changed", lambda w: self.change(key, round(w.get_value())))
        return row

    def choice(self, key, value, content, name):
        item = _button(content, lambda: self.change(key, value), "pref-choice", name)
        self.readers.append(lambda: _selected(item, self.prefs[key] == value))
        return item


def _accessibility(view, body):
    body.add(_label("Display", "pref-heading"))
    _group(
        body,
        *[
            (label, view.toggle(key))
            for key, label in ACCESS.items()
            if key != "motion"
        ],
    )
    body.add(_label("Motion", "pref-heading"))
    _group(body, (ACCESS["motion"], view.toggle("motion")))
    body.add(
        _label(
            "These options apply to MacnCheez Desktop. Individual apps can have their own accessibility settings.",
            "muted",
            wrap=True,
        )
    )


def _appearance(view, body):
    modes = _box(spacing=8)
    for dark, name in [(False, "Light"), (True, "Dark")]:
        group = _box(True, 3)
        color = "#222533" if dark else "#ffffff"
        bar = "#0f1633" if dark else "#238cf1"
        preview = svg(
            f"""<svg xmlns="http://www.w3.org/2000/svg" width="82" height="52">
            <rect width="82" height="52" rx="8" fill="{bar}"/>
            <path d="M0 39Q39 0 82 15V37Q38 21 0 51Z" fill="#68d5e0" opacity=".55"/>
            <rect x="18" y="12" width="59" height="35" rx="6" fill="{color}"/>
            <circle cx="25" cy="18" r="2" fill="#ff605c"/>
            <circle cx="31" cy="18" r="2" fill="#ffbd44"/>
            <circle cx="37" cy="18" r="2" fill="#28c840"/>
            <rect x="23" y="26" width="48" height="5" rx="2" fill="#808da3" opacity=".45"/>
            <rect x="23" y="35" width="28" height="5" rx="2" fill="#808da3" opacity=".45"/>
            </svg>""",
            82,
            52,
        )
        group.add(view.choice("dark", dark, Gtk.Image.new_from_pixbuf(preview), name))
        group.add(Gtk.Label(label=name))
        modes.add(group)
    _group(body, ("Appearance", modes))
    body.add(_label("Theme", "pref-heading"))
    colors = _box(spacing=4)
    for name, color in COLORS.items():
        dot = svg(
            f'<svg xmlns="http://www.w3.org/2000/svg" width="22" height="22"><circle cx="11" cy="11" r="11" fill="{color}"/></svg>',
            22,
            22,
        )
        item = view.choice("accent", name, Gtk.Image.new_from_pixbuf(dot), name)
        colors.add(_style(item, "pref-swatch"))
    _group(body, ("Color", colors))
    body.add(
        _label(
            "The theme applies to the MacnCheez desktop and its controls.",
            "muted",
            wrap=True,
        )
    )


def _desktop(view, body):
    body.add(_label("Dock", "pref-heading"))
    _group(body, ("Size", view.slider("size")))
    browsers = [
        (k, app.name) for k, app in view.desktop.apps.items() if app.handles_web
    ]
    if browsers:
        body.add(_label("Windows", "pref-heading"))
        picker = Gtk.ComboBoxText()
        for key, name in sorted(browsers, key=lambda row: row[1].casefold()):
            picker.append(key, name)
        picker.set_active_id(view.prefs["browser"])
        picker.connect("changed", lambda w: view.change("browser", w.get_active_id()))
        _group(body, ("Default web browser", picker))
    body.add(_label("Desktop", "pref-heading"))
    _group(
        body,
        ("Show desktop icons", view.toggle("desktop")),
        ("Icon size", view.slider("icon_size")),
        ("Snap to grid", view.toggle("snap")),
        ("Click wallpaper to show desktop", view.toggle("reveal")),
    )


def _menu(view, body):
    _group(body, ("Show menu bar background", view.toggle("panel_bg")))
    body.add(_label("Clock", "pref-heading"))
    clock = _label("")
    view.desktop.clock.bind_property(
        "label", clock, "label", GObject.BindingFlags.SYNC_CREATE
    )
    _group(body, ("Use a 24-hour clock", view.toggle("clock24")), ("Preview", clock))


def _wallpaper(view, body):
    current = _box(spacing=16)
    preview = Gtk.Image()
    current.add(preview)
    info = _box(True, 8, valign=Gtk.Align.CENTER)
    name = _label(
        "", "pref-heading", max_width_chars=20, ellipsize=Pango.EllipsizeMode.MIDDLE
    )
    info.add(name)

    def choose():
        filename = view.desktop.choose("Choose Wallpaper")
        if filename:
            view.change("wallpaper", filename)

    info.add(_button("Choose Photo…", choose, "primary"))
    current.add(info)
    body.add(current)
    body.add(_label("Wallpapers", "pref-heading"))
    gallery = Gtk.FlowBox(
        selection_mode=Gtk.SelectionMode.NONE,
        homogeneous=True,
        min_children_per_line=1,
        max_children_per_line=3,
        row_spacing=12,
        column_spacing=6,
        valign=Gtk.Align.START,
    )
    for item in PALETTES:
        tile = _box(True, 5)
        image = Gtk.Image.new_from_pixbuf(wallpaper(item, 118, 74))
        tile.add(view.choice("wallpaper", item, image, item))
        tile.add(Gtk.Label(label=item))
        gallery.add(tile)
    body.add(gallery)

    def refresh():
        value = view.prefs["wallpaper"]
        if name.get_tooltip_text() != value:
            preview.set_from_pixbuf(wallpaper(value, 208, 130))
            name.set_text(Path(value).name)
            name.set_tooltip_text(value)

    view.readers.append(refresh)


def _note(text=""):
    return _label(text, wrap=True, max_width_chars=44, selectable=True)


def _network(view, body):
    live = os.environ.get(desktop_proxy.ACTIVE, "")
    body.add(_label("Desktop proxy", "pref-heading"))
    body.add(_note("This session uses " + (live or "direct networking") + "."))
    mode = Gtk.ComboBoxText()
    for key, name in (("off", "Off"), ("http", "HTTP CONNECT"), ("socks5", "SOCKS5")):
        mode.append(key, name)
    address = Gtk.Entry(placeholder_text="127.0.0.1:1080", max_length=300, width_chars=21)
    status = _note()

    def update(*_):
        address.set_sensitive(mode.get_active_id() != "off")
        status.set_text("")

    def save():
        scheme = mode.get_active_id()
        value = "" if scheme == "off" else scheme + "://" + address.get_text().strip()
        try:
            desktop_proxy.save_config(value)
        except (OSError, ValueError) as exc:
            status.set_text(str(exc))
            return
        status.set_text("Saved. Quit and reopen MacnCheez Desktop to apply."
                        if value != live else "Saved. This setting is already active.")

    mode.connect("changed", update)
    address.connect("changed", update)
    mode.set_active_id("off")
    try:
        value = desktop_proxy.read_config()
        if value:
            scheme, host = value.split("://", 1)
            mode.set_active_id(scheme)
            address.set_text(host)
    except (OSError, ValueError) as exc:
        status.set_text(str(exc))
    _group(body, ("Type", mode), ("Host and port", address))
    body.add(_note("Routes Desktop and the apps you open inside it. Linux and standalone "
                   "launches keep their own network. Use a proxy without credentials."))
    body.add(_note("HTTP CONNECT handles TCP only. Games may require a SOCKS5 server "
                   "with UDP support. If the proxy stops, connections fail."))
    body.add(_button("Save", save, "suggested-action", "Save proxy"))
    body.add(status)


def _applications(view, body):
    desktop = view.desktop
    body.add(_label("App data", "pref-heading"))
    body.add(_note("Quit the app first. Clearing its private Library data removes local "
                   "settings, caches, sign-ins and app databases. This can erase unsynced work."))
    body.add(_note("Keeps the app, documents, downloads and Linux files. Standalone "
                   "launches that share this profile are affected too."))
    choices = Gtk.ComboBoxText()
    _group(body, ("Application", choices))
    clear = _button("Clear App Data…", lambda: desktop.clear_app_data(choices.get_active_id()),
                    "destructive-action", "Clear App Data")
    body.add(clear)

    def refresh():
        previous = choices.get_active_id()
        choices.remove_all()
        for key, app in sorted(desktop.apps.items(), key=lambda item: item[1].name.casefold()):
            if app_data.available(key, app):
                choices.append(key, app.name)
        if previous:
            choices.set_active_id(previous)
        clear.set_sensitive(choices.get_active_id() is not None)

    choices.connect("changed", lambda w: clear.set_sensitive(w.get_active_id() is not None))
    view.refresh_apps = refresh
    refresh()


def settings(desktop, page=None):
    """Open or navigate the settings window."""
    if "settings" in desktop.internal:
        desktop.open("settings")
        if page in PAGES:
            desktop._settings_view.navigate(page)
        return
    window, content = desktop.window("settings", 716, 514)
    _style(window, "pref-window")
    content.set_margin_bottom(10)
    content.set_margin_start(10)
    content.set_margin_end(10)
    view = desktop._settings_view = _Bindings(desktop)
    split = _box(spacing=12)
    content.pack_start(split, True, True, 0)
    nav = _style(_box(True, 10, width_request=200), "pref-side")
    search = Gtk.SearchEntry(placeholder_text="Search", width_chars=12)
    nav.add(search)
    sidebar = _style(Gtk.ListBox(selection_mode=Gtk.SelectionMode.SINGLE), "pref-nav")
    nav.add(sidebar)
    split.add(nav)
    rows = {}
    for key, (title, symbol, _) in PAGES.items():
        row = rows[key] = Gtk.ListBoxRow()
        line = _box(spacing=7)
        icon = _style(_symbol(symbol), "pref-symbol")
        icon.set_name("pref-" + key)
        line.add(icon)
        line.add(_label(title))
        row.add(line)
        sidebar.add(row)
    stack = Gtk.Stack(transition_type=Gtk.StackTransitionType.CROSSFADE, transition_duration=140)
    split.pack_start(stack, True, True, 0)
    for key, render in [
        ("accessibility", _accessibility),
        ("appearance", _appearance),
        ("applications", _applications),
        ("desktop", _desktop),
        ("menu", _menu),
        ("network", _network),
        ("wallpaper", _wallpaper),
    ]:
        scroll = Gtk.ScrolledWindow()
        scroll.set_policy(Gtk.PolicyType.NEVER, Gtk.PolicyType.AUTOMATIC)
        body = _box(True, 12, margin=12)
        body.add(_label(PAGES[key][0], "pref-title"))
        render(view, body)
        scroll.add(body)
        stack.add_named(scroll, key)
    stack.add_named(Gtk.Label(label="No matching settings"), "empty")

    def navigate(key):
        search.set_text("")
        sidebar.select_row(rows[key])
        stack.set_visible_child_name(key)

    def filtered(*_):
        query = search.get_text().casefold().split()
        matches = []
        for key, (title, _, keywords) in PAGES.items():
            text = title.casefold() + " " + keywords
            visible = all(word in text for word in query)
            rows[key].set_visible(visible)
            if visible:
                matches.append(key)
        if not matches:
            stack.set_visible_child_name("empty")
            sidebar.unselect_all()
        elif stack.get_visible_child_name() == "empty" or query:
            best = max(
                matches,
                key=lambda k: sum(word in PAGES[k][0].casefold() for word in query),
            )
            sidebar.select_row(rows[best])

    def selected(_, row):
        if row:
            stack.set_visible_child_name(
                next(k for k, item in rows.items() if item is row)
            )

    def find(_, event):
        if event.state & (
            Gdk.ModifierType.CONTROL_MASK
            | Gdk.ModifierType.META_MASK
            | Gdk.ModifierType.SUPER_MASK
        ) and event.keyval in (Gdk.KEY_f, Gdk.KEY_F):
            search.grab_focus()
            search.select_region(0, -1)
            return True
        return False

    view.navigate = navigate
    window.connect("key-press-event", find)
    sidebar.connect("row-selected", selected)
    search.connect("changed", filtered)
    search.connect("activate", lambda *_: sidebar.grab_focus())
    window.connect("destroy", lambda *_: setattr(desktop, "_settings_view", None))
    view.update()
    window.show_all()
    navigate(page if page in PAGES else "appearance")


def control_center(desktop, trigger):
    """Show one panel of local shortcuts at the menu bar button."""
    popover = Gtk.Popover.new(trigger)
    popover.set_position(Gtk.PositionType.BOTTOM)
    popover.set_constrain_to(Gtk.PopoverConstraint.NONE)
    popover.set_name("pref-center")
    container = _box(True, 10, margin=8, width_request=296)
    popover.add(container)

    def build(editing=False):
        for child in container.get_children():
            child.destroy()
        view = desktop._quick_view = _Bindings(desktop)
        controls = [key for key in QUICK if key in desktop.prefs["controls"]]

        def edit(key):
            if key in controls:
                controls.remove(key)
            else:
                controls.append(key)
            desktop.set_pref("controls", controls.copy())
            build(True)

        def toggle(key):
            name, symbol = QUICK[key]
            line = _box(spacing=7)
            line.add(_symbol(symbol))
            title = _box(True, 1)
            title.add(_label(name, "pref-key"))
            state = _label("", "pref-state")
            title.add(state)
            line.add(title)
            item = _style(Gtk.ToggleButton(), "pref-quick")
            item.add(line)
            hint = {
                "panel_bg": "Show menu bar background",
                "reveal": "Click wallpaper to show desktop",
                "clock24": "Use a 24-hour clock",
                "desktop": "Show desktop icons",
                "snap": "Snap desktop icons to grid",
            }.get(key, name)
            item.get_accessible().set_name(hint)
            item.set_tooltip_text(hint)
            item.connect("toggled", lambda w: view.change(key, w.get_active()))

            def refresh():
                item.set_active(view.prefs[key])
                state.set_text("On" if view.prefs[key] else "Off")

            view.readers.append(refresh)
            return item

        tiles = Gtk.Grid(column_spacing=8, row_spacing=8, column_homogeneous=True)
        container.add(tiles)
        count = 0
        for key in QUICK if editing else controls:
            name, _ = QUICK[key]
            if editing:
                item = _button(
                    ("−  " if key in controls else "+  ") + name,
                    lambda k=key: edit(k),
                    "pref-quick",
                )
            elif key in RANGES:
                row = _style(_box(True), "pref-scale")
                row.add(_label(name, "pref-key"))
                row.add(view.slider(key))
                container.add(row)
                continue
            else:
                item = toggle(key)
            tiles.attach(item, count % 2, count // 2, 1, 1)
            count += 1
        if not controls and not editing:
            container.add(Gtk.Label(label="Choose controls with Edit Controls."))
        footer = _box(spacing=6)
        footer.add(
            _button(
                "Done" if editing else "Edit Controls",
                lambda: build(not editing),
                "pref-action",
            )
        )
        footer.pack_end(
            _button("System Settings…", open_settings, "pref-action"), False, False, 0
        )
        container.add(footer)
        view.update()
        container.show_all()

    def open_settings():
        popover.popdown()
        desktop.open("settings")

    def closed(*_):
        desktop._quick_view = None
        GLib.idle_add(popover.destroy)

    popover.connect("closed", closed)
    build()
    popover.popup()
    return popover
