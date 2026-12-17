# SPDX-License-Identifier: GPL-3.0-or-later
"""Bounded file discovery and preview for the nested desktop."""

import os
import stat
from pathlib import Path

FOLDERS = ("Desktop", "Documents", "Downloads", "Pictures", "Music", "Movies", "Videos")
PICTURES = {".png", ".jpg", ".jpeg", ".webp", ".gif", ".bmp"}
TEXT = {
    ".txt",
    ".md",
    ".log",
    ".json",
    ".csv",
    ".xml",
    ".py",
    ".c",
    ".h",
    ".m",
    ".html",
    ".css",
    ".yaml",
    ".toml",
    ".sh",
    ".js",
    ".rst",
}


def file_list(directories, limit=5000, depth=2):
    """Scan names only. Do not follow links, open packages or walk hidden trees."""
    todo = [(Path(folder), 0) for folder in directories]
    files = []
    seen = 0
    while todo and seen < limit:
        root, level = todo.pop(0)
        if root.is_symlink():
            continue
        try:
            with os.scandir(root) as items:
                for item in items:
                    seen += 1
                    if seen > limit:
                        break
                    if item.name.startswith(".") or item.is_symlink():
                        continue
                    if item.is_dir(follow_symlinks=False):
                        if level < depth and not item.name.endswith(
                            (".app", ".bundle", ".framework", ".pkg")
                        ):
                            todo.append((Path(item.path), level + 1))
                    elif item.is_file(follow_symlinks=False):
                        files.append(Path(item.path))
        except OSError:
            continue
    return sorted(files, key=lambda p: p.name.casefold())


def size_text(n):
    for unit in ["bytes", "KB", "MB", "GB"]:
        if n < 1000 or unit == "GB":
            return f"{n:g} {unit}" if unit == "bytes" else f"{n:.1f} {unit}"
        n /= 1000


def text_preview(path):
    fd = os.open(path, os.O_RDONLY | os.O_NONBLOCK | os.O_NOFOLLOW)
    with os.fdopen(fd, "rb") as f:
        if not stat.S_ISREG(os.fstat(fd).st_mode):
            raise ValueError("Select a regular file.")
        blob = f.read(131073)
    if b"\0" in blob:
        return None
    return blob[:131072].decode("utf-8", "replace") + (
        "\n…" if len(blob) > 131072 else ""
    )


def preview(desktop, path):
    # Imports here keep file discovery independent of a display connection.
    from gi.repository import Gdk, GdkPixbuf, GLib, Gtk

    try:
        info = path.lstat()
        if not stat.S_ISREG(info.st_mode):
            raise ValueError("This file is unavailable.")
        ext = path.suffix.lower()
        content = None
        if ext in PICTURES and info.st_size <= 32 * 1024**2:
            fmt, width, height = GdkPixbuf.Pixbuf.get_file_info(str(path))
            if (
                fmt
                and fmt.get_name() in ("png", "jpeg", "webp", "gif", "bmp")
                and 0 < width * height <= 32000000
            ):
                data = GdkPixbuf.Pixbuf.new_from_file_at_scale(
                    str(path), min(width, 710), min(height, 405), True
                )
                content = Gtk.Image.new_from_pixbuf(data)
        elif ext in TEXT:
            text = text_preview(path)
            if text is not None:
                viewer = Gtk.TextView(
                    editable=False,
                    monospace=True,
                    wrap_mode=Gtk.WrapMode.WORD_CHAR,
                    left_margin=16,
                    right_margin=16,
                    top_margin=12,
                    bottom_margin=12,
                )
                viewer.get_buffer().set_text(text)
                content = Gtk.ScrolledWindow()
                content.add(viewer)
        if content is None:
            content = Gtk.Image.new_from_icon_name(
                "text-x-generic", Gtk.IconSize.DIALOG
            )
        if "preview" in desktop.internal:
            desktop.internal["preview"].destroy()
        window, body = desktop.window("preview", 740, 528, title=path.name)
        body.pack_start(content, True, True, 0)
        label = Gtk.Label(
            label=size_text(info.st_size) + "    ·    " + str(path.parent),
            selectable=True,
        )
        label.set_line_wrap(True)
        label.set_max_width_chars(72)
        body.pack_start(label, False, False, 0)
        window.connect(
            "key-press-event",
            lambda w, e: w.destroy() if e.keyval == Gdk.KEY_space else False,
        )
        window.show_all()
    except (GLib.Error, OSError, ValueError) as error:
        desktop.message("Couldn’t preview this file", str(error))


def stack(desktop, widget, folder, title, background):
    """Show a read-only Dock stack. Never execute a download or modify Trash."""
    from gi.repository import GLib, Gtk, Pango

    popup = Gtk.Popover.new(widget)
    popup.set_position(Gtk.PositionType.TOP)
    popup.set_constrain_to(Gtk.PopoverConstraint.NONE)
    body = Gtk.Box(orientation=Gtk.Orientation.VERTICAL, margin=10, spacing=8)
    popup.add(body)
    heading = Gtk.Label(label=title, xalign=0, margin=6)
    heading.get_style_context().add_class("subtitle")
    body.add(heading)
    scroll = Gtk.ScrolledWindow()
    scroll.set_policy(Gtk.PolicyType.NEVER, Gtk.PolicyType.AUTOMATIC)
    scroll.set_size_request(286, -1)
    scroll.set_propagate_natural_height(True)
    scroll.set_max_content_height(
        min(384, max(92, desktop.back.get_allocated_height() - 200))
    )
    rows = Gtk.Box(orientation=Gtk.Orientation.VERTICAL)
    scroll.add(rows)
    body.add(scroll)
    status = Gtk.Label(label="Loading…", margin=10)
    rows.add(status)

    def inspect(_, path):
        popup.popdown()
        preview(desktop, path)

    def complete(files, error):
        if not popup.get_visible():
            return False
        if not files:
            status.set_text(
                "Couldn’t read this folder" if error else "No files to preview"
            )
            return False
        status.destroy()
        for path in files[:80]:
            button = Gtk.Button()
            button.get_style_context().add_class("flat")
            label = Gtk.Label(
                label=path.name,
                xalign=0,
                ellipsize=Pango.EllipsizeMode.MIDDLE,
                max_width_chars=32,
            )
            button.add(label)
            button.connect("clicked", inspect, path)
            rows.add(button)
        rows.show_all()
        return False

    def recent():
        paths = file_list([folder], depth=0)
        return sorted(paths, key=lambda p: p.lstat().st_mtime, reverse=True)

    popup.connect("closed", lambda *_: GLib.idle_add(popup.destroy))
    body.show_all()
    popup.popup()
    background(recent, complete)
