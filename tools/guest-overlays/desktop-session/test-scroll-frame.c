// SPDX-License-Identifier: GPL-3.0-or-later
// Built and executed by check-scroll on its private, headless display only.
#include <linux/input-event-codes.h>
#include <stdlib.h>
#include <unistd.h>
#include <string.h>
#include <wayland-client.h>
#include "pointer.h"

static struct wl_seat *seat;
static struct zwlr_virtual_pointer_manager_v1 *manager;
static void global(void *data, struct wl_registry *registry, uint32_t id,
                   const char *name, uint32_t version) {
    if (!strcmp(name, "wl_seat"))
        seat = wl_registry_bind(registry, id, &wl_seat_interface, 1);
    else if (!strcmp(name, "zwlr_virtual_pointer_manager_v1"))
        manager = wl_registry_bind(registry, id, &zwlr_virtual_pointer_manager_v1_interface, 1);
}
static void removed(void *data, struct wl_registry *registry, uint32_t id) {}
static const struct wl_registry_listener listener = {global, removed};

int main(void) {
    if (!getenv("XDG_RUNTIME_DIR") || strncmp(getenv("XDG_RUNTIME_DIR"), "/tmp/mc-scroll.", 15)
            || getenv("WAYLAND_SOCKET")) return 2;
    struct wl_display *d = wl_display_connect("wayland-1");
    if (!d) return 2;
    struct wl_registry *r = wl_display_get_registry(d);
    wl_registry_add_listener(r, &listener, NULL);
    if (wl_display_roundtrip(d) < 0 || !seat || !manager) return 3;
    struct zwlr_virtual_pointer_v1 *p =
        zwlr_virtual_pointer_manager_v1_create_virtual_pointer(manager, seat);
    if (wl_display_roundtrip(d) < 0) return 4;
    usleep(200000);
    zwlr_virtual_pointer_v1_motion_absolute(p, 1, 50, 50, 100, 100);
    zwlr_virtual_pointer_v1_frame(p);
    if (wl_display_roundtrip(d) < 0) return 4;
    usleep(100000);
    for (unsigned i = 0; i < 32; ++i) {
        uint32_t t = i * 10 + 3;
        if (i == 16) {
            zwlr_virtual_pointer_v1_button(p, t, BTN_LEFT, WL_POINTER_BUTTON_STATE_PRESSED);
            zwlr_virtual_pointer_v1_frame(p);
        }
        // wlroots 0.20.2 stages the source for both dimensions, then
        // consumes just the active axes. First issue vertical finger
        // input alone. In the next frame the unused horizontal axis
        // retains finger while the vertical axis defaults to wheel.
        zwlr_virtual_pointer_v1_axis_source(p, WL_POINTER_AXIS_SOURCE_FINGER);
        zwlr_virtual_pointer_v1_axis(p, t+1, WL_POINTER_AXIS_VERTICAL_SCROLL, wl_fixed_from_int(4));
        zwlr_virtual_pointer_v1_frame(p);
        if (i % 2 == 0) {
            // Control case: matching axes should stay in one frame.
            zwlr_virtual_pointer_v1_axis_source(p, WL_POINTER_AXIS_SOURCE_FINGER);
        }
        zwlr_virtual_pointer_v1_axis(p, t+2, WL_POINTER_AXIS_VERTICAL_SCROLL, wl_fixed_from_int(4));
        zwlr_virtual_pointer_v1_axis(p, t+2, WL_POINTER_AXIS_HORIZONTAL_SCROLL, wl_fixed_from_int(3));
        zwlr_virtual_pointer_v1_frame(p);
        if (wl_display_roundtrip(d) < 0) return 5;
    }
    zwlr_virtual_pointer_v1_button(p, 350, BTN_LEFT, WL_POINTER_BUTTON_STATE_RELEASED);
    zwlr_virtual_pointer_v1_frame(p);
    if (wl_display_roundtrip(d) < 0) return 6;
    usleep(120000);
    wl_display_disconnect(d);
    return 0;
}
