# SPDX-License-Identifier: GPL-3.0-or-later
"""Run the real desktop launcher with a disposable lock and private CLI fixtures."""

import fcntl
import json
import subprocess as sp
import tempfile
import unittest
from pathlib import Path

SESSION = Path(__file__).resolve().with_name("session")
CLIENT = {"pid": 1729, "mapped": True, "class": "macncheez-desktop"}
OTHER = {**CLIENT, "pid": 81, "class": "other"}
LUA = 'dispatch hl.dsp.focus({ window = "pid:1729" })'
LEGACY = "dispatch focuswindow pid:1729"
HYPRCTL = """
case "$*" in
    "-j clients") echo "$CLIENTS" ;;
    "-j activewindow") echo "$ACTIVE" ;;
    dispatch*)
        echo "$*" >>dispatches
        if [[ $LEGACY == yes && $# == 2 ]]; then
            echo "Invalid dispatcher"
            exit 1
        fi
        echo ok ;;
    *) exit 2 ;;
esac
"""


class LayoutTests(unittest.TestCase):
    def test_launcher_is_scoped_to_own_fullscreen_window(self):
        import os
        from unittest.mock import patch

        from session import launcher_allowed

        env = {
            "HYPRLAND_INSTANCE_SIGNATURE": "test",
            "SWAYSOCK": f"/tmp/sway-ipc.{os.getuid()}.1729.sock",
        }
        with (
            patch.dict(os.environ, env, clear=True),
            patch("session.sp.check_output") as request,
        ):
            for mode in (0, 1, 2, 3):
                request.return_value = json.dumps({**CLIENT, "fullscreen": mode})
                self.assertEqual(launcher_allowed(), mode in (2, 3))
            for window in (OTHER, {**CLIENT, "mapped": False}, {**CLIENT, "pid": 91}):
                request.return_value = json.dumps({**window, "fullscreen": 2})
                self.assertFalse(launcher_allowed())
            request.side_effect = sp.TimeoutExpired("hyprctl", 1)
            self.assertFalse(launcher_allowed())

    def test_main_keyboard_and_fallback(self):
        from unittest.mock import patch

        from session import keyboard_environment

        env = {"HYPRLAND_INSTANCE_SIGNATURE": "test"}
        with patch("session.sp.check_output") as request:
            self.assertEqual(keyboard_environment({}), {})
            request.assert_not_called()
            main = {
                "main": True,
                "layout": "dk",
                "variant": "nodeadkeys",
                "options": "compose:ralt",
            }
            request.return_value = json.dumps({"keyboards": [{"layout": "us"}, main]})
            keys = keyboard_environment(env)
            self.assertNotIn("XKB_DEFAULT_RULES", keys)
            self.assertNotIn("XKB_DEFAULT_MODEL", keys)
            self.assertEqual(keys["XKB_DEFAULT_LAYOUT"], "dk")
            self.assertEqual(keys["XKB_DEFAULT_VARIANT"], "nodeadkeys")
            self.assertEqual(keys["XKB_DEFAULT_OPTIONS"], "compose:ralt")
            with patch(
                "session.sp.run", side_effect=sp.CalledProcessError(1, ["xkbcli"])
            ):
                self.assertEqual(keyboard_environment(env), {})
            for malformed in (None, {}, {"keyboards": [{**main, "layout": "dk;exit"}]}):
                request.return_value = json.dumps(malformed)
                self.assertEqual(keyboard_environment(env), {})
            request.side_effect = sp.TimeoutExpired("hyprctl", 1)
            self.assertEqual(keyboard_environment(env), {})


class ActivationTests(unittest.TestCase):
    def setUp(self):
        self.home = Path(self.enterContext(tempfile.TemporaryDirectory()))
        tools = self.home / "desktop-bin"
        tools.mkdir()
        for name, body in {
            "hyprctl": HYPRCTL,
            "sway": "exit 2",
            "swaymsg": "exit 2",
            "dbus-run-session": 'echo "$*" >>starts',
        }.items():
            program = tools / name
            program.write_text("#!/bin/bash\n" + body + "\n")
            program.chmod(0o700)

    def launch(self, clients, *, held=True, legacy=False, active=CLIENT):
        log = self.home / "dispatches"
        log.write_text("")
        with (self.home / "macncheez-desktop.lock").open("a") as lock:
            if held:
                fcntl.flock(lock, fcntl.LOCK_EX)
            result = sp.run(
                [SESSION],
                cwd=self.home,
                env={
                    "PATH": "/usr/bin:/bin",
                    "HOME": str(self.home),
                    "XDG_RUNTIME_DIR": str(self.home),
                    "MACNCHEEZ_ROOT": str(self.home),
                    "HYPRLAND_INSTANCE_SIGNATURE": "test",
                    "XDG_CURRENT_DESKTOP": "Hyprland",
                    "WAYLAND_DISPLAY": "wayland-test",
                    "CLIENTS": clients,
                    "ACTIVE": json.dumps(active),
                    "LEGACY": "yes" if legacy else "no",
                },
                capture_output=True,
                check=False,
                timeout=6,
            )
        starts = self.home / "starts"
        if held:
            self.assertFalse(
                starts.exists(), "Duplicate launch started a second session"
            )
        else:
            self.assertEqual(
                starts.read_text().splitlines(), [f"-- python3 -Es {SESSION}.py"]
            )
        return result.returncode, log.read_text().splitlines()

    def test_uncontended_launch(self):
        self.assertEqual(self.launch("[]", held=False), (0, []))

    def test_raise_existing_desktop(self):
        clients = json.dumps([OTHER, {**CLIENT, "pid": 4, "mapped": False}, CLIENT])
        self.assertEqual(self.launch(clients), (0, [LUA]))
        self.assertEqual(self.launch(clients, legacy=True), (0, [LUA, LEGACY]))

    def test_refuse_ambiguous_or_malformed_clients(self):
        for clients in (
            "bad JSON",
            "[]",
            json.dumps([OTHER]),
            json.dumps([CLIENT, {**CLIENT, "pid": 44}]),
            json.dumps([{**CLIENT, "pid": True}]),
            json.dumps([{**CLIENT, "pid": "1729"}]),
        ):
            with self.subTest(clients=clients):
                self.assertEqual(self.launch(clients), (1, []))

    def test_successful_dispatch_must_actually_focus_desktop(self):
        for active in ({**CLIENT, "pid": 29}, {**CLIENT, "class": "other"}):
            with self.subTest(active=active):
                status, calls = self.launch(json.dumps([CLIENT]), active=active)
                self.assertEqual(status, 1)
                self.assertIn(LUA, calls)
