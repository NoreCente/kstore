// Grupa ustawień na zaokrąglonej karcie
import QtQuick

Rectangle {
    id: c
    property string title
    default property alias content: col.data
    width: parent ? parent.width : 400
    height: col.implicitHeight + 32
    radius: Store.r(23)
    color: Store.colLayer2
    Column {
        id: col
        anchors { left: parent.left; right: parent.right; top: parent.top; margins: 16 }
        spacing: 6
        SText {
            text: c.title
            font.pixelSize: 17
            font.weight: Font.DemiBold
            color: Store.colPrimary
            bottomPadding: 4
        }
    }
}
