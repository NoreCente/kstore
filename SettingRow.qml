// Wiersz ustawienia: ikona, tytuł, opis i kontrolka po prawej
import QtQuick

Item {
    id: row
    property string icon
    property string title
    property string subtitle: ""
    default property alias control: holder.data
    width: parent ? parent.width : 400
    height: Math.max(56, texts.implicitHeight + 16, holder.childrenRect.height + 12)

    MIcon {
        id: ic
        text: row.icon
        size: 22
        color: Store.colOnSurfaceVariant
        anchors { left: parent.left; leftMargin: 4; verticalCenter: parent.verticalCenter }
    }
    Column {
        id: texts
        anchors { left: ic.right; leftMargin: 14; right: holder.left; rightMargin: 16; verticalCenter: parent.verticalCenter }
        spacing: 2
        SText { text: row.title; font.pixelSize: 15; font.weight: Font.Medium; width: parent.width; elide: Text.ElideRight }
        SText {
            visible: row.subtitle !== ""
            text: row.subtitle
            color: Store.colSubtext
            font.pixelSize: 13
            width: parent.width
            wrapMode: Text.WordWrap
        }
    }
    Item {
        id: holder
        anchors { right: parent.right; verticalCenter: parent.verticalCenter }
        width: childrenRect.width
        height: childrenRect.height
    }
}
