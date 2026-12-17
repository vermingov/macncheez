# SPDX-License-Identifier: GPL-3.0-or-later
"""Floating window frame placement in the nested display's usable area."""

from typing import ClassVar, NamedTuple


class Frame(NamedTuple):
    x: int
    y: int
    width: int
    height: int

    def command(self, vid):
        return (
            f"[con_id={vid}] resize set {self.width} px {self.height} px, "
            f"move absolute position {self.x} px {self.y} px"
        )


def frame(view):
    rect = view["rect"]
    bar = view["deco_rect"]["height"]
    return Frame(rect["x"], rect["y"] - bar, rect["width"], rect["height"] + bar)


POSITIONS = (
    "Fill",
    "Center",
    "Left",
    "Right",
    "Top",
    "Bottom",
    "Top Left",
    "Top Right",
    "Bottom Left",
    "Bottom Right",
)


def place(position, area, current):
    if position not in POSITIONS:
        raise ValueError(position)
    x, y, w, h = area
    if position == "Center":
        width, height = min(current.width, w), min(current.height, h)
        return Frame(x + (w - width) // 2, y + (h - height) // 2, width, height)
    margin = min(8, max(0, (w - 160) // 3), max(0, (h - 120) // 3))
    x += margin
    y += margin
    w -= 2 * margin
    h -= 2 * margin
    if "Right" in position:
        x += (w - margin) // 2 + margin
        w -= (w - margin) // 2 + margin
    elif "Left" in position:
        w = (w - margin) // 2
    if "Bottom" in position:
        y += (h - margin) // 2 + margin
        h -= (h - margin) // 2 + margin
    elif "Top" in position:
        h = (h - margin) // 2
    return Frame(x, y, w, h)


def workspace(tree):
    for output in tree["nodes"]:
        if output.get("type") != "output" or output.get("name") == "__i3":
            continue
        for node in output["nodes"]:
            if (
                node["type"] == "workspace"
                and node["name"] == output["current_workspace"]
            ):
                return node
    return None


def eligible_windows(space, views):
    # Sway's focus stack is most recent first. Only direct floating windows
    # can be moved independently, and only on the current workspace.
    floating = {node["id"] for node in space.get("floating_nodes", ())}
    for vid in space.get("focus", ()):
        if vid not in floating or vid not in views:
            continue
        view = views[vid]
        if (
            view.get("visible", True)
            and not view["hidden"]
            and not view["fullscreen_mode"]
        ):
            yield vid, view


class Arrangement:
    pairs: ClassVar = {
        "Left & Right": ("Left", "Right"),
        "Right & Left": ("Right", "Left"),
        "Top & Bottom": ("Top", "Bottom"),
        "Bottom & Top": ("Bottom", "Top"),
    }

    def __init__(self):
        self.previous = {}
        self.area = None
        self.eligible = {}

    def update(self, tree, views):
        space = workspace(tree)
        area = Frame(**space["rect"]) if space else None
        self.eligible = dict(eligible_windows(space, views)) if space else {}
        self.area = area
        self.previous = {
            vid: rect for vid, rect in self.previous.items() if vid in views
        }

    def pair(self, active):
        if active in self.eligible:
            for other in self.eligible:
                if other != active:
                    return active, other

    def move(self, view, position):
        if not self.area or not view or view["hidden"] or view["fullscreen_mode"]:
            return
        vid = view["id"]
        if position in self.pairs:
            pair = self.pair(vid)
            if not pair:
                return
            return "; ".join(
                self.move(self.eligible[i], side)
                for i, side in zip(pair, self.pairs[position])
            )
        if position == "Restore":
            target = self.previous.pop(vid, None)
            return target.command(vid) if target else None
        current = frame(view)
        target = place(position, self.area, current)
        self.previous.setdefault(vid, current)
        return target.command(vid)
