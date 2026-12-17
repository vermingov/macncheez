# Kernel and Metal source patches

These patches target the libkqueue and Indium revisions pinned by this branch.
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
