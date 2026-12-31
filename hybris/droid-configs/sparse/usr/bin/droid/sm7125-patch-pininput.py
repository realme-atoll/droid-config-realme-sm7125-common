#!/usr/bin/env python3
"""Idempotently keep PinInput.qml top corner buttons clear of punch-hole/pill cutouts."""

import sys

sys.path.insert(0, "/usr/lib/sm7125")
from qmlpatch import patch_file

LABEL = "sm7125-patch-pininput"
PIN_INPUT_PATH = "/usr/lib64/qt5/qml/com/jolla/settings/system/PinInput.qml"
MARKER = "// sm7125 cutout"

REPLACEMENTS = [
    (
        "    IconButton {\n"
        "        id: closeButton\n"
        "\n"
        "        anchors {\n"
        "            right: parent.right\n"
        "            rightMargin: Theme.horizontalPageMargin\n"
        "            top: parent.top\n"
        "            topMargin: Math.max(Theme.paddingMedium, root.headingVerticalOffset + Theme.paddingSmall)\n"
        "        }\n",
        "    IconButton {\n"
        "        id: closeButton\n"
        "\n"
        f"        anchors {{ {MARKER}\n"
        "            right: parent.right\n"
        "            rightMargin: Math.max(Theme.horizontalPageMargin,\n"
        "                                  (Screen.hasCutouts && pageStack.currentPage && pageStack.currentPage.orientation == Orientation.LandscapeInverted)\n"
        "                                  ? (Screen.topCutout.height + Theme.paddingLarge) : 0)\n"
        "            top: parent.top\n"
        "            topMargin: Math.max(Theme.paddingMedium, root.headingVerticalOffset + Theme.paddingSmall,\n"
        "                                (Screen.hasCutouts && pageStack.currentPage && pageStack.currentPage.orientation == Orientation.Portrait)\n"
        "                                ? (Screen.topCutout.height + Theme.paddingSmall) : 0)\n"
        "        }\n",
    ),
    (
        "        property bool inputMethodSwitchInMainView: root.enableInputMethodChange && root.requireSecurityCode\n"
        "\n"
        "        anchors {\n"
        "            left: parent.left\n"
        "            leftMargin: Theme.horizontalPageMargin\n"
        "            top: parent.top\n"
        "            topMargin: Math.max(Theme.paddingMedium, root.headingVerticalOffset + Theme.paddingSmall)\n"
        "        }\n",
        "        property bool inputMethodSwitchInMainView: root.enableInputMethodChange && root.requireSecurityCode\n"
        "\n"
        f"        anchors {{ {MARKER}\n"
        "            left: parent.left\n"
        "            leftMargin: Math.max(Theme.horizontalPageMargin,\n"
        "                                 (Screen.hasCutouts && pageStack.currentPage && pageStack.currentPage.orientation == Orientation.Landscape)\n"
        "                                 ? (Screen.topCutout.height + Theme.paddingLarge) : 0)\n"
        "            top: parent.top\n"
        "            topMargin: Math.max(Theme.paddingMedium, root.headingVerticalOffset + Theme.paddingSmall,\n"
        "                                (Screen.hasCutouts && pageStack.currentPage && pageStack.currentPage.orientation == Orientation.Portrait)\n"
        "                                ? (Screen.topCutout.height + Theme.paddingSmall) : 0)\n"
        "        }\n",
    ),
]


def main() -> int:
    path = sys.argv[1] if len(sys.argv) > 1 else PIN_INPUT_PATH
    patch_file(path, LABEL, MARKER, REPLACEMENTS)
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
