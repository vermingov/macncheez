// SPDX-License-Identifier: GPL-3.0-or-later
// Bridge Desktop's single nested Wayland output to its parent compositor.
#include <string.h>
#include <wayland-client.h>
#include <wlr/backend/wayland.h>
#include <wlr/types/wlr_cursor.h>
#include "pointer-constraints-unstable-v1-client-protocol.h"
#include "sway/input/cursor.h"
#include "sway/server.h"
#include "mc_pointer.h"

static struct {
	struct wlr_output *output;
	struct wl_display *display;
	struct wl_registry *registry;
	struct wl_seat *seat;
	struct wl_pointer *pointer;
	struct zwp_pointer_constraints_v1 *constraints;
	uint32_t relative_id;
	struct zwp_locked_pointer_v1 *lock;
	struct sway_cursor *cursor;
	double x, y;
} parent;

static void locked(void *data, struct zwp_locked_pointer_v1 *lock) {
	// wlroots already forwards the parent relative stream.
}

static void unlocked(void *data, struct zwp_locked_pointer_v1 *lock) {
	// A parent focus change or emergency escape cancels capture on both sides.
	if (parent.cursor) {
		sway_cursor_constrain(parent.cursor, NULL);
	}
}

static const struct zwp_locked_pointer_v1_listener events = {
	.locked = locked, .unlocked = unlocked,
};

static void capture(void) {
	if (!parent.cursor || !parent.pointer || !parent.constraints ||
			!parent.relative_id || parent.lock) {
		return;
	}
	parent.lock = zwp_pointer_constraints_v1_lock_pointer(parent.constraints,
		wlr_wl_output_get_surface(parent.output), parent.pointer, NULL,
		ZWP_POINTER_CONSTRAINTS_V1_LIFETIME_ONESHOT);
	zwp_locked_pointer_v1_add_listener(parent.lock, &events, NULL);
	wl_display_flush(parent.display);
}

void mc_pointer_release(struct sway_cursor *cursor) {
	if (!cursor || parent.cursor != cursor) {
		return;
	}
	parent.cursor = NULL;
	if (parent.lock) {
		zwp_locked_pointer_v1_destroy(parent.lock);
		parent.lock = NULL;
		wl_display_flush(parent.display);
	}
}

void mc_pointer_constrain(struct sway_cursor *cursor) {
	mc_pointer_release(cursor);
	if (parent.output && cursor->active_constraint &&
			cursor->active_constraint->type == WLR_POINTER_CONSTRAINT_V1_LOCKED) {
		parent.cursor = cursor;
		parent.x = cursor->cursor->x;
		parent.y = cursor->cursor->y;
		capture();
	}
}

bool mc_pointer_absolute(struct sway_cursor *cursor, double x, double y,
		double *dx, double *dy) {
	if (parent.cursor != cursor) {
		return false;
	}
	// The guest pointer stays frozen. On parents without relative input,
	// difference consecutive samples instead of accumulating from the anchor.
	*dx = x - parent.x;
	*dy = y - parent.y;
	parent.x = x;
	parent.y = y;
	return parent.relative_id != 0;
}

static void capabilities(void *data, struct wl_seat *seat, uint32_t caps) {
	if (caps & WL_SEAT_CAPABILITY_POINTER) {
		if (!parent.pointer) {
			parent.pointer = wl_seat_get_pointer(seat);
			capture();
		}
	} else if (parent.pointer) {
		mc_pointer_release(parent.cursor);
		wl_pointer_release(parent.pointer);
		parent.pointer = NULL;
	}
}

static void seat_name(void *data, struct wl_seat *seat, const char *name) {}
static const struct wl_seat_listener seat_events = {
	.capabilities = capabilities, .name = seat_name,
};

static void global(void *data, struct wl_registry *registry, uint32_t id,
		const char *interface, uint32_t version) {
	if (!parent.seat && version >= 5 && !strcmp(interface, "wl_seat")) {
		parent.seat = wl_registry_bind(registry, id, &wl_seat_interface, 5);
		wl_seat_add_listener(parent.seat, &seat_events, NULL);
	} else if (!strcmp(interface, zwp_pointer_constraints_v1_interface.name)) {
		parent.constraints = wl_registry_bind(registry, id,
			&zwp_pointer_constraints_v1_interface, 1);
	} else if (!strcmp(interface, "zwp_relative_pointer_manager_v1")) {
		parent.relative_id = id;
	}
	capture();
}

static void removed(void *data, struct wl_registry *registry, uint32_t id) {
	if (id == parent.relative_id) {
		parent.relative_id = 0;
		mc_pointer_release(parent.cursor);
	}
}
static const struct wl_registry_listener globals = {
	.global = global, .global_remove = removed,
};

void mc_pointer_init(struct wlr_output *output) {
	if (parent.output) {
		return;
	}
	parent.output = output;
	parent.display = wlr_wl_backend_get_remote_display(output->backend);
	parent.registry = wl_display_get_registry(parent.display);
	wl_registry_add_listener(parent.registry, &globals, NULL);
	wl_display_flush(parent.display);
}

void mc_pointer_finish(struct wlr_output *output) {
	if (parent.output != output) {
		return;
	}
	mc_pointer_release(parent.cursor);
	if (parent.pointer) wl_pointer_release(parent.pointer);
	if (parent.seat) wl_seat_destroy(parent.seat);
	if (parent.constraints) zwp_pointer_constraints_v1_destroy(parent.constraints);
	wl_registry_destroy(parent.registry);
	memset(&parent, 0, sizeof(parent));
}
