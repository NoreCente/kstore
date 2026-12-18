// Poziomy, przeciągany rząd elementów z nagłówkiem i strzałkami
import QtQuick

Column {
    id: hr
    property string title
    property string icon
    property string subtitle: ""
    property var model: []
    property Component delegate
    property int itemWidth: 300
    property int itemHeight: 236
    width: parent ? parent.width : 600
    spacing: 10
    visible: model.length > 0

    Item {
        width: parent.width
        height: 36
        Row {
            anchors.verticalCenter: parent.verticalCenter
            spacing: 10
            Rectangle {
                width: 32; height: 32; radius: Store.r(11)
                color: Store.colSecondaryContainer
                MIcon { anchors.centerIn: parent; text: hr.icon; fill: 1; size: 19; color: Store.colOnSecondaryContainer }
            }
            SText { text: hr.title; font.pixelSize: 19; font.weight: Font.DemiBold; anchors.verticalCenter: parent.verticalCenter }
            SText { text: hr.subtitle; color: Store.colSubtext; font.pixelSize: 13; anchors.verticalCenter: parent.verticalCenter }
        }
        Row {
            anchors { right: parent.right; verticalCenter: parent.verticalCenter }
            spacing: 6
            Btn { kind: "tonal"; icon: "chevron_left"; pad: 8; onClicked: lv.flick(2200, 0) }
            Btn { kind: "tonal"; icon: "chevron_right"; pad: 8; onClicked: lv.flick(-2200, 0) }
        }
    }
    ListView {
        id: lv
        width: parent.width
        height: hr.itemHeight + 16
        orientation: ListView.Horizontal
        spacing: 12
        clip: true
        boundsBehavior: Flickable.StopAtBounds
        model: hr.model
        delegate: hr.delegate
        topMargin: 8
        WheelHandler { onWheel: e => lv.flick(e.angleDelta.y * 10, 0) }
    }
}
