# SPDX-License-Identifier: GPL-3.0-or-later
"""Exercise the desktop supervisor without starting a compositor or a shell."""

import io
import signal
import subprocess as sp
import tempfile
import unittest
from pathlib import Path
from unittest.mock import Mock, patch

import session


def child(code):
    process = Mock(spec=sp.Popen)
    process.poll.return_value = code
    process.args = ["private-argument"]
    if code is None:
        process.wait.side_effect = sp.TimeoutExpired(process.args, 0.25)
    return process


class SessionExitTests(unittest.TestCase):
    def setUp(self):
        self.errors = io.StringIO()
        redirect = patch.object(session.sys, "stderr", self.errors)
        redirect.start()
        self.addCleanup(redirect.stop)

    def test_compositor_abort_precedes_shell_disconnect(self):
        for shell_code in (None, 0, 1):
            with self.subTest(shell=shell_code):
                self.errors.seek(0)
                self.errors.truncate()
                result = session.supervise(
                    child(-signal.SIGABRT), child(shell_code), None
                )
                self.assertEqual(result, 128 + signal.SIGABRT)
                self.assertEqual(
                    self.errors.getvalue(),
                    f"MacnCheez Desktop compositor exited with signal SIGABRT ({signal.SIGABRT.value})\n",
                )

    def test_compositor_exits_between_polls(self):
        compositor = child(None)
        compositor.wait.side_effect = [-signal.SIGSEGV]
        result = session.supervise(compositor, child(1), None)
        self.assertEqual(result, 128 + signal.SIGSEGV)
        self.assertIn("compositor exited with signal SIGSEGV", self.errors.getvalue())

    def test_shell_failure_with_live_compositor(self):
        result = session.supervise(child(None), child(7), None)
        self.assertEqual(result, 7)
        self.assertEqual(
            self.errors.getvalue(), "MacnCheez Desktop shell exited with status 7\n"
        )

    def test_clean_quit_and_outer_close_are_silent(self):
        self.assertEqual(session.supervise(child(None), child(0), None), 0)
        self.assertEqual(session.supervise(child(0), child(1), None), 0)
        closing = child(None)
        closing.wait.side_effect = [0]
        self.assertEqual(session.supervise(closing, child(1), None), 0)
        self.assertEqual(self.errors.getvalue(), "")

    @patch.object(session.time, "sleep")
    def test_clipboard_failure_does_not_close_desktop(self, sleep):
        shell = child(None)
        shell.poll.side_effect = [None, None, 0]
        clipboard = child(1)
        self.assertEqual(session.supervise(child(None), shell, clipboard), 0)
        self.assertEqual(sleep.call_count, 2)
        clipboard.poll.assert_called_once()
        self.assertEqual(self.errors.getvalue(), "")

    def test_startup_error_is_preserved_through_cleanup(self):
        compositor = child(23)
        with (
            tempfile.TemporaryDirectory() as work,
            patch.object(session.sp, "Popen", return_value=compositor),
        ):
            self.assertEqual(session.start(Path(work)), 23)
        self.assertEqual(
            self.errors.getvalue(),
            "MacnCheez Desktop compositor exited with status 23\n",
        )
        compositor.terminate.assert_not_called()

    @patch.object(session.time, "sleep")
    def test_readiness_timeout_closes_child_without_leaking_paths(self, sleep):
        compositor = child(None)
        compositor.wait.side_effect = [-signal.SIGTERM]
        with (
            tempfile.TemporaryDirectory() as work,
            patch.object(session.sp, "Popen", return_value=compositor),
        ):
            self.assertEqual(session.start(Path(work)), 1)
        compositor.terminate.assert_called_once()
        self.assertEqual(
            self.errors.getvalue(), "MacnCheez Desktop compositor startup timed out\n"
        )


if __name__ == "__main__":
    unittest.main()
