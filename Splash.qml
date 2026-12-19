// Ekran powitalny KStore 7.0: świetlista aura, animowane logo, pigułki źródeł i postęp
import QtQuick

Rectangle {
    id: sp
    property bool active: Store.showSplash
    anchors.fill: parent
    color: Store.colBackground
    z: 900
    opacity: active ? 1 : 0
    scale: active ? 1 : 1.04
    visible: opacity > 0.01
    Behavior on opacity { NumberAnimation { duration: Store.dur(480); easing.type: Easing.OutCubic } }
    Behavior on scale { NumberAnimation { duration: Store.dur(480); easing.type: Easing.OutCubic } }

    // Ambientowa poświata w kolorze akcentu
    Rectangle {
        anchors.centerIn: parent
        width: 520; height: 520; radius: 260
        color: Qt.alpha(Store.colPrimary, 0.1)
        opacity: sp.visible ? 1 : 0
        SequentialAnimation on scale {
            running: sp.visible; loops: Animation.Infinite
            NumberAnimation { from: 0.92; to: 1.08; duration: 2400; easing.type: Easing.InOutSine }
            NumberAnimation { from: 1.08; to: 0.92; duration: 2400; easing.type: Easing.InOutSine }
        }
    }
    Rectangle {
        anchors.centerIn: parent
        width: 340; height: 340; radius: 170
        color: Qt.alpha(Store.colPrimaryContainer, 0.26)
    }

    Column {
        anchors.centerIn: parent
        spacing: 18

        Item {
            anchors.horizontalCenter: parent.horizontalCenter
            width: 140; height: 140
            Rectangle {
                anchors.centerIn: parent
                width: 132; height: 132; radius: Store.r(44)
                color: "transparent"
                border.width: 2
                border.color: Qt.alpha(Store.colPrimary, 0.35)
                RotationAnimation on rotation { from: 0; to: 360; duration: 12000; loops: Animation.Infinite; running: sp.visible }
            }
            Rectangle {
                anchors.centerIn: parent
                width: 112; height: 112; radius: Store.r(36)
                color: Store.colPrimaryContainer
                RotationAnimation on rotation { from: 0; to: -360; duration: 9000; loops: Animation.Infinite; running: sp.visible }
            }
            Rectangle {
                anchors.centerIn: parent
                width: 96; height: 96; radius: Store.r(30)
                gradient: Gradient {
                    GradientStop { position: 0.0; color: Store.colPrimary }
                    GradientStop { position: 1.0; color: Store.mix(Store.colPrimary, Store.colPrimaryContainer, 0.55) }
                }
                rotation: 12
                MIcon {
                    anchors.centerIn: parent
                    rotation: -12
                    text: "storefront"
                    fill: 1
                    size: 48
                    color: Store.colOnPrimary
                }
            }
        }

        Row {
            anchors.horizontalCenter: parent.horizontalCenter
            spacing: 10
            opacity: appear.t
            QtObject { id: appear; property real t: 0 }
            NumberAnimation { target: appear; property: "t"; from: 0; to: 1; duration: 800; running: true; easing.type: Easing.OutCubic }
            SText {
                text: "KStore"
                font.pixelSize: 44
                font.weight: Font.Bold
                font.letterSpacing: 1.2 + 5 * (1 - appear.t)
                anchors.verticalCenter: parent.verticalCenter
            }
            Rectangle {
                anchors.verticalCenter: parent.verticalCenter
                width: vt.implicitWidth + 16; height: 26; radius: 13
                color: Store.colPrimaryContainer
                SText { id: vt; anchors.centerIn: parent; text: "7.1"; font.pixelSize: 13; font.weight: Font.Bold; color: Store.colOnPrimaryContainer }
            }
        }

        Flow {
            anchors.horizontalCenter: parent.horizontalCenter
            width: Math.min(sp.width - 80, 560)
            spacing: 6
            opacity: appear.t
            Repeater {
                model: ["Arch", "AUR", "Flathub", "AppImage", "GitHub", "BeamMP", "Mody", "Zestawy", "Auto-Update"]
                Rectangle {
                    required property string modelData
                    width: pt.implicitWidth + 16; height: 24; radius: 12
                    color: Qt.alpha(Store.colLayer2, 0.85)
                    border.width: 1; border.color: Store.colCardBorder
                    SText { id: pt; anchors.centerIn: parent; text: parent.modelData; font.pixelSize: 11; font.weight: Font.Medium; color: Store.colOnSurfaceVariant }
                }
            }
        }

        Rectangle {
            anchors.horizontalCenter: parent.horizontalCenter
            width: 240; height: 6; radius: 3
            color: Qt.alpha(Store.colPrimary, 0.16)
            clip: true
            Rectangle {
                width: 86; height: parent.height; radius: 3
                color: Store.colPrimary
                SequentialAnimation on x {
                    running: sp.visible; loops: Animation.Infinite
                    NumberAnimation { from: -86; to: 240; duration: 1050; easing.type: Easing.InOutCubic }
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
