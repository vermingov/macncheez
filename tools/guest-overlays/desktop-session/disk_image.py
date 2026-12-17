# SPDX-License-Identifier: GPL-3.0-or-later
"""Install a single app from a guest-mounted disk image, without running it."""

import os
import plistlib
import subprocess as sp
import tempfile
from pathlib import Path
from xml.parsers.expat import ExpatError

from apps import APPS, ROOT, bundle_info, install_bundle


def image_app(entities, volumes):
    candidates = []
    for entry in entities:
        mount = entry.get("mount-point") if isinstance(entry, dict) else None
        if not isinstance(mount, str):
            continue
        path = Path(mount)
        if path.parent != Path("/Volumes") or path.name in ("..", "SystemRoot"):
            continue
        volume = volumes / path.name
        if volume.is_symlink() or not volume.is_dir():
            continue
        for app in volume.iterdir():
            if (
                app.name.startswith(".")
                or app.suffix != ".app"
                or app.is_symlink()
                or any(ord(c) < 32 for c in app.name)
            ):
                continue
            if bundle_info(app):
                candidates.append(app)
    if len(candidates) != 1:
        raise ValueError(
            "This image needs a single Mac app at the top level. Open it in Finder to inspect its contents."
        )
    return candidates[0]


def install_image(image, destination=APPS):
    if image.suffix.lower() != ".dmg" or not image.is_file():
        raise ValueError("Choose a disk image (.dmg).")
    darling = ROOT / "runtime/opt/darling/bin/darling"
    with tempfile.TemporaryDirectory(prefix="mc-image-", dir="/tmp") as work:
        prefix = Path(work) / "guest"
        env = dict(os.environ, HOME=work, DPREFIX=str(prefix), DARLING_ROOTLESS="1")
        for key in (
            "DARLING_NONROOT",
            "DISPLAY",
            "WAYLAND_DISPLAY",
            "MACNCHEEZ_URL_SOCKET",
        ):
            env.pop(key, None)
        opts = {"env": env, "stdin": sp.DEVNULL, "stderr": sp.DEVNULL}
        try:
            result = sp.run(
                [
                    darling,
                    "shell",
                    "/usr/bin/hdiutil",
                    "attach",
                    "-nobrowse",
                    "-plist",
                    "/Volumes/SystemRoot" + str(image.absolute()),
                ],
                stdout=sp.PIPE,
                timeout=90,
                check=False,
                **opts,
            )
            if result.returncode:
                raise ValueError(
                    "Couldn’t mount this disk image. Try opening it in Finder."
                )
            try:
                entities = plistlib.loads(result.stdout)["system-entities"]
                if not isinstance(entities, list):
                    raise TypeError
            except (
                TypeError,
                KeyError,
                ValueError,
                ExpatError,
                plistlib.InvalidFileException,
            ) as exc:
                raise ValueError("Couldn’t read the mounted volume list.") from exc
            # FUSE mounts only exist inside this temporary server's mount
            # namespace. Keep /proc/.../root intact until the copy completes.
            pid = int((prefix / ".init.pid").read_text())
            volumes = Path(f"/proc/{pid}/root") / prefix.relative_to("/") / "Volumes"
            app = image_app(entities, volumes)
            return install_bundle(app, destination)
        finally:
            sp.run(
                [darling, "shutdown"],
                stdout=sp.DEVNULL,
                timeout=12,
                check=False,
                **opts,
            )
