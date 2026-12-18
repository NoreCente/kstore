// Karta aplikacji (rozmiar: small / medium / large) z animacją najechania i pojawiania się
import QtQuick

Item {
    id: card
    property var item
    property bool updateMode: false
    property int appearDelay: 0
    readonly property string size: Store.cardSize
    readonly property bool large: size === "large"
    implicitHeight: Store.cardHeight
    height: implicitHeight

    // wejście: zanikanie + przesunięcie w górę z opóźnieniem zależnym od pozycji
    opacity: 0
    property real lift: 18
    Component.onCompleted: appear.start()
    SequentialAnimation {
        id: appear
        PauseAnimation { duration: Store.dur(Math.min(card.appearDelay, 400)) }
        ParallelAnimation {
            NumberAnimation { target: card; property: "opacity"; to: 1; duration: Store.dur(260) }
            NumberAnimation { target: card; property: "lift"; to: 0; duration: Store.dur(480); easing.type: Easing.BezierSpline; easing.bezierCurve: Store.curveDecel }
        }
    }

    Rectangle {
        id: bg
        width: parent.width
        height: parent.height
        y: card.lift + (ma.containsMouse ? -3 : 0)
        Behavior on y { NumberAnimation { duration: Store.dur(220); easing.type: Easing.OutCubic } }
        radius: Store.r(large ? 24 : card.size === "small" ? 14 : 20)
        color: ma.containsMouse ? Store.colLayer3 : Store.colLayer2
        border.width: ma.containsMouse ? 1 : 0
        border.color: Qt.alpha(Store.colPrimary, 0.35)
        Behavior on color { ColorAnimation { duration: Store.dur(150) } }
        scale: ma.pressed ? 0.97 : 1
        Behavior on scale { NumberAnimation { duration: Store.dur(180); easing.type: Easing.OutCubic } }

        // cień pod kartą przy najechaniu
        Rectangle {
            z: -1
            anchors { fill: parent; topMargin: 6; leftMargin: 4; rightMargin: 4; bottomMargin: -6 }
            radius: parent.radius
            color: Store.c("shadow", "#000000")
            opacity: ma.containsMouse ? 0.18 : 0
            Behavior on opacity { NumberAnimation { duration: Store.dur(220) } }
        }

        MouseArea {
            id: ma
            anchors.fill: parent
            hoverEnabled: true
            readonly property bool plain: card.item?.source === "appimage-local" || card.item?.source === "deb" || card.item?.source === "file"
            cursorShape: plain ? Qt.ArrowCursor : Qt.PointingHandCursor
            acceptedButtons: Qt.LeftButton | Qt.RightButton
            onClicked: m => {
                if (plain) return;
                if (m.button === Qt.RightButton) { const p = ma.mapToItem(null, m.x, m.y); Store.openMenu(card.item, p.x, p.y); }
                else Store.openDetails(card.item);
            }
        }

        // ---------- układ poziomy (small / medium)
        Item {
            visible: !card.large
            anchors { fill: parent; margins: card.size === "small" ? 10 : 14 }
            AppIcon {
                id: icon
                item: card.item
                size: card.size === "small" ? 40 : 58
                anchors.verticalCenter: parent.verticalCenter
                scale: ma.containsMouse ? 1.06 : 1
                Behavior on scale { NumberAnimation { duration: Store.dur(300); easing.type: Easing.BezierSpline; easing.bezierCurve: Store.curveSpatial } }
            }
            Column {
                anchors { left: icon.right; leftMargin: 13; right: act.left; rightMargin: 10; verticalCenter: parent.verticalCenter }
                spacing: 3
                SText {
                    width: parent.width
                    text: card.item?.name ?? ""
                    font.pixelSize: 15
                    font.weight: Font.DemiBold
                    elide: Text.ElideRight
                }
                SText {
                    width: parent.width
                    visible: card.size !== "small" || !card.updateMode
                    text: card.updateMode && card.item?.oldVersion ? card.item.oldVersion + "  →  " + card.item.version : (card.item?.summary ?? "")
                    color: Store.colSubtext
                    font.pixelSize: 13
                    wrapMode: Text.WordWrap
                    maximumLineCount: card.size === "small" ? 1 : 2
                    elide: Text.ElideRight
                }
                Row {
                    visible: card.size !== "small"
                    spacing: 6
                    topPadding: 2
                    SourceBadge { source: card.item?.source ?? "arch" }
                    SourceDots {
                        visible: (card.item?.variants?.length ?? 1) > 1
                        item: ({ source: card.item?.source, variants: (card.item?.variants ?? []).filter(v => v.source !== card.item?.source) })
                        size: 20
                        anchors.verticalCenter: parent.verticalCenter
                    }
                    SText {
                        visible: (card.item?.stars ?? 0) > 0
                        text: "★ " + ((card.item?.stars ?? 0) >= 1000 ? (card.item.stars / 1000).toFixed(1) + "k" : card.item?.stars)
                        color: Store.colSubtext
                        font.pixelSize: 11
                        anchors.verticalCenter: parent.verticalCenter
                    }
                    SText {
                        visible: !card.updateMode && (card.item?.version ?? "") !== ""
                        text: card.item?.version ?? ""
                        color: Store.colSubtext
                        font.pixelSize: 11
                        width: Math.min(implicitWidth, 110)
                        elide: Text.ElideRight
                        anchors.verticalCenter: parent.verticalCenter
                    }
                    MIcon {
                        visible: card.item?.verified ?? false
                        text: "verified"
                        fill: 1
                        size: 15
                        color: Store.colPrimary
                        anchors.verticalCenter: parent.verticalCenter
                    }
                }
            }
            ActionButton {
                id: act
                item: card.item
                updateMode: card.updateMode
                pad: card.size === "small" ? 10 : 14
                iconOnly: card.size === "small"
                anchors { right: parent.right; verticalCenter: parent.verticalCenter }
            }
        }

        // ---------- układ pionowy (large)
        Column {
            visible: card.large
            anchors { fill: parent; margins: 16 }
            spacing: 8
            Item {
                width: parent.width
                height: 72
                AppIcon {
                    item: card.item; size: 72
                    scale: ma.containsMouse ? 1.08 : 1
                    Behavior on scale { NumberAnimation { duration: Store.dur(300); easing.type: Easing.BezierSpline; easing.bezierCurve: Store.curveSpatial } }
                }
                SourceBadge { source: card.item?.source ?? "arch"; anchors { right: parent.right; top: parent.top } }
            }
            SText { width: parent.width; text: card.item?.name ?? ""; font.pixelSize: 16; font.weight: Font.DemiBold; elide: Text.ElideRight }
            SText {
                width: parent.width
                height: 34
                verticalAlignment: Text.AlignTop
                text: card.updateMode && card.item?.oldVersion ? card.item.oldVersion + " → " + card.item.version : (card.item?.summary ?? "")
                color: Store.colSubtext
                font.pixelSize: 13
                wrapMode: Text.WordWrap
                maximumLineCount: 2
                elide: Text.ElideRight
            }
            ActionButton { item: card.item; updateMode: card.updateMode; width: parent.width }
        }

        // pasek postępu na dole karty podczas instalacji
        Rectangle {
            readonly property var t: card.item ? Store.taskFor(card.item) : null
            visible: t !== null && t.status === "running"
            anchors { left: parent.left; right: parent.right; bottom: parent.bottom; leftMargin: parent.radius; rightMargin: parent.radius; bottomMargin: 4 }
            height: 3; radius: 2
            color: Qt.alpha(Store.colPrimary, 0.2)
            Rectangle {
                height: parent.height; radius: 2; color: Store.colPrimary
                width: (parent.t?.progress ?? -1) >= 0 ? parent.width * parent.t.progress : parent.width * 0.25
                Behavior on width { NumberAnimation { duration: Store.dur(300) } }
            }
        }
    }
}
