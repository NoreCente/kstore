// Strona główna: karuzela polecanych + półki kategorii (jak w sklepach Play / GNOME Software)
import QtQuick
import QtQuick.Controls

Flickable {
    id: hv
    contentHeight: col.implicitHeight + 120
    clip: true
    boundsBehavior: Flickable.StopAtBounds
    ScrollBar.vertical: ScrollBar {}

    // półki liczone po wczytaniu katalogu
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

    Column {
        id: col
        x: 24
        width: hv.width - 48
        spacing: 26

        HeroCarousel {
            width: parent.width
            visible: Store.showHero && Store.featuredItems.length > 0
            height: visible ? 320 : 0
        }

        // Szybkie wejście do zestawów startowych
        Rectangle {
            width: parent.width
            height: 76
            radius: Store.r(22)
            color: Store.colSecondaryContainer
            Row {
                anchors { left: parent.left; leftMargin: 22; verticalCenter: parent.verticalCenter }
                spacing: 14
                Rectangle {
                    width: 44; height: 44; radius: Store.r(14)
                    color: Store.colPrimary
                    MIcon { anchors.centerIn: parent; text: "inventory_2"; fill: 1; size: 22; color: Store.colOnPrimary }
                }
                Column {
                    anchors.verticalCenter: parent.verticalCenter
                    spacing: 2
                    SText { text: "Zestawy startowe"; font.pixelSize: 16; font.weight: Font.Bold; color: Store.colOnSecondaryContainer }
                    SText { text: "Pakiet Gracza · Programista · Twórca · Hyprland · Codzienny start · AI"; font.pixelSize: 12; color: Store.colOnSecondaryContainer; opacity: 0.85 }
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
