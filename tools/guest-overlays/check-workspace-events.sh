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
targets=()
for app in Regular LSUIElement LSBackgroundOnly; do
    targets+=("/Volumes/SystemRoot$PWD/build/$app.app/Contents/MacOS/Events")
done
env -u WAYLAND_DISPLAY DARLING_APPKIT_BACKEND=x11 dbus-run-session -- xvfb-run -a \
    timeout -s KILL 22 ./darling exec "$PWD/build/test-workspace-events" "${targets[@]}" </dev/null
