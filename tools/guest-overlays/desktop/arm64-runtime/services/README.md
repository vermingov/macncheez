# ARM64 framework experiments

Use a fresh [Spaces stage](../spaces/) with the [ARM64 translator](../../arm64/) from this revision. The scripts change that disposable runtime in place. Keep its absolute path in `MACNCHEEZ_ARM64_RUNTIME` and the matching build directory in `MACNCHEEZ_ARM64_BUILD`. Close guest processes before rebuilding. These scripts do not install into the desktop's production runtime.

## Build and verification

Use the configured Darling tree, headers, Swift 6.3.3 toolchain and environment from the parent build. Install Meson, Ninja, CMake, Clang, LLVM tools, gperf, pkg-config, Expat headers, tzdata, qrencode and ImageMagick. Use a recent Wayland compositor with wl_compositor version 4 or later. Each checkout below is separate from the fork. The build scripts verify the source revisions. Keep the sources clean.

```sh
parent=$(dirname "$MACNCHEEZ_ARM64_RUNTIME")
git clone --depth 1 --branch v1.3.1 https://github.com/madler/zlib.git "$parent/zlib"
git clone --depth 1 --branch v1.6.59 https://github.com/pnggroup/libpng.git "$parent/png"
git clone --depth 1 --branch v4.7.2 https://gitlab.com/libtiff/libtiff.git "$parent/tiff"
git clone --depth 1 --branch VER-2-13-3 https://github.com/freetype/freetype.git "$parent/freetype"
git clone --depth 1 --branch 2.16.0 https://gitlab.freedesktop.org/fontconfig/fontconfig.git "$parent/fontconfig"
git clone https://github.com/darlinghq/darling-libunwind.git "$parent/unwind"
git -C "$parent/unwind" checkout --detach dc0d2ed79370de632b6ef56e3719dc2b355dadf8
git clone https://github.com/dlbeer/quirc.git "$parent/quirc"
git -C "$parent/quirc" checkout --detach 92ebeb5430247769c13c7836e6855fd75b75c850

./check-loop && ./build-unwind
./build-png && ./build-tiff && ./build-fonts
./build && ./build-ui && ./build-vision && ./build-web && ./build-xpc
../../arm64/check-guest wayland
../../arm64/check-guest registry
../../arm64/check-guest window
../../arm64/check-guest spaces
```

The window check starts a private Sway compositor and requires both an AppKit visibility result and a mapped window. The XPC check uses guest launchd and a separate service process. The Vision fixture decodes the same QR payload through CGImage and two file formats. No account or network is needed for these checks after fetching sources.

## Coverage and limitations

- Thread suspension uses the reserved Darling signal. The guest handler must run before Linux restarts a blocking call. The loop checks cover a suspended lock waiter and a suspended pipe reader. Absolute futex deadlines are preserved. Socket interruptions and relative timed waits can still return EINTR.
- ARM64 compact unwinding accounts for the [Swift async context marker](https://reviews.llvm.org/D95044) on a saved frame pointer. The test uses Clang to emit the marker, checks that the saved register remains visible and verifies that stepping through the caller restores an untagged stack pointer. A separate Objective-C test throws and catches a typed exception. Linking empty input sections previously produced conflicting compact-unwind entries for the raise function.
- [MapKit](https://developer.apple.com/documentation/mapkit/mkgeocodingrequest) forward and reverse requests use an offline set of representative cities derived from IANA zone.tab. The tests cover region filtering, no match and cancellation. The index has no street, building or landmark data.
- The [SwiftUI](https://developer.apple.com/documentation/swiftui/view/focuseffectdisabled(_:)) build uses the shared accessibility, focus, hover and window activation overlays. The test constructs modifiers and checks environment state. Rendering and assistive technology still need separate tests.
- [Vision](https://developer.apple.com/documentation/vision/detectbarcodesrequest) handles QR codes through quirc. Other barcode formats are unsupported. PNG and TIFF decode through the guest libraries. TIFFFields.S adapts the output pointer arguments of the two getters called by Cocotron's Onyx2D/O2TIFFImageDirectory.m. Other variadic host functions are outside that adapter. JPEG-compressed TIFF is disabled.
- [WebKit](https://developer.apple.com/documentation/webkit/wkwebview) async calls forward to the guest Objective-C web view. The check covers the optional PDF rectangle. JavaScript and PDF output depend on the underlying browser implementation.
- [XPC](https://developer.apple.com/documentation/xpc/xpcsession) uses guest libxpc connections, Mach services and replies. The Codable envelope is private to peers using this overlay. Interoperation with Apple's message encoder and access to Apple system services are unverified.
- The guest font stack uses the configured guest font directories. The FreeType Project supplies FreeType under the FreeType License. See the [third-party notices](../../../../../THIRD-PARTY-NOTICES.md).

These checks establish individual contracts. They do not establish end-to-end support for any particular app.

## Provenance

The compatibility work follows the public framework references linked above, the pinned Swift overlays, the Darling guest headers and the open-source Cocotron image reader. The installed third-party app's imports and launch errors helped identify missing contracts. The tests use independently generated fixtures and isolated guest processes. No third-party app code or Apple framework binary is included.
