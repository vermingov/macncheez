# MacnCheez Desktop

Launch **MacnCheez Desktop** from the Linux application menu or run `macncheez desktop`. The usual app launchers still open independent windows. Close an app before moving its profile between desktop and native modes.

The desktop runs a private nested Wayland compositor and D-Bus session. The shell, App Store, search and System Settings are MacnCheez components built with GTK. Mac applications run as Mach-O executables through the compatibility layer. Apple’s operating system, store client, Apple ID and purchase services are outside the scope of this project.

## Use the desktop

- Open Applications from the Dock or press Alt Space to search. Finder can browse the guest home and its LinuxHome link. Host file permissions apply.
- Use System Settings for the shell appearance, wallpaper, Dock size, clock and desktop shortcuts. The guest System Preferences bundle has its own settings.
- The App Store offers three locally built Mac utilities. Calculator, Stopwatch and Converter are Objective-C AppKit applications. Get installs a bundle in `~/Applications`. Open starts it through the runtime.
- Use **Install .app** to select a trusted, unpacked Intel or universal Mac bundle. The installer checks metadata and executable headers, rejects special files and escaping symlinks, and refuses existing destinations. It does not authenticate publishers or check whether every framework is implemented. Imported apps run with access to your files.
- Finder uses a separate prefix. Its Applications folder contains the stock applications and generated Mac launcher bundles for apps with dedicated profiles. The guest launcher signals an installed application by ID. The host chooses the command from its own application list. Use the Dock or search if Finder has not refreshed yet.
- The optional Roblox and DeepSeek adapters require separate local installations and launch scripts. No third-party apps or profiles are bundled here.

## Controls

| Action | Shortcut |
| --- | --- |
| Search applications | Alt Space |
| Switch windows | Alt Tab |
| Minimize, restore | Alt M, then select the Dock icon or Window menu |
| Move, resize | Alt with left or right drag |
| Close window | Alt F4 |
| Toggle fullscreen | Alt F10 |
| Release pointer and leave fullscreen | Ctrl Alt Escape |
| End session immediately, discarding unsaved changes | Ctrl Alt Shift Escape |

Use the cheese menu to quit after saving work. The outer window belongs to the host compositor. Host shortcuts can take priority over nested bindings.

## Build and install

Use the [private runtime layout](../README.md). Place the checkout under `$MACNCHEEZ_ROOT/darling-src` and the installed runtime under `$MACNCHEEZ_ROOT/runtime/opt/darling`. If configured differently, export an absolute `MACNCHEEZ_ROOT` before building and installing the launcher. Set `DARLING_SRC` and `DARLING_BUILD` to a matching Darling source tree and configured build with the Darwin SDK headers. The runtime needs AppKit and its Wayland backend.

This optional desktop was tested on x86-64 CachyOS. Install dependencies on an Arch-based machine using the appropriate wlroots 0.20 package for your distribution.

```sh
sudo pacman -S --needed base-devel clang lld curl meson ninja wayland wayland-protocols wlroots0.20 libinput libevdev libxkbcommon libdrm libxcb xcb-util-wm pango cairo pixman json-c pcre2 python python-gobject python-cairo gtk3 gtk-layer-shell librsvg papirus-icon-theme dbus util-linux desktop-file-utils
cd tools/guest-overlays/desktop-session
./build-compositor
./build-catalog
python3 -m unittest -v test_apps
./install-launcher
```

The compositor script verifies the Sway 1.12 source archive, applies the desktop title and window-control patch and installs private binaries and the Sway license under `desktop-bin`. The utility build writes to `desktop-catalog`. The installer registers a per-user entry and `~/.local/bin/macncheez-desktop`. The shell keeps preferences in the XDG data directory under `macncheez/desktop`. No Linux package store is used by the desktop.

## Verification and limits

Test on a disposable outer Wayland display using a temporary home and XDG data directory. Verify that only one MacnCheez Desktop window appears on the outer display. Install the three utilities, calculate 7 + 2, convert one kilometre to miles, and pause and reset the stopwatch. Open Finder and check Applications, minimize and restore a window, exercise the fullscreen escape, and reopen the desktop to check preferences. Test individual app profiles separately from active sessions.

Framework compatibility varies. The included Chess bundle can show a black board. A cold launch of DeepSeek alongside another large app has failed to load its welcome page in testing. Close the failed instance and relaunch separately. Some apps keep a process after closing their last window. This desktop does not provide complete macOS system services or full app compatibility.

The desktop source uses the repository GPL license. The separate Sway patch targets MIT-licensed Sway. Runtime dependencies include wlroots (MIT), GTK and GTK Layer Shell (LGPL), PyGObject (LGPL), Pycairo (LGPL or MPL), Papirus icons (GPL), and D-Bus (AFL or GPL).
