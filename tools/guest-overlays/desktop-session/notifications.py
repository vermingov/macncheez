# SPDX-License-Identifier: GPL-3.0-or-later
"""Notification history belongs only to the current nested desktop session."""

from collections import deque
from dataclasses import dataclass
from datetime import datetime
from pathlib import Path


@dataclass(eq=False)
class Notice:
    time: datetime
    title: str
    body: str
    key: str | None


class Center:
    def __init__(self, desktop):
        self.desktop = desktop
        self.notices = deque(maxlen=32)
        self.panel = None
        self.css = None

    def post(self, title, body, key=None):
        self.notices.appendleft(Notice(datetime.now(), str(title), str(body), key))
        if self.panel:
            self.panel.refresh()

    def dismiss(self, notice=None):
        if notice is None:
            self.notices.clear()
        elif notice in self.notices:
            self.notices.remove(notice)
        if self.panel:
            self.panel.refresh()

    def activate(self, notice):
        if notice not in self.notices or notice.key not in self.desktop.apps:
            return
        if self.panel:
            self.panel.popdown()
        self.dismiss(notice)
        self.desktop.open(notice.key)

    def show(self, trigger):
        from gi.repository import Gdk, GLib, Gtk, Pango

        from art import icon

        if self.panel:
            self.panel.popdown()
            return
        if self.css is None:
            self.css = Gtk.CssProvider()
            self.css.load_from_path(str(Path(__file__).with_suffix(".css")))
            Gtk.StyleContext.add_provider_for_screen(
                Gdk.Screen.get_default(), self.css, 810
            )
        desktop = self.desktop
        panel = self.panel = Gtk.Popover.new(trigger)
        panel.set_name("notifications")
        panel.set_constrain_to(Gtk.PopoverConstraint.NONE)
        panel.set_position(Gtk.PositionType.BOTTOM)
        body = Gtk.Box(
            orientation=Gtk.Orientation.VERTICAL,
            spacing=10,
            margin=10,
            width_request=310,
        )
        panel.add(body)

        def action(name, fn):
            btn = Gtk.Button(label=name)
            btn.connect("clicked", lambda *_: fn())
            return btn

        def heading(name):
            label = Gtk.Label(label=name, xalign=0, hexpand=True)
            label.get_style_context().add_class("notice-heading")
            return label

        def event_row(notice):
            row = Gtk.Box(spacing=8)
            row.get_style_context().add_class("notice-card")
            app = desktop.apps.get(notice.key)
            if app:
                row.add(Gtk.Image.new_from_pixbuf(icon(notice.key, app.icon, 32)))
            text = Gtk.Box(
                orientation=Gtk.Orientation.VERTICAL, spacing=3, hexpand=True
            )
            title = heading(notice.title)
            title.set_ellipsize(Pango.EllipsizeMode.END)
            title.set_max_width_chars(21)
            text.add(title)
            message = Gtk.Label(
                label=notice.body,
                xalign=0,
                max_width_chars=24,
                wrap=True,
                lines=3,
                ellipsize=Pango.EllipsizeMode.END,
                wrap_mode=Pango.WrapMode.WORD_CHAR,
            )
            text.add(message)
            fmt = "%H:%M" if desktop.prefs["clock24"] else "%I:%M %p"
            if notice.time.date() != datetime.now().date():
                fmt = "%d %b  " + fmt
            stamp = Gtk.Label(label=notice.time.strftime(fmt), xalign=0)
            stamp.get_style_context().add_class("muted")
            text.add(stamp)
            text.set_tooltip_text(notice.title + "\n" + notice.body)
            row.add(text)
            actions = Gtk.Box(
                orientation=Gtk.Orientation.VERTICAL, spacing=4, valign=Gtk.Align.CENTER
            )
            close = action("×", lambda: self.dismiss(notice))
            close.get_accessible().set_name("Clear notification")
            actions.add(close)
            if app:
                actions.add(action("Open", lambda: self.activate(notice)))
            row.add(actions)
            return row

        section = Gtk.Box(spacing=8)
        title = heading("Notifications")
        section.add(title)
        clear = action("Clear All", self.dismiss)
        section.add(clear)
        body.add(section)
        scroll = Gtk.ScrolledWindow()
        scroll.set_policy(Gtk.PolicyType.NEVER, Gtk.PolicyType.AUTOMATIC)
        scroll.set_propagate_natural_height(True)
        scroll.set_max_content_height(
            min(254, max(78, desktop.back.get_allocated_height() - 458))
        )
        events = Gtk.Box(orientation=Gtk.Orientation.VERTICAL, spacing=8)
        scroll.add(events)
        body.add(scroll)

        def refresh():
            for child in events.get_children():
                child.destroy()
            for notice in self.notices:
                events.add(event_row(notice))
            if not self.notices:
                empty = Gtk.Label(label="No Notifications", margin=14)
                empty.get_style_context().add_class("muted")
                events.add(empty)
            count = len(self.notices)
            title.set_text(f"Notifications ({count})" if count else "Notifications")
            clear.set_visible(bool(self.notices))
            events.show_all()

        panel.refresh = refresh
        calendar = Gtk.Calendar()
        date = heading("")
        time = heading("")

        def mark(*_):
            now = datetime.now()
            date.set_text(now.strftime("%A, %d %B"))
            time.set_text(
                now.strftime("%H:%M" if desktop.prefs["clock24"] else "%I:%M %p")
            )
            calendar.clear_marks()
            year, month, _ = calendar.get_date()
            if (year, month) == (now.year, now.month - 1):
                calendar.mark_day(now.day)

        def today():
            now = datetime.now()
            calendar.select_month(now.month - 1, now.year)
            calendar.select_day(now.day)

        top = Gtk.Box(spacing=6)
        top.add(date)
        top.add(action("Today", today))
        body.add(top)
        body.add(calendar)
        calendar.connect("month-changed", mark)
        mark()
        clock_id = desktop.clock.connect("notify::label", mark)
        footer = Gtk.Box(spacing=8)
        footer.add(time)

        def settings():
            panel.popdown()
            desktop.open_settings("menu")

        footer.add(action("Clock Settings…", settings))
        body.add(footer)

        def closed(*_):
            desktop.clock.disconnect(clock_id)
            self.panel = None
            GLib.idle_add(panel.destroy)

        panel.connect("closed", closed)
        body.show_all()
        refresh()
        panel.popup()
        return panel
