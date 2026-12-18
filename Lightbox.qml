// Podgląd zrzutu ekranu na całe okno: strzałki / kółko / przeciąganie, Esc lub klik zamyka
import QtQuick

Rectangle {
    id: lb
    readonly property var lb2: Store.lightbox
    property int index: 0
    onLb2Changed: if (lb2) index = Math.max(0, lb2.index)
    anchors.fill: parent
    color: Qt.alpha("#000000", 0.82)
    opacity: lb2 ? 1 : 0
    visible: opacity > 0
    Behavior on opacity { NumberAnimation { duration: Store.dur(220) } }
    focus: visible
    Keys.onEscapePressed: Store.lightbox = null
    Keys.onLeftPressed: lb.index = Math.max(0, lb.index - 1)
    Keys.onRightPressed: lb.index = Math.min((lb2?.list.length ?? 1) - 1, lb.index + 1)
    MouseArea { anchors.fill: parent; onClicked: Store.lightbox = null }

    ListView {
        id: lv
        anchors { fill: parent; margins: 50 }
        orientation: ListView.Horizontal
        snapMode: ListView.SnapOneItem
        highlightRangeMode: ListView.StrictlyEnforceRange
        currentIndex: lb.index
        onCurrentIndexChanged: lb.index = currentIndex
        highlightMoveDuration: Store.dur(400)
        model: lb.lb2?.list ?? []
        clip: true
        delegate: Item {
            required property string modelData
            width: lv.width; height: lv.height
            Image {
                anchors.fill: parent
                source: parent.modelData
                fillMode: Image.PreserveAspectFit
                asynchronous: true
                scale: lb.lb2 ? 1 : 0.9
                Behavior on scale { NumberAnimation { duration: Store.dur(350); easing.type: Easing.BezierSpline; easing.bezierCurve: Store.curveSpatial } }
            }
        }
    }
    Repeater {
        model: [-1, 1]
        Rectangle {
            required property int modelData
            anchors { verticalCenter: parent.verticalCenter; left: modelData < 0 ? parent.left : undefined; right: modelData > 0 ? parent.right : undefined; margins: 14 }
            width: 44; height: 44; radius: 22
            color: Qt.alpha("#ffffff", 0.15)
            MIcon { anchors.centerIn: parent; text: parent.modelData < 0 ? "chevron_left" : "chevron_right"; color: "white" }
            MouseArea { anchors.fill: parent; cursorShape: Qt.PointingHandCursor
                onClicked: lb.index = Math.max(0, Math.min((lb.lb2?.list.length ?? 1) - 1, lb.index + parent.modelData)) }
        }
    }
    SText {
        anchors { horizontalCenter: parent.horizontalCenter; bottom: parent.bottom; bottomMargin: 16 }
        text: (lb.index + 1) + " / " + (lb.lb2?.list.length ?? 0)
        color: "white"
    }
}
