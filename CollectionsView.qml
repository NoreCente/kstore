// Zestawy startowe (kolekcje 7.1): filtr kategorii, wyszukiwarka, instalacja jednym kliknięciem
import QtQuick
import QtQuick.Controls

Flickable {
    id: cv
    contentHeight: col.implicitHeight + 80
    clip: true
    boundsBehavior: Flickable.StopAtBounds
    ScrollBar.vertical: ScrollBar {}

    property string groupFilter: ""
    property string searchText: ""
    readonly property var groups: [
        ["", "Wszystkie", "apps"],
        ["gaming", "Gry i Mody", "sports_esports"],
        ["system", "Sprzęt i Wayland", "memory"],
        ["dev", "Dev i AI", "code"],
        ["daily", "Codzienne i Media", "auto_awesome"]
    ]
    function groupOf(c) {
        if (c.group && c.group !== "other") return c.group;
        const id = c.id || "";
        if (id === "gaming" || id === "minecraft" || id === "mods" || id === "emulators") return "gaming";
        if (id === "wayland" || id === "streaming_hw") return "system";
        if (id === "dev" || id === "ai") return "dev";
        return "daily";
    }
    readonly property var filtered: Store.collections.filter(c => {
        if (cv.groupFilter && cv.groupOf(c) !== cv.groupFilter) return false;
        const q = cv.searchText.trim().toLowerCase();
        if (!q) return true;
        if ((c.title + " " + c.subtitle).toLowerCase().includes(q)) return true;
        return (c.items ?? []).some(x => (x.name + " " + x.id + " " + (x.summary ?? "")).toLowerCase().includes(q));
    })

    Column {
        id: col
        x: 24
        width: cv.width - 48
        spacing: 18

        Rectangle {
            width: parent.width
            height: 118
            radius: Store.r(26)
            gradient: Gradient {
                orientation: Gradient.Horizontal
                GradientStop { position: 0.0; color: Store.colPrimaryContainer }
                GradientStop { position: 1.0; color: Store.mix(Store.colTertiaryContainer, Store.colPrimaryContainer, 0.5) }
            }
            border.width: Store.glassBorders ? 1 : 0
            border.color: Store.colPanelBorder
            Row {
                anchors { left: parent.left; leftMargin: 28; right: refBtn.left; rightMargin: 16; verticalCenter: parent.verticalCenter }
                spacing: 20
                Rectangle {
                    width: 64; height: 64; radius: Store.r(20)
                    color: Store.colPrimary
                    MIcon { anchors.centerIn: parent; text: "inventory_2"; fill: 1; size: 32; color: Store.colOnPrimary }
                }
                Column {
                    anchors.verticalCenter: parent.verticalCenter
                    width: parent.width - 84
                    spacing: 4
                    SText { text: "Zestawy startowe"; font.pixelSize: 28; font.weight: Font.Bold; color: Store.colOnPrimaryContainer }
                    SText { width: parent.width; elide: Text.ElideRight; text: Store.collections.length + " kolekcji: BeamMP, menedżery modów, emulatory, sprzęt, gry, AI i programowanie."; font.pixelSize: 14; color: Store.colOnPrimaryContainer; opacity: 0.85 }
                }
            }
            Btn {
                id: refBtn
                anchors { right: parent.right; rightMargin: 24; verticalCenter: parent.verticalCenter }
                kind: "tonal"; icon: "refresh"; text: "Odśwież"
                busy: Store.collectionsLoading
                onClicked: Store.loadCollections()
            }
        }

        // Pasek filtrów i wyszukiwania kolekcji
        Item {
            width: parent.width
            height: Math.max(gfRow.implicitHeight, colSearch.height)
            Flow {
                id: gfRow
                anchors { left: parent.left; right: colSearch.left; rightMargin: 12; verticalCenter: parent.verticalCenter }
                spacing: 8
                Repeater {
                    model: cv.groups
                    Chip {
                        required property var modelData
                        text: modelData[1]
                        icon: modelData[2]
                        checked: cv.groupFilter === modelData[0]
                        onClicked: cv.groupFilter = modelData[0]
                    }
                }
            }
            Rectangle {
                id: colSearch
                anchors { right: parent.right; verticalCenter: parent.verticalCenter }
                width: Math.min(280, Math.max(180, col.width * 0.28))
                height: 38
                radius: 19
                color: Store.colCardBg
                border.width: csField.activeFocus ? 2 : (Store.glassBorders ? 1 : 0)
                border.color: csField.activeFocus ? Store.colPrimary : Store.colCardBorder
                MIcon { id: csi; anchors { left: parent.left; leftMargin: 12; verticalCenter: parent.verticalCenter } text: "search"; size: 18; color: Store.colSubtext }
                TextField {
                    id: csField
                    anchors { left: csi.right; right: parent.right; leftMargin: 6; rightMargin: 10; verticalCenter: parent.verticalCenter }
                    background: null
                    placeholderText: "Szukaj w zestawach (np. BeamMP)…"
                    placeholderTextColor: Store.colSubtext
                    color: Store.colOnSurface
                    font.family: Store.fontMain
                    font.pixelSize: 13
                    onTextChanged: cv.searchText = text
                }
            }
        }

        Spinner {
            visible: Store.collectionsLoading && Store.collections.length === 0
            anchors.horizontalCenter: parent.horizontalCenter
            size: 38
        }

        SText {
            visible: !Store.collectionsLoading && cv.filtered.length === 0
            anchors.horizontalCenter: parent.horizontalCenter
            text: "Brak zestawów pasujących do filtra."
            color: Store.colSubtext
        }

        Repeater {
            model: cv.filtered
            Rectangle {
                id: card
                required property var modelData
                readonly property int installedCount: (modelData.items ?? []).filter(x => Store.isInstalled(x)).length
                readonly property int totalCount: (modelData.items ?? []).length
                readonly property bool allDone: totalCount > 0 && installedCount >= totalCount
                width: col.width
                height: cardCol.implicitHeight + 36
                radius: Store.r(24)
                color: Store.colCardBg
                border.width: Store.glassBorders ? 1 : 0
                border.color: Store.colCardBorder

                Column {
                    id: cardCol
                    anchors { left: parent.left; right: parent.right; top: parent.top; margins: 20 }
                    spacing: 14

                    Item {
                        width: parent.width
                        height: Math.max(headRow.implicitHeight, instBtn.implicitHeight)
                        Row {
                            id: headRow
                            spacing: 14
                            anchors { left: parent.left; right: instBtn.left; rightMargin: 12; verticalCenter: parent.verticalCenter }
                            Rectangle {
                                width: 48; height: 48; radius: Store.r(16)
                                color: Store.colSecondaryContainer
                                MIcon { anchors.centerIn: parent; text: card.modelData.icon; fill: 1; size: 24; color: Store.colOnSecondaryContainer }
                            }
                            Column {
                                anchors.verticalCenter: parent.verticalCenter
                                width: parent.width - 62
                                spacing: 2
                                SText { width: parent.width; elide: Text.ElideRight; text: card.modelData.title; font.pixelSize: 20; font.weight: Font.Bold }
                                SText { width: parent.width; elide: Text.ElideRight; text: card.modelData.subtitle; color: Store.colSubtext; font.pixelSize: 13 }
                            }
                        }
                        Row {
                            id: instBtn
                            anchors { right: parent.right; verticalCenter: parent.verticalCenter }
                            spacing: 12
                            SText {
                                anchors.verticalCenter: parent.verticalCenter
                                text: card.installedCount + " / " + card.totalCount
                                font.pixelSize: 13; font.weight: Font.DemiBold
                                color: card.allDone ? Store.colPrimary : Store.colSubtext
                            }
                            Btn {
                                kind: card.allDone ? "tonal" : "filled"
                                icon: card.allDone ? "check_circle" : "download"
                                text: card.allDone ? "Gotowe" : "Zainstaluj brakujące"
                                enabled: !card.allDone && card.totalCount > 0
                                onClicked: Store.installCollection(card.modelData)
                            }
                        }
                    }

                    Rectangle {
                        width: parent.width
                        height: 6
                        radius: 3
                        color: Qt.alpha(Store.colPrimary, 0.16)
                        Rectangle {
                            height: parent.height
                            radius: 3
                            color: Store.colPrimary
                            width: card.totalCount > 0 ? parent.width * (card.installedCount / card.totalCount) : 0
                            Behavior on width { NumberAnimation { duration: Store.dur(350) } }
                        }
                    }

                    Flow {
                        width: parent.width
                        spacing: 8
                        Repeater {
                            model: card.modelData.items ?? []
                            Rectangle {
                                id: pkgChip
                                required property var modelData
                                readonly property bool inst: Store.isInstalled(modelData)
                                readonly property bool match: cv.searchText.trim() !== "" && (modelData.name + " " + modelData.id).toLowerCase().includes(cv.searchText.trim().toLowerCase())
                                width: prow.implicitWidth + 22
                                height: 34
                                radius: 17
                                color: inst ? Store.colPrimaryContainer : match ? Store.colSecondaryContainer : (pma.containsMouse ? Store.colCardHover : Store.colLayer1)
                                border.width: inst ? 0 : 1
                                border.color: match ? Store.colPrimary : Store.colOutlineVariant
                                Row {
                                    id: prow
                                    anchors.centerIn: parent
                                    spacing: 6
                                    MIcon {
                                        size: 16; fill: pkgChip.inst ? 1 : 0
                                        text: pkgChip.inst ? "check_circle" : Store.sourceInfo[pkgChip.modelData.source]?.icon ?? "apps"
                                        color: pkgChip.inst ? Store.colOnPrimaryContainer : Store.colOnSurfaceVariant
                                        anchors.verticalCenter: parent.verticalCenter
                                    }
                                    SText {
                                        text: pkgChip.modelData.name
                                        font.pixelSize: 13; font.weight: pkgChip.inst || pkgChip.match ? Font.DemiBold : Font.Normal
                                        color: pkgChip.inst ? Store.colOnPrimaryContainer : Store.colOnSurface
                                        anchors.verticalCenter: parent.verticalCenter
                                    }
                                }
                                MouseArea {
                                    id: pma
                                    anchors.fill: parent
                                    hoverEnabled: true
                                    cursorShape: Qt.PointingHandCursor
                                    onClicked: Store.openDetails(pkgChip.modelData)
                                }
                            }
                        }
                    }
                }
            }
        }
    }
}
