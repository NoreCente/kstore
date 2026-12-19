// Ikona Material Symbols Rounded
import QtQuick

Text {
    property real size: 22
    property real fill: 0
    font.family: Store.fontIcons
    font.pixelSize: size
    font.variableAxes: ({ "FILL": fill, "opsz": Math.max(20, Math.min(48, size)) })
    renderType: Text.QtRendering
    color: Store.colOnSurface
    verticalAlignment: Text.AlignVCenter
    horizontalAlignment: Text.AlignHCenter
    Behavior on fill { NumberAnimation { duration: Store.dur(200) } }
}
