# SPDX-License-Identifier: GPL-3.0-or-later
"""Desktop gestures and window placement, with no GUI session required."""

import json
import unittest

from arrange import POSITIONS, Arrangement, Frame, frame, place, workspace
from layout import Layout


class ShortcutTests(unittest.TestCase):
    def setUp(self):
        self.m = Layout(
            ["a", "b", "c"], {"a": [100, 100], "b": [100, 250], "c": [600, 200]}
        )
        self.m.resize(960, 720, 88)

    def click(self, x, y, extend=False):
        self.m.press(x, y, extend)
        self.assertFalse(self.m.release(x, y))

    def test_select_toggle_and_deselect(self):
        self.click(120, 120)
        self.click(120, 270, extend=True)
        self.assertEqual(self.m.selection, {"a", "b"})
        self.click(120, 120, extend=True)
        self.assertEqual(self.m.selection, {"b"})
        self.click(620, 220)
        self.assertEqual(self.m.selection, {"c"})
        self.click(350, 50)
        self.assertFalse(self.m.selection)

    def test_drag_rectangle_in_reverse_and_shrink(self):
        m = self.m
        self.click(620, 220)
        m.press(250, 350, True)
        m.motion(50, 50)
        self.assertEqual(m.marquee, (50, 50, 200, 300))
        self.assertEqual(m.selection, {"a", "b", "c"})
        self.assertFalse(m.release(120, 230))
        self.assertIsNone(m.marquee)
        self.assertEqual(m.selection, {"b", "c"})

    def test_click_jitter_is_not_a_drag(self):
        m = self.m
        m.press(120, 120, False)
        self.assertFalse(m.release(122, 122))
        self.assertEqual(m.position("a"), (100, 100))
        self.assertEqual(m.selection, {"a"})

    def test_group_drag_preview_cancel_and_commit(self):
        m = self.m
        m.selection = {"a", "b"}
        m.press(120, 120, False)
        m.motion(270, 180)
        self.assertEqual(m.position("a"), (250, 160))
        self.assertEqual(m.position("b"), (250, 310))
        self.assertEqual(m.position("c"), (600, 200))
        self.assertEqual(m.saved["a"], (100, 100))
        m.cancel()
        self.assertFalse(m.release(270, 180))
        self.assertEqual(m.position("a"), (100, 100))
        m.press(120, 120, False)
        self.assertTrue(m.release(270, 180))
        restored = Layout(m.keys, json.loads(json.dumps(m.saved)))
        restored.resize(960, 720, 88)
        self.assertEqual(restored.points, m.points)
        self.assertEqual(restored.position("b"), (250, 310))

    def test_group_constrained_to_work_area(self):
        m = self.m
        m.selection = {"a", "b"}
        m.press(120, 120, False)
        m.motion(-500, -500)
        self.assertEqual(m.position("a"), (m.left, m.top))
        self.assertTrue(m.release(5000, 5000))
        self.assertEqual(m.position("b"), (m.right, m.bottom))
        self.assertEqual(m.position("a"), (m.right, m.bottom - 150))

    def test_snap_and_collision(self):
        m = self.m
        near = m.cells()[1]
        m.press(120, 120, False)
        self.assertTrue(m.release(near[0] + 23, near[1] + 24, snap=True))
        self.assertEqual(m.position("a"), near)
        m.press(120, 270, False)
        self.assertTrue(m.release(near[0] + 20, near[1] + 20))
        self.assertEqual(m.position("a"), near)
        self.assertTrue(m.clear(m.position("b"), {"b"}))

    def test_invalid_saved_data_and_cleanup(self):
        bad = {"a": [1], "b": ["x", 5], "c": [-1, 0], "d": [True, 4], "gone": [9, 9]}
        m = Layout(["a", "a", "b", "c", "d"], bad)
        m.resize(960, 720, 88)
        self.assertEqual(m.keys, ["a", "b", "c", "d"])
        self.assertFalse(m.saved)
        m.clean_up()
        self.assertEqual([m.position(k) for k in m.keys], m.cells()[:4])
        self.assertEqual(m.saved, m.points)

    def test_shrink_avoids_collisions_and_preserves_saved_positions(self):
        m = Layout(["a", "b"], {"a": [600, 200], "b": [750, 200]})
        m.resize(960, 720, 88)
        original = m.points.copy()
        m.press(620, 220, False)
        m.motion(400, 200)
        m.resize(420, 400, 88)
        self.assertFalse(m.release(400, 200))
        for key in m.keys:
            x, y = m.position(key)
            self.assertTrue(m.left <= x <= m.right and m.top <= y <= m.bottom)
            self.assertEqual(m.hit(x + 15, y + 15), key)
        m.resize(960, 720, 88)
        self.assertEqual(m.points, original)


AREA = Frame(0, 30, 1281, 967)
VIEW = {
    "id": 41,
    "rect": {"x": 85, "y": 120, "width": 720, "height": 500},
    "deco_rect": {"y": 0, "height": 35},
    "hidden": False,
    "fullscreen_mode": 0,
}


def tree(area):
    return {
        "nodes": [
            {"type": "output", "name": "__i3"},
            {
                "type": "output",
                "name": "nested",
                "current_workspace": "2",
                "nodes": [
                    {"type": "workspace", "name": "1"},
                    {"type": "workspace", "name": "2", "rect": area._asdict()},
                ],
            },
        ]
    }


class WindowTests(unittest.TestCase):
    def test_center_includes_title_bar_and_keeps_it_accessible(self):
        self.assertEqual(frame(VIEW), Frame(85, 85, 720, 535))
        self.assertEqual(place("Center", AREA, frame(VIEW)), Frame(280, 246, 720, 535))
        self.assertEqual(place("Center", AREA, Frame(0, -35, 1550, 1100)), AREA)

    def test_position_bounds_in_offset_and_small_workspaces(self):
        for area in (AREA, Frame(150, 100, 970, 601), Frame(-300, 30, 150, 100)):
            for mode in POSITIONS:
                with self.subTest(area=area, mode=mode):
                    x, y, w, h = place(mode, area, frame(VIEW))
                    self.assertTrue(w > 0 and h > 0)
                    self.assertTrue(area.x <= x and x + w <= area.x + area.width)
                    self.assertTrue(area.y <= y and y + h <= area.y + area.height)
        with self.assertRaises(ValueError):
            place("Unknown", AREA, frame(VIEW))

    def test_quadrants_distribute_odd_pixels_without_overlap(self):
        tl = place("Top Left", AREA, frame(VIEW))
        br = place("Bottom Right", AREA, frame(VIEW))
        self.assertEqual(tl, Frame(8, 38, 628, 471))
        self.assertEqual(br, Frame(644, 517, 629, 472))

    def test_first_geometry_survives_retiling_and_restores_once(self):
        a = Arrangement()
        a.update(tree(AREA), {41: VIEW})
        self.assertEqual(a.area, AREA)
        self.assertEqual(
            a.move(VIEW, "Left"),
            "[con_id=41] resize set 628 px 951 px, move absolute position 8 px 38 px",
        )
        moved = dict(VIEW, rect={"x": 8, "y": 73, "width": 628, "height": 916})
        a.move(moved, "Right")
        self.assertEqual(a.move(moved, "Restore"), frame(VIEW).command(41))
        self.assertIsNone(a.move(moved, "Restore"))
        a.move(VIEW, "Fill")
        a.update(tree(AREA), {})
        self.assertFalse(a.previous)

    def test_unavailable_windows_are_left_alone(self):
        a = Arrangement()
        self.assertIsNone(workspace({"nodes": []}))
        self.assertIsNone(a.move(VIEW, "Fill"))
        a.update(tree(AREA), {41: VIEW})
        for view in (None, dict(VIEW, hidden=True), dict(VIEW, fullscreen_mode=1)):
            self.assertIsNone(a.move(view, "Fill"))
        self.assertFalse(a.previous)


if __name__ == "__main__":
    unittest.main()
