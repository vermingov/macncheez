# SPDX-License-Identifier: GPL-3.0-or-later
"""File search must avoid hidden paths, packages, links and special files."""

import os
import tempfile
import unittest
from pathlib import Path

from documents import file_list, size_text, text_preview


class DocumentsTests(unittest.TestCase):
    def setUp(self):
        tmp = tempfile.TemporaryDirectory()
        self.addCleanup(tmp.cleanup)
        self.root = Path(tmp.name)
        self.docs = self.root / "Documents"
        self.docs.mkdir()

    def test_scoped_files(self):
        for name in ["Visible", "Editor.app", ".secret", "a/b/c"]:
            folder = self.docs / name
            folder.mkdir(parents=True)
            (folder / "item.txt").write_text("example")
        (self.docs / ".ignore").touch()
        (self.docs / "file.txt").touch()
        (self.docs / "link").symlink_to(self.root)
        (self.docs / "file-link").symlink_to("file.txt")
        os.mkfifo(self.docs / "pipe")
        self.assertEqual(
            file_list([self.docs, self.root / "missing"]),
            [self.docs / "file.txt", self.docs / "Visible/item.txt"],
        )
        self.assertEqual(file_list([self.docs], depth=0), [self.docs / "file.txt"])
        self.assertEqual(file_list([self.docs], limit=0), [])

    def test_preview_no_symlinks_or_devices(self):
        path = self.docs / "preview.txt"
        path.symlink_to(self.root / "missing")
        with self.assertRaises(OSError):
            text_preview(path)
        path.unlink()
        os.mkfifo(path)
        with self.assertRaises(ValueError):
            text_preview(path)

    def test_bounded_text(self):
        path = self.docs / "sample.txt"
        path.write_text("test" + chr(0))
        self.assertIsNone(text_preview(path))
        path.write_text("ü" * 70000)
        self.assertEqual(text_preview(path), "ü" * 65536 + "\n…")
        self.assertEqual(size_text(1000), "1.0 KB")
        self.assertEqual(size_text(1_234_567), "1.2 MB")
