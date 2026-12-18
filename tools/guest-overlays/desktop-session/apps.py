# SPDX-License-Identifier: GPL-3.0-or-later
"""Discover installed bundles and keep host launch adapters separate from guest apps."""

import hashlib
import json
import os
import plistlib
import pwd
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
    category: str = ""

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
        metadata = bundle / "Contents/Info.plist"
        if not metadata.is_file() or metadata.stat().st_size > 4 * 1024**2:
            return None
        with metadata.open("rb") as f:
            data = plistlib.load(f)
        name = data["CFBundleExecutable"]
        if (
            not isinstance(name, str)
            or Path(name).name != name
            or not name
            or "\n" in name
        ):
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


def guest_installs():
    """Discover bundles copied by Finder or installed from a shell."""
    try:
        ignored = json.loads((DATA / "excluded-installs.json").read_text())
        if not isinstance(ignored, list) or not all(
            isinstance(s, str) for s in ignored
        ):
            return
        excluded = {name.casefold() for name in ignored}
    except FileNotFoundError:
        excluded = set()
    except (OSError, ValueError):
        return
    login = pwd.getpwuid(os.getuid()).pw_name
    roots = (
        folder
        for prefix in (app_prefix(TERMINAL), DATA / "finder")
        for folder in (
            prefix / "Users" / login / "Applications",
            prefix / "Applications",
        )
    )
    for root in roots:
        for folder in (root, root / "Utilities"):
            try:
                if not folder.is_dir() or folder.resolve(strict=True) != folder:
                    continue
                entries = sorted(folder.glob("*.app"))
            except (OSError, RuntimeError):
                continue
            for path in entries:
                if path.name.startswith(".") or path.name.casefold() in excluded:
                    continue
                if any(ord(c) < 32 or 0xD800 <= ord(c) <= 0xDFFF for c in path.name):
                    continue
                try:
                    metadata = path / "Contents/Info.plist"
                    if metadata.resolve(strict=True) != metadata:
                        continue
                    info = bundle_info(path)
                    if not info or info.get("CFBundlePackageType", "APPL") != "APPL":
                        continue
                    binary = path / "Contents/MacOS" / info["CFBundleExecutable"]
                    if binary.resolve(strict=True) != binary:
                        continue
                    if info.get("MacnCheezLink") or info.get("LSBackgroundOnly"):
                        continue
                    yield path, info
                except (OSError, ValueError, RuntimeError):
                    # An installer may still be populating the bundle.
                    continue


def launch_options():
    # Preferences belong to the desktop owner. Never take options from the
    # installed app, an installer, or a request received by FinderLink.
    try:
        options = json.loads((DATA / "launch-options.json").read_text())
        if isinstance(options, dict):
            return options
    except (OSError, ValueError):
        pass
    return {}


def desktop_command(bundle, options):
    command = (LAUNCHER, "run", bundle)
    if not isinstance(options, dict):
        return command
    if options.get("software_rendering") is True:
        command += ("--disable-gpu",)
    relative = options.get("workspace_child")
    if not isinstance(relative, str) or not relative:
        return command
    try:
        child = bundle / relative
        if (
            Path(relative).is_absolute()
            or child.resolve(strict=True) != child
            or not child.is_relative_to(bundle / "Contents")
        ):
            return command
        info = bundle_info(child)
        if not info:
            return command
        executable = child / "Contents/MacOS" / info["CFBundleExecutable"]
        if executable.resolve(strict=True) != executable or not intel_executable(
            executable
        ):
            return command
    except (OSError, ValueError, RuntimeError):
        return command
    # The helper verifies the connecting peer and asks before sharing.
    helper = Path(__file__).resolve().parent.parent / "desktop/child.py"
    return (
        "python3",
        "-I",
        helper,
        "--nested",
        executable,
        "/Volumes/SystemRoot" + str(child),
        *command,
    )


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

    options = launch_options()

    def register(path, info):
        if not info:
            return
        try:
            key = str(path.resolve(strict=True))
            if key in apps:
                return
            apps[key] = App(
                path.stem,
                icons.get(path.stem) or bundle_icon(path, info),
                desktop_command(path, options.get(key)),
                "macOS",
                info["CFBundleExecutable"],
                path,
                macho.select(path / "Contents/MacOS" / info["CFBundleExecutable"]),
                declares_web(info),
                info.get("LSApplicationCategoryType", ""),
            )
        except (OSError, ValueError, RuntimeError):
            return

    for path in bundles:
        register(path, bundle_info(path))
    # Keep existing apps and dedicated launcher profiles authoritative. A
    # shell install cannot replace one just by copying a same-named bundle.
    names = {app.name.casefold() for app in apps.values()}
    for path, info in guest_installs():
        if path.stem.casefold() not in names:
            register(path, info)
            names.add(path.stem.casefold())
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
    open_in_guest(app, url)


def open_in_guest(app, *arguments):
    if not app.bundle:
        raise ValueError("A Mac application bundle is required.")
    key = str(app.bundle.resolve())
    prefix = DATA / "finder" if key == FINDER else app_prefix(key)
    if not (prefix / ".init.pid").is_file():
        raise RuntimeError("The app is no longer running.")
    guest_path = "/Volumes/SystemRoot" + key
    if app.cpu == "arm64" and Path(key).parent == APPS:
        guest_path = "/Applications/" + Path(key).name
    # This is the final delivery to a running browser. A guest prefix can
    # retain its launch environment, so override both forwarding variables
    # explicitly or open -a will send the link back to Desktop.browse.
    env = dict(
        os.environ,
        DPREFIX=str(prefix),
        DARLING_ROOTLESS="1",
        MACNCHEEZ_URL_SOCKET="",
        MACNCHEEZ_WEB_BUNDLE="",
    )
    env.pop("DARLING_NONROOT", None)
    sp.run(
        [
            runtime(app.bundle) / "opt/darling/bin/darling",
            "exec",
            runtime(app.bundle) / "opt/darling/libexec/darling/usr/bin/open",
            # With no document, open the bundle directly. Passing -a alone
            # can deliver the app directory as a document to the delegate.
            *(["-a"] if arguments else []),
            guest_path,
            *arguments,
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
