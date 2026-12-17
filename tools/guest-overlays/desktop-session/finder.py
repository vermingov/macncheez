# SPDX-License-Identifier: GPL-3.0-or-later
"""Publish launchable Mac application links inside the desktop Finder prefix."""

import hashlib
import os
import plistlib
import shutil
import tempfile
from pathlib import Path

from apps import CATALOG, DATA, ROOT, SYSTEM, bundle_info

PREFIX = DATA / "finder"
SHARED = PREFIX / "Users/Shared"
BRIDGE = CATALOG / "FinderLink.app/Contents/MacOS/FinderLink"


def targets(apps):
    for key, app in apps.items():
        if app.kind != "macOS":
            continue
        bundle = app.bundle
        if not bundle or bundle.is_relative_to(SYSTEM):
            continue
        token = hashlib.sha256(os.fsencode(key)).hexdigest()[:32]
        yield key, app, token, SHARED / (".macncheez-open-" + token)


def publish(apps, reset=False):
    """Use a separate Finder overlay. Never replace a user's existing bundle."""
    if not BRIDGE.is_file():
        return
    if not (PREFIX / "Users").is_dir():
        return
    folder = PREFIX / "Applications"
    folder.mkdir(parents=True, exist_ok=True)
    for _, app, token, request in targets(apps):
        if reset:
            request.unlink(missing_ok=True)
        dest = folder / (app.name + ".app")
        if dest.exists() or dest.is_symlink():
            continue
        with tempfile.TemporaryDirectory(dir=folder) as temp:
            path = Path(temp) / "Contents"
            (path / "MacOS").mkdir(parents=True)
            shutil.copy2(BRIDGE, path / "MacOS/FinderLink")
            info = {
                "CFBundleName": app.name,
                "CFBundleExecutable": "FinderLink",
                "CFBundleIdentifier": "org.macncheez.link." + token,
                "MacnCheezLink": token,
                "CFBundlePackageType": "APPL",
                "CFBundleVersion": "1",
                "LSUIElement": True,
            }
            metadata = bundle_info(app.bundle) or {}
            icon = metadata.get("CFBundleIconFile")
            if isinstance(icon, str) and icon and Path(icon).name == icon:
                name = icon if icon.endswith(".icns") else icon + ".icns"
                original = app.bundle / "Contents/Resources" / name
                if original.is_file() and not original.is_symlink():
                    (path / "Resources").mkdir()
                    shutil.copyfile(original, path / "Resources/Icon.icns")
                    info["CFBundleIconFile"] = "Icon.icns"
            (path / "Info.plist").write_bytes(plistlib.dumps(info))
            Path(temp).rename(dest)


def requests(apps):
    # The guest can only request a known, installed app. No guest data is read.
    for key, _, _, request in targets(apps):
        try:
            request.unlink()
        except (FileNotFoundError, IsADirectoryError):
            continue
        yield key


if __name__ == "__main__":
    import subprocess as sp

    from apps import FINDER, registry

    darling = ROOT / "runtime/opt/darling/bin/darling"
    if not (PREFIX / "Users").exists():
        env = dict(os.environ, DPREFIX=str(PREFIX), DARLING_ROOTLESS="1")
        env.pop("DARLING_NONROOT", None)
        sp.run([darling, "shell", "/usr/bin/true"], env=env, check=True)
        sp.run([darling, "shutdown"], env=env, check=True)
    apps = registry()
    publish(apps, reset=True)
    os.environ["DPREFIX"] = str(PREFIX)
    os.execv(apps[FINDER].command[0], apps[FINDER].command)
