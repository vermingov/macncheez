# SPDX-License-Identifier: GPL-3.0-or-later
"""Discover installed bundles and keep host launch adapters separate from guest apps."""

import hashlib
import os
import plistlib
import shutil
import stat
import subprocess as sp
import tempfile
from dataclasses import dataclass
from pathlib import Path
from xml.parsers.expat import ExpatError

HOME = Path.home()
ROOT = Path(os.environ["MACNCHEEZ_ROOT"])
LAUNCHER = ROOT / "macncheez"
if not LAUNCHER.is_file():
    LAUNCHER = Path(__file__).resolve().parent.parent / "macncheez"
SYSTEM = ROOT / "runtime/opt/darling/libexec/darling"
APPS = HOME / "Applications"
DATA = Path(os.getenv("XDG_DATA_HOME", HOME / ".local/share")) / "macncheez/desktop"

FINDER = str((SYSTEM / "System/Library/CoreServices/Finder.app").resolve())
TEXTEDIT = str((SYSTEM / "Applications/TextEdit.app").resolve())
TERMINAL = str((SYSTEM / "Applications/Utilities/iTerm.app").resolve())
CATALOG = ROOT / "desktop-catalog"
STORE = {
    str((APPS / f"{name}.app").resolve()): (name, description, art)
    for name, description, art in [
        (
            "Calculator",
            "Arithmetic, percentages and sign changes.",
            "accessories-calculator",
        ),
        ("Stopwatch", "Time an activity, pause and reset.", "chronometer"),
        (
            "Converter",
            "Convert distance, temperature and weight.",
            "accessories-dictionary",
        ),
    ]
}


@dataclass(frozen=True)
class App:
    name: str
    icon: str
    command: tuple = ()
    kind: str = "MacnCheez"
    executable: str = ""
    bundle: Path | None = None

    @property
    def note(self):
        if self.executable == "Chess":
            return "Board may render black"
        return self.kind


def intel_executable(binary):
    """Recognize Intel 64-bit Mach-O and universal executable headers."""
    with binary.open("rb") as stream:
        header = stream.read(8)
        if header == bytes.fromhex("cffaedfe07000001"):
            return True
        stride = {bytes.fromhex("cafebabe"): 20, bytes.fromhex("cafebabf"): 32}.get(
            header[:4]
        )
        count = int.from_bytes(header[4:], "big")
        if not stride or not 1 <= count <= 64:
            return False
        for _ in range(count):
            entry = stream.read(stride)
            if len(entry) == stride and entry[:4] == bytes.fromhex("01000007"):
                return True
    return False


def bundle_info(bundle):
    try:
        if bundle.suffix != ".app":
            return None
        with (bundle / "Contents/Info.plist").open("rb") as f:
            data = plistlib.load(f)
        name = data["CFBundleExecutable"]
        if not isinstance(name, str) or Path(name).name != name or not name:
            return None
        binary = bundle / "Contents/MacOS" / name
        if binary.is_file() and os.access(binary, os.X_OK) and intel_executable(binary):
            return data
    except (
        OSError,
        KeyError,
        TypeError,
        ValueError,
        ExpatError,
        plistlib.InvalidFileException,
    ):
        pass
    return None


def install_bundle(bundle, destination=APPS):
    if not bundle_info(bundle) or bundle.is_symlink():
        raise ValueError("Select a Mac .app with an Intel 64-bit executable.")
    destination.mkdir(parents=True, exist_ok=True)
    target = destination / bundle.name
    if target.exists() or target.is_symlink():
        raise FileExistsError("An app with this name is already installed.")
    if destination.resolve().is_relative_to(bundle.resolve()):
        raise ValueError("The destination is inside the app.")
    for path in bundle.rglob("*"):
        mode = path.lstat().st_mode
        if stat.S_ISLNK(mode):
            if os.path.isabs(os.readlink(path)) or not path.resolve().is_relative_to(
                bundle.resolve()
            ):
                raise ValueError("This app contains a link outside the bundle.")
        elif not (stat.S_ISDIR(mode) or stat.S_ISREG(mode)):
            raise ValueError("This bundle contains a special file.")
    with tempfile.TemporaryDirectory(dir=destination) as tmp:
        staged = Path(tmp) / bundle.name
        shutil.copytree(bundle, staged, symlinks=True)
        if not bundle_info(staged):
            raise ValueError("The copied app is incomplete.")
        staged.rename(target)
    return target


def registry():
    apps = {
        "apps": App("Applications", "view-app-grid-symbolic"),
        "store": App("App Store", "system-software-install"),
        "settings": App("System Settings", "preferences-system"),
        "search": App("Spotlight", "system-search"),
    }
    for key, name, path, icon in [
        (
            "roblox",
            "Roblox",
            "roblox-player/RobloxPlayer.app",
            "roblox-player/icon.png",
        ),
        (
            "deepseek",
            "DeepSeek Harness",
            "build/deepseek-harness/direct/DeepSeek Harness.app",
            "build/deepseek-harness/intel/DeepSeek Harness.app/Contents/Resources/icon.png",
        ),
    ]:
        if (ROOT / key).is_file() and (ROOT / path).is_dir():
            apps[key] = App(
                name, str(ROOT / icon), (ROOT / key,), "macOS", bundle=ROOT / path
            )
    icons = {
        "TextEdit": "accessories-text-editor",
        "Chess": "chess",
        "Console": "utilities-log-viewer",
        "iTerm": "utilities-terminal",
        "System Preferences": "preferences-system",
        "Finder": "system-file-manager",
    }
    icons.update({name: art for name, _, art in STORE.values()})
    system = SYSTEM / "Applications"
    bundles = [SYSTEM / "System/Library/CoreServices/Finder.app"]
    for folder in (
        system,
        system / "Utilities",
        Path("/Applications"),
        APPS,
        APPS / "Utilities",
        Path(os.getenv("XDG_DATA_HOME", HOME / ".local/share"))
        / "macncheez/Applications",
    ):
        bundles.extend(sorted(folder.glob("*.app")))
    for path in bundles:
        info = bundle_info(path)
        if not info:
            continue
        key = str(path.resolve())
        if key in apps:
            continue
        apps[key] = App(
            path.stem,
            icons.get(path.stem, "application-x-executable"),
            (LAUNCHER, "run", path),
            "macOS",
            info["CFBundleExecutable"],
            path,
        )
    return apps


def quit_guest(key, process):
    # The two adapters have their own launch environments. Roblox exits through
    # its container, while DeepSeek uses a stable profile in XDG_DATA_HOME.
    if process.poll() is not None:
        return
    if key == "deepseek":
        prefix = (
            DATA.parent.parent / "deepseek-darling/guest/.local/share/skydive-darwin"
        )
    elif key == FINDER:
        prefix = DATA / "finder"
    elif key.startswith("/"):
        digest = hashlib.sha256(os.fsencode(key)).hexdigest()[:20]
        prefix = DATA.parent / "apps" / digest
    else:
        return process.terminate()
    env = dict(os.environ, DPREFIX=str(prefix), DARLING_ROOTLESS="1")
    env.pop("DARLING_NONROOT", None)
    if process.poll() is None:
        sp.run(
            [ROOT / "runtime/opt/darling/bin/darling", "shutdown"],
            env=env,
            timeout=8,
            check=True,
            stdin=sp.DEVNULL,
            stdout=sp.DEVNULL,
            stderr=sp.DEVNULL,
        )
