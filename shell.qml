// KStore 7.4 – wielodystrybucyjny sklep z aplikacjami + Quickshell (100% backend Go).
import QtQuick
import QtQuick.Controls
import Quickshell
import Quickshell.Io

ShellRoot {
    id: root

    IpcHandler {
        target: "kstore"
        function reveal(): void { Store.showWindow(); }
        function hide(): void { Store.hideToBackground(); }
        function toggle(): void { Store.toggleWindow(); }
        function quit(): void { Store.quitApp(); }
        function refresh(): void { Store.refreshAll(true); }
        function search(q: string): void { Store.showWindow(); Store.go("catalog", ""); Store.query = q; Store.runSearch(); }
        function catalog(src: string): void { Store.showWindow(); Store.go("catalog", src === "all" ? "" : src); }
        function filter(q: string): void { Store.query = q; }
        function category(c: string): void { Store.setCategory(c); }
        function page(p: string): void { Store.showWindow(); Store.go(p); }
        function details(source: string, id: string): void { Store.showWindow(); Store.openDetails(Store.catalogItem(source, id) ?? { source: source, id: id, name: id, installed: false }); }
        function downloads(): void { Store.showWindow(); Store.downloadsOpen = !Store.downloadsOpen; }
        function stats(): string {
            return JSON.stringify({ version: Store.version, backend: "go", catalog: Store.catalog.length, apps: Store.apps.length, visible: Store.windowVisible });
        }
        function file(path: string): void { Store.showWindow(); Store.installFile(path); }
        function github(repo: string): void { Store.showWindow(); Store.go("files"); Store.ghLookup(repo); }
        function install(source: string, id: string): string {
            const it = Store.catalogItem(source, id) ?? { source: source, id: id, name: id, installed: false, auto: true };
            Store.enqueue("install", it);
            return it.name;
        }
    }

    Connections {
        target: Quickshell
        function onLastWindowClosed() {
            if (!Store.runInBackground)
                Qt.quit();
        }
    }

    BackgroundOrb {}

    FloatingWindow {
        id: win
        title: "KStore"
        implicitWidth: 1340
        implicitHeight: 850
        minimumSize: Qt.size(840, 580)
        color: "transparent"
        visible: Store.windowVisible

        onClosed: {
            if (Store.runInBackground)
                Store.windowVisible = false;
            else
                Qt.quit();
        }

        Rectangle {
            id: panel
            anchors.fill: parent
            color: Store.colBackground

            // Płynny gradient ambientowy (bez ostrych krawędzi kół)
            Canvas {
                id: ambientWash
                visible: Store.windowGradient && !Store.showSplash
                anchors.fill: parent
                property color c1: Store.colPrimary
                property color c2: Store.colTertiaryContainer
                property bool isDark: Store.dark
                onC1Changed: requestPaint()
                onC2Changed: requestPaint()
                onIsDarkChanged: requestPaint()
                onWidthChanged: requestPaint()
                onHeightChanged: requestPaint()
                onPaint: {
                    const ctx = getContext("2d");
                    ctx.reset();
                    const g1 = ctx.createRadialGradient(0, 0, 10, 0, 0, Math.max(width, height) * 0.55);
                    g1.addColorStop(0, Qt.alpha(c1, isDark ? 0.14 : 0.1));
                    g1.addColorStop(1, Qt.alpha(c1, 0));
                    ctx.fillStyle = g1;
                    ctx.fillRect(0, 0, width, height);
                    const g2 = ctx.createRadialGradient(width, height, 10, width, height, Math.max(width, height) * 0.5);
                    g2.addColorStop(0, Qt.alpha(c2, isDark ? 0.22 : 0.15));
                    g2.addColorStop(1, Qt.alpha(c2, 0));
                    ctx.fillStyle = g2;
                    ctx.fillRect(0, 0, width, height);
                }
            }

            focus: true
            Keys.onPressed: event => {
                const ctrl = event.modifiers & Qt.ControlModifier;
                if (ctrl && (event.key === Qt.Key_F || event.key === Qt.Key_K)) { topBar.searchField.forceActiveFocus(); topBar.searchField.selectAll(); }
                else if (ctrl && event.key === Qt.Key_B) Store.set("sidebarCollapsed", !Store.sidebarCollapsed);
                else if (ctrl && event.key === Qt.Key_D) Store.downloadsOpen = !Store.downloadsOpen;
                else if (ctrl && event.key === Qt.Key_R) Store.refreshAll(true);
                else if (ctrl && event.key === Qt.Key_H) Store.hideToBackground();
                else if (ctrl && event.key === Qt.Key_Comma) Store.go("settings");
                else if (ctrl && event.key === Qt.Key_1) Store.go("home");
                else if (ctrl && event.key === Qt.Key_2) Store.go("catalog", Store.defaultCatalogSource);
                else if (ctrl && event.key === Qt.Key_3) Store.go("collections");
                else if (ctrl && event.key === Qt.Key_4) Store.go("games");
                else if (ctrl && event.key === Qt.Key_5) Store.go("installed");
                else if (ctrl && event.key === Qt.Key_6) Store.go("updates");
                else if (ctrl && event.key === Qt.Key_7) Store.go("settings");
                else if (ctrl && event.key === Qt.Key_Q) Store.quitApp();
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
                Behavior on opacity { NumberAnimation { duration: Store.dur(320) } }
            }

            SideBar {
                id: side
                anchors { left: parent.left; top: topBar.bottom; bottom: parent.bottom; leftMargin: 10; bottomMargin: 10 }
                opacity: Store.showSplash ? 0 : 1
                Behavior on opacity { NumberAnimation { duration: Store.dur(320) } }
            }

            Rectangle {
                id: main
                anchors { left: side.right; right: parent.right; top: topBar.bottom; bottom: statusBar.visible ? statusBar.top : parent.bottom; margins: 10; bottomMargin: statusBar.visible ? 6 : 10 }
                radius: Store.r(20)
                color: Store.colPanelBg
                border.width: Store.glassBorders ? 1 : 0
                border.color: Store.colPanelBorder
                clip: true
                opacity: Store.showSplash ? 0 : 1
                Behavior on opacity { NumberAnimation { duration: Store.dur(320) } }

                Row {
                    id: chips
                    readonly property bool shown: Store.page === "search" || Store.page === "installed" || Store.page === "updates"
                    visible: shown
                    height: shown ? 32 : 0
                    anchors { top: parent.top; topMargin: shown ? 14 : 0; horizontalCenter: parent.horizontalCenter }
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
                    anchors { left: parent.left; right: parent.right; bottom: parent.bottom; top: chips.bottom; topMargin: 14 }

                    component Page: Item {
                        id: pg
                        property bool current: false
                        property bool zoom: false
                        anchors.fill: parent
                        visible: opacity > 0.01
                        opacity: 0
                        property real offX: 0
                        transformOrigin: Item.Top
                        transform: Translate { x: pg.offX }
                        Component.onCompleted: if (current) opacity = 1
                        onCurrentChanged: {
                            anim.stop();
                            if (current) {
                                offX = zoom ? 0 : Store.pageDir * 44;
                                scale = zoom ? 0.96 : 1;
                                inX.to = 0; inO.to = 1; inS.to = 1;
                            } else {
                                inX.to = zoom ? 0 : -Store.pageDir * 44; inO.to = 0; inS.to = zoom ? 0.98 : 1;
                            }
                            anim.start();
                        }
                        ParallelAnimation {
                            id: anim
                            NumberAnimation { id: inX; target: pg; property: "offX"; duration: Store.dur(320); easing.type: Easing.BezierSpline; easing.bezierCurve: Store.curveDecel }
                            NumberAnimation { id: inO; target: pg; property: "opacity"; duration: Store.dur(pg.current ? 240 : 150) }
                            NumberAnimation { id: inS; target: pg; property: "scale"; duration: Store.dur(300); easing.type: Easing.BezierSpline; easing.bezierCurve: Store.curveSpatial }
                        }
                    }

                    Page { current: Store.page === "home" && !Store.details; HomeView { anchors.fill: parent } }
                    Page { current: Store.page === "catalog" && !Store.details; CatalogView { anchors.fill: parent } }
                    Page { current: Store.page === "collections" && !Store.details; CollectionsView { anchors.fill: parent } }
                    Page {
                        current: Store.page === "favorites" && !Store.details
                        Flickable {
                            anchors.fill: parent; contentHeight: favCol.implicitHeight + 100; clip: true
                            boundsBehavior: Flickable.StopAtBounds; ScrollBar.vertical: ScrollBar {}
                            Column {
                                id: favCol; x: 24; width: parent.width - 48; spacing: 14
                                AppSection {
                                    title: "Ulubione aplikacje"; icon: "favorite"; items: Store.favoriteItems
                                    emptyText: "Brak ulubionych – kliknij serduszko w szczegółach aplikacji lub na karcie."
                                    collapsedRows: 200
                                }
                            }
                        }
                    }
                    Page { current: Store.page === "games" && !Store.details; GamesView { anchors.fill: parent } }
                    Page {
                        current: Store.page === "search" && !Store.details
                        Flickable {
                            id: searchFlick
                            Connections { target: Store; function onSearchSerialChanged() { searchFlick.contentY = 0; } }
                            anchors.fill: parent; contentHeight: searchCol.implicitHeight + 100; clip: true
                            boundsBehavior: Flickable.StopAtBounds; ScrollBar.vertical: ScrollBar {}
                            Column {
                                id: searchCol; x: 24; width: parent.width - 48; spacing: 14
                                AppSection {
                                    title: "Wyniki dla „" + Store.query.trim() + "”"; icon: "travel_explore"
                                    items: Store.searchMerged; loading: Store.anySearching
                                    emptyText: Store.anySearching ? "" : "Nic nie znaleziono – spróbuj innej nazwy"
                                    collapsedRows: 200
                                }
                                Repeater {
                                    model: Store.sourceOrder.filter(k => (Store.searchErrors[k] ?? "") !== "")
                                    SText {
                                        required property string modelData
                                        width: searchCol.width
                                        text: Store.sourceInfo[modelData].label + ": " + Store.searchErrors[modelData]
                                        color: Store.colError; font.pixelSize: Store.sp(12); wrapMode: Text.WordWrap
                                    }
                                }
                            }
                        }
                    }
                    Page {
                        current: Store.page === "installed" && !Store.details
                        Flickable {
                            anchors.fill: parent; contentHeight: instCol.implicitHeight + 100; clip: true
                            boundsBehavior: Flickable.StopAtBounds; ScrollBar.vertical: ScrollBar {}
                            Column {
                                id: instCol; x: 24; width: parent.width - 48; spacing: 22
                                readonly property string q: Store.query.trim().toLowerCase()
                                function filt(list) {
                                    return q === "" ? list : list.filter(x => x.name.toLowerCase().includes(q) || x.id.toLowerCase().includes(q) || (x.summary ?? "").toLowerCase().includes(q));
                                }
                                readonly property var depMatches: q === "" ? [] : filt(Store.installedDeps)
                                readonly property int totalMatches: filt(Store.installed).length + filt(Store.localAppImages).length + filt(Store.localDebs).length + depMatches.length

                                Rectangle {
                                    visible: instCol.q !== ""
                                    width: parent.width; height: 52; radius: Store.r(14)
                                    color: Store.colCardBg; border.width: 1; border.color: Store.colCardBorder
                                    MIcon { id: gsIc; text: "travel_explore"; size: 20; color: Store.colPrimary; anchors { left: parent.left; leftMargin: 16; verticalCenter: parent.verticalCenter } }
                                    SText {
                                        anchors { left: gsIc.right; leftMargin: 10; right: gsBtn.left; rightMargin: 12; verticalCenter: parent.verticalCenter }
                                        text: instCol.totalMatches === 0
                                            ? "Nie znaleziono „" + Store.query.trim() + "” w zainstalowanych."
                                            : "Filtruję bibliotekę dla „" + Store.query.trim() + "” (" + instCol.totalMatches + " trafień)."
                                        color: Store.colOnSurfaceVariant; font.pixelSize: Store.sp(13); elide: Text.ElideRight
                                    }
                                    Btn {
                                        id: gsBtn
                                        anchors { right: parent.right; rightMargin: 10; verticalCenter: parent.verticalCenter }
                                        kind: "filled"; icon: "search"; text: "Szukaj w całym sklepie (Enter)"
                                        onClicked: Store.runSearch()
                                    }
                                }
                                SText {
                                    visible: Store.installedError !== ""
                                    width: parent.width; text: Store.installedError; color: Store.colError; font.pixelSize: Store.sp(13)
                                }
                                AppSection {
                                    visible: Store.sources.appimage && items.length > 0
                                    title: "Pliki AppImage do dodania"; icon: "draft"; source: "appimage"
                                    items: instCol.filt(Store.localAppImages); collapsedRows: 1
                                }
                                AppSection {
                                    visible: items.length > 0
                                    title: "Pakiety .deb w Pobranych"; icon: "deployed_code_update"; source: "deb"
                                    items: instCol.filt(Store.localDebs); collapsedRows: 1
                                }
                                Repeater {
                                    model: Store.supportsAUR ? ["flatpak", "appimage", "github", "wine", "portable", "aur", "arch"] : ["flatpak", "appimage", "github", "wine", "portable", "arch"]
                                    AppSection {
                                        required property string modelData
                                        visible: (Store.sources[modelData] ?? true) && (instCol.q === "" || items.length > 0)
                                        title: modelData === "arch" ? (Store.nativeLabel + (Store.isArch ? " (aplikacje i pakiety jawne)" : "")) : Store.sourceInfo[modelData].label
                                        icon: Store.sourceInfo[modelData].icon; source: modelData
                                        items: instCol.filt(Store.installed.filter(x => x.source === modelData))
                                        loading: Store.installedLoading; emptyText: instCol.q === "" ? "Nic tu nie ma" : ""
                                        collapsedRows: modelData === "arch" ? 3 : 4
                                    }
                                }
                                AppSection {
                                    visible: instCol.depMatches.length > 0
                                    title: "Zależności systemowe"; icon: "extension"; source: "arch"
                                    items: instCol.depMatches; collapsedRows: 3
                                }
                            }
                        }
                        Btn {
                            anchors { right: parent.right; top: parent.top; rightMargin: 24 }
                            visible: Store.query.trim() === ""
                            kind: "tonal"; icon: "refresh"; text: "Odśwież"
                            busy: Store.installedLoading
                            onClicked: Store.loadInstalled()
                        }
                    }
                    Page {
                        current: Store.page === "updates" && !Store.details
                        Flickable {
                            anchors.fill: parent; contentHeight: updCol.implicitHeight + 100; clip: true
                            boundsBehavior: Flickable.StopAtBounds; ScrollBar.vertical: ScrollBar {}
                            Column {
                                id: updCol; x: 24; width: parent.width - 48; spacing: 24
                                readonly property string q: Store.query.trim().toLowerCase()
                                Item {
                                    width: parent.width; height: 46
                                    Column {
                                        anchors.verticalCenter: parent.verticalCenter
                                        SText {
                                            text: Store.anyUpdatesLoading ? "Sprawdzam aktualizacje…"
                                                : Store.updateCount === 0 ? "Wszystko aktualne" : "Dostępne aktualizacje: " + Store.updateCount
                                            font.pixelSize: Store.sp(20); font.weight: Font.DemiBold
                                        }
                                        SText {
                                            visible: Store.lastUpdated.updates !== undefined
                                            text: "Ostatnie sprawdzenie: " + Store.fmtTime(Store.lastUpdated.updates)
                                            font.pixelSize: Store.sp(11); color: Store.colSubtext
                                        }
                                    }
                                    Row {
                                        anchors { right: parent.right; verticalCenter: parent.verticalCenter }
                                        spacing: 8
                                        Btn {
                                            kind: "tonal"; icon: "refresh"; text: "Sprawdź ponownie"
                                            busy: Store.anyUpdatesLoading
                                            onClicked: Store.checkUpdates(undefined, true)
                                        }
                                        Btn {
                                            visible: Store.updateCount > 0
                                            icon: "system_update_alt"; text: "Aktualizuj wszystko (" + Store.updateCount + ")"
                                            implicitHeight: 40; onClicked: Store.updateEverything(true)
                                        }
                                    }
                                }
                                Repeater {
                                    model: Store.sourceOrder
                                    AppSection {
                                        id: us
                                        required property string modelData
                                        visible: Store.sources[modelData] && (items.length > 0 || loading || error !== "")
                                        title: Store.sourceInfo[modelData].label; icon: Store.sourceInfo[modelData].icon; source: modelData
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
                                    text: Store.isArch
                                        ? "Pakiety Arch aktualizuje się razem (pacman -Syu). Operacja działa w tle z oknem hasła KStore."
                                        : ("Pakiety " + Store.nativeLabel + " aktualizuje się razem. Operacja działa w tle" + (Store.distro.nativePM === "nix" ? "." : " z oknem hasła KStore."))
                                    color: Store.colSubtext; font.pixelSize: Store.sp(12); wrapMode: Text.WordWrap
                                }
                            }
                        }
                    }
                    Page { current: Store.page === "files" && !Store.details; FilesView { anchors.fill: parent } }
                    Page { current: Store.page === "cleanup" && !Store.details; CleanupView { anchors.fill: parent } }
                    Page { current: Store.page === "settings" && !Store.details; SettingsView { anchors.fill: parent } }
                    Page { current: Store.details !== null; zoom: true; DetailsView { anchors.fill: parent; visible: Store.details !== null } }
                }

                Toasts { anchors { horizontalCenter: parent.horizontalCenter; bottom: parent.bottom; bottomMargin: 18 } }
                DownloadsDrawer {}
                Lightbox {}
            }

            // dolny pasek stanu
            Rectangle {
                id: statusBar
                visible: Store.showStatusBar && !Store.showSplash
                anchors { left: side.right; right: parent.right; bottom: parent.bottom; leftMargin: 10; rightMargin: 10; bottomMargin: 8 }
                height: 28
                radius: Store.r(10)
                color: Store.colPanelBg
                border.width: Store.glassBorders ? 1 : 0
                border.color: Store.colPanelBorder
                Row {
                    anchors { left: parent.left; leftMargin: 12; verticalCenter: parent.verticalCenter }
                    spacing: 12
                    Repeater {
                        model: (Store.supportsAUR
                            ? [[Store.nativeShort, Store.distro.nativePM !== "none"], [Store.status.aurHelper ? Store.status.aurHelper : "AUR", Store.status.yay ?? false]]
                            : [[Store.nativeShort, Store.distro.nativePM !== "none"]])
                            .concat([["Flatpak", Store.status.flatpak ?? false], ["Wine", Store.status.wine ?? false]])
                        Row {
                            required property var modelData
                            spacing: 5
                            Rectangle { anchors.verticalCenter: parent.verticalCenter; width: 7; height: 7; radius: 3.5; color: parent.modelData[1] ? Store.colPrimary : Store.colError }
                            SText { text: parent.modelData[0]; font.pixelSize: 11; color: Store.colSubtext; anchors.verticalCenter: parent.verticalCenter }
                        }
                    }
                    SText {
                        visible: Store.showBackendBadge
                        text: "Go"
                        font.pixelSize: 10; font.weight: Font.Bold
                        color: Store.colPrimary
                        anchors.verticalCenter: parent.verticalCenter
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
                    anchors { right: parent.right; rightMargin: 12; verticalCenter: parent.verticalCenter }
                    spacing: 10
                    SText {
                        visible: Store.runInBackground
                        text: "Tło aktywne"
                        font.pixelSize: 10; color: Store.colSubtext
                        anchors.verticalCenter: parent.verticalCenter
                    }
                    SText {
                        text: Store.selfUpdatedNeedsRestart ? "Restart wymagany"
                            : (Store.selfUpdate?.hasUpdate ? "Nowa wersja " + Store.selfUpdate.latest : "KStore " + Store.version)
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

            DropArea {
                id: drop; anchors.fill: parent; keys: ["text/uri-list"]
                onDropped: d => { for (const u of d.urls) Store.installFile(u.toString()); Store.downloadsOpen = true; }
            }
            Rectangle {
                anchors.fill: parent; anchors.margins: 10; radius: Store.r(24)
                color: Qt.alpha(Store.colPrimaryContainer, 0.9)
                border.width: 2; border.color: Store.colPrimary
                opacity: drop.containsDrag ? 1 : 0; visible: opacity > 0
                Behavior on opacity { NumberAnimation { duration: Store.dur(160) } }
                Column {
                    anchors.centerIn: parent; spacing: 10
                    MIcon { anchors.horizontalCenter: parent.horizontalCenter; text: "install_desktop"; fill: 1; size: 72; color: Store.colOnPrimaryContainer }
                    SText { anchors.horizontalCenter: parent.horizontalCenter; text: "Upuść, aby zainstalować"; font.pixelSize: 24; font.weight: Font.Bold; color: Store.colOnPrimaryContainer }
                    SText { anchors.horizontalCenter: parent.horizontalCenter; text: ".exe · .msi · AppImage · .deb · .rpm · .pkg.tar.zst · .flatpak · archiwa"; color: Store.colOnPrimaryContainer; opacity: 0.85 }
                }
            }

            Splash { anchors.fill: parent; active: Store.showSplash }
        }
    }
}
