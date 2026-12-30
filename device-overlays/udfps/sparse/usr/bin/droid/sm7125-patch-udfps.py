#!/usr/bin/env python3
"""Idempotently integrate SM7125 optical UDFPS overlay, carrier spacer, and PIN guard."""

import os
import sys

sys.path.insert(0, "/usr/lib/sm7125")
from qmlpatch import patch_file

LABEL = "sm7125-patch-udfps"
COMPOSITOR_PATH = "/usr/share/lipstick-jolla-home-qt5/compositor.qml"
LOCK_ITEM_PATH = "/usr/share/lipstick-jolla-home-qt5/lockscreen/LockItem.qml"
PIN_INPUT_PATH = "/usr/lib64/qt5/qml/com/jolla/settings/system/PinInput.qml"
OVERLAY_PATH = "/usr/share/sm7125-udfps/UdfpsOverlay.qml"

COMPOSITOR_REPLACEMENTS = [
    (
        "    Loader {\n"
        "        active: deviceInfo.hasHardwareKey(Qt.Key_HomePage)\n"
        '        source: "compositor/HardwareKeyHandler.qml"\n'
        "        DeviceInfo {\n"
        "            id: deviceInfo\n"
        "        }\n"
        "    }\n"
        "}\n",
        "    Loader {\n"
        "        active: deviceInfo.hasHardwareKey(Qt.Key_HomePage)\n"
        '        source: "compositor/HardwareKeyHandler.qml"\n'
        "        DeviceInfo {\n"
        "            id: deviceInfo\n"
        "        }\n"
        "    }\n"
        "\n"
        "    readonly property bool sm7125UdfpsVisible: sm7125UdfpsLoader.visible\n"
        "        && (sm7125UdfpsLoader.item ? sm7125UdfpsLoader.item.active : false)\n"
        "\n"
        "    Loader {\n"
        "        id: sm7125UdfpsLoader\n"
        "\n"
        "        z: 100000\n"
        "        anchors.fill: parent\n"
        "        active: true\n"
        "        visible: !lockScreenLayerItem.showingLockCodeEntry"
        " && !launcherLayerItem.exposed"
        " && !topMenuLayerItem.exposed\n"
        "        onVisibleChanged: if (!visible && item) item.releaseHbm(false)\n"
        '        source: "file:///usr/share/sm7125-udfps/UdfpsOverlay.qml"\n'
        "    }\n"
        "}\n",
    ),
]

LOCK_ITEM_REPLACEMENTS = [
    (
        "            Image {\n"
        "                property real cameraOpacity: Lipstick.compositor.cameraLayer.canActivate ? 1.0 : 0.0\n"
        "\n"
        '                source: "image://theme/icon-camera-camera-mode?" + Theme.lightPrimaryColor\n'
        "                opacity: lipstickSettings.lowPowerMode ? 0.0 : cameraOpacity\n"
        "                anchors.horizontalCenter: parent.horizontalCenter\n"
        "\n"
        "                Behavior on cameraOpacity { FadeAnimation {} }\n"
        "            }\n",
        "            // sm7125-udfps-carrier-spacer\n"
        "            Item {\n"
        "                width: 1\n"
        "                height: (lockItem.height > lockItem.width && Lipstick.compositor.sm7125UdfpsVisible)\n"
        "                        ? Math.round(lockItem.height * (203.0 / 2400.0)) + Theme.paddingLarge\n"
        "                        : 0\n"
        "                visible: height > 0\n"
        "            }\n"
        "\n"
        "            Image {\n"
        "                property real cameraOpacity: Lipstick.compositor.cameraLayer.canActivate ? 1.0 : 0.0\n"
        "\n"
        '                source: "image://theme/icon-camera-camera-mode?" + Theme.lightPrimaryColor\n'
        "                opacity: lipstickSettings.lowPowerMode ? 0.0 : cameraOpacity\n"
        "                anchors.horizontalCenter: parent.horizontalCenter\n"
        "\n"
        "                Behavior on cameraOpacity { FadeAnimation {} }\n"
        "            }\n",
    ),
]

PIN_INPUT_ANCHOR = "FocusScope {\n    id: root\n"
PIN_INPUT_INJECT = (
    "FocusScope {\n"
    "    id: root\n"
    "\n"
    "    // sm7125 udfps pin: hide optical FOD overlay whenever any passcode/PIN keypad is visible.\n"
    "    DBusInterface {\n"
    "        id: sm7125UdfpsDbus\n"
    "        bus: DBus.SessionBus\n"
    '        service: "org.sm7125.Udfps"\n'
    '        path: "/org/sm7125/Udfps"\n'
    '        iface: "org.sm7125.Udfps"\n'
    '        Component.onCompleted: { if (root.visible) call("setPinVisible", [true]) }\n'
    '        Component.onDestruction: call("setPinVisible", [false])\n'
    "    }\n"
    "    Connections {\n"
    "        target: root\n"
    '        onVisibleChanged: sm7125UdfpsDbus.call("setPinVisible", [root.visible])\n'
    "    }\n"
)


def patch_pin_input(path: str) -> None:
    if not os.path.isfile(path):
        return
    with open(path, "r", encoding="utf-8", newline="") as f:
        raw = f.read()
    if "sm7125 udfps pin" in raw:
        return
    reps = []
    if "import Nemo.DBus 2.0" not in raw:
        reps.append((
            "import org.nemomobile.systemsettings 1.0\n",
            "import org.nemomobile.systemsettings 1.0\nimport Nemo.DBus 2.0\n",
        ))
    reps.append((PIN_INPUT_ANCHOR, PIN_INPUT_INJECT))
    patch_file(path, LABEL, "sm7125 udfps pin", reps)


def main() -> int:
    if not os.path.isfile(OVERLAY_PATH):
        return 0
    path = sys.argv[1] if len(sys.argv) > 1 else COMPOSITOR_PATH
    patch_file(path, LABEL, "sm7125UdfpsLoader", COMPOSITOR_REPLACEMENTS)
    if len(sys.argv) <= 1:
        patch_file(LOCK_ITEM_PATH, LABEL, "sm7125-udfps-carrier-spacer", LOCK_ITEM_REPLACEMENTS)
        patch_pin_input(PIN_INPUT_PATH)
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
