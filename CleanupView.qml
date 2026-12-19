// Porządki: osierocone pakiety, pamięci podręczne, nieużywane runtime'y Flatpak, kosz
import QtQuick
import QtQuick.Controls

Flickable {
    id: cv
    contentHeight: col.implicitHeight + 100
    clip: true
    boundsBehavior: Flickable.StopAtBounds
    ScrollBar.vertical: ScrollBar {}
    readonly property var c: Store.cleanup
    readonly property real total: c ? c.orphansSize + c.pacmanCache + c.yayCache + c.trash : 0

    // [klucz zadania, ikona, tytuł, opis, rozmiar, liczba, czy wymaga hasła, czy jest co sprzątać]
    readonly property var rows: !c ? [] : [
        ["orphans", "link_off", "Osierocone pakiety", c.orphans.length ? c.orphans.join(", ") : "Brak – wszystkie pakiety są komuś potrzebne",
            c.orphansSize, c.orphans.length + " pakietów", true, c.orphans.length > 0],
        ["pacman-cache", "inventory_2", "Pamięć podręczna pacmana", "Pobrane pliki pakietów. Po wyczyszczeniu nie cofniesz pakietu do starszej wersji bez ponownego pobrania.",
            c.pacmanCache, "", true, c.pacmanCache > 50e6],
        ["yay-cache", "construction", "Pamięć podręczna yay/paru (AUR)", "Źródła i zbudowane pakiety z AUR. Następna instalacja zbuduje je od nowa.",
            c.yayCache, "", false, c.yayCache > 10e6],
        ["flatpak-unused", "package_2", "Nieużywane runtime'y Flatpak", c.flatpakUnused.length ? c.flatpakUnused.join(", ") : "Brak nieużywanych",
            -1, c.flatpakUnused.length + " elementów", false, c.flatpakUnused.length > 0],
        ["trash", "delete", "Kosz", "Trwale usuwa wszystko z kosza", c.trash, "", false, c.trash > 4096],
        ["store-cache", "storefront", "Pamięć podręczna KStore", "Katalog aplikacji i pobrane instalatory – katalog pobierze się ponownie przy starcie", c.storeCache, "", false, c.storeCache > 1e6]]

    Column {
        id: col
        x: 24
        width: cv.width - 48
        spacing: 16

        Rectangle {
            width: parent.width
            height: 150
            radius: Store.r(30)
            gradient: Gradient {
                orientation: Gradient.Horizontal
                GradientStop { position: 0; color: Store.colPrimaryContainer }
                GradientStop { position: 1; color: Store.colTertiaryContainer }
            }
            MIcon {
                anchors { right: parent.right; rightMargin: 34; verticalCenter: parent.verticalCenter }
                text: "mop"; fill: 1; size: 110
                color: Qt.alpha(Store.colOnPrimaryContainer, 0.18)
                rotation: -15
            }
            Column {
                anchors { left: parent.left; leftMargin: 32; verticalCenter: parent.verticalCenter }
                spacing: 4
                SText { text: "Porządki"; font.pixelSize: 32; font.weight: Font.Bold; color: Store.colOnPrimaryContainer }
                SText {
                    text: Store.cleanupLoading && !cv.c ? "Liczę, ile można zwolnić…" : "Do zwolnienia: " + Store.fmtBytes(cv.total)
                    font.pixelSize: 16; color: Store.colOnPrimaryContainer; opacity: 0.85
                }
            }
            Btn {
                anchors { right: parent.right; rightMargin: 24; bottom: parent.bottom; bottomMargin: 18 }
                kind: "tonal"; icon: "refresh"; text: "Przelicz"; busy: Store.cleanupLoading
                onClicked: Store.loadCleanup()
            }
        }

        Repeater {
            model: cv.rows
            Rectangle {
                id: row
                required property var modelData
                required property int index
                width: col.width
                height: Math.max(84, txt.implicitHeight + 32)
                radius: Store.r(22)
                color: Store.colLayer2
                opacity: 0
                Component.onCompleted: appear.start()
                SequentialAnimation { id: appear; PauseAnimation { duration: Store.dur(row.index * 50) }
                    NumberAnimation { target: row; property: "opacity"; to: 1; duration: Store.dur(250) } }
                Rectangle {
                    id: ic
                    anchors { left: parent.left; leftMargin: 18; verticalCenter: parent.verticalCenter }
                    width: 48; height: 48; radius: Store.r(16)
                    color: row.modelData[7] ? Store.colSecondaryContainer : Store.colLayer3
                    MIcon { anchors.centerIn: parent; text: row.modelData[1]; fill: 1; color: row.modelData[7] ? Store.colOnSecondaryContainer : Store.colSubtext }
                }
                Column {
                    id: txt
                    anchors { left: ic.right; leftMargin: 16; right: side.left; rightMargin: 16; verticalCenter: parent.verticalCenter }
                    spacing: 3
                    Row {
                        spacing: 8
                        SText { text: row.modelData[2]; font.pixelSize: 16; font.weight: Font.DemiBold }
                        MIcon { visible: row.modelData[6]; text: "admin_panel_settings"; size: 16; color: Store.colSubtext; anchors.verticalCenter: parent.verticalCenter }
                    }
                    SText { width: parent.width; text: row.modelData[3]; color: Store.colSubtext; font.pixelSize: 13; wrapMode: Text.WordWrap; maximumLineCount: 3; elide: Text.ElideRight }
                }
                Row {
                    id: side
                    anchors { right: parent.right; rightMargin: 18; verticalCenter: parent.verticalCenter }
                    spacing: 14
                    Column {
                        anchors.verticalCenter: parent.verticalCenter
                        SText { anchors.right: parent.right; visible: row.modelData[4] >= 0; text: Store.fmtBytes(row.modelData[4]); font.pixelSize: 17; font.weight: Font.Bold; color: row.modelData[7] ? Store.colPrimary : Store.colSubtext }
                        SText { anchors.right: parent.right; visible: text !== ""; text: row.modelData[5]; font.pixelSize: 12; color: Store.colSubtext }
                    }
                    Btn {
                        anchors.verticalCenter: parent.verticalCenter
                        kind: row.modelData[7] ? "filled" : "tonal"
                        enabledState: row.modelData[7]
                        icon: "mop"; text: "Wyczyść"
                        busy: Store.taskFor({ source: "system", id: row.modelData[0] }) !== null
                        onClicked: Store.runCleanup(row.modelData[0], row.modelData[2])
                    }
                }
            }
        }
        SText {
            width: parent.width
            text: "Pozycje z tarczą wymagają hasła administratora (okno hasła KStore). Osierocone pakiety to zależności, których nie używa już żaden zainstalowany program."
            color: Store.colSubtext; font.pixelSize: 12; wrapMode: Text.WordWrap
        }
    }
}
