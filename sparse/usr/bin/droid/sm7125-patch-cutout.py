#!/usr/bin/env python3
"""Idempotently load the system-wide SM7125 cutout protection ring in Lipstick compositor."""

import os
import sys

sys.path.insert(0, "/usr/lib/sm7125")
from qmlpatch import patch_file

LABEL = "sm7125-patch-cutout"
COMPOSITOR_PATH = "/usr/share/lipstick-jolla-home-qt5/compositor.qml"
OVERLAY_PATH = "/usr/share/sm7125-cutout/CutoutOverlay.qml"

# Match right before the closing brace so this works with or without UDFPS installed.
REPLACEMENTS = [
    (
        "    Loader {\n"
        "        active: deviceInfo.hasHardwareKey(Qt.Key_HomePage)\n"
        '        source: "compositor/HardwareKeyHandler.qml"\n'
        "        DeviceInfo {\n"
        "            id: deviceInfo\n"
        "        }\n"
        "    }\n",
        "    Loader {\n"
        "        active: deviceInfo.hasHardwareKey(Qt.Key_HomePage)\n"
        '        source: "compositor/HardwareKeyHandler.qml"\n'
        "        DeviceInfo {\n"
        "            id: deviceInfo\n"
        "        }\n"
        "    }\n"
        "\n"
        "    Loader {\n"
        "        id: sm7125CutoutLoader\n"
        "\n"
        "        z: 100001\n"
        "        anchors.fill: parent\n"
        "        active: true\n"
        "        visible: true\n"
        '        source: "file:///usr/share/sm7125-cutout/CutoutOverlay.qml"\n'
        "    }\n",
    ),
]


def main() -> int:
    if not os.path.isfile(OVERLAY_PATH):
        return 0
    path = sys.argv[1] if len(sys.argv) > 1 else COMPOSITOR_PATH
    patch_file(path, LABEL, "sm7125CutoutLoader", REPLACEMENTS)
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
