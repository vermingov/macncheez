# SPDX-License-Identifier: GPL-3.0-or-later
"""Run the compositor and shell as a pair, bound to one nested output."""

import os
import signal
import subprocess as sp
import sys
import tempfile
import time
from pathlib import Path

HERE = Path(__file__).resolve().parent


def finish(process):
    if process and process.poll() is None:
        process.terminate()
        try:
            process.wait(4)
        except sp.TimeoutExpired:
            process.kill()
            process.wait()


def start(directory):
    env = os.environ.copy()
    for key in (
        "SWAYSOCK",
        "I3SOCK",
        "DISPLAY",
        "XAUTHORITY",
        "WAYLAND_SOCKET",
        "WLR_HEADLESS_OUTPUTS",
        "WLR_RENDERER",
        "XDG_ACTIVATION_TOKEN",
        "DESKTOP_STARTUP_ID",
        "GTK_MODULES",
        "GDK_SCALE",
        "QT_SCALE_FACTOR",
    ):
        env.pop(key, None)
    env.update(
        WLR_BACKENDS="wayland",
        WLR_WL_OUTPUTS="1",
        MC_SESSION=str(directory),
        XDG_CURRENT_DESKTOP="MacnCheez",
        XDG_SESSION_TYPE="wayland",
        GDK_BACKEND="wayland",
        QT_QPA_PLATFORM="wayland",
        GTK_USE_PORTAL="0",
    )
    compositor = sp.Popen(["sway", "-c", HERE / "desktop.conf"], env=env)
    shell = None
    try:
        # The compositor selects an unused socket. Never guess its name.
        ready = directory / "ready"
        for _ in range(200):
            if compositor.poll() is not None:
                raise RuntimeError("The nested compositor exited during startup")
            if ready.exists():
                break
            time.sleep(0.05)
        display, ipc = ready.read_text().splitlines()
        if (
            display == env["WAYLAND_DISPLAY"]
            or not Path(ipc).is_socket()
            or not (directory.parent / display).is_socket()
        ):
            raise RuntimeError("Invalid nested display")
        env.update(WAYLAND_DISPLAY=display, SWAYSOCK=ipc)
        # Only the private bus created by the session launcher is updated.
        sp.run(
            [
                "dbus-update-activation-environment",
                "WAYLAND_DISPLAY",
                "XDG_CURRENT_DESKTOP",
                "XDG_SESSION_TYPE",
                "GDK_BACKEND",
                "QT_QPA_PLATFORM",
            ],
            env=env,
            check=True,
        )
        shell = sp.Popen(
            ["python3", "-Es", HERE / "shell.py"], env=env, cwd=Path.home()
        )
        while compositor.poll() is None and shell.poll() is None:
            time.sleep(0.25)
        return shell.poll() or 0
    finally:
        finish(shell)
        finish(compositor)


if __name__ == "__main__":
    signal.signal(signal.SIGTERM, lambda *_: sys.exit(0))
    with tempfile.TemporaryDirectory(
        prefix="mcd-", dir=os.environ["XDG_RUNTIME_DIR"]
    ) as d:
        raise SystemExit(start(Path(d)))
