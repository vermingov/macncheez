#!/usr/bin/env python3
# SPDX-License-Identifier: GPL-3.0-or-later
"""Build a small offline index from IANA's public-domain zone.tab."""
import plistlib
import re
import sys
from pathlib import Path


def degrees(field):
    sign, whole, minutes, seconds = field
    if int(minutes) >= 60 or int(seconds or 0) >= 60:
        raise ValueError(field)
    value = int(whole) + int(minutes) / 60 + int(seconds or 0) / 3600
    return -value if sign == "-" else value


def places(path):
    for line in path.read_text(encoding="utf-8").splitlines():
        if not line or line.startswith("#"):
            continue
        country, pair, zone, *_ = line.split("\t")
        coordinates = re.fullmatch(r"([+-])(\d{2})(\d{2})(\d{2})?([+-])(\d{3})(\d{2})(\d{2})?", pair)
        if not coordinates:
            raise ValueError(pair)
        parts = coordinates.groups()
        name = zone.split("/")[-1].replace("_", " ")
        yield dict(name=name, address=f"{name}, {country}",
                   latitude=degrees(parts[:4]), longitude=degrees(parts[4:]))


if __name__ == "__main__":
    with open(sys.argv[2], "wb") as target:
        plistlib.dump(list(places(Path(sys.argv[1]))), target, fmt=plistlib.FMT_BINARY)
