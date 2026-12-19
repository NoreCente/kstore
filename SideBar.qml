// Pasek boczny KStore 7.3: pogrupowana nawigacja, wyraźny znacznik aktywnej pozycji, opcjonalne liczniki.
import QtQuick
import QtQuick.Controls

Rectangle {
    id: sb
    readonly property bool collapsed: Store.sidebarCollapsed
    width: collapsed ? 72 : Store.sidebarExpandedWidth
    Behavior on width { NumberAnimation { duration: Store.dur(360); easing.type: Easing.BezierSpline; easing.bezierCurve: Store.curveSpatial } }
    radius: Store.r(20)
    color: Store.colPanelBg
    border.width: Store.glassBorders ? 1 : 0
    border.color: Store.colPanelBorder
    clip: true

    function fmt(n) { return (n ?? 0).toLocaleString(Qt.locale("pl_PL"), "f", 0); }
    function cntVal(n) { return Store.catalogShowCounts ? n : undefined; }

    readonly property var sections: [
        { title: "Źródła", items: [
            ["src", "", "apps", "Wszystkie", cntVal(Store.sourceCounts[""])],
            ["src", "flatpak", "package_2", "Flathub", cntVal(Store.sourceCounts.flatpak)],
            ["src", "arch", "inventory_2", Store.nativeLabel, cntVal(Store.sourceCounts.arch)],
            ["src", "appimage", "rocket_launch", "AppImage", cntVal(Store.sourceCounts.appimage)],
            ["src", "github", "code_blocks", "GitHub", cntVal(Store.sourceCounts.github)]
        ].concat(Store.supportsAUR ? [["src", "aur", "construction", "AUR", cntVal(Store.sourceCounts.aur)]] : []) },
        { title: "Kategorie", items: Store.categories.slice(1).map(c => ["cat", c[0], c[2], c[1], cntVal(Store.catCounts[c[0]])]) },
        { title: "Biblioteka", items: [
            ["page", "collections", "inventory_2", "Zestawy", cntVal(Store.collections.length || undefined)],
            ["page", "favorites", "favorite", "Ulubione", cntVal(Store.favoriteItems.length || undefined)],
            ["page", "installed", "apps", "Zainstalowane", cntVal(Store.installed.length || undefined)],
            ["page", "updates", "system_update_alt", "Aktualizacje", Store.updateCount || undefined],
            ["page", "files", "upload_file", "Z pliku / GitHuba", cntVal(Store.localFiles.length || undefined)]] },
        { title: "System", items: [
            ["page", "cleanup", "mop", "Porządki", undefined],
            ["dl", "", "download", "Pobieranie", Store.activeTasks.length || undefined],
            ["page", "settings", "settings", "Ustawienia", undefined]] }]

    function isActive(e) {
        if (Store.details) return false;
        if (e[0] === "src") return Store.page === "catalog" && Store.catalogSource === e[1] && Store.category === "";
        if (e[0] === "cat") return Store.page === "catalog" && Store.category === e[1];
        if (e[0] === "page") return Store.page === e[1];
        if (e[0] === "dl") return Store.downloadsOpen;
        return false;
    }
    function activate(e) {
        if (e[0] === "src") Store.go("catalog", e[1]);
        else if (e[0] === "cat") { Store.go("catalog", ""); Store.setCategory(e[1]); }
        else if (e[0] === "page") Store.go(e[1]);
        else if (e[0] === "dl") Store.downloadsOpen = !Store.downloadsOpen;
    }

    Item {
        id: head
        anchors { left: parent.left; right: parent.right; top: parent.top }
        height: 48
        SText {
            anchors { left: parent.left; leftMargin: 18; verticalCenter: parent.verticalCenter }
            text: "Nawigacja"
            font.pixelSize: Store.sp(12); font.weight: Font.Bold
            color: Store.colSubtext
            opacity: sb.collapsed ? 0 : 1
            Behavior on opacity { NumberAnimation { duration: Store.dur(180) } }
        }
        Rectangle {
            anchors { right: parent.right; rightMargin: sb.collapsed ? 14 : 10; verticalCenter: parent.verticalCenter }
            width: 44; height: 34; radius: Store.r(10)
            color: cma.containsMouse ? Store.colLayer3 : "transparent"
            MIcon {
                anchors.centerIn: parent
                text: sb.collapsed ? "left_panel_open" : "left_panel_close"
                size: 19
                color: Store.colOnSurfaceVariant
            }
            MouseArea { id: cma; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor
                onClicked: Store.set("sidebarCollapsed", !Store.sidebarCollapsed) }
            ToolTip.visible: cma.containsMouse; ToolTip.text: sb.collapsed ? "Rozwiń (Ctrl+B)" : "Zwiń (Ctrl+B)"; ToolTip.delay: 350
        }
    }

    Flickable {
        id: fl
        anchors { left: parent.left; right: parent.right; top: head.bottom; bottom: dlCard.top; bottomMargin: 6 }
        contentHeight: col.implicitHeight + 12
        clip: true
        boundsBehavior: Flickable.StopAtBounds
        ScrollBar.vertical: ScrollBar { policy: ScrollBar.AsNeeded }

        Column {
            id: col
            x: 8
            width: fl.width - 16
            spacing: 2
            Repeater {
                model: sb.sections
                Column {
                    id: sec
                    required property var modelData
                    required property int index
                    width: col.width
                    spacing: 2
                    Item {
                        width: parent.width
                        height: sec.index === 0 ? (sb.collapsed ? 4 : 20) : (sb.collapsed ? 12 : 30)
                        Rectangle {
                            visible: sb.collapsed && sec.index > 0
                            anchors.centerIn: parent
                            width: 28; height: 1
                            color: Store.colOutlineVariant
                        }
                        SText {
                            anchors { left: parent.left; leftMargin: 12; bottom: parent.bottom; bottomMargin: 4 }
                            text: sec.modelData.title
                            font.pixelSize: Store.sp(11); font.weight: Font.Bold
                            color: Store.colPrimary
                            opacity: sb.collapsed ? 0 : 0.9
                        }
                    }
                    Repeater {
                        model: sec.modelData.items
                        Rectangle {
                            id: entry
                            required property var modelData
                            readonly property bool active: sb.isActive(modelData)
                            width: sec.width
                            height: 36
                            radius: Store.r(10)
                            color: active ? Store.colSecondaryContainer : ema.containsMouse ? Qt.alpha(Store.colOnSurface, 0.06) : "transparent"
                            Behavior on color { ColorAnimation { duration: Store.dur(140) } }
                            Rectangle {
                                visible: entry.active
                                anchors { left: parent.left; leftMargin: 3; verticalCenter: parent.verticalCenter }
                                width: 3; height: 16; radius: 1.5
                                color: Store.colPrimary
                            }
                            MIcon {
                                id: eic
                                x: sb.collapsed ? (entry.width - width) / 2 : 12
                                Behavior on x { NumberAnimation { duration: Store.dur(320); easing.type: Easing.BezierSpline; easing.bezierCurve: Store.curveSpatial } }
                                anchors.verticalCenter: parent.verticalCenter
                                text: entry.modelData[2]
                                size: 19
                                fill: entry.active ? 1 : 0
                                color: entry.active ? Store.colOnSecondaryContainer : Store.colOnSurfaceVariant
                            }
                            SText {
                                anchors { left: eic.right; leftMargin: 10; right: cnt.left; rightMargin: 6; verticalCenter: parent.verticalCenter }
                                text: entry.modelData[3]
                                font.pixelSize: Store.sp(13)
                                font.weight: entry.active ? Font.DemiBold : Font.Medium
                                color: entry.active ? Store.colOnSecondaryContainer : Store.colOnSurface
                                elide: Text.ElideRight
                                opacity: sb.collapsed ? 0 : 1
                            }
                            Rectangle {
                                id: cnt
                                readonly property bool alert: (entry.modelData[0] === "page" && entry.modelData[1] === "updates") || entry.modelData[0] === "dl"
                                visible: entry.modelData[4] !== undefined && entry.modelData[4] !== 0
                                x: sb.collapsed ? entry.width - width - 3 : entry.width - width - 8
                                y: sb.collapsed ? 2 : (entry.height - height) / 2
                                width: Math.max(20, ct.implicitWidth + 10)
                                height: sb.collapsed ? 15 : 20
                                radius: Store.r(8)
                                color: alert ? Store.colPrimary : entry.active ? Qt.alpha(Store.colOnSecondaryContainer, 0.14) : Store.colLayer2
                                opacity: sb.collapsed && !alert ? 0 : 1
                                SText {
                                    id: ct
                                    anchors.centerIn: parent
                                    text: sb.fmt(entry.modelData[4])
                                    font.pixelSize: sb.collapsed ? 9 : 11
                                    font.weight: Font.DemiBold
                                    color: cnt.alert ? Store.colOnPrimary : entry.active ? Store.colOnSecondaryContainer : Store.colSubtext
                                }
                            }
                            MouseArea {
                                id: ema
                                anchors.fill: parent
                                hoverEnabled: true
                                cursorShape: Qt.PointingHandCursor
                                onClicked: sb.activate(entry.modelData)
                            }
                            ToolTip.visible: sb.collapsed && ema.containsMouse
                            ToolTip.text: entry.modelData[3]
                            ToolTip.delay: 250
                        }
                    }
                }
            }
        }
    }

    Rectangle {
        id: dlCard
        anchors { left: parent.left; right: parent.right; bottom: parent.bottom; margins: 8 }
        readonly property bool shown: Store.current !== null
        height: shown ? (sb.collapsed ? 52 : 68) : 0
        Behavior on height { NumberAnimation { duration: Store.dur(280); easing.type: Easing.BezierSpline; easing.bezierCurve: Store.curveSpatial } }
        radius: Store.r(14)
        color: Store.colPrimaryContainer
        clip: true
        CircularProgress {
            id: dcp
            width: 34; height: 34
            x: sb.collapsed ? (dlCard.width - width) / 2 : 10
            anchors.verticalCenter: parent.verticalCenter
            value: Store.progress
            color: Store.colOnPrimaryContainer
            track: Qt.alpha(Store.colOnPrimaryContainer, 0.2)
        }
        Column {
            visible: !sb.collapsed
            anchors { left: dcp.right; leftMargin: 10; right: parent.right; rightMargin: 10; verticalCenter: parent.verticalCenter }
            SText { width: parent.width; text: Store.current?.label ?? ""; font.pixelSize: Store.sp(12); font.weight: Font.DemiBold; color: Store.colOnPrimaryContainer; elide: Text.ElideRight }
            SText {
                width: parent.width
                text: (Store.progress >= 0 ? Math.round(Store.progress * 100) + "%" : "…") + ((Store.current?.speed ?? "") ? " · " + Store.current.speed : "")
                font.pixelSize: Store.sp(11); color: Store.colOnPrimaryContainer; opacity: 0.85
            }
        }
        MouseArea { anchors.fill: parent; cursorShape: Qt.PointingHandCursor; onClicked: Store.downloadsOpen = true }
    }
}
