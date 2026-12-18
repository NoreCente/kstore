// Przycisk w stylu Material 3 (filled / tonal / text / outlined) z opcjonalnym postępem
import QtQuick

Rectangle {
    id: b
    property string text: ""
    property string icon: ""
    property string kind: "filled"
    property bool busy: false
    property real progress: -1
    property bool enabledState: true
    property real pad: 16
    signal clicked

    readonly property color fg: kind === "filled" ? Store.colOnPrimary
        : kind === "tonal" ? Store.colOnSecondaryContainer
        : kind === "danger" ? Store.colOnErrorContainer : Store.colPrimary
    implicitHeight: 36
    implicitWidth: row.implicitWidth + pad * 2
    radius: height / 2
    opacity: enabledState ? 1 : 0.5
    color: kind === "filled" ? Store.colPrimary : kind === "tonal" ? Store.colSecondaryContainer
        : kind === "danger" ? Store.colErrorContainer : "transparent"
    border.width: kind === "outlined" ? 1 : 0
    border.color: Store.colOutlineVariant
    scale: ma.pressed ? 0.96 : 1
    Behavior on scale { NumberAnimation { duration: Store.dur(120); easing.type: Easing.OutCubic } }
    Behavior on color { ColorAnimation { duration: Store.dur(200) } }

    // postęp operacji wypełnia przycisk od lewej – gradient z ostrą krawędzią,
    // więc wypełnienie zawsze mieści się w zaokrąglonym kształcie przycisku
    Rectangle {
        id: fill
        visible: b.busy
        anchors.fill: parent
        radius: b.radius
        property real p: b.progress >= 0 ? Math.max(0.001, Math.min(1, b.progress)) : 1
        Behavior on p { NumberAnimation { duration: Store.dur(300); easing.type: Easing.OutCubic } }
        readonly property color c: Qt.alpha(b.fg, b.progress >= 0 ? 0.24 : 0.10)
        gradient: Gradient {
            orientation: Gradient.Horizontal
            GradientStop { position: 0; color: fill.c }
            GradientStop { position: fill.p; color: fill.c }
            GradientStop { position: Math.min(1, fill.p + 0.002); color: "transparent" }
            GradientStop { position: 1; color: "transparent" }
        }
        SequentialAnimation on opacity {
            running: b.busy && b.progress < 0
            loops: Animation.Infinite
            NumberAnimation { from: 1; to: 0.3; duration: 700 }
            NumberAnimation { from: 0.3; to: 1; duration: 700 }
        }
    }
    Rectangle { // warstwa stanu (hover/press)
        anchors.fill: parent
        radius: parent.radius
        color: b.fg
        opacity: ma.pressed ? 0.14 : ma.containsMouse ? 0.08 : 0
        Behavior on opacity { NumberAnimation { duration: Store.dur(120) } }
    }
    // fala (ripple) od miejsca kliknięcia – przycięta do kształtu przycisku
    Item {
        anchors.fill: parent
        layer.enabled: rip.opacity > 0
        clip: true
        Rectangle {
            id: rip
            property real cx: 0
            property real cy: 0
            x: cx - width / 2; y: cy - height / 2
            width: 0; height: width; radius: width / 2
            color: b.fg
            opacity: 0
        }
    }
    ParallelAnimation {
        id: ripAnim
        NumberAnimation { target: rip; property: "width"; from: 0; to: b.width * 2.4; duration: Store.dur(500); easing.type: Easing.OutCubic }
        SequentialAnimation {
            NumberAnimation { target: rip; property: "opacity"; to: 0.22; duration: 60 }
            NumberAnimation { target: rip; property: "opacity"; to: 0; duration: Store.dur(440) }
        }
    }
    Row {
        id: row
        anchors.centerIn: parent
        spacing: 6
        MIcon {
            visible: b.icon !== ""
            text: b.icon
            size: 18
            color: b.fg
            anchors.verticalCenter: parent.verticalCenter
        }
        SText {
            visible: b.text !== ""
            text: b.text
            color: b.fg
            font.pixelSize: 13
            font.weight: Font.DemiBold
            anchors.verticalCenter: parent.verticalCenter
        }
    }
    MouseArea {
        id: ma
        anchors.fill: parent
        hoverEnabled: true
        cursorShape: Qt.PointingHandCursor
        enabled: b.enabledState
        onPressed: m => { rip.cx = m.x; rip.cy = m.y; if (Store.animations) ripAnim.restart(); }
        onClicked: b.clicked()
    }
}
