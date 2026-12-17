// SPDX-License-Identifier: GPL-3.0-or-later
#pragma once
#include <stdbool.h>
struct wlr_output;
struct sway_cursor;
void mc_pointer_init(struct wlr_output *output);
void mc_pointer_finish(struct wlr_output *output);
void mc_pointer_constrain(struct sway_cursor *cursor);
void mc_pointer_release(struct sway_cursor *cursor);
bool mc_pointer_absolute(struct sway_cursor *cursor, double x, double y,
		double *dx, double *dy);
