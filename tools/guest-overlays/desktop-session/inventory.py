# SPDX-License-Identifier: GPL-3.0-or-later
"""Compare installer bundle directory names with the MacnCheez guest tree.

Read only the directory metadata in a BOMStore Paths tree. The format and
the limits of this comparison are documented in COMPONENTS.md.
"""

import argparse
import hashlib
import json
import os
import struct
import zlib
from pathlib import Path

SUFFIXES = (".app", ".framework", ".prefPane", ".appex")
LOCATIONS = {
    "/System/Applications": ".app",
    "/System/Applications/Utilities": ".app",
    "/System/Library/CoreServices": ".app",
    "/System/Library/Frameworks": ".framework",
    "/System/Library/PrivateFrameworks": ".framework",
    "/System/Library/PreferencePanes": ".prefPane",
    "/System/Library/ExtensionKit/Extensions": ".appex",
    "/System/Applications/System Settings.app/Contents/PlugIns": ".appex",
}


def span(data, start, size):
    if start + size > len(data):
        raise ValueError("Truncated BOM region")
    return data[start : start + size]


def directory_records(data):
    data = memoryview(data)
    magic, version, _, offset, size, names, length = struct.unpack_from(">8s6I", data)
    if magic != b"BOMStore" or version != 1:
        raise ValueError("Expected a BOMStore v1 file")
    index = span(data, offset, size)
    (slots,) = struct.unpack_from(">I", index)
    if slots * 8 + 4 > len(index):
        raise ValueError("Truncated block table")

    def block(number):
        if not 0 < number < slots:
            raise ValueError("Invalid BOM block reference")
        return span(data, *struct.unpack_from(">II", index, 4 + 8 * number))

    variables = span(data, names, length)
    (count,) = struct.unpack_from(">I", variables)
    pos = 4
    for _ in range(count):
        ref, n = struct.unpack_from(">IB", variables, pos)
        pos += 5
        if bytes(span(variables, pos, n)).rstrip(b"\0") == b"Paths":
            break
        pos += n
    else:
        raise ValueError("BOM has no Paths tree")

    tag, version, node, _, remaining = struct.unpack_from(">4s4I", block(ref))
    if tag != b"tree" or version != 1 or remaining > slots:
        raise ValueError("Unsupported Paths tree")
    # Descend the left edge, then follow the leaf chain exactly once.
    visited = set()
    in_leaves = False
    while node:
        if node in visited:
            raise ValueError("Cycle in Paths tree")
        visited.add(node)
        page = block(node)
        leaf, count, sibling, _ = struct.unpack_from(">HHII", page)
        entries = span(page, 12, 8 * count)
        if leaf == 0 and not in_leaves and count:
            (node,) = struct.unpack_from(">I", entries)
            continue
        if leaf != 1 or count > remaining:
            raise ValueError("Invalid Paths leaf")
        in_leaves = True
        remaining -= count
        for info, filename in struct.iter_unpack(">II", entries):
            key, metadata = struct.unpack_from(">II", block(info))
            if span(block(metadata), 0, 1) != b"\x02":
                continue
            entry = block(filename)
            (parent,) = struct.unpack_from(">I", entry)
            if not 6 <= len(entry) <= 1029 or entry[-1:] != b"\0":
                raise ValueError("Invalid directory name")
            yield key, parent, bytes(entry[4:-1]).decode("utf-8")
        node = sibling
    if remaining:
        raise ValueError("Incomplete Paths tree")


def bom_bundles(data):
    directories = {}
    try:
        for key, parent, name in directory_records(data):
            if not key or key in directories:
                raise ValueError("Invalid directory ID")
            if not directories and parent == 0 and name == ".":
                directories[key] = ""
                continue
            if (
                parent not in directories
                or name in (".", "..")
                or "/" in name
                or "\0" in name
            ):
                raise ValueError("Invalid directory hierarchy")
            path = directories[parent] + "/" + name
            if len(path) > 4096:
                raise ValueError("Directory path too long")
            directories[key] = path
    except struct.error as exc:
        raise ValueError("Truncated BOM record") from exc
    if not directories:
        raise ValueError("No directory records")
    return {path for path in directories.values() if path.endswith(SUFFIXES)}


def guest_bundles(root):
    """Scan only real directories in a standalone installed runtime tree."""

    def fail(error):
        raise error

    if not (root / "System/Library").is_dir():
        raise ValueError("Guest root must contain System/Library")
    result = set()
    for base, directories, _ in os.walk(root, onerror=fail):
        for name in directories:
            if name.endswith(SUFFIXES):
                path = Path(base) / name
                if not path.is_symlink():
                    result.add("/" + path.relative_to(root).as_posix())
    return result


def compare(reference, guest):
    def count(suffix, location=None):
        def select(paths):
            return {
                p
                for p in paths
                if p.endswith(suffix)
                and (location is None or p.rsplit("/", 1)[0] == location)
            }

        expected = select(reference)
        actual = select(guest)
        return {
            "installer": len(expected),
            "guest": len(actual),
            "same_path": len(expected & actual),
        }

    groups = {suffix: count(suffix) for suffix in SUFFIXES}
    for path, suffix in LOCATIONS.items():
        groups[path] = count(suffix, path)
    return {
        "counts": groups,
        "same_path": sorted(reference & guest),
        "installer_only": sorted(reference - guest),
        "guest_only": sorted(guest - reference),
    }


def load_receipt(path):
    """Read a standalone BOM or the specific receipt extent for reference build 25G429."""
    with path.open("rb") as stream:
        magic = stream.read(8)
        if magic == b"BOMStore":
            if os.fstat(stream.fileno()).st_size > 256 * 1024**2:
                raise ValueError("Receipt exceeds 256 MiB")
            return magic + stream.read()
        if (
            not magic.startswith(b"xar!")
            or os.fstat(stream.fileno()).st_size != 18_391_199_226
        ):
            raise ValueError("Use post.bom or the original 25G429 InstallAssistant.pkg")
        # This build stores the entire ZIP member in one uncompressed disk
        # extent. Pin its bytes before decoding. No mounting or code execution.
        stream.seek(2_183_078_186)
        data = stream.read(14_124_074)
        if (
            hashlib.sha256(data).hexdigest()
            != "75d522972bc4aad84c989a79e396eae7614d4a3ebcf86d18d8ffb4d45f8b1dad"
        ):
            raise ValueError("The installer receipt does not match Tahoe build 25G429")
        return zlib.decompress(data, -zlib.MAX_WBITS)


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument(
        "bom",
        type=Path,
        help="installer post.bom or Tahoe build 25G429 InstallAssistant.pkg",
    )
    parser.add_argument("guest", type=Path, help="installed guest root")
    parser.add_argument("--json", action="store_true", help="include all bundle paths")
    args = parser.parse_args()
    try:
        data = load_receipt(args.bom)
        report = compare(bom_bundles(data), guest_bundles(args.guest))
    except (OSError, ValueError) as error:
        parser.error(str(error))
    report["bom_sha256"] = hashlib.sha256(data).hexdigest()
    if args.json:
        print(json.dumps(report, indent=2))
    else:
        print("BOM SHA-256", report["bom_sha256"])
        print("Installer  Guest  Same path  Group")
        for group, row in report["counts"].items():
            print(
                f"{row['installer']:9} {row['guest']:6} {row['same_path']:10}  {group}"
            )


if __name__ == "__main__":
    main()
