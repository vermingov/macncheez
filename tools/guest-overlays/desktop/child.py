# SPDX-License-Identifier: GPL-3.0-or-later
"""Private single-child desktop connection for a guest workspace launch."""

import os
import socket
import struct
import subprocess
import sys
import tempfile
from contextlib import contextmanager
from pathlib import Path


def matches_process(channel, executable):
    credentials = channel.getsockopt(socket.SOL_SOCKET, socket.SO_PEERCRED, 12)
    pid, uid, _ = struct.unpack("iII", credentials)
    if uid != os.getuid() or pid <= 0:
        return False
    # The Linux executable is the Mach-O loader. Match the exact path and
    # inode of the selected image. On btrfs the device in maps can refer
    # to the filesystem while stat reports the subvolume's device.
    try:
        target = Path(executable).resolve(strict=True)
        expected = target.stat().st_ino
        name = os.fsencode(target) + b"\n"
        with Path(f"/proc/{pid}/maps").open("rb") as mappings:
            for line in mappings:
                fields = line.split(None, 5)
                if (
                    len(fields) == 6
                    and fields[5] == name
                    and b"x" in fields[1]
                    and int(fields[4]) == expected
                ):
                    return True
    except (OSError, ValueError):
        return False
    return False


@contextmanager
def endpoint(guest_bundle):
    # The guest reaches the Linux filesystem through Darling's SystemRoot.
    with tempfile.TemporaryDirectory(prefix="desktop-", dir="/tmp") as directory:
        path = Path(directory) / "child"
        with socket.socket(socket.AF_UNIX, socket.SOCK_SEQPACKET) as listener:
            listener.bind(str(path))
            listener.listen(1)
            yield (
                listener,
                {
                    "DARLING_WORKSPACE_BUNDLE": guest_bundle,
                    "DARLING_WORKSPACE_DESKTOP": "/Volumes/SystemRoot" + str(path),
                },
            )


@contextmanager
def accept_child(listener, executable):
    listener.settimeout(30)
    channel, _ = listener.accept()
    with channel:
        path = listener.getsockname()
        listener.close()
        os.unlink(path)
        if not matches_process(channel, executable):
            raise PermissionError("Unexpected desktop peer")
        yield channel


def nested_worker(executable):
    """Wait for a workspace child for the lifetime of the parent application."""
    sys.path.insert(0, str(Path(__file__).resolve().parent))
    from desktop import serve

    # A workspace app may be opened long after login and may be relaunched.
    # Each new process has to pass identity checks and request sharing again.
    with socket.socket(fileno=0) as listener:
        while True:
            channel, _ = listener.accept()
            with channel:
                if matches_process(channel, executable):
                    try:
                        serve(channel, interactive=True, nested=True)
                    except ConnectionError:
                        pass


def worker(executable, interactive):
    sys.path.insert(0, str(Path(__file__).resolve().parent))
    from desktop import serve

    with (
        socket.socket(fileno=0) as listener,
        accept_child(listener, executable) as channel,
    ):
        if not interactive:
            # The child can outlive the launcher. Report acceptance separately
            # from the helper's eventual shutdown status.
            print("connected", flush=True)
        serve(channel, interactive=interactive)


def run(executable, guest_bundle, command, *, interactive=False, nested=False):
    mode = "--serve" if interactive else "--observe"
    if nested:
        interactive = True
        mode = "--serve-nested"
    with (
        endpoint(guest_bundle) as (listener, options),
        subprocess.Popen(
            [sys.executable, "-I", __file__, mode, executable],
            stdin=listener,
            stdout=None if interactive else subprocess.PIPE,
        ) as helper,
    ):
        listener.close()
        try:
            status = subprocess.run(
                command, env={**os.environ, **options}, check=False
            ).returncode
        finally:
            if nested:
                helper.terminate()
            try:
                reply, _ = helper.communicate(timeout=1)
            except subprocess.TimeoutExpired:
                helper.terminate()
                reply, _ = helper.communicate()
        if interactive:
            return status
        if reply == b"connected\n":
            print(
                "Selected bundle connected to the diagnostic desktop helper",
                file=sys.stderr,
            )
        else:
            print("Desktop connection was not confirmed", file=sys.stderr)
            if status == 0:
                return 7
        return status


if __name__ == "__main__":
    if len(sys.argv) == 3 and sys.argv[1] == "--serve-nested":
        nested_worker(sys.argv[2])
    elif len(sys.argv) >= 5 and sys.argv[1] == "--nested":
        sys.exit(run(sys.argv[2], sys.argv[3], sys.argv[4:], nested=True))
    elif len(sys.argv) == 3 and sys.argv[1] in ("--serve", "--observe"):
        try:
            worker(sys.argv[2], sys.argv[1] == "--serve")
        except OSError as error:
            sys.exit(f"Desktop connection failed ({type(error).__name__})")
    elif len(sys.argv) >= 5 and sys.argv[1] == "--check":
        sys.exit(run(sys.argv[2], sys.argv[3], sys.argv[4:]))
    else:
        sys.exit(
            "Usage: child.py {--check|--nested} EXECUTABLE GUEST_BUNDLE COMMAND [ARGS...]"
        )
