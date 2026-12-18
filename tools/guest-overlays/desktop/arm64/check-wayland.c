// SPDX-License-Identifier: GPL-3.0-or-later
#include <elfcalls.h>
extern struct elf_calls *_elfcalls;
extern int puts(const char *);
extern char *getenv(const char *);
struct wl_display;
struct wl_event_queue;
struct wl_proxy;
struct descriptor { const char *name; int version; };
struct event { const char *name, *signature; const void *const *types; };
typedef int (*dispatch_fn)(const void *, struct wl_proxy *, uint32_t, const struct event *, uintptr_t *);
static struct wl_proxy *registry_proxy, *sync_proxy;
static unsigned globals_seen, sync_seen, invalid;
static void *(*user_data)(struct wl_proxy *);
static void (*release)(struct wl_proxy *);
extern int strcmp(const char *, const char *);
// Create an xdg-shell toplevel using real guest file descriptors and pixels.
// This tests the bridge independently of AppKit and its font dependencies.
extern int mkstemp(char *), close(int), unlink(const char *);
extern long read(int, void *, unsigned long);
extern long write(int, const void *, unsigned long);
static unsigned compositor_name, shell_name, shm_name, seat_name, serial;
static int capabilities_seen;
static struct wl_proxy *(*send_request)(struct wl_proxy *, uint32_t,
                                        const struct descriptor *, uint32_t, uint32_t, const uintptr_t *);
static int seat_event(const void *cookie, struct wl_proxy *proxy, uint32_t opcode,
                      const struct event *event, uintptr_t *args)
{
    if (!opcode && !strcmp(event->name, "capabilities") && !strcmp(event->signature, "u"))
        capabilities_seen = 1;
    return 0;
}
static int configure(const void *cookie, struct wl_proxy *proxy, uint32_t opcode,
                     const struct event *event, uintptr_t *args)
{
    if (!opcode && !strcmp(event->name, "configure")) {
        serial = args[0];
        send_request(proxy, 4, 0, 1, 0, args);
    }
    return 0;
}
static struct wl_proxy *bind_one(unsigned id, const char *name, unsigned version)
{
    struct descriptor iface = {name, version};
    return send_request(registry_proxy, 0, &iface, version, 0, (uintptr_t[]){id, (uintptr_t)name, version, 0});
}
static int paint(struct wl_display *display, struct wl_event_queue *queue,
                 int (*roundtrip)(struct wl_display *, struct wl_event_queue *),
                 int (*listen)(struct wl_proxy *, dispatch_fn, const void *, void *))
{
    if (!compositor_name || !shell_name || !shm_name) return 40;
    struct wl_proxy *compositor = bind_one(compositor_name, "wl_compositor", 4);
    struct wl_proxy *shell = bind_one(shell_name, "xdg_wm_base", 1);
    struct wl_proxy *shm = bind_one(shm_name, "wl_shm", 1);
    if (!compositor || !shell || !shm) return 41;
    const struct descriptor surface_type = {"wl_surface", 4}, xdg_type = {"xdg_surface", 1};
    const struct descriptor toplevel_type = {"xdg_toplevel", 1};
    uintptr_t zero = 0;
    struct wl_proxy *surface = send_request(compositor, 0, &surface_type, 4, 0, &zero);
    struct wl_proxy *xdg = send_request(shell, 2, &xdg_type, 1, 0, (uintptr_t[]){0, (uintptr_t)surface});
    if (!surface || !xdg || listen(xdg, configure, 0, 0)) return 42;
    struct wl_proxy *toplevel = send_request(xdg, 1, &toplevel_type, 1, 0, &zero);
    if (!toplevel) return 43;
    send_request(toplevel, 2, 0, 1, 0, (uintptr_t[]){(uintptr_t)"MacnCheez"});
    send_request(surface, 6, 0, 4, 0, 0);
    if (roundtrip(display, queue) < 0 || !serial) return 44;
    static uint32_t pixels[160 * 120];
    for (unsigned i = 0; i < 160 * 120; ++i) pixels[i] = 0xff4080c0;
    char file[] = "/Volumes/SystemRoot/tmp/wl-test.XXXXXX";
    int fd = mkstemp(file);
    if (fd < 0) return 45;
    if (write(fd, pixels, sizeof(pixels)) != sizeof(pixels)) return 51;
    const struct descriptor pool_type = {"wl_shm_pool", 1}, buffer_type = {"wl_buffer", 1};
    struct wl_proxy *pool = send_request(shm, 0, &pool_type, 1, 0, (uintptr_t[]){0, fd, sizeof(pixels)});
    close(fd);
    unlink(file); // The entire temporary filesystem is discarded on exit.
    if (!pool) return 46;
    struct wl_proxy *buffer = send_request(pool, 0, &buffer_type, 1, 0,
                                            (uintptr_t[]){0, 0, 160, 120, 640, 0});
    if (!buffer) return 47;
    const struct descriptor frame_type = {"wl_callback", 1};
    if (send_request(surface, 3, &frame_type, 5, 0, &zero)) return 54;
    struct wl_proxy *frame = send_request(surface, 3, &frame_type, 4, 0, &zero);
    if (!frame) return 55;
    send_request(surface, 1, 0, 4, 0, (uintptr_t[]){(uintptr_t)buffer, 0, 0});
    send_request(surface, 2, 0, 4, 0, (uintptr_t[]){0, 0, 160, 120});
    send_request(surface, 6, 0, 4, 0, 0);
    if (roundtrip(display, queue) < 0) return 48;
    // Keep the buffer live until the host observes the mapped window.
    char ack;
    if (read(0, &ack, 1) != 1 || ack != 'Y') return 52;
    send_request(toplevel, 0, 0, 1, 1, 0);
    send_request(xdg, 0, 0, 1, 1, 0);
    release(frame);
    send_request(surface, 0, 0, 4, 1, 0);
    send_request(buffer, 0, 0, 1, 1, 0);
    send_request(pool, 1, 0, 1, 1, 0);
    send_request(shell, 0, 0, 1, 1, 0);
    release(shm);
    release(compositor);
    if (roundtrip(display, queue) < 0) return 49;
    puts("PASS xdg-shell configure, shared-memory window and teardown");
    return 0;
}
static int receive(const void *cookie, struct wl_proxy *proxy, uint32_t opcode,
                   const struct event *event, uintptr_t *args)
{
    if (cookie != &invalid || user_data(proxy) != &sync_seen || !event || !args ||
        !event->types || event->types[0]) {
        ++invalid;
        return -1;
    }
    if (proxy == registry_proxy && !opcode && !strcmp(event->name, "global") &&
        !strcmp(event->signature, "usu") && args[0] && args[1] && args[2]) {
        const char *name = (const char *)args[1];
        if (!strcmp(name, "wl_compositor")) { ++globals_seen; compositor_name = args[0]; }
        if (!strcmp(name, "wl_seat")) seat_name = args[0];
        if (!strcmp(name, "wl_shm")) shm_name = args[0];
        if (!strcmp(name, "xdg_wm_base")) shell_name = args[0];
    } else if (proxy == sync_proxy && !opcode && !strcmp(event->name, "done") &&
               !strcmp(event->signature, "u")) {
        ++sync_seen;
        release(proxy);
    } else ++invalid;
    return 0;
}
#define LOAD(type, name, ...) \
    type (*name)(__VA_ARGS__) = ELFCALLS_SIGN(ELFCALL(_elfcalls, dlsym)(lib, #name)); \
    if (!name) { puts("missing " #name); return 2; }
static int check_keyboard(void)
{
    void *lib = ELFCALL(_elfcalls, dlopen)("libxkbcommon.so.0");
    if (!lib) return 30;
    LOAD(void *, xkb_context_new, unsigned)
    LOAD(void, xkb_context_unref, void *)
    LOAD(void *, xkb_keymap_new_from_names, void *, const char **, unsigned)
    LOAD(void, xkb_keymap_unref, void *)
    LOAD(const char *, xkb_keymap_layout_get_name, void *, unsigned)
    LOAD(unsigned, xkb_keymap_mod_get_index, void *, const char *)
    LOAD(int, xkb_keymap_key_get_syms_by_level, void *, unsigned, unsigned, unsigned, const unsigned **)
    LOAD(void *, xkb_state_new, void *)
    LOAD(void, xkb_state_unref, void *)
    LOAD(int, xkb_state_key_get_utf8, void *, unsigned, char *, uintptr_t)
    LOAD(unsigned, xkb_state_key_get_one_sym, void *, unsigned)
    LOAD(unsigned, xkb_state_update_mask, void *, unsigned, unsigned, unsigned, unsigned, unsigned, unsigned)
    LOAD(unsigned, xkb_keysym_to_utf32, unsigned)
    LOAD(int, xkb_keysym_get_name, unsigned, char *, uintptr_t)
    const char *names[] = {"evdev", "pc105", "dk", 0, 0};
    void *context = xkb_context_new(0);
    if (!context || xkb_state_new(context)) return 31;
    void *map = xkb_keymap_new_from_names(context, names, 0);
    if (!map || !xkb_keymap_layout_get_name(map, 0) || xkb_keymap_layout_get_name(map, 99)) return 32;
    void *state = xkb_state_new(map);
    const unsigned *symbols = 0;
    if (!state || xkb_keymap_key_get_syms_by_level(map, 11, 0, 2, &symbols) != 1 ||
        !symbols || symbols[0] != '@') return 33;
    unsigned mod = xkb_keymap_mod_get_index(map, "Mod5");
    char text[8] = {0};
    if (mod >= 32 || xkb_state_key_get_one_sym(state, 11) != '2') return 34;
    xkb_state_update_mask(state, 1u << mod, 0, 0, 0, 0, 0);
    if (xkb_state_key_get_utf8(state, 11, text, sizeof(text)) != 1 || strcmp(text, "@")) return 35;
    xkb_state_update_mask(state, 0, 0, 0, 0, 0, 0);
    if (xkb_state_key_get_utf8(state, 47, 0, 0) != 2 ||
        xkb_state_key_get_utf8(state, 47, text, sizeof(text)) != 2 || strcmp(text, "æ") ||
        xkb_keysym_to_utf32(xkb_state_key_get_one_sym(state, 47)) != 0xe6 ||
        xkb_keysym_get_name('@', text, sizeof(text)) != 2 || strcmp(text, "at")) return 36;
    xkb_state_unref(state);
    xkb_keymap_unref(map);
    xkb_context_unref(context);
    if (xkb_state_new(map)) return 37;
    puts("PASS Danish keymap, AltGr+2, UTF-8 and stale keyboard handles");
    return 0;
}

int main(void)
{
    int keyboard = check_keyboard();
    if (keyboard) return keyboard;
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
    LOAD(struct wl_proxy *, wl_proxy_marshal_array_flags, struct wl_proxy *, uint32_t,
         const struct descriptor *, uint32_t, uint32_t, const uintptr_t *)
    LOAD(void, wl_proxy_destroy, struct wl_proxy *)
    LOAD(uint32_t, wl_proxy_get_id, struct wl_proxy *)
    LOAD(int, wl_proxy_add_dispatcher, struct wl_proxy *, dispatch_fn, const void *, void *)
    LOAD(void *, wl_proxy_get_user_data, struct wl_proxy *)
    user_data = wl_proxy_get_user_data;
    release = wl_proxy_destroy;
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
    const struct descriptor registry = {"wl_registry", 1}, callback = {"wl_callback", 1};
    const uintptr_t new_id = 0, invalid_id = 1;
    if (wl_proxy_marshal_array_flags(display, 0, &registry, version, 0, &new_id) ||
        wl_proxy_marshal_array_flags(display, 1, &registry, version, 0, &invalid_id) ||
        wl_proxy_marshal_array_flags(display, 1, &registry, version, 1, &new_id)) return 16;
    struct wl_proxy *globals = wl_proxy_marshal_array_flags(display, 1, &registry, version, 0, &new_id);
    struct wl_proxy *done = wl_proxy_marshal_array_flags(display, 0, &callback, version, 0, &new_id);
    registry_proxy = globals;
    sync_proxy = done;
    if (!globals || !done || wl_proxy_get_user_data(globals) ||
        wl_proxy_add_dispatcher(globals, receive, &invalid, &sync_seen) ||
        wl_proxy_add_dispatcher(done, receive, &invalid, &sync_seen) ||
        !wl_proxy_add_dispatcher(globals, receive, 0, 0)) return 21;
    if (wl_proxy_get_id(globals) <= 1 || wl_proxy_get_id(done) <= 1 ||
        wl_proxy_get_id(globals) == wl_proxy_get_id(done) ||
        wl_proxy_get_version(globals) != version || wl_display_roundtrip_queue(d, q) < 0) return 17;
    wl_proxy_set_queue(display, 0);
    // The new proxies still own the queue even after resetting their wrapper.
    wl_event_queue_destroy(q);
    if (wl_display_roundtrip_queue(d, q) < 0) return 19;
    if (invalid || globals_seen != 1 || sync_seen != 1 ||
        wl_proxy_get_id(done) != UINT32_MAX || user_data(done)) return 22;
    puts("PASS guest registry callbacks, nested user data and self-destruction");
    send_request = wl_proxy_marshal_array_flags;
    if (!seat_name) return 56;
    struct wl_proxy *seat = bind_one(seat_name, "wl_seat", 5);
    if (!seat || wl_proxy_add_dispatcher(seat, seat_event, 0, 0) ||
        wl_display_roundtrip_queue(d, q) < 0 || !capabilities_seen) return 57;
    // The test seat can have no devices. A wrongly typed constructor
    // must be rejected locally before libwayland sees the request.
    const struct descriptor keyboard_type = {"wl_keyboard", 5};
    if (send_request(seat, 0, &keyboard_type, 5, 0, &new_id)) return 58;
    send_request(seat, 3, 0, 5, 1, 0);
    if (wl_display_roundtrip_queue(d, q) < 0) return 59;
    puts("PASS seat capabilities, typed constructor and release");
    int status = paint(d, q, wl_display_roundtrip_queue, wl_proxy_add_dispatcher);
    if (status) return status;
    wl_proxy_destroy(globals);
    if (wl_proxy_get_id(globals) != UINT32_MAX || wl_display_get_error(d)) return 20;
    puts("PASS registry and sync constructors, queue inheritance and proxy release");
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
