# x86-64 guest framework builds

This branch builds selected frameworks against a private Darling installation at revision fdb097292dcbbd89ac3bfc3816b2846006d3a406. The AVFAudio sink and CoreMedia byte replacement also participate in the corresponding CMake targets. The small build uses the same sources with public ABI declarations in place of a full SDK. It requires a disposable, unprivileged x86-64 runtime. Do not point it at a system installation.

## Build

On CachyOS (rolling x86-64), use Bash, Clang, LLD, LLVM, GNU coreutils and [the Swift 6.3.3 Linux toolchain](https://download.swift.org/swift-6.3.3-release/debian12/swift-6.3.3-RELEASE/swift-6.3.3-RELEASE-debian12.tar.gz). Extract the Debian 12 x86-64 Swift distribution with its top directory removed under `build/swift633`. Initialize Darling’s pinned Swift submodules with `git -C darling-src submodule update --init src/external/swift src/external/swift-foundation`. The build expects `build/swift633/usr/bin/swift-frontend`. Keep toolchain files outside Git. The compiler builds macOS 26 objects against the Swift interfaces in the submodule. The guest supplies the runtime, including ICU for internationalized hostnames.

From the directory containing `runtime/opt/darling`, `build`, a private `./darling` launcher and an idempotent `./stop`, invoke `darling-src/tools/guest-overlays/build.sh`. The launcher must run the same prefix for guest execution and shutdown. Keep the saved originals in `build/*.original` paired with their nightly. The script reexports those guest libraries and installs only in this prefix. A new nightly needs a clean prefix and cache.

Run the binaries `build/test-{intents,url,pipe,archive,application,sink,sample,log}` with the private launcher's exec command. The additional `build/test-signing` takes three arguments in guest paths and strings, in order.

1. Path to an unmodified signed application bundle.
2. Expected signing identifier of the bundle.
3. Path to the unsigned test-sample executable.

The session test takes the HTTP URL of a loopback server returning the ten bytes `async-test`. It also exercises an unsupported scheme locally. The test only checks transfer and error reporting. Cancellation and per-task delegate behavior still need separate tests.

The signed test checks identifier equality, rejection of a different identifier and team, and refusal of unsupported or duplicated constraints. The unsigned test requires signature validation to fail. The tests never read user logs or start a microphone.

## Scope and provenance

The implementations follow public [Core Media](https://developer.apple.com/documentation/coremedia), [AVFAudio](https://developer.apple.com/documentation/avfaudio/avaudiosinknode), [Foundation](https://developer.apple.com/documentation/foundation/urlcomponents), [OSLog](https://developer.apple.com/documentation/oslog/oslogstore), [Intents](https://developer.apple.com/documentation/intents/ininteraction), [Security](https://developer.apple.com/documentation/security) and [code requirement](https://developer.apple.com/documentation/lightweightcoderequirements) API contracts. ABI checks use [Swift calling conventions](https://github.com/swiftlang/swift/blob/main/docs/ABI/CallingConvention.rst), compiler output for independent examples and guest exports. A third-party desktop application's dynamic imports and loader diagnostics identified missing public APIs. No application code or bundled framework is included.

Support is partial. Signing and team constraints use Darling Security for signature verification and identity fields. Code directory hashes, validation categories, launch constraints and enforcing a constraint during process creation are unavailable. The static validation test does not exercise a running process. The sink delivers borrowed buffers but lacks a capture graph. Siri service operations return an unsupported error. The log adapter materializes a filtered snapshot. Media slices share storage and preserve source indices. The reference tests cover equal-length byte replacement, short destinations, nested slices, invalid ranges, identity, lifetime and time conversion. Other frameworks and a full multi-architecture CMake build remain untested.

Predicate compilation uses the declarations of the pinned swift-foundation submodule as non-primary inputs. Its existing metadata and string comparison implementations are resolved from the nightly Foundation runtime. The guest tests exercise value expressions, ordering, case-insensitive comparison and both positive and negative containment.

The audio application test exercises a mute handler that accepts and then rejects a state change. It also checks denial in a command-line process with no microphone usage description. Permission decisions are process-local. Only an explicit alternate-button response can signal consent. The interactive alert, audio hardware, caller-side muting, Bluetooth gestures, persistent consent and mute notifications have not been verified. This is not a Linux device access control mechanism.

The file-path, archive and data transfer sources use type information from the Swift submodule's Foundation overlay. No copies of upstream Swift source files are built into the patch. The keyed-archive test uses only an in-memory archive created in the test. The tests do not need an account or credentials.
