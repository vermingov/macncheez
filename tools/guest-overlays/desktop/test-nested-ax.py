# SPDX-License-Identifier: GPL-3.0-or-later
"""Only run under check-nested-ax in its disposable Bubblewrap namespace."""

import json
import os
import select
import socket
import subprocess as sp
import sys
import time
from pathlib import Path
from unittest.mock import patch

RUNTIME = Path(f"/run/user/{os.getuid()}")
SESSION = RUNTIME / "mcd-test"
BIN = Path("/compat/desktop-bin")
if (
    Path(__file__).resolve() != Path("/compat/desktop/test-nested-ax.py")
    or Path.home() != Path("/home/guest")
    or os.environ.get("USER") != "guest"
    or os.environ.get("XDG_RUNTIME_DIR") != str(RUNTIME)
    or os.environ.get("DISPLAY")
    or Path("/run/dbus/system_bus_socket").exists()
    or [
        line.split(":")[0].strip()
        for line in Path("/proc/net/dev").read_text().splitlines()[2:]
    ]
    != ["lo"]
):
    sys.exit("Requires check-nested-ax sandbox")
sys.path.insert(0, "/compat/desktop")


def fixture(title):
    from ax import Gtk

    window = Gtk.Window(title=title)
    window.set_default_size(360, 240)
    window.show_all()
    Gtk.main()


def tree():
    result = sp.check_output(
        [BIN / "swaymsg", "-s", os.environ["SWAYSOCK"], "-r", "-t", "get_tree"],
        timeout=2,
    )
    nodes = [json.loads(result)]
    while nodes:
        node = nodes.pop()
        nodes.extend(node["nodes"] + node["floating_nodes"])
        if node.get("app_id"):
            yield node


def wait_window(proc, title):
    for _ in range(120):
        if proc.poll() is not None:
            sys.exit("Private GTK fixture failed to start")
        for node in tree():
            if (
                node.get("pid") == proc.pid
                and node.get("name") == title
                and node["visible"]
            ):
                return node
        time.sleep(0.05)
    sys.exit("No GTK fixture on nested display")


def test(target, other, *, close_target):
    import desktop
    import nested_ax
    from ax import GLib, Gtk

    # Both GTK children belong exclusively to this isolated compositor.
    # Begin with the unselected app in front to make AXRaise observable.
    window = wait_window(target, "Nested AX target")
    wait_window(other, "Nested AX other")
    rect = window["rect"]
    height = rect["height"] + window["deco_rect"]["height"]
    command = [
        "/compat/darling",
        "exec",
        "/compat/probe",
        str(target.pid),
        str(other.pid),
        str(rect["width"]),
        str(height),
    ]
    selected = revoked = False
    # The private sandbox has no logind. Exercise the real chooser and
    # session checks on the two synthetic applications, never a host session.
    bridge = nested_ax.Bridge(lambda: True)
    client, server = socket.socketpair(type=socket.SOCK_SEQPACKET)
    with (
        client,
        server,
        sp.Popen(
            command,
            stdin=client,
            stdout=sp.PIPE,
            env=dict(os.environ, DARLING_DESKTOP_STDIN="1"),
        ) as guest,
        patch.object(desktop, "local_session", bridge.session_ok),
        patch.object(nested_ax, "Bridge", lambda _: bridge),
    ):
        client.close()

        def respond():
            nonlocal selected, revoked
            if bridge.choice and not selected:
                # Wait until Sway presents the real chooser before sharing.
                if not any(
                    w.get("pid") == os.getpid() and w["visible"] for w in tree()
                ):
                    return True
                assert bridge.choice.get_active() == -1
                share = bridge.dialog.get_widget_for_response(Gtk.ResponseType.ACCEPT)
                assert not share.get_sensitive()
                assert {pid for pid, _, _ in bridge.candidates} == {
                    target.pid,
                    other.pid,
                }
                index = next(
                    i
                    for i, item in enumerate(bridge.candidates)
                    if item[0] == target.pid
                )
                bridge.choice.set_active(index)
                assert share.get_sensitive()
                share.clicked()
                assert bridge.pid == target.pid and set(bridge.current()) == {
                    window["id"]
                }
                selected = True
            if selected and select.select([guest.stdout], [], [], 0)[0]:
                line = guest.stdout.readline()
                if line != b"raised\n":
                    sys.stderr.buffer.write(line)
                    return False
                assert any(w["id"] == window["id"] and w["focused"] for w in tree())
                if close_target:
                    target.terminate()
                    target.wait(timeout=3)
                else:
                    stop = bridge.dialog.get_widget_for_response(
                        Gtk.ResponseType.CANCEL
                    )
                    assert stop.get_visible() and stop.get_sensitive()
                    stop.clicked()
                    assert not bridge.current() and not bridge.dialog
                # The guest checks that previously valid reads and actions
                # are denied before closing its connection in either case.
                revoked = True
                return False
            return True

        GLib.timeout_add(25, respond)
        desktop.serve(server, nested=True)
        output, _ = guest.communicate(timeout=10)
        if guest.returncode:
            sys.stderr.buffer.write(output)
            sys.exit(f"Nested AX guest exited with {guest.returncode}")
    assert selected and revoked


def run():
    if (
        os.getenv("WAYLAND_DISPLAY")
        or os.getenv("SWAYSOCK")
        or "WAYLAND_SOCKET" in os.environ
    ):
        sys.exit("Unexpected inherited display")
    SESSION.mkdir(mode=0o700)
    Path("/home/guest/.local/share").mkdir(parents=True)
    os.environ["MC_SESSION"] = str(SESSION)
    config = SESSION / "sway.conf"
    config.write_text("""xwayland disable
swaybg_command -
seat seat0 fallback true
focus_follows_mouse no
for_window [app_id=".*"] floating enable
""")
    with sp.Popen(
        [BIN / "sway", "-c", config],
        env=dict(
            os.environ,
            WLR_BACKENDS="headless",
            WLR_RENDERER="pixman",
            WLR_HEADLESS_OUTPUTS="1",
            WLR_LIBINPUT_NO_DEVICES="1",
        ),
    ) as sway:
        try:
            ipc = RUNTIME / f"sway-ipc.{os.getuid()}.{sway.pid}.sock"
            for _ in range(120):
                display = next(
                    (p for p in RUNTIME.glob("wayland-*") if p.is_socket()), None
                )
                if display and ipc.is_socket():
                    break
                if sway.poll() is not None:
                    sys.exit("Private compositor exited")
                time.sleep(0.05)
            else:
                sys.exit("No private Wayland display")
            os.environ.update(WAYLAND_DISPLAY=display.name, SWAYSOCK=str(ipc))
            (SESSION / "ready").write_text(f"{display.name}\n{ipc}\n")
            args = [sys.executable, "-I", __file__]
            with sp.Popen([*args, "Nested AX target"]) as target:
                try:
                    wait_window(target, "Nested AX target")
                    with sp.Popen([*args, "Nested AX other"]) as other:
                        try:
                            test(target, other, close_target=False)
                            test(target, other, close_target=True)
                        finally:
                            other.terminate()
                finally:
                    target.terminate()
        finally:
            sway.terminate()
            sp.run(["/compat/stop"], check=True, timeout=10)
    print(
        "PASS  Guest AX consent, window scope, title, size, focus, raise and revocation"
    )


if __name__ == "__main__":
    if len(sys.argv) == 2:
        fixture(sys.argv[1])
    else:
        run()
