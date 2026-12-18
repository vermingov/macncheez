# SPDX-License-Identifier: GPL-3.0-or-later
"""Run with python3 -m unittest test_apps in this directory."""

import fcntl
import os
import plistlib
import shutil
import sqlite3
import struct
import subprocess
import tempfile
import unittest
from pathlib import Path
from unittest.mock import patch

os.environ.setdefault("MACNCHEEZ_ROOT", str(Path(__file__).resolve().parents[4]))
import apps
import disk_image
import finder


class BundleTest(unittest.TestCase):
    def setUp(self):
        tmp = tempfile.TemporaryDirectory()
        self.addCleanup(tmp.cleanup)
        self.directory = Path(tmp.name)
        self.bundle = self.directory / "Demo.app"
        self.binary = self.bundle / "Contents/MacOS/Demo"
        self.binary.parent.mkdir(parents=True)
        self.binary.write_bytes(
            struct.pack("<8I", 0xFEEDFACF, 0x1000007, 3, 2, 0, 0, 0, 0)
        )
        self.binary.chmod(0o755)
        self.plist = self.bundle / "Contents/Info.plist"
        self.plist.write_bytes(plistlib.dumps({"CFBundleExecutable": "Demo"}))
        self.destination = self.directory / "Applications"

    def terminal(self):
        root = self.directory / "test-root"
        data = root / "data/desktop"
        data.mkdir(parents=True)
        self.enterContext(
            patch.multiple(
                apps,
                ROOT=root,
                SYSTEM=root / "system",
                CATALOG=root / "catalog",
                APPS=self.destination,
                LEGACY_APPS=root / "legacy",
                DATA=data,
                TERMINAL=str(root / "system/iTerm.app"),
                LAUNCHER=root / "macncheez",
            )
        )
        # Redirect the absolute Linux application directory too. The guest
        # fixture must be independent of software installed on this machine.
        self.enterContext(
            patch.object(
                apps,
                "Path",
                side_effect=lambda name: (
                    root / "linux" if name == "/Applications" else Path(name)
                ),
            )
        )
        self.enterContext(
            patch.object(apps.pwd, "getpwuid")
        ).return_value.pw_name = "guest"
        self.prefix = apps.app_prefix(apps.TERMINAL)
        self.user = self.prefix / "Users/guest/Applications"
        self.system = self.prefix / "Applications"
        self.user.mkdir(parents=True)
        self.system.mkdir()

    def test_reopen_has_no_document_and_browser_keeps_url(self):
        self.terminal()
        app = apps.App("Demo", "", bundle=self.bundle, handles_web=True)
        prefix = apps.app_prefix(str(self.bundle.resolve()))
        prefix.mkdir(parents=True)
        with patch.object(apps.sp, "run") as run:
            with self.assertRaises(RuntimeError):
                apps.open_in_guest(app)
            run.assert_not_called()
            (prefix / ".init.pid").touch()
            target = "/Volumes/SystemRoot" + str(self.bundle.resolve())
            apps.open_in_guest(app)
            self.assertEqual(run.call_args.args[0][2:], [apps.CATALOG / "reopen", target])
            self.assertEqual(run.call_args.kwargs["env"]["DPREFIX"], str(prefix))
            url = "https://example.org/"
            apps.open_in_browser(app, url)
            self.assertEqual(run.call_args.args[0][2].name, "open")
            self.assertEqual(run.call_args.args[0][3:], ["-a", target, url])
            run.reset_mock()
            run.side_effect = subprocess.CalledProcessError(3, "reopen")
            with self.assertRaises(subprocess.CalledProcessError):
                apps.open_in_guest(app)
            run.assert_called_once()
            self.assertEqual(run.call_args.args[0][2], apps.CATALOG / "reopen")

    def test_guest_install_and_reopen(self):
        self.terminal()
        self.destination.mkdir()
        source = self.destination / "With Space.app"
        shutil.copytree(self.bundle, source)
        prefix = apps.app_prefix(str(source.resolve()))
        helper = Path(__file__).resolve().parents[1] / "desktop/stage-app"

        def stage():
            return subprocess.run(
                [helper, source], env=dict(os.environ, DPREFIX=str(prefix)),
                capture_output=True, timeout=10,
            ).returncode

        self.assertEqual(stage(), 0)
        self.assertEqual(stage(), 0)
        guest = prefix / "Applications" / source.name
        self.assertEqual((guest / "Contents/Info.plist").read_bytes(), self.plist.read_bytes())
        (prefix / ".init.pid").touch()
        app = apps.App("Demo", "", bundle=source, cpu="arm64")
        with patch.object(apps.sp, "run") as run:
            apps.open_in_guest(app)
            self.assertEqual(run.call_args.args[0][2:], [
                apps.CATALOG / "reopen", "/Applications/With Space.app"
            ])
        (guest / "extra").write_text("keep")
        self.assertNotEqual(stage(), 0)
        self.assertEqual((guest / "extra").read_text(), "keep")
        self.assertFalse((source / "extra").exists())
        guest.rename(guest.with_name("Saved.app"))
        guest.symlink_to(source)
        self.assertNotEqual(stage(), 0)

    def test_image_selection(self):
        volumes = self.directory / "Volumes"
        root = volumes / "Mounted"
        root.mkdir(parents=True)
        app = root / "Demo.app"
        (root / "Applications").symlink_to("/Applications")
        (root / "Link.app").symlink_to(self.bundle)
        entries = [{"mount-point": "/Volumes/Mounted"}, {"dev-entry": "/dev/disk1"}]
        with self.assertRaises(ValueError):
            disk_image.image_app(entries, volumes)
        shutil.copytree(self.bundle, app)
        self.assertEqual(disk_image.image_app(entries, volumes), app)
        for bad in ("/Volumes/../Mounted", "/Volumes/..", "/Volumes/SystemRoot", "/"):
            with self.assertRaises(ValueError):
                disk_image.image_app([{"mount-point": bad}], volumes)
        shutil.copytree(self.bundle, root / "Other.app")
        with self.assertRaises(ValueError):
            disk_image.image_app(entries, volumes)

    def test_registry_repair(self):
        prefix = self.directory / "finder"
        db = prefix / "private/var/db/launchservices.db"
        db.parent.mkdir(parents=True)
        with sqlite3.connect(db) as conn:
            conn.executescript("""
                CREATE TABLE globals(key, value);
                INSERT INTO globals VALUES('version','3');
                CREATE TABLE bundle(id INTEGER PRIMARY KEY AUTOINCREMENT);
                CREATE TABLE uti(id);
                CREATE TABLE uti_conforms(id);
                CREATE TABLE uti_icon(id);
            """)
        conn.close()
        saved = db.read_bytes()
        for marker in (prefix / ".init.pid", db.with_suffix(".db-journal")):
            marker.write_text(str(os.getpid()))
            self.assertFalse(finder.repair_empty_registry(prefix))
            marker.unlink()
        self.assertTrue(finder.repair_empty_registry(prefix))
        self.assertFalse(db.exists())
        (backup,) = db.parent.glob("launchservices.db.incomplete-*")
        self.assertEqual(backup.read_bytes(), saved)
        db.symlink_to(backup)
        self.assertFalse(finder.repair_empty_registry(prefix))
        db.unlink()
        for sql in (
            "INSERT INTO uti VALUES (1)",
            "CREATE TABLE app_doc(id)",
            "UPDATE globals SET value='4'",
        ):
            db.write_bytes(saved)
            with sqlite3.connect(db) as conn:
                conn.execute(sql)
            conn.close()
            self.assertFalse(finder.repair_empty_registry(prefix))
            self.assertTrue(db.exists())

    def test_interrupted_bundle_registry(self):
        prefix = self.directory / "installed.profile"
        db = prefix / "private/var/db/launchservices.db"
        db.parent.mkdir(parents=True)
        with sqlite3.connect(db) as conn:
            conn.executescript("""
                CREATE TABLE globals(key, value);
                INSERT INTO globals VALUES('version','3');
                CREATE TABLE bundle(id INTEGER PRIMARY KEY AUTOINCREMENT);
            """)
        conn.close()
        saved = db.read_bytes()
        with open(str(prefix) + ".run-lock", "a") as lock:
            fcntl.flock(lock, fcntl.LOCK_EX)
            self.assertFalse(finder.repair_empty_registry(prefix))
        with sqlite3.connect(db) as conn:
            conn.execute("INSERT INTO bundle DEFAULT VALUES")
        conn.close()
        self.assertFalse(finder.repair_empty_registry(prefix))
        with sqlite3.connect(db) as conn:
            conn.execute("DELETE FROM bundle")
        conn.close()
        self.assertFalse(finder.repair_empty_registry(prefix))
        db.write_bytes(saved)
        self.assertTrue(finder.repair_empty_registry(prefix))
        (backup,) = db.parent.glob("launchservices.db.incomplete-*")
        self.assertEqual(backup.read_bytes(), saved)

    def test_launch_preferences_are_explicit_and_scoped(self):
        target = self.bundle / "Contents/Resources/Tool.app"
        shutil.copytree(self.bundle / "Contents/MacOS", target / "Contents/MacOS")
        shutil.copyfile(self.plist, target / "Contents/Info.plist")
        default = (apps.LAUNCHER, "run", self.bundle)
        for option in (None, {}, {"software_rendering": "true"}, ["invalid"]):
            self.assertEqual(apps.desktop_command(self.bundle, option), default)
        relative = "Contents/Resources/Tool.app"
        options = {"workspace_child": relative, "software_rendering": True}
        command = apps.desktop_command(self.bundle, options)
        self.assertEqual(command[3], "--nested")
        self.assertEqual(command[4], target / "Contents/MacOS/Demo")
        self.assertEqual(command[5], "/Volumes/SystemRoot" + str(target))
        self.assertEqual(command[6:], (*default, "--disable-gpu"))
        linked = target.with_name("Other.app")
        linked.symlink_to(target)
        for item in (
            str(target),
            "../Demo.app",
            "Contents/Resources/Other.app",
            "Contents/Resources/../Resources/Tool.app",
            "Contents/Resources/Missing.app",
            "Contents/Info.plist",
            False,
        ):
            self.assertEqual(
                apps.desktop_command(self.bundle, {"workspace_child": item}), default
            )
        with patch.object(apps, "DATA", self.directory):
            config = self.directory / "launch-options.json"
            for entry in ("[]", "true", "{", "null"):
                config.write_text(entry)
                self.assertEqual(apps.launch_options(), {})
            config.write_text('{"Demo":{"software_rendering":true}}')
            self.assertIs(apps.launch_options()["Demo"]["software_rendering"], True)

    def test_terminal_ordinary_apps_and_utilities(self):
        self.terminal()
        paths = {
            self.user / "Demo.app",
            self.user / "Utilities/Personal Tool.app",
            self.system / "Shared.app",
            apps.DATA / "finder/Applications/Dragged.app",
            apps.DATA / "finder/Users/guest/Applications/Personal.app",
            self.system / "Utilities/Shared Tool.app",
        }
        for path in paths:
            shutil.copytree(self.bundle, path)
        for other in (
            self.user / "Extra/Nested.app",
            self.system / "Utilities/Extra/Deep.app",
            self.prefix / "Users/other/Applications/Other.app",
        ):
            shutil.copytree(self.bundle, other)
        self.assertEqual(set(dict(apps.guest_installs())), paths)
        registry = apps.registry()
        for path in paths:
            app = registry[str(path)]
            self.assertEqual(app.name, path.stem)
            self.assertEqual(app.bundle, path)
            self.assertEqual(app.command, (apps.LAUNCHER, "run", path))
            self.assertEqual(
                (app.kind, app.cpu, app.executable), ("macOS", "x86_64", "Demo")
            )

    def test_terminal_name_collisions(self):
        self.terminal()
        existing = self.destination / "Demo.app"
        preferred = self.user / "Second.app"
        collisions = [
            self.user / "dEmO.app",
            self.system / "SECOND.app",
            self.user / "system settings.app",
        ]
        for path in [existing, preferred, *collisions]:
            shutil.copytree(self.bundle, path)
        registry = apps.registry()
        self.assertIn(str(existing), registry)
        self.assertIn(str(preferred), registry)
        self.assertEqual(registry["settings"].kind, "MacnCheez")
        for path in collisions:
            self.assertNotIn(str(path), registry)

    def test_terminal_exclusions(self):
        self.terminal()
        hidden = self.user / "Demo.app"
        visible = self.system / "Utilities/Tool.app"
        for path in (hidden, visible):
            shutil.copytree(self.bundle, path)
        rules = apps.DATA / "excluded-installs.json"
        rules.write_text('["dEMo.App"]')
        self.assertEqual(list(dict(apps.guest_installs())), [visible])
        self.assertNotIn(str(hidden), apps.registry())
        for invalid in ("[", "{}", '["Demo.app", 1]'):
            rules.write_text(invalid)
            self.assertEqual(list(apps.guest_installs()), [])
        rules.unlink()
        self.assertIn(str(hidden), apps.registry())

    def test_terminal_install_in_progress(self):
        self.terminal()
        path = self.user / self.bundle.name
        plist = path / "Contents/Info.plist"
        binary = path / "Contents/MacOS/Demo"
        binary.parent.mkdir(parents=True)
        plist.write_bytes(b"<plist><dict>")
        self.assertNotIn(str(path), apps.registry())
        shutil.copyfile(self.plist, plist)
        self.assertNotIn(str(path), apps.registry())
        shutil.copyfile(self.binary, binary)
        self.assertNotIn(str(path), apps.registry())
        binary.chmod(0o755)
        self.assertIn(str(path), apps.registry())
        binary.unlink()
        self.assertNotIn(str(path), apps.registry())

    def test_terminal_filters_helpers_and_invalid_bundles(self):
        self.terminal()
        for name, metadata in (
            ("Background", {"LSBackgroundOnly": True}),
            ("Shortcut", {"MacnCheezLink": "link"}),
            ("Framework", {"CFBundlePackageType": "FMWK"}),
            ("Traversal", {"CFBundleExecutable": "../Demo"}),
            (".Hidden", {}),
            ("Control\nName", {}),
        ):
            contents = (
                shutil.copytree(self.bundle, self.user / (name + ".app")) / "Contents"
            )
            shutil.copy2(self.binary, contents / "Demo")
            (contents / "Info.plist").write_bytes(
                plistlib.dumps({"CFBundleExecutable": "Demo", **metadata})
            )
        self.assertEqual(list(apps.guest_installs()), [])

    def test_terminal_rejects_linked_paths(self):
        self.terminal()
        (self.user / "Utilities").symlink_to(self.directory)
        (self.user / "Escape.app").symlink_to(self.bundle)
        for name, target in (("Metadata", self.plist), ("Binary", self.binary)):
            path = shutil.copytree(self.bundle, self.system / (name + ".app"))
            link = path / target.relative_to(self.bundle)
            link.unlink()
            link.symlink_to(target)
        self.assertEqual(list(apps.guest_installs()), [])
        safe = shutil.copytree(self.bundle, self.user / "Safe.app")
        self.assertEqual(list(dict(apps.guest_installs())), [safe])

    def test_web_handlers(self):
        for types in (None, [None, "http"], [{"CFBundleURLSchemes": ["http"]}]):
            self.assertFalse(
                apps.declares_web(
                    {"CFBundleIdentifier": "demo", "CFBundleURLTypes": types}
                )
            )
        self.assertTrue(
            apps.declares_web(
                {
                    "CFBundleIdentifier": "demo",
                    "CFBundleURLTypes": [{"CFBundleURLSchemes": ["HTTP", "https"]}],
                }
            )
        )
        for url in (
            "file:///tmp/a",
            "https:",
            "http://host:99999/",
            "http://example.org/\ntext",
            "https://user:pass@example.org",
            "//example.org",
        ):
            self.assertFalse(apps.web_address(url))
        self.assertTrue(apps.web_address("https://example.org/A?B=c#D"))

    def test_link_cleanup(self):
        self.overlay()
        with patch.object(finder, "CATALOG", self.directory):
            src = self.directory / "Browser.app/Contents/Frameworks"
            src.mkdir(parents=True)
            (src / "LaunchServices").touch()
            (src / "LSBase").touch()
            finder.web_services(self.prefix, True)
            dest = self.prefix / finder.SERVICES
            self.assertTrue((dest / "LaunchServices").is_symlink())
            finder.web_services(self.prefix, False)
            self.assertEqual(list(dest.iterdir()), [])
            (dest / "LSBase").write_text("local")
            finder.web_services(self.prefix, True)
            finder.web_services(self.prefix, False)
            self.assertEqual((dest / "LSBase").read_text(), "local")
            self.assertFalse((dest / "LaunchServices").is_symlink())

    def test_browser_is_scoped(self):
        self.overlay()
        with (
            patch.object(finder, "CATALOG", self.directory),
            patch.object(finder.sp, "run") as run,
        ):
            browser = self.directory / "Browser.app/Contents/MacOS/Browser"
            browser.parent.mkdir(parents=True)
            browser.touch()
            finder.set_browser(apps.App("Demo", "", bundle=self.bundle))
            run.assert_not_called()
            finder.set_browser(
                apps.App("Demo", "", bundle=self.bundle, handles_web=True)
            )
            self.assertEqual(
                run.call_args.args[0][-2:],
                ["--set", "/Volumes/SystemRoot" + str(self.bundle.resolve())],
            )
            self.assertEqual(run.call_args.kwargs["env"]["DPREFIX"], str(self.prefix))

    def test_catalog_icon(self):
        import finder_icons

        pic = self.directory / "Demo.icns"
        pic.write_bytes(finder_icons.shell_icon("store"))
        self.assertEqual(finder_icons.art.bundle_image(pic, 57).get_width(), 57)
        for data in (
            b"",
            b"icns" + bytes(8),
            b"icns" + bytes.fromhex("00000010") + bytes(8),
        ):
            pic.write_bytes(data)
            self.assertIsNone(finder_icons.art.bundle_image(pic, 57))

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

    def test_arm_only(self):
        self.binary.write_bytes(
            struct.pack("<8I", 0xFEEDFACF, 0x100000C, 0, 2, 0, 0, 0, 0)
        )
        self.assertEqual(apps.macho.select(self.binary), "arm64")
        self.assertFalse(apps.intel_executable(self.binary))
        installed = apps.install_bundle(self.bundle, self.destination)
        with patch.dict(os.environ, MACNCHEEZ_ARM64_RUNTIME="/runtime/arm"):
            self.assertEqual(apps.runtime(installed), Path("/runtime/arm"))

    def test_universal(self):
        arm = struct.pack("<8I", 0xFEEDFACF, 0x100000C, 0, 2, 0, 0, 0, 0)
        intel = self.binary.read_bytes()
        for magic, layout in apps.macho.FAT.items():
            first = 8 + 2 * layout.size
            extra = (0,) if layout.size == 32 else ()
            table = (
                magic
                + struct.pack(">I", 2)
                + layout.pack(0x100000C, 0, first, 32, 0, *extra)
                + layout.pack(0x1000007, 3, first + 32, 32, 0, *extra)
            )
            self.binary.write_bytes(table + arm + intel)
            self.assertEqual(apps.macho.select(self.binary), "x86_64")
            self.assertEqual(apps.runtime(self.bundle), apps.ROOT / "runtime")
            for bad in (table, table + arm + arm, table + arm + intel[:-1]):
                self.binary.write_bytes(bad)
                self.assertIsNone(apps.bundle_info(self.bundle))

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
        with patch.multiple(finder, PREFIX=self.directory, SHARED=self.directory):
            _, _, _, request = next(finder.targets(registry))
            other = self.directory / ".macncheez-open-unknown"
            other.touch()
            request.touch()
            self.assertEqual(list(finder.requests(registry)), ["demo"])
            self.assertEqual(list(finder.requests(registry)), [])
            self.assertTrue(other.is_file())

    def overlay(self):
        self.prefix = self.directory / "finder"
        self.shared = self.prefix / "Users/Shared"
        self.shared.mkdir(parents=True)
        self.lower = self.directory / "runtime"
        self.lower.mkdir()
        changes = patch.multiple(
            finder,
            PREFIX=self.prefix,
            SHARED=self.shared,
            SYSTEM=self.lower,
            BRIDGE=self.binary,
        )
        changes.start()
        self.addCleanup(changes.stop)

    def test_appearance_overlay(self):
        self.overlay()
        with patch.object(finder, "APPEARANCE", self.directory):
            finder.link_frames()
            destination = self.prefix / finder.APPKIT
            self.assertFalse(destination.exists())
            folder = self.directory / "Frameworks"
            folder.mkdir()
            for item in ("AppKit", "HostUI"):
                (folder / item).touch()
            finder.link_frames()
            finder.link_frames()
            for item in ("AppKit", "HostUI"):
                self.assertEqual(
                    os.readlink(destination / item),
                    "/Volumes/SystemRoot" + str((folder / item).resolve()),
                )
            (destination / "HostUI").unlink()
            (destination / "AppKit").unlink()
            (destination / "AppKit").write_text("local")
            finder.link_frames()
            self.assertEqual((destination / "AppKit").read_text(), "local")
            self.assertFalse((destination / "HostUI").is_symlink())

    def test_appearance_preferences(self):
        self.overlay()
        with (
            patch.object(finder, "APPEARANCE", self.bundle / "Contents"),
            patch.object(finder.sp, "run") as run,
        ):
            finder.set_appearance(True)
            run.assert_not_called()
            self.binary.rename(self.binary.with_name("Appearance"))
            for dark, expected in ((True, "dark"), (False, "light")):
                finder.set_appearance(dark)
                self.assertEqual(run.call_args.args[0][-1], expected)
                self.assertEqual(
                    run.call_args.kwargs["env"]["DPREFIX"], str(self.prefix)
                )

    def test_shell_launchers(self):
        self.overlay()
        bundles = {
            "apps": "System/Applications/Apps.app",
            "store": "System/Applications/App Store.app",
            "settings": "System/Applications/System Settings.app",
            "search": "System/Library/CoreServices/Spotlight.app",
        }
        registry = {key: apps.App(key, "") for key in bundles}
        registry["unknown"] = apps.App("Unknown", "")
        finder.publish(registry)
        for key, _, token, request in finder.targets(registry):
            dest = self.prefix / bundles[key]
            self.assertFalse(dest.is_symlink())
            info = apps.bundle_info(dest)
            self.assertEqual(info["CFBundleExecutable"], "FinderLink")
            self.assertEqual(info["MacnCheezLink"], token)
            quick = self.prefix / "Applications" / dest.name
            self.assertFalse(quick.is_symlink())
            self.assertEqual(apps.bundle_info(quick), info)
            self.assertEqual(info["CFBundleIconFile"], "Icon.icns")
            icon = Path("Contents/Resources") / info["CFBundleIconFile"]
            self.assertEqual((quick / icon).read_bytes(), (dest / icon).read_bytes())
            request.touch()
            self.assertEqual(list(finder.requests(registry)), [key])
        self.assertEqual(len(list((self.prefix / "Applications").iterdir())), 4)
        self.assertEqual(list(self.lower.iterdir()), [])

    def test_shell_icons(self):
        from gi.repository import GdkPixbuf

        from finder_icons import shell_icon

        with self.assertRaises(ValueError):
            shell_icon("unknown")
        images = {shell_icon(key) for key in finder.SHELL_BUNDLES}
        self.assertEqual(len(images), 4)
        for data in images:
            self.assertEqual(struct.unpack_from(">4sI", data), (b"icns", len(data)))
            pos = 8
            for tag, size in (
                (b"ic08", 256),
                (b"ic07", 128),
                (b"icp6", 64),
                (b"icp5", 32),
                (b"icp4", 16),
            ):
                kind, length = struct.unpack_from(">4sI", data, pos)
                self.assertEqual(kind, tag)
                loader = GdkPixbuf.PixbufLoader.new_with_type("png")
                loader.write(data[pos + 8 : pos + length])
                loader.close()
                image = loader.get_pixbuf()
                self.assertEqual((image.get_width(), image.get_height()), (size, size))
                self.assertTrue(image.get_has_alpha())
                pos += length
            self.assertEqual(pos, len(data))

    def test_runtime_aliases(self):
        self.overlay()
        registry = {}
        for path in (
            "Applications/TextEdit.app",
            "Applications/Chess.app",
            "Applications/Utilities/Console.app",
            "Applications/Extra.app",
        ):
            bundle = self.lower / path
            shutil.copytree(self.bundle, bundle)
            # The upper layer has empty directories. OverlayFS supplies the files.
            (self.prefix / path / "Contents").mkdir(parents=True)
            registry[path] = apps.App(bundle.stem, "", kind="macOS", bundle=bundle)
        finder.publish(registry)
        for path in registry:
            alias = self.prefix / "System" / path
            if path.endswith("Extra.app"):
                self.assertFalse(os.path.lexists(alias))
                continue
            self.assertFalse(alias.is_symlink())
            target = alias / "Contents"
            self.assertFalse(target.readlink().is_absolute())
            self.assertEqual(target.resolve(), self.prefix / path / "Contents")
        self.assertEqual(list(finder.targets(registry)), [])

    def test_no_shadowing_or_replacement(self):
        self.overlay()
        original = self.prefix / "System/Applications/Apps.app"
        original.mkdir(parents=True)
        reserved = self.lower / "System/Applications/System Settings.app"
        reserved.mkdir(parents=True)
        broken = original.parent / "App Store.app"
        broken.symlink_to("missing")
        quick = self.prefix / "Applications/Spotlight.app"
        quick.parent.mkdir()
        quick.write_bytes(b"keep")
        registry = {key: apps.App(key, "") for key in finder.SHELL_BUNDLES}
        finder.publish(registry)
        finder.publish(registry)
        self.assertFalse((self.prefix / finder.SHELL_BUNDLES["settings"]).exists())
        self.assertEqual(list(original.iterdir()), [])
        self.assertEqual(list(reserved.iterdir()), [])
        self.assertEqual(broken.readlink(), Path("missing"))
        self.assertEqual(quick.read_bytes(), b"keep")

    def test_no_symlink_traversal(self):
        self.overlay()
        outside = self.directory / "outside"
        outside.mkdir()
        (self.prefix / "System").symlink_to(outside)
        (self.prefix / "Applications").symlink_to(outside)
        self.shared.rmdir()
        self.shared.symlink_to(outside)
        registry = {
            "store": apps.App("App Store", ""),
            "demo": apps.App("Demo", "", kind="macOS", bundle=self.bundle),
        }
        request = next(finder.targets(registry))[-1]
        request.touch()
        finder.publish(registry, reset=True)
        self.assertEqual(list(finder.requests(registry)), [])
        self.assertEqual(list(outside.iterdir()), [outside / request.name])

    def test_invalid_requests_preserved(self):
        self.overlay()
        registry = {"store": apps.App("App Store", "")}
        request = next(finder.targets(registry))[-1]
        request.write_bytes(b"keep")
        finder.publish(registry, reset=True)
        self.assertEqual(request.read_bytes(), b"keep")
        request.unlink()
        request.symlink_to(self.plist)
        self.assertEqual(list(finder.requests(registry)), [])
        self.assertTrue(request.is_symlink())

    def test_missing_bridge_and_bad_paths(self):
        self.overlay()
        registry = {"demo": apps.App("../Bad", "", kind="macOS", bundle=self.bundle)}
        finder.publish(registry)
        self.assertFalse((self.prefix / "Bad.app").exists())
        self.binary.unlink()
        finder.publish({"store": apps.App("App Store", "")})
        self.assertFalse((self.prefix / "System").exists())

    def test_store_bundles(self):
        if not apps.CATALOG.is_dir():
            self.skipTest("Build the app catalog first")
        self.assertTrue(apps.STORE)
        for name, _, _ in apps.STORE.values():
            self.assertIsNotNone(apps.bundle_info(apps.CATALOG / (name + ".app")))
        self.assertTrue(apps.intel_executable(finder.BRIDGE))


if __name__ == "__main__":
    unittest.main()
