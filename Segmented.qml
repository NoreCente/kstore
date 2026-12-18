// Przełącznik segmentowy: options = [[wartość, etykieta, ikona], ...]
import QtQuick

Row {
    id: seg
    property var options: []
    property string value: ""
    signal picked(string v)
    spacing: 2
    Repeater {
        model: seg.options
        Rectangle {
            id: opt
            required property var modelData
            required property int index
            readonly property bool sel: seg.value === modelData[0]
            height: 38
            width: Math.max(96, lr.implicitWidth + 28)
            topLeftRadius: index === 0 ? 19 : Store.r(6)
            bottomLeftRadius: index === 0 ? 19 : Store.r(6)
            topRightRadius: index === seg.options.length - 1 ? 19 : Store.r(6)
            bottomRightRadius: index === seg.options.length - 1 ? 19 : Store.r(6)
            color: sel ? Store.colPrimary : (oma.containsMouse ? Qt.lighter(Store.colLayer3, 1.15) : Store.colLayer3)
            Behavior on color { ColorAnimation { duration: Store.dur(180) } }
            Row {
                id: lr
                anchors.centerIn: parent
                spacing: 6
                MIcon {
                    visible: (opt.modelData[2] ?? "") !== ""
                    text: opt.sel ? "check" : (opt.modelData[2] ?? "")
                    size: 17
                    color: opt.sel ? Store.colOnPrimary : Store.colOnSurfaceVariant
                    anchors.verticalCenter: parent.verticalCenter
                }
                SText {
                    text: opt.modelData[1]
                    font.pixelSize: 13
                    font.weight: Font.Medium
                    color: opt.sel ? Store.colOnPrimary : Store.colOnSurface
                    anchors.verticalCenter: parent.verticalCenter
                }
            }
            MouseArea {
                id: oma
                anchors.fill: parent
                hoverEnabled: true
                cursorShape: Qt.PointingHandCursor
                onClicked: seg.picked(opt.modelData[0])
            }
        }
    }
}
