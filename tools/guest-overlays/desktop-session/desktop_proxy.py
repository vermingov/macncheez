# SPDX-License-Identifier: GPL-3.0-or-later
"""Route the private desktop bus and its descendants in a separate network namespace."""

import ipaddress
import os
from pathlib import Path
import select
import signal
import socket
import subprocess as sp
import sys
import tempfile
from urllib.parse import urlsplit


HERE = Path(__file__).resolve().parent
HELPER = Path(os.getenv("MACNCHEEZ_ROOT", HERE.parents[3])) / "desktop-bin/tun2proxy-bin"
CONFIG = Path(os.getenv("XDG_DATA_HOME", Path.home() / ".local/share")) / "macncheez/desktop/proxy"
ACTIVE = "MACNCHEEZ_DESKTOP_PROXY"


def endpoint(value):
    if not value:
        return ""
    error = "Enter http://host:port or socks5://host:port without credentials or a path."
    if len(value) > 320 or any(c in value for c in "@?#%\\") or not value.isprintable():
        raise ValueError(error)
    try:
        parts = urlsplit(value)
        host, port = parts.hostname, parts.port
    except ValueError:
        raise ValueError(error) from None
    if parts.scheme not in ("http", "socks5") or not host or not port or parts.path:
        raise ValueError(error)
    try:
        addr = ipaddress.ip_address(host)
    except ValueError:
        if '[' in parts.netloc or len(host) > 253 or not host.isascii() or any(
            not label or len(label) > 63 or not label.replace("-", "").isalnum()
            or label.startswith("-") or label.endswith("-") for label in host.split(".")
        ):
            raise ValueError(error) from None
    else:
        host = f"[{addr}]" if addr.version == 6 else str(addr)
        if addr.version == 6 and parts.netloc.partition("]")[2] != f":{port}":
            raise ValueError(error)
    return f"{parts.scheme}://{host}:{port}"


def read_config():
    try:
        with CONFIG.open() as stream:
            value = stream.read(322)
    except FileNotFoundError:
        return ""
    if not value.strip():
        raise ValueError("Empty proxy configuration. Disable it or enter a proxy.")
    return endpoint(value.removesuffix("\n"))


def save_config(value):
    value = endpoint(value)
    if not value:
        CONFIG.unlink(missing_ok=True)
        return
    if not os.access(HELPER, os.X_OK):
        raise ValueError("Install the MacnCheez proxy helper first.")
    CONFIG.parent.mkdir(mode=0o700, parents=True, exist_ok=True)
    with tempfile.NamedTemporaryFile(dir=CONFIG.parent, delete=False) as f:
        temp = Path(f.name)
        try:
            f.write(value.encode("ascii"))
            f.flush()
            temp.replace(CONFIG)
        finally:
            temp.unlink(missing_ok=True)


def inside(fd, host_net, host_mount, command):
    # The helper's admin command inherits its socket broker and capabilities.
    # Never pass either to the desktop. Mount only inside its private namespace.
    try:
        if (os.readlink("/proc/self/ns/net") == host_net or
                os.readlink("/proc/self/ns/mnt") == host_mount):
            raise RuntimeError("Proxy namespace unavailable")
        sp.run(["ip", "link", "set", "lo", "up"], check=True)
        # Avoid handing DNS requests to host services over local Unix sockets.
        for path in ("/run/systemd/resolve/io.systemd.Resolve", "/run/nscd/socket"):
            if Path(path).is_socket():
                sp.run(["mount", "--bind", "/dev/null", path], check=True)
        with tempfile.NamedTemporaryFile(mode="w") as nss:
            for line in Path("/etc/nsswitch.conf").read_text().splitlines():
                print("hosts: files dns" if line.startswith("hosts:") else line, file=nss)
            nss.flush()
            sp.run(["mount", "--bind", nss.name, "/etc/nsswitch.conf"], check=True)
        # tun2proxy virtual DNS must already be in place before starting apps.
        if not any(line.split() == ["nameserver", "10.0.0.1"]
                   for line in Path("/etc/resolv.conf").read_text().splitlines()):
            raise RuntimeError("Proxy DNS unavailable")
        os.write(fd, b"R")
        code = sp.call(["setpriv", "--bounding-set=-all", "--inh-caps=-all",
                        "--ambient-caps=-all", *command], close_fds=True)
    except (OSError, RuntimeError, sp.SubprocessError):
        code = 1
    os.write(fd, bytes([code & 255]))
    return code


def routed(value, command):
    value = endpoint(value)
    if not value:
        raise ValueError("Missing proxy address")
    # Resolve only the proxy itself on the host. Target names use virtual DNS.
    parts = urlsplit(value)
    ip = socket.getaddrinfo(parts.hostname, parts.port, type=socket.SOCK_STREAM)[0][4][0]
    target = f"{parts.scheme}://{'[' + ip + ']' if ':' in ip else ip}:{parts.port}"
    env = {k: v for k, v in os.environ.items() if not k.lower().endswith("_proxy")}
    env[ACTIVE] = value
    reader, writer = os.pipe()
    try:
        args = [HELPER, "--unshare", "--setup", "--dns", "virtual", "--ipv6-enabled",
                "--verbosity", "off", "--proxy", target, "--", sys.executable, "-I",
                __file__, "--inside", str(writer), os.readlink("/proc/self/ns/net"),
                os.readlink("/proc/self/ns/mnt"), *command]
        try:
            process = sp.Popen(args, env=env, pass_fds=(writer,), start_new_session=True)
        finally:
            os.close(writer)
        try:
            if not select.select([reader], [], [], 12)[0] or os.read(reader, 1) != b"R":
                raise RuntimeError("Could not start the private proxy network.")
            status = os.read(reader, 1)
            if not status:
                raise RuntimeError("Proxy network stopped.")
            return status[0]
        finally:
            # The tunnel otherwise stays alive after its admin command exits.
            for sig in (signal.SIGTERM, signal.SIGKILL):
                try:
                    os.killpg(process.pid, sig)
                except ProcessLookupError:
                    break
                try:
                    process.wait(timeout=2)
                    break
                except sp.TimeoutExpired:
                    continue
            process.wait()
    finally:
        os.close(reader)


def main():
    if sys.argv[1:2] == ["--inside"]:
        return inside(int(sys.argv[2]), *sys.argv[3:5], sys.argv[5:])
    if sys.argv[1:] == ["--disable"]:
        save_config("")
        return 0
    command = ["dbus-run-session", "--", "python3", "-Es", HERE / "session.py"]
    os.environ.pop(ACTIVE, None)
    value = read_config()
    if not value:
        os.execvp(command[0], command)
    signal.signal(signal.SIGTERM, lambda *_: sys.exit(1))
    return routed(value, command)


if __name__ == "__main__":
    try:
        sys.exit(main())
    except (ValueError, RuntimeError, OSError) as exc:
        if not sys.argv[1:] and Path("/usr/bin/zenity").exists():
            sp.run(["/usr/bin/zenity", "--error", "--no-markup",
                    "--title=MacnCheez Desktop",
                    "--text=Could not start the proxy. The desktop stayed offline.\n"
                    f"To disable the proxy, run this in Linux:\npython3 -I {__file__} --disable"])
        sys.exit(f"MacnCheez proxy failed. No direct fallback. {exc}\n"
                 f"Disable with python3 -I {__file__} --disable")
