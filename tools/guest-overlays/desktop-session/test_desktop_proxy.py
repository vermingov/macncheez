# SPDX-License-Identifier: GPL-3.0-or-later
"""Loopback-only proxy tests. No external service or real user profile required."""
import os
from pathlib import Path
import socket
import subprocess as sp
import sys
import tempfile
import threading
import unittest
from unittest.mock import patch

import desktop_proxy as proxy


def fixture(listener, scheme, seen):
    conn, _ = listener.accept()
    with conn:
        conn.settimeout(8)
        f = conn.makefile("rb")
        if scheme == "http":
            seen.append(f.readline().split()[1])
            while f.readline() not in (b"", b"\r\n"):
                pass
            conn.sendall(b"HTTP/1.1 200 Connection Established\r\n\r\n")
        else:
            assert f.read(1) == b"\x05"
            f.read(f.read(1)[0])
            conn.sendall(b"\x05\0")
            assert f.read(4) == b"\x05\x01\0\x03"
            host = f.read(f.read(1)[0])
            port = int.from_bytes(f.read(2), "big")
            seen.append(host + b":" + str(port).encode())
            conn.sendall(b"\x05\0\0\x01\x7f\0\0\x01\x12\x34")
        if f.readline().startswith(b"GET / "):
            conn.sendall(b"HTTP/1.0 200 OK\r\nContent-Length: 8\r\n\r\nmc-check")


def exercise(scheme, command):
    seen = []
    with socket.socket() as listener:
        listener.bind(("127.0.0.1", 0))
        listener.listen()
        listener.settimeout(15)
        worker = threading.Thread(target=fixture, args=(listener, scheme, seen), daemon=True)
        worker.start()
        url = f"{scheme}://127.0.0.1:{listener.getsockname()[1]}"
        status = proxy.routed(url, command)
        if not status:
            worker.join(timeout=3)
    return status, seen


class ProxyTest(unittest.TestCase):
    def test_config(self):
        with tempfile.TemporaryDirectory() as tmp, patch.object(proxy, "CONFIG", Path(tmp)/"proxy"), patch.object(proxy, "HELPER", Path(sys.executable)):
            self.assertEqual(proxy.read_config(), "")
            proxy.save_config("socks5://[::1]:1080")
            self.assertEqual(proxy.read_config(), "socks5://[::1]:1080")
            self.assertEqual(proxy.CONFIG.stat().st_mode & 0o777, 0o600)
            for value in ("https://a:12", "http://host", "http://a:0", "http://user:pass@host:80", "http://a:80/b", "http://a:33\n", "socks5://a:99999"):
                with self.assertRaises(ValueError):
                    proxy.save_config(value)
            self.assertEqual(proxy.read_config(), "socks5://[::1]:1080")
            proxy.CONFIG.write_text("")
            with self.assertRaises(ValueError):
                proxy.read_config()
            proxy.save_config("")
            self.assertEqual(proxy.read_config(), "")

    @unittest.skipUnless(proxy.HELPER.is_file(), "needs tun2proxy-bin")
    def test_routes(self):
        for scheme in ("http", "socks5"):
            with self.subTest(scheme=scheme):
                cmd = [sys.executable, "-I", "-c", """
import socket, subprocess
assert not int(open('/proc/self/status').read().split('CapEff:')[1].split()[0],16)
assert socket.gethostbyname('mc-check.invalid').startswith('198.')
assert subprocess.check_output(['curl','-4fsS','--max-time','5','http://mc-check.invalid:8443/']) == b'mc-check'
"""]
                status, seen = exercise(scheme, cmd)
                self.assertEqual(status, 0)
                self.assertEqual(seen, [b"mc-check.invalid:8443"])

    @unittest.skipUnless(proxy.HELPER.is_file(), "needs tun2proxy-bin")
    def test_down_proxy_cannot_connect_directly(self):
        with socket.socket() as dest, socket.socket() as unavailable:
            dest.bind(("127.0.0.1", 0))
            dest.listen()
            unavailable.bind(("127.0.0.1", 0))
            url = f"http://127.0.0.1:{unavailable.getsockname()[1]}"
            cmd = ["curl", "-fs", "--max-time", "2", f"http://127.0.0.1:{dest.getsockname()[1]}/"]
            self.assertNotEqual(proxy.routed(url, cmd), 0)
            dest.setblocking(False)
            with self.assertRaises(BlockingIOError):
                dest.accept()
