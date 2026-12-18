# Apple Silicon guest loader on x86-64 Linux

This builds a private Mach-O loader and Dynarmic CPU translator. The separate [ARM64 stage](../arm64-runtime/) keeps the primary Intel runtime intact. Use a fresh stage with no running applications. The build targets the December 15, 2026 nightly at `fdb097292d`. Its server RPC definitions must match the installed server. The ARM64 backend, VM and typed host calls come from fork revision `340818dcc0`. The loader keeps the nightly server interface and launch checks.

## Prerequisites

Use a checkout containing both commits and a matching, configured Darling build with the generated RPC wrappers, signal header and configuration header. Set `DARLING_SRC` and `DARLING_BUILD` to those source and build directories. Set `MACNCHEEZ_ROOT` to your own installation root containing `runtime/opt/darling`. Run the following commands from this directory.

The build uses Bash, GNU coreutils, Git, tar, patch, Clang with C++20, CMake, Ninja, pkg-config, fmt, Boost headers and FFmpeg development libraries. The Darling build also searches for its font, image, D-Bus and X11 dependencies. The checks use LLVM tools including ld64.lld and llvm-lipo, Bubblewrap with user namespaces and dbus-run-session. The optional display bridge requires the Wayland client library and development headers, wayland-scanner, stable xdg-shell XML from wayland-protocols and development headers and runtimes for libxkbcommon and libpulse. The layout test uses the Danish definitions from xkeyboard-config. Both the Wayland and window checks require Sway and swaymsg in the installation's desktop-bin directory or /usr/bin.

Use an existing checkout of [Darling's Dynarmic fork](https://github.com/darlinghq/dynarmic) at the pinned revision or prepare a separate checkout as follows.

```sh
export DYNARMIC_SOURCE_DIR="$MACNCHEEZ_ROOT/build/dynarmic"
git clone --no-checkout https://github.com/darlinghq/dynarmic.git "$DYNARMIC_SOURCE_DIR"
git -C "$DYNARMIC_SOURCE_DIR" checkout --detach c67ac6f4017c57b5c92beb63ac1bfdd32a15cb30
git -C "$DYNARMIC_SOURCE_DIR" submodule update --init -- externals/{mcl,robin-map,xbyak,zycore,zydis}
```

## Build, install and check

```sh
export MACNCHEEZ_ARM64_BUILD="$MACNCHEEZ_ROOT/build/arm64-loader"
export MACNCHEEZ_ARM64_RUNTIME="$MACNCHEEZ_ROOT/runtime-arm64"
../arm64-runtime/stage
./build-loader -DMACNCHEEZ_ARM64_WAYLAND=ON
./install-loader
../arm64-runtime/build-contracts
./check-guest foundation
./check-guest wayland
./check-guest window
```

Skip the staging step if you already created the separate stage. For CPU translation without the experimental Wayland client bridge, omit the CMake option and the Wayland check. The bridge defaults to off. For each new build choose a fresh build directory. Use `CMAKE_BUILD_PARALLEL_LEVEL` to change the default of three parallel jobs. For private Boost headers pass `-DBoost_INCLUDE_DIR=/absolute/path/to/include` to build-loader. It runs the translator, VM and host-library tests with assertions enabled and records checksums of the tested binaries. Installation verifies them and replaces the two loader copies and the translation library inside the stage.

### Test a loader without cloning the runtime

After building the loader, use a temporary directory on a verified tmpfs mount. The following example tests a matching loader and translator against an existing stage. It requires Bubblewrap with read-only overlay support. Both input directories remain read-only in the test. A failed mount stops the test. There is no copy fallback in the test launcher.

```sh
(
    set -eu
    test "$(findmnt -T /tmp -no FSTYPE)" = tmpfs
    layer=$(mktemp -d /tmp/mnc-test.XXXXXXXX)
    trap 'rm -rf -- "$layer"' EXIT
    rt=$layer/opt/darling/libexec/darling
    obj=$MACNCHEEZ_ARM64_BUILD/build/src/startup/mldr
    mkdir -p "$rt/bin" "$rt/usr/libexec/darling" "$rt/lib"
    install -m755 "$obj/mldr" "$rt/bin/mldr"
    ln "$rt/bin/mldr" "$rt/usr/libexec/darling/mldr"
    install -m755 "$obj/emu/arm64/libdarling-dynarmic.so" "$rt/lib/"
    TMPDIR=/tmp MACNCHEEZ_ARM64_TEST_LAYER="$layer" ./check-guest foundation
)
```

### Optional x86-64 dispatch optimization

Add `-DMACNCHEEZ_ARM64_FAST_DISPATCH=ON` to the build command to test accelerated indirect branches and returns on x86-64 hosts. This is off by default. The build patches a private copy of the pinned Dynarmic emitter, leaving its checkout unchanged. Both paths check the pending halt reason before chaining to translated code so that signals can interrupt a guest loop. The translator test interrupts loops using both `br` and `ret` and has a 20-second timeout. To compare with the baseline, build without this option in a separate directory.

With this option the translator can continue past two conditional branches per block. A taken branch leaves the block at that instruction. A fallthrough can reuse the current translation. The CPU test checks the state at both exits, partial invalidation of the fallthrough, a faulting load and a branch at the last executable instruction of a page.

## Test coverage and limits

The translator handles [FJCVTZS](https://www.scs.stanford.edu/~zyedidia/arm64/fjcvtzs.html) for the ordinary nontrapping floating-point modes between execution blocks. This avoids entering the guest signal handler for every JavaScript conversion. Trapping and alternate FP modes keep the existing exception path. The CPU test covers both zero signs, subnormals with and without flushing, fractional values, signed limits, wraparound, NaN, infinity, the zero destination register and cumulative status flags.

For private Linux x86-64 code caches, Dynarmic changes page permissions during translation only for the append area, the remaining constant pool and any existing branches to the new block. Completed code on other pages stays executable. The translator restores read and execute permissions before dispatch and keeps its original path for cache invalidation. The CPU test links hundreds of branches to one target, replaces the target and checks each branch again.

The private x86-64 emitter leaves the constant pool read-only until a block needs to append a new value. The first insertion switches the remaining pool pages to writable and non-executable. The emitter restores read and execute permissions before dispatch. Lookups that reuse existing values need no protection changes. Branches in the current append page already have the required permissions. For a branch spanning two pages, only the part before the append page needs an additional permission change. The CPU test emits new and repeated byte patterns on two guest CPUs and invalidates their code before reusing the addresses.

Each translated thread keeps a 16 KiB table of candidate mapping indices for recent pages. For a nonempty span contained in a single hinted mapping, the translator checks both bounds and the current permissions directly under the page lock. Misses, empty spans and requests spanning multiple mappings still use the full range check. Indices above 65,535 use the normal binary search. Each single-page load, store or exchange holds one of 16 mutexes selected by page number while it checks permissions and accesses memory. Mapping changes, cross-page copies and operations with multiple outputs acquire all 16 in order. This lets unrelated threads access different pages concurrently while protecting the mapping table and keeping overlapping copies serialized. The VM test exercises index reuse across address spaces, indices wider than the table entries, gaps, cross-region accesses and concurrent copies during protection changes.

The translator copies common scalar and 128-bit vector widths with constant-size memcpy so unaligned accesses stay valid. For the page locks, uncontended access uses an atomic acquire and release. A contending thread spins briefly before waiting on a process-private [Linux futex](https://man7.org/linux/man-pages/man2/futex.2.html). A thread that slept preserves the wakeup chain for other waiters. Forked children reset all page locks. The VM test also runs eight workers on one page, checking unaligned copies, adjacent bytes and preservation of errno.

When an uncontended read or write of at most 16 bytes starts at least 16 bytes before the end of a page, the stripe owner can release with a single atomic store. The owner still verifies bounds and permissions under the lock. A contender can only wait on this short state with a timeout. It must retry acquisition after waking. Long operations and contended acquisitions keep the existing futex wake chain. The VM test races overlapping 16 and 32 byte copies on eight threads to check the transition between lock states.

Each check compiles an ARM64-only executable and uses a temporary prefix isolated from host profiles, display sockets and network access. The Foundation check constructs and validates an NSString. The window check requires both a visible NSWindow and a matching mapped window in the private headless compositor.

The Wayland check uses the generated build tree's loader headers and calls [libwayland-client](https://wayland.freedesktop.org/docs/html/apb.html) through the guest ELF call table. It connects to a private compositor, completes real display and event queue round trips, cancels and resumes reading, assigns a queue through a proxy wrapper, and checks invalid, stale and cross-display handles. The bridge resolves only selected typed functions and passes opaque tokens to the guest. The [dlerror](https://man7.org/linux/man-pages/man3/dlerror.3p.html) bridge reports missing libraries and symbols to the calling guest thread using read-only guest memory. It clears each diagnostic after retrieval.

The bridge uses host protocol descriptions to check request types and copy arguments. It transports registry events, xdg-shell configure events and other supported messages to the guest with synchronous callbacks. Only globals the bridge can bind are advertised. Guest handles and user data remain separate from host addresses.

`./check-guest wayland` also tests the Danish keyboard layout, modifier changes, UTF-8 conversion, callbacks that release their own proxy and a real xdg-shell window. The ARM64 guest submits a shared-memory buffer and waits for the private Sway compositor to report a mapped window before releasing the buffer. This test runs without AppKit. The check binds a real seat and tests constructor validation and release. It uses synthetic XKB state for layout checks.

Run `./check-guest web --input` to test keyboard focus, keymap transfer and key delivery through AppKit and WebKit. It needs wayland-scanner, Wayland client and xkbcommon development files, and the Cocotron test sources. The keyboard fixture runs inside the private compositor. A key must reach the page and trigger a visible color change. Run `./check-guest web --pointer` to also send primary, secondary and Control-primary clicks. The page must observe both context-menu events. Set `VIRTUAL_POINTER_XML` to `wlr-virtual-pointer-unstable-v1.xml` if wlr-protocols is outside the default location. Touch delivery, clipboard and EGL windows remain unsupported.

With the [ARM64 framework experiments](../arm64-runtime/services/) installed in a disposable Spaces stage, `./check-guest window` launches NSApplication and presents an NSWindow to the private compositor. The ARM64 Wayland check includes a frame callback created by a version 4 surface, including inherited proxy versions. The loader, VM, typed host calls, Foundation and display checks passed on x86-64 CachyOS rolling. An isolated window does not establish full app compatibility.

The guest event loop uses Linux [pselect6](https://man7.org/linux/man-pages/man2/select.2.html), [ppoll](https://man7.org/linux/man-pages/man2/poll.2.html), [timerfd](https://man7.org/linux/man-pages/man2/timerfd_create.2.html) and [monotonic sleep](https://man7.org/linux/man-pages/man2/clock_nanosleep.2.html). The loader copies timeout and descriptor data across the VM boundary. [Masked futex waits](https://man7.org/linux/man-pages/man2/FUTEX_WAIT_BITSET.2const.html) use absolute deadlines. A pending mapping change interrupts registered waiters before releasing the mapping. The [message copy](https://man7.org/linux/man-pages/man2/process_vm_readv.2.html) for Mach queues is limited to the caller's own guest mappings.

The [Spaces checks](../arm64-runtime/spaces/) exercise the file operations used to save guest symbolic shortcut preferences. The translator uses the AArch64 Linux syscall numbers in `asm-generic/unistd.h`, copies paths via the guest VM and propagates host errors from [file synchronization](https://man7.org/linux/man-pages/man2/fsync.2.html) and [atomic rename](https://man7.org/linux/man-pages/man2/rename.2.html). Run these checks against the separate framework clone.

The ARM64 bridge forwards [hard links](https://man7.org/linux/man-pages/man2/link.2.html) with the guest’s directory descriptors. The start test checks matching device and inode numbers, preserves an existing destination and verifies that the surviving name sees writes after unlink.

The VM accepts [read-ahead advice](https://man7.org/linux/man-pages/man2/madvise.2.html) on guest mappings. It checks the complete page range before forwarding normal, random, sequential and will-need hints. The ARM64 VM test checks that these hints preserve fork exclusions. The guest check reads a small file through a private mapping after closing the descriptor.

The translator forwards [utimensat](https://man7.org/linux/man-pages/man2/utimensat.2.html) and [statx](https://man7.org/linux/man-pages/man2/statx.2.html) on Linux hosts with the statx UAPI. The file test covers changing times by name and by descriptor, then reading metadata after unlink.

The Linux process interface supplies [parent process IDs](https://man7.org/linux/man-pages/man2/getpid.2.html), [host kernel information](https://man7.org/linux/man-pages/man2/uname.2.html) and the calling thread’s [name](https://man7.org/linux/man-pages/man2/PR_SET_NAME.2const.html). The thread name is limited to 15 bytes plus a terminator. Other prctl operations remain unsupported.

The ARM64 loader implements both Linux [nanosleep](https://man7.org/linux/man-pages/man2/nanosleep.2.html) and clock-based sleeps. [CPU affinity queries](https://man7.org/linux/man-pages/man2/sched_getaffinity.2.html) return the Linux mask and byte count for the selected thread. The scheduler check in `check-loop` tests the raw guest ABI, including failures and a short relative sleep.

The ARM64 loader forwards [chdir and fchdir](https://man7.org/linux/man-pages/man2/chdir.2.html) after guest path resolution. Run `../arm64-runtime/services/check-loop` to check failed directory changes, restore a directory by descriptor and start a child with its own working directory.

### Guest workspace and audio checks

After building the [ARM64 services](../arm64-runtime/services/) with `build-window`, run `./check-guest workspace` and `./check-guest audio`. The workspace test checks stable snapshots and observes a child start and exit. It holds the child on a pipe until the parent observes it.

Run `./check-guest launch` to exercise [application lookup](https://developer.apple.com/documentation/appkit/nsworkspace/urlforapplication(withbundleidentifier:)) and [launch](https://developer.apple.com/documentation/appkit/nsworkspace/openapplication(at:configuration:completionhandler:)) from an ARM64 client in a fresh guest. This requires TextEdit in the runtime. The check verifies the returned process and waits for a TextEdit window on the private display.

The display bridge also handles [PulseAudio property lists](https://www.freedesktop.org/software/pulseaudio/doxygen/proplist_8h.html) and creation of unconnected [contexts](https://www.freedesktop.org/software/pulseaudio/doxygen/context_8h.html) using a native main loop. Guest code may pass the opaque loop API token to context creation. It cannot dereference a host callback table. Context creation with a guest-provided main loop fails cleanly. The audio test checks that CoreAudio can enumerate devices in isolation. Entries can include the guest's default placeholders. Server connections, streaming and input devices are unverified and require more callback translation.

## Provenance

The bridge follows the [Wayland protocol](https://wayland.freedesktop.org/docs/html/apa.html), [client API](https://wayland.freedesktop.org/docs/html/apb.html), installed xdg-shell XML, [XKB keymap](https://xkbcommon.org/doc/current/group__components.html) and [keyboard state](https://xkbcommon.org/doc/current/group__state.html) contracts. Build-time generated protocol data stays in the build tree. Tests use the existing open-source guest runtime and isolated Linux compositor.

The Linux AArch64 syscall bridge also implements [statfs and fstatfs](https://man7.org/linux/man-pages/man2/statfs.2.html) with the same guest layout, including the host volume flags. The check-loop test looks up a writable guest directory by path, open descriptor and Foundation URL. A third-party launch test identified failed Linux syscall numbers and a volume lookup error. The fixes follow the Linux contracts linked above.

For socket-backed kqueue filters, the bridge supports the [integer socket options](https://man7.org/linux/man-pages/man7/socket.7.html) SO_ACCEPTCONN, SO_TYPE, SO_ERROR, SO_SNDBUF and SO_RCVBUF with the [getsockopt](https://man7.org/linux/man-pages/man2/getsockopt.2.html) input and output length contract. The regression test registers a Unix socket pair with EVFILT_READ and verifies a one-byte readiness notification.

## Offscreen graphics

Build with EGL and desktop OpenGL development headers, Python 3 and the existing Wayland dependencies. The translator uses the host EGL and GL libraries at runtime. Run `../arm64-runtime/services/check-graphics` from this directory in a disposable stage. The first check creates a real [surfaceless display](https://github.com/KhronosGroup/EGL-Registry/blob/main/extensions/MESA/EGL_MESA_platform_surfaceless.txt), binds a pbuffer, clears it and reads back a pixel. The second uses the guest [CGL API](https://developer.apple.com/library/archive/documentation/GraphicsImaging/Conceptual/OpenGL-MacProgGuide/opengl_general/opengl_gen_tasks.html) to select a pixel format and query the renderer's GL version.

Each EGL handle belongs to a process-local table. Configs, contexts and surfaces are keyed by display. Procedure lookup returns only guest call stubs. The GL table uses scalar signatures from the pinned Darling source. Strings, selected integer state queries and tightly packed RGBA8 reads have separate marshalling. The supported subset does not include arbitrary GL pointers, shader uploads, shared textures, EGL window surfaces or Wayland EGL subwindows. The existing software compositor can still present ordinary windows. Applications can require further graphics APIs.

Local IPC supports [socket address binding](https://man7.org/linux/man-pages/man2/bind.2.html), listening, [accept and accept4](https://man7.org/linux/man-pages/man2/accept.2.html), address queries and half-close. The bridge also handles SO_OOBINLINE, which [libuv](https://github.com/libuv/libuv/blob/v1.x/src/unix/stream.c#L426) enables on Darwin when opening streams. The guest socket check exercises Unix stream sockets, a close-on-exec toggle, nonblocking I/O and data transfer. The guest FSEvents check creates a disposable directory and requires the named file's creation event. Its underlying [inotify](https://man7.org/linux/man-pages/man7/inotify.7.html) watches use the same path translation and permissions as guest filesystem calls.

Guest processors share one address space and keep separate translation caches. An AArch64 IC IVAU instruction now retires the affected line on every processor in that address space. IC IALLUIS clears the shared domain and IC IALLU clears the issuing processor. The regression test changes a previously executed instruction, publishes the change on one processor, then executes an ISB and the new instruction on another. See [Arm's multithreaded code publication example](https://developer.arm.com/community/arm-community-blogs/b/architectures-and-processors-blog/posts/caches-self-modifying-code-working-with-threads).

The AArch64 syscall bridge supports POSIX [record locking](https://man7.org/linux/man-pages/man2/fcntl_locking.2.html) on the guest's descriptors. Darling converts the Darwin structure to the Linux LP64 layout before the call. The translator checks that layout, copies in the lock and copies the result of F_GETLK back to guest memory. The two-process check verifies contention, range reporting and release on child exit.

The translator forwards [fchmod](https://man7.org/linux/man-pages/man2/fchmod.2.html) on the open guest descriptor and [sched_yield](https://man7.org/linux/man-pages/man2/sched_yield.2.html) on the calling thread. The permissions check changes owner access on an unlinked temporary file, verifies both modes with fstat and requires EBADF after close.
