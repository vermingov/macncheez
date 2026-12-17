# SPDX-License-Identifier: GPL-3.0-or-later
import os
import plistlib
import pwd
import tempfile
import unittest
from pathlib import Path
from unittest.mock import patch

import session_menu as menu


class SessionMenuTests(unittest.TestCase):
    def setUp(self):
        work = tempfile.TemporaryDirectory()
        self.addCleanup(work.cleanup)
        self.root = Path(work.name)
        self.login = pwd.getpwuid(os.getuid()).pw_name
        self.home = self.root / "Users" / self.login
        self.target = self.home / "Library/Preferences" / menu.FILE
        self.target.parent.mkdir(parents=True)

    def preferences(self):
        return plistlib.loads(self.target.read_bytes())

    def test_desktop_then_standalone(self):
        menu.change(self.root, True)
        self.assertEqual(self.preferences()[menu.STYLE], "screen")
        menu.change(self.root, False)
        self.assertFalse(self.target.exists())
        menu.change(self.root, False)
        self.assertFalse(self.target.exists())

    def test_interrupted_launch_restores_binary_and_keeps_app_changes(self):
        original = {menu.STYLE: "window", "MacncheezContinuousMouseMotion": True}
        self.target.write_bytes(plistlib.dumps(original, fmt=plistlib.FMT_BINARY))
        menu.change(self.root, True)
        menu.change(self.root, True)
        self.assertEqual(self.preferences()[menu.STYLE], "screen")
        changed = dict(self.preferences(), CustomSetting=42)
        self.target.write_bytes(plistlib.dumps(changed, fmt=plistlib.FMT_BINARY))
        menu.change(self.root, False)
        self.assertEqual(self.preferences(), dict(original, CustomSetting=42))
        self.assertTrue(self.target.read_bytes().startswith(b"bplist"))

    def test_existing_screen_does_not_change(self):
        self.target.write_bytes(plistlib.dumps({menu.STYLE: "screen"}))
        stamp = self.target.stat().st_ino
        menu.change(self.root, True)
        menu.change(self.root, False)
        self.assertEqual(self.target.stat().st_ino, stamp)

    def test_explicit_user_update_wins(self):
        menu.change(self.root, True)
        values = self.preferences()
        values[menu.STYLE] = "auto"
        self.target.write_bytes(plistlib.dumps(values))
        menu.change(self.root, False)
        self.assertEqual(self.preferences(), {menu.STYLE: "auto"})

    def test_known_guest_alias_only(self):
        if self.login == "guest":
            self.skipTest("The test login is already guest")
        self.home.rename(self.home.with_name("guest"))
        self.home.symlink_to("guest")
        menu.change(self.root, True)
        self.assertEqual(self.preferences()[menu.STYLE], "screen")
        menu.change(self.root, False)
        self.assertFalse(self.target.exists())
        self.home.unlink()
        self.home.symlink_to("../guest")
        with self.assertRaises(ValueError):
            menu.change(self.root, True)

    def test_redirected_file_is_never_followed(self):
        other = self.root / "other.plist"
        original = plistlib.dumps({menu.STYLE: "auto"})
        other.write_bytes(original)
        self.target.symlink_to(other)
        with self.assertRaises(OSError):
            menu.change(self.root, True)
        self.assertEqual(other.read_bytes(), original)

    def test_failed_replace_leaves_original_and_no_temp_file(self):
        original = plistlib.dumps({menu.STYLE: "window"})
        self.target.write_bytes(original)
        with (
            patch.object(os, "replace", side_effect=OSError),
            self.assertRaises(OSError),
        ):
            menu.change(self.root, True)
        self.assertEqual(self.target.read_bytes(), original)
        self.assertEqual(list(self.target.parent.iterdir()), [self.target])
