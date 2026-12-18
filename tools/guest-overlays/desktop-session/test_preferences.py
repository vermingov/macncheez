# SPDX-License-Identifier: GPL-3.0-or-later
"""Test the shell controls on a private Xvfb display with a fresh profile."""

import json
import os
import shutil
import subprocess
import sys
import tempfile
import unittest
from pathlib import Path


class PreferenceTest(unittest.TestCase):
    @unittest.skipUnless(
        shutil.which("xvfb-run") and shutil.which("xauth"),
        "requires xvfb-run and xauth",
    )
    def test_isolated_controls(self):
        with tempfile.TemporaryDirectory() as home:
            subprocess.run(
                [
                    "xvfb-run",
                    "-a",
                    "dbus-run-session",
                    "--",
                    sys.executable,
                    "-Es",
                    "-c",
                    "from test_preferences import PreferenceTest; PreferenceTest().exercise()",
                ],
                cwd=Path(__file__).parent,
                env={
                    "PATH": os.environ["PATH"],
                    "HOME": home,
                    "XDG_RUNTIME_DIR": home,
                    "MACNCHEEZ_ROOT": home,
                    "MC_SESSION": home,
                    "GDK_BACKEND": "x11",
                    "GSETTINGS_BACKEND": "memory",
                    "GIO_USE_VFS": "local",
                    "NO_AT_BRIDGE": "1",
                    "G_DEBUG": "fatal-criticals",
                },
                timeout=25,
                check=True,
            )

    def exercise(self):
        # Import GTK only inside the isolated process. Skip startup of the
        # compositor, app registry, Finder bridge and window monitor.
        from unittest.mock import Mock, patch

        import shell
        from apps import App
        from preferences import ACCESS, QUICK, RANGES, Gtk, control_center
        from shell import Desktop

        def walk(root):
            yield root
            if isinstance(root, Gtk.Container):
                for child in root.get_children():
                    yield from walk(child)

        def find(root, kind, name=None):
            for item in walk(root):
                if isinstance(item, kind) and (
                    name is None or item.get_accessible().get_name() == name
                ):
                    return item
            self.fail(f"Missing control {name or kind}")

        commands = []
        shell.ipc = commands.append
        d = Desktop.__new__(Desktop)
        d.views, d.frame_apps = {}, set()
        d.changing_appearance = False
        d.apps = {"settings": App("System Settings", "preferences-system")}
        d.apps["demo"] = App("Web Demo", "", handles_web=True)
        d.install_snapshot, d.scanning = None, False
        d.internal, d.owners, d.refreshers, d.running = {}, {}, {}, {}
        d.theme = Gtk.Settings.get_default()
        d.clock, d.status, d.panel = Gtk.Label(), Gtk.Label(), Gtk.Box()
        d.prefs = shell.DEFAULTS.copy()
        d.canvas = shell.Surface(d)
        d.build_dock = lambda: None
        shell.SETTINGS.parent.mkdir(parents=True)
        shell.preferences.apply_theme(d)
        d.open_settings()
        window = d.internal["settings"]
        self.assertFalse(shell.SETTINGS.exists())
        search = find(window, Gtk.SearchEntry)
        pages = find(window, Gtk.Stack)
        for query, page in [
            ("no such setting", "empty"),
            ("24 hour", "menu"),
            ("wallpaper", "wallpaper"),
            ("grid", "desktop"),
            ("contrast", "accessibility"),
        ]:
            search.set_text(query)
            self.assertEqual(pages.get_visible_child_name(), page)
        d.open_settings("desktop")
        self.assertEqual(search.get_text(), "")
        find(window, Gtk.ComboBoxText, "Default web browser").set_active_id("demo")
        self.assertEqual(d.prefs["browser"], "demo")
        self.assertEqual(shell.DEFAULTS["browser"], shell.WEB)
        d.mapped, d.pending_links = set(), {}
        d.running["demo"] = Mock()
        d.running["demo"].poll.return_value = None
        d.started = {"demo": shell.GLib.get_monotonic_time()}
        url = "https://example.invalid/Second?x=1"
        with (
            patch.object(shell, "background", side_effect=lambda job, done: job()),
            patch.object(shell, "open_in_browser") as send,
            patch.object(d, "launch") as launch,
        ):
            d.browse(url)
            send.assert_not_called()
            self.assertEqual(d.pending_links["demo"], url)
            d.mapped.add("demo")
            d.overview = None
            d.arrangement, d.current, d.hidden = Mock(), Mock(), []
            d.tree_changed = False
            d.update({"nodes": []})
            send.assert_called_once_with(d.apps["demo"], url)
            self.assertFalse(d.pending_links)
            d.running["demo"].poll.return_value = 0
            d.browse(url)
            launch.assert_called_once_with("demo", (url,))
            self.assertNotIn("demo", d.running)
        self.assertIs(d.internal["settings"], window)
        import desktop_proxy
        d.open_settings("network")
        mode = find(window, Gtk.ComboBoxText, "Type")
        field = find(window, Gtk.Entry, "Host and port")
        save = find(window, Gtk.Button, "Save proxy")
        self.assertFalse(field.get_sensitive())
        mode.set_active_id("socks5")
        field.set_text("127.0.0.1:1080")
        with patch.object(desktop_proxy, "HELPER", Path(sys.executable)):
            save.clicked()
            self.assertEqual(desktop_proxy.read_config(), "socks5://127.0.0.1:1080")
            mode.set_active_id("off")
            save.clicked()
            self.assertEqual(desktop_proxy.read_config(), "")
        d.open_settings("applications")
        key = str(Path.home() / "Demo.app")
        d.apps[key] = App("Demo", "", bundle=Path(key))
        d.busy = set()
        d._settings_view.refresh_apps()
        clear = find(window, Gtk.Button, "Clear App Data")
        self.assertFalse(clear.get_sensitive())
        find(window, Gtk.ComboBoxText, "Application").set_active_id(key)
        self.assertTrue(clear.get_sensitive())
        with (patch.object(d, "message", return_value=False) as message,
              patch.object(shell.app_data, "clear", return_value=True) as reset,
              patch.object(shell, "background", side_effect=lambda job, done: done(job(), None))):
            clear.clicked()
            reset.assert_not_called()
            message.return_value = True
            d.running[key] = Mock()
            clear.clicked()
            reset.assert_not_called()
            del d.running[key]
            clear.clicked()
            reset.assert_called_once_with(key)
            self.assertFalse(d.busy)
        d.open_settings("desktop")
        for key, (low, high) in RANGES.items():
            slider = find(window, Gtk.Scale, QUICK[key][0])
            slider.set_value(-100)
            self.assertEqual(d.prefs[key], low)
            slider.set_value(1000)
            self.assertEqual(d.prefs[key], high)
        d.canvas.size(44)
        self.assertEqual(find(window, Gtk.Scale, QUICK["icon_size"][0]).get_value(), 44)

        d.open_settings("appearance")
        find(window, Gtk.Button, "Purple").clicked()
        find(window, Gtk.Button, "Dark").clicked()
        self.assertTrue(d.theme.get_property("gtk-application-prefer-dark-theme"))
        self.assertEqual(commands[-1], shell.frame_theme.command(True))
        d.open_settings("accessibility")
        for name in ACCESS.values():
            find(window, Gtk.Switch, name).set_active(True)
        self.assertFalse(d.theme.get_property("gtk-enable-animations"))

        parent = Gtk.Window()
        trigger = Gtk.Button()
        parent.add(trigger)
        parent.show_all()
        panel = control_center(d, trigger)
        find(panel, Gtk.ToggleButton, "Snap desktop icons to grid").clicked()
        self.assertTrue(find(window, Gtk.Switch, "Snap to grid").get_active())
        find(panel, Gtk.Button, "Edit Controls").clicked()
        find(panel, Gtk.Button, "−  Dark Mode").clicked()
        find(panel, Gtk.Button, "Done").clicked()
        panel.popdown()
        parent.destroy()
        window.destroy()

        saved = json.loads(shell.SETTINGS.read_text())
        self.assertNotIn("dark", saved["controls"])
        self.assertEqual(saved["accent"], "Purple")
        self.assertTrue(saved["snap"])
        self.assertEqual(saved["icon_size"], 44)
        self.assertEqual(saved["accessibility"], dict.fromkeys(ACCESS, True))


if __name__ == "__main__":
    unittest.main()
