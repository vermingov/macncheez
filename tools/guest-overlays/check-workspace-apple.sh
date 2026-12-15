#!/bin/bash
# SPDX-License-Identifier: GPL-3.0-or-later
set -euo pipefail
[[ -x ./darling && -x ./stop && -d runtime/opt/darling && -d build ]] || {
    echo 'Run from the private guest build directory.' >&2
    exit 1
}
ulimit -c 0
./stop
trap './stop' EXIT
env -u WAYLAND_DISPLAY DARLING_APPKIT_BACKEND=x11 dbus-run-session -- xvfb-run -a \
    timeout -s KILL 24 ./darling exec "$PWD/build/test-workspace-apple" \
        "/Volumes/SystemRoot$PWD/build/EventTest.app" </dev/null | tee build/workspace-apple.out
pid=$(awk '/^Sent both test events to [0-9]+$/ {print $NF}' build/workspace-apple.out)
[[ $pid =~ ^[0-9]+$ ]]
grep -Fxq "Receiver $pid accepted 2 test events" build/workspace-apple.out
