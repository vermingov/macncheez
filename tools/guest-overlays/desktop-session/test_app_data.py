# SPDX-License-Identifier: GPL-3.0-or-later
"""Exercise reset behavior with synthetic app profiles only."""

import fcntl
import os
from pathlib import Path
import tempfile
import unittest
from unittest.mock import patch

os.environ.setdefault("MACNCHEEZ_ROOT", str(Path(__file__).resolve().parents[4]))
import app_data
import apps


class DataTest(unittest.TestCase):
    def setUp(self):
        tmp = tempfile.TemporaryDirectory()
        self.addCleanup(tmp.cleanup)
        self.root = Path(tmp.name)
        self.enterContext(patch.object(apps, "DATA", self.root / "macncheez/desktop"))
        self.key = str(self.root / "Demo.app")
        self.target = self.root / "keep"
        self.target.mkdir()
        (self.target / "important").touch()

    def prepare(self, key):
        p, lock, login = app_data.profile(key)
        user = p / "Users" / login
        lib = user / "Library"
        for name in ("Preferences", "Application Support", "Caches", "Keychains"):
            folder = lib / name
            (folder / "test").mkdir(parents=True)
            (folder / "test/example").write_text("data")
        (lib / "Caches/link").symlink_to(self.target)
        (user / "Documents").symlink_to(self.target)
        (user / "Applications").mkdir()
        return p, lock, lib

    def test_isolated(self):
        _, _, other = self.prepare(self.key + ".other")
        for key in (self.key, "deepseek", "roblox"):
            with self.subTest(key=key):
                _, _, lib = self.prepare(key)
                self.assertTrue(app_data.clear(key))
                for folder in lib.iterdir():
                    self.assertEqual(list(folder.iterdir()), [])
                self.assertTrue((lib.parent / "Documents/important").exists())
                self.assertTrue((lib.parent / "Applications").is_dir())
                self.assertFalse(app_data.clear(key))
                self.assertTrue((other / "Preferences/test/example").is_file())

    def test_read_only_package(self):
        _, _, lib = self.prepare(self.key)
        root = lib / "Application Support"
        folder = root / "resources" / "module"
        folder.mkdir(parents=True)
        package = folder / "package.json"
        package.touch(mode=0o400)
        external = self.target / "important"
        external.chmod(0o400)
        (folder / "external").hardlink_to(external)
        for directory in (folder, folder.parent, root):
            directory.chmod(0o500)
        try:
            self.assertTrue(app_data.clear(self.key))
            self.assertEqual(root.stat().st_mode & 0o777, 0o500)
            self.assertEqual(list(root.iterdir()), [])
            self.assertEqual(external.stat().st_mode & 0o777, 0o400)
        finally:
            for directory in (root, folder.parent, folder):
                if directory.exists():
                    directory.chmod(0o700)

    def test_preflight_before_deletion(self):
        _, _, lib = self.prepare(self.key)
        root = lib / "Application Support"
        root.chmod(0o500)
        try:
            with patch.object(app_data.os, "unlink", side_effect=PermissionError):
                with self.assertRaises(PermissionError):
                    app_data.clear(self.key)
            self.assertEqual(root.stat().st_mode & 0o777, 0o500)
            boundary = lib / "Preferences/nested-mount"
            boundary.mkdir()
            mount = app_data._mount

            def fake_mount(fd):
                return -1 if os.path.samefile(fd, boundary) else mount(fd)

            with patch.object(app_data, "_mount", side_effect=fake_mount):
                with self.assertRaisesRegex(ValueError, "mounted folder"):
                    app_data.clear(self.key)
            self.assertTrue((root / "test/example").exists())
            self.assertEqual(root.stat().st_mode & 0o777, 0o500)
        finally:
            root.chmod(0o700)

    def test_idle_only(self):
        p, lock, lib = self.prepare(self.key)
        with lock.open("a") as f:
            fcntl.flock(f, fcntl.LOCK_EX)
            with self.assertRaises(RuntimeError):
                app_data.clear(self.key)
        (p / ".init.pid").write_text(str(os.getpid()))
        with self.assertRaises(RuntimeError):
            app_data.clear(self.key)
        self.assertTrue((lib / "Caches/test/example").exists())

    def test_refuse_redirected_paths(self):
        p, lock, lib = self.prepare(self.key)
        for link in (lock, lib / "WebKit"):
            link.symlink_to(self.target)
            with self.assertRaises(OSError):
                app_data.clear(self.key)
            link.unlink()
        self.assertTrue((lib / "Caches/test/example").exists())
        p.rename(self.root / "actual")
        p.symlink_to(self.root / "actual")
        with self.assertRaises(OSError):
            app_data.clear(self.key)
        self.assertTrue((self.target / "important").exists())

    def test_no_profile_or_shell(self):
        self.assertFalse(app_data.clear(self.key))
        for key in ("settings", "apps", apps.FINDER):
            with self.assertRaises(ValueError):
                app_data.clear(key)
