# SPDX-License-Identifier: GPL-3.0-or-later
import unittest

from frame_theme import command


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
