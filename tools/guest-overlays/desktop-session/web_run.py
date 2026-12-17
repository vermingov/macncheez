# SPDX-License-Identifier: GPL-3.0-or-later
"""Run the browser's page renderer separately from the interactive desktop."""

import errno
import os
import shutil
import signal
import subprocess as sp
import sys
import tempfile
import time
from contextlib import contextmanager
from pathlib import Path


@contextmanager
def renderer_home():
    root = Path(tempfile.mkdtemp(prefix="mcweb-", dir="/tmp"))
    try:
        yield root
    finally:
        # A D-Bus-activated document portal can outlive dbus-run-session
        # briefly. Never walk its FUSE mount while removing the profile.
        for _ in range(80):
            try:
                if (root / "doc").lstat().st_dev == root.stat().st_dev:
                    break
            except FileNotFoundError:
                break
            except OSError as error:
                if error.errno not in (errno.ECONNABORTED, errno.ENOTCONN, errno.EIO):
                    raise
            time.sleep(0.025)
        else:
            raise TimeoutError("The browser document portal is still mounted")
        shutil.rmtree(root)


def main(args):
    with renderer_home() as root:
        work = str(root)
        endpoint = root / "render"
        # Separate, disposable renderer state. Never share host X11 access or
        # debugging flags with a web content process.
        env = {
            "HOME": work,
            "XDG_RUNTIME_DIR": work,
            "XDG_DATA_HOME": str(root / "data"),
            "XDG_CONFIG_HOME": str(root / "config"),
            "XDG_CACHE_HOME": str(root / "cache"),
            "PATH": str(Path(os.environ["MACNCHEEZ_ROOT"]) / "desktop-bin")
            + ":/usr/bin:/bin",
            "LANG": os.getenv("LANG", "C.UTF-8"),
            "GDK_BACKEND": "x11",
            "NO_AT_BRIDGE": "1",
            "GSETTINGS_BACKEND": "memory",
            "GIO_USE_VFS": "local",
        }
        # Resolve the shared Mac home before switching to the disposable
        # renderer profile. Never use the page URL to choose this directory.
        data = Path(os.environ.get("XDG_DATA_HOME", Path.home() / ".local/share"))
        downloads = data / "macncheez/desktop/Home/Downloads"
        host = sp.Popen(
            [
                "dbus-run-session",
                "--",
                "xvfb-run",
                "-a",
                "-w",
                "0.1",
                "-s",
                "-screen 0 1920x1200x24 -nolisten tcp",
                sys.executable,
                "-I",
                Path(__file__).with_name("web_host.py"),
                endpoint,
                downloads,
            ],
            env=env,
            cwd=work,
            stdin=sp.DEVNULL,
            start_new_session=True,
        )
        try:
            for _ in range(250):
                if host.poll() is not None:
                    sys.exit("WebKitGTK did not start.")
                if endpoint.is_socket():
                    break
                time.sleep(0.04)
            else:
                sys.exit("Timed out starting WebKitGTK.")
            child = dict(
                os.environ, MACNCHEEZ_WEB_SOCKET="/Volumes/SystemRoot" + str(endpoint)
            )
            return sp.run(args, env=child, check=False).returncode
        finally:
            try:
                host.wait(1.0)
            except sp.TimeoutExpired:
                os.killpg(host.pid, signal.SIGTERM)
                try:
                    host.wait(2)
                except sp.TimeoutExpired:
                    os.killpg(host.pid, signal.SIGKILL)
                    host.wait()


if __name__ == "__main__":
    signal.signal(signal.SIGTERM, lambda *_: sys.exit(1))
    sys.exit(main(sys.argv[1:]))
