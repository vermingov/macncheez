# SPDX-License-Identifier: GPL-3.0-or-later
"""Build a guest mask table from the host's local Adwaita theme."""
from pathlib import Path
import subprocess

# The first name is the host asset. Multiple API names can use the same mask.
NAMES = """
network-wireless-disabled wifi.slash
network-wireless wifi
window-close xmark xmark.circle xmark.circle.fill
window-minimize minus.rectangle
window-maximize plus.rectangle
window-new macwindow.badge.plus
object-select checkmark checkmark.circle checkmark.circle.fill
dialog-warning exclamationmark.triangle exclamationmark.triangle.fill
dialog-error exclamationmark.circle exclamationmark.circle.fill
dialog-information info.circle info.circle.fill
dialog-question questionmark.circle questionmark.circle.fill
changes-prevent lock lock.fill
changes-allow lock.open lock.open.fill
edit-copy doc.on.doc doc.on.doc.fill
edit-paste clipboard
edit-find magnifyingglass
edit-undo arrow.uturn.backward
edit-redo arrow.uturn.forward
document-edit pencil square.and.pencil
user-trash trash trash.fill
document-new doc doc.fill
insert-link link
mail-attachment paperclip
open-menu line.3.horizontal
view-more-horizontal ellipsis ellipsis.circle
view-list-bullet list.bullet
view-grid square.grid.2x2
view-refresh arrow.clockwise arrow.triangle.2.circlepath
view-fullscreen arrow.up.left.and.arrow.down.right
view-restore arrow.down.right.and.arrow.up.left
view-reveal eye eye.fill
view-conceal eye.slash eye.slash.fill
preferences-system gear gearshape gearshape.fill
list-add plus plus.circle plus.circle.fill
list-remove minus minus.circle minus.circle.fill
go-next arrow.right arrow.forward
go-previous arrow.left arrow.backward
go-down arrow.down
go-up arrow.up
pan-start chevron.left chevron.backward
pan-end chevron.right chevron.forward
pan-up chevron.up
pan-down chevron.down
media-playback-start play play.fill
media-playback-pause pause pause.fill
media-playback-stop stop stop.fill
media-record record.circle record.circle.fill
audio-input-microphone mic mic.fill
microphone-disabled mic.slash mic.slash.fill
audio-volume-high speaker.wave.3 speaker.wave.3.fill
audio-volume-muted speaker.slash speaker.slash.fill
camera-photo camera camera.fill
camera-video video video.fill
camera-disabled video.slash video.slash.fill
input-keyboard keyboard
input-mouse computermouse
video-display display desktopcomputer
preferences-desktop-accessibility accessibility
folder folder folder.fill
starred star.fill
non-starred star
zoom-in plus.magnifyingglass
zoom-out minus.magnifyingglass
"""

def main():
    theme = Path("/usr/share/icons/Adwaita/symbolic")
    paths = {p.name: p for p in sorted(theme.glob("*/*-symbolic.svg"))}
    if not paths:
        raise SystemExit(f"Missing Adwaita icons in {theme}")
    print("static const unsigned char masks[][1024] = {")
    aliases = {}
    for index, line in enumerate(NAMES.strip().splitlines()):
        asset, *names = line.split()
        path = paths[asset + "-symbolic.svg"]
        png = subprocess.check_output(["rsvg-convert", "-w", "32", "-h", "32", path])
        mask = subprocess.check_output(["magick", "png:-", "-alpha", "extract",
                                        "-depth", "8", "gray:-"], input=png)
        if len(mask) != 1024 or not min(mask) < max(mask):
            raise ValueError(f"Invalid symbol mask for {asset}")
        print("{" + ",".join(map(str, mask)) + "},")
        for name in names:
            if name in aliases:
                raise ValueError(f"Duplicate symbol {name}")
            aliases[name] = index
    print("};")
    print("static const struct { const char *name; int index; } symbols[] = {")
    for name, index in sorted(aliases.items()):
        print(f'{{"{name}", {index}}},')
    print("};")

if __name__ == "__main__":
    main()
