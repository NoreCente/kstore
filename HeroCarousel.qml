// Karuzela polecanych aplikacji: zrzut ekranu w tle, przeciąganie / przewijanie, autoodtwarzanie
import QtQuick
import QtQuick.Effects

Item {
    id: hero
    property var items: Store.featuredItems
    visible: items.length > 0
    height: visible ? 300 : 0

    ListView {
        id: lv
        anchors.fill: parent
        orientation: ListView.Horizontal
        snapMode: ListView.SnapOneItem
        highlightRangeMode: ListView.StrictlyEnforceRange
        highlightMoveDuration: Store.dur(650)
        boundsBehavior: Flickable.StopAtBounds
        clip: true
        spacing: 14
        model: hero.items
        delegate: Item {
            id: slide
            required property var modelData
            required property int index
            width: lv.width
            height: lv.height
            // paralaksa: tło przesuwa się wolniej niż karta
            readonly property real offset: (x - lv.contentX) / Math.max(1, lv.width)

            Rectangle {
                id: card
                anchors.fill: parent
                radius: Store.r(30)
                color: Store.colPrimaryContainer
                border.width: Store.glassBorders ? 1 : 0
                border.color: Qt.alpha(Store.colPrimary, 0.25)
                clip: true
                layer.enabled: true
                layer.effect: MultiEffect {
                    maskEnabled: true
                    maskSource: mask
                }
                Image {
                    id: shot
                    x: -slide.offset * card.width * 0.35 - card.width * 0.05
                    width: card.width * 1.1
                    height: card.height
                    source: slide.modelData.shot
                    fillMode: Image.PreserveAspectCrop
                    asynchronous: true
                    sourceSize.width: 1400
                    opacity: status === Image.Ready ? 1 : 0
                    Behavior on opacity { NumberAnimation { duration: Store.dur(500) } }
                }
                Rectangle { // przyciemnienie od lewej, żeby tekst był czytelny
                    anchors.fill: parent
                    gradient: Gradient {
                        orientation: Gradient.Horizontal
                        GradientStop { position: 0.0; color: Qt.alpha(Store.colPrimaryContainer, 0.97) }
                        GradientStop { position: 0.45; color: Qt.alpha(Store.colPrimaryContainer, 0.82) }
                        GradientStop { position: 1.0; color: Qt.alpha(Store.colPrimaryContainer, 0.05) }
                    }
                }
                Column {
                    anchors { left: parent.left; leftMargin: 36; verticalCenter: parent.verticalCenter }
                    width: Math.min(card.width * 0.5, 460)
                    spacing: 12
                    opacity: 1 - Math.min(1, Math.abs(slide.offset) * 1.6)
                    transform: Translate { x: slide.offset * 80 }
                    Rectangle {
                        width: tagRow.implicitWidth + 20; height: 26; radius: 13
                        color: Qt.alpha(Store.colOnPrimaryContainer, 0.14)
                        Row {
                            id: tagRow
                            anchors.centerIn: parent
                            spacing: 5
                            MIcon { text: "local_fire_department"; fill: 1; size: 15; color: Store.colOnPrimaryContainer; anchors.verticalCenter: parent.verticalCenter }
                            SText { text: "Polecane · #" + (slide.index + 1) + " na Flathub"; font.pixelSize: 12; font.weight: Font.DemiBold; color: Store.colOnPrimaryContainer; anchors.verticalCenter: parent.verticalCenter }
                        }
                    }
                    Row {
                        spacing: 16
                        AppIcon { item: slide.modelData; size: 72; anchors.verticalCenter: parent.verticalCenter }
                        SText {
                            text: slide.modelData.name
                            font.pixelSize: 34
                            font.weight: Font.Bold
                            color: Store.colOnPrimaryContainer
                            anchors.verticalCenter: parent.verticalCenter
                            width: Math.min(implicitWidth, 340)
                            elide: Text.ElideRight
                        }
                    }
                    SText {
                        width: parent.width
                        text: slide.modelData.summary
                        font.pixelSize: 16
                        color: Store.colOnPrimaryContainer
                        opacity: 0.85
                        wrapMode: Text.WordWrap
                        maximumLineCount: 2
                        elide: Text.ElideRight
                    }
                    Row {
                        spacing: 10
                        ActionButton { item: slide.modelData; implicitHeight: 42 }
                        Btn { kind: "outlined"; icon: "info"; text: "Szczegóły"; implicitHeight: 42; onClicked: Store.openDetails(slide.modelData) }
                    }
                }
            }
            Rectangle { id: mask; anchors.fill: parent; radius: card.radius; visible: false; layer.enabled: true }
        }

        Timer {
            interval: Math.max(2, Store.heroInterval) * 1000
            running: Store.heroAutoPlay && Store.heroInterval > 0 && hero.visible && !lv.moving && !hoverArea.containsMouse && lv.count > 1
            repeat: true
            onTriggered: lv.currentIndex = (lv.currentIndex + 1) % lv.count
        }
    }
    MouseArea { // pauza autoodtwarzania pod kursorem (nie przechwytuje kliknięć)
        id: hoverArea
        anchors.fill: parent
        hoverEnabled: true
        acceptedButtons: Qt.NoButton
    }

    // kropki
    Row {
        anchors { horizontalCenter: parent.horizontalCenter; bottom: parent.bottom; bottomMargin: 14 }
        spacing: 6
        Repeater {
            model: lv.count
            Rectangle {
                required property int index
                width: index === lv.currentIndex ? 22 : 8
                height: 8; radius: 4
                color: index === lv.currentIndex ? Store.colOnPrimaryContainer : Qt.alpha(Store.colOnPrimaryContainer, 0.35)
                Behavior on width { NumberAnimation { duration: Store.dur(350); easing.type: Easing.BezierSpline; easing.bezierCurve: Store.curveSpatial } }
                MouseArea { anchors.fill: parent; anchors.margins: -4; cursorShape: Qt.PointingHandCursor; onClicked: lv.currentIndex = parent.index }
            }
        }
    }
    // strzałki
    Repeater {
        model: [-1, 1]
        Rectangle {
            required property int modelData
            visible: hoverArea.containsMouse && lv.count > 1
            anchors { verticalCenter: parent.verticalCenter; left: modelData < 0 ? parent.left : undefined; right: modelData > 0 ? parent.right : undefined; margins: 14 }
            width: 40; height: 40; radius: 20
            color: Qt.alpha(Store.colLayer1, 0.85)
            MIcon { anchors.centerIn: parent; text: parent.modelData < 0 ? "chevron_left" : "chevron_right" }
            MouseArea { anchors.fill: parent; cursorShape: Qt.PointingHandCursor; onClicked: lv.currentIndex = (lv.currentIndex + parent.modelData + lv.count) % lv.count }
        }
    }
}
