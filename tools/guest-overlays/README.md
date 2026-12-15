# x86-64 guest framework builds

This branch builds selected frameworks against a private Darling installation at revision fdb097292dcbbd89ac3bfc3816b2846006d3a406. The AVFAudio sink and CoreMedia byte replacement also participate in the corresponding CMake targets. The small build uses the same sources with public ABI declarations in place of a full SDK. It requires a disposable, unprivileged x86-64 runtime. Do not point it at a system installation.

## Build

On CachyOS (rolling x86-64), use Bash, Clang, LLD, LLVM, GNU coreutils and [the Swift 6.3.3 Linux toolchain](https://download.swift.org/swift-6.3.3-release/debian12/swift-6.3.3-RELEASE/swift-6.3.3-RELEASE-debian12.tar.gz). Extract the Debian 12 x86-64 Swift distribution with its top directory removed under `build/swift633`. Initialize Darling’s pinned Swift submodule with `git -C darling-src submodule update --init src/external/swift`. The build expects `build/swift633/usr/bin/swift-frontend`. Keep toolchain files outside Git. The compiler builds macOS 26 objects against the Swift interfaces in the submodule. The guest supplies the runtime, including ICU for internationalized hostnames.

From the directory containing `runtime/opt/darling`, `build`, a private `./darling` launcher and an idempotent `./stop`, invoke `darling-src/tools/guest-overlays/build.sh`. The launcher must run the same prefix for guest execution and shutdown. Keep the saved originals in `build/*.original` paired with their nightly. The script reexports those guest libraries and installs only in this prefix. A new nightly needs a clean prefix and cache.

Run the binaries `build/test-{intents,url,sink,sample,log}` with the private launcher's exec command. The additional `build/test-signing` takes three arguments in guest paths and strings, in order.

1. Path to an unmodified signed application bundle.
2. Expected signing identifier of the bundle.
3. Path to the unsigned test-sample executable.

The signed test checks identifier equality, rejection of a different identifier and team, and refusal of unsupported or duplicated constraints. The unsigned test requires signature validation to fail. The tests never read user logs or start a microphone.

## Scope and provenance

The implementations follow public [Core Media](https://developer.apple.com/documentation/coremedia), [AVFAudio](https://developer.apple.com/documentation/avfaudio/avaudiosinknode), [Foundation](https://developer.apple.com/documentation/foundation/urlcomponents), [OSLog](https://developer.apple.com/documentation/oslog/oslogstore), [Intents](https://developer.apple.com/documentation/intents/ininteraction), [Security](https://developer.apple.com/documentation/security) and [code requirement](https://developer.apple.com/documentation/lightweightcoderequirements) API contracts. ABI checks use [Swift calling conventions](https://github.com/swiftlang/swift/blob/main/docs/ABI/CallingConvention.rst), compiler output for independent examples and guest exports. A third-party desktop application's dynamic imports and loader diagnostics identified missing public APIs. No application code or bundled framework is included.

Support is partial. Signing and team constraints use Darling Security for signature verification and identity fields. Code directory hashes, validation categories, launch constraints and enforcing a constraint during process creation are unavailable. The static validation test does not exercise a running process. The sink delivers borrowed buffers but lacks a capture graph. Siri service operations return an unsupported error. The log adapter materializes a filtered snapshot. Media slices share storage and preserve source indices. The reference tests cover equal-length byte replacement, short destinations, nested slices, invalid ranges, identity, lifetime and time conversion. Other frameworks and a full multi-architecture CMake build remain untested.
