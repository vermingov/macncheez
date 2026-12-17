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
from urllib.parse import urlsplit
from xml.parsers.expat import ExpatError

import macho

LINUX_HOME = Path.home()
ROOT = Path(os.environ["MACNCHEEZ_ROOT"])
LAUNCHER = ROOT / "macncheez"
if not LAUNCHER.is_file():
    LAUNCHER = Path(__file__).resolve().parent.parent / "macncheez"
SYSTEM = ROOT / "runtime/opt/darling/libexec/darling"
DATA = (
    Path(os.getenv("XDG_DATA_HOME", LINUX_HOME / ".local/share")) / "macncheez/desktop"
)
HOME = DATA / "Home"
APPS = DATA.parent / "Applications"
LEGACY_APPS = LINUX_HOME / "Applications"

FINDER = str((SYSTEM / "System/Library/CoreServices/Finder.app").resolve())
TEXTEDIT = str((SYSTEM / "Applications/TextEdit.app").resolve())
TERMINAL = str((SYSTEM / "Applications/Utilities/iTerm.app").resolve())
CATALOG = ROOT / "desktop-catalog"
WEB = str((CATALOG / "MacnCheez Web.app").resolve())


def catalog_path(name):
    target = APPS / f"{name}.app"
    legacy = LEGACY_APPS / target.name
    if not target.is_dir() and legacy.is_dir():
        return legacy.resolve()
    return target.resolve()


STORE = {
    str(catalog_path(name)): (name, description, art)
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
    cpu: str = ""
    handles_web: bool = False

    @property
    def note(self):
        if self.cpu == "arm64":
            return "Apple Silicon · Experimental"
        return self.kind


def intel_executable(binary):
    return "x86_64" in macho.architectures(binary)


def runtime(bundle):
    if macho.executable(bundle)[1] == "arm64":
        return Path(os.getenv("MACNCHEEZ_ARM64_RUNTIME", ROOT / "runtime-arm64"))
    return ROOT / "runtime"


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
        if (
            binary.is_file()
            and os.access(binary, os.X_OK)
            and macho.architectures(binary)
        ):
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
        raise ValueError(
            "Select a Mac .app with an Intel 64-bit or Apple Silicon executable."
        )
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


def declares_web(info):
    types = info.get("CFBundleURLTypes")
    if not isinstance(types, list) or not info.get("CFBundleIdentifier"):
        return False
    schemes = {
        scheme.casefold()
        for item in types
        if isinstance(item, dict)
        for group in [item.get("CFBundleURLSchemes")]
        if isinstance(group, list)
        for scheme in group
        if isinstance(scheme, str)
    }
    return {"http", "https"} <= schemes


def bundle_icon(path, info):
    name = info.get("CFBundleIconFile")
    if isinstance(name, str) and name and Path(name).name == name:
        image = (
            path
            / "Contents/Resources"
            / (name if name.endswith(".icns") else name + ".icns")
        )
        if image.is_file() and image.resolve().is_relative_to(path.resolve()):
            return str(image)
    return "application-x-executable"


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
        "MacnCheez Web": "web-browser",
    }
    icons.update({name: art for name, _, art in STORE.values()})
    system = SYSTEM / "Applications"
    bundles = [
        SYSTEM / "System/Library/CoreServices/Finder.app",
        CATALOG / "MacnCheez Web.app",
    ]
    for folder in (
        system,
        system / "Utilities",
        Path("/Applications"),
        APPS,
        APPS / "Utilities",
        LEGACY_APPS,
        LEGACY_APPS / "Utilities",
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
            icons.get(path.stem) or bundle_icon(path, info),
            (LAUNCHER, "run", path),
            "macOS",
            info["CFBundleExecutable"],
            path,
            macho.select(path / "Contents/MacOS" / info["CFBundleExecutable"]),
            declares_web(info),
        )
    return apps


def web_address(text):
    if not text or len(text) > 8192 or any(ord(c) < 33 or ord(c) == 127 for c in text):
        return False
    try:
        parts = urlsplit(text)
        return bool(
            parts.scheme in ("https", "http")
            and parts.hostname
            and not parts.username
            and not parts.password
            and "\\" not in text
            and parts.port != 0
        )
    except ValueError:
        return False


def app_prefix(key):
    digest = hashlib.sha256(os.fsencode(key)).hexdigest()[:20]
    return DATA.parent / "apps" / digest


def open_in_browser(app, url):
    if not app.handles_web or not app.bundle or not web_address(url):
        raise ValueError("Invalid browser or web address.")
    prefix = app_prefix(str(app.bundle.resolve()))
    if not (prefix / ".init.pid").is_file():
        raise RuntimeError("The browser is no longer running.")
    env = dict(os.environ, DPREFIX=str(prefix), DARLING_ROOTLESS="1")
    env.pop("DARLING_NONROOT", None)
    sp.run(
        [
            runtime(app.bundle) / "opt/darling/bin/darling",
            "exec",
            runtime(app.bundle) / "opt/darling/libexec/darling/usr/bin/open",
            "-a",
            "/Volumes/SystemRoot" + str(app.bundle.resolve()),
            url,
        ],
        env=env,
        check=True,
        timeout=10,
        stdin=sp.DEVNULL,
        stdout=sp.DEVNULL,
        stderr=sp.DEVNULL,
    )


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
        prefix = app_prefix(key)
    else:
        return process.terminate()
    rt = ROOT / "runtime"
    if key.startswith("/") and Path(key).is_dir():
        rt = runtime(Path(key))
    env = dict(os.environ, DPREFIX=str(prefix), DARLING_ROOTLESS="1")
    env.pop("DARLING_NONROOT", None)
    if process.poll() is None:
        sp.run(
            [rt / "opt/darling/bin/darling", "shutdown"],
            env=env,
            timeout=8,
            check=True,
            stdin=sp.DEVNULL,
            stdout=sp.DEVNULL,
            stderr=sp.DEVNULL,
        )
