import QtQuick 2.2
import Nemo.DBus 2.0
import "CutoutGeometry.js" as Geo

// System-wide SM7125 display cutout overlay (matches Android ScreenDecorations).
// Shows the small physical punch-hole ring/pill when idle and expands to the
// larger bleed-blocking ring/pill whenever front camera (cameraId=1) is open.
Item {
    id: cutoutOverlay

    anchors.fill: parent
    z: 100001
    visible: true

    property bool frontCameraActive: false

    readonly property real shortSide: Math.min(width, height)
    readonly property real longSide: Math.max(width, height)
    readonly property real sx: shortSide / Geo.panelW
    readonly property real sy: longSide / Geo.panelH
    readonly property var shape: frontCameraActive ? Geo.active : Geo.idle

    DBusInterface {
        id: cutoutDbus
        bus: DBus.SystemBus
        service: "org.sm7125.Cutout"
        path: "/org/sm7125/Cutout"
        iface: "org.sm7125.Cutout"
        signalsEnabled: true
        watchServiceStatus: true

        function frontCameraChanged(active) {
            cutoutOverlay.frontCameraActive = !!active
        }

        function syncState() {
            call("GetActive", [], function(res) {
                if (typeof res === "boolean")
                    cutoutOverlay.frontCameraActive = res
            })
        }

        onStatusChanged: {
            if (status === DBusInterface.Available)
                syncState()
        }

        Component.onCompleted: syncState()
    }

    Rectangle {
        color: "#000000"
        x: Math.round(cutoutOverlay.shape.x * cutoutOverlay.sx)
        y: Math.round(cutoutOverlay.shape.y * cutoutOverlay.sy)
        width: Math.round(cutoutOverlay.shape.w * cutoutOverlay.sx)
        height: Math.round(cutoutOverlay.shape.h * cutoutOverlay.sy)
        radius: Math.round(cutoutOverlay.shape.r * cutoutOverlay.sy)
    }
}
