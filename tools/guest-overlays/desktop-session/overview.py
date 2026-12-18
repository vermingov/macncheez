# SPDX-License-Identifier: GPL-3.0-or-later
"""One-shot compositor previews with keyboard and pointer window selection."""

import math

import gi

gi.require_version("PangoCairo", "1.0")
from gi.repository import Gdk, GLib, Gtk, Pango, PangoCairo
from gi.repository import GtkLayerShell as Layer

from art import icon
from surface import rounded


def grid(width, height, count):
    if not count:
        return 1, []
    columns = min(
        count, max(1, math.ceil(math.sqrt(count * width / max(1, height) * 0.66)))
    )
    rows = math.ceil(count / columns)
    cell_w = min(850, max(1, (width - 48) // columns))
    cell_h = min(620, max(1, (height - 100) // rows))
    cells = []
    for i in range(count):
        row, col = divmod(i, columns)
        visible = min(count - row * columns, columns)
        x = (width - visible * cell_w) // 2 + col * cell_w + 10
        y = (height - rows * cell_h) // 2 + row * cell_h + 18
        cells.append((x, y, max(1, cell_w - 20), max(1, cell_h - 20)))
    return columns, cells


class Overview:
    def __init__(self, desktop, layer, ipc):
        self.desktop = desktop
        self.ipc = ipc
        self.ids = list(desktop.views)
        self.index = self.ids.index(desktop.active) if desktop.active in self.ids else 0
        self.columns, self.cells = 1, []
        self.extent = None
        self.closed = False
        self.window = layer(
            "overview",
            Layer.Layer.OVERLAY,
            [Layer.Edge.TOP, Layer.Edge.LEFT, Layer.Edge.RIGHT, Layer.Edge.BOTTOM],
            False,
        )
        Layer.set_keyboard_mode(self.window, Layer.KeyboardMode.EXCLUSIVE)
        self.window.connect("destroy", self.finish)
        self.window.connect("key-press-event", self.key)
        area = self.area = Gtk.DrawingArea()
        area.add_events(
            Gdk.EventMask.BUTTON_PRESS_MASK | Gdk.EventMask.POINTER_MOTION_MASK
        )
        area.connect("draw", self.draw)
        area.connect("motion-notify-event", self.point)
        area.connect("button-press-event", self.point)
        self.window.add(area)
        if desktop.theme.get_property("gtk-enable-animations"):
            self.started = GLib.get_monotonic_time()
            area.set_opacity(0.12)
            area.add_tick_callback(self.reveal)
        self.window.show_all()

    def reveal(self, area, clock):
        elapsed = max(0, clock.get_frame_time() - self.started)
        t = min(1, elapsed / 150000)
        if not self.desktop.theme.get_property("gtk-enable-animations"):
            t = 1
        area.set_opacity(1 - 0.88 * (1 - t) ** 3)
        return t < 1

    def finish(self, *_):
        self.closed = True
        self.desktop.overview = None

    def choose(self):
        if self.ids:
            vid = self.ids[self.index]
            GLib.timeout_add(45, self.desktop.focus, vid)
        self.window.destroy()

    def key(self, _, event):
        k = event.keyval
        steps = {
            Gdk.KEY_Left: -1,
            Gdk.KEY_Right: 1,
            Gdk.KEY_Up: -self.columns,
            Gdk.KEY_Down: self.columns,
            Gdk.KEY_Tab: 1,
        }
        if k == Gdk.KEY_Escape:
            self.window.destroy()
        elif k in (Gdk.KEY_Return, Gdk.KEY_KP_Enter, Gdk.KEY_space):
            self.choose()
        elif self.ids and k in steps:
            self.index = (self.index + steps[k]) % len(self.ids)
            self.area.queue_draw()
        return True

    def point(self, _, event):
        for i, (x, y, w, h) in enumerate(self.cells):
            if x <= event.x < x + w and y <= event.y < y + h:
                if i != self.index:
                    self.index = i
                    self.area.queue_draw()
                if event.type == Gdk.EventType.BUTTON_PRESS:
                    self.choose()
                return True
        if event.type == Gdk.EventType.BUTTON_PRESS:
            self.window.destroy()
        return True

    def preview(self):
        if self.closed:
            return False
        commands = []
        for vid, (x, y, w, h) in zip(self.ids, self.cells):
            if self.desktop.views.get(vid, {}).get("hidden", True) or min(w, h) < 96:
                continue
            commands.append(
                f"[con_id={vid}] mc_preview {x + 16} {y + 12} {w - 32} {h - 62}"
            )
        if commands:
            self.ipc("; ".join(commands))
        return False

    def draw(self, area, cr):
        w, h = area.get_allocated_width(), area.get_allocated_height()
        if self.extent is None:
            self.extent = w, h
            self.columns, self.cells = grid(w, h, len(self.ids))
            GLib.timeout_add(85, self.preview)
        elif self.extent != (w, h):
            GLib.idle_add(self.window.destroy)
            return
        d = self.desktop
        d.paint(area, cr)
        cr.set_source_rgba(0.01, 0.02, 0.09, 0.46)
        cr.paint()

        def title(text, x, y, width):
            if width < 12:
                return
            txt = area.create_pango_layout(text)
            txt.set_font_description(
                Pango.FontDescription.from_string("Inter Semi-Bold 11")
            )
            txt.set_width(width * Pango.SCALE)
            txt.set_ellipsize(Pango.EllipsizeMode.MIDDLE)
            txt.set_alignment(Pango.Alignment.CENTER)
            cr.set_source_rgb(1, 1, 1)
            cr.move_to(x, y)
            PangoCairo.show_layout(cr, txt)

        title(
            "Mission Control" if self.ids else "No Open Windows",
            0,
            23 if self.ids else h // 2,
            w,
        )
        for i, (vid, cell) in enumerate(zip(self.ids, self.cells)):
            x, y, cw, ch = cell
            view = d.views.get(vid)
            if not view:
                continue
            selected = i == self.index
            rounded(cr, x, y, cw, ch, min(20, cw // 2, ch // 2))
            cr.set_source_rgba(0.05, 0.07, 0.17, 0.28 if selected else 0.52)
            cr.fill_preserve()
            cr.set_line_width(3 if selected else 1)
            cr.set_source_rgba(0.33, 0.79, 1, 1) if selected else cr.set_source_rgba(
                1, 1, 1, 0.28
            )
            cr.stroke()
            key = d.owners.get(vid)
            app = d.apps.get(key)
            name = view.get("name") or view.get("app_id") or "Window"
            hidden = view["hidden"]
            if app and min(cw, ch) > 100:
                size = min(96, ch // 3) if hidden else 30
                pic = icon(key, app.icon, size)
                px = x + (cw - size) / 2 if hidden else x + 16
                py = y + (ch - size - 32) / 2 if hidden else y + ch - 40
                Gdk.cairo_set_source_pixbuf(cr, pic, px, py)
                cr.paint()
            title(
                ("Minimized   ·   " if hidden else "") + name,
                x + 48,
                y + ch - 35,
                cw - 96,
            )
