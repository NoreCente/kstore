// Panel pobierania wysuwany z prawej: postęp, prędkość, anulowanie, historia
import QtQuick
import QtQuick.Controls

Item {
    id: dd
    anchors.fill: parent
    visible: shade.opacity > 0

    Rectangle {
        id: shade
        anchors.fill: parent
        color: Store.c("scrim", "#000000")
        opacity: Store.downloadsOpen ? 0.25 : 0
        Behavior on opacity { NumberAnimation { duration: Store.dur(300) } }
        MouseArea { anchors.fill: parent; enabled: Store.downloadsOpen; onClicked: Store.downloadsOpen = false }
    }

    Rectangle {
        id: sheet
        width: Math.min(440, parent.width - 40)
        anchors { top: parent.top; bottom: parent.bottom; margins: 10 }
        x: Store.downloadsOpen ? parent.width - width - 10 : parent.width + 20
        Behavior on x { NumberAnimation { duration: Store.dur(500); easing.type: Easing.BezierSpline; easing.bezierCurve: Store.curveSpatial } }
        radius: Store.r(26)
        color: Store.colLayer1
        border.width: 1
        border.color: Store.colOutlineVariant
        MouseArea { anchors.fill: parent }

        Item {
            id: head
            anchors { left: parent.left; right: parent.right; top: parent.top; margins: 20 }
            height: 40
            SText { text: "Pobieranie i instalacje"; font.pixelSize: 20; font.weight: Font.DemiBold; anchors.verticalCenter: parent.verticalCenter }
            Row {
                anchors { right: parent.right; verticalCenter: parent.verticalCenter }
                spacing: 4
                Btn {
                    kind: "text"; icon: "cancel"; text: "Anuluj kolejkę"; pad: 10
                    visible: Store.tasks.filter(t => t.status === "queued").length >= 2
                    onClicked: Store.cancelQueued()
                }
                Btn { kind: "text"; icon: "clear_all"; text: "Wyczyść"; pad: 10; visible: Store.tasks.length > Store.activeTasks.length; onClicked: Store.clearFinished() }
                Btn { kind: "text"; icon: "close"; pad: 8; onClicked: Store.downloadsOpen = false }
            }
        }

        ListView {
            id: list
            anchors { left: parent.left; right: parent.right; top: head.bottom; bottom: parent.bottom; margins: 14; topMargin: 10 }
            spacing: 10
            clip: true
            model: Store.tasks.slice().reverse()
            ScrollBar.vertical: ScrollBar {}
            add: Transition { NumberAnimation { properties: "opacity"; from: 0; to: 1; duration: Store.dur(250) } }
            delegate: Rectangle {
                id: row
                required property var modelData
                readonly property var t: modelData
                readonly property bool active: t.status === "queued" || t.status === "running"
                readonly property bool hasLog: (t.log?.length ?? 0) > 0
                property bool expanded: false
                width: list.width
                height: rowTop.implicitHeight + (expanded && hasLog ? logBox.implicitHeight + 10 : 0) + 24
                radius: Store.r(18)
                color: active ? Store.colLayer2 : Qt.alpha(Store.colLayer2, 0.55)
                Behavior on height { NumberAnimation { duration: Store.dur(180) } }
                MouseArea {
                    anchors.fill: parent
                    enabled: row.hasLog
                    cursorShape: enabled ? Qt.PointingHandCursor : Qt.ArrowCursor
                    onClicked: row.expanded = !row.expanded
                }
                Row {
                    id: rowTop
                    anchors { left: parent.left; right: parent.right; top: parent.top; margins: 12 }
                    spacing: 12
                    Item {
                        width: 44; height: 44
                        AppIcon { anchors.fill: parent; item: row.t.item ?? null; size: 44 }
                        Rectangle { // znaczek stanu
                            anchors { right: parent.right; bottom: parent.bottom; margins: -4 }
                            width: 20; height: 20; radius: 10
                            visible: !row.active
                            color: row.t.status === "done" ? Store.colPrimary : Store.colError
                            MIcon { anchors.centerIn: parent; size: 14; text: row.t.status === "done" ? "check" : row.t.status === "cancelled" ? "block" : "priority_high"; color: Store.colOnPrimary }
                        }
                    }
                    Column {
                        id: col
                        width: parent.width - 44 - 12 - (actionBtn.visible ? 48 : 0)
                        spacing: 4
                        SText { width: parent.width; text: row.t.label; font.pixelSize: 14; font.weight: Font.DemiBold; elide: Text.ElideRight }
                        SText {
                            width: parent.width
                            text: row.t.status === "queued" ? "W kolejce…" : (row.t.line || "")
                            color: row.t.status === "failed" ? Store.colError : Store.colSubtext
                            font.pixelSize: 12
                            wrapMode: Text.WordWrap
                            maximumLineCount: 3
                            elide: Text.ElideRight
                        }
                        Item {
                            visible: row.t.status === "running"
                            width: parent.width; height: 14
                            Rectangle {
                                anchors.verticalCenter: parent.verticalCenter
                                width: parent.width; height: 6; radius: 3
                                color: Qt.alpha(Store.colPrimary, 0.18)
                                clip: true
                                Rectangle {
                                    height: parent.height; radius: 3
                                    color: Store.colPrimary
                                    width: (row.t.progress ?? -1) >= 0 ? parent.width * row.t.progress : parent.width * 0.3
                                    Behavior on width { NumberAnimation { duration: Store.dur(300) } }
                                    SequentialAnimation on x {
                                        running: (row.t.progress ?? -1) < 0 && row.visible
                                        loops: Animation.Infinite
                                        NumberAnimation { from: -120; to: 400; duration: 1200; easing.type: Easing.InOutCubic }
                                    }
                                }
                            }
                        }
                        SText {
                            visible: row.t.status === "running" && ((row.t.progress ?? -1) >= 0 || (row.t.speed ?? "") !== "")
                            text: ((row.t.progress ?? -1) >= 0 ? Math.round(row.t.progress * 100) + "%" : "") + ((row.t.speed ?? "") ? "  ·  " + row.t.speed : "")
                            color: Store.colPrimary
                            font.pixelSize: 12
                            font.weight: Font.DemiBold
                        }
                    }
                    Btn {
                        id: actionBtn
                        readonly property bool canCancel: row.active && !(row.t.status === "running" && row.t.root)
                        readonly property bool canRetry: row.t.status === "failed" || row.t.status === "cancelled"
                        visible: canCancel || canRetry
                        kind: "text"
                        icon: canCancel ? "close" : "refresh"
                        pad: 8
                        anchors.verticalCenter: parent.verticalCenter
                        onClicked: canCancel ? Store.cancel(row.t) : Store.retry(row.t)
                    }
                }
                Rectangle {
                    id: logBox
                    visible: row.expanded && row.hasLog
                    anchors { left: parent.left; right: parent.right; top: rowTop.bottom; margins: 12; topMargin: 10 }
                    implicitHeight: logTxt.implicitHeight + 16
                    radius: Store.r(12)
                    color: Store.colLayer1
                    SText {
                        id: logTxt
                        anchors { left: parent.left; right: parent.right; top: parent.top; margins: 8 }
                        text: (row.t.log ?? []).slice(-10).join("\n")
                        font.pixelSize: 11
                        font.family: "monospace"
                        color: Store.colSubtext
                        wrapMode: Text.WrapAnywhere
                    }
                }
            }
            SText {
                anchors.centerIn: parent
                visible: list.count === 0
                text: "Nic się teraz nie pobiera"
                color: Store.colSubtext
            }
        }
    }
}
