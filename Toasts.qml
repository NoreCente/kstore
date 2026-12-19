// Dymki powiadomień na dole okna (dodano do kolejki, zainstalowano, błąd)
import QtQuick

Column {
    id: tc
    spacing: 8
    width: Math.min(520, parent ? parent.width - 40 : 520)
    Repeater {
        model: Store.toasts
        Rectangle {
            id: toast
            required property var modelData
            width: tc.width
            height: 60
            radius: Store.r(20)
            color: modelData.error ? Store.colErrorContainer : Store.c("inverse_surface", "#e3e2e9")
            readonly property color fg: modelData.error ? Store.colOnErrorContainer : Store.c("inverse_on_surface", "#2f3036")
            opacity: 0
            scale: 0.9
            property real lift: 30
            transform: Translate { y: toast.lift }
            Component.onCompleted: { opacity = 1; scale = 1; lift = 0; life.start(); }
            Behavior on opacity { NumberAnimation { duration: Store.dur(250) } }
            Behavior on scale { NumberAnimation { duration: Store.dur(400); easing.type: Easing.BezierSpline; easing.bezierCurve: Store.curveSpatial } }
            Behavior on lift { NumberAnimation { duration: Store.dur(400); easing.type: Easing.BezierSpline; easing.bezierCurve: Store.curveSpatial } }
            Timer { id: life; interval: toast.modelData.error ? 9000 : 5000; onTriggered: Store.dismissToast(toast.modelData.id) }

            MIcon {
                id: ic
                anchors { left: parent.left; leftMargin: 18; verticalCenter: parent.verticalCenter }
                text: toast.modelData.icon; size: 22; fill: toast.modelData.error ? 0 : 1; color: toast.fg
            }
            Column {
                anchors { left: ic.right; leftMargin: 12; right: acts.left; rightMargin: 10; verticalCenter: parent.verticalCenter }
                SText { width: parent.width; text: toast.modelData.title; color: toast.fg; font.pixelSize: 14; font.weight: Font.DemiBold; elide: Text.ElideRight }
                SText { width: parent.width; visible: text !== ""; text: toast.modelData.body; color: toast.fg; opacity: 0.85; font.pixelSize: 12; elide: Text.ElideRight }
            }
            Row {
                id: acts
                anchors { right: parent.right; rightMargin: 8; verticalCenter: parent.verticalCenter }
                SText {
                    visible: toast.modelData.item !== null
                    text: "Otwórz"
                    color: Store.c("inverse_primary", Store.colPrimary)
                    font.pixelSize: 14; font.weight: Font.Bold
                    anchors.verticalCenter: parent.verticalCenter
                    rightPadding: 10
                    MouseArea { anchors.fill: parent; anchors.margins: -8; cursorShape: Qt.PointingHandCursor; onClicked: { Store.launch(toast.modelData.item); Store.dismissToast(toast.modelData.id); } }
                }
                SText {
                    visible: toast.modelData.error && toast.modelData.item === null
                    text: "Log"
                    color: toast.fg
                    font.pixelSize: 13; font.weight: Font.Bold
                    anchors.verticalCenter: parent.verticalCenter
                    rightPadding: 10
                    MouseArea { anchors.fill: parent; anchors.margins: -8; cursorShape: Qt.PointingHandCursor; onClicked: { Store.downloadsOpen = true; Store.dismissToast(toast.modelData.id); } }
                }
                SText {
                    visible: !toast.modelData.error && toast.modelData.item === null && Store.activeTasks.length > 0
                    text: "Pokaż"
                    color: Store.c("inverse_primary", Store.colPrimary)
                    font.pixelSize: 14; font.weight: Font.Bold
                    anchors.verticalCenter: parent.verticalCenter
                    rightPadding: 10
                    MouseArea { anchors.fill: parent; anchors.margins: -8; cursorShape: Qt.PointingHandCursor; onClicked: { Store.downloadsOpen = true; Store.dismissToast(toast.modelData.id); } }
                }
                MIcon {
                    text: "close"; size: 18; color: toast.fg
                    anchors.verticalCenter: parent.verticalCenter
                    MouseArea { anchors.fill: parent; anchors.margins: -8; cursorShape: Qt.PointingHandCursor; onClicked: Store.dismissToast(toast.modelData.id) }
                }
            }
        }
    }
}
