# SPDX-License-Identifier: GPL-3.0-or-later
"""Read executable slices without loading any guest code."""

import os
import plistlib
import struct
import sys
from pathlib import Path

X86 = 0x01000007
ARM = 0x0100000C
CPUS = {X86: "x86_64", ARM: "arm64"}
MACH64 = b"\xcf\xfa\xed\xfe"
FAT = {
    b"\xca\xfe\xba\xbe": struct.Struct(">IIIII"),
    b"\xca\xfe\xba\xbf": struct.Struct(">IIQQII"),
}


def slice_cpu(stream, offset, size):
    if size < 32:
        return None
    stream.seek(offset)
    header = stream.read(32)
    if len(header) != 32 or header[:4] != MACH64:
        return None
    cpu, _, kind, _, commands_size = struct.unpack_from("<5I", header, 4)
    if kind == 2 and commands_size <= size - 32:
        return CPUS.get(cpu)
    return None


def architectures(binary):
    with binary.open("rb") as stream:
        size = os.fstat(stream.fileno()).st_size
        layout = FAT.get(stream.read(4))
        if not layout:
            cpu = slice_cpu(stream, 0, size)
            return {cpu} if cpu else set()
        count = int.from_bytes(stream.read(4), "big")
        end = 8 + count * layout.size
        if not 1 <= count <= 64 or end > size:
            return set()
        table = stream.read(end - 8)
        if len(table) != end - 8:
            return set()
        found = set()
        for code, _, offset, length, *_ in layout.iter_unpack(table):
            if offset < end or offset + length > size:
                return set()
            if code in CPUS:
                cpu = slice_cpu(stream, offset, length)
                if cpu != CPUS[code]:
                    return set()
                found.add(cpu)
        return found


def select(binary):
    cpus = architectures(binary)
    if "x86_64" in cpus:
        return "x86_64"
    if "arm64" in cpus:
        return "arm64"
    raise ValueError(
        "A valid Intel 64-bit or Apple Silicon Mac executable is required."
    )


def executable(bundle, *, launcher=False):
    with (bundle / "Contents/Info.plist").open("rb") as stream:
        info = plistlib.load(stream)
        name = info["CFBundleExecutable"]
    if (
        not isinstance(name, str)
        or name in ("", ".", "..")
        or Path(name).name != name
        or "\n" in name
    ):
        raise ValueError("Invalid bundle executable")
    binary = bundle / "Contents/MacOS" / name
    if not binary.is_file() or not os.access(binary, os.X_OK):
        raise ValueError("Missing or non-executable Mac binary")
    cpu = select(binary)
    if launcher and info.get("MacnCheezWebKit") is True:
        cpu += "+webkit"
    return name, cpu


if __name__ == "__main__":
    try:
        name, cpu = executable(Path(sys.argv[1]), launcher=True)
    except (
        OSError,
        KeyError,
        TypeError,
        ValueError,
        plistlib.InvalidFileException,
    ) as exc:
        sys.exit(f"Invalid Mac application. {exc}")
    print(cpu, name, sep="\n")
