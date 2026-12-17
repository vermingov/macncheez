# SPDX-License-Identifier: GPL-3.0-or-later
"""Package the desktop's own artwork for Finder without connecting to a display."""

import sys
from functools import lru_cache
from struct import pack

import gi

# art also provides GTK theme lookups. The four SVGs here only use GdkPixbuf.
# https://pygobject.gnome.org/guide/imports.html
if "gi.repository.Gtk" not in sys.modules:
    gi.disable_legacy_autoinit()
gi.require_version("Gtk", "3.0")
gi.require_version("GdkPixbuf", "2.0")
import art

SEARCH = """<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 64 64">
<defs><linearGradient id="glass" x2=".3" y2="1">
<stop stop-color="#6fcbff"/><stop offset="1" stop-color="#444ad4"/>
</linearGradient></defs>
<rect x="2" y="2" width="60" height="60" rx="15" fill="url(#glass)"/>
<circle cx="27" cy="27" r="13" fill="#ffffff" fill-opacity=".12" stroke="white" stroke-width="4.5"/>
<path d="M37 37L49 49" stroke="white" stroke-width="6" stroke-linecap="round"/></svg>"""


def chunk(tag, data):
    return pack(">4sI", tag, len(data) + 8) + data


@lru_cache(maxsize=4)
def shell_icon(key):
    """Emit complete PNG elements per https://github.com/relikd/icns-analysis."""
    if key not in ("search", "apps", "store", "settings"):
        raise ValueError("No shell artwork for that key")
    images = []
    for tag, size in (
        (b"ic08", 256),
        (b"ic07", 128),
        (b"icp6", 64),
        (b"icp5", 32),
        (b"icp4", 16),
    ):
        image = (
            art.svg(SEARCH, size, size) if key == "search" else art.icon(key, "", size)
        )
        ok, png = image.save_to_bufferv("png")
        if not ok:
            raise OSError("Unable to encode Finder artwork")
        images.append(chunk(tag, bytes(png)))
    return chunk(b"icns", b"".join(images))
