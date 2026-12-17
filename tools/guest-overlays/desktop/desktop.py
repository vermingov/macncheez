# SPDX-License-Identifier: GPL-3.0-or-later
"""One Linux desktop connection for one GUI child. Never take a bus path from the child."""

import os
import select
import socket
import struct
import sys
import time
import uuid
from pathlib import Path

from gi.repository import Gio, GLib

LOGIN = "org.freedesktop.login1"
PORTAL = "org.freedesktop.portal.Desktop"
DESKTOP = "/org/freedesktop/portal/desktop"
REMOTE = "org.freedesktop.portal.RemoteDesktop"
PROPERTIES = "org.freedesktop.DBus.Properties"
KEYBOARD_AND_POINTER = 1 | 2
REPLY = struct.Struct("<IIII256s")
SESSION, ON_CONSOLE, LOGIN_DONE, SEAT, SUPPORTED, GRANTED = (1, 2, 4, 8, 16, 32)


def call(bus, service, path, interface, method, parameters, expected):
    return bus.call_sync(
        service,
        path,
        interface,
        method,
        parameters,
        GLib.VariantType.new(expected),
        Gio.DBusCallFlags.NONE,
        1500,
        None,
    ).unpack()[0]


def session_info(*, unlocked=False):
    session = os.getenv("XDG_SESSION_ID")
    if not session or not (os.getenv("DISPLAY") or os.getenv("WAYLAND_DISPLAY")):
        return None
    bus = Gio.bus_get_sync(Gio.BusType.SYSTEM, None)
    path = call(
        bus,
        LOGIN,
        "/org/freedesktop/login1",
        LOGIN + ".Manager",
        "GetSession",
        GLib.Variant("(s)", (session,)),
        "(o)",
    )
    info = call(
        bus,
        LOGIN,
        path,
        PROPERTIES,
        "GetAll",
        GLib.Variant("(s)", (LOGIN + ".Session",)),
        "(a{sv})",
    )
    if (
        (unlocked and info.get("LockedHint", True))
        or info["User"][0] != os.getuid()
        or info["Id"] != session
        or info["Class"] not in ("user", "user-early")
        or info["Type"] not in ("x11", "wayland")
        or not os.getenv("WAYLAND_DISPLAY" if info["Type"] == "wayland" else "DISPLAY")
    ):
        return None
    name = info["Name"].encode()
    if not name or len(name) > 255:
        return None
    seat, number = info["Seat"][0], 0
    flags = SESSION
    if info["Active"] and not info["Remote"] and seat:
        flags |= ON_CONSOLE
    if info["State"] in ("online", "active"):
        flags |= LOGIN_DONE
    if seat.startswith("seat") and seat[4:].isdecimal() and int(seat[4:]) < 2**32:
        number = int(seat[4:])
        flags |= SEAT
    return flags, os.getuid(), number, name


class Permission:
    """Track only grants obtained on this process's own private portal connection."""

    def __init__(self):
        self.bus = None
        self.owner = self.path = None
        self.devices = 0

    def close(self):
        if self.bus and not self.bus.is_closed():
            try:
                self.bus.close_sync(None)
            except GLib.Error:
                pass
        self.bus = self.owner = self.path = None
        self.devices = 0

    def closed(self, connection, sender, path, *_args):
        if connection == self.bus and sender == self.owner and self.path == path:
            self.path = None
            self.devices = 0

    def supported(self):
        if not self.bus:
            address = Gio.dbus_address_get_for_bus_sync(Gio.BusType.SESSION, None)
            self.bus = Gio.DBusConnection.new_for_address_sync(
                address,
                Gio.DBusConnectionFlags.AUTHENTICATION_CLIENT
                | Gio.DBusConnectionFlags.MESSAGE_BUS_CONNECTION,
                None,
                None,
            )
            self.bus.set_exit_on_close(False)
        devices = call(
            self.bus,
            PORTAL,
            DESKTOP,
            PROPERTIES,
            "Get",
            GLib.Variant("(ss)", (REMOTE, "AvailableDeviceTypes")),
            "(v)",
        )
        owner = call(
            self.bus,
            "org.freedesktop.DBus",
            "/org/freedesktop/DBus",
            "org.freedesktop.DBus",
            "GetNameOwner",
            GLib.Variant("(s)", (PORTAL,)),
            "(s)",
        )
        if self.owner != owner:
            self.owner = owner
            self.path = None
            self.devices = 0
        # Drain Closed notifications before using our previous Start result.
        context = GLib.MainContext.default()
        while context.pending():
            context.iteration(False)
        return devices & KEYBOARD_AND_POINTER == KEYBOARD_AND_POINTER

    def request(self, method, signature, args, options):
        # Subscribe before calling. The portal may reply immediately.
        token = "darling_" + uuid.uuid4().hex
        sender = self.bus.get_unique_name()[1:].replace(".", "_")
        expected = f"{DESKTOP}/request/{sender}/{token}"
        options["handle_token"] = GLib.Variant("s", token)
        responses = []

        def response(_bus, _name, _path, _interface, _member, data, *_):
            responses.append(data.unpack())

        subscription = self.bus.signal_subscribe(
            self.owner,
            "org.freedesktop.portal.Request",
            "Response",
            expected,
            None,
            Gio.DBusSignalFlags.NONE,
            response,
        )
        try:
            path = call(
                self.bus,
                self.owner,
                DESKTOP,
                REMOTE,
                method,
                GLib.Variant(signature, (*args, options)),
                "(o)",
            )
            if path != expected:
                return None
            deadline = time.monotonic() + (60 if method == "Start" else 4)
            while (
                not responses
                and time.monotonic() < deadline
                and not self.bus.is_closed()
            ):
                if not GLib.MainContext.default().iteration(False):
                    time.sleep(0.02)
            if responses and responses[0][0] == 0:
                return responses[0][1]
            return None
        finally:
            self.bus.signal_unsubscribe(subscription)

    def start(self):
        result = self.request(
            "CreateSession",
            "(a{sv})",
            (),
            {"session_handle_token": GLib.Variant("s", "darling_" + uuid.uuid4().hex)},
        )
        if not result:
            return False
        self.path = result["session_handle"]
        self.bus.signal_subscribe(
            self.owner,
            "org.freedesktop.portal.Session",
            "Closed",
            self.path,
            None,
            Gio.DBusSignalFlags.NONE,
            self.closed,
        )
        selected = self.request(
            "SelectDevices",
            "(oa{sv})",
            (self.path,),
            {"types": GLib.Variant("u", KEYBOARD_AND_POINTER)},
        )
        if selected is None or not self.path:
            return False
        started = self.request("Start", "(osa{sv})", (self.path, ""), {})
        if not started or not self.path:
            return False
        self.devices = started.get("devices", 0)
        return self.supported() and self.granted()

    def granted(self):
        return bool(
            self.path and self.devices & KEYBOARD_AND_POINTER == KEYBOARD_AND_POINTER
        )

    def check(self, prompt):
        try:
            if not self.supported():
                self.close()
                return 0
            if self.granted():
                return SUPPORTED | GRANTED
            if prompt:
                if self.start():
                    return SUPPORTED | GRANTED
                self.close()
            return SUPPORTED
        except (GLib.Error, KeyError, ValueError, TypeError):
            self.close()
            return 0


def local_session():
    try:
        info = session_info(unlocked=True)
        required = ON_CONSOLE | LOGIN_DONE
        return info is not None and info[0] & required == required
    except (GLib.Error, KeyError, ValueError, TypeError, IndexError):
        return False


def serve(channel, *, interactive=True, nested=False):
    portal = None if nested else Permission()
    bridge = None
    next_check = 0
    context = GLib.MainContext.default()
    try:
        while True:
            if bridge and bridge.dialog:
                while context.pending():
                    context.iteration(False)
                if nested and bridge.dialog and time.monotonic() >= next_check:
                    bridge.check_session()
                    next_check = time.monotonic() + 1
                if not select.select([channel], [], [], 0.04)[0]:
                    continue
            op = channel.recv(81)
            if not op:
                return
            if len(op) == 80 and op[:1] == b"A":
                denied = struct.pack("<iIiI", -25211, 0, 0, 0)
                if not interactive or (not bridge and op[1:2] != b"P"):
                    channel.sendall(denied)
                    continue
                if not local_session():
                    if bridge:
                        bridge.close()
                    channel.sendall(denied)
                    continue
                if not bridge:
                    try:
                        directory = str(Path(__file__).resolve().parent)
                        if sys.path[0:1] != [directory]:
                            sys.path.insert(0, directory)
                        if nested:
                            from nested_ax import Bridge

                            bridge = Bridge(local_session)
                        else:
                            from ax import Bridge

                            bridge = Bridge()
                    except (ImportError, OSError, ValueError):
                        channel.sendall(denied)
                        continue
                channel.sendall(bridge.dispatch(op))
                continue
            flags, uid, seat, name = 0, 0, 0, b""
            if op == b"S":
                try:
                    info = session_info()
                    if info:
                        flags, uid, seat, name = info
                except (GLib.Error, KeyError, ValueError, TypeError, IndexError):
                    pass
            elif op == b"L":
                # No global input-monitoring service is connected. Keep this
                # query independent of the RemoteDesktop posting permission.
                flags = 0
            elif op in (b"P", b"R"):
                if interactive and portal is not None:
                    flags = portal.check(prompt=op == b"R")
            else:
                return
            channel.sendall(REPLY.pack(ord(op), flags, uid, seat, name))
    finally:
        if bridge:
            bridge.close()
        if portal is not None:
            portal.close()


if __name__ == "__main__":
    with socket.socket(fileno=0) as channel:
        serve(channel)
