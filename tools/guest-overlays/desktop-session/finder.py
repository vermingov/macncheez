# SPDX-License-Identifier: GPL-3.0-or-later
"""Publish launchable Mac application links inside the desktop Finder prefix."""

import fcntl
import hashlib
import os
import plistlib
import shutil
import sqlite3
import stat
import subprocess as sp
from contextlib import closing, contextmanager
from pathlib import Path

from apps import CATALOG, DATA, ROOT, SYSTEM, bundle_info, intel_executable

PREFIX = DATA / "finder"
SHARED = PREFIX / "Users/Shared"
DARLING = ROOT / "runtime/opt/darling/bin/darling"
APPEARANCE = CATALOG / "Appearance.app/Contents"
APPKIT = Path("System/Library/Frameworks/AppKit.framework/Versions/C")
BRIDGE = CATALOG / "FinderLink.app/Contents/MacOS/FinderLink"


# Paths verified in the installer receipt. See COMPONENTS.md. Only expose
# surfaces that Desktop.open actually implements and the registry includes.
SHELL_BUNDLES = {
    "apps": Path("System/Applications/Apps.app"),
    "store": Path("System/Applications/App Store.app"),
    "settings": Path("System/Applications/System Settings.app"),
    "search": Path("System/Library/CoreServices/Spotlight.app"),
}
RUNTIME_APPS = {
    Path("Applications/TextEdit.app"),
    Path("Applications/Chess.app"),
    Path("Applications/Utilities/Console.app"),
}


@contextmanager
def directory(relative, create=False, prefix=None):
    """Traverse the private upper layer without following guest symlinks."""
    if relative.is_absolute() or ".." in relative.parts:
        raise ValueError("Invalid Finder prefix path")
    flags = os.O_DIRECTORY | os.O_NOFOLLOW
    fd = os.open(prefix or PREFIX, flags)
    try:
        for name in relative.parts:
            if create:
                try:
                    os.mkdir(name, dir_fd=fd)
                except FileExistsError:
                    pass
            child = os.open(name, flags, dir_fd=fd)
            os.close(fd)
            fd = child
        yield fd
    finally:
        os.close(fd)


def repair_empty_registry(prefix=PREFIX):
    """Retire only observed empty, truncated v3 schemas from idle profiles."""
    relative = Path("private/var/db")
    name = "launchservices.db"
    tables = {"bundle", "uti", "uti_conforms", "uti_icon"}
    try:
        with (
            directory(relative, prefix=prefix) as folder,
            open(
                Path(str(prefix) + ".run-lock"),
                "a",
                opener=lambda path, flags: os.open(path, flags | os.O_NOFOLLOW, 0o600),
            ) as lock,
        ):
            fcntl.flock(lock, fcntl.LOCK_EX | fcntl.LOCK_NB)
            marker = prefix / ".init.pid"
            if marker.is_symlink():
                return False
            if marker.exists():
                try:
                    os.kill(int(marker.read_text()), 0)
                    return False
                except ProcessLookupError:
                    pass  # An interrupted session may leave a stale marker.
            if any(item.startswith(name + "-") for item in os.listdir(folder)):
                return False
            with open(
                name,
                "rb",
                opener=lambda path, flags: os.open(
                    path, flags | os.O_NOFOLLOW | os.O_NONBLOCK, dir_fd=folder
                ),
            ) as file:
                info = os.fstat(file.fileno())
                if not stat.S_ISREG(info.st_mode) or info.st_nlink != 1:
                    return False
                uri = f"file:/proc/self/fd/{file.fileno()}?mode=ro&immutable=1"
                with closing(sqlite3.connect(uri, uri=True)) as db:
                    names = {
                        row[0]
                        for row in db.execute(
                            "SELECT name FROM sqlite_master WHERE type='table'"
                        )
                    }
                    # Shutdown during the old non-atomic bootstrap can leave
                    # only bundle, or stop just before uti_tag is created.
                    if names not in (
                        {"globals", "sqlite_sequence", "bundle"},
                        tables | {"globals", "sqlite_sequence"},
                    ):
                        return False
                    if db.execute("SELECT key,value FROM globals").fetchall() != [
                        ("version", "3")
                    ]:
                        return False
                    if any(
                        db.execute(f"SELECT 1 FROM {table} LIMIT 1").fetchone()
                        for table in (tables & names) | {"sqlite_sequence"}
                    ):
                        return False
                if not os.path.samestat(
                    info, os.stat(name, dir_fd=folder, follow_symlinks=False)
                ):
                    return False
                backup = name + ".incomplete-" + os.urandom(8).hex()
                os.rename(name, backup, src_dir_fd=folder, dst_dir_fd=folder)
                return True
    except (OSError, sqlite3.Error, ValueError, OverflowError):
        return False


SERVICES = Path(
    "System/Library/Frameworks/CoreServices.framework/Versions/A/Frameworks/LaunchServices.framework/Versions/A"
)


def web_services(prefix, enable):
    """Temporarily use the desktop URL handler while this prefix is locked."""
    source = CATALOG / "Browser.app/Contents/Frameworks"
    names = ("LSBase", "LaunchServices")
    if enable and not all((source / name).is_file() for name in names):
        return
    with directory(SERVICES, create=enable, prefix=prefix) as folder:
        for name in names if enable else reversed(names):
            target = "/Volumes/SystemRoot" + str((source / name).resolve())
            try:
                current = os.readlink(name, dir_fd=folder)
            except FileNotFoundError:
                if enable:
                    os.symlink(target, name, dir_fd=folder)
            except OSError:
                return
            else:
                if current != target:
                    return
                if not enable:
                    os.unlink(name, dir_fd=folder)


def link_frames():
    """Point the private overlay at the catalog's own AppKit re-export."""
    names = ("HostUI", "AppKit")
    framework = APPEARANCE / "Frameworks"
    if not all((framework / name).is_file() for name in names):
        return
    with directory(APPKIT, create=True) as folder:
        # Never shadow an existing custom framework. HostUI must be visible
        # before the new AppKit is published.
        if any(name in names for name in os.listdir(folder)):
            return
        for name in names:
            target = "/Volumes/SystemRoot" + str((framework / name).resolve())
            os.symlink(target, name, dir_fd=folder)


def set_appearance(dark, prefix=None):
    prefix = prefix or PREFIX
    helper = APPEARANCE / "MacOS/Appearance"
    if not helper.is_file() or not (prefix / "Users").is_dir():
        return
    env = dict(os.environ, DPREFIX=str(prefix), DARLING_ROOTLESS="1")
    env.pop("DARLING_NONROOT", None)
    sp.run(
        [DARLING, "exec", helper, "dark" if dark else "light"],
        env=env,
        stdin=sp.DEVNULL,
        stdout=sp.DEVNULL,
        stderr=sp.DEVNULL,
        timeout=10,
        check=True,
    )


def set_browser(app):
    """Update Launch Services only in the desktop file manager's profile."""
    helper = CATALOG / "Browser.app/Contents/MacOS/Browser"
    if not app or not app.handles_web or not app.bundle or not helper.is_file():
        return
    env = dict(os.environ, DPREFIX=str(PREFIX), DARLING_ROOTLESS="1")
    env.pop("DARLING_NONROOT", None)
    sp.run(
        [
            DARLING,
            "exec",
            helper,
            "--set",
            "/Volumes/SystemRoot" + str(app.bundle.resolve()),
        ],
        env=env,
        stdin=sp.DEVNULL,
        stdout=sp.DEVNULL,
        stderr=sp.DEVNULL,
        timeout=12,
        check=True,
    )


def targets(apps):
    for key, app in apps.items():
        if key in SHELL_BUNDLES:
            if app.kind != "MacnCheez":
                continue
        elif (
            app.kind != "macOS"
            or not app.bundle
            or app.bundle.is_relative_to(SYSTEM)
            or not app.name
            or Path(app.name).name != app.name
        ):
            continue
        token = hashlib.sha256(os.fsencode(key)).hexdigest()[:32]
        yield key, app, token, SHARED / (".macncheez-open-" + token)


def expose_application(source, destination):
    # NSWorkspace checks the package directory itself with lstat. Keep a
    # real directory there and share the bundle contents one level below.
    if os.path.lexists(SYSTEM / destination):
        return
    with (
        directory(source / "Contents"),
        directory(destination.parent, create=True) as folder,
    ):
        os.mkdir(destination.name, dir_fd=folder)
    with directory(destination) as folder:
        os.symlink(
            os.path.relpath(source / "Contents", destination), "Contents", dir_fd=folder
        )


def write_file(parent, name, source, mode=0o644):
    fd = os.open(name, os.O_CREAT | os.O_EXCL | os.O_WRONLY, mode, dir_fd=parent)
    with os.fdopen(fd, "wb") as stream:
        if isinstance(source, bytes):
            stream.write(source)
        else:
            with source.open("rb") as original:
                shutil.copyfileobj(original, stream)


def launcher(dest, app, token, key):
    if os.path.lexists(SYSTEM / dest):
        return
    # Reserve the name exclusively, then publish Info.plist last. Never merge
    # into an existing bundle, including an empty directory or a broken link.
    with directory(dest.parent, create=True) as folder:
        os.mkdir(dest.name, dir_fd=folder)
    info = {
        "CFBundleName": dest.stem,
        "CFBundleExecutable": "FinderLink",
        "CFBundleIdentifier": "org.macncheez.link." + token,
        "MacnCheezLink": token,
        "CFBundlePackageType": "APPL",
        "CFBundleVersion": "1",
        "LSUIElement": True,
    }
    contents = dest / "Contents"
    with directory(contents / "MacOS", create=True) as folder:
        write_file(folder, "FinderLink", BRIDGE, 0o755)
    if key in SHELL_BUNDLES:
        from finder_icons import shell_icon

        with directory(contents / "Resources", create=True) as folder:
            write_file(folder, "Icon.icns", shell_icon(key))
        info["CFBundleIconFile"] = "Icon.icns"
    elif app.bundle:
        metadata = bundle_info(app.bundle) or {}
        icon = metadata.get("CFBundleIconFile")
        if isinstance(icon, str) and icon and Path(icon).name == icon:
            name = icon if icon.endswith(".icns") else icon + ".icns"
            original = app.bundle / "Contents/Resources" / name
            if (
                original.is_file()
                and not original.is_symlink()
                and original.resolve().is_relative_to(app.bundle.resolve())
            ):
                with directory(contents / "Resources", create=True) as folder:
                    write_file(folder, "Icon.icns", original)
                info["CFBundleIconFile"] = "Icon.icns"
    with directory(contents) as folder:
        write_file(folder, "Info.plist", plistlib.dumps(info))
    if dest.parent != Path("Applications"):
        launcher(Path("Applications") / dest.name, app, token, key)


def publish(apps, reset=False):
    """Publish only in the Finder overlay, preserving both guest layers."""
    if not (PREFIX / "Users").is_dir():
        return
    conflicts = (FileExistsError, FileNotFoundError, NotADirectoryError)
    for app in apps.values():
        if app.kind == "macOS" and app.bundle and app.bundle.is_relative_to(SYSTEM):
            path = app.bundle.relative_to(SYSTEM)
            if path in RUNTIME_APPS and bundle_info(app.bundle):
                try:
                    expose_application(path, Path("System") / path)
                except conflicts:
                    continue
    if not BRIDGE.is_file() or not intel_executable(BRIDGE):
        return
    if reset:
        list(requests(apps))
    for key, app, token, _ in targets(apps):
        dest = SHELL_BUNDLES.get(key, Path("Applications") / (app.name + ".app"))
        try:
            launcher(dest, app, token, key)
        except conflicts:
            continue


def requests(apps):
    # FinderLink creates empty, exclusive files. Never read or remove arbitrary
    # guest content, even if a directory or link occupies one of those names.
    try:
        with directory(SHARED.relative_to(PREFIX)) as shared:
            for key, _, _, request in targets(apps):
                try:
                    entry = os.stat(request.name, dir_fd=shared, follow_symlinks=False)
                    if (
                        stat.S_ISREG(entry.st_mode)
                        and not entry.st_size
                        and entry.st_nlink == 1
                    ):
                        os.unlink(request.name, dir_fd=shared)
                        yield key
                except (FileNotFoundError, IsADirectoryError):
                    continue
    except (FileNotFoundError, NotADirectoryError):
        return


if __name__ == "__main__":
    import sys

    from apps import FINDER, registry

    if sys.argv[1:] == ["repair-registry"]:
        repair_empty_registry(Path(os.environ["DPREFIX"]))
        sys.exit(0)

    if sys.argv[1:] in (["links-on"], ["links-off"]):
        try:
            web_services(Path(os.environ["DPREFIX"]), sys.argv[1] == "links-on")
        except (FileNotFoundError, NotADirectoryError):
            pass
        sys.exit(0)

    repair_empty_registry()
    if not (PREFIX / "Users").exists():
        env = dict(os.environ, DPREFIX=str(PREFIX), DARLING_ROOTLESS="1")
        env.pop("DARLING_NONROOT", None)
        sp.run([DARLING, "shell", "/usr/bin/true"], env=env, check=True)
        # Keep this server for Finder. Shutting down immediately after true
        # can interrupt Launch Services partway through schema creation.
    apps = registry()
    publish(apps, reset=True)
    try:
        link_frames()
        if os.getenv("MACNCHEEZ_URL_SOCKET"):
            web_services(PREFIX, True)
        set_appearance(os.environ.pop("MACNCHEEZ_APPEARANCE", "") == "dark")
        set_browser(apps.get(os.environ.pop("MACNCHEEZ_WEB_HANDLER", "")))
    except (OSError, sp.SubprocessError):
        # A missing optional catalog should not prevent launching Finder.
        pass
    os.environ["DPREFIX"] = str(PREFIX)
    os.execv(apps[FINDER].command[0], apps[FINDER].command)
