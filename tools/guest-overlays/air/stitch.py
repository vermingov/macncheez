#!/usr/bin/env python3
# SPDX-License-Identifier: GPL-3.0-or-later
"""Package visible layer functions for Darling's Iridium compute runtime."""
import argparse
from pathlib import Path
import plistlib
from struct import pack, unpack_from
import subprocess


def section(data, start, size):
    if start + size > len(data):
        raise ValueError("Truncated Metal container")
    return data[start:start + size]


def entries(data):
    # Container layout follows Iridium::AIR::Library, including the group
    # size field itself in the size of each function tag group.
    total, start, _, _, _, _, _, bc, length = unpack_from('<9Q', data, 16)
    if data[:4] != b'MTLB' or total != len(data):
        raise ValueError("Invalid Metal container")
    code = section(data, bc, length)
    count, = unpack_from('<I', data, start)
    start += 4
    for _ in range(count):
        size, = unpack_from('<I', data, start)
        group = section(data, start, size)
        start += size
        tags = {}
        pos = 4
        while section(group, pos, 4) != b'ENDT':
            tag, n = unpack_from('<4sH', group, pos)
            tags[tag] = section(group, pos + 6, n)
            pos += 6 + n
        if tags[b'TYPE'] != b'\x04':
            continue
        name = tags[b'NAME'].removesuffix(b'\0').decode()
        offset, = unpack_from('<Q', tags[b'OFFT'], 16)
        n, = unpack_from('<Q', tags.get(b'MDSZ', bytes(8)))
        yield name, section(code, offset, n or len(code) - offset)


def kernel(code):
    def tag(key, data):
        return pack('<4sH', key, len(data)) + data
    tags = (tag(b'NAME', b'darlingLayer\0') + tag(b'TYPE', b'\x02') +
            tag(b'MDSZ', pack('<Q', len(code))) + tag(b'OFFT', bytes(24)) + b'ENDT')
    group = pack('<II', 1, len(tags) + 4) + tags
    meta = pack('<I4s', 8, b'ENDT')
    start = 88 + len(group)
    header = pack('<4sHHHBBHH9Q', b'MTLB', 0x8001, 2, 2, 0, 0x81, 13, 0,
                  start + 16 + len(code), 88, len(group) - 4, start, 8,
                  start + 8, 8, start + 16, len(code))
    return header + group + meta + meta + code


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('compiler', type=Path)
    parser.add_argument('output', type=Path)
    parser.add_argument('libraries', nargs='+', type=Path)
    args = parser.parse_args()
    args.output.mkdir(parents=True, exist_ok=True)
    records = []
    for path in args.libraries:
        data = path.read_bytes()
        functions = [(path.stem, data)] if path.suffix == '.ll' else entries(data)
        for name, ir in functions:
            result = subprocess.run([args.compiler, name], input=ir, stdout=subprocess.PIPE, check=True)
            layout, code = result.stdout.split(b'\n', 1)
            filename = f'kernel-{len(records)}.metallib'
            (args.output / filename).write_bytes(kernel(code))
            records.append(dict(source=data, name=name, layout=layout.decode(), kernel=filename))
    if not records:
        raise ValueError("No visible functions")
    (args.output / 'index.plist').write_bytes(plistlib.dumps(records))


if __name__ == '__main__':
    main()
