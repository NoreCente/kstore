// Górny pasek: logo, zakładki z przesuwanym wskaźnikiem, wyszukiwarka z podpowiedziami,
// pobieranie i ustawienia. Puste miejsce paska służy do przeciągania okna.
import QtQuick
import QtQuick.Controls

Item {
    id: bar
    height: 64
    property alias searchField: search

    readonly property var tabs: [
        ["home", "explore", "Odkrywaj"],
        ["catalog", "grid_view", "Przeglądaj"],
        ["collections", "inventory_2", "Zestawy"],
        ["games", "sports_esports", "Gry"],
        ["installed", "apps", "Biblioteka"],
        ["updates", "system_update_alt", "Aktualizacje"]]
    readonly property string activeTab: Store.page === "search" ? Store.backPage : (Store.page === "files" || Store.page === "cleanup" || Store.page === "favorites") ? "installed" : Store.page

    // przeciąganie okna za pusty pasek
    MouseArea {
        anchors.fill: parent
        property real px: 0
        property real py: 0
        cursorShape: pressed ? Qt.ClosedHandCursor : Qt.ArrowCursor
        onPressed: m => { px = m.x; py = m.y; }
        onPositionChanged: m => Store.dragWindow(m.x - px, m.y - py)
        onDoubleClicked: search.forceActiveFocus()
    }

    // ---------- logo
    Row {
        id: brand
        anchors { left: parent.left; leftMargin: 18; verticalCenter: parent.verticalCenter }
        spacing: 12
        Rectangle {
            id: logo
            width: 42; height: 42
            radius: Store.r(14)
            color: Store.colPrimary
            rotation: Store.showSplash ? -180 : 0
            Behavior on rotation { NumberAnimation { duration: Store.dur(900); easing.type: Easing.BezierSpline; easing.bezierCurve: Store.curveSpatial } }
            MIcon { anchors.centerIn: parent; rotation: -logo.rotation; text: "storefront"; fill: 1; size: 24; color: Store.colOnPrimary }
            MouseArea { anchors.fill: parent; cursorShape: Qt.PointingHandCursor; onClicked: Store.go("home") }
        }
        Column {
            anchors.verticalCenter: parent.verticalCenter
            visible: bar.width > 1150
            spacing: 1
            Row {
                spacing: 6
                SText { text: "KStore"; font.pixelSize: 18; font.weight: Font.Bold; anchors.verticalCenter: parent.verticalCenter }
                Rectangle {
                    anchors.verticalCenter: parent.verticalCenter
                    width: vbadge.implicitWidth + 10; height: 17; radius: 8.5
                    color: Store.colPrimaryContainer
                    SText { id: vbadge; anchors.centerIn: parent; text: "v" + Store.version.split(".").slice(0, 2).join("."); font.pixelSize: 10; font.weight: Font.Bold; color: Store.colOnPrimaryContainer }
                }
            }
            SText { text: Store.apps.length.toLocaleString(Qt.locale("pl_PL"), "f", 0) + " aplikacji"; font.pixelSize: 11; color: Store.colSubtext }
        }
    }

    // ---------- zakładki
    Rectangle {
        id: tabBox
        anchors.verticalCenter: parent.verticalCenter
        readonly property real leftEdge: brand.x + brand.width + 20
        readonly property real rightEdge: actions.x - 16
        x: Store.tabsCentered ? Math.max(leftEdge, leftEdge + (rightEdge - leftEdge - width) / 2) : leftEdge
        Behavior on x { NumberAnimation { duration: Store.dur(400); easing.type: Easing.BezierSpline; easing.bezierCurve: Store.curveSpatial } }
        width: tabRow.implicitWidth + 8
        height: 46
        radius: 23
        color: Store.colCardBg
        border.width: Store.glassBorders ? 1 : 0
        border.color: Store.colCardBorder

        Rectangle { // przesuwający się wskaźnik (styl: pill / underline / soft)
            id: ind
            readonly property Item target: {
                for (let i = 0; i < tabRep.count; i++) {
                    const it = tabRep.itemAt(i);
                    if (it && it.active) return it;
                }
                return null;
            }
            visible: target !== null
            x: Store.tabStyle === "underline" ? (4 + (target ? target.x + 12 : 0)) : (4 + (target ? target.x : 0))
            width: Store.tabStyle === "underline" ? Math.max(20, (target ? target.width - 24 : 0)) : (target ? target.width : 0)
            y: Store.tabStyle === "underline" ? parent.height - 5 : 4
            height: Store.tabStyle === "underline" ? 3 : parent.height - 8
            radius: height / 2
            color: Store.tabStyle === "soft" ? Store.colPrimaryContainer : Store.colPrimary
            Behavior on x { NumberAnimation { duration: Store.dur(450); easing.type: Easing.BezierSpline; easing.bezierCurve: Store.curveSpatial } }
            Behavior on width { NumberAnimation { duration: Store.dur(450); easing.type: Easing.BezierSpline; easing.bezierCurve: Store.curveSpatial } }
        }
        Row {
            id: tabRow
            anchors { left: parent.left; leftMargin: 4; verticalCenter: parent.verticalCenter }
            Repeater {
                id: tabRep
                model: bar.tabs
                Item {
                    id: tab
                    required property var modelData
                    readonly property bool active: bar.activeTab === modelData[0]
                    readonly property bool compact: bar.width < 1250
                    readonly property color fgColor: active
                        ? (Store.tabStyle === "underline" ? Store.colPrimary : Store.tabStyle === "soft" ? Store.colOnPrimaryContainer : Store.colOnPrimary)
                        : Store.colOnSurfaceVariant
                    width: tr.implicitWidth + (compact ? 24 : 32)
                    height: 38
                    Row {
                        id: tr
                        anchors.centerIn: parent
                        spacing: 6
                        MIcon {
                            text: tab.modelData[1]; size: 19; fill: tab.active ? 1 : 0
                            color: tab.fgColor
                            anchors.verticalCenter: parent.verticalCenter
                            Behavior on color { ColorAnimation { duration: Store.dur(200) } }
                        }
                        SText {
                            visible: !tab.compact || tab.active
                            text: tab.modelData[2]; font.pixelSize: 13; font.weight: Font.DemiBold
                            color: tab.fgColor
                            anchors.verticalCenter: parent.verticalCenter
                            Behavior on color { ColorAnimation { duration: Store.dur(200) } }
                        }
                        Rectangle {
                            visible: tab.modelData[0] === "updates" && Store.updateCount > 0
                            width: Math.max(18, uc.implicitWidth + 8); height: 18; radius: 9
                            color: tab.active && Store.tabStyle === "pill" ? Store.colOnPrimary : Store.colError
                            anchors.verticalCenter: parent.verticalCenter
                            SText { id: uc; anchors.centerIn: parent; text: Store.updateCount; font.pixelSize: 10; font.weight: Font.Bold
                                color: tab.active && Store.tabStyle === "pill" ? Store.colPrimary : Store.c("on_error", "#690005") }
                        }
                    }
                    MouseArea {
                        id: tma
                        anchors.fill: parent
                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
                        onClicked: tab.modelData[0] === "catalog" ? Store.go("catalog", "") : Store.go(tab.modelData[0])
                    }
                    Rectangle {
                        anchors.fill: parent; radius: height / 2
                        color: Store.colOnSurface
                        opacity: !tab.active && tma.containsMouse ? 0.07 : 0
                        Behavior on opacity { NumberAnimation { duration: Store.dur(120) } }
                    }
                }
            }
        }
    }

    // ---------- prawa strona: wyszukiwarka, pobieranie, ustawienia
    Row {
        id: actions
        anchors { right: parent.right; rightMargin: 16; verticalCenter: parent.verticalCenter }
        spacing: 8
        layoutDirection: Qt.RightToLeft

        // ustawienia
        Rectangle {
            width: 44; height: 44; radius: 22
            color: Store.page === "settings" ? Store.colSecondaryContainer : sma.containsMouse ? Store.colCardHover : Store.colCardBg
            border.width: Store.glassBorders ? 1 : 0; border.color: Store.colCardBorder
            MIcon {
                anchors.centerIn: parent; text: "settings"; fill: Store.page === "settings" ? 1 : 0
                color: Store.page === "settings" ? Store.colOnSecondaryContainer : Store.colOnSurfaceVariant
                rotation: sma.containsMouse ? 60 : 0
                Behavior on rotation { NumberAnimation { duration: Store.dur(500); easing.type: Easing.OutBack } }
            }
            MouseArea { id: sma; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: Store.go("settings") }
        }
        // pigułka aktualizacji samego KStore / restartu
        Rectangle {
            visible: Store.selfUpdatedNeedsRestart || (Store.selfUpdate?.hasUpdate ?? false)
            height: 44
            width: suRow.implicitWidth + 24
            radius: 22
            color: Store.selfUpdatedNeedsRestart ? Store.colPrimary : Store.colPrimaryContainer
            border.width: 1
            border.color: Qt.alpha(Store.colPrimary, 0.5)
            Row {
                id: suRow
                anchors.centerIn: parent
                spacing: 6
                MIcon {
                    text: Store.selfUpdatedNeedsRestart ? "restart_alt" : "system_update"
                    fill: 1; size: 18
                    color: Store.selfUpdatedNeedsRestart ? Store.colOnPrimary : Store.colOnPrimaryContainer
                    anchors.verticalCenter: parent.verticalCenter
                }
                SText {
                    text: Store.selfUpdatedNeedsRestart ? "Restart" : ("v" + (Store.selfUpdate?.latest || ""))
                    font.pixelSize: 12; font.weight: Font.Bold
                    color: Store.selfUpdatedNeedsRestart ? Store.colOnPrimary : Store.colOnPrimaryContainer
                    anchors.verticalCenter: parent.verticalCenter
                }
            }
            MouseArea {
                anchors.fill: parent; cursorShape: Qt.PointingHandCursor
                onClicked: Store.selfUpdatedNeedsRestart ? Store.restartApp() : Store.installSelfUpdate()
            }
        }
        // pobieranie z kółkiem postępu
        Rectangle {
            width: 44; height: 44; radius: 22
            color: Store.downloadsOpen ? Store.colSecondaryContainer : dma.containsMouse ? Store.colCardHover : Store.colCardBg
            border.width: Store.glassBorders ? 1 : 0; border.color: Store.colCardBorder
            CircularProgress { anchors.fill: parent; anchors.margins: 2; visible: Store.activeTasks.length > 0; value: Store.progress }
            MIcon {
                anchors.centerIn: parent
                text: Store.activeTasks.length > 0 ? "downloading" : "download"
                fill: Store.activeTasks.length > 0 ? 1 : 0
                color: Store.activeTasks.length > 0 ? Store.colPrimary : Store.colOnSurfaceVariant
            }
            Rectangle {
                visible: Store.activeTasks.length > 0
                anchors { right: parent.right; top: parent.top; margins: -2 }
                width: 18; height: 18; radius: 9
                color: Store.colPrimary
                SText { anchors.centerIn: parent; text: Store.activeTasks.length; font.pixelSize: 10; font.weight: Font.Bold; color: Store.colOnPrimary }
            }
            MouseArea { id: dma; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: Store.downloadsOpen = !Store.downloadsOpen }
        }
        // wyszukiwarka – rozszerza się po kliknięciu
        Rectangle {
            id: searchBox
            width: search.activeFocus || search.text !== "" ? Math.min(420, bar.width * 0.3) : 260
            Behavior on width { NumberAnimation { duration: Store.dur(400); easing.type: Easing.BezierSpline; easing.bezierCurve: Store.curveSpatial } }
            height: 44
            radius: 22
            color: search.activeFocus ? Store.colLayer3 : Store.colLayer2
            border.width: search.activeFocus ? 2 : 0
            border.color: Store.colPrimary
            MIcon {
                id: sIcon
                anchors { left: parent.left; leftMargin: 14; verticalCenter: parent.verticalCenter }
                text: "search"; size: 20
                color: search.activeFocus ? Store.colPrimary : Store.colOnSurfaceVariant
            }
            TextField {
                id: search
                anchors { left: sIcon.right; right: kbdHint.visible ? kbdHint.left : clr.left; leftMargin: 8; rightMargin: 6; verticalCenter: parent.verticalCenter }
                background: null
                placeholderText: Store.page === "catalog" ? "Filtruj katalog…" : Store.page === "installed" ? "Filtruj bibliotekę…"
                    : Store.page === "updates" ? "Filtruj aktualizacje…" : "Szukaj aplikacji…"
                placeholderTextColor: Store.colSubtext
                color: Store.colOnSurface
                selectionColor: Store.colPrimaryContainer
                selectedTextColor: Store.colOnPrimaryContainer
                font.family: Store.fontMain
                font.pixelSize: 14
                font.weight: Font.Medium
                property int sel: -1
                onTextChanged: { Store.query = text; sel = -1; }
                Connections {
                    target: Store
                    function onQueryChanged() { if (search.text !== Store.query) search.text = Store.query; }
                }
                Keys.onDownPressed: sel = Math.min(sel + 1, sugg.items.length - 1)
                Keys.onUpPressed: sel = Math.max(sel - 1, -1)
                Keys.onEscapePressed: { if (text !== "") text = ""; else focus = false; }
                Keys.onReturnPressed: {
                    if (sugg.visible && sel >= 0) {
                        Store.openDetails(sugg.items[sel]);
                        focus = false;
                    } else if (Store.page !== "installed" && Store.page !== "updates" && text.trim() !== "") {
                        Store.runSearch();
                    }
                }
            }
            Rectangle {
                id: kbdHint
                visible: Store.showSearchShortcut && !search.activeFocus && search.text === ""
                anchors { right: parent.right; rightMargin: 12; verticalCenter: parent.verticalCenter }
                width: kbdTxt.implicitWidth + 12; height: 22; radius: 7
                color: Qt.alpha(Store.colOnSurface, 0.08)
                SText { id: kbdTxt; anchors.centerIn: parent; text: "Ctrl+K"; font.pixelSize: 10; font.weight: Font.DemiBold; color: Store.colSubtext }
            }
            MIcon {
                id: clr
                visible: search.text !== ""
                anchors { right: parent.right; rightMargin: 12; verticalCenter: parent.verticalCenter }
                text: "close"; size: 18; color: Store.colOnSurfaceVariant
                MouseArea { anchors.fill: parent; anchors.margins: -6; cursorShape: Qt.PointingHandCursor; onClicked: search.text = "" }
            }
        }
    }

    // ---------- podpowiedzi
    Rectangle {
        id: sugg
        z: 100
        readonly property var items: search.activeFocus && Store.page !== "installed" && Store.page !== "updates" ? Store.suggest(Store.query, 7) : []
        visible: items.length > 0 && !Store.details
        x: Math.min(actions.x + searchBox.x, bar.width - width - 16)
        y: bar.height - 4
        width: Math.max(searchBox.width, 440)
        height: sCol.implicitHeight + 16
        radius: Store.r(22)
        color: Store.colLayer2
        border.width: 1
        border.color: Store.colOutlineVariant
        Column {
            id: sCol
            anchors { left: parent.left; right: parent.right; top: parent.top; margins: 8 }
            Repeater {
                model: sugg.items
                Rectangle {
                    id: srow
                    required property var modelData
                    required property int index
                    width: sCol.width
                    height: 54
                    radius: Store.r(14)
                    color: search.sel === index || rma.containsMouse ? Store.colLayer3 : "transparent"
                    AppIcon { id: sic; item: srow.modelData; size: 38; anchors { left: parent.left; leftMargin: 10; verticalCenter: parent.verticalCenter } }
                    Column {
                        anchors { left: sic.right; leftMargin: 12; right: sdots.left; rightMargin: 10; verticalCenter: parent.verticalCenter }
                        SText { width: parent.width; text: srow.modelData.name; font.pixelSize: 14; font.weight: Font.DemiBold; elide: Text.ElideRight }
                        SText { width: parent.width; text: srow.modelData.summary; font.pixelSize: 12; color: Store.colSubtext; elide: Text.ElideRight }
                    }
                    SourceDots { id: sdots; item: srow.modelData; size: 20; anchors { right: parent.right; rightMargin: 12; verticalCenter: parent.verticalCenter } }
                    MouseArea { id: rma; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor
                        onClicked: { Store.openDetails(srow.modelData); search.focus = false; } }
                }
            }
            SText {
                width: sCol.width
                text: "Enter – szukaj wszędzie (Arch, AUR, Flathub, AppImage, GitHub)"
                color: Store.colSubtext
                font.pixelSize: 12
                leftPadding: 12; topPadding: 6; bottomPadding: 4
            }
        }
    }
}
