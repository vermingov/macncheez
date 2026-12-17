# SPDX-License-Identifier: GPL-3.0-or-later
"""Resolution independent wallpaper and launcher artwork."""

from gi.repository import GdkPixbuf, GLib, Gtk

PALETTES = {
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


def icon(key, source, size):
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
            return GdkPixbuf.Pixbuf.new_from_file_at_scale(source, size, size, True)
        return Gtk.IconTheme.get_default().load_icon(
            source, size, Gtk.IconLookupFlags.FORCE_SIZE
        )
    except (GLib.Error, ValueError, OSError):
        return Gtk.IconTheme.get_default().load_icon(
            "application-x-executable", size, Gtk.IconLookupFlags.FORCE_SIZE
        )
