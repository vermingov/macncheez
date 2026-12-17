# MacnCheez Desktop

Launch **MacnCheez Desktop** from the Linux application menu or run `macncheez desktop`. The usual app launchers still open independent windows. Close an app before moving its profile between desktop and native modes.

The desktop runs a private nested Wayland compositor and D-Bus session. The shell, App Store, search and System Settings are MacnCheez components built with GTK. Mac applications run as Mach-O executables through the compatibility layer. Apple’s operating system, store client, Apple ID and purchase services are outside the scope of this project.

## Use the desktop

- Open Applications from the Dock or press Alt Space to search applications, files and actions. Use the arrow keys to select a result and Enter to open it. File previews and file search are limited to supported local items.
- Drag on the wallpaper to select shortcuts together. Drag the selection to move it. Right-click for layout options. Removing a shortcut leaves its app installed. Drag Dock icons to reorder them and use their context menus to pin or remove apps. Downloads and Trash open as stacks.
- Click the clock for notifications or open Control Center for quick changes. System Settings controls appearance, wallpaper, Desktop & Dock, the menu bar and accessibility. Appearance changes apply to the shell, window decorations, Finder and MacnCheez Web. Other Mac apps can have independent settings.
- Finder uses a separate guest profile. Its Applications folder includes stock apps and launcher bundles for installed apps with dedicated profiles. The launcher sends an ID to the desktop, which chooses the command from its application list. LinuxHome and shared folders use the permissions of your Linux account.
- The App Store offers three locally built Objective-C AppKit utilities. Get installs Calculator, Stopwatch or Converter in the MacnCheez Applications folder. Open starts it through the runtime.
- Use **Install .app** to select a trusted, unpacked Mac bundle. The installer checks metadata and executable headers, rejects special files and escaping symlinks, and refuses existing destinations. It does not authenticate publishers. Only run trusted apps. They have access to your files.
- Intel and universal apps use the x86-64 runtime when an Intel slice exists. Apple Silicon programs require the [separate ARM64 runtime](../desktop/arm64-runtime/) and [experimental translator](../desktop/arm64/). Basic programs and Wayland connection tests work. ARM64 AppKit windows still need protocol marshalling, callbacks and keyboard support.
- The optional Roblox and DeepSeek adapters require separate local installations and launch scripts. No third-party apps or profiles are bundled here.

### Home folders and menus

Inside the desktop, the standard Mac Desktop, Documents, Downloads, Movies, Music, Pictures and Public folders share one private set of directories in `$XDG_DATA_HOME/macncheez/desktop/Home`. The usual Linux location is `~/.local/share/macncheez/desktop/Home`. Finder, iTerm, Spotlight and the Downloads stack use these folders. The guest home in iTerm is still `/Users/<login>`. Use its **LinuxHome** shortcut to reach your Linux files. This is folder separation. MacnCheez apps retain your Linux file permissions.

Each app keeps its existing profile, including Library and files at the root of its home. Each new desktop session generates its own `user-dirs.dirs` for the guest runtime. Existing Linux documents remain where they are. Native launches use the host folder settings. New app installs use `$XDG_DATA_HOME/macncheez/Applications`. Bundles previously installed in the host's `~/Applications` remain discoverable.

The desktop passes `MACNCHEEZ_SESSION_MENU=screen` to its app launchers. The launcher temporarily selects AppKit's screen menu while it holds the profile lock. The compositor keeps the extra row hidden until Alt F9. The next standalone launch can restore the old preference after an interrupted desktop session. External adapters that discard the environment must pass the setting to their own launcher.

### Web links and browsing

MacnCheez Web is the default for HTTP and HTTPS inside the desktop. Open it from Applications or Spotlight. Set another installed handler in **System Settings → Desktop & Dock → Default web browser**. The Linux browser setting stays unchanged.

Type a URL or search term in the address bar. Text searches go to DuckDuckGo on submission. The browser has a single view, back, forward, stop, reload and a start page. It uses a private Mach-O build of the project's WKWebView code. A separate [WebKitGTK](https://webkitgtk.org/) process renders pages in a disposable Xvfb display. The renderer uses ephemeral website storage. Closing the app discards the session. Downloads, popups, file selection, authentication dialogs, script dialogs and permission requests are disabled. A blocked subframe leaves the main document visible. Renderer errors identify network, certificate and policy failures without printing the failed URL. The software renderer snapshots up to 1920 × 1200 at roughly eight frames per second.

The desktop registers a browser with Launch Services in Finder's profile. For ordinary single web URLs, the Intel desktop launcher connects guest Launch Services to the desktop's private socket. This includes `open https://example.org` in iTerm. The bridge preserves explicit application choices, non-web URLs and mixed requests. It uses a temporary re-export in the app profile and leaves the base runtime unchanged. Third-party browsers must handle URL arguments on launch and Launch Services events while running. Some direct API paths, custom adapters and ARM64 clients lack forwarding.

The renderer is private to MacnCheez Web. It does not supply Safari, Apple system WebKit or the dependencies checked by [Zephium 1.0.5](https://github.com/zephium-browser/Zephium/blob/v1.0.5/desktop/src/platform/macos.rs#L127-L168). See the [installer inventory](COMPONENTS.md) for what was compared.

### Clipboard

On hosts supporting the Wayland ext or wlr data-control protocol, use Super V, right-click **Paste**, or **Edit → Paste** in iTerm to paste Linux clipboard text. Apply the [iTerm paste overlay](../desktop/iterm/) to keep plain Paste distinct from the explicit **Paste With Escape** action. The helper offers text to the guest on demand. Guest applications can request it. Primary selections, images, files and entries marked as KDE password-manager secrets are excluded. Copying in the guest leaves the Linux clipboard unchanged. Launch with `MACNCHEEZ_CLIPBOARD=0 macncheez desktop` to disable the bridge.

## Controls

| Action | Shortcut |
| --- | --- |
| Spotlight | Alt Space |
| Filter applications, files or actions | Ctrl 1, Ctrl 2, Ctrl 3 |
| Mission Control | Ctrl Up |
| Show or hide the guest menu layer | Alt F9 |
| Center a window | Ctrl Alt C |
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
sudo pacman -S --needed base-devel clang llvm lld curl meson ninja wayland wayland-protocols wlroots0.20 libinput libevdev libxkbcommon libdrm libxcb xcb-util-wm pango cairo pixman json-c pcre2 python python-gobject python-cairo gtk3 gtk-layer-shell librsvg papirus-icon-theme dbus util-linux desktop-file-utils webkit2gtk-4.1 xorg-server-xvfb xorg-xauth grim wl-clipboard
cd tools/guest-overlays/desktop-session
./build-compositor
./build-catalog
python3 -m unittest -v
./check-browser
./check-web
./check-home
./install-launcher
```

The compositor build verifies the Sway 1.12 source archive, applies the desktop patch, and installs the private compositor, data-control helper and licenses under `desktop-bin`. The catalog build requires a matching universal runtime with cctools and installs the apps, appearance and Launch Services helpers under `desktop-catalog`. To fix OpenGL surfaces covered by a later backing layer, build the [Wayland backend overlay](../README.md#wayland-resize-subwindow-ordering-and-menu-placement). The launcher installer adds a per-user entry and `~/.local/bin/macncheez-desktop`. Settings live under `macncheez/desktop` in the XDG data directory.

## Verification and limits

`check-home` opens two guest profiles and checks shared Mac folders, LinuxHome, and switching one profile back to its standalone folders. `check-browser` uses temporary bundles and a private guest profile. It tests HTTP and HTTPS registration across restarts, invalid inputs and delivery through the guest's `open` command. `check-web` starts the actual browser on a private compositor and checks a loopback page's JavaScript title, painted colors and clean exit. Run `../desktop/check-wayland-order` to test OpenGL layering and `../desktop/check-dual-arch` after installing the optional ARM64 runtime.

For an interactive check, use a temporary home and a disposable outer Wayland display. Verify one outer window. Move and select shortcuts, restore a minimized window, check the fullscreen escape and relaunch to verify saved preferences. Open Finder and Web together, switch appearances and check both windows. Paste harmless quoted text through iTerm’s context menu. Check that the spaces and quotes are preserved. Save a document in the Mac Documents folder. Confirm it appears in Finder and is separate from Linux Documents. Check both foreground and caret colors while editing the Web address in each appearance. Open two different local web links in succession and verify the second page appears in the same browser. Play a move in Chess, then resize and toggle fullscreen. The board and pieces should stay visible.

Some apps keep a process after closing their last window. A cold launch of DeepSeek alongside another large app has failed to load its welcome page in testing. Close the failed instance and relaunch separately.

The desktop source uses the repository GPL license. The separate Sway patch targets MIT-licensed Sway. Runtime dependencies include wlroots (MIT), GTK and GTK Layer Shell (LGPL), PyGObject (LGPL), Pycairo (LGPL or MPL), Papirus icons (GPL), D-Bus (AFL or GPL), Xvfb (X.Org licenses) and WebKitGTK (LGPL and BSD-style licenses).
