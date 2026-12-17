# Kernel and graphics changes

The queue and shader patches target the libkqueue and Indium revisions pinned by this branch.
Apply them inside the submodules before configuring a full x86-64 build.
The standalone Wayland overlay does not build these libraries.

From a clean source checkout with the submodules initialized, run

```sh
set -e
fixes="$PWD/tools/guest-overlays/runtime-fixes"
queue=src/external/libkqueue
translator=src/external/metal/deps/indium
git -C "$queue" apply --check "$fixes/queue-copyout.patch"
git -C "$translator" apply --check "$fixes/workgroup-select.patch"
git -C "$queue" apply "$fixes/queue-copyout.patch"
git -C "$translator" apply "$fixes/workgroup-select.patch"
```

Build with Metal enabled. Rebuild libsystem_kernel, Iridium and Metal with
matching headers. The two submodules will have local changes. To undo them,
use the same two apply commands with `--reverse` and rebuild.

## Queue copyout

The Linux event filters were formatting diagnostic strings and discarding
the result. The first use of the thread-local buffer can call the guest
allocator under the queue lock. An allocator that closes a descriptor then
re-enters the queue. Removing those calls leaves the event data and normal
debug logging intact.

In libkqueue, follow `test/alloc-reentrancy.md` in a disposable guest. Run only
the test executable with its allocator fixture and use a time limit. The
writable socket must produce one EVFILT_WRITE event without EV_ERROR. The
timer and child process checks must still pass.

## Threadgroup pointer selection

AIR can select between opaque address-space 3 pointers. The translator
uses the common SPIR-V Workgroup pointer type of the two operands and
requests the VariablePointers capability only for that selection. Execution
requires the Vulkan variablePointers feature. Other selects retain their
usual result type.

Build Indium with its test suite and run `ctest -R '^air-calls$' --output-on-failure`
in its build directory. The authored helper cases check matching integer
pointers and rejection of an integer and float pair. No application shaders
are needed.

## Wayland swap latency

The OpenGL framework submits commands before pacing the Wayland swap.
Window buffers can keep rendering while the caller works on the next frame.
Off-screen and pixel buffers retain the completion wait before CPU readback.
Other backends keep their previous behavior. The change leaves the Metal
import and return fences in place.

Build `test-wayland-swap.m` as a guest executable with AppKit, Foundation
and OpenGL. For a native Linux comparison, install the SDL2 and OpenGL
development headers and compile the same source as C.

```sh
cc -O2 -x c test-wayland-swap.m -o native-swap $(pkg-config --cflags --libs sdl2 gl)
```

Alternate the two executables on the same GPU in a private 1920 × 1080
Wayland compositor at scale 1. Set `SDL_VIDEODRIVER=wayland` for the
native test. Check the printed renderer and viewport. Exit status 3
means the drawable size does not match. Both versions blend twenty
rectangles per frame, check warm-up pixels at the far corner and time
300 swaps with 2 ms of independent work per frame. Pass `--continuous`
to both binaries for 1,200 swaps with no simulated work. A final completion
wait counts outstanding work toward total time. Compare median and p95
submission times and throughput across runs. This measures a shared GL
workload. An application's renderer and displayed frame rate can differ.

Also run Cocotron's `tests/nsopenglcontext-draw-buffer-after-view.m` and
the `basic`, `resize`, `pool`, `sync`, `inflight` and `mixed` scenarios of
`tests/quartzcore-metal-zero-copy.m` with DMA-BUF sharing enabled.

## Optional UDP receive queues

For a private build handling bursts, apply `udp-bursts.patch` to the XNU
submodule and define `MACNCHEEZ_UDP_BURSTS` for the emulation target when
compiling libsystem_kernel. The default build is unchanged.

```sh
fix="$PWD/tools/guest-overlays/runtime-fixes/udp-bursts.patch"
git -C src/external/xnu apply --check "$fix" &&
    git -C src/external/xnu apply "$fix"
```

The option requests 2 MiB for a new IPv4 or IPv6 UDP socket when its default
queue is smaller than the corresponding Linux accounting limit. Linux can
cap the request and reports twice the requested size for bookkeeping.
See [socket(7)](https://man7.org/linux/man-pages/man7/socket.7.html).
An application can still replace the default with its own SO_RCVBUF setting.
This change does not alter global sysctls, connection timeouts or routing.

Compile `test-udp-bursts.c` as a guest executable. On a host accepting
the full request, both loopback receivers should retain all 1,024 datagrams
before the first read. The explicit 32 KiB request should read back as
65,536 bytes on Linux. Each socket is closed after the test. The loopback
test models a delayed consumer and cannot establish Internet latency.

## User event wake-ups and IPv4 fragmentation

Apply the following patches from the repository root before building
libsystem_kernel. They are independent of the optional receive queue change.

```sh
set -e
fixes="$PWD/tools/guest-overlays/runtime-fixes"
git -C src/external/libkqueue apply --check "$fixes/user-trigger.patch"
git -C src/external/xnu apply --check "$fixes/ip-dontfrag.patch"
git -C src/external/libkqueue apply "$fixes/user-trigger.patch"
git -C src/external/xnu apply "$fixes/ip-dontfrag.patch"
```

The Darwin `sys/event.h` contract makes `NOTE_TRIGGER` activate a user
event. A change that repeats `EV_CLEAR` used to return success without
invoking the filter. The queue now processes that change, wakes the waiter
and clears the event on delivery. The caller's timeout stays intact.

Darwin's `netinet/in.h` defines `IP_DONTFRAG` as a boolean. The Linux
[IP_MTU_DISCOVER interface](https://man7.org/linux/man-pages/man2/IP_MTU_DISCOVER.2const.html)
accepts a mode. The patch maps explicit on and off requests to
`IP_PMTUDISC_DO` and `IP_PMTUDISC_DONT`. Reading the default per-route
setting reports false. The host route settings stay unchanged.

Build `test-user-trigger.c` and `test-ip-dontfrag.c` as guest executables
against the Darwin SDK and libSystem. Run them in a disposable prefix using
the rebuilt library. The first test posts from a second thread, checks both
zero flags and repeated `EV_CLEAR`, and verifies that no second event is
pending. The second checks the default, repeated enables, disable and a
short input buffer. Both must exit zero. The first test previously timed
out on the first repeated `EV_CLEAR` and exited 4.

To revert, apply each patch with `git apply --reverse` in its submodule
and rebuild the library.

## Composited Metal presents

Apple documents [displaySyncEnabled](https://developer.apple.com/documentation/quartzcore/cametallayer/displaysyncenabled)
as synchronizing to the display by default and allowing earlier presentation
when disabled. The animation timer used to add a 60 Hz limit even when
the surface swap interval was zero.

Apply the patch from the repository root and rebuild QuartzCore with Metal
enabled. Reverse the patch and rebuild to roll back.

```sh
fixes="$PWD/tools/guest-overlays/runtime-fixes"
git -C src/external/cocotron apply --check "$fixes/metal-present-timer.patch"
git -C src/external/cocotron apply "$fixes/metal-present-timer.patch"
```

The layer passes its identity to the context on the main thread. A queued
present can advance the first timer firing or an unsynchronized frame.
Repeated requests share the same timer. The swap still honors the tree's
display synchronization setting. Hidden layers and requests during rendering
retain the ordinary timer path.

Run the pinned Cocotron `tests/quartzcore-metal-zero-copy.m` executable
with `DARLING_METAL_ZERO_COPY=1 ZC_PERF_SIZE=1920x1080` and the `perf`
argument several times before and after the patch. This scenario disables
display sync, warms up the drawable pool and queues 100 frames from a
worker. Require all 100 composited frames, no nudges and a clean exit.
Check whether the previous 60 presents per second ceiling is gone on a
GPU capable of exceeding it. Also run the scenarios listed above, plus
`hidden`, `alpha`, `layers16` and the plane, main-thread wait and
flipped-opaque tests. The drawable slot reuse test exercises the composited
pool. Use the fixture's own preferences domain with
`CAMetalLayerForceOpenGL` enabled in a disposable prefix on a system with
native presentation planes.

## Generating texture mipmaps

The last blit writes the smallest mip level. The following layout
transition must wait for that write. The old barrier specified a read
instead, which produced a write-after-write hazard under Vulkan
[synchronization validation](https://docs.vulkan.org/spec/latest/chapters/synchronization.html).
The patch prepares the source and destination ranges together, orders
dependent blits, then restores the two ranges together. A one-level
texture needs no transitions.

Apply from the repository root and rebuild libindium. To revert, apply
with `--reverse` and rebuild.

```sh
fixes="$PWD/tools/guest-overlays/runtime-fixes"
translator=src/external/metal/deps/indium
git -C "$translator" apply --check "$fixes/mip-transitions.patch"
git -C "$translator" apply "$fixes/mip-transitions.patch"
```

Compile `test-mip-chain.cpp` as a C++17 guest program with Indium's
public headers and link against libindium. Use a disposable prefix
and the Khronos validation layer. Run the program with both variables
set in the guest environment.

```sh
INDIUM_TEST_VALIDATION=1 VK_LAYER_VALIDATE_SYNC=1 ./test-mip-chain
```

Check that the layer lists Synchronization as enabled. Require no
`hazard detected` messages and zero incorrect pixels. The fixture
alternates two clear colors on a 512 × 256 texture and reads the 1 × 1
level after generation. Pixel values can be correct even on an invalid
command sequence. Without validation the test times 144 repetitions
including clear, blit, readback and completion. Also run Indium's
texture-view-blits, texture-uploads, comparison-sampler, sampler-lod
and pixel-format-sampling tests against both builds.

## Texture creation and buffer readback

For shared and managed textures in their own optimal images,
`texture-initialization.patch` queues the first layout transition before
returning the texture. The uploader records these transitions together
before any pending copies. Host readback and subsequent GPU commands
already flush that queue. The request keeps a weak reference until
submission. A live texture then stays in the existing in-flight list
until the timeline signals completion. Imported, linear, buffer-backed,
heap-backed and private textures keep their original initialization.

For ordinary shared and managed buffers using the default CPU cache
mode, `cached-buffers.patch` prefers a host-cached memory type when the
first choice is uncached system memory. The new choice must be on the
same heap, support the buffer and differ only by the cached flag. This
preserves coherency and locality. Explicit write-combined allocations,
heap placements and imported pointers keep the previous selection.
See the Vulkan [memory properties](https://docs.vulkan.org/spec/latest/chapters/memory.html)
and [upload synchronization examples](https://github.com/KhronosGroup/Vulkan-Docs/wiki/Synchronization-Examples).

These patches can be applied independently. Rebuild libindium after
applying or reversing them.

```sh
set -e
fixes="$PWD/tools/guest-overlays/runtime-fixes"
translator=src/external/metal/deps/indium
for patch in texture-initialization cached-buffers; do
    git -C "$translator" apply --check "$fixes/$patch.patch"
    git -C "$translator" apply "$fixes/$patch.patch"
done
```

Build and run Indium's `memory-type` test with the patched private
headers. Compile `test-stream.cpp` like the mipmap test above and
run with synchronization validation first. Each batch creates 64
textures, drops some additional allocations before use, uploads
different patterns, copies into one shared buffer and checks every
byte. Require no synchronization hazards and zero incorrect textures.
Repeat without validation to measure total time, time through encoding
and time through GPU completion. Compare the same workload with each
patch alone and with both applied. The timing includes readback and
verification. It does not measure a game's frame rate.

Also check buffer-backed-texture, texture-copy-slices, texture-readback,
gated-texture-aliases, hazard-tracking, render-target-depth-barrier,
fill-mode-depth-clip, texture-view-sync, render-attachment-slices,
comparison-sampler, texture-view-blits and texture-uploads under
synchronization validation. For fixtures that disable validation,
enable the validation argument of Indium::init in a disposable build
and set VK_LAYER_VALIDATE_SYNC=1.

## Depth comparison sampling

Apply `depth-reference.patch` to the Indium checkout after the threadgroup
patch above. Rebuild Iridium with the generated translator identifier so
the translation store cannot reuse previous output. Reverse this patch
and rebuild to revert.

```sh
fixes="$PWD/tools/guest-overlays/runtime-fixes"
translator=src/external/metal/deps/indium
git -C "$translator" apply --check "$fixes/depth-reference.patch" &&
    git -C "$translator" apply "$fixes/depth-reference.patch"
```

The [SPIR-V depth comparison instruction](https://registry.khronos.org/SPIR-V/specs/unified1/SPIRV.html#OpImageSampleDrefExplicitLod)
takes a scalar depth reference. The previous translator passed the
coordinate vector again in the reference slot. A driver could end up
comparing the horizontal coordinate with the stored depth.

Run the original `air-depth-memcpy` test first. In a separate disposable
checkout with the same translator, apply `test-depth-reference.patch`
to vary its hand-written AIR and expected results. Reassemble the local
fixture with an LLVM version compatible with the translator. From the
root of that checkout run

```sh
git apply "$fixes/test-depth-reference.patch"
cd test/air-depth-memcpy
llvm-as shadersrc/air-depth-memcpy.ll -o air-depth-memcpy.air
python3 ../air-ops/make-metallib.py air-depth-memcpy.air air-depth-memcpy.metallib kernel:sample_depth kernel:copy16
```

Rebuild the test including the generated fixture header. Run with
`INDIUM_TEST_VALIDATION=1` and the Khronos validation layer available.
Require `0 1 1 0` for the four comparisons with reference 0.5 and no
shader validation errors. The previous code produced `1 0 1 0` on RADV.
The ordinary depth sample and memory copy checks must also pass.
