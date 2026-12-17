# SPDX-License-Identifier: GPL-3.0-or-later
"""Exercise the Window menu against synthetic compositor snapshots."""

import os
import unittest
from unittest.mock import patch

from arrange import Arrangement, Frame, frame

with patch.dict(
    os.environ,
    {
        "HOME": "/nonexistent",
        "LANG": "C.UTF-8",
        "MC_SESSION": "/nonexistent",
        "MACNCHEEZ_ROOT": "/nonexistent",
        "GDK_BACKEND": "wayland",
        "WAYLAND_DISPLAY": "/nonexistent/wayland",
    },
    clear=True,
):
    import shell


def window(vid, **kwargs):
    return {
        "id": vid,
        "app_id": "Demo",
        "rect": {"x": vid * 7, "y": 120, "width": 720, "height": 500},
        "deco_rect": {"height": 35},
        "fullscreen_mode": 0,
        **kwargs,
    }


class PairTests(unittest.TestCase):
    def setUp(self):
        self.ui = object.__new__(shell.Desktop)
        self.ui.arrangement = Arrangement()
        self.ui.hidden = []
        self.ui.active = 41
        self.send = self.enterContext(patch.object(shell, "ipc"))
        self.snapshot(window(41), window(42), window(43))

    def snapshot(self, *windows):
        workspace = {
            "type": "workspace",
            "name": "current",
            "rect": Frame(0, 30, 1281, 967)._asdict(),
            "floating_nodes": list(windows),
            "nodes": [window(50)],
            "focus": [41, 50, 42, 43],
        }
        tree = {
            "nodes": [
                {
                    "type": "output",
                    "name": "__i3",
                    "nodes": [
                        {"name": "__i3_scratch", "floating_nodes": [window(51)]},
                    ],
                },
                {
                    "type": "output",
                    "current_workspace": "current",
                    "nodes": [
                        {
                            "type": "workspace",
                            "name": "other",
                            "floating_nodes": [window(52)],
                        },
                        workspace,
                    ],
                },
            ]
        }
        self.ui.views = {v["id"]: v for v in shell.windows(tree)}
        self.ui.arrangement.update(tree, self.ui.views)

    def moves(self):
        rows = dict(filter(None, self.ui.window_menu()))["Move & Resize"]
        return dict(filter(None, rows))

    def test_active_first_and_recent_second_in_one_ipc_request(self):
        left, right = Frame(8, 38, 628, 951), Frame(644, 38, 629, 951)
        top, bottom = Frame(8, 38, 1265, 471), Frame(8, 517, 1265, 472)
        for label, first, second in (
            ("Left & Right", left, right),
            ("Right & Left", right, left),
            ("Top & Bottom", top, bottom),
            ("Bottom & Top", bottom, top),
        ):
            with self.subTest(label=label):
                self.moves()[label]()
                self.send.assert_called_once_with(
                    first.command(41) + "; " + second.command(42)
                )
                self.send.reset_mock()

    def test_independent_restore_retains_pre_tile_geometry(self):
        self.moves()["Left & Right"]()
        rect = {"x": 8, "y": 73, "width": 628, "height": 916}
        self.snapshot(window(41, rect=rect), window(42, rect=dict(rect, x=644)))
        self.moves()["Bottom & Top"]()
        for vid in (42, 41):
            self.ui.active = vid
            self.moves()["Return to Previous Size"]()
            self.send.assert_called_with(frame(window(vid)).command(vid))
            self.assertIsNone(self.moves()["Return to Previous Size"])

    def test_skip_ineligible_windows(self):
        self.snapshot(window(41), window(42, fullscreen_mode=1), window(43))
        self.assertEqual(self.ui.arrangement.pair(41), (41, 43))
        self.snapshot(window(41), window(42, visible=False))
        self.assertNotIn("Left & Right", self.moves())
        self.assertIsNone(self.ui.arrangement.move(self.ui.views[41], "Left & Right"))
        self.assertFalse(self.ui.arrangement.previous)

    def test_stale_menu_does_not_move_a_different_pair(self):
        select = self.moves()["Top & Bottom"]
        self.snapshot(window(41), window(43))
        select()
        self.send.assert_not_called()
        self.assertFalse(self.ui.arrangement.previous)


if __name__ == "__main__":
    unittest.main()
