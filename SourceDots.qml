// Ikonki wszystkich źródeł, z których można zainstalować aplikację
import QtQuick

Row {
    id: sd
    property var item
    property real size: 20
    spacing: 3
    readonly property var vars: item?.variants ?? (item ? [item] : [])
    Repeater {
        model: sd.vars
        Rectangle {
            required property var modelData
            width: sd.size; height: sd.size; radius: sd.size / 2
            color: Store.sourceColor(modelData.source)
            border.width: modelData.source === sd.item?.source ? 1.5 : 0
            border.color: Store.sourceOnColor(modelData.source)
            MIcon {
                anchors.centerIn: parent
                text: Store.sourceInfo[parent.modelData.source]?.icon ?? "apps"
                size: sd.size * 0.62
                fill: 1
                color: Store.sourceOnColor(parent.modelData.source)
            }
        }
    }
}
