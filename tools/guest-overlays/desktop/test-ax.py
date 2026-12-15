# SPDX-License-Identifier: GPL-3.0-or-later
"""Run only on the private Xvfb and session bus provided by the test wrapper."""

import os
import select
import socket
import subprocess
import sys
import time
from pathlib import Path

if (
    Path(__file__).resolve() != Path("/compat/desktop/test-ax.py")
    or Path.home() != Path("/home/guest")
    or os.getenv("USER") != "guest"
    or os.getenv("DISPLAY") != ":99"
    or Path("/run/dbus/system_bus_socket").exists()
):
    sys.exit("Requires private test sandbox")
sys.path.insert(0, "/compat/desktop")

import ax
import desktop
from ax import Atspi, GLib, Gtk


def fixture():
    window = Gtk.Window(title="Single application AX fixture")
    button = Gtk.Button(label="Activate")
    window.add(button)

    def pressed(widget):
        if widget.get_label() == "Activate":
            widget.set_label("Activated")
        else:
            print("revoke", flush=True)

    button.connect("clicked", pressed)
    window.show_all()
    window.present()
    button.grab_focus()

    # Xvfb has no window manager. Give this fixture focus once selected.
    def present(*_):
        if sys.stdin.readline() == "present\n":
            window.present()
            button.grab_focus()
        return False

    GLib.io_add_watch(sys.stdin, GLib.PRIORITY_DEFAULT, GLib.IO_IN, present)
    Gtk.main()


def test(app):
    Atspi.init()
    for _ in range(100):
        while GLib.MainContext.default().pending():
            GLib.MainContext.default().iteration(False)
        if any(
            o.get_process_id() == app.pid for o in ax.children(Atspi.get_desktop(0))
        ):
            break
        time.sleep(0.05)
    else:
        sys.exit("No fixture on private accessibility bus")
    bridge = ax.Bridge()
    assert not bridge.current()
    # Only the sandbox has no logind. Exercise the real chooser and permission
    # callbacks for the child created above. Nothing in desktop.py auto-grants.
    desktop.local_session = lambda: True
    ax.Bridge = lambda: bridge
    selected = revoked = False

    def choose():
        nonlocal selected, revoked
        if bridge.choice and not selected:
            assert bridge.choice.get_active() == -1
            index = next(
                i
                for i, candidate in enumerate(bridge.candidates)
                if candidate[0] == app.pid
            )
            bridge.choice.set_active(index)
            bridge.dialog.response(Gtk.ResponseType.ACCEPT)
            selected = bridge.current() and bridge.pid == app.pid
            app.stdin.write(b"present\n")
            app.stdin.flush()
            print("Fixture selected", selected)
        if selected and select.select([app.stdout], [], [], 0)[0]:
            assert app.stdout.readline() == b"revoke\n"
            bridge.dialog.response(Gtk.ResponseType.CLOSE)
            revoked = not bridge.current() and not bridge.objects
            print("Fixture revoked", revoked)
            return False
        return True

    GLib.timeout_add(50, choose)
    client, server = socket.socketpair(type=socket.SOCK_SEQPACKET)
    with (
        client,
        server,
        subprocess.Popen(
            ["/compat/darling", "exec", "/compat/test-ax", str(app.pid)],
            stdin=client,
            env={**os.environ, "DARLING_DESKTOP_STDIN": "1"},
        ) as guest,
    ):
        client.close()
        desktop.serve(server)
        status = guest.wait(timeout=5)
        if status:
            sys.exit(status)
    assert selected and revoked


if __name__ == "__main__":
    if len(sys.argv) > 1:
        fixture()
    else:
        Path("/home/guest/.local/share").mkdir(parents=True)
        with subprocess.Popen(
            [sys.executable, "-I", __file__, "fixture"],
            stdin=subprocess.PIPE,
            stdout=subprocess.PIPE,
        ) as app:
            try:
                test(app)
            finally:
                app.terminate()
                subprocess.run(["/compat/stop"], check=True)
