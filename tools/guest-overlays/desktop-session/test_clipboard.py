# SPDX-License-Identifier: GPL-3.0-or-later
"""Integration checks with two disposable headless compositors, no host sockets."""

import os
import shutil
import subprocess as sp
import tempfile
import time
import unittest
from pathlib import Path

from session import finish

ROOT = Path(os.getenv("MACNCHEEZ_ROOT", Path(__file__).resolve().parents[4]))
BIN = ROOT / "desktop-bin"
HELPER = BIN / "mc-clipboard"


@unittest.skipUnless(
    HELPER.is_file()
    and (BIN / "sway").is_file()
    and shutil.which("wl-paste")
    and shutil.which("wl-copy"),
    "build the desktop and install wl-clipboard for integration tests",
)
class ClipboardTest(unittest.TestCase):
    def spawn(self, argv, env, stdin=sp.DEVNULL):
        process = sp.Popen(
            argv, stdin=stdin, env=env, stdout=sp.DEVNULL, stderr=sp.DEVNULL
        )
        self.addCleanup(finish, process)
        return process

    def endpoint(self):
        directory = tempfile.TemporaryDirectory()
        self.addCleanup(directory.cleanup)
        home = Path(directory.name)
        env = {
            "PATH": os.environ["PATH"],
            "HOME": str(home),
            "XDG_RUNTIME_DIR": str(home),
            "WLR_BACKENDS": "headless",
            "WLR_RENDERER": "pixman",
            "WLR_HEADLESS_OUTPUTS": "1",
        }
        conf = home / "headless.conf"
        conf.write_text(
            "xwayland disable\nswaybg_command -\nseat seat0 fallback true\n"
        )
        compositor = self.spawn([BIN / "sway", "-c", conf], env)
        for _ in range(120):
            self.assertIsNone(compositor.poll())
            for path in home.glob("wayland-*"):
                if path.is_socket():
                    return compositor, dict(env, WAYLAND_DISPLAY=str(path))
            time.sleep(0.025)
        self.fail("Isolated display did not start")

    def copy(self, env, payload, *flags, mime="text/plain"):
        proc = self.spawn(
            ["wl-copy", "--foreground", "--type", mime, *flags], env, sp.PIPE
        )
        proc.stdin.write(payload)
        proc.stdin.close()
        return proc

    def paste(self, env, *flags):
        result = sp.run(
            ["wl-paste", "--no-newline", *flags],
            env=env,
            check=False,
            stdin=sp.DEVNULL,
            stdout=sp.PIPE,
            stderr=sp.DEVNULL,
            timeout=2,
        )
        return result.stdout if result.returncode == 0 else None

    def expect(self, env, payload, *flags):
        for _ in range(50):
            if self.paste(env, *flags) == payload:
                return
            time.sleep(0.02)
        self.fail("Isolated clipboard did not reach expected state")

    def test_lazy_transfer(self):
        _, host = self.endpoint()
        _, guest = self.endpoint()
        proc = self.copy(host, b"single use", "--paste-once")
        self.spawn([HELPER, host["WAYLAND_DISPLAY"], guest["WAYLAND_DISPLAY"]], host)
        for _ in range(50):
            if self.paste(guest, "--list-types"):
                break
            time.sleep(0.02)
        else:
            self.fail("No clipboard MIME types advertised")
        self.assertIsNone(proc.poll())
        self.expect(guest, b"single use")
        proc.wait(2)
        self.expect(guest, None)

    def test_sensitive_hint(self):
        _, host = self.endpoint()
        _, guest = self.endpoint()
        if (
            b"--sensitive"
            not in sp.run(
                ["wl-copy", "--help"],
                check=False,
                env=host,
                stdout=sp.PIPE,
                stderr=sp.STDOUT,
            ).stdout
        ):
            self.skipTest("wl-clipboard lacks the sensitive flag")
        self.spawn([HELPER, host["WAYLAND_DISPLAY"], guest["WAYLAND_DISPLAY"]], host)
        self.copy(host, b"public")
        self.expect(guest, b"public")
        self.copy(host, b"test value", "--sensitive")
        self.expect(host, b"test value")
        self.expect(guest, None, "--list-types")

    def test_paste(self):
        outer, host = self.endpoint()
        _, guest = self.endpoint()
        src, dst = host["WAYLAND_DISPLAY"], guest["WAYLAND_DISPLAY"]
        self.assertNotEqual(src, dst)
        self.assertEqual(self.spawn([HELPER, src, src], host).wait(2), 2)
        first = "MacnCheez — Æøå\nline two  ".encode()
        self.copy(host, first)
        self.expect(host, first)
        bridge = self.spawn([HELPER, src, dst], host)
        self.expect(guest, first, "--type", "text/plain;charset=utf-8")
        self.expect(guest, first, "--type", "UTF8_STRING")
        self.copy(guest, b"inside")
        self.expect(guest, b"inside")
        self.expect(host, first)
        self.copy(host, b"primary", "--primary")
        self.expect(host, b"primary", "--primary")
        self.assertIsNone(self.paste(guest, "--primary"))
        self.assertEqual(self.paste(guest), b"inside")
        large = b"abc\n" * 65000
        self.copy(host, large, mime="text/plain;charset=UTF-8")
        self.expect(guest, large)
        self.copy(host, b"unsupported", mime="application/octet-stream")
        self.expect(host, b"unsupported")
        self.expect(guest, None)
        self.copy(host, b"final")
        self.expect(guest, b"final")
        sp.run(["wl-copy", "--clear"], env=host, check=True, timeout=2)
        self.expect(guest, None)
        self.assertIsNone(bridge.poll())
        finish(outer)
        bridge.wait(2)
