#!/usr/bin/env python3
"""Idempotently adapt Lipstick StatusArea.qml for top-left punch-hole/pill cutouts."""

import os
import sys
import tempfile

STATUS_AREA_PATH = "/usr/share/lipstick-jolla-home-qt5/statusarea/StatusArea.qml"
BATTERY_INDICATOR_PATH = "/usr/lib64/qt5/qml/Sailfish/Lipstick/BatteryStatusIndicator.qml"
PIN_INPUT_PATH = "/usr/lib64/qt5/qml/com/jolla/settings/system/PinInput.qml"
FINGER_PROGRESS_PATH = "/usr/lib64/qt5/qml/com/jolla/settings/system/FingerEnrollmentProgressPage.qml"
MARKER = "hasLeftCutout"
NEW_LEFT_X = (
    "            x: statusArea.hasLeftCutout\n"
    "               ? Screen.topCutout.x + Screen.topCutout.width + Theme.paddingSmall\n"
    "               : statusArea.cornerPadding\n"
)

REPLACEMENTS = [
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


def patch_battery_indicator(path: str) -> None:
    if not os.path.isfile(path):
        return
    with open(path, "r", encoding="utf-8", newline="") as f:
        raw = f.read()
    if "Screen.hasCutouts" in raw:
        return
    eol = "\r\n" if "\r\n" in raw else "\n"
    text = raw.replace("\r\n", "\n")
    reps = [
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
            "            source: \"image://theme/icon-status-charge-extension\"\n"
            "            anchors.verticalCenter: parent.verticalCenter\n"
            "            visible: chargeCableIcon.visible\n",
            "        Icon {\n"
            "            id: extensionCord\n"
            "\n"
            "            source: \"image://theme/icon-status-charge-extension\"\n"
            "            anchors.verticalCenter: parent.verticalCenter\n"
            "            visible: !Screen.hasCutouts && chargeCableIcon.visible\n",
        ),
    ]
    for idx, (old, new) in enumerate(reps, start=1):
        count = text.count(old)
        if count != 1:
            print(
                f"sm7125-patch-statusarea: battery anchor #{idx} matched {count} times in {path}; skipping",
                file=sys.stderr,
            )
            return
        text = text.replace(old, new, 1)
    if eol == "\r\n":
        text = text.replace("\n", "\r\n")
    write_atomic(path, text)
    print(f"sm7125-patch-statusarea: patched {path}")


def patch_pin_input(path: str) -> None:
    if not os.path.isfile(path):
        return
    with open(path, "r", encoding="utf-8", newline="") as f:
        raw = f.read()
    eol = "\r\n" if "\r\n" in raw else "\n"
    text = raw.replace("\r\n", "\n")
    changed = False
    if "sm7125 udfps pin" not in text:
        if "import Nemo.DBus 2.0\n" not in text:
            text = text.replace(
                "import org.nemomobile.systemsettings 1.0\n",
                "import org.nemomobile.systemsettings 1.0\nimport Nemo.DBus 2.0\n",
                1,
            )
        anchor = "FocusScope {\n    id: root\n"
        inject = (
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
            "        Component.onCompleted: { if (root.visible) call(\"setPinVisible\", [true]) }\n"
            "        Component.onDestruction: call(\"setPinVisible\", [false])\n"
            "    }\n"
            "    Connections {\n"
            "        target: root\n"
            "        onVisibleChanged: sm7125UdfpsDbus.call(\"setPinVisible\", [root.visible])\n"
            "    }\n"
        )
        if text.count(anchor) == 1:
            text = text.replace(anchor, inject, 1)
            changed = True
    if not changed:
        return
    if eol == "\r\n":
        text = text.replace("\n", "\r\n")
    write_atomic(path, text)
    print(f"sm7125-patch-statusarea: patched {path}")


def patch_finger_progress(path: str) -> None:
    if not os.path.isfile(path):
        return
    with open(path, "r", encoding="utf-8", newline="") as f:
        raw = f.read()
    eol = "\r\n" if "\r\n" in raw else "\n"
    text = raw.replace("\r\n", "\n")
    marker = "sm7125 exit-on-lock v1"
    if marker in text:
        return
    # Restore from .orig when upgrading from older rearm versions so anchors match cleanly.
    orig = path + ".orig"
    if ("sm7125 rearm" in text or "sm7125 exit-on-lock" in text) and os.path.isfile(orig):
        with open(orig, "r", encoding="utf-8", newline="") as f:
            raw = f.read()
        eol = "\r\n" if "\r\n" in raw else "\n"
        text = raw.replace("\r\n", "\n")
    updated = text
    if "import Nemo.DBus 2.0\n" not in updated:
        updated = updated.replace(
            "import org.nemomobile.devicelock 1.0\n",
            "import org.nemomobile.devicelock 1.0\nimport Nemo.DBus 2.0\n",
            1,
        )
    old_status = (
        "    onStatusChanged: {\n"
        "        if (status == PageStatus.Active && !settings.acquiring && !_finished) {\n"
        "            page.settings.acquireFinger(page.authenticationToken)\n"
        "        }\n"
        "    }\n"
    )
    new_status = (
        old_status
        + "\n"
        + f"    // {marker}: cancel and exit the enroll page when screen turns off or locks.\n"
        + "    function _sm7125ExitOnLock() {\n"
        + "        if (page.status == PageStatus.Active && !page._finished) {\n"
        + "            page._finished = true\n"
        + "            if (page.settings.acquiring)\n"
        + "                page.settings.cancelAcquisition()\n"
        + "            pageStack.pop(undefined, PageStackAction.Immediate)\n"
        + "        }\n"
        + "    }\n"
        + "\n"
        + "    DBusInterface {\n"
        + "        bus: DBus.SystemBus\n"
        + "        service: \"com.nokia.mce\"\n"
        + "        path: \"/com/nokia/mce/signal\"\n"
        + "        iface: \"com.nokia.mce.signal\"\n"
        + "        signalsEnabled: true\n"
        + "        function tklock_mode_ind(mode) {\n"
        + "            if (mode === \"locked\")\n"
        + "                page._sm7125ExitOnLock()\n"
        + "        }\n"
        + "        function display_status_ind(state) {\n"
        + "            if (state === \"off\")\n"
        + "                page._sm7125ExitOnLock()\n"
        + "        }\n"
        + "    }\n"
    )
    if updated.count(old_status) != 1:
        print(
            f"sm7125-patch-statusarea: FingerEnrollment anchors did not match uniquely in {path}; skipping",
            file=sys.stderr,
        )
        return
    updated = updated.replace(old_status, new_status, 1)
    if eol == "\r\n":
        updated = updated.replace("\n", "\r\n")
    write_atomic(path, updated)
    print(f"sm7125-patch-statusarea: patched {path}")


def patch_mem_info(path: str) -> None:
    if not os.path.isfile(path):
        return
    with open(path, "r", encoding="utf-8", newline="") as f:
        raw = f.read()
    eol = "\r\n" if "\r\n" in raw else "\n"
    text = raw.replace("\r\n", "\n")
    changed = False

    if "sm7125 flash fallback v2" not in text:
        if "sm7125 flash fallback" in text and os.path.isfile(path + ".orig"):
            with open(path + ".orig", "r", encoding="utf-8", newline="") as f:
                raw = f.read()
            eol = "\r\n" if "\r\n" in raw else "\n"
            text = raw.replace("\r\n", "\n")
        old_fn = (
            "    function kiBToGB(kib) {\n"
            "        return (kib / 1000 / 1000 / 1000 * 1024)\n"
            "    }\n"
        )
        new_fn = (
            old_fn
            + "\n"
            + "    // sm7125 flash fallback v2: libsystemsettings only checks /sys/class/block/dm-0/slaves.\n"
            + "    // Sum all UFS LUNs (sda..sdg) so total matches 128GB instead of sda-only 126GB.\n"
            + "    property real _sm7125FlashKiB: {\n"
            + "        if (memSizeInfo.flashSize > 0)\n"
            + "            return memSizeInfo.flashSize\n"
            + "        var luns = [\"sda\", \"sdb\", \"sdc\", \"sdd\", \"sde\", \"sdf\", \"sdg\"]\n"
            + "        var totalSectors = 0\n"
            + "        for (var i = 0; i < luns.length; ++i) {\n"
            + "            try {\n"
            + "                var xhr = new XMLHttpRequest()\n"
            + "                xhr.open(\"GET\", \"file:///sys/block/\" + luns[i] + \"/size\", false)\n"
            + "                xhr.send()\n"
            + "                var sectors = parseFloat((xhr.responseText || \"\").trim())\n"
            + "                if (!isNaN(sectors) && sectors > 0)\n"
            + "                    totalSectors += sectors\n"
            + "            } catch (e) {}\n"
            + "        }\n"
            + "        return totalSectors / 2\n"
            + "    }\n"
        )
        old_val = "                    .arg(kiBToGB(memSizeInfo.flashSize).toFixed(0))\n"
        new_val = "                    .arg(kiBToGB(root._sm7125FlashKiB).toFixed(0))\n"
        if text.count(old_fn) != 1 or text.count(old_val) != 1:
            print(
                f"sm7125-patch-statusarea: MemInfoItem anchors did not match uniquely in {path}; skipping",
                file=sys.stderr,
            )
            return
        text = text.replace(old_fn, new_fn, 1).replace(old_val, new_val, 1)
        changed = True

    old_user = "        storageTypes: PartitionModel.User\n"
    new_user = "        storageTypes: PartitionModel.User | PartitionModel.Mass\n"
    if old_user in text:
        text = text.replace(old_user, new_user, 1)
        changed = True

    if not changed:
        return
    if eol == "\r\n":
        text = text.replace("\n", "\r\n")
    write_atomic(path, text)
    print(f"sm7125-patch-statusarea: patched {path}")


def patch_datacounters(path: str) -> None:
    if not os.path.isfile(path):
        return
    with open(path, "r", encoding="utf-8", newline="") as f:
        raw = f.read()
    if "sm7125 rmnet fallback" in raw:
        return
    eol = "\r\n" if "\r\n" in raw else "\n"
    text = raw.replace("\r\n", "\n")

    old_reset = (
        '                if (resetType === "cellular") {\n'
        "                    for (var i = 0; i < resetCellularServices.length; ++i) {\n"
        "                        usageCounter.resetServiceCounter(resetCellularServices[i])\n"
        "                    }\n"
        '                } else if (resetType === "wifi") {\n'
    )
    new_reset = (
        '                if (resetType === "cellular") {\n'
        "                    for (var i = 0; i < resetCellularServices.length; ++i) {\n"
        "                        usageCounter.resetServiceCounter(resetCellularServices[i])\n"
        "                    }\n"
        "                    _sm7125RmnetRxBase.value = _sm7125RmnetRxRaw\n"
        "                    _sm7125RmnetTxBase.value = _sm7125RmnetTxRaw\n"
        "                    _sm7125RefreshRmnet()\n"
        '                } else if (resetType === "wifi") {\n'
    )
    old_home_sent = (
        '                            homeSent: resetType !== "cellular" && usageCounter.cellularHomeSent[subscriberIdentity]\n'
        "                                      ? usageCounter.cellularHomeSent[subscriberIdentity]\n"
        "                                      : 0\n"
    )
    new_home_sent = (
        '                            homeSent: resetType !== "cellular"\n'
        "                                      ? (usageCounter.cellularHomeSent[subscriberIdentity] > 0\n"
        "                                         ? usageCounter.cellularHomeSent[subscriberIdentity]\n"
        "                                         : mainPage._sm7125RmnetTx)\n"
        "                                      : 0\n"
    )
    old_home_recv = (
        '                            homeReceived: resetType !== "cellular" && usageCounter.cellularHomeReceived[subscriberIdentity]\n'
        "                                          ? usageCounter.cellularHomeReceived[subscriberIdentity]\n"
        "                                          : 0\n"
    )
    new_home_recv = (
        '                            homeReceived: resetType !== "cellular"\n'
        "                                          ? (usageCounter.cellularHomeReceived[subscriberIdentity] > 0\n"
        "                                             ? usageCounter.cellularHomeReceived[subscriberIdentity]\n"
        "                                             : mainPage._sm7125RmnetRx)\n"
        "                                          : 0\n"
    )
    old_anchor = "    BusyLabel {\n"
    new_anchor = (
        "    // sm7125 rmnet fallback: SFOS 5.2 connman leaves cellular stats.home empty\n"
        "    // on IPv6-only networks (e.g. Jio 4G with CLAT). Read rmnet_data* directly.\n"
        "    property double _sm7125RmnetRxRaw: 0\n"
        "    property double _sm7125RmnetTxRaw: 0\n"
        "    property double _sm7125RmnetRx: _sm7125RmnetRxRaw >= _sm7125RmnetRxBase.value\n"
        "                                      ? (_sm7125RmnetRxRaw - _sm7125RmnetRxBase.value)\n"
        "                                      : _sm7125RmnetRxRaw\n"
        "    property double _sm7125RmnetTx: _sm7125RmnetTxRaw >= _sm7125RmnetTxBase.value\n"
        "                                      ? (_sm7125RmnetTxRaw - _sm7125RmnetTxBase.value)\n"
        "                                      : _sm7125RmnetTxRaw\n"
        "\n"
        "    ConfigurationValue {\n"
        "        id: _sm7125RmnetRxBase\n"
        '        key: "/apps/jolla-settings/sm7125_rmnet_rx_base"\n'
        "        defaultValue: 0\n"
        "    }\n"
        "\n"
        "    ConfigurationValue {\n"
        "        id: _sm7125RmnetTxBase\n"
        '        key: "/apps/jolla-settings/sm7125_rmnet_tx_base"\n'
        "        defaultValue: 0\n"
        "    }\n"
        "\n"
        "    function _sm7125ReadSysfsNum(p) {\n"
        "        try {\n"
        "            var xhr = new XMLHttpRequest()\n"
        '            xhr.open("GET", "file://" + p, false)\n'
        "            xhr.send()\n"
        '            var v = parseFloat((xhr.responseText || "").trim())\n'
        "            return isNaN(v) ? 0 : v\n"
        "        } catch (e) {\n"
        "            return 0\n"
        "        }\n"
        "    }\n"
        "\n"
        "    function _sm7125RefreshRmnet() {\n"
        "        var rx = 0\n"
        "        var tx = 0\n"
        "        for (var i = 0; i <= 10; ++i) {\n"
        '            rx += _sm7125ReadSysfsNum("/sys/class/net/rmnet_data" + i + "/statistics/rx_bytes")\n'
        '            tx += _sm7125ReadSysfsNum("/sys/class/net/rmnet_data" + i + "/statistics/tx_bytes")\n'
        "        }\n"
        "        _sm7125RmnetRxRaw = rx\n"
        "        _sm7125RmnetTxRaw = tx\n"
        "    }\n"
        "\n"
        "    Timer {\n"
        "        interval: 2000\n"
        "        repeat: true\n"
        "        running: Qt.application.active\n"
        "        triggeredOnStart: true\n"
        "        onTriggered: mainPage._sm7125RefreshRmnet()\n"
        "    }\n"
        "\n"
        + old_anchor
    )

    for label, old, new in [
        ("reset", old_reset, new_reset),
        ("homeSent", old_home_sent, new_home_sent),
        ("homeReceived", old_home_recv, new_home_recv),
        ("busyLabel", old_anchor, new_anchor),
    ]:
        if text.count(old) != 1:
            print(
                f"sm7125-patch-statusarea: datacounters anchor '{label}' matched {text.count(old)} times in {path}; skipping",
                file=sys.stderr,
            )
            return
        text = text.replace(old, new, 1)

    if eol == "\r\n":
        text = text.replace("\n", "\r\n")
    write_atomic(path, text)
    print(f"sm7125-patch-statusarea: patched {path}")


def patch_camera_mode_switch(path: str) -> None:
    """Fix viewfinder framerate negotiation on live photo/video mode switches.

    gst-droid's gst_droidcamsrc_params_choose_framerate() can lock 28/1 from
    imgsrc's [3/1, 7/1] caps against (7000,28000), then pick (8000,30000) and
    overwrite vfsrc to 30/1 when peer caps is fixed at 28/1, causing
    not-negotiated ("Internal data stream error.") on mode switches.
    """
    if not os.path.isfile(path):
        return
    with open(path, "r", encoding="utf-8", newline="") as f:
        raw = f.read()
    marker = "sm7125 vfsrc 30fps"
    if marker in raw:
        return
    orig = path + ".orig"
    if "sm7125 safe mode switch" in raw and os.path.isfile(orig):
        with open(orig, "r", encoding="utf-8", newline="") as f:
            raw = f.read()
    eol = "\r\n" if "\r\n" in raw else "\n"
    text = raw.replace("\r\n", "\n")

    old_vf = "            // Let gst-droid decide the best framerate\n"
    new_vf = (
        f"            // {marker}: keep vfsrc at 30fps so gst-droid never locks 28/1 then pushes 30/1 on mode switch\n"
        "            minimumFrameRate: 30\n"
        "            maximumFrameRate: 30\n"
    )
    if text.count(old_vf) != 1:
        print(
            f"sm7125-patch-statusarea: CaptureView viewfinder anchor matched {text.count(old_vf)} times in {path}; skipping",
            file=sys.stderr,
        )
        return
    updated = text.replace(old_vf, new_vf, 1)
    if eol == "\r\n":
        updated = updated.replace("\n", "\r\n")
    write_atomic(path, updated)
    print(f"sm7125-patch-statusarea: patched {path}")


def main() -> int:
    path = sys.argv[1] if len(sys.argv) > 1 else STATUS_AREA_PATH
    if os.path.isfile(path):
        with open(path, "r", encoding="utf-8", newline="") as f:
            raw = f.read()

        eol = "\r\n" if "\r\n" in raw else "\n"
        text = raw.replace("\r\n", "\n")

        if MARKER in text:
            import re
            updated = re.sub(
                r"            x: statusArea\.hasLeftCutout\n(?:               .*\n|                  .*\n)+?               : statusArea\.cornerPadding\n",
                NEW_LEFT_X,
                text,
                count=1,
            )
            if updated != text:
                if eol == "\r\n":
                    updated = updated.replace("\n", "\r\n")
                write_atomic(path, updated)
                print(f"sm7125-patch-statusarea: updated {path}")
        else:
            ok = True
            for idx, (old, new) in enumerate(REPLACEMENTS, start=1):
                count = text.count(old)
                if count != 1:
                    print(
                        f"sm7125-patch-statusarea: anchor #{idx} matched {count} times in {path}; skipping",
                        file=sys.stderr,
                    )
                    ok = False
                    break
                text = text.replace(old, new, 1)
            if ok:
                if eol == "\r\n":
                    text = text.replace("\n", "\r\n")
                write_atomic(path, text)
                print(f"sm7125-patch-statusarea: patched {path}")

    if len(sys.argv) <= 1:
        patch_mem_info("/usr/share/jolla-settings/pages/about/components/MemInfoItem.qml")
        patch_datacounters("/usr/share/jolla-settings/pages/datacounters/mainpage.qml")
        patch_camera_mode_switch("/usr/lib64/qt5/qml/com/jolla/camera/capture/CaptureView.qml")
        patch_battery_indicator(BATTERY_INDICATOR_PATH)
        patch_pin_input(PIN_INPUT_PATH)
        patch_finger_progress(FINGER_PROGRESS_PATH)
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
