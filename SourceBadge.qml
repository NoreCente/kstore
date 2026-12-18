// Plakietka źródła (Arch / AUR / Flatpak / AppImage)
import QtQuick

Rectangle {
    id: b
    property string source: "arch"
    property bool compact: false
    implicitHeight: 22
    implicitWidth: row.implicitWidth + 14
    radius: Store.r(8)
    color: Store.sourceColor(source)
    Row {
        id: row
        anchors.centerIn: parent
        spacing: 4
        MIcon {
            text: Store.sourceInfo[b.source]?.icon ?? "apps"
            size: 14
            fill: 1
            color: Store.sourceOnColor(b.source)
            anchors.verticalCenter: parent.verticalCenter
        }
        SText {
            visible: !b.compact
            text: Store.sourceInfo[b.source]?.short ?? b.source
            font.pixelSize: 11
            font.weight: Font.DemiBold
            color: Store.sourceOnColor(b.source)
            anchors.verticalCenter: parent.verticalCenter
        }
    }
}
