#!/usr/bin/env python3
"""Idempotently load SM7125 optical UDFPS overlay and lift lockscreen carrier label."""

import os
import re
import sys
import tempfile

COMPOSITOR_PATH = "/usr/share/lipstick-jolla-home-qt5/compositor.qml"
LOCK_ITEM_PATH = "/usr/share/lipstick-jolla-home-qt5/lockscreen/LockItem.qml"
OVERLAY_PATH = "/usr/share/sm7125-udfps/UdfpsOverlay.qml"
MARKER = "sm7125UdfpsLoader"
VISIBLE_PROP_MARKER = "sm7125UdfpsVisible"
LOCK_ITEM_MARKER = "sm7125-udfps-carrier-spacer"

VISIBLE_PROP = (
    "    readonly property bool sm7125UdfpsVisible: sm7125UdfpsLoader.visible\n"
    "        && (sm7125UdfpsLoader.item ? sm7125UdfpsLoader.item.active : false)\n"
)

LOADER_HEADER = "    Loader {\n        id: sm7125UdfpsLoader\n"

LOCK_ITEM_ANCHOR = (
    "            Image {\n"
    "                property real cameraOpacity: Lipstick.compositor.cameraLayer.canActivate ? 1.0 : 0.0\n"
    "\n"
    '                source: "image://theme/icon-camera-camera-mode?" + Theme.lightPrimaryColor\n'
    "                opacity: lipstickSettings.lowPowerMode ? 0.0 : cameraOpacity\n"
    "                anchors.horizontalCenter: parent.horizontalCenter\n"
    "\n"
    "                Behavior on cameraOpacity { FadeAnimation {} }\n"
    "            }\n"
)

LOCK_ITEM_SPACER = (
    "            // " + LOCK_ITEM_MARKER + "\n"
    "            Item {\n"
    "                width: 1\n"
    "                height: (lockItem.height > lockItem.width && Lipstick.compositor.sm7125UdfpsVisible)\n"
    "                        ? Math.round(lockItem.height * (203.0 / 2400.0)) + Theme.paddingLarge\n"
    "                        : 0\n"
    "                visible: height > 0\n"
    "            }\n"
)

LOCK_ITEM_REPLACEMENT = LOCK_ITEM_SPACER + "\n" + LOCK_ITEM_ANCHOR

ANCHOR = (
    "    Loader {\n"
    "        active: deviceInfo.hasHardwareKey(Qt.Key_HomePage)\n"
    '        source: "compositor/HardwareKeyHandler.qml"\n'
    "        DeviceInfo {\n"
    "            id: deviceInfo\n"
    "        }\n"
    "    }\n"
    "}\n"
)

VISIBLE_EXPR = (
    "        visible: !lockScreenLayerItem.showingLockCodeEntry"
    " && !launcherLayerItem.exposed"
    " && !topMenuLayerItem.exposed\n"
)

REPLACEMENT = (
    "    Loader {\n"
    "        active: deviceInfo.hasHardwareKey(Qt.Key_HomePage)\n"
    '        source: "compositor/HardwareKeyHandler.qml"\n'
    "        DeviceInfo {\n"
    "            id: deviceInfo\n"
    "        }\n"
    "    }\n"
    "\n"
    + VISIBLE_PROP
    + "\n"
    + LOADER_HEADER
    + "\n"
    "        z: 100000\n"
    "        anchors.fill: parent\n"
    "        active: true\n"
    + VISIBLE_EXPR
    + '        source: "file:///usr/share/sm7125-udfps/UdfpsOverlay.qml"\n'
    "    }\n"
    "}\n"
)


def write_atomic(path: str, text: str) -> None:
    st = os.stat(path)
    fd, tmp_path = tempfile.mkstemp(prefix=".sm7125.", dir=os.path.dirname(path))
    try:
        with os.fdopen(fd, "w", encoding="utf-8", newline="") as f:
            f.write(text)
        os.chmod(tmp_path, st.st_mode & 0o7777)
        os.chown(tmp_path, st.st_uid, st.st_gid)
        os.replace(tmp_path, path)
    except Exception:
        if os.path.exists(tmp_path):
            os.unlink(tmp_path)
        raise


def patch_lock_item(path: str = LOCK_ITEM_PATH) -> None:
    if not os.path.isfile(path):
        return

    with open(path, "r", encoding="utf-8", newline="") as f:
        raw = f.read()

    eol = "\r\n" if "\r\n" in raw else "\n"
    text = raw.replace("\r\n", "\n")

    if LOCK_ITEM_MARKER in text:
        if LOCK_ITEM_SPACER in text:
            return
        updated, count = re.subn(
            r"            // " + re.escape(LOCK_ITEM_MARKER) + r"\n            Item \{[^}]*\}\n",
            LOCK_ITEM_SPACER,
            text,
            count=1,
        )
        if count != 1:
            return
        text = updated
    else:
        count = text.count(LOCK_ITEM_ANCHOR)
        if count != 1:
            print(
                f"sm7125-patch-udfps: lock item anchor matched {count} times in {path}; skipping",
                file=sys.stderr,
            )
            return
        text = text.replace(LOCK_ITEM_ANCHOR, LOCK_ITEM_REPLACEMENT, 1)

    if eol == "\r\n":
        text = text.replace("\n", "\r\n")

    write_atomic(path, text)
    print(f"sm7125-patch-udfps: patched {path}")


def main() -> int:
    path = sys.argv[1] if len(sys.argv) > 1 else COMPOSITOR_PATH
    if not os.path.isfile(OVERLAY_PATH):
        return 0

    if os.path.isfile(path):
        with open(path, "r", encoding="utf-8", newline="") as f:
            raw = f.read()

        eol = "\r\n" if "\r\n" in raw else "\n"
        text = raw.replace("\r\n", "\n")
        changed = False

        if MARKER in text:
            if VISIBLE_EXPR not in text:
                old_line = '        active: true\n        source: "file:///usr/share/sm7125-udfps/UdfpsOverlay.qml"\n'
                new_line = (
                    "        active: true\n"
                    + VISIBLE_EXPR
                    + '        source: "file:///usr/share/sm7125-udfps/UdfpsOverlay.qml"\n'
                )
                if text.count(old_line) == 1:
                    text = text.replace(old_line, new_line, 1)
                    changed = True
            if VISIBLE_PROP_MARKER not in text and text.count(LOADER_HEADER) == 1:
                text = text.replace(LOADER_HEADER, VISIBLE_PROP + "\n" + LOADER_HEADER, 1)
                changed = True
        else:
            count = text.count(ANCHOR)
            if count != 1:
                print(
                    f"sm7125-patch-udfps: closing anchor matched {count} times in {path}; skipping",
                    file=sys.stderr,
                )
            else:
                text = text.replace(ANCHOR, REPLACEMENT, 1)
                changed = True

        if changed:
            if eol == "\r\n":
                text = text.replace("\n", "\r\n")
            write_atomic(path, text)
            print(f"sm7125-patch-udfps: patched {path}")

    if len(sys.argv) <= 1:
        patch_lock_item(LOCK_ITEM_PATH)
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
