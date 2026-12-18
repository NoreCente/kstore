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
