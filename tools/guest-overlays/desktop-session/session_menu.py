# SPDX-License-Identifier: GPL-3.0-or-later
"""Temporarily put AppKit's main menu on the nested compositor's menu layer."""

import os
import plistlib
import pwd
import secrets
import stat
import sys
from contextlib import ExitStack
from xml.parsers.expat import ExpatError

FILE = "org.darlinghq.AppKit.plist"
STYLE = "DarlingMenuBarStyle"
SAVED = "MacnCheezSessionMenuBackup"


def preference_directory(stack, prefix):
    """Only traverse this profile. Harness may map the login to Users/guest."""

    def directory(name, parent=None):
        fd = os.open(name, os.O_DIRECTORY | os.O_NOFOLLOW, dir_fd=parent)
        stack.callback(os.close, fd)
        return fd

    users = directory("Users", directory(prefix))
    user = pwd.getpwuid(os.getuid()).pw_name
    if stat.S_ISLNK(os.stat(user, dir_fd=users, follow_symlinks=False).st_mode):
        if os.readlink(user, dir_fd=users) != "guest":
            raise ValueError("Unexpected guest home link")
        user = "guest"
    home = directory(user, users)
    return directory("Preferences", directory("Library", home))


def change(prefix, enable):
    """Apply before app startup or restore after shutdown with the launch lock held."""
    with ExitStack() as stack:
        folder = preference_directory(stack, prefix)
        try:
            fd = os.open(
                FILE, os.O_RDONLY | os.O_NOFOLLOW | os.O_NONBLOCK, dir_fd=folder
            )
        except FileNotFoundError:
            if not enable:
                return
            raw, prefs = b"", {}
        else:
            with os.fdopen(fd, "rb") as stream:
                info = os.fstat(fd)
                if not stat.S_ISREG(info.st_mode) or info.st_nlink != 1:
                    raise ValueError("Unexpected guest preferences file")
                raw = stream.read()
                prefs = plistlib.loads(raw)
                if not isinstance(prefs, dict):
                    raise plistlib.InvalidFileException("Invalid preference dictionary")

        if enable:
            if SAVED in prefs or prefs.get(STYLE) == "screen":
                return
            backup = {"created": not raw}
            if STYLE in prefs:
                backup["previous"] = prefs[STYLE]
            prefs[SAVED] = backup
            prefs[STYLE] = "screen"
        else:
            backup = prefs.get(SAVED)
            if not isinstance(backup, dict) or type(backup.get("created")) is not bool:
                return
            del prefs[SAVED]
            # Keep unrelated changes and any explicit edit made while running.
            if prefs.get(STYLE) == "screen":
                if "previous" in backup:
                    prefs[STYLE] = backup["previous"]
                else:
                    del prefs[STYLE]
            if not prefs and backup["created"]:
                os.unlink(FILE, dir_fd=folder)
                return

        # The old value and the override share one atomic write. Even SIGKILL
        # leaves enough information for the next standalone launch to recover.
        fmt = plistlib.FMT_BINARY if raw.startswith(b"bplist") else plistlib.FMT_XML
        data = plistlib.dumps(prefs, fmt=fmt, sort_keys=False)
        temporary = ".menu-" + secrets.token_hex(12)
        fd = os.open(
            temporary, os.O_WRONLY | os.O_CREAT | os.O_EXCL, 0o600, dir_fd=folder
        )
        try:
            with os.fdopen(fd, "wb") as stream:
                stream.write(data)
            os.replace(temporary, FILE, src_dir_fd=folder, dst_dir_fd=folder)
        except BaseException:
            os.unlink(temporary, dir_fd=folder)
            raise


if __name__ == "__main__":
    if sys.argv[1:] not in (["screen"], ["restore"]):
        sys.exit("Expected screen or restore")
    try:
        change(os.environ["DPREFIX"], sys.argv[1] == "screen")
    except (OSError, ValueError, ExpatError, plistlib.InvalidFileException):
        # A nonstandard profile should still launch with its own preferences.
        sys.exit("MacnCheez could not update this app's menu preference.")
