// Chip filtra (włączanie źródeł)
import QtQuick

Rectangle {
    id: chip
    property string text
    property string icon
    property bool checked: false
    signal clicked
    implicitHeight: 32
    implicitWidth: row.implicitWidth + 24
    radius: Store.r(10)
    color: checked ? Store.colSecondaryContainer : "transparent"
    border.width: checked ? 0 : 1
    border.color: Store.colOutlineVariant
    Behavior on color { ColorAnimation { duration: Store.dur(150) } }
    Row {
        id: row
        anchors.centerIn: parent
        spacing: 6
        MIcon {
            text: chip.checked ? "check" : chip.icon
            size: 17
            color: chip.checked ? Store.colOnSecondaryContainer : Store.colOnSurfaceVariant
            anchors.verticalCenter: parent.verticalCenter
        }
        SText {
            text: chip.text
            font.pixelSize: 13
            font.weight: Font.Medium
            color: chip.checked ? Store.colOnSecondaryContainer : Store.colOnSurfaceVariant
            anchors.verticalCenter: parent.verticalCenter
        }
    }
    Rectangle {
        anchors.fill: parent
        radius: parent.radius
        color: Store.colOnSurface
        opacity: ma.pressed ? 0.12 : ma.containsMouse ? 0.06 : 0
    }
    MouseArea {
        id: ma
        anchors.fill: parent
        hoverEnabled: true
        cursorShape: Qt.PointingHandCursor
        onClicked: chip.clicked()
    }
}
