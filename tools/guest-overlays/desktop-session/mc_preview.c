// SPDX-License-Identifier: MIT
// One-shot scene snapshots for the private desktop overview. Never map client
// pixels into the shell or copy them onto disk. The layer owns the references.
#include <math.h>
#include <stdlib.h>
#include <string.h>
#include <wlr/types/wlr_buffer.h>
#include <wlr/types/wlr_scene.h>
#include "sway/commands.h"
#include "sway/config.h"
#include "sway/input/seat.h"
#include "sway/layers.h"
#include "sway/tree/container.h"
#include "sway/tree/view.h"

struct preview {
	struct wlr_scene_tree *tree;
	double scale;
};

static bool ignore_input(struct wlr_scene_buffer *buffer, double *sx, double *sy) {
	return false;
}

static void add_surface(struct wlr_scene_buffer *src, int x, int y, void *data) {
	struct preview *preview = data;
	if (!src->buffer) {
		return;
	}
	int width = src->dst_width;
	int height = src->dst_height;
	if (!width || !height) {
		bool rotated = src->transform & 1;
		width = rotated ? src->buffer->height : src->buffer->width;
		height = rotated ? src->buffer->width : src->buffer->height;
	}
	struct wlr_scene_buffer *copy = wlr_scene_buffer_create(preview->tree, src->buffer);
	if (!copy) {
		return;
	}
	copy->point_accepts_input = ignore_input;
	wlr_scene_buffer_set_transform(copy, src->transform);
	wlr_scene_buffer_set_source_box(copy, &src->src_box);
	wlr_scene_buffer_set_opacity(copy, src->opacity);
	wlr_scene_buffer_set_transfer_function(copy, src->transfer_function);
	wlr_scene_buffer_set_primaries(copy, src->primaries);
	wlr_scene_buffer_set_dest_size(copy, fmax(1, round(width * preview->scale)),
			fmax(1, round(height * preview->scale)));
	wlr_scene_node_set_position(&copy->node,
			round(x * preview->scale), round(y * preview->scale));
}

struct cmd_results *cmd_mc_preview(int argc, char **argv) {
	struct sway_container *con = config->handler_context.container;
	struct sway_seat *seat = config->handler_context.seat;
	struct wlr_layer_surface_v1 *overlay = seat ? seat->focused_layer : NULL;
	if (!con || !con->view || !con->current.workspace || con->node.destroying ||
			!overlay || !overlay->data || !overlay->surface->mapped ||
			overlay->current.layer != ZWLR_LAYER_SHELL_V1_LAYER_OVERLAY ||
			!overlay->namespace || strcmp(overlay->namespace, "macncheez-overview")) {
		return cmd_results_new(CMD_FAILURE, "No active desktop overview or window");
	}
	if (argc != 4) {
		return cmd_results_new(CMD_INVALID, "Expected mc_preview x y width height");
	}
	int box[4];
	for (int i = 0; i < 4; ++i) {
		char *end;
		long value = strtol(argv[i], &end, 10);
		if (end == argv[i] || *end || value < (i < 2 ? 0 : 1) || value > 32768) {
			return cmd_results_new(CMD_INVALID, "Invalid overview bounds");
		}
		box[i] = value;
	}
	double w = con->current.content_width, h = con->current.content_height;
	if (w <= 0 || h <= 0) {
		return cmd_results_new(CMD_FAILURE, "Empty surface");
	}
	struct sway_layer_surface *layer = overlay->data;
	struct preview preview = {
		.tree = wlr_scene_tree_create(layer->scene->tree),
		.scale = fmin(1.0, fmin(box[2] / w, box[3] / h)),
	};
	if (!preview.tree) {
		return cmd_results_new(CMD_FAILURE, "Could not allocate overview");
	}
	wlr_scene_node_set_position(&preview.tree->node,
		box[0] + round((box[2] - w * preview.scale) / 2),
		box[1] + round((box[3] - h * preview.scale) / 2));
	wlr_scene_node_for_each_buffer(&con->view->content_tree->node, add_surface, &preview);
	return cmd_results_new(CMD_SUCCESS, NULL);
}
