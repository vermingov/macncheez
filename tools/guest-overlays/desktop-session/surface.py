# SPDX-License-Identifier: GPL-3.0-or-later
"""Interactive desktop layer. Application aliases are local to this desktop."""

import math

import gi

gi.require_version("PangoCairo", "1.0")
from gi.repository import Gdk, GLib, Gtk, Pango, PangoCairo

import preferences
from apps import FINDER
from art import icon
from layout import Layout, bounded

TARGET = "application/x-macncheez-shortcut"
TARGETS = [Gtk.TargetEntry.new(TARGET, Gtk.TargetFlags.SAME_APP, 1)]
MODIFIERS = (
    Gdk.ModifierType.CONTROL_MASK
    | Gdk.ModifierType.SUPER_MASK
    | Gdk.ModifierType.META_MASK
)


def context(widget, event, actions):
    menu = Gtk.Menu()
    for item in actions:
        if item is None:
            menu.append(Gtk.SeparatorMenuItem())
        else:
            title, action = item
            entry = Gtk.MenuItem(label=title)
            entry.connect("activate", lambda _, fn=action: fn())
            menu.append(entry)
    menu.attach_to_widget(widget, None)
    menu.connect("selection-done", lambda m: GLib.idle_add(m.destroy))
    menu.show_all()
    menu.popup_at_pointer(event)


def rounded(cr, x, y, w, h, r):
    cr.new_sub_path()
    for i, (a, b) in enumerate(
        ((x + w - r, y + r), (x + w - r, y + h - r), (x + r, y + h - r), (x + r, y + r))
    ):
        cr.arc(a, b, r, (i - 1) * math.pi / 2, i * math.pi / 2)
    cr.close_path()


class Surface(Gtk.DrawingArea):
    def __init__(self, desktop):
        super().__init__()
        self.desktop = desktop
        prefs = desktop.prefs
        self.blank_start = None
        self.model = Layout(
            [k for k in prefs["shortcuts"] if isinstance(k, str) and k in desktop.apps],
            prefs["positions"],
            bounded(prefs["icon_size"], 40, 80),
        )
        self.images = {}
        self.set_can_focus(True)
        self.add_events(
            Gdk.EventMask.BUTTON_PRESS_MASK
            | Gdk.EventMask.BUTTON_RELEASE_MASK
            | Gdk.EventMask.BUTTON1_MOTION_MASK
            | Gdk.EventMask.KEY_PRESS_MASK
        )
        self.connect("draw", self.draw_desktop)
        self.connect("button-press-event", self.press)
        self.connect("button-release-event", self.release)
        self.connect("motion-notify-event", self.motion)
        self.connect("key-press-event", self.key)
        self.connect("grab-broken-event", self.cancel)
        self.drag_dest_set(Gtk.DestDefaults.ALL, TARGETS, Gdk.DragAction.COPY)
        self.connect("drag-data-received", self.drop)

    def resize_layout(self):
        dock = getattr(self.desktop, "dock", None)
        bottom = max(60, dock.get_allocated_height()) + 10 if dock else 86
        self.model.resize(
            self.get_allocated_width(), self.get_allocated_height(), bottom
        )

    def save(self):
        m = self.model
        self.desktop.prefs.update(positions=m.saved, shortcuts=m.keys, icon_size=m.size)
        self.desktop.write_prefs()
        preferences.sync(self.desktop)
        self.queue_draw()

    def pin(self, key, at=None):
        if key not in self.desktop.apps:
            return
        m = self.model
        self.resize_layout()
        if key not in m.keys:
            if len(m.keys) >= m.cols * m.rows:
                self.desktop.message(
                    "Desktop is full", "Make more room by reducing the icon size."
                )
                return
            m.keys.append(key)
        m.selection = {key}
        m.cancel()
        if at:
            x, y = at
            pos = (
                bounded(x - m.w // 2, m.left, m.right),
                bounded(y - m.h // 2, m.top, m.bottom),
            )
            m.points.pop(key, None)
            m.saved[key] = m.points[key] = pos if m.clear(pos) else m.free(pos)
        elif key not in m.points:
            m.saved[key] = m.points[key] = next(
                (p for p in m.cells() if m.clear(p)), m.free((m.right, m.top))
            )
        if not self.desktop.prefs["desktop"]:
            self.desktop.set_pref("desktop", True)
        self.save()

    def remove(self):
        m = self.model
        m.cancel()
        for key in m.selection:
            m.keys.remove(key)
            m.saved.pop(key, None)
            m.points.pop(key, None)
        m.selection.clear()
        self.save()

    def source(self, widget, key, dock=False, activate=None):
        widget.drag_source_set(
            Gdk.ModifierType.BUTTON1_MASK, TARGETS, Gdk.DragAction.COPY
        )
        widget.drag_source_set_icon_pixbuf(icon(key, self.desktop.apps[key].icon, 52))
        widget.connect(
            "drag-data-get",
            lambda w, ctx, data, *_: data.set(data.get_target(), 8, key.encode()),
        )

        if dock:

            def reorder(_, ctx, x, y, data, info, stamp):
                source = (data.get_data() or b"").decode(errors="replace")
                GLib.idle_add(self.desktop.change_dock, source, key)

            widget.drag_dest_set(Gtk.DestDefaults.ALL, TARGETS, Gdk.DragAction.COPY)
            widget.connect("drag-data-received", reorder)

        def popup(_, event):
            if event.button != 3:
                return False
            actions = [
                ("Open", activate or (lambda: self.desktop.open(key))),
                None,
                ("Add to Desktop", lambda: self.pin(key)),
            ]
            if key in self.model.keys:

                def remove_key():
                    self.model.selection = {key}
                    self.remove()

                actions[-1] = ("Remove from Desktop", remove_key)
            if key != FINDER:
                pinned = key in self.desktop.dock_keys()
                actions.append(
                    (
                        "Remove from Dock" if pinned else "Keep in Dock",
                        lambda: GLib.idle_add(
                            self.desktop.change_dock, key, None, pinned
                        ),
                    )
                )
            for vid, owner in self.desktop.owners.items():
                if owner == key:
                    name = (
                        self.desktop.views[vid].get("name")
                        or self.desktop.apps[key].name
                    )
                    actions.append((name[:44], lambda i=vid: self.desktop.focus(i)))
            if (
                dock
                and key in self.desktop.running
                and key != "roblox"
                and key in self.desktop.apps
                and self.desktop.apps[key].kind == "macOS"
            ):
                actions.extend([None, ("Quit", lambda: self.desktop.quit_app(key))])
            context(widget, event, actions)
            return True

        widget.connect("button-press-event", popup)
        return widget

    def drop(self, widget, ctx, x, y, data, info, stamp):
        key = (data.get_data() or b"").decode(errors="replace")
        if key in self.desktop.apps:
            self.pin(key, (x, y))

    def select_all(self):
        if not self.desktop.prefs["desktop"]:
            return
        self.model.selection = set(self.model.keys)
        self.queue_draw()

    def open_selection(self):
        for k in self.model.keys.copy():
            if k in self.model.selection and k in self.desktop.apps:
                self.desktop.open(k)

    def arrange(self, sort=False):
        if sort:
            self.model.keys.sort(key=lambda k: self.desktop.apps[k].name.casefold())
        self.model.clean_up()
        self.save()

    def size(self, n):
        self.model.size = n
        self.resize_layout()
        self.save()

    def menu(self, event, key):
        d, m = self.desktop, self.model
        if key:
            if key not in m.selection:
                m.selection = {key}
            actions = [
                ("Open", self.open_selection),
                None,
                ("Remove from Desktop", self.remove),
            ]
        else:
            prefs = d.prefs
            actions = [
                ("Applications", lambda: d.open("apps")),
                ("Show All Windows" if d.hidden else "Show Desktop", d.show_desktop),
                None,
                ("Select All", self.select_all),
                ("Clean Up", self.arrange),
                ("Sort by Name", lambda: self.arrange(True)),
                (
                    "✓  Snap to Grid" if prefs["snap"] else "Snap to Grid",
                    lambda: d.set_pref("snap", not prefs["snap"]),
                ),
                None,
            ]
            for name, size in [
                ("Small Icons", 40),
                ("Medium Icons", 56),
                ("Large Icons", 76),
            ]:
                actions.append(
                    (
                        ("✓  " if size == m.size else "") + name,
                        lambda s=size: self.size(s),
                    )
                )
            actions.extend(
                [None, ("Change Wallpaper…", lambda: d.open_settings("wallpaper"))]
            )
        self.queue_draw()
        context(self, event, actions)

    def press(self, _, event):
        self.grab_focus()
        d, m = self.desktop, self.model
        key = m.hit(event.x, event.y) if d.prefs["desktop"] else None
        if event.button == 3:
            self.menu(event, key)
            return True
        if event.button != 1:
            return False
        if event.type == Gdk.EventType.DOUBLE_BUTTON_PRESS and key:
            m.cancel()
            self.desktop.open(key)
        elif event.type == Gdk.EventType.BUTTON_PRESS:
            if d.prefs["desktop"]:
                m.press(
                    event.x,
                    event.y,
                    bool(event.state & (MODIFIERS | Gdk.ModifierType.SHIFT_MASK)),
                )
            else:
                self.blank_start = (event.x, event.y)
                m.selection.clear()
        self.queue_draw()
        return True

    def motion(self, _, event):
        if self.model.start is not None:
            self.model.motion(event.x, event.y)
            self.queue_draw()
        return True

    def release(self, _, event):
        if event.button != 1:
            return False
        if self.blank_start is not None:
            start, self.blank_start = self.blank_start, None
            if (
                math.dist(start, (event.x, event.y)) < 4
                and self.desktop.prefs["reveal"]
            ):
                self.desktop.show_desktop()
            return True
        m = self.model
        m.motion(event.x, event.y)
        empty = (
            m.start is not None
            and not m.pressed
            and not m.moving
            and not m.before
            and not m.extend
        )
        if m.release(event.x, event.y, self.desktop.prefs["snap"]):
            self.save()
        elif empty and self.desktop.prefs["reveal"] and not m.selection:
            self.desktop.show_desktop()
        self.queue_draw()
        return True

    def cancel(self, *_):
        self.blank_start = None
        m = self.model
        m.selection = m.before if m.before is not None else set()
        m.cancel()
        self.queue_draw()
        return True

    def key(self, _, event):
        if not self.desktop.prefs["desktop"]:
            return False
        mod = bool(event.state & MODIFIERS)
        key = event.keyval
        if key == Gdk.KEY_Escape:
            return self.cancel()
        if mod and key in (Gdk.KEY_a, Gdk.KEY_A):
            self.select_all()
        elif key in (Gdk.KEY_Return, Gdk.KEY_KP_Enter) or (
            mod and key in (Gdk.KEY_o, Gdk.KEY_Down)
        ):
            self.open_selection()
        elif key == Gdk.KEY_Delete or (mod and key == Gdk.KEY_BackSpace):
            self.remove()
        else:
            return False
        return True

    def draw_desktop(self, _, cr):
        d, m = self.desktop, self.model
        d.paint(self, cr)
        self.resize_layout()
        if not d.prefs["desktop"]:
            return
        for key in sorted(m.keys, key=lambda k: k in m.selection):
            if key not in d.apps:
                continue
            app = d.apps[key]
            x, y = m.position(key)
            size = m.size
            ix = x + (m.w - size) // 2
            active = key in m.selection
            if active:
                rounded(cr, ix - 5, y, size + 10, size + 10, 10)
                cr.set_source_rgba(0.12, 0.20, 0.32, 0.44)
                cr.fill_preserve()
                cr.set_source_rgba(1, 1, 1, 0.65)
                cr.set_line_width(1)
                cr.stroke()
            if (key, size) not in self.images:
                self.images[key, size] = icon(key, app.icon, size)
            pic = self.images[key, size]
            Gdk.cairo_set_source_pixbuf(
                cr, pic, ix + (size - pic.get_width()) // 2, y + 5
            )
            cr.paint()
            title = self.create_pango_layout(app.name)
            title.set_font_description(
                Pango.FontDescription.from_string("Inter Semi-Bold 10")
            )
            title.set_ellipsize(Pango.EllipsizeMode.END)
            title.set_width((m.w - 8) * Pango.SCALE)
            width, height = title.get_pixel_size()
            tx = x + (m.w - width) // 2
            ty = y + size + 11
            if active:
                rounded(cr, tx - 4, ty - 1, width + 8, height + 2, 5)
                cr.set_source_rgb(0.075, 0.40, 0.89)
                cr.fill()
            else:
                cr.move_to(tx, ty + 1)
                cr.set_source_rgba(0, 0, 0, 0.65)
                PangoCairo.show_layout(cr, title)
            cr.move_to(tx, ty)
            cr.set_source_rgb(1, 1, 1)
            PangoCairo.show_layout(cr, title)
        if m.marquee:
            cr.rectangle(*m.marquee)
            cr.set_source_rgba(0.5, 0.76, 1, 0.25)
            cr.fill_preserve()
            cr.set_source_rgba(0.94, 0.97, 1, 0.91)
            cr.set_line_width(1)
            cr.stroke()
