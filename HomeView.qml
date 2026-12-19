// Strona główna KStore 7.0: baner aktualizacji / Co nowego, karuzela, panel statystyk, zestawy i półki
import QtQuick
import QtQuick.Controls

Flickable {
    id: hv
    contentHeight: col.implicitHeight + 120
    clip: true
    boundsBehavior: Flickable.StopAtBounds
    ScrollBar.vertical: ScrollBar {}

    property var shelves: []
    function rebuild() {
        if (Store.apps.length === 0) return;
        shelves = [
            { key: "popular", title: "Popularne", icon: "local_fire_department", cat: "", src: "" },
            { key: "arch", title: "Popularne w Arch Linux", icon: "inventory_2", cat: "", src: "arch" },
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
        ].filter(sh => Store.homeShelves[sh.key] !== false)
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
        spacing: 22

        // Baner nowej wersji KStore lub restartu po aktualizacji
        Rectangle {
            visible: Store.selfUpdatedNeedsRestart || (Store.selfUpdate?.hasUpdate ?? false)
            width: parent.width
            height: 72
            radius: Store.r(22)
            gradient: Gradient {
                orientation: Gradient.Horizontal
                GradientStop { position: 0.0; color: Store.colPrimaryContainer }
                GradientStop { position: 1.0; color: Store.mix(Store.colPrimary, Store.colPrimaryContainer, 0.35) }
            }
            border.width: 1
            border.color: Qt.alpha(Store.colPrimary, 0.45)
            Row {
                anchors { left: parent.left; leftMargin: 20; verticalCenter: parent.verticalCenter }
                spacing: 14
                Rectangle {
                    width: 42; height: 42; radius: Store.r(14)
                    color: Store.colPrimary
                    MIcon { anchors.centerIn: parent; text: Store.selfUpdatedNeedsRestart ? "restart_alt" : "system_update"; fill: 1; size: 22; color: Store.colOnPrimary }
                }
                Column {
                    anchors.verticalCenter: parent.verticalCenter
                    spacing: 2
                    SText {
                        text: Store.selfUpdatedNeedsRestart ? "KStore został zaktualizowany!" : ("Dostępny KStore " + (Store.selfUpdate?.latest || ""))
                        font.pixelSize: 15; font.weight: Font.Bold; color: Store.colOnPrimaryContainer
                    }
                    SText {
                        text: Store.selfUpdatedNeedsRestart ? "Uruchom ponownie, aby załadować nową wersję." : ("Obecna wersja: " + Store.version + " · weryfikacja SHA-256")
                        font.pixelSize: 12; color: Store.colOnPrimaryContainer; opacity: 0.85
                    }
                }
            }
            Btn {
                anchors { right: parent.right; rightMargin: 18; verticalCenter: parent.verticalCenter }
                kind: "filled"
                icon: Store.selfUpdatedNeedsRestart ? "restart_alt" : "download"
                text: Store.selfUpdatedNeedsRestart ? "Uruchom ponownie" : "Zaktualizuj teraz"
                onClicked: Store.selfUpdatedNeedsRestart ? Store.restartApp() : Store.installSelfUpdate()
            }
        }

        // Baner „Co nowego w 7.0” (jednorazowy, zamykany)
        Rectangle {
            visible: Store.settingsLoaded && Store.whatsNewSeen !== Store.version && !(Store.selfUpdate?.hasUpdate ?? false)
            width: parent.width
            height: 68
            radius: Store.r(20)
            color: Store.colCardBg
            border.width: 1
            border.color: Store.colCardBorder
            Row {
                anchors { left: parent.left; leftMargin: 18; right: wnClose.left; rightMargin: 12; verticalCenter: parent.verticalCenter }
                spacing: 12
                MIcon { text: "auto_awesome"; fill: 1; size: 24; color: Store.colPrimary; anchors.verticalCenter: parent.verticalCenter }
                Column {
                    anchors.verticalCenter: parent.verticalCenter
                    spacing: 1
                    SText { text: "Nowy KStore " + Store.version + " – BeamMP, menedżery modów, emulatory i nowe opcje wizualne"; font.pixelSize: 14; font.weight: Font.Bold }
                    SText { text: "11 zestawów startowych, 3 style zakładek, gradient okna, tint źródeł i filtracja kolekcji."; font.pixelSize: 12; color: Store.colSubtext; elide: Text.ElideRight }
                }
            }
            Btn {
                id: wnClose
                anchors { right: parent.right; rightMargin: 14; verticalCenter: parent.verticalCenter }
                kind: "text"; text: "OK"; icon: "check"; pad: 10
                onClicked: Store.set("whatsNewSeen", Store.version)
            }
        }

        HeroCarousel {
            width: parent.width
            visible: Store.showHero && Store.featuredItems.length > 0
            height: visible ? (Store.heroStyle === "compact" ? 214 : 316) : 0
        }

        // Szybki panel statystyk (4 kafelki)
        Row {
            id: statsRow
            width: parent.width
            spacing: Store.gap
            readonly property var cards: [
                ["apps", "W katalogu", hv.fmt(Store.apps.length), "Wszystkie źródła", () => Store.go("catalog", "")],
                ["download_done", "Zainstalowane", hv.fmt(Store.installed.length), "Otwórz bibliotekę", () => Store.go("installed")],
                ["system_update_alt", "Aktualizacje", hv.fmt(Store.updateCount), Store.updateCount > 0 ? "Gotowe do instalacji" : "System aktualny", () => Store.go("updates")],
                ["inventory_2", "Zestawy startowe", hv.fmt(Store.collections.length), "Instalacja 1 kliknięciem", () => Store.go("collections")]
            ]
            Repeater {
                model: statsRow.cards
                Rectangle {
                    id: stCard
                    required property var modelData
                    width: (statsRow.width - Store.gap * 3) / 4
                    height: 82
                    radius: Store.r(20)
                    color: stMa.containsMouse ? Store.colCardHover : Store.colCardBg
                    border.width: Store.glassBorders ? 1 : 0
                    border.color: stMa.containsMouse ? Qt.alpha(Store.colPrimary, 0.45) : Store.colCardBorder
                    Behavior on color { ColorAnimation { duration: Store.dur(160) } }
                    Row {
                        anchors { left: parent.left; leftMargin: 16; right: parent.right; rightMargin: 12; verticalCenter: parent.verticalCenter }
                        spacing: 12
                        Rectangle {
                            width: 44; height: 44; radius: Store.r(14)
                            color: stCard.modelData[0] === "system_update_alt" && Store.updateCount > 0 ? Store.colPrimary : Store.colSecondaryContainer
                            anchors.verticalCenter: parent.verticalCenter
                            MIcon {
                                anchors.centerIn: parent; text: stCard.modelData[0]; fill: 1; size: 22
                                color: stCard.modelData[0] === "system_update_alt" && Store.updateCount > 0 ? Store.colOnPrimary : Store.colOnSecondaryContainer
                            }
                        }
                        Column {
                            anchors.verticalCenter: parent.verticalCenter
                            spacing: 1
                            SText { text: stCard.modelData[2]; font.pixelSize: 20; font.weight: Font.Bold }
                            SText { text: stCard.modelData[1]; font.pixelSize: 12; color: Store.colSubtext }
                        }
                    }
                    MouseArea { id: stMa; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: stCard.modelData[4]() }
                }
            }
        }

        // Szybkie wejście do zestawów startowych
        Rectangle {
            width: parent.width
            height: 80
            radius: Store.r(22)
            gradient: Gradient {
                orientation: Gradient.Horizontal
                GradientStop { position: 0.0; color: Store.colSecondaryContainer }
                GradientStop { position: 1.0; color: Store.mix(Store.colTertiaryContainer, Store.colSecondaryContainer, 0.45) }
            }
            border.width: Store.glassBorders ? 1 : 0
            border.color: Store.colCardBorder
            Row {
                anchors { left: parent.left; leftMargin: 22; verticalCenter: parent.verticalCenter }
                spacing: 14
                Rectangle {
                    width: 46; height: 46; radius: Store.r(15)
                    color: Store.colPrimary
                    MIcon { anchors.centerIn: parent; text: "inventory_2"; fill: 1; size: 24; color: Store.colOnPrimary }
                }
                Column {
                    anchors.verticalCenter: parent.verticalCenter
                    spacing: 2
                    SText { text: "Zestawy startowe"; font.pixelSize: 17; font.weight: Font.Bold; color: Store.colOnSecondaryContainer }
                    SText { text: "BeamMP · Mody (r2modman, Nexus, MO2) · Emulatory · Sprzęt/RGB · Antigravity · Launchery MC"; font.pixelSize: 12; color: Store.colOnSecondaryContainer; opacity: 0.85 }
                }
            }
            Btn {
                anchors { right: parent.right; rightMargin: 20; verticalCenter: parent.verticalCenter }
                kind: "filled"; icon: "arrow_forward"; text: "Zobacz zestawy"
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
