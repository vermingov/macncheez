# Staged arm64 guest contracts

Start with the private x86-64 layout in [guest overlays](../../README.md), a universal guest runtime and a configured Darling SDK tree. Earlier Intel-only overlays need their matching universal backups under `$MACNCHEEZ_ROOT/build`. Initialize the pinned `src/external/cocotron` submodule in the checkout containing these scripts. The build uses Bash, coreutils, Clang, LLD, LLVM (including llvm-lipo) and the guest’s install_name_tool. The [loader build](../arm64/) has separate requirements.

Run from this directory. Set `MACNCHEEZ_ROOT` to the private installation root, `DARLING_SRC` and `DARLING_BUILD` to the configured source and build directories. Choose a new target for each staging run.

```sh
export MACNCHEEZ_ARM64_RUNTIME="$MACNCHEEZ_ROOT/runtime-arm64"
./stage
../arm64/build-loader
../arm64/install-loader
./build-contracts
```

The staging script copies the base tree using reflinks where possible, then restores arm64-capable guest libraries when earlier Intel overlays omitted the slice. The contract build replaces only the staged arm64 slices of CoreGraphics and libnetwork. It compiles the pinned Cocotron display implementation and adds two Network configuration constructors, re-exporting the rest of each library. It does not modify applications or the original Intel runtime.

The tests exercise the staged ABI and a deterministic in-memory display. They verify HTTP CONNECT, TLS option ownership, SOCKSv5 endpoints, invalid inputs, display mode changes and repeated restoration. These constructor checks do not test transport routing or imply that a client honors a proxy. No application profile or physical display is required. The helper binaries remain under `$MACNCHEEZ_ARM64_RUNTIME/contract-tests`.

Verified on x86-64 CachyOS rolling with the 20261215 multi-architecture guest, Cocotron `0ba89797a` and the Dynarmic loader. GUI support still depends on host libraries and callbacks. The three tests exercise lower-level functions independently of AppKit window creation.

## Provenance

The display code is built directly from the project’s existing open-source Cocotron submodule. The Network constructors follow Apple’s [HTTP CONNECT](https://developer.apple.com/documentation/network/nw_proxy_config_create_http_connect%28_%3A_%3A%29) and [SOCKSv5](https://developer.apple.com/documentation/network/nw_proxy_config_create_socksv5%28_%3A%29) contracts. The tests use synthetic endpoints and screens. No Apple binaries or source are included.

## Experimental frameworks

After `./build-contracts`, run `./frameworks/build` with the same environment. Use a fresh stage from these scripts. In particular, the base CoreGraphics library must be inside CoreGraphics.framework so NSBundle can find the Wayland backend. The build uses Swift 6.3.3 at `$MACNCHEEZ_ROOT/build/swift633/usr/bin/swift-frontend`, the pinned Swift and swift-foundation source submodules and the configured Darling SDK. Intel-only installations also need their original universal SwiftUI, ScreenCaptureKit, OpenAttributeGraph and swiftCoreAudio backups under `build`.

The framework installer preserves existing Intel slices when adding or replacing ARM64 code. This matters when an ARM64 app asks an Intel guest service to read its bundle. Run `../arm64/check-guest registry` with the tested runtime selected to register CoreTypes with LaunchServices in a fresh prefix, verify its database and execute an ARM64 Foundation client.

The script prints the tested runtime path. Select it for a single command with `MACNCHEEZ_ARM64_RUNTIME=/absolute/path/to/runtime ../arm64/check-guest wayland`. No app bundles, Apple SDKs or replacement operating systems are distributed. The runtime clone is for ARM64 guests. The desktop launcher still prefers the standard Intel runtime for universal apps.

- The Objective-C test checks CoreLocation distance, contact change visitors, notification keys and local MetricKit diagnostic delivery. It supplies its own events. No system collector or contact sync service is included.
- The Swift tests cover a Hann window, packed FFT, geometry transforms, property list configuration and malformed data, absent file information, weather collections and AppIntent metadata. A weather source must be explicitly supplied. No Siri, Shortcuts or remote forecast service is registered.
- The graphics tests check rectangle decoding and curve flattening. A disconnected guest receives no desktop session or input monitoring permission.
- Additional overlays extend locale, URL and file metadata, WebSocket, animation and text input support. Test coverage is partial. An exported symbol alone cannot establish ABI or application compatibility.

The [Spaces overlay](spaces/) builds on this stage and adds ARM64 CoreGraphics, SkyLight and ColorSync support for guest displays and windows. Its isolated tests also exercise symbolic shortcut persistence. Raycast 2.18 still stops before opening a window. See the overlay notes for the default and experimental configurations.

### Framework references

The public imports of a third-party application were inspected to identify missing framework entry points, including rectangle decoding, diagnostic subscriptions and intent parameters. The tests supply independent synthetic inputs. These implementations use the project's open-source guest frameworks, public API documentation and standalone tests. Relevant contracts include [AppIntent](https://developer.apple.com/documentation/appintents/appintent), [AppValue](https://developer.apple.com/documentation/appintents/appvalue), [WeatherService](https://developer.apple.com/documentation/weatherkit/weatherservice), [MXMetricManager](https://developer.apple.com/documentation/metrickit/mxmetricmanager), [Contacts change history](https://developer.apple.com/documentation/technotes/tn3149-fetching-change-history-events), [vDSP FFT](https://developer.apple.com/documentation/accelerate/vdsp/fft), [URLSessionTask progress](https://developer.apple.com/documentation/foundation/urlsessiontask/progress) and [CLDR units](https://github.com/unicode-org/cldr/blob/main/common/supplemental/units.xml). No restricted Apple implementation material was used.
