# SPDX-License-Identifier: GPL-3.0-or-later
"""Run with python3 -m unittest test_apps in this directory."""

import os
import plistlib
import tempfile
import unittest
from pathlib import Path
from unittest.mock import patch

os.environ.setdefault("MACNCHEEZ_ROOT", str(Path(__file__).resolve().parents[4]))
import apps
import finder


class BundleTest(unittest.TestCase):
    def setUp(self):
        tmp = tempfile.TemporaryDirectory()
        self.addCleanup(tmp.cleanup)
        self.directory = Path(tmp.name)
        self.bundle = self.directory / "Demo.app"
        self.binary = self.bundle / "Contents/MacOS/Demo"
        self.binary.parent.mkdir(parents=True)
        self.binary.write_bytes(bytes.fromhex("cffaedfe07000001") + bytes(24))
        self.binary.chmod(0o755)
        self.plist = self.bundle / "Contents/Info.plist"
        self.plist.write_bytes(plistlib.dumps({"CFBundleExecutable": "Demo"}))
        self.destination = self.directory / "Applications"

    def test_import(self):
        new = apps.install_bundle(self.bundle, self.destination)
        self.assertEqual(apps.bundle_info(new)["CFBundleExecutable"], "Demo")
        with self.assertRaises(FileExistsError):
            apps.install_bundle(self.bundle, self.destination)

    def test_unsupported(self):
        for header in (b"\x7fELF", bytes.fromhex("cffaedfe0c000001"), b"#!/bin/bash"):
            self.binary.write_bytes(header)
            with self.assertRaises(ValueError):
                apps.install_bundle(self.bundle, self.destination)

    def test_universal(self):
        self.binary.write_bytes(
            bytes.fromhex("cafebabe000000020100000c")
            + bytes(16)
            + bytes.fromhex("01000007")
            + bytes(16)
        )
        self.assertIsNotNone(apps.bundle_info(self.bundle))

    def test_metadata(self):
        self.plist.write_bytes(b"<plist><dict>")
        self.assertIsNone(apps.bundle_info(self.bundle))
        self.plist.write_bytes(plistlib.dumps({"CFBundleExecutable": "../Demo"}))
        self.assertIsNone(apps.bundle_info(self.bundle))

    def test_link_outside(self):
        (self.bundle / "link").symlink_to("../external")
        with self.assertRaises(ValueError):
            apps.install_bundle(self.bundle, self.destination)
        self.assertFalse((self.destination / "Demo.app").exists())

    def test_finder_requests(self):
        registry = {"demo": apps.App("Demo", "", kind="macOS", bundle=self.bundle)}
        with patch.object(finder, "SHARED", self.directory):
            _, _, _, request = next(finder.targets(registry))
            other = self.directory / ".macncheez-open-unknown"
            other.touch()
            request.touch()
            self.assertEqual(list(finder.requests(registry)), ["demo"])
            self.assertEqual(list(finder.requests(registry)), [])
            self.assertTrue(other.is_file())

    def test_store_bundles(self):
        if not apps.CATALOG.is_dir():
            self.skipTest("Build the app catalog first")
        self.assertTrue(apps.STORE)
        for name, _, _ in apps.STORE.values():
            self.assertIsNotNone(apps.bundle_info(apps.CATALOG / (name + ".app")))
        self.assertTrue(apps.intel_executable(finder.BRIDGE))


if __name__ == "__main__":
    unittest.main()
