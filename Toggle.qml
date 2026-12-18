// Przełącznik Material 3
import QtQuick

Rectangle {
    id: t
    property bool checked: false
    signal toggled
    width: 52
    height: 32
    radius: 16
    color: checked ? Store.colPrimary : Store.colLayer3
    border.width: checked ? 0 : 2
    border.color: Store.colSubtext
    Behavior on color { ColorAnimation { duration: Store.dur(180) } }
    Rectangle {
        width: t.checked ? 24 : 16
        height: width
        radius: width / 2
        anchors.verticalCenter: parent.verticalCenter
        x: t.checked ? parent.width - width - 4 : 8
        color: t.checked ? Store.colOnPrimary : Store.colSubtext
        Behavior on x { NumberAnimation { duration: Store.dur(300); easing.type: Easing.BezierSpline; easing.bezierCurve: Store.curveSpatial } }
        Behavior on width { NumberAnimation { duration: Store.dur(200) } }
    }
    MouseArea {
        anchors.fill: parent
        cursorShape: Qt.PointingHandCursor
        onClicked: t.toggled()
    }
}
