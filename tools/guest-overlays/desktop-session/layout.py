# SPDX-License-Identifier: GPL-3.0-or-later
"""Desktop icon positions and selection. Coordinates are logical pixels."""

import math


def bounded(value, low, high):
    return max(low, min(value, high))


class Layout:
    def __init__(self, keys, positions, size=56):
        self.keys = list(dict.fromkeys(keys))
        self.saved = {
            k: tuple(p)
            for k, p in positions.items()
            if k in self.keys
            and isinstance(p, list)
            and len(p) == 2
            and all(type(n) is int and 0 <= n < 100000 for n in p)
        }
        self.size = size
        self.selection = set()
        self.area = None
        self.cancel()

    def cancel(self):
        self.start = self.marquee = self.before = None
        self.moving = False
        self.offset = (0, 0)
        self.pressed = None

    def resize(self, width, height, bottom):
        area = width, height, bottom, self.size
        if area == self.area:
            return
        self.cancel()
        self.area = area
        self.w = max(104, self.size + 42)
        self.h = self.size + 34
        self.left, self.top = 8, 44
        self.right = max(self.left, width - self.w - 12)
        self.bottom = max(self.top, height - self.h - bottom - 8)
        self.cols = 1 + (self.right - self.left) // self.w
        self.rows = 1 + (self.bottom - self.top) // self.h
        self.points = {}
        # Keep custom positions, relocating collisions when the display shrinks.
        for key in sorted(self.keys, key=lambda k: k not in self.saved):
            if key not in self.saved:
                self.points[key] = next(
                    (p for p in self.cells() if self.clear(p)), (self.right, self.top)
                )
                continue
            x, y = self.saved[key]
            pos = bounded(x, self.left, self.right), bounded(y, self.top, self.bottom)
            self.points[key] = self.free(pos) if not self.clear(pos) else pos

    def cells(self):
        return [
            (self.right - c * self.w, self.top + r * self.h)
            for c in range(self.cols)
            for r in range(self.rows)
        ]

    def clear(self, pos, ignore=()):
        x, y = pos
        return all(
            k in ignore or abs(x - a) >= self.w - 6 or abs(y - b) >= self.h - 4
            for k, (a, b) in self.points.items()
        )

    def free(self, pos):
        cells = [p for p in self.cells() if self.clear(p)]
        return min(cells, key=lambda p: math.dist(pos, p), default=pos)

    def clean_up(self):
        self.cancel()
        cells = self.cells()
        for index, key in enumerate(self.keys):
            if index < len(cells):
                self.saved[key] = self.points[key] = cells[index]

    def position(self, key):
        x, y = self.points[key]
        if self.pressed and key in self.selection:
            return x + self.offset[0], y + self.offset[1]
        return x, y

    def bounds(self, key):
        x, y = self.points[key]
        return x + 6, y + 1, x + self.w - 6, y + self.h - 5

    def hit(self, x, y):
        for key in reversed(self.keys):
            l, t, r, b = self.bounds(key)
            if l <= x <= r and t <= y <= b:
                return key
        return None

    def press(self, x, y, extend):
        self.cancel()
        self.start = x, y
        self.before = self.selection.copy()
        self.pressed = key = self.hit(x, y)
        self.extend = extend
        if key:
            if key not in self.selection:
                self.selection = self.selection | {key} if extend else {key}
        elif not extend:
            self.selection.clear()

    def motion(self, x, y):
        if self.start is None:
            return
        a, b = self.start
        dx, dy = round(x - a), round(y - b)
        if not self.moving and dx * dx + dy * dy < 16:
            return
        self.moving = True
        if self.pressed:
            xs, ys = zip(*(self.points[k] for k in self.selection))
            self.offset = (
                bounded(dx, self.left - min(xs), self.right - max(xs)),
                bounded(dy, self.top - min(ys), self.bottom - max(ys)),
            )
        else:
            l, r = sorted((x, a))
            t, d = sorted((y, b))
            self.marquee = (l, t, r - l, d - t)
            chosen = set()
            for k in self.keys:
                x1, y1, x2, y2 = self.bounds(k)
                if x1 <= r and x2 >= l and y1 <= d and y2 >= t:
                    chosen.add(k)
            self.selection = self.before | chosen if self.extend else chosen

    def release(self, x, y, snap=False):
        if self.start is None:
            return False
        self.motion(x, y)
        changed = False
        if self.pressed and self.moving:
            dest = {k: self.position(k) for k in self.selection}
            anchor = dest[self.pressed]
            if snap or not all(self.clear(p, self.selection) for p in dest.values()):
                for nx, ny in sorted(self.cells(), key=lambda p: math.dist(anchor, p)):
                    shifted = {
                        k: (x + nx - anchor[0], y + ny - anchor[1])
                        for k, (x, y) in dest.items()
                    }
                    if all(
                        self.left <= u <= self.right
                        and self.top <= v <= self.bottom
                        and self.clear((u, v), self.selection)
                        for u, v in shifted.values()
                    ):
                        dest = shifted
                        break
                else:
                    self.cancel()
                    return False
            self.points.update(dest)
            self.saved.update(dest)
            changed = True
        elif self.pressed:
            self.selection = (
                self.before ^ {self.pressed} if self.extend else {self.pressed}
            )
        self.cancel()
        return changed
