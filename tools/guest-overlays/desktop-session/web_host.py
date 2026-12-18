# SPDX-License-Identifier: GPL-3.0-or-later
"""One private WebKitGTK view for a MacnCheez desktop browser connection.

Run on a disposable Xvfb display under its own D-Bus session. Neither the
display nor the profile should be shared with a user's Linux applications.
"""

import hashlib
import json
import os
import socket
import struct
import sys
import tempfile
import unicodedata
from collections import deque
from pathlib import Path
from urllib.parse import urlsplit

import cairo
import gi

gi.require_version("Gtk", "3.0")
gi.require_version("Gdk", "3.0")
gi.require_version("WebKit2", "4.1")
gi.disable_legacy_autoinit()
from gi.repository import Gdk, GLib, Gtk, WebKit2

LIMIT = 16 * 1024 * 1024
HEADER = struct.Struct(">I")
KEYS = {
    36: "Return",
    48: "Tab",
    51: "BackSpace",
    53: "Escape",
    76: "KP_Enter",
    115: "Home",
    116: "Page_Up",
    117: "Delete",
    119: "End",
    121: "Page_Down",
    123: "Left",
    124: "Right",
    125: "Down",
    126: "Up",
}


def allowed(url):
    if url == "about:blank":
        return True
    if not isinstance(url, str) or any(ord(char) < 32 for char in url):
        return False
    try:
        parts = urlsplit(url)
        return bool(
            parts.scheme in ("https", "http")
            and parts.hostname
            and parts.username is None
            and parts.password is None
        )
    except ValueError:
        return False


class Transport:
    """Nonblocking GLib I/O. Drop frame requests while one is in flight."""

    def __init__(self, client):
        self.client = client
        client.setblocking(False)
        self.input = bytearray()
        self.output = deque()
        self.queued = 0
        self.frame_pending = False
        self.watch()

    def watch(self):
        GLib.io_add_watch(
            self.client.fileno(),
            GLib.PRIORITY_DEFAULT,
            GLib.IO_IN | GLib.IO_HUP | GLib.IO_ERR,
            self.read,
        )

    def read(self, _fd, condition):
        try:
            if condition & (GLib.IO_ERR | GLib.IO_HUP):
                raise EOFError
            if condition & GLib.IO_IN:
                chunk = self.client.recv(65536)
                if not chunk:
                    raise EOFError
                self.input.extend(chunk)
            while len(self.input) >= HEADER.size:
                (size,) = HEADER.unpack_from(self.input)
                if not 0 < size <= LIMIT:
                    raise ValueError
                end = HEADER.size + size
                if len(self.input) < end:
                    break
                msg = json.loads(self.input[HEADER.size : end].decode("utf-8"))
                del self.input[:end]
                if not isinstance(msg, dict):
                    raise TypeError
                delay = self.dispatch(msg)
                if delay:
                    GLib.timeout_add(delay, self.resume)
                    return False
        except BlockingIOError:
            return True
        except (
            OSError,
            EOFError,
            KeyError,
            ValueError,
            TypeError,
            RecursionError,
            OverflowError,
        ):
            Gtk.main_quit()
            return False
        return True

    def resume(self):
        if self.read(None, 0):
            self.watch()
        return False

    def send(self, value):
        frame = isinstance(value, bytes)
        data = (
            value
            if frame
            else json.dumps(value, separators=(",", ":"), allow_nan=False).encode()
        )
        if len(data) > LIMIT or self.queued + len(data) > LIMIT * 2:
            Gtk.main_quit()
            return
        if not self.output:
            GLib.io_add_watch(
                self.client.fileno(),
                GLib.PRIORITY_DEFAULT,
                GLib.IO_OUT | GLib.IO_ERR | GLib.IO_HUP,
                self.write,
            )
        self.output.append((memoryview(HEADER.pack(len(data)) + data), frame))
        self.queued += len(data) + HEADER.size
        self.frame_pending |= frame

    def write(self, _fd, _condition):
        packet, frame = self.output[0]
        try:
            count = self.client.send(packet)
        except BlockingIOError:
            return True
        except OSError:
            Gtk.main_quit()
            return False
        self.queued -= count
        if count == len(packet):
            self.output.popleft()
            if frame:
                self.frame_pending = False
        else:
            self.output[0] = packet[count:], frame
        return bool(self.output)


def download_name(suggested):
    # Treat a suggested name as a single displayable component on both OSes.
    name = (suggested or "").replace("\\", "/").rsplit("/", 1)[-1]
    name = "".join(
        "_" if unicodedata.category(c).startswith("C") or c == ":" else c for c in name
    ).strip(" .")
    return name.encode("utf-8")[:220].decode("utf-8", "ignore") or "Download"


def publish_download(source, folder, name):
    # Hard link the completed file within the same filesystem. This also
    # handles two simultaneous downloads and existing dangling symlinks.
    stem, suffix = os.path.splitext(name)
    for i in range(10000):
        dest = folder / (name if not i else f"{stem} ({i}){suffix}")
        try:
            os.link(source, dest)
            return dest.name
        except FileExistsError:
            continue
    raise FileExistsError


class Browser(Transport):
    def __init__(self, client, downloads, pixels=None):
        self.pixels = pixels
        super().__init__(client)
        self.window = Gtk.Window()
        self.window.set_decorated(False)
        self.window.set_default_size(1024, 650)
        self.window.connect("destroy", lambda *_: Gtk.main_quit())
        context = WebKit2.WebContext.new_ephemeral()
        context.set_sandbox_enabled(True)
        context.get_website_data_manager().set_tls_errors_policy(
            WebKit2.TLSErrorsPolicy.FAIL
        )
        self.downloads = downloads
        self.transfers = {}
        context.connect("download-started", self.download_started)
        web = self.web = WebKit2.WebView.new_with_context(context)
        settings = web.get_settings()
        settings.set_allow_file_access_from_file_urls(False)
        settings.set_allow_universal_access_from_file_urls(False)
        settings.set_javascript_can_access_clipboard(False)
        settings.set_javascript_can_open_windows_automatically(False)
        settings.set_hardware_acceleration_policy(
            WebKit2.HardwareAccelerationPolicy.NEVER
        )
        self.active = False
        self.last = None
        self.captured = None
        self.buttons = 0
        self.copy_request = None
        self.board = Gtk.Clipboard.get(Gdk.SELECTION_CLIPBOARD)
        self.board.connect("owner-change", self.selection_changed)
        web.connect("load-changed", self.changed)
        web.connect("load-failed", self.failed)
        web.connect("load-failed-with-tls-errors", self.certificate_failed)
        web.connect("decide-policy", self.policy)
        web.connect(
            "web-process-terminated",
            lambda *_: self.state("error", "process"),
        )
        web.connect("permission-request", lambda _, req: req.deny() or True)
        web.connect("run-file-chooser", lambda _, req: req.cancel() or True)
        web.connect("authenticate", lambda _, req: req.cancel() or True)
        # A modal GTK dialog is unreachable from the guest. Decline prompts
        # synchronously and let WebKit release its reference to the dialog.
        web.connect("script-dialog", lambda *_: True)
        web.connect("context-menu", lambda *_: True)
        for prop in ("title", "uri", "estimated-load-progress"):
            web.connect("notify::" + prop, lambda *_: self.state("state"))
        self.window.add(web)
        self.window.show_all()
        self.window.present()
        web.grab_focus()

    def download_started(self, _context, download):
        download.set_allow_overwrite(False)
        download.connect("decide-destination", self.destination)
        download.connect("failed", self.download_failed)
        download.connect("finished", self.download_finished)

    def destination(self, download, suggested):
        try:
            folder = self.downloads
            folder.mkdir(mode=0o700, parents=True, exist_ok=True)
            if folder.is_symlink() or not folder.is_absolute():
                raise OSError
            # Keep partial files hidden and off the renderer's small tmpfs.
            temp = tempfile.TemporaryDirectory(prefix=".mc-download-", dir=folder)
            self.transfers[download] = (temp, download_name(suggested))
            download.set_destination((Path(temp.name) / "data").as_uri())
            self.send({"event": "download", "status": "started"})
        except (OSError, ValueError):
            download.cancel()
        return True

    def download_failed(self, download, _error):
        # WebKit emits finished after failed as well.
        transfer = self.transfers.pop(download, None)
        if transfer:
            transfer[0].cleanup()
        self.send({"event": "download", "status": "failed"})

    def download_finished(self, download):
        transfer = self.transfers.pop(download, None)
        if not transfer:
            return
        temp, name = transfer
        try:
            with temp as work:
                name = publish_download(Path(work) / "data", self.downloads, name)
        except OSError:
            self.send({"event": "download", "status": "failed"})
        else:
            self.send({"event": "download", "status": "saved", "name": name})

    def state(self, event, error=None):
        if not self.active:
            return
        web = self.web
        msg = {
            "event": event,
            "url": web.get_uri() or "about:blank",
            "title": web.get_title() or "",
            "progress": web.get_estimated_load_progress(),
            "back": web.can_go_back(),
            "forward": web.can_go_forward(),
        }
        if error:
            msg["error"] = error
        self.send(msg)

    def changed(self, _web, kind):
        self.state(
            {
                WebKit2.LoadEvent.STARTED: "start",
                WebKit2.LoadEvent.COMMITTED: "commit",
                WebKit2.LoadEvent.FINISHED: "finish",
            }.get(kind, "state")
        )

    def failed(self, _web, _event, _uri, error):
        if error.matches(WebKit2.network_error_quark(), WebKit2.NetworkError.CANCELLED):
            return True
        if error.matches(
            WebKit2.policy_error_quark(),
            WebKit2.PolicyError.FRAME_LOAD_INTERRUPTED_BY_POLICY_CHANGE,
        ):
            # A navigation handed off to a download keeps the original page.
            return True
        # Send a category, never a transport error containing a URL, query
        # string, local file name or details from the site's certificate.
        if error.matches(
            WebKit2.network_error_quark(), WebKit2.NetworkError.UNKNOWN_PROTOCOL
        ) or error.matches(
            WebKit2.policy_error_quark(), WebKit2.PolicyError.CANNOT_SHOW_URI
        ):
            category = "blocked"
        elif error.matches(
            WebKit2.policy_error_quark(), WebKit2.PolicyError.CANNOT_SHOW_MIME_TYPE
        ):
            category = "format"
        else:
            category = "network"
        self.state("error", category)
        return True

    def certificate_failed(self, *_):
        # Keep the FAIL policy. Report the failed load here instead of firing
        # the generic load-failed handler or installing any trust exception.
        self.state("error", "certificate")
        return True

    def policy(self, _web, decision, kind):
        if kind == WebKit2.PolicyDecisionType.RESPONSE:
            response = decision.get_response()
            headers = response.get_http_headers()
            disposition = (
                headers.get_one("Content-Disposition") if headers else ""
            ) or ""
            attachment = disposition.partition(";")[0].strip().lower() == "attachment"
            if (
                decision.is_main_frame_main_resource()
                and allowed(response.get_uri())
                and 200 <= response.get_status_code() < 300
                and (attachment or not decision.is_mime_type_supported())
            ):
                decision.download()
                return True
        if kind == WebKit2.PolicyDecisionType.NEW_WINDOW_ACTION:
            action = decision.get_navigation_action()
            url = action.get_request().get_uri()
            decision.ignore()
            if action.is_user_gesture() and allowed(url):
                self.web.load_uri(url)
            return True
        if kind == WebKit2.PolicyDecisionType.NAVIGATION_ACTION:
            action = decision.get_navigation_action()
            url = action.get_request().get_uri()
            if url.startswith("blob:") and action.is_user_gesture():
                decision.download()
                return True
            if not allowed(url):
                # This signal also fires for iframes. Declining a subordinate
                # frame must not fail the whole WKNavigation. Explicit loads
                # are validated in dispatch before they reach WebKit.
                decision.ignore()
                return True
        return False

    def evaluated(self, web, result, token):
        msg = {"event": "eval", "id": token, "value": None}
        try:
            value = web.evaluate_javascript_finish(result)
            if not value.is_undefined() and not value.is_null():
                msg["value"] = json.loads(value.to_json(0))
        except (GLib.Error, ValueError, TypeError, RecursionError):
            msg["error"] = "Could not evaluate script"
        self.send(msg)

    def frame(self, raw=False):
        if self.frame_pending or not self.web.get_mapped():
            return
        window = self.window.get_window()
        width, height = window.get_width(), window.get_height()
        # A static page should cost no X11 image transfers or pixel hashes.
        frame = (width, height, self.web.get_frame_clock().get_frame_counter())
        if self.captured == frame:
            return
        if raw:
            # One private buffer per view. The next request acknowledges
            # that the client has finished reading this frame.
            if not (1 <= width <= 1920 and 1 <= height <= 1200):
                return
            surface = cairo.ImageSurface(cairo.FORMAT_RGB24, width, height)
            ctx = cairo.Context(surface)
            ctx.set_operator(cairo.OPERATOR_SOURCE)
            Gdk.cairo_set_source_window(ctx, window, 0, 0)
            ctx.paint()
            surface.flush()
            try:
                if os.pwrite(self.pixels.fileno(), surface.get_data(), 0) != width * height * 4:
                    return
            except OSError:
                return
            self.captured = frame
            self.send({"event": "pixels", "width": width, "height": height})
            return True
        pic = Gdk.pixbuf_get_from_window(window, 0, 0, width, height)
        if not pic:
            return
        self.captured = frame
        digest = (width, height, hashlib.sha256(pic.get_pixels()).digest())
        if digest == self.last:
            return
        ok, png = pic.save_to_bufferv("png", ["compression"], ["2"])
        if ok:
            self.send(bytes(png))
            self.last = digest

    def event(self, kind, keyboard=False):
        event = Gdk.Event.new(kind)
        event.window = self.web.get_window()
        seat = self.web.get_display().get_default_seat()
        event.set_device(seat.get_keyboard() if keyboard else seat.get_pointer())
        event.time = (GLib.get_monotonic_time() // 1000) & 0xFFFFFFFF
        return event

    def mouse(self, msg):
        kind = msg.get("kind")
        event_type = {
            "down": Gdk.EventType.BUTTON_PRESS,
            "up": Gdk.EventType.BUTTON_RELEASE,
            "move": Gdk.EventType.MOTION_NOTIFY,
            "scroll": Gdk.EventType.SCROLL,
        }.get(kind)
        if event_type is None:
            return
        event = self.event(event_type)
        event.x = event.x_root = float(msg.get("x", 0))
        event.y = event.y_root = float(msg.get("y", 0))
        event.state = self.buttons
        if kind in ("down", "up"):
            button = int(msg.get("button", 1))
            if button not in (1, 2, 3):
                return
            event.button = button
            mask = 1 << (button + 7)
            if kind == "down":
                self.web.grab_focus()
                self.buttons |= mask
            else:
                self.buttons &= ~mask
        elif kind == "scroll":
            event.direction = Gdk.ScrollDirection.SMOOTH
            event.delta_x = 0.0
            event.delta_y = -float(msg.get("dy", 0))
        self.web.event(event)

    def key(self, msg):
        text = msg.get("text", "")
        code, flags = msg.get("code"), int(msg.get("flags", 0))
        modifiers = Gdk.ModifierType(0)
        if flags & (1 << 17):
            modifiers |= Gdk.ModifierType.SHIFT_MASK
        if flags & ((1 << 18) | (1 << 20)):
            modifiers |= Gdk.ModifierType.CONTROL_MASK
        if flags & (1 << 19):
            modifiers |= Gdk.ModifierType.MOD1_MASK
        if code in KEYS:
            value = Gdk.keyval_from_name(KEYS[code])
        elif isinstance(text, str) and len(text) == 1:
            value = Gdk.unicode_to_keyval(ord(text))
        elif isinstance(text, str) and text:
            self.web.execute_editing_command_with_argument("InsertText", text)
            return
        else:
            return
        found, entries = Gdk.Keymap.get_for_display(
            self.web.get_display()
        ).get_entries_for_keyval(value)
        # Send Unicode through the same key event queue even when Xvfb has
        # no physical key for it. Mixing InsertText and key events reorders
        # characters if a single socket read includes a burst of typing.
        for kind in (Gdk.EventType.KEY_PRESS, Gdk.EventType.KEY_RELEASE):
            event = self.event(kind, True)
            event.keyval = value
            event.hardware_keycode = entries[0].keycode if found else 0
            event.state = modifiers
            self.web.event(event)

    def selection_changed(self, board, event):
        # Wait for the WebKit process to publish this copy. Clearing the
        # previous offer may also signal an owner change with no owner.
        if self.copy_request is not None and event.owner:
            board.request_text(self.selection_ready, self.copy_request)

    def expire_selection(self, token):
        if self.copy_request == token:
            self.copy_request = None
        return False

    def selection_ready(self, _board, text, token):
        if self.copy_request == token and text:
            self.copy_request = None
            if len(text.encode()) <= 2 * 1024 * 1024:
                self.send({"event": "clipboard", "id": token, "text": text})

    def dispatch(self, msg):
        op = msg.get("op")
        if op == "resize":
            self.window.resize(
                max(1, min(1920, int(msg["width"]))),
                max(1, min(1200, int(msg["height"]))),
            )
        elif op in ("load", "html"):
            self.active = True
            url = msg.get("url") or "about:blank"
            if not allowed(url):
                self.state("error", "blocked")
            elif op == "html":
                self.web.load_html(msg["html"], url)
            else:
                self.web.load_uri(url)
        elif op in ("back", "forward", "reload", "stop"):
            {
                "back": self.web.go_back,
                "forward": self.web.go_forward,
                "reload": self.web.reload,
                "stop": self.web.stop_loading,
            }[op]()
        elif op == "eval":
            self.web.evaluate_javascript(
                msg["script"], -1, None, None, None, self.evaluated, msg["id"]
            )
        elif op == "frame":
            raw = self.pixels is not None and msg.get("raw")
            if not self.frame(raw) and raw:
                self.send({"event": "idle"})
        elif op == "mouse":
            self.mouse(msg)
            if msg.get("kind") == "up":
                # The web process applies click focus asynchronously. Give it
                # one frame before forwarding keys from this same batch.
                return 16
        elif op == "paste":
            self.copy_request = None
            text = msg.get("text")
            if isinstance(text, str) and text and "\x00" not in text:
                # The renderer has a private X display. Only the explicit
                # paste action can supply the selected text to WebKit.
                self.board.set_text(text, -1)
                self.web.execute_editing_command(WebKit2.EDITING_COMMAND_PASTE)
        elif op in ("copy", "cut"):
            self.copy_request = msg["id"]
            self.board.clear()
            self.web.execute_editing_command(
                WebKit2.EDITING_COMMAND_COPY if op == "copy" else WebKit2.EDITING_COMMAND_CUT
            )
            GLib.timeout_add(1000, self.expire_selection, self.copy_request)
        elif op == "selectAll":
            self.web.execute_editing_command(WebKit2.EDITING_COMMAND_SELECT_ALL)
        elif op == "key":
            self.key(msg)


def main(path, downloads):
    parent = path.parent.stat()
    if not path.is_absolute() or parent.st_uid != os.getuid() or parent.st_mode & 0o077:
        raise SystemExit("Use a private socket directory")
    os.umask(0o077)
    os.environ["GDK_BACKEND"] = "x11"
    os.environ.pop("WAYLAND_DISPLAY", None)
    os.environ.pop("WEBKIT_DISABLE_SANDBOX_THIS_IS_DANGEROUS", None)
    Gtk.init([])
    with open(str(path) + ".pixels", "xb") as pixels, socket.socket(
        socket.AF_UNIX, socket.SOCK_STREAM
    ) as listener:
        listener.bind(str(path))
        try:
            listener.listen(1)
            listener.settimeout(45)
            client, _ = listener.accept()
            with client:
                browser = Browser(client, downloads, pixels)
                try:
                    Gtk.main()
                finally:
                    for download, (temp, _) in list(browser.transfers.items()):
                        download.cancel()
                        temp.cleanup()
        finally:
            path.unlink(missing_ok=True)
            Path(pixels.name).unlink(missing_ok=True)


if __name__ == "__main__":
    main(Path(sys.argv[1]), Path(sys.argv[2]))
