#!/bin/bash
# SPDX-License-Identifier: GPL-3.0-or-later
# Run only on a fresh display, bus and ephemeral home.
set -euo pipefail
ulimit -c 0
[[ -x ./darling && -x ./stop && -d runtime/opt/darling && -d build ]] || {
    echo 'Run from the private guest build directory.' >&2
    exit 1
}
desktop="$(cd "$(dirname "$0")/desktop" && pwd)"
uid=$(id -u)
gid=$(id -g)
exec 3<<<"guest:x:$uid:$gid:Guest:/home/guest:/bin/bash"
exec 4<<<"guest:x:$gid:"
exec 5<<<"$(dbus-uuidgen)"
timeout -s KILL 45 bwrap --die-with-parent --new-session --unshare-all --unshare-net \
    --clearenv --setenv HOME /home/guest --setenv USER guest --setenv LOGNAME guest \
    --setenv PATH /usr/bin:/bin --setenv LANG C.UTF-8 --setenv XDG_RUNTIME_DIR "/run/user/$uid" \
    --ro-bind /usr /usr --symlink usr/bin /bin --symlink usr/bin /sbin \
    --symlink usr/lib /lib --symlink usr/lib /lib64 \
    --dir /etc --file 3 /etc/passwd --file 4 /etc/group --file 5 /etc/machine-id \
    --ro-bind /etc/ld.so.cache /etc/ld.so.cache --ro-bind /etc/fonts /etc/fonts \
    --ro-bind /etc/dbus-1 /etc/dbus-1 --dir /etc/xdg --dir /var/tmp --dir /var/cache \
    --proc /proc --dev /dev --tmpfs /tmp --dir /home/guest \
    --perms 0700 --dir "/run/user/$uid" \
    --ro-bind "$PWD/runtime" /compat/runtime --ro-bind "$PWD/darling" /compat/darling \
    --ro-bind "$PWD/stop" /compat/stop \
    --ro-bind "$PWD/build/TestAX.app" /compat/TestAX.app \
    --ro-bind "$desktop" /compat/desktop --ro-bind "$PWD/build/test-ax" /compat/test-ax \
    --setenv GDK_BACKEND x11 --setenv DARLING_APPKIT_BACKEND x11 --chdir /compat \
    dbus-run-session -- xvfb-run -a -s "-screen 0 1280x900x24" \
        python3 -I -u /compat/desktop/test-ax.py </dev/null
