// Ekran powitalny KStore 7.3 – dynamiczna wersja, lekki, szybki, oparty na backendzie Go.
import QtQuick

Rectangle {
    id: sp
    property bool active: Store.showSplash
    anchors.fill: parent
    color: Store.colBackground
    z: 900
    opacity: active ? 1 : 0
    scale: active ? 1 : 1.03
    visible: opacity > 0.01
    Behavior on opacity { NumberAnimation { duration: Store.dur(380); easing.type: Easing.OutCubic } }
    Behavior on scale { NumberAnimation { duration: Store.dur(380); easing.type: Easing.OutCubic } }

    Column {
        anchors.centerIn: parent
        spacing: 20

        Item {
            anchors.horizontalCenter: parent.horizontalCenter
            width: 112; height: 112
            Canvas {
                id: ring
                anchors.fill: parent
                property real angle: 0
                NumberAnimation on angle {
                    from: 0; to: 360; duration: 1800
                    loops: Animation.Infinite; running: sp.visible && Store.animations
                }
                onAngleChanged: requestPaint()
                onPaint: {
                    const ctx = getContext("2d");
                    ctx.reset();
                    const cx = width / 2, cy = height / 2, rad = 48;
                    ctx.lineWidth = 3;
                    ctx.strokeStyle = Qt.alpha(Store.colPrimary, 0.16);
                    ctx.beginPath(); ctx.arc(cx, cy, rad, 0, Math.PI * 2); ctx.stroke();
                    const a = angle * Math.PI / 180;
                    ctx.strokeStyle = Store.colPrimary;
                    ctx.lineCap = "round";
                    ctx.beginPath(); ctx.arc(cx, cy, rad, a, a + Math.PI * 0.65); ctx.stroke();
                }
            }
            Rectangle {
                anchors.centerIn: parent
                width: 78; height: 78; radius: Store.r(24)
                color: Store.colPrimary
                MIcon { anchors.centerIn: parent; text: "storefront"; fill: 1; size: 40; color: Store.colOnPrimary }
            }
        }

        Row {
            anchors.horizontalCenter: parent.horizontalCenter
            spacing: 10
            SText { text: "KStore"; font.pixelSize: 40; font.weight: Font.Bold; anchors.verticalCenter: parent.verticalCenter }
            Rectangle {
                anchors.verticalCenter: parent.verticalCenter
                width: vt.implicitWidth + 14; height: 24; radius: Store.r(8)
                color: Store.colPrimaryContainer
                SText { id: vt; anchors.centerIn: parent; text: Store.version; font.pixelSize: 12; font.weight: Font.Bold; color: Store.colOnPrimaryContainer }
            }
        }

        SText {
            anchors.horizontalCenter: parent.horizontalCenter
            text: Store.catalogStep || "Uruchamiam backend Go…"
            color: Store.colSubtext
            font.pixelSize: Store.sp(13)
        }
    }
}
