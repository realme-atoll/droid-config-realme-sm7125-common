import QtQuick 2.2
import Nemo.DBus 2.0
import Sm7125.Udfps 1.0

// SM7125 optical UDFPS illumination overlay for Sailfish OS.
// Pinned to hardware sensor center (540, 2197) radius 97px on the 1080x2400 panel.
Item {
    id: udfps

    anchors.fill: parent
    z: 9999

    property string fpState: "FPSTATE_IDLE"
    property bool pinVisible: false
    property bool unlockedOnce: false
    property bool hbmPressed: false
    property bool ringCooldown: false
    // Suppresses mce's spurious Identify/Abort blip (~600 ms after auth completes).
    property bool justIdentified: false
    // Allow enrollment before the first post-boot unlock (e.g. Setup Wizard);
    // keep IDENTIFYING/VERIFYING gated on unlockedOnce for PIN-first cold boot.
    property bool active: !pinVisible &&
                          (fpState === "FPSTATE_ENROLLING" ||
                           (unlockedOnce &&
                            ((fpState === "FPSTATE_IDENTIFYING" && !justIdentified) ||
                             fpState === "FPSTATE_VERIFYING")))

    readonly property real shortSide: Math.min(udfps.width, udfps.height)
    readonly property real longSide: Math.max(udfps.width, udfps.height)
    readonly property real sensorRadius: longSide * (97.0 / 2400.0)
    readonly property real sensorLocationX: shortSide * (540.0 / 1080.0)
    readonly property real sensorLocationY: longSide * (2197.0 / 2400.0)

    UdfpsHbm {
        id: udfpsHbm
        width: 0
        height: 0
        visible: true
    }

    function releaseHbm(allowCooldown) {
        // Leaving the circle can be followed by another release or cancel.
        // Keep the first cooldown, but always allow shell state changes to reset it.
        if (allowCooldown && !hbmPressed) return
        hbmPressed = false
        udfpsHbm.setPressed(false)
        if (allowCooldown && active && fpState !== "FPSTATE_ENROLLING") {
            ringCooldown = true
            ringCooldownTimer.restart()
        } else {
            ringCooldownTimer.stop()
            ringCooldown = false
        }
    }

    onFpStateChanged: {
        if (fpState === "FPSTATE_ENROLLING") {
            pinVisible = false
            justIdentified = false
            postIdentifySuppressTimer.stop()
        } else if (fpState === "FPSTATE_VERIFYING") {
            justIdentified = false
            postIdentifySuppressTimer.stop()
        }
    }

    onActiveChanged: {
        if (!active)
            releaseHbm(false)
    }

    Component.onCompleted: {
        if (cutoutCornerMask.width > 0)
            cutoutCornerMask.requestPaint()
    }

    Component.onDestruction: releaseHbm(false)

    Timer {
        id: ringCooldownTimer
        interval: 250
        repeat: false
        onTriggered: udfps.ringCooldown = false
    }

    Timer {
        id: postIdentifySuppressTimer
        interval: 1500
        repeat: false
        onTriggered: udfps.justIdentified = false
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

        function identified(finger) {
            udfps.justIdentified = true
            postIdentifySuppressTimer.restart()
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
            if (mode === "unlocked") {
                udfps.unlockedOnce = true
            } else if (mode === "locked") {
                udfps.justIdentified = false
                postIdentifySuppressTimer.stop()
            }
        }

        function display_status_ind(status) {
            if (status === "off") {
                udfps.justIdentified = false
                postIdentifySuppressTimer.stop()
            }
        }
    }

    DBusAdaptor {
        service: "org.sm7125.Udfps"
        path: "/org/sm7125/Udfps"
        iface: "org.sm7125.Udfps"

        function setPinVisible(visible) {
            udfps.pinVisible = (udfps.fpState === "FPSTATE_ENROLLING") ? false : !!visible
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
        visible: udfps.active && !udfps.hbmPressed && !udfpsHbm.maskActive && !udfps.ringCooldown
        x: udfps.sensorLocationX - udfps.sensorRadius
        y: udfps.sensorLocationY - udfps.sensorRadius
    }

    Image {
        z: 1
        width: udfps.sensorRadius * 2
        height: width
        source: Qt.resolvedUrl("udfps_icon_pressed.png")
        smooth: true
        visible: (udfps.active && udfps.hbmPressed) || udfpsHbm.maskActive
        x: udfps.sensorLocationX - udfps.sensorRadius
        y: udfps.sensorLocationY - udfps.sensorRadius
    }

    // Pre-painted once at alpha=1.0 (kept visible=true) so Qt Quick never defers
    // Canvas rasterization onto the first tap or applies partial destination-out.
    Canvas {
        id: cutoutCornerMask
        z: 2
        width: Math.round(udfps.sensorRadius * 2)
        height: width
        x: Math.round(udfps.sensorLocationX - width / 2)
        y: Math.round(udfps.sensorLocationY - height / 2)
        visible: true
        opacity: udfpsHbm.maskActive ? udfpsHbm.maskAlpha : 0.0
        onWidthChanged: if (width > 0) requestPaint()
        onPaint: {
            if (width <= 0)
                return
            var ctx = getContext("2d")
            ctx.reset()
            ctx.globalCompositeOperation = "source-over"
            ctx.fillStyle = "rgba(0, 0, 0, 1.0)"
            ctx.fillRect(0, 0, width, height)
            ctx.globalCompositeOperation = "destination-out"
            ctx.beginPath()
            ctx.arc(width / 2, height / 2, Math.max(1, width / 2 - 0.5), 0, Math.PI * 2, false)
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
            ringCooldownTimer.stop()
            udfps.ringCooldown = false
            udfps.hbmPressed = true
            udfpsHbm.setPressed(true)
        }
        onPositionChanged: {
            var dx = mouse.x - width / 2
            var dy = mouse.y - height / 2
            if (dx * dx + dy * dy > udfps.sensorRadius * udfps.sensorRadius)
                udfps.releaseHbm(true)
        }
        onReleased: udfps.releaseHbm(true)
        onCanceled: udfps.releaseHbm(true)
    }
}
