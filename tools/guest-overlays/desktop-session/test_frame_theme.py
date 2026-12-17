# SPDX-License-Identifier: GPL-3.0-or-later
import unittest

from frame_theme import command, needs_frame, restore


def luminance(color):
    channels = [v / 255 for v in bytes.fromhex(color[1:])]
    linear = [
        c / 12.92 if c <= 0.04045 else ((c + 0.055) / 1.055) ** 2.4 for c in channels
    ]
    return sum(c * w for c, w in zip(linear, (0.2126, 0.7152, 0.0722)))


class FrameThemeTest(unittest.TestCase):
    def test_title_bar_colors(self):
        for dark in (True, False):
            classes = []
            for entry in command(dark).split(";"):
                name, *colors = entry.split()
                classes.append(name)
                self.assertEqual(len(colors), 5)
                for color in colors:
                    self.assertRegex(color, r"^#[0-9a-f]{6}$")
                background, text = map(luminance, colors[1:3])
                self.assertEqual(text > background, dark)
                low, high = sorted((background, text))
                self.assertGreaterEqual((high + 0.05) / (low + 0.05), 4.5)
            self.assertCountEqual(
                classes,
                ["client.focused", "client.focused_inactive", "client.unfocused"],
            )

    def test_opt_in_initial_frame_and_late_loss_of_controls(self):
        normal = {"visible": True, "app_id": "Demo", "border": "normal"}
        frameless = dict(normal, border="csd")
        self.assertTrue(needs_frame(frameless, None))
        self.assertTrue(needs_frame(frameless, normal))
        self.assertFalse(needs_frame(frameless, frameless))
        self.assertFalse(needs_frame(normal, normal))
        self.assertFalse(needs_frame(dict(frameless, hidden=True), None))
        self.assertFalse(needs_frame(dict(frameless, fullscreen_mode=1), normal))
        self.assertEqual(
            restore(8),
            "[con_id=8] fullscreen disable, floating enable, border normal 1",
        )
        self.assertTrue(restore(8, center=True).endswith("move position center"))
