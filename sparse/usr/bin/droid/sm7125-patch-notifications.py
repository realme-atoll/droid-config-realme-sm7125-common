#!/usr/bin/env python3
"""Idempotently adapt Lipstick NotificationPreview.qml banner for top-left cutouts."""

import os
import sys
import tempfile

PREVIEW_PATH = "/usr/share/lipstick-jolla-home-qt5/notifications/NotificationPreview.qml"
MARKER = "_hasLeftCutout"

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
    if not os.path.isfile(path):
        return 0

    with open(path, "r", encoding="utf-8", newline="") as f:
        raw = f.read()

    if MARKER in raw:
        return 0

    eol = "\r\n" if "\r\n" in raw else "\n"
    text = raw.replace("\r\n", "\n")

    for idx, (old, new) in enumerate(REPLACEMENTS, start=1):
        count = text.count(old)
        if count != 1:
            print(
                f"sm7125-patch-notifications: anchor #{idx} matched {count} times in {path}; skipping",
                file=sys.stderr,
            )
            return 0
        text = text.replace(old, new, 1)

    if eol == "\r\n":
        text = text.replace("\n", "\r\n")

    st = os.stat(path)
    fd, tmp_path = tempfile.mkstemp(prefix=".NotificationPreview.", dir=os.path.dirname(path))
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

    print(f"sm7125-patch-notifications: patched {path}")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
