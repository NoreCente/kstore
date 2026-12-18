// Pełny katalog aplikacji (tysiące pozycji) z filtrami kategorii, sortowaniem i wirtualizowaną siatką
import QtQuick
import QtQuick.Controls

Item {
    id: cv
    readonly property string src: Store.catalogSource
    readonly property int cols: Math.max(1, Math.floor((grid.width + Store.gap) / (Store.minCardWidth + Store.gap)))
    readonly property string title: src === "" ? "Wszystkie aplikacje" : Store.sourceInfo[src].label

    function fmt(n) { return n.toLocaleString(Qt.locale("pl_PL"), "f", 0); }

    // ---------- siatka
    GridView {
        id: grid
        anchors { left: parent.left; right: parent.right; top: parent.top; bottom: parent.bottom; leftMargin: 24; rightMargin: 24 - Store.gap }
        cellWidth: (width + 0) / cv.cols
        cellHeight: Store.cardHeight + Store.gap
        clip: true
        model: Store.catalogView.length
        cacheBuffer: 600
        boundsBehavior: Flickable.StopAtBounds
        ScrollBar.vertical: ScrollBar {}
        Connections {
            target: Store
            function onCatalogViewChanged() { Qt.callLater(grid.positionViewAtBeginning); }
            function onFeaturedItemsChanged() { Qt.callLater(grid.positionViewAtBeginning); }
        }

        header: Column {
            width: grid.width - Store.gap
            spacing: 10
            bottomPadding: (searchHint.visible || errs.visible || heroBox.visible) ? 14 : 0
            Item {
                id: heroBox
                visible: false
                width: parent.width
                height: visible ? 300 : 0
                onHeightChanged: if (grid.contentY < grid.originY + 320) Qt.callLater(grid.positionViewAtBeginning)
                HeroCarousel { anchors.fill: parent }
            }
            Column {
                width: parent.width
                spacing: 12
                bottomPadding: 4

                Item {
                    width: parent.width
                    height: 40
                    Row {
                        anchors.verticalCenter: parent.verticalCenter
                        spacing: 12
                        Rectangle {
                            width: 40; height: 40
                            radius: Store.r(13)
                            color: cv.src ? Store.sourceColor(cv.src) : Store.colPrimaryContainer
                            MIcon {
                                anchors.centerIn: parent
                                text: cv.src ? Store.sourceInfo[cv.src].icon : "explore"
                                fill: 1
                                color: cv.src ? Store.sourceOnColor(cv.src) : Store.colOnPrimaryContainer
                            }
                        }
                        SText {
                            text: cv.title
                            font.pixelSize: 24
                            font.weight: Font.DemiBold
                            anchors.verticalCenter: parent.verticalCenter
                        }
                        SText {
                            visible: !Store.catalogLoading
                            text: cv.fmt(Store.catalogView.length) + " aplikacji"
                            color: Store.colSubtext
                            font.pixelSize: 14
                            anchors.verticalCenter: parent.verticalCenter
                        }
                        Spinner { visible: Store.catalogLoading; anchors.verticalCenter: parent.verticalCenter }
                    }
                    Row {
                        anchors { right: parent.right; verticalCenter: parent.verticalCenter }
                        spacing: 10
                        Chip {
                            text: "Zweryfikowane"
                            icon: "verified"
                            checked: Store.onlyVerified
                            onClicked: Store.set("onlyVerified", !Store.onlyVerified)
                        }
                        Chip {
                            text: "Ukryj zainstalowane"
                            icon: "visibility_off"
                            checked: Store.hideInstalled
                            onClicked: Store.set("hideInstalled", !Store.hideInstalled)
                        }
                        Segmented {
                            options: [["recommended", "Polecane", "star"], ["popular", "Głosy", "thumb_up"], ["az", "A–Z", "sort_by_alpha"]]
                            value: Store.catalogSort
                            onPicked: v => Store.set("catalogSort", v)
                        }
                    }
                }

                // kategorie – przewijany rząd chipów z licznikami
                ListView {
                    id: cats
                    width: parent.width
                    height: 34
                    orientation: ListView.Horizontal
                    spacing: 8
                    clip: true
                    boundsBehavior: Flickable.StopAtBounds
                    model: Store.categories
                    delegate: Chip {
                        required property var modelData
                        readonly property int count: Store.categoryCounts[modelData[0]] ?? 0
                        text: modelData[1] + (Store.catalogLoading ? "" : "  " + cv.fmt(count))
                        icon: modelData[2]
                        checked: Store.category === modelData[0]
                        opacity: count === 0 && modelData[0] !== "" ? 0.45 : 1
                        onClicked: Store.setCategory(Store.category === modelData[0] ? "" : modelData[0])
                    }
                    WheelHandler {
                        onWheel: event => cats.flick(event.angleDelta.y * 8, 0)
                    }
                }
    
            }
            Rectangle {
                id: searchHint
                visible: Store.query.trim() !== ""
                width: parent.width
                height: 52
                radius: Store.r(17)
                color: Store.colLayer2
                MIcon { id: shi; text: "travel_explore"; color: Store.colPrimary; anchors { left: parent.left; leftMargin: 16; verticalCenter: parent.verticalCenter } }
                SText {
                    anchors { left: shi.right; leftMargin: 12; right: shb.left; rightMargin: 12; verticalCenter: parent.verticalCenter }
                    text: "Katalog zawiera najpopularniejsze aplikacje. Nie ma tego, czego szukasz?"
                    color: Store.colOnSurfaceVariant
                    font.pixelSize: 13
                    elide: Text.ElideRight
                }
                Btn {
                    id: shb
                    anchors { right: parent.right; rightMargin: 10; verticalCenter: parent.verticalCenter }
                    kind: "tonal"; icon: "search"; text: "Szukaj wszędzie (Enter)"
                    onClicked: Store.runSearch()
                }
            }
            SText {
                id: errs
                readonly property var e: Store.catalogErrors
                visible: Object.keys(e).length > 0
                width: parent.width
                text: "⚠ " + Object.keys(e).map(k => (Store.sourceInfo[k]?.label ?? k) + ": " + e[k]).join("  ·  ")
                color: Store.colError
                font.pixelSize: 13
                wrapMode: Text.WordWrap
            }
        }

        delegate: Item {
            id: cell
            required property int index
            width: grid.cellWidth
            height: grid.cellHeight
            AppCard {
                width: parent.width - Store.gap
                item: Store.catalogView[cell.index]
                appearDelay: cell.index < 24 ? cell.index * 28 : 0
            }
        }
    }

    // ładowanie katalogu
    Column {
        visible: Store.catalogLoading && Store.catalog.length === 0
        anchors.centerIn: parent
        spacing: 14
        Spinner { anchors.horizontalCenter: parent.horizontalCenter; size: 40 }
        SText {
            anchors.horizontalCenter: parent.horizontalCenter
            text: Store.catalogStep
            color: Store.colOnSurfaceVariant
        }
        SText {
            anchors.horizontalCenter: parent.horizontalCenter
            text: "Pierwsze pobranie katalogu trwa kilkanaście sekund, potem jest brany z pamięci podręcznej."
            color: Store.colSubtext
            font.pixelSize: 12
        }
    }
    SText {
        visible: !Store.catalogLoading && Store.catalogView.length === 0
        anchors.centerIn: parent
        text: Store.query.trim() !== "" ? "Brak wyników w katalogu – naciśnij Enter, aby szukać we wszystkich repozytoriach" : "Brak aplikacji dla tych filtrów"
        color: Store.colSubtext
    }
}
