// Półka: nagłówek z „Zobacz wszystko” + przewijany rząd kafelków
import QtQuick

Column {
    id: sh
    property string title
    property string icon
    property string category: ""
    property string source: ""
    property var items: []
    width: parent ? parent.width : 800
    spacing: 10
    visible: items.length > 0

    Item {
        width: parent.width
        height: 36
        Row {
            anchors.verticalCenter: parent.verticalCenter
            spacing: 10
            Rectangle {
                width: 32; height: 32; radius: Store.r(11)
                color: sh.source ? Store.sourceColor(sh.source) : Store.colSecondaryContainer
                MIcon { anchors.centerIn: parent; text: sh.icon; fill: 1; size: 19; color: sh.source ? Store.sourceOnColor(sh.source) : Store.colOnSecondaryContainer }
            }
            SText { text: sh.title; font.pixelSize: 20; font.weight: Font.DemiBold; anchors.verticalCenter: parent.verticalCenter }
        }
        Row {
            anchors { right: parent.right; verticalCenter: parent.verticalCenter }
            spacing: 6
            Btn {
                kind: "text"; text: "Zobacz wszystko"; icon: "arrow_forward"; pad: 10
                onClicked: { Store.go("catalog", sh.source); if (sh.category) Store.setCategory(sh.category); }
            }
            Btn { kind: "tonal"; icon: "chevron_left"; pad: 8; onClicked: lv.flick(2400, 0) }
            Btn { kind: "tonal"; icon: "chevron_right"; pad: 8; onClicked: lv.flick(-2400, 0) }
        }
    }
    ListView {
        id: lv
        width: parent.width
        height: 230
        orientation: ListView.Horizontal
        spacing: 12
        clip: true
        cacheBuffer: 400
        boundsBehavior: Flickable.StopAtBounds
        topMargin: 8
        model: sh.items
        delegate: AppTile {
            required property var modelData
            required property int index
            item: modelData
            appearDelay: index * 35
        }
        WheelHandler {
            acceptedDevices: PointerDevice.Mouse
            onWheel: e => { if (Math.abs(e.angleDelta.x) > Math.abs(e.angleDelta.y) || (e.modifiers & Qt.ShiftModifier)) lv.flick((e.angleDelta.x || e.angleDelta.y) * 10, 0); else e.accepted = false; }
        }
    }
}
