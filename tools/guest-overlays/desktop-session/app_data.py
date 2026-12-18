# SPDX-License-Identifier: GPL-3.0-or-later
"""Reset selected app state inside an idle, dedicated MacnCheez profile."""
from contextlib import ExitStack
import fcntl
import os
from pathlib import Path
import pwd
import stat

import apps

# Keep documents, user-installed apps, shell dotfiles and shared folders.
LIBRARY = (
    "Application Support", "Caches", "Containers", "Cookies", "Group Containers",
    "HTTPStorages", "Keychains", "Logs", "Preferences", "Saved Application State",
    "WebKit", "Local Storage", "WebStorage",
)
BUSY = "Quit the app in Desktop and on Linux before clearing its data."


def available(key, app):
    return app.bundle is not None and key != apps.FINDER and (
        key in ("roblox", "deepseek") or (key.startswith("/") and key == str(app.bundle.resolve()))
    )


def profile(key):
    root = apps.DATA.parent
    if key == "roblox":
        state = root / "roblox"
        return state / "home/.local/share/roblox", state / "lock", "guest"
    if key == "deepseek":
        state = root.parent / "deepseek-darling"
        return state / "guest/.local/share/skydive-darwin", state / "lock", "guest"
    if not key.startswith("/") or key == apps.FINDER:
        raise ValueError("This application has no private app profile.")
    prefix = apps.app_prefix(key)
    return prefix, Path(str(prefix) + ".run-lock"), pwd.getpwuid(os.getuid()).pw_name


def _mount(fd):
    for line in Path(f"/proc/self/fdinfo/{fd}").read_text().splitlines():
        if line.startswith("mnt_id:"):
            return int(line.split()[1])
    raise RuntimeError("Cannot verify app data mount.")


def _directory(stack, parent, name):
    child = os.open(name, os.O_RDONLY | os.O_DIRECTORY | os.O_NOFOLLOW, dir_fd=parent)
    stack.callback(os.close, child)
    if parent is not None and _mount(child) != _mount(parent):
        raise ValueError("Refusing to cross a mounted folder in the app profile.")
    return child


def _walk(stack, root, path):
    for part in path.parts:
        if part in ("..", "/"):
            raise ValueError("Unexpected profile path.")
        root = _directory(stack, root, part)
    return root


def _visit(folder, *, delete):
    # Package trees may contain owner-read-only directories (0500). Unlink
    # requires write access on the parent. Never chmod a file or a link.
    info = os.fstat(folder)
    if info.st_uid != os.getuid():
        raise ValueError("The app profile contains a folder owned by another user.")
    mode = stat.S_IMODE(info.st_mode)
    changed = False
    with ExitStack() as permissions:
        if mode & 0o700 != 0o700:
            os.fchmod(folder, mode | 0o700)
            permissions.callback(os.fchmod, folder, mode)
        with os.scandir(folder) as entries:
            for entry in entries:
                if entry.is_dir(follow_symlinks=False):
                    with ExitStack() as stack:
                        child = _directory(stack, folder, entry.name)
                        _visit(child, delete=delete)
                    if delete:
                        os.rmdir(entry.name, dir_fd=folder)
                elif delete:
                    os.unlink(entry.name, dir_fd=folder)
                changed = True
    return changed


def _pid(prefix):
    try:
        fd = os.open(".init.pid", os.O_RDONLY | os.O_NOFOLLOW | os.O_NONBLOCK, dir_fd=prefix)
    except FileNotFoundError:
        return
    with os.fdopen(fd, "rb") as f:
        if not stat.S_ISREG(os.fstat(fd).st_mode):
            raise ValueError("Invalid app runtime marker.")
        raw = f.read(32).strip()
    if not raw.isdigit() or len(raw) > 9 or not int(raw):
        raise ValueError("Invalid app runtime marker.")
    return int(raw)


def check_session_network(key):
    """Do not reconnect proxy sessions to a surviving direct-mode guest."""
    if key == "roblox":
        # Each launch gets a new container with its own PID namespace.
        return
    path = apps.DATA / "finder" if key == apps.FINDER else profile(key)[0]
    try:
        with ExitStack() as stack:
            pid = _pid(_directory(stack, None, path))
        if pid is None:
            return
        if not os.path.samestat(os.stat("/proc/self/ns/net"), os.stat(f"/proc/{pid}/ns/net")):
            raise OSError("Quit the app in the other network session first.")
    except FileNotFoundError:
        pass


def _check_idle(prefix):
    pid = _pid(prefix)
    if pid is None:
        return
    try:
        os.kill(pid, 0)
    except ProcessLookupError:
        return
    raise RuntimeError(BUSY)


def clear(key):
    prefix, lock, login = profile(key)
    base = apps.DATA.parent.parent
    with ExitStack() as stack:
        try:
            root = _directory(stack, None, base)
            parent = _walk(stack, root, lock.parent.relative_to(base))
            prof = _walk(stack, root, prefix.relative_to(base))
        except FileNotFoundError:
            return False
        fd = os.open(lock.name, os.O_RDWR | os.O_CREAT | os.O_NOFOLLOW | os.O_NONBLOCK,
                     0o600, dir_fd=parent)
        stack.callback(os.close, fd)
        info = os.fstat(fd)
        if not stat.S_ISREG(info.st_mode) or info.st_nlink != 1 or info.st_uid != os.getuid():
            raise ValueError("Invalid launch lock.")
        try:
            fcntl.flock(fd, fcntl.LOCK_EX | fcntl.LOCK_NB)
        except BlockingIOError:
            raise RuntimeError(BUSY) from None
        # The container adapter holds its host lock across the entire private
        # PID namespace. Its guest PID has no meaning in the host namespace.
        if key != "roblox":
            _check_idle(prof)
        user = _walk(stack, prof, Path("Users") / login)
        library = _directory(stack, user, "Library")
        targets = []
        folders = LIBRARY + (("Roblox",) if key == "roblox" else ())
        for name in folders:
            try:
                targets.append(_directory(stack, library, name))
            except FileNotFoundError:
                pass
        # Check ownership, mounts and access throughout before the first
        # unlink. Recheck each opened directory during deletion too.
        for folder in targets:
            _visit(folder, delete=False)
        changed = False
        for folder in targets:
            changed |= _visit(folder, delete=True)
        return changed
