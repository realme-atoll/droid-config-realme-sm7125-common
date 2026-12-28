#!/usr/bin/env python3
"""Idempotently load SM7125 optical UDFPS overlay from Lipstick compositor.qml."""

import os
import sys
import tempfile

COMPOSITOR_PATH = "/usr/share/lipstick-jolla-home-qt5/compositor.qml"
OVERLAY_PATH = "/usr/share/sm7125-udfps/UdfpsOverlay.qml"
MARKER = "sm7125UdfpsLoader"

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
    "    Loader {\n"
    "        id: sm7125UdfpsLoader\n"
    "\n"
    "        z: 100000\n"
    "        anchors.fill: parent\n"
    "        active: true\n"
    + VISIBLE_EXPR
    + '        source: "file:///usr/share/sm7125-udfps/UdfpsOverlay.qml"\n'
    "    }\n"
    "}\n"
)


def main() -> int:
    path = sys.argv[1] if len(sys.argv) > 1 else COMPOSITOR_PATH
    if not os.path.isfile(path) or not os.path.isfile(OVERLAY_PATH):
        return 0

    with open(path, "r", encoding="utf-8", newline="") as f:
        raw = f.read()

    eol = "\r\n" if "\r\n" in raw else "\n"
    text = raw.replace("\r\n", "\n")

    if MARKER in text:
        if VISIBLE_EXPR in text:
            return 0
        old_line = '        active: true\n        source: "file:///usr/share/sm7125-udfps/UdfpsOverlay.qml"\n'
        new_line = (
            "        active: true\n"
            + VISIBLE_EXPR
            + '        source: "file:///usr/share/sm7125-udfps/UdfpsOverlay.qml"\n'
        )
        if text.count(old_line) != 1:
            return 0
        text = text.replace(old_line, new_line, 1)
    else:
        count = text.count(ANCHOR)
        if count != 1:
            print(
                f"sm7125-patch-udfps: closing anchor matched {count} times in {path}; skipping",
                file=sys.stderr,
            )
            return 0
        text = text.replace(ANCHOR, REPLACEMENT, 1)
    if eol == "\r\n":
        text = text.replace("\n", "\r\n")

    st = os.stat(path)
    fd, tmp_path = tempfile.mkstemp(prefix=".compositor.", dir=os.path.dirname(path))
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

    print(f"sm7125-patch-udfps: patched {path}")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
