import QtQuick 2.2
import QtQuick.Window 2.2
import Nemo.DBus 2.0
import Sm7125.Udfps 1.0

// SM7125 optical UDFPS illumination overlay for Sailfish OS.
// Positioned at the hardware sensor center (540, 2197) radius 97px on the
// 1080x2400 AMOLED panel. Uses a pre-painted 194x194 corner mask matching the
// kernel SDE_DRM_DIM_LAYER_EXCLUSIVE cutout (443, 2100, 194, 194) so the 4
// corners outside the circular spot match the dimmed display brightness.
Item {
    id: udfps

    anchors.fill: parent
    z: 9999

    property string fpState: "FPSTATE_IDLE"
    property bool pinVisible: false
    property bool unlockedOnce: false
    property bool hbmPressed: false
    property real cornerDimAlpha: 0.0
    property bool active: unlockedOnce && !pinVisible &&
                          (fpState === "FPSTATE_ENROLLING" ||
                           fpState === "FPSTATE_IDENTIFYING" ||
                           fpState === "FPSTATE_VERIFYING")

    UdfpsHbm {
        id: udfpsHbm
    }

    function readSysfsInt(path) {
        try {
            var xhr = new XMLHttpRequest()
            xhr.open("GET", "file://" + path, false)
            xhr.send()
            if (xhr.status === 0 || xhr.status === 200) {
                var v = parseInt((xhr.responseText || "").trim(), 10)
                if (!isNaN(v))
                    return v
            }
        } catch (e) {}
        return -1
    }

    function blToAlpha(bl) {
        var lut = [
            [0, 255], [100, 239], [190, 235], [300, 223],
            [415, 214], [619, 193], [823, 170], [1027, 147],
            [1231, 128], [1435, 105], [1639, 87], [1748, 69],
            [1843, 64], [1950, 52], [2047, 40], [2560, 32]
        ]
        if (bl <= lut[0][0]) return lut[0][1]
        for (var i = 1; i < lut.length; i++) {
            if (bl <= lut[i][0]) {
                var b0 = lut[i - 1][0], a0 = lut[i - 1][1]
                var b1 = lut[i][0], a1 = lut[i][1]
                return Math.round(a0 + (a1 - a0) * (bl - b0) / (b1 - b0))
            }
        }
        return lut[lut.length - 1][1]
    }

    function refreshCornerDimAlpha() {
        var a = readSysfsInt("/sys/kernel/oppo_display/dim_alpha")
        if (a <= 0) {
            var bl = readSysfsInt("/sys/class/backlight/panel0-backlight/brightness")
            if (bl > 1)
                a = blToAlpha(bl)
        }
        if (a > 0)
            cornerDimAlpha = Math.min(1.0, a / 255.0)
    }

    onFpStateChanged: {
        // Never suppress the optical illumination ring during active enrollment.
        if (fpState === "FPSTATE_ENROLLING") {
            pinVisible = false
        }
    }

    onActiveChanged: {
        if (active) {
            refreshCornerDimAlpha()
        } else {
            hbmPressed = false
            udfpsHbm.setPressed(false)
        }
    }

    Component.onDestruction: {
        hbmPressed = false
        udfpsHbm.setPressed(false)
    }

    Timer {
        interval: 400
        repeat: true
        running: udfps.active && !udfps.hbmPressed
        onTriggered: udfps.refreshCornerDimAlpha()
    }

    Component.onCompleted: {
        refreshCornerDimAlpha()
        cutoutCornerMask.requestPaint()
    }

    readonly property real shortSide: Math.min(udfps.width, udfps.height)
    readonly property real longSide: Math.max(udfps.width, udfps.height)
    readonly property real baseX: shortSide * (540.0 / 1080.0)
    readonly property real baseY: longSide * (2197.0 / 2400.0)
    readonly property real sensorRadius: longSide * (97.0 / 2400.0)
    readonly property real pxOffX: baseX - shortSide / 2
    readonly property real pxOffY: baseY - longSide / 2

    readonly property int angle: {
        switch (Screen.orientation) {
        case Qt.InvertedLandscapeOrientation:
            return 90
        case Qt.InvertedPortraitOrientation:
            return 180
        case Qt.LandscapeOrientation:
            return 270
        default:
            return 0
        }
    }

    readonly property real sensorLocationX: {
        switch (angle) {
        case 90:  return longSide / 2 + pxOffY
        case 180: return shortSide / 2 - pxOffX
        case 270: return longSide / 2 - pxOffY
        default:  return shortSide / 2 + pxOffX
        }
    }

    readonly property real sensorLocationY: {
        switch (angle) {
        case 90:  return shortSide / 2 - pxOffX
        case 180: return longSide / 2 - pxOffY
        case 270: return shortSide / 2 + pxOffX
        default:  return longSide / 2 + pxOffY
        }
    }

    DBusInterface {
        id: fpd
        bus: DBus.SystemBus
        service: "org.sailfishos.fingerprint1"
        path: "/org/sailfishos/fingerprint1"
        iface: "org.sailfishos.fingerprint1"
        signalsEnabled: true

        function stateChanged(newState) {
            udfps.fpState = newState
        }

        Component.onCompleted: {
            call("GetState", [], function(res) {
                if (typeof res === "string")
                    udfps.fpState = res
            })
        }
    }

    DBusInterface {
        id: mce
        bus: DBus.SystemBus
        service: "com.nokia.mce"
        path: "/com/nokia/mce/signal"
        iface: "com.nokia.mce.signal"
        signalsEnabled: true

        function tklock_mode_ind(mode) {
            if (mode === "unlocked")
                udfps.unlockedOnce = true
        }
    }

    DBusAdaptor {
        service: "org.sm7125.Udfps"
        path: "/org/sm7125/Udfps"
        iface: "org.sm7125.Udfps"

        function setPinVisible(visible) {
            if (udfps.fpState === "FPSTATE_ENROLLING") {
                udfps.pinVisible = false
                return
            }
            udfps.pinVisible = !!visible
        }
    }

    Rectangle {
        z: 0
        width: udfps.sensorRadius * 2
        height: width
        radius: width / 2
        color: "#44000000"
        border.color: "#e6ffffff"
        border.width: Math.max(2, Math.round(udfps.sensorRadius * 0.06))
        visible: udfps.active && !udfps.hbmPressed
        x: udfps.sensorLocationX - udfps.sensorRadius
        y: udfps.sensorLocationY - udfps.sensorRadius
    }

    Image {
        z: 1
        width: udfps.sensorRadius * 2
        height: width
        source: Qt.resolvedUrl("udfps_icon_pressed.png")
        smooth: true
        visible: udfps.active && udfps.hbmPressed
        x: udfps.sensorLocationX - udfps.sensorRadius
        y: udfps.sensorLocationY - udfps.sensorRadius
    }

    Canvas {
        id: cutoutCornerMask
        z: 2
        width: Math.round(udfps.sensorRadius * 2)
        height: width
        x: Math.round(udfps.sensorLocationX - width / 2)
        y: Math.round(udfps.sensorLocationY - height / 2)
        visible: udfps.active && udfps.hbmPressed && udfps.cornerDimAlpha > 0
        onWidthChanged: requestPaint()
        Connections {
            target: udfps
            onCornerDimAlphaChanged: cutoutCornerMask.requestPaint()
        }
        onPaint: {
            var ctx = getContext("2d")
            ctx.reset()
            if (udfps.cornerDimAlpha <= 0)
                return
            ctx.fillStyle = "rgba(0, 0, 0, " + udfps.cornerDimAlpha.toFixed(3) + ")"
            ctx.fillRect(0, 0, width, height)
            ctx.globalCompositeOperation = "destination-out"
            ctx.beginPath()
            ctx.arc(width / 2, height / 2, Math.max(1, width / 2 - 1.5), 0, Math.PI * 2, false)
            ctx.fill()
        }
    }

    MouseArea {
        id: pressArea
        z: 3
        width: udfps.sensorRadius * 2.0
        height: width
        x: udfps.sensorLocationX - width / 2
        y: udfps.sensorLocationY - height / 2
        enabled: udfps.active
        visible: udfps.active
        propagateComposedEvents: true
        onPressed: {
            udfps.refreshCornerDimAlpha()
            udfps.hbmPressed = true
            udfpsHbm.setPressed(true)
        }
        onPositionChanged: {
            var dx = mouse.x - width / 2
            var dy = mouse.y - height / 2
            if (dx * dx + dy * dy > udfps.sensorRadius * udfps.sensorRadius) {
                udfps.hbmPressed = false
                udfpsHbm.setPressed(false)
            }
        }
        onReleased: {
            udfps.hbmPressed = false
            udfpsHbm.setPressed(false)
        }
        onCanceled: {
            udfps.hbmPressed = false
            udfpsHbm.setPressed(false)
        }
    }
}
