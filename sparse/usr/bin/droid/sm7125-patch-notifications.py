#!/usr/bin/env python3
"""Idempotently adapt Lipstick NotificationPreview.qml banner for top-left cutouts."""

import sys

sys.path.insert(0, "/usr/lib/sm7125")
from qmlpatch import patch_file

LABEL = "sm7125-patch-notifications"
PREVIEW_PATH = "/usr/share/lipstick-jolla-home-qt5/notifications/NotificationPreview.qml"

REPLACEMENTS = [
    (
        "    property int _verticalCornerPadding: _biggestCorner * 0.7\n",
        "    property int _verticalCornerPadding: _biggestCorner * 0.7\n"
        "    readonly property bool _hasLeftCutout: Screen.hasCutouts\n"
        "                                           && Lipstick.compositor.topmostWindowOrientation === Qt.PortraitOrientation\n"
        "                                           && Screen.topCutout.height > 0\n"
        "                                           && Screen.topCutout.x < width / 4\n",
    ),
    (
        "                verticalCenterOffset: Screen.hasCutouts\n"
        "                                      && Lipstick.compositor.topmostWindowOrientation === Qt.PortraitOrientation\n"
        "                                      ? Screen.topCutout.height / 2 : 0\n",
        "                verticalCenterOffset: notificationWindow._hasLeftCutout\n"
        "                                      ? (Theme.paddingMedium + Theme.paddingSmall) / 2\n"
        "                                      : (Screen.hasCutouts\n"
        "                                         && Lipstick.compositor.topmostWindowOrientation === Qt.PortraitOrientation\n"
        "                                         ? Screen.topCutout.height / 2 : 0)\n",
    ),
    (
        "                leftMargin: {\n"
        "                    if (Lipstick.compositor.topmostWindowOrientation === Qt.PortraitOrientation\n"
        "                            && Screen.topCutout.height > Theme.paddingLarge) {\n"
        "                        return Theme.horizontalPageMargin\n"
        "                    }\n",
        "                leftMargin: {\n"
        "                    if (notificationWindow._hasLeftCutout) {\n"
        "                        return Math.max(Theme.horizontalPageMargin,\n"
        "                                        Screen.topCutout.x + Screen.topCutout.width + Theme.paddingSmall)\n"
        "                    }\n"
        "                    if (Lipstick.compositor.topmostWindowOrientation === Qt.PortraitOrientation\n"
        "                            && Screen.topCutout.height > Theme.paddingLarge) {\n"
        "                        return Theme.horizontalPageMargin\n"
        "                    }\n",
    ),
]


def main() -> int:
    path = sys.argv[1] if len(sys.argv) > 1 else PREVIEW_PATH
    patch_file(path, LABEL, "_hasLeftCutout", REPLACEMENTS)
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
