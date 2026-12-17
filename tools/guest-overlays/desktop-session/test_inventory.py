# SPDX-License-Identifier: GPL-3.0-or-later
"""Synthetic fixtures derived from the public BOM format in COMPONENTS.md."""

import hashlib
import os
import tempfile
import unittest
from pathlib import Path
from struct import pack

from inventory import bom_bundles, compare, guest_bundles, load_receipt


def fixture(*, name=b"Two Words.app", parent=2, sibling=0, metadata=5, count=4):
    # A branch, two leaves, two directories and an app. File names ending
    # in .app are not counted. Directory IDs are unrelated to block indices.
    blocks = [
        b"",
        pack(">4s4I", b"tree", 1, 2, 4096, count),
        pack(">HH4I", 0, 1, 0, 0, 3, 0),
        pack(">HH6I", 1, 2, 4, 0, 7, 8, 9, 10),
        pack(">HH6I", 1, 2, sibling, 3, 11, 12, 13, 14),
        b"\x02",
        b"\x01",
        pack(">II", 49, 5),
        pack(">I", 0) + b".\0",
        pack(">II", 2, 5),
        pack(">I", 49) + b"Applications\0",
        pack(">II", 27, metadata),
        pack(">I", parent) + name + b"\0",
        pack(">II", 8, 6),
        pack(">I", 2) + b"file.app\0",
    ]
    names = pack(">IIB", 1, 1, 6) + b"Paths\0"
    content = bytearray(names)
    index = bytearray(pack(">I", len(blocks)))
    for block in blocks:
        index += pack(">II", 32 + len(content), len(block))
        content += block
    return (
        pack(
            ">8s6I",
            b"BOMStore",
            1,
            len(blocks) - 1,
            32 + len(content),
            len(index),
            32,
            len(names),
        )
        + content
        + index
    )


class InventoryTest(unittest.TestCase):
    def test_multiple_leaves_directories_only(self):
        self.assertEqual(bom_bundles(fixture()), {"/Applications/Two Words.app"})

    def test_malformed_records(self):
        good = fixture()
        for bad in (
            b"",
            good[:-1],
            good.replace(b"BOMStore", b"badmagic"),
            good.replace(b"Paths", b"Other"),
            fixture(count=5),
            fixture(count=3),
            fixture(sibling=3),
            fixture(metadata=100),
            fixture(parent=99),
            fixture(name=b"../bad.app"),
            fixture(name=b".."),
            fixture(name=b"bad\0name.app"),
        ):
            with self.subTest(header=bad[:32]), self.assertRaises(ValueError):
                bom_bundles(bad)

    def test_guest_scan_ignores_links_and_ordinary_files(self):
        with tempfile.TemporaryDirectory() as tmp:
            root = Path(tmp) / "runtime"
            with self.assertRaises(ValueError):
                guest_bundles(root)
            library = root / "System/Library"
            library.mkdir(parents=True)
            (library / "X.framework").mkdir()
            (library / "Y.framework").symlink_to("X.framework")
            (library / "file.app").touch()
            (library / "loop").symlink_to(root)
            self.assertEqual(guest_bundles(root), {"/System/Library/X.framework"})

    def test_reject_incomplete_package(self):
        with tempfile.TemporaryDirectory() as d:
            path = Path(d) / "InstallAssistant.pkg"
            path.write_bytes(b"xar!bad data")
            with self.assertRaises(ValueError):
                load_receipt(path)
            path.write_bytes(b"BOMStore-test")
            self.assertEqual(load_receipt(path), path.read_bytes())

    def test_exact_paths_and_subgroups(self):
        app = "/System/Applications/Editor.app"
        utility = "/System/Applications/Utilities/Tool.app"
        local = "/Applications/Editor.app"
        report = compare({app, utility}, {local, utility})
        self.assertEqual(report["guest_only"], [local])
        self.assertEqual(report["installer_only"], [app])
        self.assertEqual(report["same_path"], [utility])
        self.assertEqual(report["counts"][".app"]["installer"], 2)
        self.assertEqual(report["counts"]["/System/Applications"]["installer"], 1)

    @unittest.skipUnless(
        os.getenv("TAHOE_25G429_BOM"), "optional local Tahoe build 25G429 receipt"
    )
    def test_tahoe_receipt(self):
        data = load_receipt(Path(os.environ["TAHOE_25G429_BOM"]))
        self.assertEqual(
            hashlib.sha256(data).hexdigest(),
            "cbcb9e89e346e496da12586466b134680a679804d90e19ab24e1d32198dee88a",
        )
        bundles = bom_bundles(data)
        self.assertIn("/System/Applications/Apps.app", bundles)
        self.assertIn("/System/Library/CoreServices/Finder.app", bundles)
        self.assertIn(
            "/System/Library/ExtensionKit/Extensions/DesktopSettings.appex", bundles
        )
        counts = compare(bundles, set())["counts"]
        self.assertEqual(counts[".app"]["installer"], 319)
        self.assertEqual(counts["/System/Library/Frameworks"]["installer"], 296)
        self.assertEqual(counts["/System/Library/PreferencePanes"]["installer"], 40)


if __name__ == "__main__":
    unittest.main()
