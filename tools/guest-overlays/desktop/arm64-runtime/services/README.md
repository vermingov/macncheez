# ARM64 framework experiments

Use a fresh [Spaces stage](../spaces/) with the [ARM64 translator](../../arm64/) from this revision. The scripts change that disposable runtime in place. Keep its absolute path in `MACNCHEEZ_ARM64_RUNTIME` and the matching build directory in `MACNCHEEZ_ARM64_BUILD`. Close guest processes before rebuilding. These scripts do not install into the desktop's production runtime.

## Build and verification

Use the configured Darling tree, headers, Swift 6.3.3 toolchain and environment from the parent build. Install Meson, Ninja, CMake, Clang with C23 `#embed` support, LLVM tools, gperf, pkg-config, Expat headers, tzdata, qrencode, ImageMagick and grim for the headless WebKit pixel check. Use a recent Wayland compositor with wl_compositor version 4 or later. Each checkout below is separate from the fork. The build scripts verify the source revisions. Keep the sources clean.

```sh
parent=$(dirname "$MACNCHEEZ_ARM64_RUNTIME")
git clone --depth 1 --branch v1.3.1 https://github.com/madler/zlib.git "$parent/zlib"
git clone --depth 1 --branch v1.6.59 https://github.com/pnggroup/libpng.git "$parent/png"
git clone --depth 1 --branch v4.7.2 https://gitlab.com/libtiff/libtiff.git "$parent/tiff"
git clone --depth 1 --branch VER-2-13-3 https://github.com/freetype/freetype.git "$parent/freetype"
git clone --depth 1 --branch 2.16.0 https://gitlab.freedesktop.org/fontconfig/fontconfig.git "$parent/fontconfig"
git clone https://github.com/darlinghq/darling-libunwind.git "$parent/unwind"
git -C "$parent/unwind" checkout --detach dc0d2ed79370de632b6ef56e3719dc2b355dadf8
git clone https://github.com/darlinghq/darlingserver.git "$parent/dserver"
git -C "$parent/dserver" checkout --detach fa60f1b016212ee6a52c496978646a6ef7f78241
git clone https://github.com/dlbeer/quirc.git "$parent/quirc"
git -C "$parent/quirc" checkout --detach 92ebeb5430247769c13c7836e6855fd75b75c850

mkdir -p "$parent/dbus-src"
curl -fL https://dbus.freedesktop.org/releases/dbus/dbus-1.16.2.tar.xz -o "$parent/dbus-src/dbus.tar.xz"
./build-server && ./build-kernel
./build-dbus && ../../arm64/check-guest dbus
./check-loop && ./build-unwind
./build-task && ./build-window && ./check-graphics
../../arm64/check-guest detach
../../arm64/check-guest workspace && ../../arm64/check-guest audio
./build-png && ./build-tiff && ./build-fonts
./build && ./build-ui && ./build-vision && ./build-web && ./build-xpc
node check-frames.js
./build-local-files && ../../arm64/check-guest web
../../arm64/check-guest wayland
../../arm64/check-guest registry
../../arm64/check-guest window
../../arm64/check-guest spaces
```

On an x86-64 host, `build-server` uses the nightly's [darlingserver source](https://github.com/darlinghq/darlingserver/tree/9c2961161eafddbc1bd092145810668c4539a79d) in `$DARLING_SRC/src/external/darlingserver`. It needs the configured nightly build with `build-mig`, `migcom`, `rtsig.h` and generated RPC headers, plus the OpenSSL 3 and libxml2 development files. This is separate from the newer launch requirement headers used by `build-task`. Stop guest apps before rebuilding. The script compares the generated RPC header with the loader build and installs the server only inside the disposable stage. It restores the previous executable if the guest check fails.

Next, `build-kernel` rebuilds the ARM64 slice of libsystem_kernel with the same nightly headers, bootstrap commands, LLVM archiver, and DarlingCLT linker from the guest. The checkout needs the pinned [XNU fork](https://github.com/darlinghq/darling-xnu/tree/be7d771da6c1a38e2349a7742a6ea5ad5674b7b1) and [libkqueue](https://github.com/darlinghq/darling-libkqueue/tree/74adc7297d19d6d6c19ce065c6a50b1db86a69e2). The build uses private copies of the kernel sources and queue filter. It compares all exported symbol names before replacing the slice, keeps the other architectures intact and restores the original library if the guest process test fails.

The window check starts a private Sway compositor and requires both an AppKit visibility result and a mapped window. The XPC check uses guest launchd and a separate service process. The Vision fixture decodes the same QR payload through CGImage and two file formats. No account or network is needed for these checks after fetching sources.

## Coverage and limitations

- `build-dbus` verifies the [D-Bus 1.16.2 release](https://dbus.freedesktop.org/releases/dbus/), builds the upstream client as ARM64 Mach-O and checks the public `dbus_*` exports before replacing that slice. The other architectures keep their original bridges. Desktop translates its private session socket path for this client. The isolated test asks a real bus daemon to confirm ownership of the client's unique name. Individual desktop services, portals and tray hosts still need providers.

- The ARM64 loader keeps the writable argument strings in ascending order for [libuv process titles](https://github.com/libuv/libuv/blob/v1.x/src/unix/proctitle.c). The guest test checks the range with an empty middle argument. It also checks [symlinkat](https://man7.org/linux/man-pages/man2/symlink.2.html) with a relative dangling target, a directory descriptor and a duplicate name.

- [Process exit notifications](https://developer.apple.com/library/archive/documentation/System/Conceptual/ManPages_iPhoneOS/man2/kqueue.2.html) preserve the server's ESRCH when EVFILT_PROC cannot find the child. A closed queue still returns EBADF. The test holds a live child on a pipe, verifies NOTE_EXIT and checks both errors.
- The server handles the [ARM64 basic task information flavor](https://github.com/apple-oss-distributions/xnu/blob/main/osfmk/mach/task_info.h) with the existing 64-bit task counters. Both layouts use ten 32-bit words. The check queries the current guest task with a short buffer, the legacy flavor and the current Mach flavor. Memory totals reflect the translated process, including its translator.
- [Foundation process working directories](https://developer.apple.com/documentation/foundation/process/currentdirectorypath) support resetting the URL to inherit the parent directory. Initialize the pinned src/external/foundation submodule before building. The ARM64 task overlay uses one waitpid thread per child to report termination and wake run loops. This costs a thread per concurrent child. The prebuilt kernel can still return EBADF when registering EVFILT_PROC after a child exits. This check covers both captured output and delivery of a nonzero exit to a termination handler.
- The ARM64 AppKit overlay keeps scroll separator adapters alive through view detachment. [WebKit](https://github.com/darlinghq/darling-webkit/blob/5dd3f912c2337f4e64a07e95fc2a0950d3f9c334/Source/WebKit/UIProcess/mac/WebViewImpl.mm#L2307) unregisters a view in its move callback. The detach test checks that registration, removal and disposal occur in order and verifies the [optional inspector bar](https://github.com/WebKit/WebKit/blob/b121d4faa6d8fcfe4e477df3c6ec40d792934175/Tools/TestWebKitAPI/Helpers/mac/AppKitSPI.h#L104) is specific to one window. The overlay stores an assigned bar and leaves rendering to the caller.
- AppKit keeps the last presented buffer while a visible window is being resized. The readiness callback balances the flush hold. There is no live frame to hold on a hidden window. See the [open WebKit caller](https://github.com/darlinghq/darling-webkit/blob/5dd3f912c2337f4e64a07e95fc2a0950d3f9c334/Source/WebKit/UIProcess/API/mac/WKWebViewMac.mm#L153) and the [completion path](https://github.com/darlinghq/darling-webkit/blob/5dd3f912c2337f4e64a07e95fc2a0950d3f9c334/Source/WebKit/UIProcess/API/Cocoa/WKWebView.mm#L2088). The check covers a missing snapshot, multiple holds, repeated completion and cancellation.
- Thread suspension uses the reserved Darling signal. The guest handler must run before Linux restarts a blocking call. The loop checks cover a suspended lock waiter and a suspended pipe reader. Absolute futex deadlines are preserved. Socket interruptions and relative timed waits can still return EINTR.
- ARM64 compact unwinding accounts for the [Swift async context marker](https://reviews.llvm.org/D95044) on a saved frame pointer. The test uses Clang to emit the marker, checks that the saved register remains visible and verifies that stepping through the caller restores an untagged stack pointer. A separate Objective-C test throws and catches a typed exception. Linking empty input sections previously produced conflicting compact-unwind entries for the raise function.
- [MapKit](https://developer.apple.com/documentation/mapkit/mkgeocodingrequest) forward and reverse requests use an offline set of representative cities derived from IANA zone.tab. The tests cover region filtering, no match and cancellation. The index has no street, building or landmark data.
- The [SwiftUI](https://developer.apple.com/documentation/swiftui/view/focuseffectdisabled(_:)) build uses the shared accessibility, focus, hover and window activation overlays. The test constructs modifiers and checks environment state. Rendering and assistive technology still need separate tests.
- [Vision](https://developer.apple.com/documentation/vision/detectbarcodesrequest) handles QR codes through quirc. Other barcode formats are unsupported. PNG and TIFF decode through the guest libraries. TIFFFields.S adapts the output pointer arguments of the two getters called by Cocotron's Onyx2D/O2TIFFImageDirectory.m. Other variadic host functions are outside that adapter. JPEG-compressed TIFF is disabled.
- Local [URLSession data tasks](https://developer.apple.com/documentation/foundation/urlsessiondatatask) use the [Darling transport thread](https://github.com/darlinghq/darling-cfnetwork/blob/6404eb3abbeeabee270c5d279a091d0ede8c4621/src/URL/NSCFURLSession.m#L874) and its existing response disposition, cancellation, delivery and completion methods. The overlay supports direct GET requests for regular local files with common web MIME types. It excludes remote hosts and redirects. A large file can occupy the transport thread until its read finishes. The build re-exports each original architecture separately because a translated app can use native Intel WebKit helpers. Both architectures check file transfers, rejection by the delegate and error cases. The web check requires a mapped ARM64 window whose document title changes via an external JavaScript file.
- The ARM64 Wayland overlay uses [WebKit software snapshots](https://developer.apple.com/documentation/webkit/wkwebview/takesnapshot(with:completionhandler:)) to present page content when the guest has no remote layer display. Only one request per visible view can be outstanding. The presentation view ignores hit testing. Set `MACNCHEEZ_WEBKIT_SOFTWARE_PRESENTATION=0` to disable it or `1` to enable it on another backend. Software snapshots can omit video and accelerated content and cannot reproduce every native layer order. An opaque web view that fills the presentation view can use a direct CoreGraphics bitmap copy. The web check observes three bands on the headless display to verify orientation and channel order. The frame timer includes WebKit rendering time in its 33 ms budget.
- Visible software views use a timer if the compositor fails to deliver [animation frame callbacks](https://html.spec.whatwg.org/multipage/imagebitmap-and-animations.html#run-the-animation-frame-callbacks) for 67 ms. The timer cancels the outstanding native request before delivery. A second check handles stalled [document animations](https://www.w3.org/TR/web-animations-1/#finishing-an-animation) when their initial play task never starts or their clock runs beyond the end without applying the final keyframe. It skips paused, reverse and non-document timelines. This fallback is slower than a working native display link. The web check requires a nested frame request, cancellation, a completed opacity animation and the resulting pixels.
- Optional experiment `./build-animation` stores the [preferred frame rate range](https://developer.apple.com/documentation/quartzcore/caanimation/preferredframeraterange) and WebKit's [32-bit reason](https://github.com/darlinghq/darling-webkit/blob/5dd3f912c2337f4e64a07e95fc2a0950d3f9c334/Source/WebCore/PAL/pal/spi/cocoa/QuartzCoreSPI.h#L261-L268) per animation. Run this only on a separate test clone. It does not change display refresh policy or implement layer timing inheritance. WebKit can still discard a layer transaction at `setInheritsTiming:`.
- In WebKit builds without HTML audio and video, a [document-start script](https://developer.apple.com/documentation/webkit/wkusercontentcontroller/adduserscript(_:)) handles [unsupported media sources](https://html.spec.whatwg.org/multipage/media.html#dedicated-media-source-failure-steps). The web check verifies the load and error events, network state and rejected play promise for an unsupported `src`. The fallback does not decode media or implement source selection from child elements. It leaves existing playback implementations in place.
- [WebKit mouse dispatch](https://github.com/darlinghq/darling-webkit/blob/5dd3f912c2337f4e64a07e95fc2a0950d3f9c334/Source/WebKit/Shared/mac/WebEventFactory.mm#L84) uses the [menu type](https://github.com/darlinghq/darling-webkit/blob/5dd3f912c2337f4e64a07e95fc2a0950d3f9c334/Source/WebCore/PAL/pal/spi/mac/NSMenuSPI.h#L42) and respects active AppKit cursor rectangles. The approved interpretation maps secondary and Control-primary presses to context clicks. The `web --pointer` check requires both gestures and an ordinary primary press to reach the page.
- [WebKit key event redispatch](https://github.com/darlinghq/darling-webkit/blob/5dd3f912c2337f4e64a07e95fc2a0950d3f9c334/Source/WebKit/UIProcess/mac/WebViewImpl.mm#L5222) restores AppKit's current event under the application lock. The detach check verifies replacement and restoration. Run `../../arm64/check-guest web --input` for focused keyboard input on the private display.
- [Text input contexts](https://developer.apple.com/documentation/appkit/nstextinputcontext/allowedinputsourcelocales) copy the optional list of locales for each context and allow clearing it. The guest still has a single keyboard input source. This does not switch the host layout.
- [WebKit](https://developer.apple.com/documentation/webkit/wkwebview) async calls forward to the guest Objective-C web view. The check covers the optional PDF rectangle. JavaScript and PDF output depend on the underlying browser implementation.
- [XPC](https://developer.apple.com/documentation/xpc/xpcsession) uses guest libxpc connections, Mach services and replies. The Codable envelope is private to peers using this overlay. Interoperation with Apple's message encoder and access to Apple system services are unverified.
- The guest font stack uses the configured guest font directories. The FreeType Project supplies FreeType under the FreeType License. See the [third-party notices](../../../../../THIRD-PARTY-NOTICES.md).

These checks establish individual contracts. They do not establish end-to-end support for any particular app.

## Provenance

The compatibility work follows the public framework references linked above, the pinned Swift overlays, the Darling guest headers and the open-source Cocotron image reader. The installed third-party app's imports and launch errors helped identify missing contracts. The tests use independently generated fixtures and isolated guest processes. No third-party app code or Apple framework binary is included.
