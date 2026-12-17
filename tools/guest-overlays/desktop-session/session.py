# SPDX-License-Identifier: GPL-3.0-or-later
"""Run the compositor and shell as a pair, bound to one nested output."""

import json
import os
import signal
import subprocess as sp
import sys
import tempfile
import time
from pathlib import Path

HERE = Path(__file__).resolve().parent


FOLDERS = {
    "DESKTOP": "Desktop",
    "DOCUMENTS": "Documents",
    "DOWNLOAD": "Downloads",
    "MUSIC": "Music",
    "PICTURES": "Pictures",
    "VIDEOS": "Movies",
    "PUBLICSHARE": "Public",
}


def keyboard_environment(env):
    """Match the main Hyprland keyboard in the nested compositor only."""
    if not env.get("HYPRLAND_INSTANCE_SIGNATURE"):
        return {}
    try:
        devices = json.loads(
            sp.check_output(["hyprctl", "-j", "devices"], timeout=1, stderr=sp.DEVNULL)
        )
        board = next(b for b in devices["keyboards"] if b.get("main"))
        if not board.get("layout"):
            return {}
        result = {}
        probe = ["xkbcli", "compile-keymap", "--test"]
        for key in ("layout", "variant", "model", "options", "rules"):
            value = board.get(key, "")
            if (
                not isinstance(value, str)
                or len(value) > 1024
                or any(
                    not c.isascii() or not (c.isalnum() or c in "_:,.-+") for c in value
                )
            ):
                return {}
            # An empty rules name makes libxkbcommon load rules/.pre.
            # Leave unspecified fields to the system defaults.
            if value:
                result["XKB_DEFAULT_" + key.upper()] = value
                probe.extend(["--" + key, value])
        # Do not let a host-only layout or rules file take down the guest.
        try:
            sp.run(
                probe,
                stdin=sp.DEVNULL,
                stdout=sp.DEVNULL,
                stderr=sp.DEVNULL,
                check=True,
                timeout=1,
            )
        except FileNotFoundError:
            pass
        return result
    except (
        AttributeError,
        KeyError,
        OSError,
        StopIteration,
        TypeError,
        ValueError,
        sp.SubprocessError,
    ):
        return {}


def launcher_allowed():
    """Only the focused fullscreen outer desktop owns a bare Super tap."""
    if not os.getenv("HYPRLAND_INSTANCE_SIGNATURE"):
        return False
    try:
        active = json.loads(
            sp.check_output(
                ["hyprctl", "-j", "activewindow"], timeout=1, stderr=sp.DEVNULL
            )
        )
        pid = active.get("pid")
        return (
            active.get("class") == "macncheez-desktop"
            and active.get("mapped") is True
            and active.get("fullscreen") in (2, 3)
            and type(pid) is int
            and pid > 0
            and Path(os.environ["SWAYSOCK"]).name
            == f"sway-ipc.{os.getuid()}.{pid}.sock"
        )
    except (AttributeError, KeyError, OSError, ValueError, sp.SubprocessError):
        return False


def activate():
    """Raise the outer host window without starting another compositor."""
    if not os.getenv("HYPRLAND_INSTANCE_SIGNATURE"):
        return False

    def request(*args):
        return sp.check_output(["hyprctl", *args], timeout=1, stderr=sp.DEVNULL)

    try:
        # A second launch can race the first window being mapped.
        for delay in (0, 0.1, 0.3):
            if delay:
                time.sleep(delay)
            clients = json.loads(request("-j", "clients"))
            if not isinstance(clients, list):
                return False
            matches = [
                c.get("pid")
                for c in clients
                if isinstance(c, dict)
                and c.get("class") == "macncheez-desktop"
                and c.get("mapped") is True
            ]
            if matches:
                break
        if len(matches) != 1 or type(matches[0]) is not int or matches[0] <= 0:
            return False
        pid = matches[0]
        try:
            ok = request("dispatch", f'hl.dsp.focus({{ window = "pid:{pid}" }})')
        except sp.CalledProcessError:
            ok = b""
        if ok.strip() != b"ok":
            request("dispatch", "focuswindow", f"pid:{pid}")
        for delay in (0, 0.1, 0.2):
            if delay:
                time.sleep(delay)
            active = json.loads(request("-j", "activewindow"))
            if (
                isinstance(active, dict)
                and active.get("pid") == pid
                and active.get("class") == "macncheez-desktop"
            ):
                return True
    except (OSError, sp.SubprocessError, ValueError):
        return False
    return False


def desktop_home(home, config):
    """Use guest-only user-dirs.dirs. Keep HOME intact for the LinuxHome link."""
    if not home.is_absolute() or any(c in str(home) for c in "\n\r"):
        raise ValueError("Invalid MacnCheez home path")
    home.mkdir(mode=0o700, parents=True, exist_ok=True)
    if home.is_symlink():
        raise ValueError("MacnCheez home must be a directory")
    for folder in (*FOLDERS.values(), ".Trash"):
        target = home / folder
        target.mkdir(mode=0o700, exist_ok=True)
        if target.is_symlink():
            raise ValueError(f"Unexpected link in MacnCheez home for {folder}")
    config.mkdir(mode=0o700)
    lines = []
    for key, name in FOLDERS.items():
        path = str(home / name)
        escaped = "".join(("\\" if c in '\\"$`' else "") + c for c in path)
        lines.append(f'XDG_{key}_DIR="{escaped}"\n')
    (config / "user-dirs.dirs").write_text("".join(lines))


def finish(process):
    if process and process.poll() is None:
        process.terminate()
        try:
            process.wait(4)
        except sp.TimeoutExpired:
            process.kill()
            process.wait()


def exit_status(component, code):
    """Keep process arguments, window titles and session paths out of diagnostics."""
    if code == 0:
        return 0
    if code < 0:
        number = -code
        try:
            reason = f"signal {signal.Signals(number).name} ({number})"
        except ValueError:
            reason = f"signal {number}"
        code = 128 + number
    else:
        reason = f"status {code}"
    print(f"MacnCheez Desktop {component} exited with {reason}", file=sys.stderr)
    return code


def supervise(compositor, shell, clipboard):
    while True:
        code = compositor.poll()
        if code is not None:
            return exit_status("compositor", code)
        shell_code = shell.poll()
        if shell_code is not None:
            # GTK can lose the display and exit before Sway finishes exiting.
            # Prefer the compositor's result in that case, including a clean
            # close of the outer window. Never count our own cleanup signals.
            try:
                code = compositor.wait(timeout=0.25)
            except sp.TimeoutExpired:
                return exit_status("shell", shell_code)
            return exit_status("compositor", code)
        if clipboard and clipboard.poll() is not None:
            clipboard = None
        time.sleep(0.25)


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
    compositor = sp.Popen(
        ["sway", "-c", HERE / "desktop.conf"], env=env | keyboard_environment(env)
    )
    shell = clipboard = None
    try:
        # The compositor selects an unused socket. Never guess its name.
        ready = directory / "ready"
        for _ in range(200):
            code = compositor.poll()
            if code is not None:
                return exit_status("compositor", code)
            if ready.exists():
                break
            time.sleep(0.05)
        else:
            print("MacnCheez Desktop compositor startup timed out", file=sys.stderr)
            return 1
        display, ipc = ready.read_text().splitlines()
        if (
            display == env["WAYLAND_DISPLAY"]
            or not Path(ipc).is_socket()
            or not (directory.parent / display).is_socket()
        ):
            raise RuntimeError("Invalid nested display")
        # Forward paste requests only while both exact session sockets exist.
        # The optional helper never writes to the host clipboard.
        bridge = Path(env["MACNCHEEZ_ROOT"]) / "desktop-bin/mc-clipboard"
        if env.get("MACNCHEEZ_CLIPBOARD") != "0" and os.access(bridge, os.X_OK):
            clipboard = sp.Popen(
                [
                    bridge,
                    directory.parent / env["WAYLAND_DISPLAY"],
                    directory.parent / display,
                ],
                env=env,
                stdin=sp.DEVNULL,
                stdout=sp.DEVNULL,
                stderr=sp.DEVNULL,
            )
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
        from apps import HOME

        config = directory / "config"
        desktop_home(HOME, config)
        env["XDG_CONFIG_HOME"] = str(config)
        shell = sp.Popen(["python3", "-Es", HERE / "shell.py"], env=env, cwd=HOME)
        return supervise(compositor, shell, clipboard)
    finally:
        finish(clipboard)
        finish(shell)
        finish(compositor)


if __name__ == "__main__":
    if sys.argv[1:] == ["--launcher"]:
        if launcher_allowed():
            os.execlp(
                "swaymsg", "swaymsg", "-q", "-t", "send_tick", "macncheez-launcher"
            )
        sys.exit(0)
    if sys.argv[1:] == ["--activate"]:
        if activate():
            sys.exit(0)
        sys.exit("MacnCheez Desktop is already open. Check your other workspaces.")
    signal.signal(signal.SIGTERM, lambda *_: sys.exit(0))
    with tempfile.TemporaryDirectory(
        prefix="mcd-", dir=os.environ["XDG_RUNTIME_DIR"]
    ) as d:
        raise SystemExit(start(Path(d)))
