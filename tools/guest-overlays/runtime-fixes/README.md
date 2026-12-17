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
and OpenGL and run it inside a private Wayland compositor. It draws twenty
blended rectangles, checks warm-up pixels, and times 120 swaps with 2 ms
of independent work per frame. A final completion wait counts outstanding
work toward total time. Compare median and p95 submission time on the same
display and GPU. The throughput metric counts submissions and does not
measure displayed game frames.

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
