// Kafelek gry ze sklepu (Epic / Steam): grafika, cena / promocja, link do sklepu
import QtQuick

Rectangle {
    id: g
    property var game
    property string badge: ""
    property string sub: ""
    property bool highlight: false
    width: 300
    height: 236
    radius: Store.r(22)
    color: ma.containsMouse ? Store.colLayer3 : Store.colLayer2
    clip: true
    scale: ma.pressed ? 0.97 : ma.containsMouse ? 1.02 : 1
    Behavior on scale { NumberAnimation { duration: Store.dur(250); easing.type: Easing.BezierSpline; easing.bezierCurve: Store.curveSpatial } }
    Behavior on color { ColorAnimation { duration: Store.dur(150) } }

    Rectangle {
        id: imgBox
        anchors { left: parent.left; right: parent.right; top: parent.top; margins: 8 }
        height: 140
        radius: Store.r(16)
        color: Store.colLayer3
        clip: true
        Image {
            anchors.fill: parent
            source: g.game?.image ?? ""
            fillMode: Image.PreserveAspectCrop
            asynchronous: true
            sourceSize.width: 600
            opacity: status === Image.Ready ? 1 : 0
            Behavior on opacity { NumberAnimation { duration: Store.dur(400) } }
            scale: ma.containsMouse ? 1.06 : 1
            Behavior on scale { NumberAnimation { duration: Store.dur(600); easing.type: Easing.OutCubic } }
        }
        Rectangle {
            visible: g.badge !== ""
            anchors { left: parent.left; top: parent.top; margins: 8 }
            width: bl.implicitWidth + 16; height: 24; radius: 12
            color: g.highlight ? Store.colPrimary : Store.colTertiaryContainer
            SText { id: bl; anchors.centerIn: parent; text: g.badge; font.pixelSize: 12; font.weight: Font.Bold; color: g.highlight ? Store.colOnPrimary : Store.colOnTertiaryContainer }
        }
        Rectangle {
            visible: g.game?.linux ?? false
            anchors { right: parent.right; top: parent.top; margins: 8 }
            width: lx.implicitWidth + 14; height: 24; radius: 12
            color: Qt.alpha(Store.colLayer1, 0.85)
            SText { id: lx; anchors.centerIn: parent; text: "Linux"; font.pixelSize: 11; font.weight: Font.DemiBold }
        }
    }
    Column {
        anchors { left: parent.left; right: parent.right; top: imgBox.bottom; margins: 14; topMargin: 10 }
        spacing: 4
        SText { width: parent.width; text: g.game?.title ?? ""; font.pixelSize: 15; font.weight: Font.DemiBold; elide: Text.ElideRight }
        SText { width: parent.width; text: g.sub; color: Store.colSubtext; font.pixelSize: 12; elide: Text.ElideRight; textFormat: Text.StyledText }
    }
    MouseArea {
        id: ma
        anchors.fill: parent
        hoverEnabled: true
        cursorShape: Qt.PointingHandCursor
        onClicked: Store.openUrl(g.game?.url ?? "")
    }
}
