// Pionowy kafelek aplikacji do półek na stronie głównej
import QtQuick

Item {
    id: tile
    property var item
    property int appearDelay: 0
    width: 168
    height: 214
    opacity: 0
    property real lift: 16
    Component.onCompleted: appear.start()
    SequentialAnimation {
        id: appear
        PauseAnimation { duration: Store.dur(Math.min(tile.appearDelay, 450)) }
        ParallelAnimation {
            NumberAnimation { target: tile; property: "opacity"; to: 1; duration: Store.dur(260) }
            NumberAnimation { target: tile; property: "lift"; to: 0; duration: Store.dur(480); easing.type: Easing.BezierSpline; easing.bezierCurve: Store.curveDecel }
        }
    }

    Rectangle {
        id: bg
        width: parent.width
        height: parent.height
        y: tile.lift + (ma.containsMouse ? -4 : 0)
        Behavior on y { NumberAnimation { duration: Store.dur(220); easing.type: Easing.OutCubic } }
        radius: Store.r(24)
        color: ma.containsMouse ? Store.colLayer3 : Store.colLayer2
        Behavior on color { ColorAnimation { duration: Store.dur(150) } }
        scale: ma.pressed ? 0.96 : 1
        Behavior on scale { NumberAnimation { duration: Store.dur(160) } }

        // poświata w kolorze akcentu przy najechaniu
        Rectangle {
            anchors.fill: parent
            radius: parent.radius
            opacity: ma.containsMouse ? 1 : 0
            Behavior on opacity { NumberAnimation { duration: Store.dur(250) } }
            gradient: Gradient {
                GradientStop { position: 0; color: Qt.alpha(Store.colPrimary, 0.16) }
                GradientStop { position: 0.6; color: "transparent" }
            }
        }
        MouseArea {
            id: ma
            anchors.fill: parent
            hoverEnabled: true
            cursorShape: Qt.PointingHandCursor
            acceptedButtons: Qt.LeftButton | Qt.RightButton
            onClicked: m => {
                if (m.button === Qt.RightButton) { const p = ma.mapToItem(null, m.x, m.y); Store.openMenu(tile.item, p.x, p.y); }
                else Store.openDetails(tile.item);
            }
        }
        Column {
            anchors { fill: parent; margins: 14 }
            spacing: 6
            Item {
                width: parent.width; height: 80
                AppIcon {
                    anchors.horizontalCenter: parent.horizontalCenter
                    item: tile.item; size: 76
                    scale: ma.containsMouse ? 1.08 : 1
                    Behavior on scale { NumberAnimation { duration: Store.dur(320); easing.type: Easing.BezierSpline; easing.bezierCurve: Store.curveSpatial } }
                }
            }
            SText {
                width: parent.width
                horizontalAlignment: Text.AlignHCenter
                text: tile.item?.name ?? ""
                font.pixelSize: 14
                font.weight: Font.DemiBold
                elide: Text.ElideRight
            }
            SText {
                width: parent.width
                height: 32
                horizontalAlignment: Text.AlignHCenter
                verticalAlignment: Text.AlignTop
                text: tile.item?.summary ?? ""
                color: Store.colSubtext
                font.pixelSize: 12
                wrapMode: Text.WordWrap
                maximumLineCount: 2
                elide: Text.ElideRight
            }
            Item {
                width: parent.width; height: 20
                SourceDots { anchors.centerIn: parent; item: tile.item; size: 18 }
            }
        }
        // znaczek „zainstalowano”
        Rectangle {
            visible: tile.item ? (tile.item.variants ?? [tile.item]).some(v => Store.isInstalled(v)) : false
            anchors { right: parent.right; top: parent.top; margins: 10 }
            width: 22; height: 22; radius: 11
            color: Store.colPrimary
            MIcon { anchors.centerIn: parent; text: "check"; size: 15; color: Store.colOnPrimary }
        }
    }
}
