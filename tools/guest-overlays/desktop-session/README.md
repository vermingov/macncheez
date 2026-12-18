# MacnCheez Desktop

Launch **MacnCheez Desktop** from the Linux application menu or run `macncheez desktop`. The usual app launchers still open independent windows. Close an app before moving its profile between desktop and native modes. Launching the desktop again on Hyprland focuses its existing window, even on a different workspace. The launcher checks the mapped window’s class and PID and confirms the focus change. A new desktop session can open one registered app by setting `MACNCHEEZ_START_APP` to its exact registry key, typically its absolute .app path. This is a one-time request and is removed from the guest environment.

For games that lock the pointer, Desktop requests a matching lock from the parent Wayland compositor. Relative motion goes to the guest once. Press **Ctrl+Alt+Escape** to release capture and exit guest fullscreen.

The desktop runs a private nested Wayland compositor and D-Bus session. The shell, App Store, search and System Settings are MacnCheez components built with GTK. Mac applications run as Mach-O executables through the compatibility layer. Apple’s operating system, store client, Apple ID and purchase services are outside the scope of this project.

## Use the desktop

- Applications opens the [Spotlight app browser](https://support.apple.com/guide/mac-help/open-apps-in-spotlight-mh35840/mac). Switch between grid and list, filter by category, or type part of a name. Left and Right move between grid tiles when the query is empty. Press Esc or click outside to dismiss. Drag a tile to the desktop to make a shortcut.
- Move across the Dock to magnify an item and its neighbors. The click targets stay in place. Opening an app gives a single bounce. Reduce Motion in Accessibility disables movement. A hand cursor identifies the three desktop window buttons. Apps drawing their own window frames control their own pointers.
- Open Applications from the Dock or press Alt Space to search applications, files and actions. Use the arrow keys to select a result and Enter to open it. File previews and file search are limited to supported local items.
- Drag on the wallpaper to select shortcuts together. Drag the selection to move it. Right-click for layout options. Removing a shortcut leaves its app installed. Drag Dock icons to reorder them and use their context menus to pin or remove apps. Downloads and Trash open as stacks.
- Drag a title bar to move a window. Drag a frame edge or corner to resize it. For windows with custom controls, use Alt with a left or right drag. **Window → Move & Resize** can [tile two windows](https://support.apple.com/guide/mac-help/mac-window-tiling-icons-keyboard-shortcuts-mchl9674d0b0/26/mac/26) horizontally or vertically. The focused window takes the first position and the next eligible recent window takes the second. Use **Return to Previous Size** for each window separately.
- Click the clock for notifications or open Control Center for quick changes. System Settings controls appearance, wallpaper, Desktop & Dock, the menu bar and accessibility. Appearance changes apply to the shell, window decorations, Finder and MacnCheez Web. Other Mac apps can have independent settings.
- Finder uses a separate guest profile. Its Applications folder includes stock apps and launcher bundles for installed apps with dedicated profiles. The launcher sends an ID to the desktop, which chooses the command from its application list. LinuxHome and shared folders use the permissions of your Linux account.
- The App Store offers three locally built Objective-C AppKit utilities. Get installs Calculator, Stopwatch or Converter in the MacnCheez Applications folder. Open starts it through the runtime.
- Use **File → Install from Disk Image…** or **App Store → Install .dmg…** for a trusted image containing a single top-level app. The installer uses a private, temporary guest mount, copies the app and closes the mount. It never launches the app. For other layouts, open the disk image in Finder, drag an app to Applications and eject the volume. Package installers are separate.
- Use **Install .app** to select a trusted, unpacked Mac bundle. The installer checks metadata and executable headers, rejects special files and escaping symlinks, and refuses existing destinations. It does not authenticate publishers. Only run trusted apps. They have access to your files.
- Intel and universal apps use the x86-64 runtime when an Intel slice exists. Apple Silicon programs require the [separate ARM64 runtime](../desktop/arm64-runtime/) and [experimental translator](../desktop/arm64/). The translated AppKit and WebKit tests cover visible windows, scripted content, typing and context clicks. See the [framework build](../desktop/arm64-runtime/#experimental-frameworks) for coverage.
- On first launch, MacnCheez copies an Apple Silicon app installed directly in its Applications folder into that app’s guest `/Applications` and registers it with Launch Services. A different existing guest copy blocks launch and both copies are preserved. Apps opened from other folders still run in place. If startup finishes without a window, clicking the running app in the Dock after the first minute sends a reopen request.
- The optional Roblox and DeepSeek adapters require separate local installations and launch scripts. No third-party apps or profiles are bundled here.

### Desktop networking

In **System Settings → Network**, select HTTP CONNECT or SOCKS5, enter a host
and port (for example `127.0.0.1:1080`), then save. Quit and reopen Desktop.
The page shows the current session separately from the next launch. Select
**Off** and repeat to return to the normal host network.

Run `tools/guest-overlays/desktop-session/install-proxy` once from the source
tree on x86-64 Linux. It installs the pinned [tun2proxy v0.8.10 release](https://github.com/tun2proxy/tun2proxy/releases/tag/v0.8.10)
in the local runtime's desktop-bin directory. Requires curl, unzip, sha256sum,
iproute2, util-linux, /dev/net/tun and unprivileged user namespaces. No root
installation or changes to host routes are needed.

The session launcher wraps the private bus, compositor, shell and their child
apps in a new network namespace. The host resolves the proxy endpoint. Virtual
DNS handles destination names. The proxy address is saved without credentials
in `$XDG_DATA_HOME/macncheez/desktop/proxy` (default data root
`~/.local/share`). Only unauthenticated endpoints are supported. HTTP CONNECT
is TCP-only. UDP applications need a SOCKS5 server supporting UDP ASSOCIATE.
A stopped proxy interrupts connectivity. If namespace startup fails, the
launcher exits. To recover from a broken configuration from the Linux shell,
run `python3 -I tools/guest-overlays/desktop-session/desktop_proxy.py --disable`
from this checkout.

This setting covers applications launched in Desktop, including ones that
ignore proxy environment variables. Standalone launches, requests separately
made by host services and existing Linux programs are outside the session.
Loopback is private to the session. This is a routing option for trusted apps,
not a security sandbox. It does not grant service access or entitlements.

### Clearing app data

In **System Settings → Applications**, select an application, click **Clear
App Data** and review the confirmation. Quit all copies first. Clearing is
permanent and can remove local-only databases, unsynced work, saved logins,
preferences, cookies, logs, caches and WebKit storage. It applies to the app's
dedicated guest Library, also used by standalone launches of that profile.
The launcher lock prevents concurrent startup during the operation. The app
bundle, shared Home folders, LinuxHome, shell dotfiles and data saved outside
the selected Library folders remain in place. Shell utilities without a
dedicated application profile are excluded.

Run `MACNCHEEZ_ROOT=/path/to/runtime-root python3 -m unittest test_desktop_proxy test_app_data test_preferences`
from this directory. The network tests use local proxy fixtures and synthetic
hostnames. Data tests use temporary profiles only.

### Home folders and menus

Inside the desktop, the standard Mac Desktop, Documents, Downloads, Movies, Music, Pictures and Public folders share one private set of directories in `$XDG_DATA_HOME/macncheez/desktop/Home`. The usual Linux location is `~/.local/share/macncheez/desktop/Home`. Finder, iTerm, Spotlight and the Downloads stack use these folders. The guest home in iTerm is still `/Users/<login>`. Use its **LinuxHome** shortcut to reach your Linux files. This is folder separation. MacnCheez apps retain your Linux file permissions.

Each app keeps its existing profile, including Library and files at the root of its home. Each new desktop session generates its own `user-dirs.dirs` for the guest runtime. Existing Linux documents remain where they are. Native launches use the host folder settings. New app installs use `$XDG_DATA_HOME/macncheez/Applications`. Bundles previously installed in the host's `~/Applications` remain discoverable.

The desktop passes `MACNCHEEZ_SESSION_MENU=screen` to its app launchers. The launcher temporarily selects AppKit's screen menu while it holds the profile lock. The compositor keeps the extra row hidden until Alt F9. The next standalone launch can restore the old preference after an interrupted desktop session. External adapters that discard the environment must pass the setting to their own launcher.

### Xcode 5.1.1 developer tools

From a Linux terminal, keep the original image at `~/Downloads/xcode_5.1.1.dmg` or set `MACNCHEEZ_XCODE_DMG` to a trusted local copy. The compiler, run and shell commands mount the image in a temporary guest profile. Project files stay in the current working directory. Use relative paths for project files. Each command closes its guest on exit. Use `shell` for repeated builds on one mount.

```sh
macncheez xcode clang hello.c -o hello
macncheez xcode run ./hello
macncheez xcode clang++ hello.cpp -o hello-cpp
macncheez xcode clang demo.m -framework Foundation -o demo
macncheez xcode shell
```

These commands run the supplied Apple LLVM tools with the OS X 10.9 SDK. The image is required and remains unchanged. The ordinary bundle installer rejects an absolute system-library symlink in the simulator SDK. The IDE still fails at AppKit text layout binding. Project builds, signing, simulators and debugging remain unverified.

For the experimental project tools, build `desktop/legacy-runtime/build` from the guest overlays directory and supply an extracted, trusted Xcode 5.1.1 bundle at `$MACNCHEEZ_ROOT/xcode-5.1.1/Xcode.app` or set `MACNCHEEZ_XCODE_APP` to the bundle. This separate path avoids unstable file identity on a temporary mount. The build checks observation, memory allocation, serial and widened queues and text conversion using synthetic inputs. It requires the configured libdispatch build tree and generated MIG tool used for the other overlays.

`macncheez xcode xcodebuild` uses a locked persistent guest under `xcode-5.1.1/profile`. The process now reaches the license check. The optional `macncheez xcode license` command displays the supplied developer agreement interactively in a terminal. The decision stays with the user. The launcher runs the license tool with guest privileges in the rootless namespace. Run the launcher as your normal Linux user.

For Intel framework development, `desktop/build-framework-extensions` builds and tests a separate clone. It exercises URL session task progress, text transforms, layout, popover and framework constants without modifying the running desktop.

Run `desktop/check-xcode-tools` with that local image to test compilation, linking, execution and error handling. Run `desktop-session/check-nested-pointer` with the build headers and `VIRTUAL_POINTER_XML` used for the other Wayland tests. It checks a full screen of relative travel on each of two drags, emergency release and immediate hover inside a second headless Wayland session.

### Applications installed from Finder or iTerm

Applications and Spotlight discover self-contained Mac bundles in each guest’s `~/Applications`, `/Applications` and their immediate `Utilities` subfolders. The desktop checks for changes in the background while either app is open and again when both exit. Newly discovered apps can be dragged from Applications to the desktop. Discovery reads bundle metadata and executable headers. It never runs an installer or starts an app. Select an app to launch it with its own profile. Files, daemons and frameworks installed elsewhere in iTerm’s profile do not follow the app into that profile.

Existing registered apps take precedence over a new bundle with the same name. The user Applications folder takes precedence over the guest system folder. Hidden bundles, launcher links, background-only packages and redirected directories or executables are skipped. The optional `excluded-installs.json` in the desktop settings directory is a JSON array of bundle filenames to omit. Discovery stops for that profile if the list is malformed. These checks do not verify publishers or make untrusted software safe.

### Window accessibility in a nested session

The desktop can pass a private accessibility connection to an explicitly selected Intel helper opened by a Mac app through NSWorkspace. The desktop owner can set `workspace_child` to a relative path such as `Contents/Resources/Assistant.app` in that app’s entry in `$XDG_DATA_HOME/macncheez/desktop/launch-options.json`. This file maps absolute installed bundle paths to option dictionaries. An independent `software_rendering` boolean appends `--disable-gpu` for programs that support that argument. Neither option is enabled by default.

The helper verifies the connecting process and the nested compositor. A permission request opens an app picker inside the session. **Share app** exposes one selected app's window titles, geometry and focus through [AXUIElement](https://developer.apple.com/documentation/applicationservices/axuielement). **AXRaise** brings a selected window forward. Sharing ends when you choose **Stop sharing**, close the selected app, lock the session or disconnect. A new helper process has to ask again. The bridge requires an unlocked local logind session and a directly launched private compositor. It does not expose host windows, screen pixels, individual controls, keyboard or pointer input. This is a compatibility layer for a subset of macOS APIs. It does not change the reported system version or any service eligibility.

### Web links and browsing

MacnCheez Web is the default for HTTP and HTTPS inside the desktop. Open it from Applications or Spotlight. Set another installed handler in **System Settings → Desktop & Dock → Default web browser**. The Linux browser setting stays unchanged.

Type a URL or search term in the address bar. Text searches go to DuckDuckGo on submission. The browser has a single view, back, forward, stop, reload and a start page. It uses a private Mach-O build of the project's WKWebView code. A separate [WebKitGTK](https://webkitgtk.org/) process renders pages in a disposable Xvfb display. The renderer uses ephemeral website storage. Closing the app discards the session. Automatic popups, file selection, authentication dialogs, script dialogs and permission requests are disabled. A blocked subframe leaves the main document visible. Renderer errors identify network, certificate and policy failures without printing the failed URL. The software renderer transfers changed frames up to 1920 × 1200 through a private pixel buffer. It targets 60 updates per second during motion and polls less often when idle. Older clients can still request PNG frames.

Use Ctrl or Command with A, C, X and V to select all, copy, cut and paste text in the address bar and pages. Page clipboard transfers support up to 2 MiB of UTF-8 text. Only explicit paste actions forward text to the renderer. Copy and cut update the guest clipboard. Download links and attachments save to **Finder → Downloads** in the MacnCheez home. The window title shows the result. Existing files are preserved with numbered names such as `report (1).pdf`. The browser never opens a saved file automatically. Keep the window open until the transfer finishes. Closing it cancels incomplete transfers.

The desktop registers a browser with Launch Services in Finder's profile. For ordinary single web URLs, the Intel desktop launcher connects guest Launch Services to the desktop's private socket. This includes `open https://example.org` in iTerm. The bridge preserves non-web URLs and mixed requests. It uses a temporary re-export in the app profile and leaves the base runtime unchanged. Third-party browsers must handle URL arguments on launch and Launch Services events while running. The overlay exposes the selected browser to other Intel profiles through Launch Services queries by HTTP(S) URL, scheme and bundle identifier. A URL sent explicitly to that browser uses the same desktop route. Other explicit destinations remain with Launch Services. A browser in a separate guest profile has no local running-application object to return. Custom adapters and ARM64 clients can lack forwarding.

The renderer is private to MacnCheez Web. It does not supply Safari, Apple system WebKit or the dependencies checked by [Zephium 1.0.5](https://github.com/zephium-browser/Zephium/blob/v1.0.5/desktop/src/platform/macos.rs#L127-L168). See the [installer inventory](COMPONENTS.md) for what was compared.

### Keyboard and windows

Click a running app’s Dock icon to focus its window or restore a minimized one. If its last window has closed, Desktop asks the running Mac app to reopen through Launch Services. The `reopen` helper from `build-catalog` only delivers to an existing instance. If Launch Services cannot find it, Desktop reports the failed request and leaves the existing process alone. The app decides what window to create. The Wayland overlay allows that window to appear while handling the reopen event. To end a running guest session, use its Dock context menu and confirm Quit.

The nested compositor copies the main Hyprland keyboard layout at startup. When xkbcli is available, unsupported keymaps fall back to the compositor default. For Danish keyboards use AltGr+2 for @. Apply the [Wayland keyboard patch](../desktop/wayland-altgr.patch) to the Cocotron CoreGraphics backend and rebuild as described in the [overlay guide](../README.md).

Tap either Super key while MacnCheez Desktop is focused and fullscreen on Hyprland to toggle Applications. Super combinations leave the grid alone. In windowed mode the host keeps its launcher shortcut. The dock icon is available in both modes.

Use **Window → Restore Window Controls** to bring back a centered, draggable title bar. To request a frame at launch, set `desktop_frame` to true for the registry key in `launch-options.json`. Use the absolute bundle path for installed apps and the adapter key for dedicated launchers. This also handles a late request for client-side decoration. The user can still enter fullscreen afterward.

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

### Fullscreen on Hyprland

On Hyprland 0.57 with Lua, load `hyprland-fullscreen.lua` from your host configuration using `dofile` with its absolute path. It defines a [shortcut submap](https://github.com/hyprwm/hyprland-wiki/blob/main/content/configuring/core/binds/submaps.md) only for the focused, fullscreen MacnCheez Desktop window. Mac apps receive Super as Command. Super Space opens Spotlight, Super Tab switches windows and Super M minimizes. **Super F** leaves the outer fullscreen and **Ctrl Alt Escape** is the fallback. Other Linux shortcuts, including the usual Super L screen lock, resume on exit or focus loss. The module leaves other submaps alone. Run `lua test_fullscreen.lua` to check transitions without a live compositor.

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
./check-installed-app
./install-launcher
```

The compositor build verifies the Sway 1.12 source archive, applies the window and scroll patches, and installs the private compositor, data-control helper and licenses under `desktop-bin`. The catalog build requires a matching universal runtime with cctools and installs the apps, appearance and Launch Services helpers under `desktop-catalog`. To fix OpenGL surfaces covered by a later backing layer, build the [Wayland backend overlay](../README.md#wayland-resize-subwindow-ordering-and-menu-placement). The launcher installer adds a per-user entry and `~/.local/bin/macncheez-desktop`. Settings live under `macncheez/desktop` in the XDG data directory.

## Verification and limits

### Finder and iTerm responsiveness

Build the guest Finder target from `src/Finder` in this fork. A stock runtime archive can still contain the old executable. Finder watches the current folder and expanded list rows using dispatch vnode sources. Closed subtrees are read on demand. Switching to list view populates the outline and its metadata. External edits to the contents of existing files can require a refresh if the directory itself receives no event.

For a repeatable check, use a disposable profile with two visible folders and a hidden cache containing thousands of directories. Open the parent in icon view. Count the Finder process's inotify watches in Linux `/proc/<pid>/fdinfo` before and after increasing the hidden tree size. The count should stay flat. Create, rename and delete a visible entry, then repeat inside an expanded list row. Run `tests/src/finder_window.m` for the live update and navigation checks. Run the mode-000 case in `tests/src/finder_directory.m` in an unprivileged guest. The rootless user namespace on the test host allowed reads of its own mode-000 fixture.

The `../desktop/iterm/build-iterm` helper applies the patches to temporary copies of the pinned iTerm sources. It checks paste behavior and the fixed-width drawing path. For a throughput comparison, print the same 10,000 rows of 70 ASCII characters between two file creation markers on each build. Compare marker timestamps, visible cells and the return of the prompt. Non-ASCII text, wide cells, underlining, blinking and custom spacing retain individual cell drawing.

`check-home` opens two guest profiles and checks shared Mac folders, LinuxHome, and switching one profile back to its standalone folders. `check-browser` uses temporary bundles and a private guest profile. It tests HTTP and HTTPS registration across restarts, invalid inputs and delivery through the guest's `open` command. `check-web` starts the actual browser on a private compositor and checks a loopback page's JavaScript title, painted colors and clean exit. With Cocotron’s test sources checked out, `check-web --input` also builds its private Wayland key fixture with wayland-scanner, a C compiler, libwayland-client and libxkbcommon. It tests selection, copy and paste across two disposable compositors with the clipboard helper, then verifies a downloaded file in the disposable Mac home. Add `--motion` to count distinct colors in a moving strip over three seconds. Run `../desktop/check-wayland-order` to test OpenGL layering and `../desktop/check-dual-arch` after installing the optional ARM64 runtime.

`check-installed-app` uses an offline guest shell to copy two catalog apps into separate application folders, then checks that each discovered command opens a visible AppKit window on a private display. `check-window-edges` and `check-scroll` require a C compiler, Wayland development files, `wayland-scanner` and [wlr-virtual-pointer-unstable-v1.xml](https://gitlab.freedesktop.org/wlroots/wlr-protocols/-/blob/master/unstable/wlr-virtual-pointer-unstable-v1.xml). Set `VIRTUAL_POINTER_XML` to its absolute path if wlr-protocols is outside `/usr/share`. The tests use synthetic input on private headless outputs. They check movement, eight resize directions, output shrink and the [single axis source per pointer frame](https://wayland.app/protocols/wayland#wl_pointer:event:axis_source) rule with wlroots 0.20.2.

Run `../desktop/check-nested-ax` with Bubblewrap, Clang, LLD, PyGObject, GTK 3, AT-SPI and the guest build directory's `darling` and `stop` launchers. It builds an Intel Mach-O test client, uses the consent controls on a disposable Wayland display and verifies window scope, focus changes and revocation. No account is needed.

For an interactive check, use a temporary home and a disposable outer Wayland display. Verify one outer window. Move and select shortcuts, restore a minimized window, check the fullscreen escape and relaunch to verify saved preferences. Open Finder and Web together, switch appearances and check both windows. Paste harmless quoted text through iTerm’s context menu. Check that the spaces and quotes are preserved. Save a document in the Mac Documents folder. Confirm it appears in Finder and is separate from Linux Documents. Check both foreground and caret colors while editing the Web address in each appearance. Open two different local web links in succession and verify the second page appears in the same browser. Play a move in Chess, then resize and toggle fullscreen. The board and pieces should stay visible.

Some apps keep a process after closing their last window. A cold launch of DeepSeek alongside another large app has failed to load its welcome page in testing. Close the failed instance and relaunch separately.

The desktop source uses the repository GPL license. The separate Sway patch targets MIT-licensed Sway. Runtime dependencies include wlroots (MIT), GTK and GTK Layer Shell (LGPL), PyGObject (LGPL), Pycairo (LGPL or MPL), Papirus icons (GPL), D-Bus (AFL or GPL), Xvfb (X.Org licenses) and WebKitGTK (LGPL and BSD-style licenses).
