# SPDX-License-Identifier: GPL-3.0-or-later
"""Receive a guest Launch Services request on this desktop's private socket."""

import os
import socket
from pathlib import Path

from gi.repository import GLib

from apps import web_address


class LinkPortal:
    def __init__(self, desktop):
        self.desktop = desktop
        self.endpoint = Path(os.environ["MC_SESSION"]) / "links"
        self.sock = socket.socket(socket.AF_UNIX, socket.SOCK_DGRAM)
        self.sock.setblocking(False)
        self.sock.bind(str(self.endpoint))
        self.watch = GLib.io_add_watch(
            self.sock.fileno(), GLib.PRIORITY_DEFAULT, GLib.IO_IN, self.receive
        )

    def receive(self, *_):
        try:
            url = self.sock.recv(8193).decode("utf-8")
        except (BlockingIOError, UnicodeDecodeError):
            return True
        if web_address(url):
            self.desktop.browse(url)
        return True

    def close(self):
        GLib.source_remove(self.watch)
        self.sock.close()
        self.endpoint.unlink(missing_ok=True)
