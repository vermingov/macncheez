# x86-64 guest framework builds

This branch builds selected frameworks against a private Darling installation at revision fdb097292dcbbd89ac3bfc3816b2846006d3a406. The AVFAudio sink and CoreMedia byte replacement also participate in the corresponding CMake targets. The small build uses the same sources with public ABI declarations in place of a full SDK. It requires a disposable, unprivileged x86-64 runtime. Do not point it at a system installation.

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

The CoreGraphics overlay uses a separate Linux process per GUI child. The host needs Python 3 and PyGObject with Gio (`python-gobject` and `glib2` on CachyOS). For the two endpoints of a private AF_UNIX SOCK_SEQPACKET socket pair, launch `python3 -I desktop/desktop.py` with one as stdin and the guest with the other as stdin and `DARLING_DESKTOP_STDIN=1`. The library moves the GUI socket off stdin at load, restores EOF and marks its copy close-on-exec. Other commands do not use the socket. Close both endpoints in the parent when the child exits. No listener or grant file is created.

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
