# SPDX-License-Identifier: GPL-3.0-or-later
"""Resolution independent wallpaper and launcher artwork."""

from pathlib import Path

from gi.repository import GdkPixbuf, GLib, Gtk

PALETTES = {
    "Glacier": (),
    "Solstice": (
        "#30277b",
        "#d578ae",
        "#ffba80",
        "#fff4c2",
        "#ac638f",
        "#643e85",
        "#292b68",
        "#101e4c",
    ),
    "Lagoon": (
        "#1254a1",
        "#57c5de",
        "#f7e9bc",
        "#ffffdd",
        "#4aacb6",
        "#177f97",
        "#105475",
        "#0c294d",
    ),
    "Midnight": (
        "#080e31",
        "#30409b",
        "#a38cea",
        "#e7f4ff",
        "#4c5cb7",
        "#30358c",
        "#1a2460",
        "#070e2c",
    ),
}


def svg(markup, width, height):
    loader = GdkPixbuf.PixbufLoader.new_with_type("svg")
    loader.set_size(width, height)
    loader.write(markup.encode())
    loader.close()
    return loader.get_pixbuf()


def wallpaper(name, width, height):
    if name == "Glacier":
        template = Path(__file__).with_name("glacier.svg").read_text()
        return svg(
            template.replace(
                'width="1600" height="1000" viewBox',
                f'width="{width}" height="{height}" viewBox',
            ),
            width,
            height,
        )
    if name not in PALETTES:
        try:
            pic = GdkPixbuf.Pixbuf.new_from_file_at_scale(name, width, -1, True)
            if pic.get_height() < height:
                pic = GdkPixbuf.Pixbuf.new_from_file_at_scale(name, -1, height, True)
            return pic.new_subpixbuf(
                (pic.get_width() - width) // 2,
                (pic.get_height() - height) // 2,
                width,
                height,
            )
        except (GLib.Error, ValueError, OSError):
            name = "Solstice"
    a, b, c, sun, d, e, f, g = PALETTES[name]
    return svg(
        f"""<svg xmlns="http://www.w3.org/2000/svg" width="{width}" height="{height}"
        viewBox="0 0 1600 1000" preserveAspectRatio="xMidYMid slice">
    <defs>
      <linearGradient id="sky" x2="0.12" y2="1">
        <stop stop-color="{a}"/><stop offset=".38" stop-color="{b}"/>
        <stop offset=".575" stop-color="{c}"/><stop offset=".98" stop-color="{e}"/>
      </linearGradient>
      <radialGradient id="sun"><stop stop-color="{sun}"/><stop offset=".22" stop-color="{c}"/>
        <stop offset="1" stop-color="{c}" stop-opacity="0"/></radialGradient>
      <linearGradient id="shore" x2="1" y2=".1">
        <stop stop-color="{g}"/><stop offset=".65" stop-color="{e}"/><stop offset="1" stop-color="{d}"/>
      </linearGradient>
      <linearGradient id="far" x2=".95" y2=".3">
        <stop stop-color="{d}"/><stop offset="1" stop-color="{f}"/>
      </linearGradient>
      <linearGradient id="water" x2="0" y2="1"><stop stop-color="{c}"/>
        <stop offset=".42" stop-color="{b}"/><stop offset="1" stop-color="{e}"/></linearGradient>
    </defs>
    <rect width="1600" height="1000" fill="url(#sky)"/>
    <circle cx="1010" cy="457" r="470" fill="url(#sun)"/>
    <circle cx="1010" cy="457" r="83" fill="{sun}"/>
    <path d="M0 416 Q213 370 364 485 C654 385 765 595 975 528 S1315 393 1600 485V680H0Z" fill="{d}" opacity=".57"/>
    <path d="M500 580C897 548 993 573 1253 436S1490 393 1600 316V635H500Z" fill="url(#far)"/>
    <path d="M0 283 C256 360 328 486 586 479 S780 551 1078 575L0 604Z" fill="url(#shore)"/>
    <path d="M0 577H1600V1000H0Z" fill="url(#water)"/>
    <g fill="{sun}" opacity=".47"><path d="M873 578h304l-170 5zM856 591h298l-100 3zM930 602h205l-168 4zM902 622h210l-116 4zM968 644h150l-50 2z"/></g>
    <path d="M1600 442C1460 476 1458 518 1350 526S1220 581 1074 592C1290 608 1375 592 1600 639Z" fill="{f}"/>
    <path d="M0 435C284 413 392 570 612 580S733 627 943 639L0 679Z" fill="url(#shore)"/>
    <path d="M1600 555C1317 560 1363 668 1054 703S827 799 541 827L1600 989Z" fill="url(#far)"/>
    <path d="M0 530C155 511 284 651 498 685S690 814 1122 866L1600 1000H0Z" fill="{f}"/>
    <path d="M1600 640C1337 677 1286 812 949 856S600 915 299 1000H1600Z" fill="{g}"/>
    <path d="M0 698C183 685 325 830 636 870S886 971 1110 1000H0Z" fill="url(#shore)"/>
    </svg>""",
        width,
        height,
    )


def bundle_image(path, size):
    """Use a bounded PNG element, even on hosts without an ICNS loader."""
    with path.open("rb") as stream:
        if stream.read(4) != b"icns":
            return None
        total = int.from_bytes(stream.read(4), "big")
        if not 16 <= total <= 16 * 1024 * 1024:
            return None
        candidates = []
        for _ in range(128):
            offset = stream.tell()
            if offset + 8 > total:
                break
            header = stream.read(8)
            length = int.from_bytes(header[4:], "big")
            if length < 8 or offset + length > total:
                break
            if 32 <= length <= 2 * 1024 * 1024:
                prefix = stream.read(24)
                if prefix.startswith(b"\x89PNG\r\n\x1a\n") and len(prefix) == 24:
                    w = int.from_bytes(prefix[16:20], "big")
                    h = int.from_bytes(prefix[20:24], "big")
                    if w == h and 0 < w <= 1024:
                        candidates.append(
                            (w < size, abs(w - size), offset + 8, length - 8)
                        )
            stream.seek(offset + length)
        if not candidates:
            return None
        _, _, pos, count = min(candidates)
        stream.seek(pos)
        loader = GdkPixbuf.PixbufLoader.new_with_type("png")
        loader.set_size(size, size)
        loader.write(stream.read(count))
        loader.close()
        return loader.get_pixbuf()


# Give the built-in tools a consistent silhouette at Dock and Apps sizes.
TOOLS = {
    "web-browser": (
        "#3de0ff", "#1248df",
        """<g fill="none" stroke="#fff" stroke-width="2.3">
        <circle cx="32" cy="32" r="21"/>
        <ellipse cx="32" cy="32" rx="9" ry="21"/>
        <path d="M11 32H53M14 21Q32 26 50 21M14 43Q32 38 50 43"/>
        </g>""",
    ),
    "utilities-terminal": (
        "#535766", "#151622",
        """<rect x="7" y="8" width="50" height="48" rx="11" fill="#141623" stroke="#a9b5c3"/>
        <path d="M17 21L29 32L17 43" stroke="white" fill="none" stroke-width="4" stroke-linecap="round"/>
        <path d="M32 43H46" stroke="#54ecab" stroke-width="4" stroke-linecap="round"/>""",
    ),
    "accessories-text-editor": (
        "#fff", "#cae4ff",
        """<path d="M15 15H48M15 23H42M15 31H35M15 39H29M15 47H23" stroke="#6491c5" stroke-width="2"/>
        <g transform="rotate(36 41 36)"><rect x="36" y="9" width="10" height="46" rx="4" fill="#23467c"/>
        <path d="M36 17H46V50H36Z" fill="#1683ff"/><path d="M36 50L41 60L46 50" fill="#343a46"/>
        <path d="M36 46H46" stroke="#fff" stroke-width="3"/></g>""",
    ),
    "utilities-log-viewer": (
        "#555a65", "#15151b",
        """<path d="M11 15H37M11 23H51M11 41H47M11 49H30" stroke="#9eafbf" stroke-width="2.5"/>
        <path d="M7 32H20L25 26L30 39L36 16L42 32H57" fill="none" stroke="#ffce49" stroke-width="3"/>""",
    ),
    "chess": (
        "#deb783", "#7d4227",
        """<path d="M2 32H32V2H46Q62 2 62 18V32H32V62H18Q2 62 2 46Z" fill="#47230c" opacity=".42"/>
        <path d="M18 13H24V19H29V13H35V19H40V13H46V25L41 29V40L46 45V51H18V45L23 40V29L18 25Z"
        fill="#fff5db" stroke="#683c22" stroke-width="1.5"/><path d="M23 29H41M23 40H41" stroke="#ab7045" stroke-width="2"/>""",
    ),
}


def tool_icon(source, size):
    start, end, mark = TOOLS[source]
    return svg(
        f"""<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 64 64">
        <defs><linearGradient id="t" x2="0" y2="1"><stop stop-color="{start}"/>
        <stop offset="1" stop-color="{end}"/></linearGradient></defs>
        <rect x="2" y="2" width="60" height="60" rx="16" fill="url(#t)"/>
        {mark}
        <rect x="2.7" y="2.7" width="58.6" height="58.6" rx="15.3" fill="none"
        stroke="white" stroke-opacity=".35" stroke-width="1.4"/></svg>""",
        size, size,
    )


def icon(key, source, size):
    if source in TOOLS:
        return tool_icon(source, size)
    if source == "system-file-manager":
        return svg(
            """<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 64 64">
        <defs><linearGradient id="t" x2=".2" y2="1"><stop stop-color="#65efff"/><stop offset="1" stop-color="#1682fa"/></linearGradient></defs>
        <rect x="2" y="2" width="60" height="60" rx="16" fill="url(#t)"/>
        <path d="M37 2H46Q62 2 62 18V46Q62 62 46 62H34Q30 49 32 34H24Q26 18 37 2Z" fill="#e1f4ff"/>
        <path d="M17 18V25M45 18V25M12 38Q30 55 52 36" stroke="#12225e" stroke-width="2.7" fill="none" stroke-linecap="round"/>
        </svg>""",
            size,
            size,
        )
    if key == "downloads":
        return svg(
            """<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 64 64">
        <path fill="#84ceff" d="M2 14Q2 8 8 8H23L30 14H56Q62 14 62 20V50Q62 56 56 56H8Q2 56 2 50Z"/>
        <rect x="5" y="17" width="54" height="30" rx="4" fill="white"/>
        <rect x="2" y="20" width="60" height="36" rx="6" fill="#56b9f1"/>
        <circle cx="32" cy="38" r="13" fill="#217aba"/>
        <path d="M32 29V46M25 39L32 46L39 39" stroke="#93eaff" stroke-width="2.6" fill="none"/></svg>""",
            size,
            size,
        )
    if key == "trash":
        return svg(
            """<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 64 64">
        <defs><linearGradient id="t"><stop stop-color="#dae5fc"/><stop offset=".35" stop-color="#ecf1ff"/><stop offset=".9" stop-color="#98aac8"/><stop offset="1" stop-color="#e0e6f4"/></linearGradient></defs>
        <path d="M10 10L15 56Q32 63 49 56L54 10Z" fill="url(#t)" stroke="white" opacity=".92"/>
        <ellipse cx="32" cy="10" rx="22" ry="6" stroke="#fff" stroke-width="2" fill="#72839d"/>
        <path d="M19 19L22 53M28 20L29 54M37 20L36 54M46 19L43 53" stroke="#647899" opacity=".43" stroke-width="2"/></svg>""",
            size,
            size,
        )
    if key == "settings":
        return svg(
            """<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 64 64">
        <defs><linearGradient id="metal" x2="0" y2="1"><stop stop-color="#f8f8ff"/><stop offset="1" stop-color="#8993a2"/></linearGradient></defs>
        <rect x="2" y="2" width="60" height="60" rx="15" fill="url(#metal)"/>
        <circle cx="32" cy="32" r="24" fill="#303541" stroke="white"/>
        <circle cx="32" cy="32" r="20" fill="none" stroke-width="6" stroke="#adb9c8" stroke-dasharray="2.3 2.19"/>
        <circle cx="32" cy="32" r="15" fill="none" stroke="url(#metal)" stroke-width="4"/>
        <path d="M32 17V32L19 39M32 32L45 39" fill="none" stroke="url(#metal)" stroke-width="5"/>
        <circle cx="32" cy="32" r="5" fill="#363747" stroke="white" stroke-width="2"/></svg>""",
            size,
            size,
        )
    if key == "center":
        return svg(
            """<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 24 24">
        <path d="M5 2h14a4 4 0 0 1 0 8H5a4 4 0 0 1 0-8Zm0 1.6a2.4 2.4 0 0 0 0 4.8 2.4 2.4 0 0 0 0-4.8Z" fill="#fff" fill-rule="evenodd"/>
        <rect x="1.8" y="14" width="20.4" height="7.2" rx="3.6" stroke="white" fill="none" stroke-width="1.8"/>
        <circle cx="18" cy="17.6" r="2" fill="white"/></svg>""",
            size,
            size,
        )
    if key == "apps":
        colors = [
            "#ff7156",
            "#ffbd30",
            "#62cb64",
            "#50c0ff",
            "#eb6cb6",
            "#9876ee",
            "#5b87ed",
            "#43c7a6",
            "#fc8841",
        ]
        dots = "".join(
            f'<rect x="{13 + i % 3 * 14}" y="{13 + i // 3 * 14}" width="10" height="10" rx="3" fill="{color}"/>'
            for i, color in enumerate(colors)
        )
        return svg(
            f'<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 64 64"><rect x="2" y="2" width="60" height="60" rx="15" fill="#fff"/>{dots}</svg>',
            size,
            size,
        )
    if key == "store":
        return svg(
            """<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 64 64">
        <defs><linearGradient id="blue" x2="0" y2="1"><stop stop-color="#4ccfff"/><stop offset="1" stop-color="#0052e3"/></linearGradient></defs>
        <rect x="2" y="2" width="60" height="60" rx="15" fill="url(#blue)"/>
        <path d="M23 27V22A9 9 0 0 1 41 22V27" fill="none" stroke="white" stroke-width="3"/>
        <path d="M15 24H49L51 46Q51 51 46 51H18Q13 51 13 46Z" fill="white"/>
        <path d="M32 30V44M25 37H39" stroke="#2087f7" stroke-width="4" stroke-linecap="round"/></svg>""",
            size,
            size,
        )
    try:
        if source.startswith("/"):
            if source.endswith(".icns"):
                image = bundle_image(Path(source), size)
                if image is not None:
                    return image
            return GdkPixbuf.Pixbuf.new_from_file_at_scale(source, size, size, True)
        return Gtk.IconTheme.get_default().load_icon(
            source, size, Gtk.IconLookupFlags.FORCE_SIZE
        )
    except (GLib.Error, ValueError, OSError):
        return Gtk.IconTheme.get_default().load_icon(
            "application-x-executable", size, Gtk.IconLookupFlags.FORCE_SIZE
        )
