// Strona główna KStore 7.3: baner aktualizacji, Co nowego, karuzela, żywy pasek stanu i półki.
import QtQuick
import QtQuick.Controls

Flickable {
    id: hv
    contentHeight: col.implicitHeight + 110
    clip: true
    boundsBehavior: Flickable.StopAtBounds
    ScrollBar.vertical: ScrollBar {}

    property var shelves: []
    function rebuild() {
        if (Store.apps.length === 0) return;
        shelves = [
            { key: "popular", title: "Popularne", icon: "local_fire_department", cat: "", src: "" },
            { key: "arch", title: "Popularne w " + Store.nativeLabel, icon: "inventory_2", cat: "", src: "arch" },
            { key: "games", title: "Gry", icon: "sports_esports", cat: "games", src: "" },
            { key: "graphics", title: "Grafika i zdjęcia", icon: "brush", cat: "graphics", src: "" },
            { key: "multimedia", title: "Muzyka i wideo", icon: "movie", cat: "multimedia", src: "" },
            { key: "internet", title: "Internet i komunikacja", icon: "language", cat: "internet", src: "" },
            { key: "development", title: "Programowanie", icon: "code", cat: "development", src: "" },
            { key: "office", title: "Biuro", icon: "description", cat: "office", src: "" },
            { key: "utility", title: "Narzędzia", icon: "build", cat: "utility", src: "" },
            { key: "aur", title: "Popularne w AUR", icon: "construction", cat: "", src: "aur" },
            { key: "github", title: "Projekty z GitHuba", icon: "code_blocks", cat: "", src: "github" },
            { key: "appimage", title: "Pliki AppImage", icon: "rocket_launch", cat: "", src: "appimage" }
        ].filter(sh => Store.homeShelves[sh.key] !== false && (sh.key !== "aur" || Store.supportsAUR))
         .map(sh => Object.assign(sh, { items: Store.shelf(sh.cat, 18, sh.src) }));
    }
    Connections {
        target: Store
        function onAppsChanged() { hv.rebuild(); }
        function onSourcesChanged() { hv.rebuild(); }
        function onHomeShelvesChanged() { hv.rebuild(); }
    }
    Component.onCompleted: rebuild()

    function fmt(n) { return (n ?? 0).toLocaleString(Qt.locale("pl_PL"), "f", 0); }

    Column {
        id: col
        x: 24
        width: hv.width - 48
        spacing: 20

        // Baner nowej wersji / restartu
        Rectangle {
            visible: Store.selfUpdatedNeedsRestart || (Store.selfUpdate?.hasUpdate ?? false)
            width: parent.width
            height: 68
            radius: Store.r(16)
            color: Store.colPrimaryContainer
            border.width: 1
            border.color: Qt.alpha(Store.colPrimary, 0.45)
            Row {
                anchors { left: parent.left; leftMargin: 18; verticalCenter: parent.verticalCenter }
                spacing: 12
                MIcon { text: Store.selfUpdatedNeedsRestart ? "restart_alt" : "system_update"; fill: 1; size: 24; color: Store.colPrimary; anchors.verticalCenter: parent.verticalCenter }
                Column {
                    anchors.verticalCenter: parent.verticalCenter
                    spacing: 1
                    SText {
                        text: Store.selfUpdatedNeedsRestart ? "KStore został zaktualizowany" : ("Dostępny KStore " + (Store.selfUpdate?.latest || ""))
                        font.pixelSize: Store.sp(14); font.weight: Font.Bold; color: Store.colOnPrimaryContainer
                    }
                    SText {
                        text: Store.selfUpdatedNeedsRestart ? "Uruchom ponownie, aby załadować nową wersję." : ("Obecna wersja: " + Store.version + " · weryfikacja SHA-256")
                        font.pixelSize: Store.sp(12); color: Store.colOnPrimaryContainer; opacity: 0.85
                    }
                }
            }
            Btn {
                anchors { right: parent.right; rightMargin: 16; verticalCenter: parent.verticalCenter }
                kind: "filled"
                icon: Store.selfUpdatedNeedsRestart ? "restart_alt" : "download"
                text: Store.selfUpdatedNeedsRestart ? "Uruchom ponownie" : "Zaktualizuj teraz"
                onClicked: Store.selfUpdatedNeedsRestart ? Store.restartApp() : Store.installSelfUpdate()
            }
        }

        // Jednorazowy komunikat „Co nowego w 7.3”
        Rectangle {
            visible: Store.settingsLoaded && Store.whatsNewSeen !== Store.version && !(Store.selfUpdate?.hasUpdate ?? false)
            width: parent.width
            height: 64
            radius: Store.r(14)
            color: Store.colCardBg
            border.width: 1
            border.color: Store.colCardBorder
            Row {
                anchors { left: parent.left; leftMargin: 16; right: wnClose.left; rightMargin: 12; verticalCenter: parent.verticalCenter }
                spacing: 12
                MIcon { text: "bolt"; fill: 1; size: 22; color: Store.colPrimary; anchors.verticalCenter: parent.verticalCenter }
                Column {
                    anchors.verticalCenter: parent.verticalCenter
                    spacing: 1
                    SText { text: "KStore " + Store.version + ": pełny backend w Go, nowy front i działanie w tle"; font.pixelSize: Store.sp(14); font.weight: Font.Bold }
                    SText { text: "Brak zależności Python, szybsze odświeżanie, 8 zakładek Ustawień, diagnostyka i animowana ikona w tle."; font.pixelSize: Store.sp(12); color: Store.colSubtext; elide: Text.ElideRight }
                }
            }
            Btn {
                id: wnClose
                anchors { right: parent.right; rightMargin: 12; verticalCenter: parent.verticalCenter }
                kind: "text"; text: "OK"; icon: "check"; pad: 10
                onClicked: Store.set("whatsNewSeen", Store.version)
            }
        }

        // Stan błędu katalogu
        Rectangle {
            visible: Store.catalogErrorText !== "" && Store.apps.length === 0
            width: parent.width
            height: 70
            radius: Store.r(14)
            color: Qt.alpha(Store.colErrorContainer, 0.7)
            Row {
                anchors { left: parent.left; leftMargin: 18; right: errRetry.left; rightMargin: 12; verticalCenter: parent.verticalCenter }
                spacing: 12
                MIcon { text: "error"; size: 22; color: Store.colOnErrorContainer; anchors.verticalCenter: parent.verticalCenter }
                Column {
                    anchors.verticalCenter: parent.verticalCenter
                    SText { text: "Nie udało się wczytać katalogu"; font.pixelSize: Store.sp(14); font.weight: Font.Bold; color: Store.colOnErrorContainer }
                    SText { text: Store.catalogErrorText; font.pixelSize: Store.sp(12); color: Store.colOnErrorContainer; opacity: 0.9; elide: Text.ElideRight }
                }
            }
            Btn {
                id: errRetry
                anchors { right: parent.right; rightMargin: 14; verticalCenter: parent.verticalCenter }
                kind: "tonal"; icon: "refresh"; text: "Ponów"
                onClicked: Store.loadCatalog(true)
            }
        }

        HeroCarousel {
            width: parent.width
            visible: Store.showHero && Store.featuredItems.length > 0
            height: visible ? (Store.heroStyle === "compact" ? 210 : 300) : 0
        }

        // Pasek podsumowania realnych danych + szybkie odświeżanie
        Rectangle {
            width: parent.width
            height: 66
            radius: Store.r(14)
            color: Store.colCardBg
            border.width: Store.glassBorders ? 1 : 0
            border.color: Store.colCardBorder
            Row {
                id: summaryRow
                anchors { left: parent.left; leftMargin: 8; right: refreshStrip.left; rightMargin: 8; verticalCenter: parent.verticalCenter }
                spacing: 4
                Repeater {
                    model: [
                        ["apps", "Katalog", hv.fmt(Store.apps.length), () => Store.go("catalog", "")],
                        ["download_done", "Zainstalowane", hv.fmt(Store.installed.length), () => Store.go("installed")],
                        ["system_update_alt", "Aktualizacje", hv.fmt(Store.updateCount), () => Store.go("updates")],
                        ["inventory_2", "Zestawy", hv.fmt(Store.collections.length), () => Store.go("collections")]
                    ]
                    Rectangle {
                        id: sc
                        required property var modelData
                        width: (summaryRow.width - 12) / 4
                        height: 50
                        radius: Store.r(10)
                        color: sma.containsMouse ? Store.colLayer3 : "transparent"
                        Row {
                            anchors { left: parent.left; leftMargin: 12; verticalCenter: parent.verticalCenter }
                            spacing: 10
                            MIcon {
                                text: sc.modelData[0]; size: 20
                                fill: sc.modelData[0] === "system_update_alt" && Store.updateCount > 0 ? 1 : 0
                                color: sc.modelData[0] === "system_update_alt" && Store.updateCount > 0 ? Store.colError : Store.colPrimary
                                anchors.verticalCenter: parent.verticalCenter
                            }
                            Column {
                                anchors.verticalCenter: parent.verticalCenter
                                SText { text: sc.modelData[2]; font.pixelSize: Store.sp(16); font.weight: Font.Bold }
                                SText { text: sc.modelData[1]; font.pixelSize: Store.sp(11); color: Store.colSubtext }
                            }
                        }
                        MouseArea { id: sma; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: sc.modelData[3]() }
                    }
                }
            }
            Row {
                id: refreshStrip
                anchors { right: parent.right; rightMargin: 12; verticalCenter: parent.verticalCenter }
                spacing: 8
                SText {
                    visible: Store.lastUpdated.catalog !== undefined
                    text: Store.fmtTime(Store.lastUpdated.catalog)
                    font.pixelSize: Store.sp(11); color: Store.colSubtext
                    anchors.verticalCenter: parent.verticalCenter
                }
                Btn {
                    kind: "tonal"; icon: "refresh"; text: "Odśwież"
                    busy: Store.globalRefreshing
                    onClicked: Store.refreshAll(true)
                }
            }
        }

        // Skrót do zestawów startowych
        Rectangle {
            width: parent.width
            height: 70
            radius: Store.r(16)
            color: Store.colSecondaryContainer
            border.width: Store.glassBorders ? 1 : 0
            border.color: Store.colCardBorder
            Row {
                anchors { left: parent.left; leftMargin: 20; verticalCenter: parent.verticalCenter }
                spacing: 14
                MIcon { text: "inventory_2"; fill: 1; size: 26; color: Store.colOnSecondaryContainer; anchors.verticalCenter: parent.verticalCenter }
                Column {
                    anchors.verticalCenter: parent.verticalCenter
                    spacing: 1
                    SText { text: "Zestawy startowe"; font.pixelSize: Store.sp(16); font.weight: Font.Bold; color: Store.colOnSecondaryContainer }
                    SText { text: "BeamMP · Mody (r2modman, Nexus, MO2) · Emulatory · Sprzęt/RGB · Antigravity · Launchery MC"; font.pixelSize: Store.sp(12); color: Store.colOnSecondaryContainer; opacity: 0.85 }
                }
            }
            Btn {
                anchors { right: parent.right; rightMargin: 18; verticalCenter: parent.verticalCenter }
                kind: "filled"; icon: "inventory_2"; text: "Otwórz zestawy"
                onClicked: Store.go("collections")
            }
        }

        Shelf {
            visible: Store.favoriteItems.length > 0
            width: col.width
            title: "Ulubione"
            icon: "favorite"
            category: ""
            source: ""
            items: Store.favoriteItems.slice(0, 18)
        }

        Repeater {
            model: hv.shelves
            Shelf {
                required property var modelData
                width: col.width
                title: modelData.title
                icon: modelData.icon
                category: modelData.cat
                source: modelData.src
                items: modelData.items
            }
        }

        Column {
            visible: Store.catalogLoading && Store.apps.length === 0
            anchors.horizontalCenter: parent.horizontalCenter
            spacing: 10
            Spinner { anchors.horizontalCenter: parent.horizontalCenter; size: 36 }
            SText { text: Store.catalogStep; color: Store.colSubtext }
        }
    }
}
