# SPDX-License-Identifier: GPL-3.0-or-later
"""No display or desktop session is needed to exercise notification history."""

import unittest
from types import SimpleNamespace
from unittest.mock import Mock

from notifications import Center


class NotificationTest(unittest.TestCase):
    def setUp(self):
        self.desktop = SimpleNamespace(apps={"demo": object()}, open=Mock())
        self.center = Center(self.desktop)

    def test_session_and_order(self):
        self.center.post("One", "Body")
        self.center.post("Two", "Body")
        self.assertEqual([n.title for n in self.center.notices], ["Two", "One"])
        self.assertFalse(Center(self.desktop).notices)
        self.center.dismiss()
        self.assertFalse(self.center.notices)

    def test_duplicate_and_stale(self):
        self.center.post("Updated", "Demo", "demo")
        self.center.post("Updated", "Demo", "demo")
        first, second = self.center.notices
        self.center.dismiss(first)
        self.center.activate(first)
        self.desktop.open.assert_not_called()
        self.center.activate(second)
        self.desktop.open.assert_called_once_with("demo")
        self.assertFalse(self.center.notices)

    def test_bound_and_removed_application(self):
        for i in range(35):
            self.center.post(str(i), "body", "gone")
        self.assertEqual(len(self.center.notices), 32)
        self.assertEqual(self.center.notices[-1].title, "3")
        self.center.activate(self.center.notices[0])
        self.desktop.open.assert_not_called()
        self.assertEqual(len(self.center.notices), 32)
