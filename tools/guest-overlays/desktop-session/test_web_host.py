# SPDX-License-Identifier: GPL-3.0-or-later
"""Test WebKitGTK over a private Unix socket, disposable D-Bus and Xvfb."""

import json
import os
import shutil
import signal
import socket
import ssl
import struct
import subprocess as sp
import sys
import threading
import time
import unittest
from http.server import BaseHTTPRequestHandler, ThreadingHTTPServer
from pathlib import Path

from web_run import renderer_home

HOST = Path(__file__).with_name("web_host.py")
PNG = b"\x89PNG\r\n\x1a\n"
PAGE = """<!doctype html>
<title>Synthetic</title>
<body style="height:3000px;background:red">
<input style="position:absolute;left:40px;top:50px;width:175px;height:40px" id=target>
<script>
  window.count=0;
  document.onclick=()=>window.count++;
  document.onmousemove=()=>window.moved=true;
</script>
"""


class LocalPage(BaseHTTPRequestHandler):
    def do_GET(self):
        if self.path == "/redirect":
            self.send_response(302)
            self.send_header("Location", "/embedded")
            self.end_headers()
            return
        doc = f"<!doctype html><title>{self.path}</title>".encode()
        if self.path == "/embedded":
            doc += b"""
                <body>Main page
                <iframe src="data:text/html,child"></iframe>
                <iframe src="about:blank#child"></iframe>
                <iframe src="custom:child"></iframe>
                <script>window.onload=()=>document.title="Ready"</script>
            """
        self.send_response(200)
        self.send_header("Content-Type", "text/html")
        self.send_header("Content-Length", str(len(doc)))
        self.end_headers()
        self.wfile.write(doc)

    def log_message(self, *_):
        pass


@unittest.skipUnless(
    all(shutil.which(x) for x in ("xvfb-run", "xauth", "dbus-run-session")),
    "WebKitGTK integration needs Xvfb, xauth and dbus-run-session",
)
class WebHostTest(unittest.TestCase):
    def setUp(self):
        home = self.enterContext(renderer_home())
        self.path = home / "web"
        env = {
            "PATH": str(Path(shutil.which("xvfb-run")).parent) + ":/usr/bin:/bin",
            "HOME": str(home),
            "LANG": "C.UTF-8",
            "NO_AT_BRIDGE": "1",
            "GSETTINGS_BACKEND": "memory",
            "GIO_USE_VFS": "local",
            "XDG_RUNTIME_DIR": str(home),
            "XDG_DATA_HOME": str(home / "data"),
        }
        check = sp.run(
            [
                sys.executable,
                "-Es",
                "-c",
                "import gi; gi.require_version('WebKit2','4.1'); gi.require_version('Gtk','3.0')",
            ],
            env=env,
            check=False,
            stderr=sp.DEVNULL,
        )
        if check.returncode:
            self.skipTest("Test needs GTK3 and WebKit2 GI 4.1")
        self.proc = sp.Popen(
            [
                "dbus-run-session",
                "--",
                "xvfb-run",
                "-a",
                "-w",
                "0.1",
                "-s",
                "-screen 0 1920x1200x24 -nolisten tcp",
                sys.executable,
                "-Es",
                HOST,
                self.path,
            ],
            start_new_session=True,
            env=env,
            stdin=sp.DEVNULL,
            stdout=sp.DEVNULL,
            stderr=sp.DEVNULL,
        )
        self.addCleanup(self.finish)
        self.sock = self.enterContext(socket.socket(socket.AF_UNIX))
        self.sock.settimeout(8)
        for _ in range(160):
            self.assertIsNone(self.proc.poll())
            try:
                self.sock.connect(str(self.path))
                break
            except (FileNotFoundError, ConnectionRefusedError):
                time.sleep(0.05)
        else:
            self.fail("WebKit helper did not start")

    def finish(self):
        try:
            self.assertEqual(self.proc.wait(5), 0)
        except sp.TimeoutExpired:
            os.killpg(self.proc.pid, signal.SIGKILL)
            self.proc.wait()
            self.fail("WebKit helper did not exit")
        self.assertFalse(self.path.exists())

    def send(self, op, **args):
        data = json.dumps(dict(op=op, **args)).encode()
        self.sock.sendall(struct.pack(">I", len(data)) + data)

    def read_packet_bytes(self, size):
        # A large rendered page can span several socket buffers, even when
        # the caller asks for a full read with MSG_WAITALL on a timed socket.
        data = bytearray()
        while len(data) < size:
            piece = self.sock.recv(size - len(data))
            self.assertTrue(piece, "WebKit socket closed mid-packet")
            data.extend(piece)
        return data

    def receive(self, expected):
        for _ in range(40):
            header = self.read_packet_bytes(4)
            size = int.from_bytes(header, "big")
            self.assertTrue(0 < size <= 16 * 1024 * 1024)
            packet = self.read_packet_bytes(size)
            if packet.startswith(PNG):
                self.assertEqual(expected, "frame")
                return packet
            message = json.loads(packet)
            if message["event"] == expected:
                return message
            self.assertEqual(message["event"], "state", message)
        self.fail(f"Missing event {expected}")

    def navigate(self, op, **args):
        self.send(op, **args)
        self.receive("start")
        self.receive("commit")
        return self.receive("finish")

    def evaluate(self, script):
        self.send("eval", id=31, script=script)
        result = self.receive("eval")
        self.assertEqual(result["id"], 31)
        self.assertNotIn("error", result)
        return result["value"]

    def test_render_and_input(self):
        self.send("resize", width=800, height=600)
        # Exceed the socket reader's chunk size with one legal request.
        info = self.navigate("html", url="about:blank", html=PAGE + " " * 70000)
        self.assertEqual(info["progress"], 1)
        self.assertEqual(self.evaluate("document.title"), "Synthetic")
        time.sleep(0.2)
        self.send("frame")
        first = self.receive("frame")
        self.assertEqual(struct.unpack_from(">II", first, 16), (800, 600))
        # Evaluation serves as an ordering fence. Unchanged frames are skipped.
        self.send("frame")
        self.assertIsNone(self.evaluate("null"))
        self.evaluate("document.body.style.background='green'")
        time.sleep(0.15)
        self.send("frame")
        second = self.receive("frame")
        self.assertNotEqual(first, second)
        for kind in ("move", "down", "up"):
            self.send("mouse", kind=kind, x=55, y=75, button=1)
        typed = "xøa🚀v"
        for character, key in zip(typed, (7, 31, 0, 0, 9), strict=True):
            self.send("key", text=character, code=key, flags=0)
        # Wait for the edits to reach the page. Caret revelation after a
        # pending edit can otherwise scroll the field back into view.
        for _ in range(30):
            state = self.evaluate(
                "[count,window.moved,document.activeElement.id,target.value,innerWidth,innerHeight]"
            )
            if state[3] == typed:
                break
            time.sleep(0.05)
        self.assertEqual(state, [1, True, "target", typed, 800, 600])
        self.send("mouse", kind="scroll", x=500, y=370, dy=-3)
        for _ in range(30):
            scroll = self.evaluate("scrollY")
            if scroll > 0:
                break
            time.sleep(0.05)
        self.assertGreater(scroll, 0)
        time.sleep(0.15)
        self.send("frame")
        self.assertNotEqual(second, self.receive("frame"))

    def serve(self, tls=None):
        server = self.enterContext(ThreadingHTTPServer(("127.0.0.1", 0), LocalPage))
        if tls:
            server.socket = tls.wrap_socket(server.socket, server_side=True)
        thread = threading.Thread(target=server.serve_forever, daemon=True)
        thread.start()
        self.addCleanup(thread.join)
        self.addCleanup(server.shutdown)
        scheme = "https" if tls else "http"
        return f"{scheme}://127.0.0.1:{server.server_port}"

    def test_history(self):
        base = self.serve()
        self.assertFalse(self.navigate("load", url=base + "/one")["back"])
        self.assertTrue(self.navigate("load", url=base + "/two")["back"])
        prev = self.navigate("back")
        self.assertEqual(prev["url"], base + "/one")
        self.assertTrue(prev["forward"])
        self.assertEqual(self.navigate("forward")["url"], base + "/two")
        self.assertEqual(self.navigate("reload")["url"], base + "/two")

    def test_blocked_iframes_do_not_fail_a_redirected_page(self):
        base = self.serve()
        page = self.navigate("load", url=base + "/redirect")
        self.assertEqual(page["url"], base + "/embedded")
        self.assertEqual(self.evaluate("document.title"), "Ready")
        self.assertTrue(self.evaluate("document.body.innerText.includes('Main page')"))

    def test_connection_failure(self):
        # Reserve a port without listening. The client must fail locally.
        sock = self.enterContext(socket.socket())
        sock.bind(("127.0.0.1", 0))
        self.send("load", url=f"http://127.0.0.1:{sock.getsockname()[1]}/?q=test")
        self.receive("start")
        self.assertEqual(self.receive("error")["error"], "network")
        self.receive("finish")
        self.navigate("html", html=PAGE)
        self.assertEqual(self.evaluate("document.title"), "Synthetic")

    @unittest.skipUnless(
        shutil.which("openssl"), "Needs openssl for a temporary certificate"
    )
    def test_untrusted_certificate(self):
        work = self.path.parent
        cert, key = work / "cert.pem", work / "key.pem"
        sp.run(
            [
                "openssl",
                "req",
                "-x509",
                "-newkey",
                "rsa:2048",
                "-nodes",
                "-days",
                "1",
                "-subj",
                "/CN=localhost",
                "-addext",
                "subjectAltName=IP:127.0.0.1",
                "-keyout",
                key,
                "-out",
                cert,
            ],
            check=True,
            stdout=sp.DEVNULL,
            stderr=sp.DEVNULL,
            env={"HOME": str(work), "PATH": "/usr/bin:/bin"},
            timeout=10,
        )
        context = ssl.SSLContext(ssl.PROTOCOL_TLS_SERVER)
        context.load_cert_chain(cert, key)
        self.send("load", url=self.serve(context) + "/?q=test")
        self.receive("start")
        self.assertEqual(self.receive("error")["error"], "certificate")
        self.receive("finish")
        self.assertNotEqual(self.evaluate("document.title"), "/?q=test")

    def test_policy_and_errors(self):
        self.navigate("html", html=PAGE)
        for url in (
            "file:///blocked",
            "javascript:document.title='wrong'",
            "custom:app",
        ):
            self.send("load", url=url)
            self.assertEqual(self.receive("error")["error"], "blocked")
        self.assertEqual(self.evaluate("document.title"), "Synthetic")
        self.assertEqual(
            self.evaluate("[confirm('Test'),prompt('Test')]"), [False, None]
        )
        self.send("eval", id=42, script="throw new Error('test')")
        response = self.receive("eval")
        self.assertEqual(response["id"], 42)
        self.assertIn("error", response)

    def test_over_limit(self):
        self.sock.sendall(struct.pack(">I", 16 * 1024 * 1024 + 1))
        self.assertEqual(self.sock.recv(1), b"")


if __name__ == "__main__":
    unittest.main()
