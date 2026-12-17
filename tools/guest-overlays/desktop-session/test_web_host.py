# SPDX-License-Identifier: GPL-3.0-or-later
"""Test WebKitGTK over a private Unix socket, disposable D-Bus and Xvfb."""

import json
import os
import shutil
import signal
import socket
import struct
import subprocess as sp
import sys
import tempfile
import threading
import time
import unittest
from http.server import BaseHTTPRequestHandler, ThreadingHTTPServer
from pathlib import Path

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
        doc = f"<!doctype html><title>{self.path}</title>".encode()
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
        home = Path(self.enterContext(tempfile.TemporaryDirectory()))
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

    def receive(self, expected):
        for _ in range(40):
            header = self.sock.recv(4, socket.MSG_WAITALL)
            self.assertEqual(len(header), 4)
            size = int.from_bytes(header, "big")
            self.assertTrue(0 < size <= 16 * 1024 * 1024)
            packet = self.sock.recv(size, socket.MSG_WAITALL)
            self.assertEqual(len(packet), size)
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
        self.send("mouse", kind="scroll", x=500, y=370, dy=-3)
        for _ in range(30):
            state = self.evaluate(
                "[count,window.moved,document.activeElement.id,target.value,innerWidth,innerHeight,scrollY]"
            )
            if state[-1] > 0 and state[3] == typed:
                break
            time.sleep(0.05)
        self.assertEqual(state[:-1], [1, True, "target", typed, 800, 600])
        self.assertGreater(state[-1], 0)
        time.sleep(0.15)
        self.send("frame")
        self.assertNotEqual(second, self.receive("frame"))

    def test_history(self):
        server = self.enterContext(ThreadingHTTPServer(("127.0.0.1", 0), LocalPage))
        thread = threading.Thread(target=server.serve_forever, daemon=True)
        thread.start()
        self.addCleanup(thread.join)
        self.addCleanup(server.shutdown)
        base = f"http://127.0.0.1:{server.server_port}"
        self.assertFalse(self.navigate("load", url=base + "/one")["back"])
        self.assertTrue(self.navigate("load", url=base + "/two")["back"])
        prev = self.navigate("back")
        self.assertEqual(prev["url"], base + "/one")
        self.assertTrue(prev["forward"])
        self.assertEqual(self.navigate("forward")["url"], base + "/two")
        self.assertEqual(self.navigate("reload")["url"], base + "/two")

    def test_policy_and_errors(self):
        self.navigate("html", html=PAGE)
        for url in (
            "file:///blocked",
            "javascript:document.title='wrong'",
            "custom:app",
        ):
            self.send("load", url=url)
            self.assertIn("error", self.receive("error"))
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
