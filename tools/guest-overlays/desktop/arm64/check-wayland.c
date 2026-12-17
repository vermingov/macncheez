// SPDX-License-Identifier: GPL-3.0-or-later
#include <elfcalls.h>
extern struct elf_calls *_elfcalls;
extern int puts(const char *);
extern char *getenv(const char *);
struct wl_display;
struct wl_event_queue;
struct wl_proxy;
#define LOAD(type, name, ...) \
    type (*name)(__VA_ARGS__) = ELFCALLS_SIGN(ELFCALL(_elfcalls, dlsym)(lib, #name)); \
    if (!name) { puts("missing " #name); return 2; }
int main(void)
{
    void *lib = ELFCALL(_elfcalls, dlopen)("libwayland-client.so.0");
    if (!lib) { puts(ELFCALL(_elfcalls, dlerror)()); return 1; }
    LOAD(struct wl_display *, wl_display_connect, const char *)
    LOAD(void, wl_display_disconnect, struct wl_display *)
    LOAD(int, wl_display_get_fd, struct wl_display *)
    LOAD(int, wl_display_roundtrip, struct wl_display *)
    LOAD(int, wl_display_get_error, struct wl_display *)
    LOAD(int, wl_display_flush, struct wl_display *)
    LOAD(int, wl_display_dispatch_pending, struct wl_display *)
    LOAD(int, wl_display_prepare_read, struct wl_display *)
    LOAD(void, wl_display_cancel_read, struct wl_display *)
    LOAD(struct wl_event_queue *, wl_display_create_queue, struct wl_display *)
    LOAD(void, wl_event_queue_destroy, struct wl_event_queue *)
    LOAD(int, wl_display_roundtrip_queue, struct wl_display *, struct wl_event_queue *)

    LOAD(void *, wl_proxy_create_wrapper, void *)
    LOAD(void, wl_proxy_wrapper_destroy, void *)
    LOAD(void, wl_proxy_set_queue, struct wl_proxy *, struct wl_event_queue *)
    LOAD(uint32_t, wl_proxy_get_version, struct wl_proxy *)
    if (ELFCALL(_elfcalls, dlsym)(lib, "wl_proxy_marshal")) return 3;
    if (!ELFCALL(_elfcalls, dlerror)()) return 4;
    if (ELFCALL(_elfcalls, dlsym)(lib, "wl_proxy_marshal_array_flags")) return 16;
    if (!ELFCALL(_elfcalls, dlerror)()) return 17;
    struct wl_display *d = wl_display_connect(0);
    if (!d || wl_display_get_fd(d) < 0 || wl_display_get_error(d)) return 5;
    if (wl_display_flush(d) < 0 || wl_display_roundtrip(d) < 0) return 6;
    puts("PASS compositor roundtrip");
    if (wl_display_dispatch_pending(d) < 0 || wl_display_prepare_read(d) < 0) return 14;
    wl_display_cancel_read(d);
    if (wl_display_roundtrip(d) < 0) return 15;
    puts("PASS cancel prepared read and resume");
    struct wl_event_queue *q = wl_display_create_queue(d);
    if (!q || wl_display_roundtrip_queue(d, q) < 0) return 7;
    puts("PASS event queue roundtrip");
    struct wl_proxy *display = wl_proxy_create_wrapper(d);
    if (!display) return 13;
    uint32_t version = wl_proxy_get_version(display);
    wl_proxy_set_queue(display, q);
    if (wl_display_roundtrip_queue(d, q) < 0) return 11;
    wl_proxy_set_queue(display, 0);
    if (wl_display_roundtrip_queue(d, q) < 0 || wl_display_roundtrip(d) < 0 ||
        version != wl_proxy_get_version(display)) return 12;
    wl_proxy_wrapper_destroy(display);
    puts("PASS set and restore proxy wrapper queue");
    struct wl_display *other = wl_display_connect(getenv("WAYLAND_DISPLAY"));
    if (!other || wl_display_roundtrip_queue(other, q) >= 0) return 8;
    wl_event_queue_destroy(q);
    if (wl_display_roundtrip_queue(d, q) >= 0) return 9;
    wl_display_disconnect(other);
    wl_display_disconnect(d);
    struct wl_display *next = wl_display_connect(0);
    if (!next || next == d || wl_display_roundtrip(next) < 0) return 18;
    wl_display_disconnect(next);
    if (wl_display_get_fd(d) >= 0 || wl_display_get_fd((struct wl_display *)0x1234) >= 0) return 10;
    puts("PASS stale, cross-display and invalid handles rejected");
    return 0;
}
