// Okrągły wskaźnik postępu (value < 0 → kręcący się łuk)
import QtQuick
import QtQuick.Shapes

Item {
    id: cp
    property real value: -1
    property real lineWidth: 3
    property color color: Store.colPrimary
    property color track: Qt.alpha(Store.colOnSurface, 0.12)
    implicitWidth: 28
    implicitHeight: 28
    readonly property real r: Math.min(width, height) / 2 - lineWidth / 2
    property real animValue: value
    Behavior on animValue { NumberAnimation { duration: Store.dur(300); easing.type: Easing.OutCubic } }

    Shape {
        anchors.fill: parent
        preferredRendererType: Shape.CurveRenderer
        ShapePath {
            strokeColor: cp.track; strokeWidth: cp.lineWidth; fillColor: "transparent"; capStyle: ShapePath.RoundCap
            PathAngleArc { centerX: cp.width / 2; centerY: cp.height / 2; radiusX: cp.r; radiusY: cp.r; startAngle: 0; sweepAngle: 360 }
        }
        ShapePath {
            strokeColor: cp.color; strokeWidth: cp.lineWidth; fillColor: "transparent"; capStyle: ShapePath.RoundCap
            PathAngleArc {
                centerX: cp.width / 2; centerY: cp.height / 2; radiusX: cp.r; radiusY: cp.r
                startAngle: cp.value < 0 ? spin.angle : -90
                sweepAngle: cp.value < 0 ? 100 : Math.max(2, 360 * cp.animValue)
            }
        }
    }
    QtObject { id: spin; property real angle: 0 }
    NumberAnimation on rotation { running: false }
    NumberAnimation {
        target: spin; property: "angle"; from: 0; to: 360; duration: 1000
        loops: Animation.Infinite; running: cp.visible && cp.value < 0
    }
}
