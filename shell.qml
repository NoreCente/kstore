// KStore – sklep z aplikacjami dla Arch / CachyOS + Quickshell
// Źródła: Arch, AUR, Flathub, AppImageHub, GitHub, zestawy startowe, pliki .deb/.rpm/.exe; gry (Epic, Steam)
// Układ: górny pasek (zakładki, wyszukiwarka, pobieranie, ustawienia) + zwijany pasek boczny + strony.
// Uruchamianie: kstore   (albo: /usr/share/kstore/kstore.sh)
import QtQuick
import QtQuick.Controls
import Quickshell
import Quickshell.Io

ShellRoot {
    id: root

    IpcHandler {
        target: "kstore"
        function search(q: string): void { Store.go("catalog", ""); Store.query = q; Store.runSearch(); }
        function catalog(src: string): void { Store.go("catalog", src === "all" ? "" : src); }
        function filter(q: string): void { Store.query = q; }
        function category(c: string): void { Store.setCategory(c); }
        function page(p: string): void { Store.go(p); }
        function details(source: string, id: string): void { Store.openDetails(Store.catalogItem(source, id) ?? { source: source, id: id, name: id, installed: false }); }
        function downloads(): void { Store.downloadsOpen = !Store.downloadsOpen; }
        function stats(): string {
            const multi = Store.apps.filter(g => g.variants.length > 1);
            return JSON.stringify({ catalog: Store.catalog.length, apps: Store.apps.length, merged: multi.length,
                sample: multi.slice(0, 6).map(g => g.name + " [" + g.variants.map(v => v.source).join(",") + "]"),
                suggestFire: Store.suggest("fire", 4).map(g => g.name), shelfGames: Store.shelf("games", 5, "").map(g => g.name) });
        }
        function file(path: string): void { Store.installFile(path); }
        function github(repo: string): void { Store.go("files"); Store.ghLookup(repo); }
        function install(source: string, id: string): string {
            const it = Store.catalogItem(source, id) ?? { source: source, id: id, name: id, installed: false, auto: true };
            Store.enqueue("install", it);
            return it.name;
        }
    }

    Connections {
        target: Quickshell
        function onLastWindowClosed() { Qt.quit(); }
    }

    FloatingWindow {
        id: win
        title: "KStore"
        implicitWidth: 1320
        implicitHeight: 840
        minimumSize: Qt.size(820, 580)
        color: "transparent"
        visible: true

        Rectangle {
            id: panel
            anchors.fill: parent
            color: Store.colBackground

            // Subtelna ambientowa poświata w tle okna (7.1)
            Rectangle {
                visible: Store.windowGradient && !Store.showSplash
                anchors { left: parent.left; top: parent.top; leftMargin: -120; topMargin: -140 }
                width: 520; height: 520; radius: 260
                color: Qt.alpha(Store.colPrimary, Store.dark ? 0.1 : 0.08)
            }
            Rectangle {
                visible: Store.windowGradient && !Store.showSplash
                anchors { right: parent.right; bottom: parent.bottom; rightMargin: -120; bottomMargin: -160 }
                width: 480; height: 480; radius: 240
                color: Qt.alpha(Store.colTertiaryContainer, Store.dark ? 0.18 : 0.14)
            }

            // otwieranie jak menu end4-pC: zanikanie + skalowanie 0.85 → 1 od górnej krawędzi
            property bool shown: false
            transformOrigin: Item.Top
            opacity: shown ? 1 : 0
            scale: shown ? 1 : 0.85
            Component.onCompleted: shown = true
            Behavior on opacity { NumberAnimation { duration: Store.dur(300); easing.type: Easing.OutCubic } }
            Behavior on scale { NumberAnimation { duration: Store.dur(400); easing.type: Easing.BezierSpline; easing.bezierCurve: Store.curveSpatial } }

            focus: true
            Keys.onPressed: event => {
                const ctrl = event.modifiers & Qt.ControlModifier;
                if (ctrl && (event.key === Qt.Key_F || event.key === Qt.Key_K)) { topBar.searchField.forceActiveFocus(); topBar.searchField.selectAll(); }
                else if (ctrl && event.key === Qt.Key_B) Store.set("sidebarCollapsed", !Store.sidebarCollapsed);
                else if (ctrl && event.key === Qt.Key_D) Store.downloadsOpen = !Store.downloadsOpen;
                else if (ctrl && event.key === Qt.Key_R) { Store.refreshStatus(); Store.checkUpdates(); Store.loadCollections(); }
                else if (ctrl && event.key === Qt.Key_Comma) Store.go("settings");
                else if (ctrl && event.key === Qt.Key_1) Store.go("home");
                else if (ctrl && event.key === Qt.Key_2) Store.go("catalog", "");
                else if (ctrl && event.key === Qt.Key_3) Store.go("collections");
                else if (ctrl && event.key === Qt.Key_4) Store.go("games");
                else if (ctrl && event.key === Qt.Key_5) Store.go("installed");
                else if (ctrl && event.key === Qt.Key_6) Store.go("updates");
                else if (ctrl && event.key === Qt.Key_7) Store.go("settings");
                else if (ctrl && event.key === Qt.Key_Q) Qt.quit();
                else if (event.key === Qt.Key_Escape) {
                    if (Store.menuItem) Store.closeMenu();
                    else if (Store.lightbox) Store.lightbox = null;
                    else if (Store.downloadsOpen) Store.downloadsOpen = false;
                    else if (Store.details) Store.details = null;
                    else if (Store.query !== "") Store.query = "";
                } else return;
                event.accepted = true;
            }

            TopBar {
                id: topBar
                z: 10
                anchors { left: parent.left; right: parent.right; top: parent.top }
                opacity: Store.showSplash ? 0 : 1
                Behavior on opacity { NumberAnimation { duration: Store.dur(400) } }
            }

            SideBar {
                id: side
                anchors { left: parent.left; top: topBar.bottom; bottom: parent.bottom; leftMargin: 10; bottomMargin: 10 }
                transform: Translate { x: Store.showSplash ? -side.width - 20 : 0; Behavior on x { NumberAnimation { duration: Store.dur(650); easing.type: Easing.BezierSpline; easing.bezierCurve: Store.curveDecel } } }
            }

            // ------------------------------------------------ obszar główny
            Rectangle {
                id: main
                anchors { left: side.right; right: parent.right; top: topBar.bottom; bottom: statusBar.visible ? statusBar.top : parent.bottom; margins: 10; bottomMargin: statusBar.visible ? 6 : 10 }
                radius: Store.r(26)
                color: Store.colPanelBg
                border.width: Store.glassBorders ? 1 : 0
                border.color: Store.colPanelBorder
                clip: true
                opacity: Store.showSplash ? 0 : 1
                scale: Store.showSplash ? 0.96 : 1
                Behavior on opacity { NumberAnimation { duration: Store.dur(450) } }
                Behavior on scale { NumberAnimation { duration: Store.dur(650); easing.type: Easing.BezierSpline; easing.bezierCurve: Store.curveSpatial } }

                // filtry źródeł (wyszukiwanie, biblioteka, aktualizacje)
                Row {
                    id: chips
                    readonly property bool shown: Store.page === "search" || Store.page === "installed" || Store.page === "updates"
                    visible: shown
                    height: shown ? 32 : 0
                    anchors { top: parent.top; topMargin: shown ? 16 : 0; horizontalCenter: parent.horizontalCenter }
                    spacing: 8
                    Repeater {
                        model: Store.sourceOrder
                        Chip {
                            required property string modelData
                            text: Store.sourceInfo[modelData].label
                            icon: Store.sourceInfo[modelData].icon
                            checked: Store.sources[modelData] ?? true
                            onClicked: Store.toggleSource(modelData)
                        }
                    }
                }

                Item {
                    id: content
                    anchors { left: parent.left; right: parent.right; bottom: parent.bottom; top: chips.bottom; topMargin: 16 }

                    // strony z przejściem (zanikanie + przesunięcie)
                    // przejście „shared axis”: nowa strona wjeżdża z kierunku zakładki, stara odjeżdża
                    component Page: Item {
                        id: pg
                        property bool current: false
                        property bool zoom: false        // szczegóły: powiększenie zamiast przesunięcia
                        anchors.fill: parent
                        visible: opacity > 0.01
                        opacity: 0
                        property real offX: 0
                        transformOrigin: Item.Top
                        transform: Translate { x: pg.offX }
                        Component.onCompleted: if (current) { opacity = 1; }
                        onCurrentChanged: {
                            anim.stop();
                            if (current) {
                                offX = zoom ? 0 : Store.pageDir * 70;
                                scale = zoom ? 0.94 : 1;
                                inX.to = 0; inO.to = 1; inS.to = 1;
                            } else {
                                inX.to = zoom ? 0 : -Store.pageDir * 70; inO.to = 0; inS.to = zoom ? 0.97 : 1;
                            }
                            anim.start();
                        }
                        ParallelAnimation {
                            id: anim
                            NumberAnimation { id: inX; target: pg; property: "offX"; duration: Store.dur(480); easing.type: Easing.BezierSpline; easing.bezierCurve: [0.05, 0.7, 0.1, 1, 1, 1] }
                            NumberAnimation { id: inO; target: pg; property: "opacity"; duration: Store.dur(pg.current ? 320 : 180) }
                            NumberAnimation { id: inS; target: pg; property: "scale"; duration: Store.dur(450); easing.type: Easing.BezierSpline; easing.bezierCurve: Store.curveSpatial }
                        }
                    }

                    Page {
                        current: Store.page === "home" && !Store.details
                        HomeView { anchors.fill: parent }
                    }
                    Page {
                        current: Store.page === "catalog" && !Store.details
                        CatalogView { anchors.fill: parent }
                    }
                    Page {
                        current: Store.page === "collections" && !Store.details
                        CollectionsView { anchors.fill: parent }
                    }
                    Page {
                        current: Store.page === "favorites" && !Store.details
                        Flickable {
                            anchors.fill: parent
                            contentHeight: favCol.implicitHeight + 100
                            clip: true
                            boundsBehavior: Flickable.StopAtBounds
                            ScrollBar.vertical: ScrollBar {}
                            Column {
                                id: favCol
                                x: 24
                                width: parent.width - 48
                                spacing: 14
                                AppSection {
                                    title: "Ulubione aplikacje"
                                    icon: "favorite"
                                    items: Store.favoriteItems
                                    emptyText: "Brak ulubionych – kliknij serduszko w szczegółach aplikacji lub w menu karty."
                                    collapsedRows: 200
                                }
                            }
                        }
                    }
                    Page {
                        current: Store.page === "games" && !Store.details
                        GamesView { anchors.fill: parent }
                    }

                    // ---------------- Wyniki wyszukiwania (wszystkie źródła scalone w jedną siatkę)
                    Page {
                        current: Store.page === "search" && !Store.details
                        Flickable {
                            id: searchFlick
                            Connections {
                                target: Store
                                function onSearchSerialChanged() { searchFlick.contentY = 0; }
                            }
                            anchors.fill: parent
                            contentHeight: searchCol.implicitHeight + 100
                            clip: true
                            boundsBehavior: Flickable.StopAtBounds
                            ScrollBar.vertical: ScrollBar {}
                            Column {
                                id: searchCol
                                x: 24
                                width: parent.width - 48
                                spacing: 14
                                AppSection {
                                    title: "Wyniki dla „" + Store.query.trim() + "”"
                                    icon: "travel_explore"
                                    items: Store.searchMerged
                                    loading: Store.anySearching
                                    emptyText: Store.anySearching ? "" : "Nic nie znaleziono – spróbuj innej nazwy"
                                    collapsedRows: 200
                                }
                                // błędy poszczególnych źródeł (np. limit zapytań GitHub)
                                Repeater {
                                    model: Store.sourceOrder.filter(k => (Store.searchErrors[k] ?? "") !== "")
                                    SText {
                                        required property string modelData
                                        width: searchCol.width
                                        text: "⚠ " + Store.sourceInfo[modelData].label + ": " + Store.searchErrors[modelData]
                                        color: Store.colError; font.pixelSize: 13; wrapMode: Text.WordWrap
                                    }
                                }
                            }
                        }
                    }

                    // ---------------- Zainstalowane
                    Page {
                        current: Store.page === "installed" && !Store.details
                        Flickable {
                            anchors.fill: parent
                            contentHeight: instCol.implicitHeight + 100
                            clip: true
                            boundsBehavior: Flickable.StopAtBounds
                            ScrollBar.vertical: ScrollBar {}
                            Column {
                                id: instCol
                                x: 24
                                width: parent.width - 48
                                spacing: 26
                                readonly property string q: Store.query.trim().toLowerCase()
                                function filt(list) {
                                    return q === "" ? list : list.filter(x => x.name.toLowerCase().includes(q) || x.id.toLowerCase().includes(q) || (x.summary ?? "").toLowerCase().includes(q));
                                }
                                AppSection {
                                    visible: Store.sources.appimage && items.length > 0
                                    title: "Pliki AppImage do dodania"; icon: "draft"; source: "appimage"
                                    items: instCol.filt(Store.localAppImages)
                                    collapsedRows: 1
                                }
                                AppSection {
                                    visible: items.length > 0
                                    title: "Pakiety .deb w Pobranych"; icon: "deployed_code_update"; source: "deb"
                                    items: instCol.filt(Store.localDebs)
                                    collapsedRows: 1
                                }
                                Repeater {
                                    model: ["flatpak", "appimage", "github", "wine", "portable", "aur", "arch"]
                                    AppSection {
                                        required property string modelData
                                        visible: Store.sources[modelData] ?? true
                                        title: modelData === "arch" ? "Arch Linux (zainstalowane jawnie)" : Store.sourceInfo[modelData].label
                                        icon: Store.sourceInfo[modelData].icon
                                        source: modelData
                                        items: instCol.filt(Store.installed.filter(x => x.source === modelData))
                                        loading: Store.installedLoading
                                        emptyText: "Nic tu nie ma"
                                        collapsedRows: modelData === "arch" ? 3 : 4
                                    }
                                }
                            }
                        }
                        Btn {
                            anchors { right: parent.right; top: parent.top; rightMargin: 24 }
                            kind: "tonal"; icon: "refresh"; text: "Odśwież"
                            onClicked: Store.loadInstalled()
                        }
                    }

                    // ---------------- Aktualizacje
                    Page {
                        current: Store.page === "updates" && !Store.details
                        Flickable {
                            anchors.fill: parent
                            contentHeight: updCol.implicitHeight + 100
                            clip: true
                            boundsBehavior: Flickable.StopAtBounds
                            ScrollBar.vertical: ScrollBar {}
                            Column {
                                id: updCol
                                x: 24
                                width: parent.width - 48
                                spacing: 26
                                readonly property string q: Store.query.trim().toLowerCase()
                                Item {
                                    width: parent.width
                                    height: 48
                                    SText {
                                        anchors.verticalCenter: parent.verticalCenter
                                        text: Store.anyUpdatesLoading ? "Sprawdzam aktualizacje…"
                                            : Store.updateCount === 0 ? "Wszystko aktualne" : "Dostępne aktualizacje: " + Store.updateCount
                                        font.pixelSize: 22
                                        font.weight: Font.DemiBold
                                    }
                                    Row {
                                        anchors { right: parent.right; verticalCenter: parent.verticalCenter }
                                        spacing: 8
                                        Btn {
                                            kind: "tonal"; icon: "refresh"; text: "Sprawdź ponownie"
                                            enabledState: !Store.anyUpdatesLoading
                                            onClicked: Store.checkUpdates()
                                        }
                                        Btn {
                                            visible: Store.updateCount > 0
                                            icon: "system_update_alt"; text: "Aktualizuj wszystko (" + Store.updateCount + ")"
                                            implicitHeight: 40
                                            onClicked: Store.updateEverything(true)
                                        }
                                    }
                                }
                                Repeater {
                                    model: Store.sourceOrder
                                    AppSection {
                                        id: us
                                        required property string modelData
                                        visible: Store.sources[modelData] && (items.length > 0 || loading || error !== "")
                                        title: Store.sourceInfo[modelData].label
                                        icon: Store.sourceInfo[modelData].icon
                                        source: modelData
                                        updateMode: true
                                        items: (Store.updates[modelData] ?? []).filter(x => updCol.q === "" || x.name.toLowerCase().includes(updCol.q))
                                        loading: Store.updatesLoading[modelData] ?? false
                                        error: Store.updateErrors[modelData] ?? ""
                                        collapsedRows: 4
                                        headerExtra: Btn {
                                            visible: us.items.length > 0
                                            icon: "upgrade"
                                            text: us.modelData === "arch" || us.modelData === "aur" ? "Aktualizuj system" : "Aktualizuj wszystko"
                                            busy: us.modelData === "flatpak" ? Store.taskFor({ source: "flatpak", id: "*" }) !== null
                                                : (us.modelData === "arch" || us.modelData === "aur") ? Store.taskFor({ source: "system", id: "update" }) !== null : false
                                            onClicked: Store.updateAll(us.modelData)
                                        }
                                    }
                                }
                                SText {
                                    visible: (Store.updates.arch ?? []).length > 0
                                    width: parent.width
                                    text: "Pakiety z repozytoriów Arch aktualizuje się tylko całym systemem naraz (pacman -Syu) – częściowe aktualizacje psują Archa. Aktualizacja działa w tle; może pojawić się okno z hasłem administratora."
                                    color: Store.colSubtext
                                    font.pixelSize: 13
                                    wrapMode: Text.WordWrap
                                }
                            }
                        }
                    }

                    Page {
                        current: Store.page === "files" && !Store.details
                        FilesView { anchors.fill: parent }
                    }
                    Page {
                        current: Store.page === "cleanup" && !Store.details
                        CleanupView { anchors.fill: parent }
                    }
                    Page {
                        current: Store.page === "settings" && !Store.details
                        SettingsView { anchors.fill: parent }
                    }
                    Page {
                        current: Store.details !== null
                        zoom: true
                        DetailsView { anchors.fill: parent; visible: Store.details !== null }
                    }
                }

                Toasts {
                    anchors { horizontalCenter: parent.horizontalCenter; bottom: parent.bottom; bottomMargin: 20 }
                }
                DownloadsDrawer {}
                Lightbox {}
            }

            // ------------------------------------------------ dolny pasek stanu (7.0)
            Rectangle {
                id: statusBar
                visible: Store.showStatusBar && !Store.showSplash
                anchors { left: side.right; right: parent.right; bottom: parent.bottom; leftMargin: 10; rightMargin: 10; bottomMargin: 8 }
                height: 30
                radius: 15
                color: Store.colPanelBg
                border.width: Store.glassBorders ? 1 : 0
                border.color: Store.colPanelBorder
                Row {
                    anchors { left: parent.left; leftMargin: 14; verticalCenter: parent.verticalCenter }
                    spacing: 12
                    Repeater {
                        model: [
                            ["Arch", true],
                            [Store.status.aurHelper ? Store.status.aurHelper : "AUR", Store.status.yay ?? false],
                            ["Flatpak", Store.status.flatpak ?? false],
                            ["Wine", Store.status.wine ?? false]
                        ]
                        Row {
                            required property var modelData
                            spacing: 5
                            Rectangle {
                                anchors.verticalCenter: parent.verticalCenter
                                width: 7; height: 7; radius: 3.5
                                color: parent.modelData[1] ? Store.colPrimary : Store.colError
                            }
                            SText { text: parent.modelData[0]; font.pixelSize: 11; color: Store.colSubtext; anchors.verticalCenter: parent.verticalCenter }
                        }
                    }
                }
                SText {
                    visible: Store.current !== null
                    anchors.centerIn: parent
                    width: Math.min(implicitWidth, Math.max(100, statusBar.width - 420))
                    elide: Text.ElideRight
                    text: (Store.current?.label ?? "") + (Store.progress >= 0 ? "  ·  " + Math.round(Store.progress * 100) + "%" : "")
                    font.pixelSize: 11; font.weight: Font.DemiBold; color: Store.colPrimary
                    MouseArea { anchors.fill: parent; cursorShape: Qt.PointingHandCursor; onClicked: Store.downloadsOpen = true }
                }
                Row {
                    anchors { right: parent.right; rightMargin: 14; verticalCenter: parent.verticalCenter }
                    spacing: 10
                    SText {
                        text: Store.selfUpdatedNeedsRestart ? "↻ Restart wymagany"
                            : (Store.selfUpdate?.hasUpdate ? "↑ Nowa wersja " + Store.selfUpdate.latest : "KStore " + Store.version)
                        font.pixelSize: 11
                        font.weight: (Store.selfUpdatedNeedsRestart || Store.selfUpdate?.hasUpdate) ? Font.Bold : Font.Normal
                        color: (Store.selfUpdatedNeedsRestart || Store.selfUpdate?.hasUpdate) ? Store.colPrimary : Store.colSubtext
                        MouseArea {
                            anchors.fill: parent; cursorShape: Qt.PointingHandCursor
                            onClicked: Store.selfUpdatedNeedsRestart ? Store.restartApp() : (Store.selfUpdate?.hasUpdate ? Store.installSelfUpdate() : Store.go("settings"))
                        }
                    }
                }
            }

            CardMenu {}

            // przeciągnij i upuść plik na okno → instalacja
            DropArea {
                id: drop
                anchors.fill: parent
                keys: ["text/uri-list"]
                onDropped: d => {
                    for (const u of d.urls) Store.installFile(u.toString());
                    Store.downloadsOpen = true;
                }
            }
            Rectangle {
                anchors.fill: parent
                anchors.margins: 10
                radius: Store.r(30)
                color: Qt.alpha(Store.colPrimaryContainer, 0.88)
                border.width: 3
                border.color: Store.colPrimary
                opacity: drop.containsDrag ? 1 : 0
                visible: opacity > 0
                Behavior on opacity { NumberAnimation { duration: Store.dur(180) } }
                Column {
                    anchors.centerIn: parent
                    spacing: 12
                    scale: drop.containsDrag ? 1 : 0.85
                    Behavior on scale { NumberAnimation { duration: Store.dur(400); easing.type: Easing.BezierSpline; easing.bezierCurve: Store.curveSpatial } }
                    MIcon { anchors.horizontalCenter: parent.horizontalCenter; text: "install_desktop"; fill: 1; size: 80; color: Store.colOnPrimaryContainer }
                    SText { anchors.horizontalCenter: parent.horizontalCenter; text: "Upuść, aby zainstalować"; font.pixelSize: 28; font.weight: Font.Bold; color: Store.colOnPrimaryContainer }
                    SText { anchors.horizontalCenter: parent.horizontalCenter; text: ".exe · .msi · AppImage · .deb · .rpm · .pkg.tar.zst · .flatpak · archiwa"; color: Store.colOnPrimaryContainer; opacity: 0.8 }
                }
            }

            Splash {
                anchors.fill: parent
                active: Store.showSplash
            }
        }
    }
}
