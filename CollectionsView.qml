// Zestawy startowe (kolekcje): instalacja całych pakietów jednym kliknięciem
import QtQuick
import QtQuick.Controls

Flickable {
    id: cv
    contentHeight: col.implicitHeight + 80
    clip: true
    boundsBehavior: Flickable.StopAtBounds
    ScrollBar.vertical: ScrollBar {}

    Column {
        id: col
        x: 24
        width: cv.width - 48
        spacing: 20

        Rectangle {
            width: parent.width
            height: 118
            radius: Store.r(26)
            color: Store.colPrimaryContainer
            Row {
                anchors { left: parent.left; leftMargin: 28; right: parent.right; rightMargin: 28; verticalCenter: parent.verticalCenter }
                spacing: 20
                Rectangle {
                    width: 64; height: 64; radius: Store.r(20)
                    color: Store.colPrimary
                    MIcon { anchors.centerIn: parent; text: "inventory_2"; fill: 1; size: 32; color: Store.colOnPrimary }
                }
                Column {
                    anchors.verticalCenter: parent.verticalCenter
                    spacing: 4
                    SText { text: "Zestawy startowe"; font.pixelSize: 28; font.weight: Font.Bold; color: Store.colOnPrimaryContainer }
                    SText { text: "Starannie dobrane komplety aplikacji Arch i AUR – zainstaluj brakujące jednym kliknięciem."; font.pixelSize: 14; color: Store.colOnPrimaryContainer; opacity: 0.85 }
                }
            }
            Btn {
                anchors { right: parent.right; rightMargin: 24; verticalCenter: parent.verticalCenter }
                kind: "tonal"; icon: "refresh"; text: "Odśwież"
                busy: Store.collectionsLoading
                onClicked: Store.loadCollections()
            }
        }

        Spinner {
            visible: Store.collectionsLoading && Store.collections.length === 0
            anchors.horizontalCenter: parent.horizontalCenter
            size: 38
        }

        Repeater {
            model: Store.collections
            Rectangle {
                id: card
                required property var modelData
                readonly property int installedCount: (modelData.items ?? []).filter(x => Store.isInstalled(x)).length
                readonly property int totalCount: (modelData.items ?? []).length
                readonly property bool allDone: totalCount > 0 && installedCount >= totalCount
                width: col.width
                height: cardCol.implicitHeight + 36
                radius: Store.r(24)
                color: Store.colLayer2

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
                            anchors.verticalCenter: parent.verticalCenter
                            Rectangle {
                                width: 48; height: 48; radius: Store.r(16)
                                color: Store.colSecondaryContainer
                                MIcon { anchors.centerIn: parent; text: card.modelData.icon; fill: 1; size: 24; color: Store.colOnSecondaryContainer }
                            }
                            Column {
                                anchors.verticalCenter: parent.verticalCenter
                                spacing: 2
                                SText { text: card.modelData.title; font.pixelSize: 20; font.weight: Font.Bold }
                                SText { text: card.modelData.subtitle; color: Store.colSubtext; font.pixelSize: 13 }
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

                    // Pasek postępu zestawu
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

                    // Lista pakietów w zestawie
                    Flow {
                        width: parent.width
                        spacing: 8
                        Repeater {
                            model: card.modelData.items ?? []
                            Rectangle {
                                id: pkgChip
                                required property var modelData
                                readonly property bool inst: Store.isInstalled(modelData)
                                width: prow.implicitWidth + 22
                                height: 34
                                radius: 17
                                color: inst ? Store.colPrimaryContainer : (pma.containsMouse ? Store.colLayer3 : Store.colLayer1)
                                border.width: inst ? 0 : 1
                                border.color: Store.colOutlineVariant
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
                                        font.pixelSize: 13; font.weight: pkgChip.inst ? Font.DemiBold : Font.Normal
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
