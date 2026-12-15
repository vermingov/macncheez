# SPDX-License-Identifier: GPL-3.0-or-later
"""Select the new Text conformances when linking the split OpenSwiftUI build.

The pinned nightly and UIAdditions both declare Text as a View and UnaryView.
A reexport resolves direct calls, but Swift also looks up conformances in the
registration section of each loaded image. Keeping both registrations allows
the old one to win for nested text. Omit just the superseded entries when
packaging the pinned open-source x86_64 base. Leave its code and symbols intact.
"""
import hashlib
from pathlib import Path
import struct
import subprocess

BASE = Path("build/SwiftUIBase")
OVERLAY = Path("build/SwiftUI")
OUTPUT = Path("build/SwiftUIBase-selected")
BASE_SHA256 = "610be8a25611e94cd3447ddc8c824376738bf0b031857a1a265e9f7bc8497cea"
REPLACEMENTS = {"_$s7SwiftUI4TextVAA4ViewAAMc", "_$s7SwiftUI4TextVAA9UnaryViewAAMc"}


def definitions(path):
    result = {}
    listing = subprocess.check_output(["llvm-nm", "-gU", path], text=True)
    for line in listing.splitlines():
        fields = line.split()
        if len(fields) == 3 and fields[2] in REPLACEMENTS:
            result[fields[2]] = int(fields[0], 16)
    if result.keys() != REPLACEMENTS:
        raise ValueError(f"{path} lacks the expected OpenSwiftUI conformances")
    return set(result.values())


def registrations(image):
    # Mach-O 64-bit segment and section definitions in mach-o/loader.h.
    magic, cpu, _, kind, commands = struct.unpack_from("<5I", image)
    if (magic, cpu, kind) != (0xFEEDFACF, 0x01000007, 6):
        raise ValueError("Expected the x86_64 guest dynamic library")
    cursor = 32
    for _ in range(commands):
        cmd, length = struct.unpack_from("<II", image, cursor)
        if cmd == 0x19:  # LC_SEGMENT_64
            count, = struct.unpack_from("<I", image, cursor + 64)
            for i in range(count):
                section = cursor + 72 + 80 * i
                name, segment, address, size, offset = struct.unpack_from(
                    "<16s16sQQI", image, section
                )
                if (segment.rstrip(b"\0"), name.rstrip(b"\0")) != (b"__TEXT", b"__swift5_proto"):
                    continue
                # Swift ProtocolConformanceRecord stores a signed relative
                # reference at the address of each four-byte record.
                entries = [
                    address + pos + struct.unpack_from("<i", image, offset + pos)[0]
                    for pos in range(0, size, 4)
                ]
                return section, address, offset, entries
        cursor += length
    raise ValueError("Missing Swift protocol conformance registrations")


def main():
    image = bytearray(BASE.read_bytes())
    if hashlib.sha256(image).hexdigest() != BASE_SHA256:
        raise ValueError("Recheck the OpenSwiftUI ABI before updating the pinned base")
    if not definitions(OVERLAY).issubset(registrations(OVERLAY.read_bytes())[3]):
        raise ValueError("The SwiftUI overlay did not register its replacement conformances")
    section, address, offset, entries = registrations(image)
    replaced = definitions(BASE)
    if any(entries.count(target) != 1 for target in replaced):
        raise ValueError("Unexpected OpenSwiftUI conformance table")
    remaining = [entry for entry in entries if entry not in replaced]
    for index, target in enumerate(remaining):
        pos = index * 4
        struct.pack_into("<i", image, offset + pos, target - address - pos)
    struct.pack_into("<Q", image, section + 40, len(remaining) * 4)
    if registrations(image)[3] != remaining:
        raise ValueError("Failed to preserve unrelated conformances")
    OUTPUT.write_bytes(image)


if __name__ == "__main__":
    main()
