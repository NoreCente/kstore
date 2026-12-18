// Ikona aplikacji: z adresu URL, z motywu ikon albo monogram na kolorowym tle
import QtQuick
import Quickshell

Item {
    id: root
    property var item: null
    property real size: 56
    width: size
    height: size

    readonly property string themed: item && item.iconName ? Icons.get(item.iconName, "application-x-executable") : ""
    readonly property string src: item ? (item.icon || themed) : ""

    Rectangle {
        anchors.fill: parent
        radius: Store.r(root.size * 0.3)
        visible: img.status !== Image.Ready
        color: Store.sourceColor(root.item?.source ?? "")
        SText {
            anchors.centerIn: parent
            text: (root.item?.name ?? "?").replace(/^(python-|lib|ttf-|otf-)/, "").charAt(0).toUpperCase()
            font.pixelSize: root.size * 0.45
            font.weight: Font.Bold
            color: Store.sourceOnColor(root.item?.source ?? "")
        }
    }
    Image {
        id: img
        anchors.fill: parent
        source: root.src
        sourceSize: Qt.size(root.size * 2, root.size * 2)
        asynchronous: true
        fillMode: Image.PreserveAspectFit
        smooth: true
        mipmap: true
        cache: true
        opacity: status === Image.Ready ? 1 : 0
        Behavior on opacity { NumberAnimation { duration: Store.dur(200) } }
    }
}
