# SPDX-License-Identifier: GPL-3.0-or-later
"""Link only the four internal base constructors from Darling's NWProtocol.swift.

The compiler emits method descriptor aliases into the class descriptor. Use
its own typed offsets, keeping one copy of each base class in the runtime.
The input here is entirely compiler output for the two local source files.
"""
from pathlib import Path
import re

base = Path("build/base.ll").read_text()
unit = Path("build/framer.ll").read_text()
types = r'\$s7Network\d+NWProtocol(?:Definition|Metadata|Options)?C'
bodies = re.findall(r'^define swiftcc ptr @"(' + types + r'\w*cfc)"(.*?\n})', base, re.M | re.S)
aliases = re.findall(r'^@"(' + types + r'\w*cfCTq)" = alias %swift.method_descriptor, (.*)$', base, re.M)
if len(bodies) != 4 or len(aliases) != 4:
    raise SystemExit("Unexpected Network base layout. Check Swift version and submodule.")
for name, body in bodies:
    # Each internal constructor just assigns its arguments to stored fields.
    body = re.sub(r' #\d+ \{', ' {', body)
    if any(ref not in dict(bodies) for ref in re.findall(r'@"(.*?)"', body)):
        raise SystemExit("Unexpected initializer dependency")
    unit, count = re.subn(r'^declare swiftcc ptr @"' + re.escape(name) + r'".*$',
                          f'define internal swiftcc ptr @"{name}"{body}', unit, flags=re.M)
    assert count == 1
for name, offset in aliases:
    ref = f'constant ptr @"{name}"'
    assert unit.count(ref) == 1
    unit = unit.replace(ref, 'constant ptr ' + offset)
Path("build/linked-framer.ll").write_text(unit)
