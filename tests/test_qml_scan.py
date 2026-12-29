# SPDX-License-Identifier: GPL-3.0-or-later
"""QML static scan regression: duplicate ids/handlers/properties and
uppercase property names fail Qt's QML loader on-box (Rocky/Angel lesson)."""
import collections
import glob
import os
import re
import unittest

QML = sorted(glob.glob(os.path.join(os.path.dirname(__file__), "..", "qml", "*.qml")))


def scan(path):
    src = open(path).read()
    lines = src.splitlines()
    ids = [m.group(1) for l in lines for m in [re.match(r"\s*id:\s*(\w+)", l)] if m]
    dup_ids = [k for k, c in collections.Counter(ids).items() if c > 1]
    upper = [l.strip() for l in lines
             if re.match(r"\s*(readonly\s+)?property\s+\w+\s+[A-Z]", l)]
    clean = re.sub(r'"(?:\\.|[^"\\])*"', '""', src)
    clean = re.sub(r"'(?:\\.|[^'\\])*'", "''", clean)
    clean = re.sub(r"//[^\n]*", "", clean)
    stack, issues = [{}], []
    for i, line in enumerate(clean.splitlines(), 1):
        m = re.match(r"\s*(?:readonly\s+)?property\s+(?:\w+(?:<[^>]+>)?)\s+(\w+)", line)
        names = []
        if m:
            names.append("property:" + m.group(1))
        m = re.match(r"\s*(on[A-Z]\w*|[a-z]\w*)\s*:(?!=)", line)
        if m:
            names.append(m.group(1))
        for name in names:
            if name in stack[-1]:
                issues.append((i, name, stack[-1][name]))
            stack[-1][name] = i
        for ch in line:
            if ch == "{":
                stack.append({})
            elif ch == "}" and len(stack) > 1:
                stack.pop()
    return ids, dup_ids, upper, issues


class QmlScan(unittest.TestCase):
    def test_qml_files_present(self):
        self.assertTrue(QML)

    def test_no_duplicate_ids_or_uppercase_properties(self):
        for f in QML:
            ids, dup, upper, _ = scan(f)
            self.assertEqual(dup, [], f"{f} duplicate ids")
            self.assertEqual(upper, [], f"{f} uppercase properties")
            self.assertEqual(len(ids), len(set(ids)), f)

    def test_no_duplicate_handlers_or_properties_per_scope(self):
        for f in QML:
            _, _, _, issues = scan(f)
            self.assertEqual(issues, [], f"{f} scope duplicates {issues}")


if __name__ == "__main__":
    unittest.main()


class OverlayPlacement(unittest.TestCase):
    """Joel on-box: talking bubble/sign rendered below the dock."""

    def test_overlays_clamp_above_dock_band(self):
        src = open(os.path.join(os.path.dirname(__file__), "..",
                                "qml", "Main.qml")).read()
        # Dock band reserved in the shared clamp helper.
        self.assertIn("height - dockHeight - h - 8", src)
        # Bubble, status sign, invite, menu, settings all use it.
        self.assertGreaterEqual(src.count("root.clampOverlayY("), 5)
        self.assertGreaterEqual(src.count("root.clampOverlayX("), 5)
        # Bubble flips below only when that fits above the dock.
        self.assertIn("<= root.height - root.dockHeight - 8", src)
        # Status sign stacks with/above the bubble, not under buddy.
        self.assertIn("bubble.visible ? bubble.y - height - 6", src)
        # No overlay still clamps only to the raw screen bottom.
        self.assertNotIn("root.height - height - 8", src)
