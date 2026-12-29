#!/usr/bin/env python3
"""Fix Jolla Camera viewfinder framerate negotiation on live photo/video mode switches.

gst-droid's gst_droidcamsrc_params_choose_framerate() can lock 28/1 from imgsrc's
[3/1, 7/1] caps against (7000,28000), then pick (8000,30000) and overwrite vfsrc
to 30/1 when peer caps is fixed at 28/1, causing not-negotiated errors.
"""

import sys

sys.path.insert(0, "/usr/lib/sm7125")
from qmlpatch import patch_file

LABEL = "sm7125-patch-camera"
CAPTURE_VIEW_PATH = "/usr/lib64/qt5/qml/com/jolla/camera/capture/CaptureView.qml"
MARKER = "sm7125 vfsrc 30fps"

REPLACEMENTS = [
    (
        "            // Let gst-droid decide the best framerate\n",
        f"            // {MARKER}: keep vfsrc at 30fps so gst-droid never locks 28/1 then pushes 30/1 on mode switch\n"
        "            minimumFrameRate: 30\n"
        "            maximumFrameRate: 30\n",
    ),
]


def main() -> int:
    path = sys.argv[1] if len(sys.argv) > 1 else CAPTURE_VIEW_PATH
    patch_file(path, LABEL, MARKER, REPLACEMENTS)
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
