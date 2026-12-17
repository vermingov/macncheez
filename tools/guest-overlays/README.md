# macncheez x86-64 guest framework builds

This branch builds selected frameworks against a private Darling installation at revision fdb097292dcbbd89ac3bfc3816b2846006d3a406. The AVFAudio sink and CoreMedia byte replacement also participate in the corresponding CMake targets. The small build uses the same sources with public ABI declarations in place of a full SDK. It requires a disposable, unprivileged x86-64 runtime. Do not point it at a system installation.

For source builds, see [kernel and Metal fixes](runtime-fixes/README.md) for the optional event queue and shader translator patches.

## Wayland keyboard layout

Apply `desktop/wayland-altgr.patch` from the Cocotron checkout with `patch -p1` and rebuild `Wayland_cgbackend`. XKB already translates a level-three selection to its text. Advertising Fn as well made some apps consume a printable character as a function key. Keep the physical right Option identity without adding an Fn shortcut to the resulting text.

Test on a disposable desktop with the Danish layout. In iTerm dismiss the first-run panel, type AltGr+2, then AltGr with 7, 8, 9 and 0. Expect `@{[]}`. Verify plain 2, the Danish letters and function keys separately. The application-specific terminal colors and paste tests are described in [iTerm](desktop/iterm/README.md).

## Wayland pointer release

CoreGraphics commits a cursor position hint when releasing an active relative pointer lock. A request to restore that same position before the next motion used to take another short lock on compositors without pointer-warp and start the local motion suppression interval. The patch coalesces the duplicate at Wayland coordinate precision. A different target still goes through the normal warp path.

When an active lock ends on the focused surface, the backend also resends the selected cursor. A compositor may have hidden it while the enter serial and the application's cursor selection remained unchanged. This refresh respects the current hide count.

Apply this patch from the source root before building the CoreGraphics Wayland backend. The AppKit resize build is separate.

```sh
patchfile="$PWD/tools/guest-overlays/desktop/wayland-unlock.patch"
git -C src/external/cocotron apply --check "$patchfile" &&
    git -C src/external/cocotron apply "$patchfile"
```

Rebuild and install the `Wayland_cgbackend` target in the test runtime. To revert, use `git -C src/external/cocotron apply --reverse "$patchfile"` and rebuild. The protocol is documented in [Wayland pointer constraints](https://wayland.app/protocols/pointer-constraints-unstable-v1).

Compile `desktop/test-wayland-unlock.m` as a guest Objective-C executable with AppKit, Foundation, CoreGraphics and CoreFoundation. Use a disposable single-display Wayland guest with relative motion and pointer constraints. Keep the default 250 ms local suppression interval. Run once for each environment below. Start each run with the three test variables unset. Each run has a 15 second window.

1. Place the pointer near the middle of the window. Hold the right button, move twice, then release.
2. Move horizontally at about 40, 120 and 425 ms after release. Repeat the drag and moves once, then left-click to finish. For repeatability use a virtual pointer in a private headless compositor.
3. Check for exit status zero, two releases, one click and no API errors. Each bit in `earlyMask` records motion within 210 ms of the corresponding release.

| Guest environment | Expected earlyMask | Behavior |
| --- | --- | --- |
| All variables unset | 3 | Normal release |
| `RESTORE=1` | 3 | Restore the committed position |
| `RESTORE=1 OFFSET=1` | 0 | A new warp ten points to the right retains suppression |
| `KEEP_CURSOR=1` | 3 | Leave the selected cursor visible during the drag |

For the last row only, run the disposable test executable with `WAYLAND_DEBUG=client` and capture stderr to a private trace. Use `awk -f tools/guest-overlays/desktop/check-wayland-unlock.awk trace` to check that each unlock is followed by a new cursor request before the next physical movement. Keep focus on the same surface throughout. Avoid enabling protocol tracing on a personal desktop or application.

## Visible cursor during relative motion

Apply `desktop/wayland-locked-warp.patch` after the unlock patch above and rebuild the same target. To roll back, reverse this patch first.

```sh
warp="$PWD/tools/guest-overlays/desktop/wayland-locked-warp.patch"
git -C src/external/cocotron apply --check "$warp" &&
    git -C src/external/cocotron apply "$warp"
```

During a relative lock the compositor keeps its pointer at the lock anchor. A warp changes the guest position without producing motion. The backend displays the selected image or theme cursor at the requested position by adjusting the [cursor surface hotspot](https://wayland.app/protocols/wayland#wl_pointer:request:set_cursor) in surface coordinates. Normal shape selection resumes at unlock. A hidden cursor stays hidden.

Run the two-drag test above again with `KEEP_CURSOR=1 LOCK_WARP=1`. The test moves the visible cursor 64 points right and 32 up from each anchor. Check the image stays at that offset during both drags, the relative events continue, both unlocks restore the cursor and the early motion mask is 3. With the default pointer, the locked surface hotspot should be the ordinary hotspot minus 64 in X and plus 32 in Y. Check the disposable trace with the same AWK script.

## Metal frame sharing

On compatible GPUs, test `src/external/cocotron/tests/quartzcore-metal-zero-copy.sh` before opting in. Check color, resize, synchronization and the performance comparison on the same renderer. In a stopped guest set the boolean `CAMetalLayerZeroCopy` in the `org.darlinghq.QuartzCore` preferences domain to true for that profile. Restart the guest application. QuartzCore can fall back to CPU copies if DMA-BUF import or synchronization fails. Remove the preference and restart to restore the default. The synthetic presentation rate measures compositor throughput only.

## Continuous mouse motion on Wayland

[NSWindow.acceptsMouseMovedEvents](https://developer.apple.com/documentation/appkit/nswindow/acceptsmousemovedevents) defaults to false. An application can receive clicks and drags while its views see no movement with the buttons up. For a profile that needs continuous movement, set the boolean `MacncheezContinuousMouseMotion` in the guest's `org.darlinghq.AppKit` preferences domain and restart the application. Remove the key and restart to restore normal defaults.

The Wayland window requests ordinary AppKit mouse movement on each activation when the preference is true. This covers tracking areas and the content view. A later call to disable movement takes effect until the next activation. All windows in the profile use the same setting.

To test, run the pointer release fixture above with `AUTO_MOTION=1 KEEP_CURSOR=1`. This skips the test's explicit subscription. Move the pointer horizontally twice before the first press, then perform the two drags. With the preference on, expect hover events before the first press, `accepts=1`, `earlyMask=3` and exit status zero. With the preference off and an otherwise default window, the same test should report `hover=0 accepts=0`, drags and clicks, zero free moves and a failing exit status.

## Keep Linux shortcuts in fullscreen

Native Wayland windows leave desktop shortcuts with the compositor. Fullscreen changes the toplevel state as usual, including while a relative pointer lock is active. The AppKit backend no longer requests a keyboard shortcut inhibitor when a window enters fullscreen. This keeps desktop window controls and workspace switching available independently of guest event handling. The separately hosted nested desktop keeps its own input handling. For a build dedicated to a nested compositor, defining `MACNCHEEZ_NESTED_SHORTCUTS` when compiling the full patched WaylandWindow.m retains the upstream shortcut policy.

Build `desktop/test-wayland-fullscreen.m` as a guest Objective-C executable with AppKit and Foundation. Run it under a disposable headless compositor offering the [keyboard shortcuts inhibit protocol](https://wayland.app/protocols/keyboard-shortcuts-inhibit-unstable-v1) with `WAYLAND_DEBUG=client` for the fixture only. Save stderr and run `awk -f tools/guest-overlays/desktop/check-wayland-fullscreen.awk trace`. Expect two complete enter and leave cycles and zero inhibition requests. The upstream protocol test expects shortcut inhibition for nested builds. Use this check for the direct desktop policy.

## Transparent layer surfaces

QuartzCore’s compositor needs to blend its layers with the window underneath. [Apple’s OpenGL context guide](https://developer.apple.com/library/archive/documentation/GraphicsImaging/Conceptual/OpenGL-MacProgGuide/opengl_contexts/opengl_contexts.html) describes how surface opacity controls this separately from alpha storage. The overlay requests blending for the context created by Cocotron’s `CALayerContext` before it acquires a drawable. Client-created CGL contexts keep their opaque default.

From the directory containing the private December 15 runtime, set `DARLING_SRC` and `DARLING_BUILD` to the matching configured source and build directories. Run `darling-src/tools/guest-overlays/build.sh --layer-transparency`. This stage-only command needs Clang, LLD, llvm-lipo, GNU patch, the initialized Cocotron checkout and the guest’s install_name_tool. It uses a temporary prefix and prints a fresh directory under `build/`. It leaves running prefixes, the runtime and the submodule untouched. The generated QuartzCore replaces only the x86-64 slice. For a full source build the corresponding change is `desktop/layer-transparency.patch` relative to the Cocotron tree.

To test in a stopped, disposable runtime copy, preserve the original QuartzCore, then place the staged `QCBase` and `QuartzCore` together in `System/Library/Frameworks/QuartzCore.framework/Versions/A` under the guest root. Run the staged `test-layer-transparency` in a fresh prefix on a private GPU-backed Wayland compositor with scale 1. It checks all three window controls after the window switches to layer-backed content, and creates a separate client context to check its default. Both checks should report 1 and the program should exit with status zero.

During the two seconds after the ready line, use Cocotron’s `tests/quartzcore-metal-layer-plane-grab.py` on that compositor with arguments `LayerTransparency left 7 3 middle 27 3 right 47 3`. All three corners should be white. This requires Python 3, swaymsg and grim. On CachyOS with AMD Mesa, the original framework returned black corners on the GPU while software rendering already displayed white. Xvfb displayed the parent’s red backdrop in place of the underlying white sibling both before and after this change. The nested desktop uses Wayland.

## Wayland resize, subwindow ordering and menu placement

The optional Wayland change keeps the first paint and changes to window decorations synchronous. On subsequent resizes the window still receives its size and expose notifications immediately. The backend queues the invalidated views for AppKit's next display pass, allowing an incoming layer update to share the redraw.

For the private December 15 x86-64 runtime, initialize `src/external/cocotron` in the checkout and install GNU patch. With the guest stopped, run `darling-src/tools/guest-overlays/build.sh --wayland-resize` from the directory described below. This builds only the Wayland overlay. It checks the original backend and configure, activation, shortcut and menu handlers against the tested revisions, uses the backend's exported ivar offsets, and preserves the other architectures. To revert, stop the guest and restore `build/Wayland.original` as `Wayland` in the private AppKit Wayland backend's `Contents/MacOS` directory.

For a source build, apply `desktop/wayland-resize.patch`, `desktop/wayland-motion.patch`, `desktop/wayland-shortcuts.patch`, `desktop/wayland-menu.patch` and `desktop/wayland-order.patch` to the Cocotron submodule before compiling AppKit instead. The standalone build applies all five patches to temporary copies. It leaves the submodule checkout clean.

The Wayland backend orders its registered subwindows using the back-to-front list supplied by Cocotron’s NSWindow. A backing layer created after an OpenGL view can otherwise cover the foreground view on the next [Wayland parent commit](https://wayland.freedesktop.org/docs/html/apa.html#protocol-spec-wl_subsurface). The same ordering survives subsequent redraws. Children outside the supplied list keep their slots.

Run `tools/guest-overlays/desktop/check-wayland-order` from the source checkout after building. The check compiles Cocotron’s `tests/appkit-opengl-above-layer-view.m` for the guest and samples its center twice on a fresh headless display. The foreground must stay red when the backing layer appears. It needs Bash, Clang, LLD, Python 3, D-Bus, grim and Sway. It uses the [desktop build paths](desktop-session/README.md) for `MACNCHEEZ_ROOT`, `DARLING_SRC` and `DARLING_BUILD`. Set `SWAY` to an absolute executable path if Sway is outside `$MACNCHEEZ_ROOT/desktop-bin`. The test uses a temporary guest prefix, home and Wayland socket. For an interactive check, open Chess, play a move against the engine, resize and toggle fullscreen. The pieces should remain visible throughout.

The Wayland overlay also honors an explicit `DarlingMenuBarStyle` of `window` without creating a desktop panel when there is no eligible window. Set that string in the guest preferences domain `org.darlinghq.AppKit` before launch. A full-size content view or borderless window has no room for a strip, so menu-only commands may be unavailable in this mode. The default `auto` and explicit `screen` behavior are unchanged. Test focus changes on a compositor with layer shell and verify its available work area stays constant in window mode.

To check the result, drag a resizable layer-backed window horizontally and diagonally, reverse direction, then stop. Verify that controls and content follow the new size and repaint completely when the drag ends. Repeat with a single maximize and restore. With a disposable Wayland display, compare the number of distinct viewport dimensions committed during the same sequence of compositor size requests. Repeated commits of one size count once until it changes.

## Build

On CachyOS (rolling x86-64), use Bash, Clang, LLD, LLVM, GNU coreutils and [the Swift 6.3.3 Linux toolchain](https://download.swift.org/swift-6.3.3-release/debian12/swift-6.3.3-RELEASE/swift-6.3.3-RELEASE-debian12.tar.gz). Extract the Debian 12 x86-64 Swift distribution with its top directory removed under `build/swift633`. Initialize Darling’s pinned Foundation and Swift submodules with `git -C darling-src submodule update --init src/external/foundation src/external/swift src/external/swift-foundation`. The build expects `build/swift633/usr/bin/swift-frontend`. Keep toolchain files outside Git. The compiler builds macOS 26 objects against the Swift interfaces in the submodule. The guest supplies the runtime, including ICU for internationalized hostnames.

From the directory containing `runtime/opt/darling`, `build`, a private `./darling` launcher and an idempotent `./stop`, invoke `darling-src/tools/guest-overlays/build.sh`. The launcher must run the same prefix for guest execution and shutdown. Keep the saved originals in `build/*.original` paired with their nightly. The script reexports those guest libraries and installs only in this prefix. A new nightly needs a clean prefix and cache.

Run the binaries `build/test-{intents,url,pipe,archive,application,sink,sample,log}` with the private launcher's exec command. The additional `build/test-signing` takes three arguments in guest paths and strings, in order.

1. Path to an unmodified signed application bundle.
2. Expected signing identifier of the bundle.
3. Path to the unsigned test-sample executable.

The session test takes the HTTP URL of a loopback server returning the ten bytes `async-test`. It also exercises an unsupported scheme locally. The test only checks transfer and error reporting. Cancellation and per-task delegate behavior still need separate tests.

The signed test uses a Developer ID application and checks identifier equality, hash matching, validation categories, rejection of a different identifier and team, and refusal of unsupported or duplicated constraints. The unsigned test requires signature validation to fail. The tests never read user logs or start a microphone.

## Scope and provenance

The implementations follow public [Core Media](https://developer.apple.com/documentation/coremedia), [AVFAudio](https://developer.apple.com/documentation/avfaudio/avaudiosinknode), [Foundation](https://developer.apple.com/documentation/foundation/urlcomponents), [OSLog](https://developer.apple.com/documentation/oslog/oslogstore), [Intents](https://developer.apple.com/documentation/intents/ininteraction), [Security](https://developer.apple.com/documentation/security) and [code requirement](https://developer.apple.com/documentation/lightweightcoderequirements) API contracts. ABI checks use [Swift calling conventions](https://github.com/swiftlang/swift/blob/main/docs/ABI/CallingConvention.rst), compiler output for independent examples and guest exports. A third-party desktop application's dynamic imports and loader diagnostics identified missing public APIs. No application code or bundled framework is included.

Support is partial. Signing and team constraints use Darling Security for signature verification and identity fields. Only the selected 20-byte CodeDirectory digest and the documented Mac development and Developer ID signing policies are supported for these checks. See the task launch section below for limits on enforcement. The sink delivers borrowed buffers but lacks a capture graph. Siri service operations return an unsupported error. The log adapter materializes a filtered snapshot. Media slices share storage and preserve source indices. The reference tests cover equal-length byte replacement, short destinations, nested slices, invalid ranges, identity, lifetime and time conversion. Other frameworks and a full multi-architecture CMake build remain untested.

Predicate compilation uses the declarations of the pinned swift-foundation submodule as non-primary inputs. Its existing metadata and string comparison implementations are resolved from the nightly Foundation runtime. The guest tests exercise value expressions, ordering, case-insensitive comparison and both positive and negative containment.

The audio application test exercises a mute handler that accepts and then rejects a state change. It also checks denial in a command-line process with no microphone usage description. Permission decisions are process-local. Only an explicit alternate-button response can signal consent. The interactive alert, audio hardware, caller-side muting, Bluetooth gestures, persistent consent and mute notifications have not been verified. This is not a Linux device access control mechanism.

The file-path, archive and data transfer sources use type information from the Swift submodule's Foundation overlay. No copies of upstream Swift source files are built into the patch. The keyed-archive test uses only an in-memory archive created in the test. The tests do not need an account or credentials.

## Media writer

The AVFoundation CMake target and the standalone build share packet, video input and file creation methods. The standalone build uses exported Objective-C ivar offsets from the pinned Darling nightly and generates the metadata offset from matching FFmpeg 8 headers. On the CachyOS x86-64 test machine, supply those headers under `build/ffmpeg8/include` and provide FFmpeg 8 shared libraries to the private loader. The host command-line tools `ffmpeg` and `ffprobe` may be newer. The test machine uses version 9 of those tools.

The [sparse track mode](https://developer.apple.com/documentation/avfoundation/avassetwriterinput/mediadatalocation-swift.struct/sparselyinterleavedwithmainmediadata) lets regular inputs progress between sparse packets. The implementation uses [libavformat interleaved writes](https://ffmpeg.org/doxygen/8.0/group__lavf__encoding.html) and drains the queue when all regular tracks have submitted a packet. The writer still waits for the initial format of each live track. The pre-main-media layout is unsupported. Sparse and ordinary location strings are opaque. The two supported common text identifiers use Darling's common key space. Other metadata layouts and raw Apple string identities are unverified.

Pass guest paths for `build/mux-tone.aac` and a nonexistent MP4 to `build/test-writer`. The output must grow before the sparse track resumes. Inspect both 48 kHz AAC streams for 320 and 2 packets, decode them, and check the title and UTF-8 description tags. With the original writer, the growth test failed when the quiet track stopped delivering packets.

Pass two nonexistent MP4 paths to `build/test-video`. The [expected source frame rate](https://developer.apple.com/documentation/avfoundation/avvideoexpectedsourceframeratekey) affects encoder rate control. The test supplies a hint of 30 and then a zero hint, verifies fallback to observed frame spacing, and writes 12 generated BGRA frames in each case. Both outputs must decode as 64 by 64 H.264 at the original 24 fps.

## AppKit insertion indicator

The standalone AppKit overlay draws an [NSTextInsertionIndicator](https://developer.apple.com/documentation/appkit/nstextinsertionindicator) as a centered caret. The display modes and options use the [public binding values](https://docs.rs/objc2-app-kit/latest/src/objc2_app_kit/generated/NSTextInsertionIndicator.rs.html). It restarts its blink interval when moving and invalidates the timer on window removal. When the runtime lacks a system insertion color the fallback is the text color. Dictation effects are unavailable.

On CachyOS, the GUI test needs `xorg-server-xvfb` and `xorg-xauth`. From the stopped private environment, run `env -u WAYLAND_DISPLAY DARLING_APPKIT_BACKEND=x11 xvfb-run -n 99 timeout -s KILL 20 ./darling exec "$PWD/build/test-indicator" </dev/null` with output redirected to a log, then stop the guest. The test instantiates a real AppKit window and checks the rectangle submitted for drawing, coloring, hidden mode, timed blinking, reset on movement and detachment. It does not check dictation, Wayland or the final pixels.

## CoreGraphics geometry

The standalone Swift overlay uses the existing C [rectangle initializer](https://developer.apple.com/documentation/coregraphics/cgrect/init(dictionaryrepresentation:)) and [path flattening](https://developer.apple.com/documentation/coregraphics/cgpath/flattened(threshold:)) operations. The C dictionary reader in the pinned [Cocotron source](https://github.com/darlinghq/darling-cocotron/blob/5495983770a1afb53344d535ac9a8d4d8cfd0549/CoreGraphics/CGGeometry.m) assumes all four keys exist. The overlay checks for them before conversion. The Swift test originally failed on an empty dictionary. Run `build/test-geometry` to check round-trip conversion, rejection of missing keys and the change in line count with curve tolerance. The small CGFloat declaration uses the 64-bit layout from Darling's pinned Swift overlay. Its implementation and metadata are supplied by libswiftCoreFoundation.

## QuartzCore frame rate ranges

The [Swift initializer](https://developer.apple.com/documentation/quartzcore/caframeraterange/init(minimum:maximum:preferred:)) calls Darling's existing C constructor. An omitted preference uses the preferred field of the runtime's default range. Run `build/test-rate` for fractional, unspecified and fixed frame rate requests. This checks the range values without relying on a display refresh rate.

## Current desktop and event permission

The CoreGraphics overlay uses a separate Linux process per GUI child. The host needs Python 3 and PyGObject with Gio (`python-gobject` and `glib2` on CachyOS). For the two endpoints of a private AF_UNIX SOCK_SEQPACKET socket pair, launch `python3 -I desktop/desktop.py` with one as stdin and the guest with the other as stdin and `DARLING_DESKTOP_STDIN=1`. The library moves the GUI socket off stdin at load, restores EOF and marks its copy close-on-exec. Other commands do not use the socket. Close both endpoints in the parent when the child exits. This direct mode creates no listener or grant file. For a Launch Services child, see [Launching a desktop client through NSWorkspace](#launching-a-desktop-client-through-nsworkspace).

The helper checks the caller's own graphical session with [logind](https://www.freedesktop.org/software/systemd/man/latest/org.freedesktop.login1.html) before returning a [session dictionary](https://developer.apple.com/documentation/coregraphics/cgsessioncopycurrentdictionary()). A numbered Linux seat maps to a numeric console set. A missing display, missing login or mismatch of users gives no dictionary. The guest cannot supply a session name, object path or D-Bus method.

[Permission preflight](https://developer.apple.com/documentation/coregraphics/cgpreflightposteventaccess()) never prompts. Only an explicit request can start a [RemoteDesktop portal](https://flatpak.github.io/xdg-desktop-portal/docs/doc-org.freedesktop.portal.RemoteDesktop.html) interaction. Preflight requires both keyboard and pointer in a grant from this connection and checks closure and portal ownership. It denies permission if the desktop lacks the interface or a request fails. Neither input synthesis on Linux nor a persistent grant is implemented. The original guest D-Bus experiment failed at bus registration inside the rootless runtime. The host helper now makes the queries in the Linux desktop environment.

Run `build/test-desktop --disconnected` without the socket first, then `build/test-desktop` with the helper in a graphical login. Both tests expect preflight to deny access. The connected case also checks a nonempty login name, matching user ID and the login and console flags. No test requests control. Verified on CachyOS with Hyprland and no RemoteDesktop interface. Positive consent, revocation on a supported compositor and other desktops remain unverified.

## ISO media sample descriptions

The [CoreMedia format description bridge](https://developer.apple.com/documentation/coremedia/cmvideoformatdescriptioncreatefrombigendianimagedescriptiondata(allocator:imagedescriptiondata:size:stringencoding:flavor:formatdescriptionout:)) now parses ISO base media file sample entries. The standalone library and the CoreMedia CMake target share the C source. The declarations follow the public CMFormatDescriptionBridge.h contracts and use the ISO/IEC 14496-12 box, 14496-15 codec configuration and MPEG-4 Systems descriptor layouts. Supported entries include AVC and HEVC configuration records and version-zero mp4a with AAC-LC and indexed sample rates. Other codecs, explicit AAC frequencies, compressor name decoding and legacy QuickTime layouts remain unsupported. Flavor constants are opaque.

The integration driver extracts each first-track stsd entry from the generated writer and video fixtures and passes it to `build/test-description audio PATH` or `build/test-description video PATH` in the guest. The initial test failed to link against the nightly. The test checks H.264 dimensions and both parameter sets, AAC stream properties and decoder cookie, truncation, invalid child sizes and a duration-marker attachment. HEVC and the raw Apple string identities have not been independently verified.

## Identity and task launch

CodeDirectory comparisons use the selected digest returned by Darling Security after signature validation. The tests reject an altered byte, wrong lengths and combinations with an incorrect team. The validation categories follow the [Apple category table](https://developer.apple.com/documentation/security/defining-launch-environment-and-library-constraints), [Developer ID requirement](https://developer.apple.com/library/archive/documentation/Security/Conceptual/CodeSigningGuide/Procedures/Procedures.html) and [WWDR certificate policies](https://images.apple.com/certificateauthority/pdf/Apple_WWDR_CPS_v3.0.pdf). Both an Apple anchor and the matching intermediate and leaf policy are required. No signing identity is created or substituted. A valid developer ID fixture was accepted and the development-only requirement rejected. No positive development fixture was available.

The Swift compiler reads a small interface for the frozen x86-64 Data layout from the pinned Swift submodule. Foundation provides the implementation. The interface declarations follow swift/overlays/Foundation/Data.swift under the [Swift project license](https://www.swift.org/LICENSE.txt).

The [launch requirement](https://developer.apple.com/documentation/lightweightcoderequirements/launchcoderequirement) is stored with its NSTask instance. For a constrained task the overlay checks the absolute path, launches with Darling's start-suspended flag and validates the suspended child's code and selected signature before continuing it. It rejects a mismatch or an unavailable identity. This is a user-space integration for the pinned Darwin runtime. It does not provide kernel enforcement, a macOS crash report, script interpreter handling, a general sandbox or guarantees against independent modification of the executable or resumption of a suspended task by other software. Use the private runtime for local testing only.

The build runs `task-source.py` against the pinned [Darling Foundation implementation of NSTask](https://github.com/darlinghq/darling-foundation/blob/265b78e9a1af3ff2c5612782ce15751adb44eb5e/src/NSTask.m) (LGPL 2.1, license in the submodule). It checks the source hash and builds the task creation method with a guarded spawn call. No Foundation source is fetched by the build. The generated source is in `build/DarlingTask.inc`.

`build/test-launch` takes the absolute guest path of a signed executable, the absolute guest path of an unsigned test program returning zero, and the expected signing identifier. The routine test rejects a signed file with an unrelated identity and an unsigned file, then clears a constraint and runs the test program. An optional fourth argument also starts the signed program, so it is only for a separately authorized controlled test. This checks permission to launch. Its output includes the actual termination status and does not imply the launched program worked.

## Network protocol framers

The Network overlay implements the [Swift protocol framer callbacks](https://developer.apple.com/documentation/network/nwprotocolframerimplementation) on the [Network C API](https://developer.apple.com/documentation/network/network-functions). It runs on the serial I/O queue of the pinned [Darling libnetwork connection](https://github.com/darlinghq/darling-libnetwork/blob/c49b1cac7422f5721cfd7a462e73dd31a8b273ce/src/nw/connection.m) (GPL 3 or later). The underlying library owns sockets, TLS and application callback delivery. Keep its private Objective-C declarations in sync with connection.m and internal/connection.h. The standalone build uses Python 3 and Clang 23 for LLVM IR produced by Swift 6.3.3. The four internal superclass constructors and descriptor references come from compiling the pinned Swift submodule's overlays/Network/NWProtocol.swift (Swift project license). The compiler emits the base class descriptor offsets. The linker helper reuses those offsets with the nightly class descriptors so that options passed to NWParameters retain their runtime type. The build does not inspect application machine code.

Run build/test-framer with the decimal port of a local TCP fixture. The first connection expects the byte O, a short delay, Kdata, then an echo of ping. The second connection rejects negotiation during the delay. The test uses the installed Swift NWParameters stack setter, the C connection API and a Swift implementation in a separate module. It checks option values, a split header, a dynamically prepended second framer, timer replacement, buffered pass-through, an oversized output error, actual output, failure propagation and teardown.

Coverage is limited to stream negotiation and pass-through. The older Swift stack getter only recognizes TLS options. The C stack iterator sees framers too. General message delivery, deferred stop completion, datagram framing and TLS upgrades with pending read-ahead are unsupported. An unsupported protocol fails the connection. A live TLS upgrade was not tested. No external network or account is needed for the loopback check.

## SwiftUI storage and attributes

The SwiftUI additions use the binding and color implementations of the [pinned OpenSwiftUI](https://github.com/darlinghq/OpenSwiftUI/tree/275d02c184de56b25488fdf62618915f4c9f073e) and the attribute storage from swift-foundation. The narrow interfaces describe the matching nightly binaries. Only the added module uses the SwiftUI ABI name. The foreground key uses the native OpenSwiftUI key name, allowing both interfaces to read and write the same values. The enclosing attribute scope is partial.

[AppStorage](https://developer.apple.com/documentation/swiftui/appstorage) uses NSUserDefaults for Bool, Double and string-backed RawRepresentable values. The [projected value](https://developer.apple.com/documentation/swiftui/appstorage/projectedvalue) is a real OpenSwiftUI Binding. Run build/test-storage to exchange colors through Foundation AttributeContainer and check bindings in an isolated defaults suite. External writes are read on access. Automatic view invalidation for external defaults changes and the defaultAppStorage environment modifier are not implemented.

## Grid layout

[GridLayout](https://developer.apple.com/documentation/swiftui/gridlayout) uses OpenSwiftUI Layout and LayoutSubview. A shared row identity groups children through layout values. The algorithm measures column widths, distributes spanning deficits, remeasures height under a width constraint, and aligns each child inside the resulting cell. Untagged children span the grid. The existing [OpenSwiftUI layout root](https://github.com/darlinghq/OpenSwiftUI/blob/275d02c184de56b25488fdf62618915f4c9f073e/Sources/OpenSwiftUICore/Layout/Layout.swift) connects it to the view tree.

Run build/test-grid for construction of Grid and GridRow bodies, dispatch to Layout, and the frame calculations for empty, constrained and multirow layouts. The frame checks use controlled measurements. Right-to-left layouts, custom and baseline guides and flexible priority handling are unverified. Standard vertical and horizontal guides and a uniform gap per axis are supported. Under a width constraint columns shrink proportionally.

## Split views and mounted layout tests

[HSplitView](https://developer.apple.com/documentation/swiftui/hsplitview) enumerates the OpenSwiftUI variadic children and hosts them in NSHostingView panes using [NSViewRepresentable](https://developer.apple.com/documentation/swiftui/nsviewrepresentable). The native [Cocotron NSSplitView](https://github.com/darlinghq/darling-cocotron/blob/5495983770a1afb53344d535ac9a8d4d8cfd0549/AppKit/NSSplitView.m) handles divider movement. Reconciliation currently retains existing hosts by position. Moving a stateful child to another position may lose its local state.

Run build/test-split under Xvfb with DARLING_APPKIT_BACKEND=x11 and WAYLAND_DISPLAY unset. Use a fresh guest after changing display servers. The test attaches a grid of four AppKit views to a SwiftUI hosting view in a window and checks every frame in host coordinates, including the shared column guides. It mounts an HSplitView in a second window, checks for a native split and two children, then exercises the adapter with a programmatic divider move, refresh and removal. It sends no input events. It tests geometry and mounting without comparing rendered pixels.

## Scroll containers

[ScrollView](https://developer.apple.com/documentation/swiftui/scrollview) uses an AppKit NSScrollView with a SwiftUI hosting view as its document. [LazyVStack](https://developer.apple.com/documentation/swiftui/lazyvstack) reads the visible interval from the clip view and creates child hosts on demand. Unseen rows use an estimated height based on measured rows. Replacing children from another variadic view graph previously crashed in layout. The implementation now discards the old hosts on a content update, which can discard row-local state. The offset calculation still scans the height table on scroll. Pinned section headers and footers, automatic scroll anchoring, and scroll-reader APIs are not implemented.

Use the same isolated X11 setup as the split test with build/test-scroll. Two 100-row views use fixed heights and alternating heights. The check verifies the content height, the actual child indices visited, the number of active pane views, and the change at a scroll offset of 1300 points and back. The test sets clip bounds through AppKit without posting any input.

## Multiline text

[TextEditor](https://developer.apple.com/documentation/swiftui/texteditor) connects a Binding of String to a plain NSTextView inside NSScrollView. The AppKit delegate publishes UTF-16 changes and suppresses writes during model updates. Unchanged text is left in place. The Xvfb build/test-editor check mounts the editor in a window, changes synthetic Unicode text through the text view, refreshes the model and checks deletion. It uses no clipboard, user document or injected keyboard events. Styling from the SwiftUI environment, selection bindings and input methods are unverified.

## Color gradients

[AnyGradient](https://developer.apple.com/documentation/swiftui/anygradient) resolves explicit stops through the existing OpenSwiftUI LinearGradient style. [Color.gradient](https://developer.apple.com/documentation/swiftui/color/gradient) creates a vertical ramp with the base color between a lighter and darker mix. These two mix ratios are implementation choices. Apple does not publish an exact recipe. Run build/test-gradient to check stop positions, color preservation, direction and the fallback color returned by the existing ShapeStyle resolver. Pixel equivalence and HDR output have not been tested.

## Menus and command lifetime

[CommandMenu](https://developer.apple.com/documentation/swiftui/commandmenu) supplies a top-level operation and a commands preference to OpenSwiftUI. The scene host currently builds the preference without applying it to the application, so graph creation also installs the menu. The main thread owns the AppKit menus. [Menu](https://developer.apple.com/documentation/swiftui/menu) renders a pull-down button or a submenu. Text buttons route their actions through NSMenuItem. Other views use NSHostingView. Placement currently looks for English Window and Help titles. Dynamic command replacement, shortcuts, multiple windows, and arbitrary conditional menu content are unverified. The Foundation localization methods delegate language selection to CFBundle. Attributed results contain plain text without rich formatting.

The [pinned OpenAttributeGraph](https://github.com/darlinghq/OpenAttributeGraph/tree/0efb32352ef589b31976d7b9e6e6709bbe887453) leaves subgraph observer operations unfinished in Sources/OpenAttributeGraphCxx/Graph/Subgraph.cpp. The standalone library reexports the nightly version and implements explicit subgraph observation, cancellation, validity and invalidation on its C and Swift closure ABI. It stores callbacks on the subgraph and releases the lock before running them. This covers direct calls through the overlay. It does not replace internal calls within the nightly library, reclaim its graph allocations, or implement recursive child invalidation.

Run build/test-menu with the same Xvfb setup as build/test-split. It checks localization fallback for Danish, cancellation, reentrant invalidation, command preference resolution, menu ordering, nested actions and removal, and a mounted pull-down button. Actions are dispatched directly through AppKit.

## Scroll observations

[Scroll phases](https://developer.apple.com/documentation/swiftui/scrollphase) and [geometry changes](https://developer.apple.com/documentation/swiftui/view/onscrollgeometrychange(for:of:action:)) use environment keys on the OpenSwiftUI representable. DarlingScroll observes NSScrollView clip updates and [AppKit wheel phases](https://developer.apple.com/documentation/appkit/nsevent/momentumphase). The geometry snapshot uses zero insets, the document frame and clip bounds. It suppresses callbacks if the transformed value is unchanged. For wheels and Cocotron's own inertial scrolling, 120 ms of inactivity marks the end. Velocity, programmatic animation and arbitration between several sibling scroll views are missing. Repeated modifiers for the same property use the innermost action.

The Xvfb scroll test also makes direct method calls with synthetic gesture data. It checks transformed offsets, tracking, interaction, deceleration and idle, including geometry read from the live clip. It does not post system input or test a physical touchpad.

## Status items and button sizing

[MenuBarExtra](https://developer.apple.com/documentation/swiftui/menubarextra) installs a [status item](https://developer.apple.com/documentation/appkit/nsstatusbar) from the scene graph. The adapter reads the insertion binding on application updates, owns the menu through its registration, and removes it on subgraph invalidation. The single-scene SceneBuilder method accepts the newer struct form of the older builder's identity operation. [Cocotron's status notifier](https://github.com/darlinghq/darling-cocotron/blob/5495983770a1afb53344d535ac9a8d4d8cfd0549/AppKit/NSStatusItemNotifier.m) handles Linux tray publication. The local guest registers the item with AppKit but did not acquire a StatusNotifierItem bus name in an isolated dbus-run-session. A separate direct libdbus probe opened the private socket and reported NoReply during bus registration. Linux tray visibility, user-driven removal and dynamic status content are unresolved.

[Button sizing](https://developer.apple.com/documentation/swiftui/view/buttonsizing(_:)) uses a preference in the view environment. Menus use this preference in native sizing. An immediately modified flexible Button uses a flexible frame inside its tap target. Ancestor preferences for plain Button and styles of other controls remain unsupported. The OpenAttributeGraph overlay also forwards render updates through the provided synchronous main-thread handler. It schedules the whole update as a unit until per-rule scheduling is available.

Run build/test-menu in dbus-run-session on the private Xvfb display. It checks status insertion and removal, binding changes and action delivery inside AppKit. It also checks resizing a flexible button label at two widths, pop-up width, and render callback order. The test does not assert publication to a desktop tray.

## Keyframe animation

[KeyframeTimeline](https://developer.apple.com/documentation/swiftui/keyframetimeline) compiles sequential move, linear, cubic and spring segments onto parallel writable key paths. It evaluates tracks in declaration order. The implementation uses the pinned OpenSwiftUI UnitCurve and Spring solvers, cubic Hermite interpolation and a shared two-segment tangent for adjacent [cubic keyframes](https://developer.apple.com/documentation/swiftui/cubickeyframe). Unspecified velocities at an isolated cubic's outer endpoints start at zero. Explicitly truncated spring segments finish at their target. Precise parity with macOS at those boundaries and for nonuniform splines is unverified.

The trigger-based [KeyframeAnimator](https://developer.apple.com/documentation/swiftui/keyframeanimator) hosts the content on AppKit. A timer in common run-loop modes requests updates at 60 Hz. QuartzCore elapsed time determines the actual sample, including after dropped ticks. A changed trigger starts at the last sampled position and carries the current velocity by key path. The modifier uses OpenSwiftUI's placeholder to mount the original content inside the animated view. Repeating playback and display-specific refresh scheduling are not implemented.

Run build/test-keyframes for numerical checks of segment boundaries, conditional paths, concurrent properties, cubic derivatives, easing and spring motion. Run build/test-playback on Xvfb for real timer updates, an interruption, a repeated trigger and a mounted modifier with its original child. These tests inspect sampled values and mounted content, without pixel comparisons.

## Pointer and hover

[Pointer styles](https://developer.apple.com/documentation/swiftui/view/pointerstyle(_:)) use transparent NSView overlays and AppKit cursor rectangles. The implemented styles include link, default, text, rectangular selection and open and closed hands. The overlay declines hit testing. [Continuous hover](https://developer.apple.com/documentation/swiftui/view/oncontinuoushover(coordinatespace:perform:)) uses an NSTrackingArea with a weak forwarding owner to avoid the owner retention in the [pinned Cocotron implementation](https://github.com/darlinghq/darling-cocotron/blob/5495983770a1afb53344d535ac9a8d4d8cfd0549/AppKit/NSTrackingArea.m). Simultaneous observers share the window's mouse movement setting. Position conversion uses the local surface, a named ancestor from the SwiftUI environment, or the window's content view. The named coordinate modifier currently publishes origins to these hover observers. It does not update GeometryProxy or scroll-specific coordinate spaces.

Run build/test-pointer on Xvfb. It inspects the installed cursor rectangle and tracking areas, and invokes their owners directly with locally constructed NSEvents. The check covers a centered child at a nonzero offset, duplicate and out-of-bounds movement, and entry and exit callbacks. It does not post events, move the system pointer or check cursor pixels on the compositor.

## Rendering text and images

[TextRenderer](https://developer.apple.com/documentation/swiftui/textrenderer) uses an environment modifier and the pinned OpenSwiftUI Text view graph. The original implementation still handles ordinary Text. Custom rendering resolves the styled string in the inherited environment. Measurement and drawing use the same [Core Text typesetter](https://developer.apple.com/documentation/coretext/cttypesettersuggestlinebreak(_:_:_:)) and [line drawing](https://developer.apple.com/documentation/coretext/ctlinedraw(_:_:)). The GraphicsContext adapter saves the drawing port state and keeps transforms and opacity local to each copy. Run-level drawing, custom display padding outside the view and ellipses are incomplete.

The narrow ABI declarations follow the pinned OpenSwiftUICore Text, Text.Layout, TextProxy, GraphicsContext and RendererEffect sources. Python 3 and llvm-nm select the Text conformances in the split build. The pinned x86-64 OpenSwiftUIBase slice after changing its install name has SHA-256 610be8a25611e94cd3447ddc8c824376738bf0b031857a1a265e9f7bc8497cea. The packaging step verifies both replacements and omits the two superseded Text registrations for View and UnaryView from the copy's Swift protocol conformance table. Both registrations otherwise compete during nested view lookup. It checks every remaining relative reference, preserves the original implementation for fallback calls and leaves build/SwiftUI.original intact. Recheck the ABI before updating the pinned build. Explicit menu initializer names preserve the original ABI where the split compiler would encode a retroactive Text conformance.

[Visual effects](https://developer.apple.com/documentation/swiftui/view/visualeffect(_:)) read the current geometry proxy while OpenSwiftUI evaluates its display list. Opacity composes multiplicatively. Other effects and independent animation of each factor are unsupported.

[ImageRenderer](https://developer.apple.com/documentation/swiftui/imagerenderer) lays out an offscreen hosting view and composites the model layers into a separate Core Graphics bitmap. The pinned Cocotron NSView cache method omits layer contents. The adapter handles background colors, CGImage contents, rectangular clipping and opacity groups. It uses intrinsic dimensions for unspecified axes and supports positive finite scales. It limits allocations to 64 Mi pixels. Complex transforms, masking, non-image layer contents, live animations and observable change delivery are incomplete.

Run build/test-renderer, build/test-effects and build/test-image under Xvfb. They test ordinary, direct and nested Text, Unicode line measurement, bitmap pixels, graphics state isolation, two chained opacities at three sizes, scaled CGImage colors, intrinsic size, NSImage point size and half opacity.

## Sheet presentation

The [Boolean and item sheet modifiers](https://developer.apple.com/documentation/swiftui/view/sheet(item:ondismiss:content:)) attach a noninteractive view to the parent window. Presentation runs after graph layout. AppKit window updates also reconcile external binding changes. The child hosting view inherits environment values and a [dismiss action](https://developer.apple.com/documentation/swiftui/environmentvalues/dismiss) scoped to that particular sheet. Native completion synchronizes the binding and calls onDismiss. A linker alias exposes the property descriptor without the additional extension context introduced by the split build.

Run build/test-presentation on Xvfb. It checks Boolean presentation, external dismissal, retained actions, replacement by item identity and AppKit completion. The current implementation handles one attached sheet per window. Presentation detents, interactive transitions and navigation stack dismissal remain unsupported.

## SwiftUI hosting archives

[NSHostingView.init(coder:rootView:)](https://developer.apple.com/documentation/swiftui/nshostingview/init(coder:rootview:)) initializes the OpenSwiftUI graph with the caller's root, then restores frame or frame size, optional bounds, autoresizing mask and visibility from a keyed archive. The fields follow NSView.m in the pinned Cocotron checkout. Unkeyed input and missing geometry are rejected. Archived child objects, constraints, outlets and full nib restoration are unsupported.

The additional designated initializer needs a Swift class method descriptor for consumers that override it. A Swift extension cannot supply that slot. HostingBridge keeps the original superclass in a separate image, and the archive subclass supplies the new descriptor and initializer slots. The original OpenSwiftUI metadata accessor and normal root initializer still handle base-class construction. Replacing the accessor interferes with superclass dispatch, and redirecting ordinary root initialization breaks generic split panes. The overlay and base have distinct runtime type identities. Generic reflection and third-party subclass hierarchies need more testing.

Run build/test-hosting on Xvfb. It exercises a keyed archive created by Foundation, a direct initializer call, an overriding Swift subclass, root replacement after mounting, rejection of a missing frame and ordinary construction. Also run build/test-split, build/test-image and build/test-presentation after changing the class bridge.

## Metal and shader libraries

For the additional Metal checks initialize src/external/metal (e4defbfa04d37af07a9283aaa75f5998593601cc) and its deps/indium (f96746649b03adbc79d991eb77615b792d984d40) submodule. The pinned Iridium library loads libLLVM-21.so through the host ELF loader. Its C interface needs the matching LLVM major version. Indium needs Vulkan 1.3 and timeline semaphores. The overlay links Metal and the Swift concurrency runtime.

[ShaderLibrary](https://developer.apple.com/documentation/swiftui/shaderlibrary) retains a file URL and loads it through MTLDevice. Function resolution caches the Metal library and named functions for the lifetime of the library value. [ShaderFunction](https://developer.apple.com/documentation/swiftui/shaderfunction) captures scalar and three-component float uniforms. Asynchronous precompilation requests Metal translation and function lookup and rejects incompatible entry stages.

Run build/test-metal without arguments for a real compute pipeline, command submission and shared buffer readback. Supply a guest path to a precompiled Metal library to test the separate URL loading path. Run build/test-shader with the guest path to src/external/metal/deps/indium/test/lighting/shaders.metallib. The fixture stays in the upstream submodule. The test checks vertex and fragment resolution, object reuse, uniform values, missing names and rejection of a fragment as a layer effect. Pass air/tint.ll as a second path to check successful async layer compilation.

## Labels and scroll positions

The localized and StringProtocol [LabeledContent](https://developer.apple.com/documentation/swiftui/labeledcontent) initializers build a Text label and use the pinned OpenSwiftUI implementation for styling, layout and child hosting. Run build/test-split under Xvfb for both initializer paths.

[ScrollPosition](https://developer.apple.com/documentation/swiftui/scrollposition) replaces the empty type in the pinned guest for overlay consumers. Point requests move once. An edge request also tracks viewport changes. AppKit gestures clear the pending target and update isPositionedByUser. The application update notification reconciles binding changes outside of view updates. [ScrollViewReader](https://developer.apple.com/documentation/swiftui/scrollviewreader) registers weak scroll view references. It looks up IDs in OpenSwiftUI variadic children and moves the clip view using the estimated heights of unseen rows. It rechecks the target after mounting. A nil anchor moves the minimum distance to bring a row into view. Scroll indicator visibility is applied per axis.

Run build/test-scroll under Xvfb. It checks edge and coordinate requests, clamping, user takeover, explicit IDs distinct from row offsets, missing IDs, centered and leading anchors, binding-driven ID changes and indicator suppression. The current ID lookup handles the first lazy vertical stack of each registered scroll view. Constant ranges use internal identity pairs in this OpenSwiftUI revision. Use explicit identifiers for programmatic lookup. General view targets, continuous updates of the visible ID after arbitrary gestures, right-to-left horizontal edge mapping, animated scrolling and fully accurate unmeasured variable heights remain incomplete.

## Canvas

[Canvas](https://developer.apple.com/documentation/swiftui/canvas) runs its renderer synchronously on a flipped AppKit drawing surface. ImageRenderer also calls that handler for offscreen output at its requested scale. The [GraphicsContext](https://developer.apple.com/documentation/swiftui/graphicscontext) adapter uses the pinned OpenSwiftUICore Path, ImageResolutionContext and Image.Resolved sources, and the OptionalAttribute layout from OpenAttributeGraph. Copies share a drawing target until the handler returns. Each copy tracks its own transformations, opacity, clips and filters. Core Graphics draws the paths, resolved images, and linear and radial gradients. Matrix filters use straight RGBA between premultiplied bitmap conversions and are limited to 64 million pixels per operation.

Run build/test-canvas under Xvfb. It checks mounted pixels for image resolution, clip isolation, inverse clipping, gradients, color channel conversion and partial opacity. It also compares the entire 64 by 64 result to an independent ImageRenderer snapshot. This covers the EmptyView symbols initializer and default color space. Symbol lookup, asynchronous drawing, extended color modes, nondefault gradient and filter options and template image shading are unimplemented. Inverse clipping uses even-odd winding.

## Primitive button styles

The pinned OpenSwiftUI Button only has a label and action. Its primitive style modifier returns the original view. The split build exports a role-aware [Button](https://developer.apple.com/documentation/swiftui/button) and uses the pinned [PrimitiveButtonStyleConfiguration](https://developer.apple.com/documentation/swiftui/primitivebuttonstyleconfiguration), ViewAlias and EnvironmentReader to resolve the current style, substitute the label and trigger the action. The button styling environment also carries the capsule border setting. Explicit tint and accent colors take precedence over a blue fallback because the pinned guest has no CoreUI appearance catalog. Host taps go through the OpenSwiftUI gesture recognizer. Menu actions still use the native menu bridge.

Run build/test-buttons and build/test-menu under Xvfb. The button fixture passes mouse-down and mouse-up directly to its own host's recognizers, checks enabled and disabled actions, link cursor, background pixels, localization, and propagation of a destructive role through flexible sizing to a custom style. Border and prominent surfaces use Canvas. The glass style uses a static highlight without background refraction. Adaptive default styles, pressed-state transitions and keyboard equivalents are incomplete. The new Button storage is specific to overlay clients. The pinned base's internal Button implementations keep their original layout.

## Accessibility attachments

[Accessible descriptions](https://developer.apple.com/documentation/swiftui/accessible-descriptions) and [adjustable actions](https://developer.apple.com/documentation/swiftui/accessible-controls) share one non-interactive AppKit surface per chain. The modifier resolves strings using the current view environment and exposes native NSAccessibility selectors for label, help, identifier, value, heading, selection, enabled state, and increment and decrement. Hidden, disabled or detached surfaces reject adjustments. A Text-specific label uses the pinned OpenSwiftUICore Text.Modifier, Font and AccessibilityTextModifier layouts so displayed text stays independent of its spoken label.

Run build/test-accessibility under Xvfb. It checks the stored Text label, copy isolation, a disabled conditional hint, role and attribute reads, mouse pass-through and both action directions. This tests the guest AppKit selectors only. Publishing these guest controls to Linux AT-SPI remains outstanding. Focus routing, child grouping and representation substitution remain incomplete.

## Forms and sections

[FormStyle.columns](https://developer.apple.com/documentation/swiftui/formstyle/columns) uses the pinned LabeledContentStyle configuration with GridRow layout values for a trailing label column and leading value column. Each Section lays out its fields between its header and footer. [Grouped forms](https://developer.apple.com/documentation/swiftui/formstyle/grouped) add a vertical ScrollView and inset section backgrounds. FormStyle is inherited through the environment and custom styles receive type-erased field content.

Run build/test-forms under Xvfb. It verifies the actual frames of differently sized labels and controls, sections with custom headers or footers, and scrolling with a localized section. Columns align within each section. Collapsible sections and platform-specific decorations are incomplete.

## Opening named windows

[OpenWindowAction](https://developer.apple.com/documentation/swiftui/openwindowaction) looks up string IDs in the pinned AppGraph root SceneList. The scene adapter reads the default size and environment and presents the scene's AnyView in an NSHostingView. Separate window groups can open multiple instances. Settings reuse a window until it closes. Each window has its own dismiss action. The pinned base's singleWindow configuration has no view payload, so it cannot be opened here. Value-based routing and restoration remain unsupported.

Run build/test-presentation under Xvfb. It checks an absent graph, then supplies a destination lookup to test independent real windows, settings reuse, explicit close and dismissal. The test does not run an application's full scene graph. The scene-kind reflection and graph lookup still need validation from a running app.

## Scroll anchoring

[ScrollAnchorRole](https://developer.apple.com/documentation/swiftui/scrollanchorrole) distinguishes the initial position from subsequent changes to the scrollable range. The first nonempty viewport applies its requested initial offset once. Later size changes preserve the user's offset relative to the specified anchor. Capture the old offset before Cocotron tiles the clip view. An explicit scroll position still takes precedence.

Run build/test-scroll under Xvfb. It starts at the bottom of 100 rows, scrolls manually, verifies a repeated layout, then grows and shrinks the viewport with a separate center anchor. Alignment of undersized content remains unsupported.

## Sidebar lists

[List(selection:content:)](https://developer.apple.com/documentation/swiftui/list/init(selection:content:)) uses the lazy scroll row host with full-width rows and native AppKit selection fills. The pinned _VariadicView_Children.Element traits supply explicit tags, falling back to typed element IDs. Sidebar style adds spacing and padding. A rectangular content shape makes the entire row selectable. Visible selection backgrounds check the binding on application updates and release callbacks when dismantled.

Run build/test-list under Xvfb. It checks mounted row count, selection and highlight changes with a tap far from the label, clearing the binding, explicit tags that differ from IDs, and a second list using ForEach IDs. One development run exited with status 139 without a backtrace. Four immediate reruns of the unchanged test passed. Multi-selection, keyboard navigation and reordering are incomplete.

## Primary toolbar groups

[ToolbarItemGroup](https://developer.apple.com/documentation/swiftui/toolbaritemgroup) lays out SwiftUI content horizontally inside an NSHostingView. A coordinator installs the view as the leading custom item of a native [NSToolbar](https://developer.apple.com/documentation/appkit/nstoolbar) and restores the previous toolbar on detachment. The mounted item uses the source environment. The builder currently supports one primary action group. Other placements, multiple simultaneous toolbar modifiers and user customization are incomplete.

Run build/test-toolbar under Xvfb. It checks the custom item's window and size, sends a local click to the hosting view's recognizer, checks for one action and removes the modifier.

## Affine transforms

[transformEffect](https://developer.apple.com/documentation/swiftui/view/transformeffect(_:)) passes the affine matrix through OpenSwiftUICore GeometryEffect and ProjectionTransform. The split compiler emits a runtime-initialized ViewModifier conformance. The x86-64 bridge also exports its static witness table for clients built with that protocol in the same module. It uses the Swift compiler's swift_getWitnessTable calling convention and the six requirements in the pinned ViewModifier protocol. Recheck that layout when changing SwiftUIBase.

Run build/test-effects under Xvfb. It compares all seven words including the descriptor against Swift's runtime result, checks matrix conversion, then measures a translated view in its parent. ProjectionEffect uses the same geometry provider. The test verifies a perspective coefficient and measures two composed translations. End-to-end perspective rendering is unverified.

## Toggle controls

[CheckboxToggleStyle](https://developer.apple.com/documentation/swiftui/checkboxtogglestyle) uses a native NSButton of type switch alongside the original label. The pinned OpenSwiftUI toggle configuration supplies the binding and mixed-state flag. External binding changes are reflected on application updates. ButtonToggleStyle uses a bordered button with a selection background. Run build/test-toggle under Xvfb to check checkbox state in both directions, label activation and the button's selection. The base Toggle currently supplies false for the mixed flag, so multi-source toggles still need work.

## Brightness

Nonzero brightness through the base GraphicsFilter caused a crash while mounting. The [brightness modifier](https://developer.apple.com/documentation/swiftui/view/brightness(_:)) now uses a mouse-transparent drawing surface. On an opaque AppKit backing store it adds or subtracts channel intensity with the standard Core Graphics plus blends. ImageRenderer has a known RGBA bitmap and applies the adjustment proportional to alpha in clipped device coordinates. The calculation uses the pinned ColorMatrix brightness definition and avoids the unimplemented Onyx2D convertRectToDeviceSpace method.

Run build/test-effects under Xvfb to compare unchanged, brightened and darkened pixels at full, partial and zero coverage, and to check both direct modifier tables. The live blend assumes an opaque backing store. Overlapping translucent layers and isolated compositing groups are incomplete.

## Value tasks

The pinned OpenSwiftUI _TaskValueModifier exports a different closure spelling. Calling its original initializer mounted the view but never started the task in the guest. The split build keeps the frozen field order from Modifier/ViewModifier/TaskModifier.swift and implements [task identity changes](https://developer.apple.com/documentation/swiftui/view/task(id:priority:_:)) using a coordinator and the mounted AppKit window. It retains a task for equal IDs, cancels and replaces it on an ID change, and cancels on detachment. Replacing a type-erased AnyView root in this guest can create a fresh coordinator even when its ID is unchanged.

Run build/test-tasks under Xvfb. It uses atomic flags to observe task starts and cancellation during a suspended sleep. It checks priority, a stable concrete host with equal and changing values, and removal from the window.

## Pickers

[Picker](https://developer.apple.com/documentation/swiftui/picker) resolves typed tags from OpenSwiftUI's variadic children and falls back to typed element IDs. The radio group uses AppKit radio buttons and clickable labels. Segmented controls lay out adjacent tagged views with a selection fill. Both styles update the same SwiftUI binding. Run build/test-picker under Xvfb. It checks tagged values distinct from row IDs, native radio activation, segment geometry, selection changes and external binding updates across two mounted controls. Menu presentation and keyboard traversal are incomplete.

## Grid sizing modifiers

The column span and alignment API now uses concrete ViewModifier values. [gridCellUnsizedAxes](https://developer.apple.com/documentation/swiftui/view/gridcellunsizedaxes(_:)) requests minimum dimensions when measuring excluded axes. Flexible cells can use the space established by other columns without inflating the initial width. Run build/test-split under Xvfb. It checks an aligned label pair and a flexible two-column span with a 500 point ideal width that fits into 100 points.

## Labels and unavailable content

[ContentUnavailableView](https://developer.apple.com/documentation/swiftui/contentunavailableview) arranges a stacked label, optional detail and actions in a centered grid. Normal [labels](https://developer.apple.com/documentation/swiftui/label) arrange an icon and title horizontally. The pinned OpenSwiftUI base supplies the LabelStyle marker and icon-only style. Text titles stay available as accessibility labels in icon-only mode. Custom label style bodies aren't part of that base protocol.

The Linux build needs the Adwaita icon theme, librsvg's rsvg-convert and ImageMagick 7. The local symbols.py tool rasterizes 63 installed symbolic icons for 104 API names into a build-only mask table. Image(systemName:) constructs template images with a 16 point intrinsic size. Several names share a host icon. Unmapped symbols still use the base provider, which can return a missing image. Dynamic variable values and exact symbol variants aren't supplied by this table. The images belong to the installed theme and aren't in the patch.

Run build/test-unavailable under Xvfb. It checks the inline, icon-only and stacked layouts, optional localized detail sizing, gesture delivery to the action, two distinct rendered masks and an unknown lookup.

## Anchor preferences

[Anchor preferences](https://developer.apple.com/documentation/swiftui/view/anchorpreference(key:value:transform:)) use the pinned OpenAttributeGraph Map rule and OpenSwiftUICore's AnchorGeometry, makePreferenceWriter and makeSecondaryLayerView. Overlays and backgrounds retain the primary preference attribute and leave the primary layout in charge of sizing. The base AnchorValueBox.convert applies a second local-to-global transform. The guest GeometryProxy subscript reads the global value with an identity transform, then converts it to the reader's coordinate space. This matters when the reader itself is inset.

Run build/test-anchors under Xvfb. It checks an eight-point inset inside a three-point offset parent, resizing, simultaneous background and overlay readers, an absent key and the order and spacing of two sibling anchor writers. Rotation, perspective and scrolling across separate hosting windows remain untested.

## Accessibility focus

The Boolean [AccessibilityFocusState](https://developer.apple.com/documentation/swiftui/view/accessibilityfocused(_:)) uses OpenSwiftUI State and projects a two-way binding. The guest updates an attached AppKit element in place or adds a pass-through element to plain views. Focus transfers between guest accessibility surfaces, and detachment clears native focus. An initial request can precede window attachment. Only one guest accessibility surface can own this focus at a time. This does not yet bridge a Linux screen reader, scope a request by assistive technology or implement optional enum focus.

Run build/test-focus under Xvfb. It checks state-driven focus on a labeled view, native transfer to a plain target, programmatic dismissal, detachment and attempts to focus a detached view.

## Popovers

Boolean [popover presentations](https://developer.apple.com/documentation/swiftui/view/popover(ispresented:attachmentanchor:arrowedge:content:)) resolve an anchor in the source view and use a separate hosting view in Cocotron's [NSPopover](https://developer.apple.com/documentation/appkit/nspopover/show(relativeto:of:preferrededge:)). The environment includes a dismiss action bound to one presentation. The guest uses a one-point target centered on a requested unit point because AppKit interprets an empty rectangle as the entire view. For multiple permitted edges it picks a fixed preference order. The detachable flag enables a movable background. Full tear-off, automatic edge changes near the screen boundary, right-to-left positioning, click-away dismissal and arrow graphics remain incomplete.

Run build/test-popover under Xvfb. It checks placement for both rectangle and point targets, host size, visibility in a separate panel, binding-driven dismissal, environment dismissal, reopening and stale actions.

## Text selection

[Text selection](https://developer.apple.com/documentation/swiftui/view/textselection(_:)) propagates through the environment and lets a child opt out. When enabled on ordinary text, the guest resolves SwiftUI attributes and measures with Core Text. An AppKit [selectable text view](https://developer.apple.com/documentation/appkit/nstextview/isselectable) displays them with editing disabled. Attribute refresh preserves the UTF-16 range and shortening the text clamps the range. A custom TextRenderer still draws on its own surface without a selection layer.

Run build/test-selection under Xvfb. It checks inherited and overridden behavior, actual drawn pixels, selecting all, a two-unit emoji range, unchanged Unicode text and range updates after replacement. It leaves the host clipboard untouched.

## Presentation appearance

[Presentation backgrounds](https://developer.apple.com/documentation/swiftui/view/presentationbackground(_:)) are preferences consumed at the sheet and popover roots. Material.bar is OpenSwiftUICore's systemBars material. A native NSVisualEffectView receives the [active appearance](https://developer.apple.com/documentation/swiftui/view/materialactiveappearance(_:)) or follows windowAppearsActive. Cocotron lacks a backdrop filter. The AppKit sheet surface paints opaque light and dark tones and uses header material for bars. It does not provide live background blur. Ordinary colors are passed through to the SwiftUI renderer, other styles to the rectangle shape renderer.

Run build/test-material under Xvfb. It checks full-sheet sizing from a nested preference, automatic and overridden activation states, and bitmap differences for light and dark appearance. Rerun test-presentation, test-popover, test-selection and test-renderer for regressions.

## Optional picker tags

The [tag modifier](https://developer.apple.com/documentation/swiftui/view/tag(_:includeoptional:)) writes OpenSwiftUICore's concrete and optional TagValueTraitKey values. The inherited single-argument entry point remains available in the base. Run build/test-picker under Xvfb. It checks direct and optional bindings, explicit opt-out on a single child and clicks on native radio buttons and segments.

## Accessibility groups

The [child behaviors](https://developer.apple.com/documentation/swiftui/accessibilitychildbehavior) use an AppKit group with a nested host. Ignore exposes no children, contain keeps the native children, and combine joins label and text value attributes and forwards adjustment to the first child that can handle it. Plain SwiftUI text inside a group supplies its spoken label, unless a caller has attached an explicit one. An [alternate representation](https://developer.apple.com/documentation/swiftui/view/accessibilityrepresentation(representation:)) is hosted hidden and used as the source for native accessibility children. This does not yet merge all traits or actions or transport the tree through Linux AT-SPI.

Run build/test-groups under Xvfb. It checks all three behaviors, label order, adjustment forwarding and a hidden representation. Run test-focus and test-accessibility to check existing element behavior.

## Resolved fonts

[Font.resolve(in:)](https://developer.apple.com/documentation/swiftui/font/resolve(in:)) uses the pinned OpenSwiftUICore font cache with the supplied context. The resolved value retains the platform font and obtains its point size from Core Text. Run build/test-renderer under Xvfb. It checks the body font and 11 and 28 point system fonts in addition to the custom rendering tests.

## Context menus

[Context menus](https://developer.apple.com/documentation/swiftui/view/contextmenu(menuitems:)) attach the existing menu builder to a dedicated hosting view. AppKit's responder chain uses that menu for a secondary click. Empty and disabled targets have no menu. Run build/test-menu under Xvfb. It calls menuForEvent on the mounted tree and dispatches native commands before and after the content changes. It also checks separators, a submenu and empty content. Real pointer-driven menu tracking and menu items requiring specialized picker styles remain unverified.

## Glass material

[Glass effects](https://developer.apple.com/documentation/swiftui/view/glasseffect(_:in:)) use a background drawing surface and a pass-through highlight over the content. Both clip to the supplied Shape path. On a compatible AppKit bitmap backing, the guest filters the local region in premultiplied RGBA using two pairs of sliding horizontal and vertical sums. The tint follows the color scheme and reduced transparency disables backdrop sampling. Other context types or unsupported transforms get the tint and outline only. This is a local material renderer and does not provide system compositor refraction or animation.

Run build/test-glass under Xvfb. It checks diffusion across a color boundary, clipping outside an ellipse, opaque reduced-transparency rendering, native rendering and input pass-through. The source is the current graphics context. No desktop capture is used.

## Metal layer effects

[View.layerEffect](https://developer.apple.com/documentation/swiftui/view/layereffect(_:maxsampleoffset:isenabled:)) passes each pixel center, a linearly sampled layer and explicit uniforms to a visible half4 function. The pinned Iridium translator handles vertex, fragment and kernel metadata. The host tool in air/ uses LLVM 21 to inline a supplied visible function into a compute kernel. It converts point coordinates to normalized texture coordinates, binds the sampler through the encoder and describes the kernel using the metadata format in Indium src/iridium/air.cpp. The input function and its math stay in the local build cache. A third-party library's exported type signature and entry metadata helped identify the missing stage. The standalone tint.ll fixture is original test code.

After the guest build, run air/build.sh with optional local metallib paths from the stopped runtime directory. This needs clang++, Python 3, LLVM 21 headers under $LLVM21_PREFIX/lib/llvm21/include and libLLVM.so.21.1 under $LLVM21_PREFIX/lib. The prefix defaults to build/llvm21/usr. Only supply trusted inputs. Keep the generated Layers directory private because its index stores the source bytes for exact library matching. Run test-layer with the guest path to air/tint.ll under a graphical session. The test verifies buffer stride, linear interpolation, a scaled sample offset, uniform order and disabled rendering.

Shader.compile validates the cached pipeline and argument shape. Drawing takes a full layer snapshot in premultiplied RGBA8 and synchronously uploads it, dispatches and composites the readback. The full texture avoids tile overlap. Supported inputs have one 2D layer, a float2 position and scalar or float3 uniforms. This path has no HDR, live library compilation, interactive child hit testing or animation scheduling inside the detached snapshot. The current limit is 16 million pixels and 16384 pixels per side. The original source library stays unchanged.

## Keyboard commands

[onExitCommand](https://developer.apple.com/documentation/swiftui/view/onexitcommand(perform:)) registers a scoped responder for unmodified Escape. Descendants get the first chance to process key equivalents. [focused(_:equals:)](https://developer.apple.com/documentation/swiftui/view/focused(_:equals:)) and focusable connect the window's first responder to a graph-backed FocusState. The storage layout follows the pinned OpenSwiftUI Event/Focus/FocusState.swift with State providing the graph location. Run test-commands under Xvfb for focus switching, programmatic clearing, modified Escape, inactive scopes and cancelOperation. This covers the wrapper and its responder subtree. Native text field editor focus transfer and focus restoration across windows need separate coverage.

## Preference inheritance

[defaultAppStorage](https://developer.apple.com/documentation/swiftui/view/defaultappstorage(_:)) writes the same environment key for View and Scene. The declarations use the pinned OpenSwiftUI Environment and EnvironmentWritingSceneModifier implementations. AppStorage reads that key unless its initializer supplied a store. Run test-defaults to check nested stores, direct overrides and writes through projected bindings. The separate test-storage covers typed values and fallback behavior. Scene-level propagation through the complete application lifecycle remains unverified.

## Scroll backgrounds

[scrollContentBackground](https://developer.apple.com/documentation/swiftui/view/scrollcontentbackground(_:)) configures the backing NSScrollView and the editor's NSTextView. Automatic visibility defaults to hidden for plain ScrollView and visible for lists, grouped forms and editors. The Visibility declaration follows the pinned OpenSwiftUICore View/Configuration/Visibility.swift. Test-backdrop checks all four cases under Xvfb. Titlebar blending on macOS is outside this renderer.

## Window activation

[allowsWindowActivationEvents](https://developer.apple.com/documentation/swiftui/view/allowswindowactivationevents(_:)) applies the inherited policy to an AppKit gesture host and its backing hit-test views via the pinned OpenSwiftUI Event/HitTest/HitTestingSupport.swift protocol. The staticAllowsWindowActivationEvents spelling is treated as a fixed opt-in to the same policy. That interpretation is an assumption without a separate published contract. Run test-activation to check true, false and fixed policies on the hit view followed by ordinary taps. Native controls that implement their own first-mouse behavior can differ.

## HDR colors on an SDR target

[Color.headroom](https://developer.apple.com/documentation/swiftui/color/headroom(_:)) preserves a dynamic color provider. For declared peaks above one, this SDR renderer smoothly compresses linear peaks over 0.75 and maps the declared white to one with the same scale on all channels. The curve is a local rendering choice. Test-gradient covers HDR resolution, opacity and nil headroom. There is no hardware HDR output or automatic display headroom adjustment.

## Observable bindings and group boxes

The [Bindable](https://developer.apple.com/documentation/swiftui/bindable) initializer accepts Swift Observation's Observable marker and delegates storage and binding projection to the pinned OpenSwiftUICore Bindable implementation. The import uses the marker protocol from Darling's Swift interfaces and links libswiftObservation. [GroupBox](https://developer.apple.com/documentation/swiftui/groupbox) uses a labeled, padded grid with a color-scheme-dependent fill. Test-forms covers the localized heading, child layout and two-way changes through a projected reference property. The test uses a conforming model without macro-generated observation notifications.

## Prompted fields

[TextField](https://developer.apple.com/documentation/swiftui/textfield) with a StringProtocol title and optional prompt uses an editable AppKit field. The title sets its accessibility label and supplies the placeholder when the caller provides no prompt. The delegate delivers UTF-16 changes through a string binding. Test-editor covers the prompt, label, Unicode edits and programmatic refresh without feedback. Full field-editor focus and submit behavior still need application-level testing.

## Real-time encoder rate

[MaximumRealTimeFrameRate](https://developer.apple.com/documentation/videotoolbox/kvtcompressionpropertykey_maximumrealtimeframerate) is a peak submission hint for real-time compression. The implementation uses the same protected property dictionary as the other session settings. It validates nonnegative finite numbers, handles unordered property dictionaries and clears the hint when real-time encoding ends. It does not change timestamps or the expected average rate. The pinned real-time backend already selects the fastest preset and zero-latency tuning. No frame-rate guarantee is implied.

Test-vtrate creates an H.264 compression session, checks advertised properties, default, invalid inputs, fractional peak, average and reset. The standalone build compiles the generic session entry points and compression property implementations against the pinned x86-64 CF and pthread ABI in VTPropertiesABI.h. Recheck that layout when changing the base VideoToolbox build. The original universal image has SHA-256 5b667061bc0fcb0d874480960912222ab21203f6afeb46b0921c618d41b9c089.

## Async asset properties and passthrough export

[AVAsyncProperty](https://developer.apple.com/documentation/avfoundation/avasyncproperty) uses Darling's asynchronous key-value provider to load duration. The Swift overlay includes an Objective-C category for passthrough sessions over local AVURLAsset instances. [export(to:as:isolation:)](https://developer.apple.com/documentation/avfoundation/avassetexportsession/export(to:as:isolation:)) runs the MP4 muxer on a dispatch queue with cooperative task cancellation. The muxer uses guest file descriptors, exclusive output creation and FFmpeg's packet time-base conversion. It copies stream parameters and metadata without transcoding. Other presets, edits, network inputs, state observation and non-MP4 output remain unsupported.

The FFmpeg 8 field offsets are generated by format-offset.c from the matching host headers. The [libavformat remuxing API](https://ffmpeg.org/doxygen/8.0/remux_8c-example.html) and the existing AVAssetWriterMux file callbacks informed the implementation. Run test-asset with a local input and unused destination path. It checks initial cancellation, duration, export and existing destination protection. Decode the exported video and check stream packet counts and tags on the audio fixture independently. The standalone Swift build loads the Objective-C export methods with libswiftAVFoundation.

## Core Audio device queries

[AudioHardwareSystem](https://developer.apple.com/documentation/coreaudio/audiohardwaresystem) exposes default devices, clocks and stream direction over AudioObjectGetPropertyData and AudioObjectGetPropertyDataSize. The declarations use the selectors in Darling src/CoreAudio/include. The Swift aggregate groups existing, live devices by UID in the current process. The stream objects retain their HAL identities. It rejects duplicate UIDs, absent members and unsupported taps. The private aggregate is queryable through this Swift interface only. There is no system-wide registration, new synchronized clock, mixed audio transport or process capture. Test-hardware needs an input and output device, queries their directions and verifies aggregate creation, duplicate rejection and destruction. It never opens a recording or playback stream.

## Core Media block references

[CMBlockBuffer](https://developer.apple.com/documentation/coremedia/cmblockbuffer) creates a ranged block through the existing allocator or a reference to a CMBlockBufferProtocol slice. The new C function retains the owner with a custom block source for contiguous views. The always-copy option allocates independent storage. Test-sample mutates source and reference, verifies the independent copy and checks an explicitly permitted empty reference and invalid bounds.

## Media sample construction and lifecycle

[CMSampleBuffer](https://developer.apple.com/documentation/coremedia/cmsamplebuffer) supports immediate and deferred block samples, pixel-buffer samples and copies with changed timing. Shared state layout follows the pinned CoreMedia CMCore.c. The x86-64 build uses the space between the readiness flag and callback for validity and failure information. The guest block handler is retained by a local CoreMedia attachment. A retimed copy shares data and has independent per-sample dictionaries. The Swift dictionary bridge currently exposes only the notSync boolean. Setting a previously ready buffer back to notReady is rejected. Test-sample checks a real CoreVideo buffer, timing, mutation isolation, delayed loading, failure and invalidation. Invalidation notifications and concurrent producer synchronization have not been implemented.

Core Media transfers LPCM from AudioBufferList into shared sample storage and
copies bounded frame ranges back to interleaved or planar destinations. The
Swift overlay also returns owned channel layouts and codec cookies. The sample
fixture checks signed stereo data in both layouts, partial reads, and errors.
Planes are tightly packed. The optional 16-byte alignment flag does not yet
change storage. The declarations use public Apple Core Media documentation
and Darling's open Swift overlay in swift/overlays/CoreAudio/AudioChannelLayout.swift.

## AppKit application list

The standalone AppKit overlay implements [runningApplications](https://developer.apple.com/documentation/appkit/nsworkspace/runningapplications)
on the guest MacWorkspace class. It uses the guest process list and the
window-server checks in [Cocotron NSRunningApplication](https://github.com/darlinghq/darling-cocotron/blob/5495983770a1afb53344d535ac9a8d4d8cfd0549/AppKit/NSRunningApplication.m).
It publishes immutable arrays in PID order, emits KVO updates on the main run
loop in common modes and retains the last snapshot on enumeration failure.
A 400 ms timer can miss shorter processes. PID reuse between samples is
indistinguishable from an unchanged app. The list excludes native Linux apps.

Run build/test-workspace in the same private Xvfb setup as build/test-indicator.
The test starts a second guest application using NSTask and checks that the
previous snapshots stay stable across observation of its launch and exit.

## CoreGraphics packaging

Keep the original x86-64 CoreGraphics image as the framework entry point.
The [Mach-O image inspection APIs](https://developer.apple.com/library/archive/documentation/System/Conceptual/ManPages_iPhoneOS/man3/dyld.3.html)
allow clients to enumerate an image's own exports. Replacing the framework
entry point with a small reexporting library made those exports disappear
from the primary image despite successful static linkage. The pinned
Darling library already reexports libswiftCoreGraphics. Link the extra C
CoreGraphics desktop object into that overlay alongside Geometry, leaving
the native image intact and the C object independent of Swift. Verify with
llvm-lipo -thin x86_64 on build/CoreGraphics.original and cmp against the
installed framework, then run test-geometry and both test-desktop modes.

## Accessibility content and local authentication presentation

[AXCustomContent](https://developer.apple.com/documentation/accessibility/axcustomcontent)
keeps copied attributed labels and values, exposes plain text, stores importance
and supports keyed archives in the guest. Archive interoperability with Apple
systems remains untested. [LAAuthenticationView](https://developer.apple.com/documentation/localauthenticationembeddedui/laauthenticationview)
is an NSView retaining a context and the requested control size. Darling's
LAContext lacks a biometric provider, so the view remains hidden. There is no
authentication or policy evaluation in the view. Run build/test-content on a
private Xvfb display to exercise both factories, mutation isolation, copying,
archive round trips and context and control size retention.

## Core Video format descriptions

[Pixel format descriptions](https://developer.apple.com/documentation/corevideo/pixel-format-description-keys)
use the same table as CVPixelBufferCreate. The dictionary contains the
format number, color model flags, component depth, YUV range, and either
a numeric plane count or packed block geometry. Unregistered formats
return null. Custom format registration, black blocks, GL mappings and
individual plane dictionaries remain outside this subset. The pixel test
allocates six formats and checks block geometry, planes, alpha, color
range and [attachment presence](https://developer.apple.com/documentation/corevideo/cvbufferhasattachment(_:_:))
for both propagation modes, including a false Boolean attachment.

[Encoder selection](https://developer.apple.com/documentation/videotoolbox/kvtvideoencoderspecification_encoderid)
uses the same identifier keys as the pinned guest codec list and session.
The frame-rate test selects an enumerated software encoder and reads the ID
back. Additional output-depth, HEVC profile, HDR and transfer key names are
available as CFStrings. The keys do not add support for new codec profiles,
HDR insertion or higher bit depth to the guest encoder.

## Framework string keys

The guest keys test constructs NSError objects in the
[notification](https://developer.apple.com/documentation/usernotifications/unerrordomain)
and [authorization](https://developer.apple.com/documentation/authenticationservices/asauthorizationerrordomain)
domains, checks [WebAuthn option names](https://www.w3.org/TR/webauthn-3/)
and retrieves a date using the [playback date key](https://developer.apple.com/documentation/mediaplayer/mpnowplayinginfopropertycurrentplaybackdate).
These are data constants only. The playback key uses its symbolic spelling
for guest dictionary round trips. Cross-system serialization is unverified.
The test performs no sign-in, notification delivery or playback.

The [Intents](https://developer.apple.com/documentation/intents/insendmessageintent)
test also constructs a message description with a synthetic sender, handle,
image bytes and recipients. Models retain the input metadata and copy
strings, collections and image data. Image conversion, contact lookup,
delivery and Siri integration are unavailable. Donation returns the same
unsupported-service error as before.

## Network service class identity

Darling already provides NSNetService and NSNetServiceBrowser through
Foundation's NSNetServices.m. The CFNetwork wrapper uses the guest
/usr/bin/ld with the existing upward Foundation dependency and reexports
the class and metaclass symbols. This preserves a single class identity.
The host LLD reports both options as unimplemented. The services test
looks up both classes through the CFNetwork handle and compares them to
Foundation. It never searches for services or publishes a name.

## Core MIDI packet lists and local routing

The packet adapter implements [event list construction](https://developer.apple.com/documentation/coremidi/midieventlistadd(_:_:_:_:_:_:))
with the 65,536 byte bound, four-byte packet alignment and typed word buffers
from the [public bindings](https://docs.rs/objc2-core-midi/latest/objc2_core_midi/struct.MIDIEventPacket.html).
One append produces one packet. The MIDI test routes two UMP packets
from a guest output port to a virtual destination and from a virtual
source to an input port. It checks disconnect, invalid handles, disposal
and the exact capacity boundary. Routing is synchronous, within one
process, and requires matching protocols. There is no physical MIDI
transport, time scheduling, endpoint enumeration, change notification
delivery or MIDI protocol conversion.

[Non-blinking insertion indicators](https://developer.apple.com/documentation/accessibility/axprefersnonblinkingtextinsertionindicator())
use the guest DarlingPrefersNonBlinkingTextInsertionIndicator default. An
absent value falls back to the launcher setting DARLING_CURSOR_BLINK=0
for a steady caret. The change notification is delivered when the effective
guest preference changes. AppKit restarts its timer on the main thread.
The content test toggles and restores the guest preference, waiting for both
asynchronous notifications. The indicator test uses blinking defaults.

The [workspace content type lookup](https://developer.apple.com/documentation/appkit/nsworkspace)
passes UTType identifiers to Launch Services. A user-selected role handler
takes precedence over the registered application for the type. The workspace
test checks missing input and a real folder type without opening any URL.
The multiple-handler enumeration API remains incomplete in Launch Services.

The Foundation overlay memoizes parsed [NSMethodSignature](https://developer.apple.com/documentation/foundation/nsmethodsignature)
objects by complete type encoding. The parser is the pinned
[Darling CoreFoundation implementation](https://github.com/darlinghq/darling-corefoundation/blob/21681915a544998894c513ee6a1b683b15fda18f/NSMethodSignature.m).
Only the first 4,096 distinct nonempty encodings up to 1,024 bytes from
the base class are cached. Longer encodings and subclasses use the same
initializer directly. The cache reduces repeated parsing in a dynamic
bridge. It makes no promise of object identity or extra lifetime to
callers. Callers must still retain references they need beyond the
autorelease pool. The regression test measures reuse, verifies independent
return types after overwriting the caller buffer, checks argument counts
and verifies the nil selector case.

[Bundle string lookup with language preferences](https://developer.apple.com/documentation/foundation/bundle/localizedstring(forkey:value:table:localizations:))
uses the guest's Locale.Language components and CoreFoundation language
matching. The exact Swift ABI is declared at the overlay entry point.
The locale module declares resilient types supplied by the existing guest
library. The two-language test bundle verifies both orders, a named UTF-8
table and missing and empty-preference fallbacks. An empty preference list
uses the nonempty value or the key. Regional fallback inherits the Darling
CoreFoundation matcher.

The [ScreenCaptureKit picker](https://developer.apple.com/documentation/screencapturekit/sccontentsharingpicker)
builds a filter from an enumerated guest display after an explicit selection.
The optional panel is supplied by the AppKit overlay. It identifies the
requesting process, display ID and dimensions. Cancel is the first action.
An observer receives an error for unsupported styles, exclusions, stream
limits, unavailable UI or stale requests. Configuration changes invalidate
a pending selection. Only entire displays are supported. Window and
application requests never expand to an entire display. Objective-C
selectors and mode values follow the [public bindings](https://docs.rs/objc2-screen-capture-kit/latest/src/objc2_screen_capture_kit/generated/SCContentSharingPicker.rs.html).

Run test-sharing only on a private Xvfb display. It exercises inactive,
duplicate and removed observers, copied configuration, unsupported scopes,
invalidation and cancellation of a real modal panel. It never accepts a
sharing request or starts a capture stream. The positive selection path
has not been verified. This is a guest UI, separate from Linux permissions
and the host screen capture backend. It does not grant Wayland access,
monitor active streams, or implement a system menu.

## Accessibility client for Linux applications

The HIServices overlay implements [AXUIElement](https://developer.apple.com/documentation/applicationservices/axuielement) and [AXValue](https://developer.apple.com/documentation/applicationservices/axvalue) references using Darling's CoreFoundation runtime. The private libdesktop transport shares one per-process connection between HIServices and the CoreGraphics desktop queries. A third-party client import list identified the public interfaces. The implementation uses the documented AX contracts and [AT-SPI Accessible](https://gnome.pages.gitlab.gnome.org/at-spi2-core/libatspi/class.Accessible.html), [Component](https://gnome.pages.gitlab.gnome.org/at-spi2-core/libatspi/method.Component.get_accessible_at_point.html) and [Action](https://gnome.pages.gitlab.gnome.org/at-spi2-core/libatspi/method.Action.do_action.html) interfaces. Dependencies on CachyOS include at-spi2-core, gtk3 and python-gobject (all LGPL-2.1-or-later). The Python helper uses those system packages at runtime.

An [explicit prompt request](https://developer.apple.com/documentation/applicationservices/axisprocesstrustedwithoptions(_:)) opens a GTK chooser once per connected client, asynchronously. No application is selected initially. Trust is limited to the selected Linux application while the connection and local unlocked session remain available. Stop sharing or close the dialog to revoke access. This check is independent of permission to post pointer or keyboard events. The guest cannot supply a D-Bus address, object path or arbitrary action. Only AXPress on an enabled, showing button maps to click or press. A limited set of roles exposes labels, hierarchy, focus and geometry. Unsupported roles, including password and editable text fields, are excluded. Application labels and button actions can be sensitive. Share only an application you intend the guest to operate.

Run build/test-ax without a connection for object types, value and denial tests. For the connected test use the separate check-accessibility.sh wrapper in the runtime workspace. It launches desktop/test-ax.py in Bubblewrap with private Xvfb, D-Bus and a disposable home. The harness substitutes the unavailable logind check inside the sandbox and selects only its GTK child through the chooser. The Mach-O program checks focused application and element lookup, arrays, names, errors, geometry, hit testing, action results and revocation. No actual user session grant is made. Native Wayland geometry, overlapping windows, large trees, arbitrary text, editing, notifications, messaging timeout adjustments and real application interoperability remain incomplete or untested. This client reads Linux applications. Publishing the guest AppKit tree to Linux screen readers is separate.

### Launching a desktop client through NSWorkspace

Launch Services starts a new application through launchd, so it cannot use the private stdin socket that the direct launcher supplies. The optional Linux helper in `desktop/child.py` creates a one-use [Unix domain socket](https://man7.org/linux/man-pages/man7/unix.7.html) in a private temporary directory. The AppKit overlay matches the selected bundle path and adds the socket address to a copy of the [launch environment](https://developer.apple.com/documentation/appkit/nsworkspace/openconfiguration/environment). The guest library consumes that address at startup and marks its connection close-on-exec. Applications already running do not receive a new connection.

The host checks the peer UID and looks for the selected executable's exact path and inode among the peer's executable file mappings in Linux procfs. This filters accidental connections from other programs. It does not authenticate code or isolate mutually untrusted processes running as the same user. The helper requires a visible procfs and a matching host path. No access grant is passed to the child. Use only with a trusted launcher and bundle.

For diagnostics run `python3 -I desktop/child.py --check HOST_EXECUTABLE GUEST_BUNDLE COMMAND [ARGS...]` with the guest bundle's absolute SystemRoot path. The command should launch that bundle through openApplicationAtURL and remain running while it is in use. When the command exits, the helper allows one second for shutdown and then disconnects even if the child is still running. A confirmed diagnostic connection remains a success in this case. Diagnostic mode denies accessibility and input requests without opening permission dialogs. It preserves a failing command's status and returns 7 if an otherwise successful command lacks a confirmed connection. An interactive host can call `child.run(executable, guest_bundle, command, interactive=True)` to allow the usual consent prompts.

The isolated accessibility check repeats the same selection, action and revocation tests with a new GTK fixture and a guest bundle launched through NSWorkspace. It also checks denial in diagnostic mode, rejection of an unrelated executable, argument and environment preservation, and that the caller's configuration stays unchanged.

## Application lifecycle notifications

The guest workspace publishes [launch](https://developer.apple.com/documentation/appkit/nsworkspace/didlaunchapplicationnotification) and [termination](https://developer.apple.com/documentation/appkit/nsworkspace/didterminateapplicationnotification) events to its own notification center. Observing that center starts the same main-loop monitor as reading runningApplications. Both notifications carry the NSRunningApplication under NSWorkspaceApplicationKey. The overlay records regular application membership while the bundle is still available. Background and accessory applications remain eligible for KVO, and do not generate these two notifications. The polling and PID reuse limits of the application list also apply here.

A third-party client imported the workspace notifications and did not receive a callback for an independent test application. The standalone build/test-workspace-events reproduces the failure with three bundles made from one test executable. Run it on a private Xvfb display with the three guest executable paths under Regular.app, LSUIElement.app and LSBackgroundOnly.app in that order. The first must emit one matching event of each kind, and the other two must emit none. See check-workspace-events.sh in the runtime workspace.

## Initial Apple events

The AppKit overlay passes an explicit [open configuration event](https://developer.apple.com/documentation/appkit/nsworkspace/openconfiguration/appleevent) to Darling's existing LSOpenApplication initialEvent field. The [launch key](https://developer.apple.com/documentation/appkit/nsworkspace/launchconfigurationkey/appleevent) also describes delivery to an existing instance. The pinned MacWorkspace implementation previously forwarded flags, arguments and environment without this descriptor. The overlay delegates ordinary launches to its existing openURLs implementation. For a supplied event it snapshots options before the asynchronous call and looks up the returned process ID. This follows the Darling CoreServices ABI in FileManager.h and LSOpenDeprecated.h. When arguments are supplied LSOpenApplication takes the entire vector, including the executable as argument zero.

Run build/test-workspace-apple with the absolute guest path to build/EventTest.app. The receiver registers a [Foundation handler](https://developer.apple.com/documentation/foundation/nsappleeventmanager) for an independent test event. The sender opens the bundle twice and expects the same process, a launch argument and environment setting, then both integer payloads in order. The wrapper check-workspace-apple.sh compares the receiver's confirmation to the sender's PID. The fixture also tries a nonexistent application. The original implementation reported successful launches without confirmation of the events. This checks only application opens. Document opens, all error conditions and delivery to an application without a matching handler remain unverified. Launch Services can report a successful process launch even when an event goes unhandled.

## SwiftUI application lifecycle

The guest uses the existing OpenSwiftUI [App.main](https://developer.apple.com/documentation/swiftui/app/main()) entry point and [delegate adaptor](https://developer.apple.com/documentation/swiftui/nsapplicationdelegateadaptor). A [MenuBarExtra](https://developer.apple.com/documentation/swiftui/menubarextra) can be the only scene. The pinned OpenSwiftUI AppKitAppDelegate reads item zero even when there are no window scenes. The overlay supplies a launch callback on that runtime's delegate class when constructing a menu scene. It retains the existing callback for a nonempty window list and forwards the will-finish notification to the adapted delegate. The runtime forwards the did-finish notification itself. The SceneList declaration matches the pinned single-array layout for the optional result returned by AppGraph. Recheck this ABI on OpenSwiftUI upgrades.

An independent program using the same public APIs as a third-party application reproduced an out-of-range trap. Run build/test-lifecycle on the same isolated Xvfb setup as build/test-menu. It enters through SwiftUI.App.main, checks both delegate calls and identity on a later run loop turn, activates a menu button, hides the status item and restores it. This exercises the guest status bar. Mixed window and menu applications and publication to a Linux desktop tray remain unverified.

The three shell checks for accessibility and workspace events are in this directory. Invoke them from the private runtime directory after building, for example `darling-src/tools/guest-overlays/check-accessibility.sh`. The workspace scripts require dbus-run-session, xvfb-run, Xauth and GNU timeout. The connected accessibility test also needs Bubblewrap with user namespaces and the Linux packages described in the accessibility client section.

## Run a bundle on the Linux desktop

The optional [MacnCheez Desktop](desktop-session/README.md) runs its own compositor and app catalog. Direct launches use independent Linux windows. The launcher prefers x86-64 in universal bundles. Thin Apple Silicon executables need a [separate ARM64 runtime](desktop/arm64-runtime/) and the [experimental loader](desktop/arm64/). Native ARM64 AppKit windows remain unsupported.

Run `tools/guest-overlays/macncheez run /path/to/Example.app` from the repository
root with the private runtime on PATH. The launcher selects a per-bundle prefix
under `$XDG_DATA_HOME/macncheez/apps` (default `~/.local/share/macncheez/apps`).
To choose your own prefix, use `desktop/run-app` with a trusted, compatible
application and an absolute, dedicated `DPREFIX`. The launcher selects Darling's Wayland backend for a live
Wayland socket, or its X11 backend for an X session. The compositor manages
the individual windows. No nested display server is started. The application
has the invoking user's filesystem access. The prefix is for application state
and does not provide a security boundary.

From the directory containing the private runtime, set up the Linux environment
and choose a bundle. Arguments following the bundle are passed through to its
executable. Bash, Python 3, GNU coreutils and util-linux flock are required.

```bash
export PATH="$PWD/runtime/opt/darling/bin:$PATH"
export DPREFIX="$HOME/.local/share/darling/example"
darling-src/tools/guest-overlays/desktop/run-app "/path/to/Example.app"
```

The launcher reads CFBundleExecutable with Python plistlib and runs the binary
directly. It acquires a per-prefix lock and shuts down the dedicated guest after
the main executable exits. Use a separate prefix for each concurrent launch.
Darling maps LinuxHome and the standard XDG folders. On hosts with /home the
launcher also links the guest /home to /Volumes/SystemRoot/home if the prefix
has no existing entry there. Other Linux paths remain accessible through
/Volumes/SystemRoot. The macOS runtime retains its own /usr, /System and /bin.

Run `desktop/test-run-app` from the same directory in a graphical login. It uses
a disposable app containing Darling's Bash, checks rejection without a display,
argument boundaries and Linux file access in both directions. Run it again
under `env -u WAYLAND_DISPLAY xvfb-run -a` to exercise X11.

## FileHandle bounded reads and bilinear image scaling

The Foundation overlay implements Swift [FileHandle.read(upToCount:)](https://developer.apple.com/documentation/foundation/filehandle/read(uptocount:))
using the Foundation error-returning read operation. A successful empty block
becomes nil. The guest test `build/test-pipe` uses known bytes sent through a
pipe and checks zero-length and bounded reads, a short final read, EOF and
errors after closing the handle.

The [MPSImageBilinearScale](https://developer.apple.com/documentation/metalperformanceshaders/mpsimagebilinearscale)
overlay uses a Metal compute encoder and a linear sampler for distinct 2D
textures. It supports implicit resizing, copied scale transforms, offsets,
destination clipping and zero or clamp edge modes. It requires a working Metal
device and runtime shader compilation. In-place processing, array textures and
other resampling kernels are outside this implementation. The fixture in
`build/test-bilinear` interpolates a hand-generated two-axis color ramp, checks
clipped writes and tests a reduction to a single pixel. Run both binaries with
the private launcher as described in the build section.

## Divider cursors

The AppKit overlay exposes NSCursor's [column](https://developer.apple.com/documentation/appkit/nscursor/columnresize(directions:))
and [row](https://developer.apple.com/documentation/appkit/nscursor/rowresize(directions:))
resize cursors for either direction or both. It reuses the backend's shared
left/right and up/down cursors. The bit values follow the public
[NSDirection declarations](https://docs.rs/objc2-app-kit/latest/src/objc2_app_kit/generated/NSDirection.rs.html).
A mask with no recognized bits uses the two-way cursor as a fallback.
Run `build/test-resize-cursor` with a graphical guest. The fixture checks
every documented direction and repeatedly switches the active cursor.
