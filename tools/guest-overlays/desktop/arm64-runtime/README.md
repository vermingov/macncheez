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
