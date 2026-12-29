#!/usr/bin/env python3
"""Idempotently adapt StatusArea.qml and BatteryStatusIndicator.qml for top-left cutouts."""

import sys

sys.path.insert(0, "/usr/lib/sm7125")
from qmlpatch import patch_file

LABEL = "sm7125-patch-statusarea"
STATUS_AREA_PATH = "/usr/share/lipstick-jolla-home-qt5/statusarea/StatusArea.qml"
BATTERY_INDICATOR_PATH = "/usr/lib64/qt5/qml/Sailfish/Lipstick/BatteryStatusIndicator.qml"

STATUS_AREA_REPLACEMENTS = [
    (
        "        return Math.max(biggestCorner * 0.7, Theme.paddingMedium)\n"
        "    }\n",
        "        return Math.max(biggestCorner * 0.7, Theme.paddingMedium)\n"
        "    }\n"
        "    readonly property bool hasLeftCutout: Screen.hasCutouts\n"
        "                                          && Lipstick.compositor.topmostWindowOrientation === Qt.PortraitOrientation\n"
        "                                          && Screen.topCutout.height > 0\n"
        "                                          && Screen.topCutout.x < width / 4\n",
    ),
    (
        "        height: batteryStatusIndicator.height\n"
        "                + (Screen.hasCutouts && Lipstick.compositor.topmostWindowOrientation === Qt.PortraitOrientation\n"
        "                   ? Screen.topCutout.height : 0)\n",
        "        height: statusArea.hasLeftCutout\n"
        "                ? Math.max(batteryStatusIndicator.height,\n"
        "                           Screen.topCutout.height - (Theme.paddingMedium + Theme.paddingSmall))\n"
        "                : (batteryStatusIndicator.height\n"
        "                   + (Screen.hasCutouts && Lipstick.compositor.topmostWindowOrientation === Qt.PortraitOrientation\n"
        "                      ? Screen.topCutout.height : 0))\n",
    ),
    (
        "            id: leftIndicators\n"
        "\n"
        "            x: statusArea.cornerPadding\n"
        "            height: batteryStatusIndicator.height\n",
        "            id: leftIndicators\n"
        "\n"
        "            x: statusArea.hasLeftCutout\n"
        "               ? Screen.topCutout.x + Screen.topCutout.width + Theme.paddingSmall\n"
        "               : statusArea.cornerPadding\n"
        "            y: statusArea.hasLeftCutout ? (iconBar.height - height) / 2 : 0\n"
        "            height: batteryStatusIndicator.height\n",
    ),
    (
        "                opacity: (Lipstick.compositor.topmostWindowOrientation != Qt.PortraitOrientation\n"
        "                          || !Screen.hasCutouts\n"
        "                          || (leftIndicators.x + x + width) < Screen.topCutout.x)\n"
        "                         ? 1.0 : 0.0\n",
        "                opacity: (statusArea.hasLeftCutout\n"
        "                          || Lipstick.compositor.topmostWindowOrientation != Qt.PortraitOrientation\n"
        "                          || !Screen.hasCutouts\n"
        "                          || (leftIndicators.x + x + width) < Screen.topCutout.x)\n"
        "                         ? 1.0 : 0.0\n",
    ),
    (
        "                topMargin: Screen.hasCutouts && Lipstick.compositor.topmostWindowOrientation === Qt.PortraitOrientation\n"
        "                           ? (Screen.topCutout.height) : 0\n",
        "                topMargin: statusArea.hasLeftCutout\n"
        "                           ? 0\n"
        "                           : (Screen.hasCutouts && Lipstick.compositor.topmostWindowOrientation === Qt.PortraitOrientation\n"
        "                              ? (Screen.topCutout.height) : 0)\n",
    ),
    (
        "            id: rightIndicators\n"
        "\n"
        "            height: leftIndicators.height\n"
        "            spacing: Theme.paddingSmall\n",
        "            id: rightIndicators\n"
        "\n"
        "            y: statusArea.hasLeftCutout ? (iconBar.height - height) / 2 : 0\n"
        "            height: leftIndicators.height\n"
        "            spacing: Theme.paddingSmall\n",
    ),
]

BATTERY_REPLACEMENTS = [
    (
        "        width: chargeCableIcon.width + batteryStatusIndicator.x\n"
        "        x: isCharging ? -extensionCord.width // normal charge cable starts at 0\n"
        "                      : (-batteryStatusIndicator.x - width)\n",
        "        width: Screen.hasCutouts ? (isCharging ? chargeCableIcon.width : 0)\n"
        "                                 : (chargeCableIcon.width + batteryStatusIndicator.x)\n"
        "        x: isCharging ? (Screen.hasCutouts ? 0 : -extensionCord.width)\n"
        "                      : (-batteryStatusIndicator.x - width)\n",
    ),
    (
        "        Icon {\n"
        "            id: extensionCord\n"
        "\n"
        '            source: "image://theme/icon-status-charge-extension"\n'
        "            anchors.verticalCenter: parent.verticalCenter\n"
        "            visible: chargeCableIcon.visible\n",
        "        Icon {\n"
        "            id: extensionCord\n"
        "\n"
        '            source: "image://theme/icon-status-charge-extension"\n'
        "            anchors.verticalCenter: parent.verticalCenter\n"
        "            visible: !Screen.hasCutouts && chargeCableIcon.visible\n",
    ),
]


def main() -> int:
    path = sys.argv[1] if len(sys.argv) > 1 else STATUS_AREA_PATH
    patch_file(path, LABEL, "hasLeftCutout", STATUS_AREA_REPLACEMENTS)
    if len(sys.argv) <= 1:
        patch_file(BATTERY_INDICATOR_PATH, LABEL, "Screen.hasCutouts", BATTERY_REPLACEMENTS)
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
