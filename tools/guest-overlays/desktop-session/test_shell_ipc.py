# SPDX-License-Identifier: GPL-3.0-or-later
"""Drive the tree reader and subscription in isolation, without a display."""

import os
import subprocess as sp
import unittest
from unittest.mock import Mock, patch

with patch.dict(
    os.environ,
    {
        "HOME": "/nonexistent",
        "LANG": "C.UTF-8",
        "MC_SESSION": "/nonexistent",
        "MACNCHEEZ_ROOT": "/nonexistent",
        "GDK_BACKEND": "wayland",
        "WAYLAND_DISPLAY": "/nonexistent/wayland",
    },
    clear=True,
):
    import shell


TREE = b'{"nodes":[{"id":42,"app_id":"Demo","focused":true}]}'


class ShellIPCTests(unittest.TestCase):
    def setUp(self):
        self.ui = object.__new__(shell.Desktop)
        self.ui.views = {1: {"id": 1}}
        self.ui.active = 1
        self.ui.overview = self.ui.pending = None
        self.ui.arrangement = shell.Arrangement()
        self.ui.hidden = []
        self.ui.apps = {}
        self.ui.frame_apps = set()
        self.ui.pending_links = {}
        self.ui.mapped = set()
        self.ui.started = {}
        self.ui.current = Mock()
        self.ui.owner = Mock(return_value="demo")
        self.ui.build_dock = Mock()
        self.ui.dock_icons = {}
        self.ui.stop = Mock()

        self.glib = self.enterContext(patch.object(shell, "GLib"))
        self.thread = self.enterContext(patch.object(shell, "Thread"))
        self.stream = self.enterContext(patch.object(shell.sp, "Popen"))
        self.read = self.enterContext(patch.object(shell.sp, "check_output"))
        self.read.return_value = TREE
        self.ui.update()

    def worker(self):
        self.thread.call_args.kwargs["target"]()

    def idle(self):
        callback, *args = self.glib.idle_add.call_args.args
        self.assertFalse(callback(*args))

    def timer(self):
        delay, callback = self.glib.timeout_add.call_args.args
        self.assertFalse(callback())
        return delay

    def test_dock_focus_and_restore(self):
        self.ui.owners = {42: "demo"}
        self.ui.views = {42: {"hidden": False}}
        with patch.object(shell, "ipc") as send:
            self.ui.open("demo")
            send.assert_called_once_with("[con_id=42] focus")
            self.ui.views[42]["hidden"] = True
            self.ui.open("demo")
            send.assert_called_with("[con_id=42] scratchpad show")

    def test_dock_reopens_last_window_once_without_quitting(self):
        key = shell.TERMINAL
        proc = Mock(poll=lambda: None)
        self.ui.apps = {key: Mock(bundle=shell.Path(key))}
        self.ui.internal, self.ui.owners, self.ui.reopening = {}, {}, {}
        self.ui.running = {key: proc}
        self.ui.message = Mock()
        self.thread.reset_mock()
        self.ui.open(key)
        self.thread.assert_not_called()  # Still starting
        self.ui.mapped.add(key)
        with patch.object(shell, "open_in_guest") as send:
            self.ui.open(key)
            self.ui.open(key)
            self.thread.assert_called_once()
            self.worker()
            self.idle()
            send.assert_called_once_with(self.ui.apps[key])
        self.assertFalse(self.ui.reopening)
        self.ui.message.assert_not_called()
        proc.terminate.assert_not_called()

    def test_dock_reopens_windowless_app_after_startup(self):
        key = "/Applications/Example.app"
        self.ui.apps = {key: Mock(bundle=shell.Path(key))}
        self.ui.internal, self.ui.owners, self.ui.reopening = {}, {}, {}
        self.ui.running = {key: Mock(poll=lambda: None)}
        self.ui.started[key] = 100
        self.thread.reset_mock()
        self.glib.get_monotonic_time.return_value = 60_000_099
        self.ui.open(key)
        self.thread.assert_not_called()
        self.glib.get_monotonic_time.return_value += 1
        with patch.object(shell, "open_in_guest") as send:
            self.ui.open(key)
            self.ui.open(key)
            self.thread.assert_called_once()
            self.worker()
            self.idle()
            send.assert_called_once_with(self.ui.apps[key])
        self.assertNotIn(key, self.ui.mapped)

    def test_dock_quit_requires_explicit_confirmation(self):
        key = shell.TERMINAL
        proc = Mock()
        self.ui.apps = {key: Mock()}
        self.ui.apps[key].name = "Example"
        self.ui.running = {key: proc}
        self.ui.message = Mock(side_effect=[False, True])
        with patch.object(shell, "background") as job:
            self.ui.quit_app(key)
            job.assert_not_called()
            self.ui.quit_app(key)
            job.assert_called_once()

    def test_install_scan_only_refreshes_changes_and_catches_exit(self):
        self.ui.running = {}
        self.ui.install_snapshot, self.ui.scanning = None, False
        self.ui.reload_apps = Mock()
        self.ui.scan_installs()
        self.assertFalse(self.ui.scanning)
        self.ui.running[shell.FINDER] = Mock()
        with patch.object(shell, "guest_installs") as scan:
            scan.side_effect = [[], [], OSError(), ["new"], ["new", "last"]]
            for count in (1, 1, 1, 2, 3):
                if count == 3:
                    self.ui.running.clear()
                self.ui.scan_installs()
                self.ui.scan_installs()
                self.worker()
                self.idle()
                self.assertEqual(self.ui.reload_apps.call_count, count)
            self.ui.scan_installs()
            self.assertFalse(self.ui.scanning)
            self.assertEqual(scan.call_count, 5)

    def test_guest_receives_only_selected_web_handler(self):
        from pathlib import Path

        from apps import App

        self.ui.running, self.ui.started = {}, {}
        self.ui.portal = Mock(endpoint=Path("/example/links"))
        self.ui.prefs = {"browser": "selected"}
        folder = Path(__file__).resolve().parent
        with patch.dict(os.environ, {"MACNCHEEZ_WEB_BUNDLE": "stale"}):
            for valid in (True, False):
                self.ui.apps["selected"] = App(
                    "Web", "", bundle=folder, handles_web=valid
                )
                self.ui.launch("demo", ["example"])
                env = self.stream.call_args.kwargs["env"]
                self.assertEqual(
                    env["MACNCHEEZ_URL_SOCKET"], "/Volumes/SystemRoot/example/links"
                )
                self.assertEqual(
                    env.get("MACNCHEEZ_WEB_BUNDLE"),
                    "/Volumes/SystemRoot" + str(folder) if valid else None,
                )

    def test_launcher_tick_on_main_loop(self):
        self.stream.return_value.__enter__.return_value.stdout = [
            b'{"first":false,"payload":"macncheez-launcher"}',
        ]
        self.ui.watch()
        self.glib.idle_add.assert_called_once_with(self.ui.toggle_launcher)
        self.ui.search, self.ui.owners, self.ui.internal = None, {}, {}
        self.ui.open = Mock()
        self.idle()
        self.ui.open.assert_called_once_with("apps")
        window = Mock()
        self.ui.search = Mock(scope="Applications", window=window)
        self.assertFalse(self.ui.toggle_launcher())
        window.destroy.assert_called_once_with()

    def test_snapshot_applied_on_main_loop(self):
        self.read.assert_not_called()
        self.worker()
        self.assertEqual(self.ui.active, 1)
        self.ui.build_dock.assert_not_called()
        self.idle()
        self.assertEqual(self.ui.active, 42)
        self.assertEqual(self.ui.views.keys(), {42})
        self.ui.current.set_text.assert_called_once_with("Demo")
        self.ui.build_dock.assert_called_once()
        self.glib.timeout_add.assert_not_called()

    def test_failed_queries_preserve_views_then_recover_and_reset_delay(self):
        self.read.side_effect = [
            sp.TimeoutExpired("swaymsg", 2),
            sp.CalledProcessError(1, "swaymsg"),
            FileNotFoundError(),
            b"{",
            b"null",
            b'{"nodes":[{"app_id":"missing-id"}]}',
            TREE,
            b"no output",
        ]
        for delay in (250, 500, 1000, 2000, 4000, 4000):
            self.worker()
            self.idle()
            self.assertEqual(self.ui.views, {1: {"id": 1}})
            self.assertEqual(self.ui.active, 1)
            self.ui.stop.assert_not_called()
            self.assertEqual(self.timer(), delay)
        self.worker()
        self.idle()
        self.assertEqual(self.ui.active, 42)
        self.assertIsNone(self.ui.pending)
        self.ui.update()
        self.worker()
        self.idle()
        self.assertEqual(self.timer(), 250)

    def test_changes_during_read_coalesce_and_force_a_fresh_snapshot(self):
        self.stream.return_value.__enter__.return_value.stdout = [b"event"] * 100
        self.ui.watch()
        self.assertIn('"tick"', self.stream.call_args.args[0][-1])
        self.glib.idle_add.assert_called_once()
        self.idle()
        self.glib.timeout_add.assert_not_called()
        self.worker()
        self.idle()
        self.glib.timeout_add.assert_called_once()
        self.assertEqual(self.timer(), 45)
        self.read.return_value = b'{"nodes":[]}'
        self.worker()
        self.idle()
        self.assertEqual(self.ui.views, {})
        self.assertIsNone(self.ui.active)
        self.assertIsNone(self.ui.pending)

    def test_events_do_not_bypass_a_pending_retry(self):
        self.read.return_value = b""
        self.worker()
        self.idle()
        self.stream.return_value.__enter__.return_value.stdout = [b"event"]
        self.ui.watch()
        self.idle()
        self.glib.timeout_add.assert_called_once_with(250, self.ui.update)
        self.thread.assert_called_once()

    def test_subscription_tick_refreshes_an_idle_shell(self):
        self.worker()
        self.idle()
        self.stream.return_value.__enter__.return_value.stdout = [b'{"first":true}']
        self.ui.watch()
        self.idle()
        self.assertEqual(self.timer(), 45)
        self.read.return_value = b'{"nodes":[]}'
        self.worker()
        self.idle()
        self.assertIsNone(self.ui.active)
        self.assertEqual(self.ui.views, {})

    def test_stream_loss_reconnects_only_when_the_main_loop_runs(self):
        self.stream.return_value.__enter__.return_value.stdout = []
        self.ui.watch()
        self.stream.assert_called_once()
        self.glib.timeout_add_seconds.assert_called_once()
        delay, reconnect = self.glib.timeout_add_seconds.call_args.args
        self.assertGreaterEqual(delay, 1)
        self.assertFalse(reconnect())
        self.thread.assert_called_with(target=self.ui.watch, daemon=True)
        self.stream.side_effect = OSError()
        self.worker()
        self.assertEqual(self.stream.call_count, 2)
        self.assertEqual(self.glib.timeout_add_seconds.call_count, 2)
        self.ui.stop.assert_not_called()


if __name__ == "__main__":
    unittest.main()
