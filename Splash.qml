// Ekran startowy: animowane logo, nazwa i postęp wczytywania katalogu
import QtQuick

Rectangle {
    id: sp
    property bool active: true
    color: Store.colBackground
    opacity: active ? 1 : 0
    scale: active ? 1 : 1.06
    visible: opacity > 0
    Behavior on opacity { NumberAnimation { duration: Store.dur(450); easing.type: Easing.OutCubic } }
    Behavior on scale { NumberAnimation { duration: Store.dur(550); easing.type: Easing.OutCubic } }
    MouseArea { anchors.fill: parent; hoverEnabled: true }

    // delikatne „bańki” w tle
    Repeater {
        model: 3
        Rectangle {
            required property int index
            width: 420 + index * 160; height: width; radius: width / 2
            anchors.centerIn: parent
            color: "transparent"
            border.width: 1.5
            border.color: Qt.alpha(Store.colPrimary, 0.10 - index * 0.025)
            scale: pulse.s + index * 0.03
        }
    }
    QtObject { id: pulse; property real s: 0.9 }
    SequentialAnimation {
        running: sp.visible; loops: Animation.Infinite
        NumberAnimation { target: pulse; property: "s"; to: 1.05; duration: 1600; easing.type: Easing.InOutSine }
        NumberAnimation { target: pulse; property: "s"; to: 0.9; duration: 1600; easing.type: Easing.InOutSine }
    }

    Column {
        anchors.centerIn: parent
        spacing: 22

        Item {
            id: logo
            anchors.horizontalCenter: parent.horizontalCenter
            width: 132; height: 132
            property real t: 0
            NumberAnimation on t { from: 0; to: 1; duration: 900; easing.type: Easing.BezierSpline; easing.bezierCurve: Store.curveSpatial }
            scale: 0.4 + 0.6 * t
            opacity: t
            // dwa obracające się zaokrąglone kształty (jak „ciasteczko” Material 3 Expressive)
            Rectangle {
                anchors.centerIn: parent
                width: 120; height: 120; radius: Store.r(40)
                color: Store.colPrimaryContainer
                RotationAnimation on rotation { from: 0; to: 360; duration: 9000; loops: Animation.Infinite; running: sp.visible }
            }
            Rectangle {
                anchors.centerIn: parent
                width: 104; height: 104; radius: Store.r(34)
                color: Store.colPrimary
                rotation: 45
                RotationAnimation on rotation { from: 45; to: -315; duration: 6000; loops: Animation.Infinite; running: sp.visible }
            }
            MIcon {
                anchors.centerIn: parent
                text: "storefront"
                fill: 1
                size: 54
                color: Store.colOnPrimary
            }
        }

        SText {
            id: title
            anchors.horizontalCenter: parent.horizontalCenter
            text: "KStore"
            font.pixelSize: 40
            font.weight: Font.Bold
            font.letterSpacing: 1.5 + 6 * (1 - appear.t)
            opacity: appear.t
            QtObject { id: appear; property real t: 0 }
            NumberAnimation { target: appear; property: "t"; from: 0; to: 1; duration: 900; running: true; easing.type: Easing.OutCubic }
        }
        SText {
            anchors.horizontalCenter: parent.horizontalCenter
            text: "Arch · AUR · Flathub · AppImage · GitHub · Gry  ·  v" + Store.version
            color: Store.colSubtext
            font.pixelSize: 14
            opacity: appear.t
        }
        // pasek postępu nieokreślonego
        Rectangle {
            anchors.horizontalCenter: parent.horizontalCenter
            width: 220; height: 6; radius: 3
            color: Qt.alpha(Store.colPrimary, 0.18)
            clip: true
            Rectangle {
                id: bar
                width: 80; height: parent.height; radius: 3
                color: Store.colPrimary
                SequentialAnimation on x {
                    running: sp.visible; loops: Animation.Infinite
                    NumberAnimation { from: -80; to: 220; duration: 1100; easing.type: Easing.InOutCubic }
                }
            }
        }
        SText {
            anchors.horizontalCenter: parent.horizontalCenter
            text: Store.catalogStep || "Uruchamiam…"
            color: Store.colOnSurfaceVariant
            font.pixelSize: 13
        }
    }
}
