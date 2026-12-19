// Ustawienia KStore 7.3: 8 zakładek, wyszukiwarka ustawień, podgląd ikony tła,
// menedżer pamięci podręcznej i żywa diagnostyka backendu Go.
import QtQuick
import QtQuick.Controls

Item {
    id: sv
    property int tab: 0
    property string filterText: ""
    readonly property string fq: filterText.trim().toLowerCase()
    readonly property var swatches: ["#6750a4", "#3d6ff0", "#0288d1", "#00897b", "#2e7d32", "#9e9d24",
        "#f9a825", "#ef6c00", "#d32f2f", "#c2185b", "#8e24aa", "#6d4c41", "#546e7a"]
    readonly property var tabsModel: [
        ["palette", "Wygląd", "Kolory, font, powierzchnie"],
        ["dashboard", "Układ i Animacje", "Pasek, karty, start, ruch"],
        ["picture_in_picture_alt", "Tło i Ikona", "Działanie w tle i animacja"],
        ["sync", "Odświeżanie i Cache", "Interwały i pliki cache"],
        ["hub", "Źródła", "Kolejność i włączanie"],
        ["download", "Aktualizacje", "Auto-update KStore i systemu"],
        ["shield", "Porządki i Wine", "Bezpieczeństwo, .exe, pliki"],
        ["save", "Kopia i Diagnostyka", "Backup, backend Go, skróty"]
    ]
    function matchTab(i) {
        if (fq === "") return tab === i;
        return tabsModel[i][1].toLowerCase().includes(fq) || tabsModel[i][2].toLowerCase().includes(fq);
    }

    // ---------- lewa lista zakładek + wyszukiwarka
    Column {
        id: tabCol
        anchors { left: parent.left; top: parent.top; bottom: parent.bottom; leftMargin: 24 }
        width: 256
        spacing: 6
        SText { text: "Ustawienia"; font.pixelSize: Store.sp(26); font.weight: Font.Bold; bottomPadding: 4 }
        Rectangle {
            width: tabCol.width
            height: 38
            radius: Store.r(10)
            color: Store.colLayer2
            border.width: sInput.activeFocus ? 1.5 : 1
            border.color: sInput.activeFocus ? Store.colPrimary : Store.colCardBorder
            MIcon { id: sic; anchors { left: parent.left; leftMargin: 10; verticalCenter: parent.verticalCenter } text: "search"; size: 17; color: Store.colSubtext }
            TextField {
                id: sInput
                anchors { left: sic.right; right: parent.right; leftMargin: 6; rightMargin: 8; verticalCenter: parent.verticalCenter }
                background: null
                placeholderText: "Filtruj zakładki…"
                placeholderTextColor: Store.colSubtext
                color: Store.colOnSurface
                font.family: Store.fontMain
                font.pixelSize: Store.sp(12)
                onTextChanged: sv.filterText = text
            }
        }
        Item { width: 1; height: 4 }
        Flickable {
            width: tabCol.width
            height: tabCol.height - 96
            contentHeight: navCol.implicitHeight + 20
            clip: true
            boundsBehavior: Flickable.StopAtBounds
            Column {
                id: navCol
                width: tabCol.width
                spacing: 4
                Repeater {
                    model: sv.tabsModel
                    Rectangle {
                        id: tb
                        required property var modelData
                        required property int index
                        readonly property bool active: sv.tab === index
                        visible: sv.fq === "" || modelData[1].toLowerCase().includes(sv.fq) || modelData[2].toLowerCase().includes(sv.fq)
                        width: tabCol.width
                        height: 54
                        radius: Store.r(12)
                        color: active ? Store.colSecondaryContainer : tma.containsMouse ? Store.colLayer2 : "transparent"
                        Behavior on color { ColorAnimation { duration: Store.dur(140) } }
                        Rectangle {
                            id: tic
                            anchors { left: parent.left; leftMargin: 10; verticalCenter: parent.verticalCenter }
                            width: 34; height: 34; radius: Store.r(10)
                            color: tb.active ? Store.colPrimary : Store.colLayer3
                            MIcon { anchors.centerIn: parent; text: tb.modelData[0]; size: 18; fill: tb.active ? 1 : 0; color: tb.active ? Store.colOnPrimary : Store.colOnSurfaceVariant }
                        }
                        Column {
                            anchors { left: tic.right; leftMargin: 10; right: parent.right; rightMargin: 8; verticalCenter: parent.verticalCenter }
                            SText { text: tb.modelData[1]; font.pixelSize: Store.sp(13); font.weight: Font.DemiBold; color: tb.active ? Store.colOnSecondaryContainer : Store.colOnSurface }
                            SText { width: parent.width; text: tb.modelData[2]; font.pixelSize: Store.sp(11); color: tb.active ? Store.colOnSecondaryContainer : Store.colSubtext; elide: Text.ElideRight; opacity: 0.85 }
                        }
                        MouseArea { id: tma; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: { sv.tab = tb.index; f.contentY = 0; } }
                    }
                }
            }
        }
    }

    // ---------- zawartość
    Flickable {
        id: f
        anchors { left: tabCol.right; leftMargin: 24; right: parent.right; rightMargin: 24; top: parent.top; bottom: parent.bottom }
        contentHeight: col.implicitHeight + 80
        clip: true
        boundsBehavior: Flickable.StopAtBounds
        ScrollBar.vertical: ScrollBar {}
        Column {
            id: col
            width: Math.min(f.width, 880)
            spacing: 16

            // ============ 0: Wygląd
            Column {
                visible: sv.tab === 0
                width: parent.width; spacing: 14
                Card {
                    title: "Kolory i motyw"
                    SettingRow {
                        icon: "palette"; title: "Źródło kolorów"; subtitle: "Z tapety albo własny kolor akcentu (matugen)"
                        Segmented {
                            options: [["wallpaper", "Z tapety", "wallpaper"], ["accent", "Własny akcent", "colorize"]]
                            value: Store.themeSource; onPicked: v => Store.set("themeSource", v)
                        }
                    }
                    Flow {
                        width: parent.width; spacing: 8; leftPadding: 40; bottomPadding: 4
                        Repeater {
                            model: Store.colorPresets
                            Chip {
                                required property var modelData
                                text: modelData[1]; icon: "circle"
                                checked: Store.themeSource === "accent" && Store.accent.toLowerCase() === modelData[2]
                                onClicked: Store.applyPreset(modelData[2])
                            }
                        }
                    }
                    Flow {
                        visible: Store.themeSource === "accent"
                        width: parent.width; spacing: 8; leftPadding: 40; bottomPadding: 6
                        Repeater {
                            model: sv.swatches
                            Rectangle {
                                required property string modelData
                                readonly property bool sel: Store.accent.toLowerCase() === modelData
                                width: 34; height: 34; radius: sel ? Store.r(10) : 17
                                color: modelData; border.width: sel ? 2.5 : 0; border.color: Store.colOnSurface
                                MIcon { anchors.centerIn: parent; visible: parent.sel; text: "check"; color: "white"; size: 17 }
                                MouseArea { anchors.fill: parent; cursorShape: Qt.PointingHandCursor; onClicked: Store.set("accent", parent.modelData) }
                            }
                        }
                        Rectangle {
                            width: 112; height: 34; radius: Store.r(10); color: Store.colLayer2
                            TextField {
                                anchors { fill: parent; leftMargin: 12; rightMargin: 8 }
                                background: null; verticalAlignment: TextInput.AlignVCenter
                                text: Store.accent; color: Store.colOnSurface; font.family: Store.fontMain; font.pixelSize: Store.sp(13)
                                onAccepted: if (/^#[0-9a-fA-F]{6}$/.test(text)) Store.set("accent", text.toLowerCase())
                            }
                        }
                    }
                    SettingRow {
                        icon: "contrast"; title: "Tryb jasności"; subtitle: "Automatyczny dopasowuje się do powłoki"
                        Segmented {
                            options: [["auto", "Auto", "routine"], ["dark", "Ciemny", "dark_mode"], ["light", "Jasny", "light_mode"]]
                            value: Store.mode; onPicked: v => Store.set("mode", v)
                        }
                    }
                    SettingRow {
                        icon: "tune"; title: "Intensywność akcentu"; subtitle: "Wyraźny, stonowany lub obrysowany styl przycisków i zakładek"
                        Segmented {
                            options: [["vivid", "Wyraźny"], ["muted", "Stonowany"], ["outline", "Obrys"]]
                            value: Store.accentStyle; onPicked: v => Store.set("accentStyle", v)
                        }
                    }
                }
                Card {
                    title: "Powierzchnie i typografia"
                    SettingRow {
                        icon: "layers"; title: "Styl paneli i kart"; subtitle: "Glass, Tonal lub całkowicie kryjący Solid"
                        Segmented {
                            options: [["glass", "Glass", "blur_on"], ["tonal", "Tonal", "layers"], ["solid", "Solid", "crop_square"]]
                            value: Store.bgStyle; onPicked: v => Store.set("bgStyle", v)
                        }
                    }
                    SettingRow {
                        icon: "tab"; title: "Styl zakładek na górnym pasku"
                        Segmented {
                            options: [["pill", "Pill"], ["underline", "Linia"], ["soft", "Soft"]]
                            value: Store.tabStyle; onPicked: v => Store.set("tabStyle", v)
                        }
                    }
                    SettingRow {
                        icon: "format_size"; title: "Skala czcionki"; subtitle: Math.round(Store.fontScale * 100) + "%"
                        MSlider { from: 0.9; to: 1.2; stepSize: 0.05; value: Store.fontScale; onMoved: Store.set("fontScale", value) }
                    }
                    SettingRow {
                        icon: "rounded_corner"; title: "Zaokrąglenie rogów"; subtitle: Math.round(Store.roundingScale * 100) + "%"
                        MSlider { from: 0.3; to: 1.5; stepSize: 0.05; value: Store.roundingScale; onMoved: Store.set("roundingScale", value) }
                    }
                    SettingRow {
                        icon: "gradient"; title: "Subtelna poświata tła okna"
                        Toggle { checked: Store.windowGradient; onToggled: Store.set("windowGradient", !Store.windowGradient) }
                    }
                    SettingRow {
                        icon: "palette"; title: "Tint źródła na kartach przy najechaniu"
                        Toggle { checked: Store.cardSourceTint; onToggled: Store.set("cardSourceTint", !Store.cardSourceTint) }
                    }
                    SettingRow {
                        icon: "border_style"; title: "Cienkie obramowania paneli i kart"
                        Toggle { checked: Store.glassBorders; onToggled: Store.set("glassBorders", !Store.glassBorders) }
                    }
                    SettingRow {
                        icon: "flare"; title: "Blask akcentu pod aktywną kartą"
                        Toggle { checked: Store.accentGlow; onToggled: Store.set("accentGlow", !Store.accentGlow) }
                    }
                }
                Card {
                    title: "Przezroczystość"
                    SettingRow {
                        icon: "blur_on"; title: "Jak w powłoce"
                        Toggle { checked: Store.followShellTransparency; onToggled: Store.set("followShellTransparency", !Store.followShellTransparency) }
                    }
                    SettingRow {
                        visible: !Store.followShellTransparency
                        icon: "opacity"; title: "Przezroczystość tła"; subtitle: Math.round(Store.transparency * 100) + "%"
                        MSlider { from: 0; to: 0.6; stepSize: 0.01; value: Store.transparency; onMoved: Store.set("transparency", value) }
                    }
                }
            }

            // ============ 1: Układ i Animacje
            Column {
                visible: sv.tab === 1
                width: parent.width; spacing: 14
                Card {
                    title: "Nawigacja i pasek boczny"
                    SettingRow {
                        icon: "left_panel_close"; title: "Zwinięty pasek boczny"; subtitle: "Same ikony (Ctrl+B)"
                        Toggle { checked: Store.sidebarCollapsed; onToggled: Store.set("sidebarCollapsed", !Store.sidebarCollapsed) }
                    }
                    SettingRow {
                        icon: "width"; title: "Szerokość paska bocznego"
                        Segmented {
                            options: [["narrow", "Wąski"], ["normal", "Standard"], ["wide", "Szeroki"]]
                            value: Store.sidebarWidth; onPicked: v => Store.set("sidebarWidth", v)
                        }
                    }
                    SettingRow {
                        icon: "pin"; title: "Liczniki aplikacji na pasku bocznym"
                        Toggle { checked: Store.catalogShowCounts; onToggled: Store.set("catalogShowCounts", !Store.catalogShowCounts) }
                    }
                    SettingRow {
                        icon: "tab"; title: "Wyśrodkuj zakładki na górnym pasku"
                        Toggle { checked: Store.tabsCentered; onToggled: Store.set("tabsCentered", !Store.tabsCentered) }
                    }
                    SettingRow {
                        icon: "bottom_panel_open"; title: "Dolny pasek stanu"
                        Toggle { checked: Store.showStatusBar; onToggled: Store.set("showStatusBar", !Store.showStatusBar) }
                    }
                    SettingRow {
                        icon: "memory"; title: "Pokaż znacznik backendu Go na pasku stanu"
                        Toggle { checked: Store.showBackendBadge; onToggled: Store.set("showBackendBadge", !Store.showBackendBadge) }
                    }
                    SettingRow {
                        icon: "home"; title: "Strona startowa"
                        Segmented {
                            options: [["home", "Odkrywaj"], ["catalog", "Katalog"], ["collections", "Zestawy"], ["updates", "Aktualizacje"]]
                            value: Store.defaultStartPage; onPicked: v => Store.set("defaultStartPage", v)
                        }
                    }
                    SettingRow {
                        icon: "history"; title: "Zapamiętaj ostatnio otwartą stronę"
                        Toggle { checked: Store.rememberLastPage; onToggled: Store.set("rememberLastPage", !Store.rememberLastPage) }
                    }
                    SettingRow {
                        icon: "filter_list"; title: "Domyślne źródło w Katalogu"
                        Segmented {
                            options: Store.supportsAUR
                                ? [["", "Wszystkie"], ["arch", Store.nativeShort], ["flatpak", "Flathub"], ["aur", "AUR"]]
                                : [["", "Wszystkie"], ["arch", Store.nativeShort], ["flatpak", "Flathub"]]
                            value: Store.defaultCatalogSource; onPicked: v => Store.set("defaultCatalogSource", v)
                        }
                    }
                }
                Card {
                    title: "Karty, strona główna i animacje"
                    SettingRow {
                        icon: "grid_view"; title: "Gęstość siatki"
                        Segmented {
                            options: [["compact", "Ciasna"], ["normal", "Normalna"], ["comfortable", "Luźna"]]
                            value: Store.density; onPicked: v => Store.set("density", v)
                        }
                    }
                    SettingRow {
                        icon: "aspect_ratio"; title: "Rozmiar kart"
                        Segmented {
                            options: [["small", "Małe"], ["medium", "Średnie"], ["large", "Duże"]]
                            value: Store.cardSize; onPicked: v => Store.set("cardSize", v)
                        }
                    }
                    SettingRow {
                        icon: "speed"; title: "Tempo animacji"
                        Segmented {
                            options: [["off", "Brak"], ["fast", "Szybkie"], ["normal", "Standard"], ["smooth", "Płynne"]]
                            value: Store.animations ? Store.animationSpeed : "off"
                            onPicked: v => {
                                Store.set("animations", v !== "off");
                                Store.set("animationSpeed", v);
                            }
                        }
                    }
                    SettingRow {
                        icon: "favorite"; title: "Szybkie serduszko na kartach"
                        Toggle { checked: Store.showQuickActions; onToggled: Store.set("showQuickActions", !Store.showQuickActions) }
                    }
                    SettingRow {
                        icon: "verified"; title: "Odznaki weryfikacji, głosy AUR i gwiazdki GitHub"
                        Toggle { checked: Store.showCardVotes; onToggled: Store.set("showCardVotes", !Store.showCardVotes) }
                    }
                    SettingRow {
                        icon: "check_circle"; title: "Kropka zainstalowanej aplikacji"
                        Toggle { checked: Store.showInstalledBadge; onToggled: Store.set("showInstalledBadge", !Store.showInstalledBadge) }
                    }
                    SettingRow {
                        icon: "keyboard"; title: "Podpowiedź Ctrl+K w wyszukiwarce"
                        Toggle { checked: Store.showSearchShortcut; onToggled: Store.set("showSearchShortcut", !Store.showSearchShortcut) }
                    }
                    SettingRow {
                        icon: "view_carousel"; title: "Karuzela polecanych"
                        Toggle { checked: Store.showHero; onToggled: Store.set("showHero", !Store.showHero) }
                    }
                    SettingRow {
                        visible: Store.showHero; icon: "aspect_ratio"; title: "Rozmiar banera polecanych"
                        Segmented {
                            options: [["banner", "Pełny"], ["compact", "Kompaktowy"]]
                            value: Store.heroStyle; onPicked: v => Store.set("heroStyle", v)
                        }
                    }
                    SettingRow {
                        visible: Store.showHero; icon: "play_circle"; title: "Autoodtwarzanie karuzeli"
                        Segmented {
                            options: [["0", "Wył."], ["4", "4 s"], ["6", "6 s"], ["10", "10 s"]]
                            value: Store.heroAutoPlay ? String(Store.heroInterval) : "0"
                            onPicked: v => { const n = parseInt(v); Store.set("heroAutoPlay", n > 0); Store.set("heroInterval", n); }
                        }
                    }
                    Flow {
                        width: parent.width; spacing: 8
                        Repeater {
                            model: [["popular","Popularne"],["arch",Store.nativeShort],["games","Gry"],["graphics","Grafika"],["multimedia","Media"],["internet","Internet"],["development","Dev"],["office","Biuro"],["utility","Narzędzia"]]
                                .concat(Store.supportsAUR ? [["aur","AUR"]] : [])
                                .concat([["github","GitHub"],["appimage","AppImage"]])
                            Chip {
                                required property var modelData
                                text: modelData[1]; icon: "shelves"
                                checked: Store.homeShelves[modelData[0]] !== false
                                onClicked: {
                                    const m = Object.assign({}, Store.homeShelves);
                                    m[modelData[0]] = !checked;
                                    Store.set("homeShelves", m);
                                }
                            }
                        }
                    }
                }
            }

            // ============ 2: Działanie w tle i animowana ikona (7.3)
            Column {
                visible: sv.tab === 2
                width: parent.width; spacing: 14
                Card {
                    title: "Działanie w tle"
                    // Podgląd na żywo animowanej ikony
                    Rectangle {
                        width: parent.width
                        height: 112
                        radius: Store.r(14)
                        color: Store.colLayer2
                        border.width: 1; border.color: Store.colCardBorder
                        Row {
                            anchors { left: parent.left; leftMargin: 22; verticalCenter: parent.verticalCenter }
                            spacing: 20
                            Item {
                                id: prevWrap
                                width: 68; height: 68
                                Rectangle {
                                    id: prevPulse
                                    visible: Store.bgOrbAnim === "pulse" && Store.animations
                                    anchors.centerIn: parent
                                    width: 52; height: 52; radius: 26
                                    color: "transparent"; border.width: 2; border.color: Store.colPrimary
                                    ParallelAnimation {
                                        running: prevPulse.visible && sv.tab === 2
                                        loops: Animation.Infinite
                                        NumberAnimation { target: prevPulse; property: "scale"; from: 0.9; to: 1.4; duration: 1500; easing.type: Easing.OutCubic }
                                        NumberAnimation { target: prevPulse; property: "opacity"; from: 0.7; to: 0; duration: 1500; easing.type: Easing.OutCubic }
                                    }
                                }
                                Canvas {
                                    id: prevOrbit
                                    visible: Store.bgOrbAnim === "orbit" && Store.animations
                                    anchors.fill: parent
                                    property real angle: 0
                                    NumberAnimation on angle { from: 0; to: 360; duration: 2400; loops: Animation.Infinite; running: prevOrbit.visible && sv.tab === 2 }
                                    onAngleChanged: requestPaint()
                                    onPaint: {
                                        const ctx = getContext("2d");
                                        ctx.reset();
                                        const cx = width / 2, cy = height / 2, rad = 29;
                                        ctx.lineWidth = 1.6;
                                        ctx.strokeStyle = Qt.alpha(Store.colPrimary, 0.22);
                                        ctx.beginPath(); ctx.arc(cx, cy, rad, 0, Math.PI * 2); ctx.stroke();
                                        ctx.lineWidth = 2.6; ctx.lineCap = "round";
                                        ctx.strokeStyle = Store.colPrimary;
                                        const a = angle * Math.PI / 180, span = Math.PI * 0.58;
                                        ctx.beginPath(); ctx.arc(cx, cy, rad, a, a + span); ctx.stroke();
                                        const px = cx + Math.cos(a + span) * rad, py = cy + Math.sin(a + span) * rad;
                                        ctx.fillStyle = Store.colOnPrimaryContainer;
                                        ctx.beginPath(); ctx.arc(px, py, 2.8, 0, Math.PI * 2); ctx.fill();
                                    }
                                }
                                Rectangle {
                                    id: prevBall
                                    anchors.centerIn: parent
                                    width: 50; height: 50; radius: 25
                                    color: Store.colPrimary
                                    SequentialAnimation on scale {
                                        running: Store.bgOrbAnim === "breathe" && Store.animations && sv.tab === 2
                                        loops: Animation.Infinite
                                        NumberAnimation { from: 0.94; to: 1.07; duration: 1300; easing.type: Easing.InOutSine }
                                        NumberAnimation { from: 1.07; to: 0.94; duration: 1300; easing.type: Easing.InOutSine }
                                    }
                                    MIcon { anchors.centerIn: parent; text: "storefront"; fill: 1; size: 24; color: Store.colOnPrimary }
                                }
                            }
                            Column {
                                anchors.verticalCenter: parent.verticalCenter
                                spacing: 4
                                SText { text: "Podgląd pływającej ikony w tle"; font.pixelSize: Store.sp(15); font.weight: Font.Bold }
                                SText { text: "Styl: " + Store.bgOrbAnim + " · Narożnik: " + Store.bgOrbCorner + " · Lewy klik otwiera, prawy pokazuje menu"; font.pixelSize: Store.sp(12); color: Store.colSubtext }
                                Row {
                                    spacing: 8; topPadding: 4
                                    Btn { kind: "filled"; icon: "picture_in_picture_alt"; text: "Przetestuj w tle"; onClicked: Store.hideToBackground() }
                                }
                            }
                        }
                    }
                    SettingRow {
                        icon: "bedtime"; title: "Zostawiaj KStore działający w tle"
                        subtitle: "Zamknięcie okna ukrywa je do pływającej ikony zamiast kończyć proces (Ctrl+Q zamyka całkowicie)"
                        Toggle { checked: Store.runInBackground; onToggled: Store.set("runInBackground", !Store.runInBackground) }
                    }
                    SettingRow {
                        icon: "visibility"; title: "Kiedy pokazywać ikonę"
                        Segmented {
                            options: [["hidden", "Gdy ukryty"], ["always", "Zawsze"], ["off", "Ukryta"]]
                            value: Store.bgOrbMode; onPicked: v => Store.set("bgOrbMode", v)
                        }
                    }
                    SettingRow {
                        icon: "animation"; title: "Animacja ikony"
                        Segmented {
                            options: [["orbit", "Orbita"], ["pulse", "Puls"], ["breathe", "Oddech"], ["static", "Statyczna"]]
                            value: Store.bgOrbAnim; onPicked: v => Store.set("bgOrbAnim", v)
                        }
                    }
                    SettingRow {
                        icon: "position_bottom_right"; title: "Położenie na ekranie"
                        Segmented {
                            options: [["bottom-right", "Prawy dół"], ["bottom-left", "Lewy dół"], ["top-right", "Prawa góra"], ["top-left", "Lewa góra"]]
                            value: Store.bgOrbCorner; onPicked: v => Store.set("bgOrbCorner", v)
                        }
                    }
                    SettingRow {
                        icon: "aspect_ratio"; title: "Rozmiar ikony"
                        Segmented {
                            options: [["compact", "Kompaktowy"], ["normal", "Standardowy"]]
                            value: Store.bgOrbSize; onPicked: v => Store.set("bgOrbSize", v)
                        }
                    }
                }
            }

            // ============ 3: Odświeżanie i pamięć podręczna (7.3)
            Column {
                visible: sv.tab === 3
                width: parent.width; spacing: 14
                Card {
                    title: "Odświeżanie danych"
                    SettingRow {
                        icon: "sync"; title: "Wymuś pełne odświeżenie"
                        subtitle: "Pobiera świeże listy z pominięciem cache (równolegle w Go)"
                        Btn { kind: "filled"; icon: "refresh"; text: "Odśwież wszystko"; busy: Store.globalRefreshing; onClicked: Store.refreshAll(true) }
                    }
                    SettingRow {
                        icon: "schedule"; title: "Automatyczne odświeżanie w tle"
                        subtitle: "Odświeża status, aktualizacje i bieżący widok"
                        Segmented {
                            options: [["0", "Wył."], ["5", "5 min"], ["15", "15 min"], ["30", "30 min"], ["60", "60 min"]]
                            value: String(Store.autoRefreshMinutes)
                            onPicked: v => Store.set("autoRefreshMinutes", parseInt(v))
                        }
                    }
                    SettingRow {
                        icon: "bolt"; title: "Równoległe sprawdzanie aktualizacji (Go)"
                        subtitle: Store.supportsAUR
                            ? ("Sprawdza " + Store.nativeShort + ", AUR, Flatpak, AppImage i GitHub jednocześnie")
                            : ("Sprawdza " + Store.nativeShort + ", Flatpak, AppImage i GitHub jednocześnie")
                        Toggle { checked: Store.updatesParallel; onToggled: Store.set("updatesParallel", !Store.updatesParallel) }
                    }
                    // Tabela świeżości
                    Flow {
                        width: parent.width; spacing: 8
                        Repeater {
                            model: [
                                ["Status", Store.lastUpdated.status],
                                ["Katalog", Store.lastUpdated.catalog],
                                ["Zainstalowane", Store.lastUpdated.installed],
                                ["Aktualizacje", Store.lastUpdated.updates],
                                ["Zestawy", Store.lastUpdated.collections],
                                ["Gry", Store.lastUpdated.games],
                                ["Porządki", Store.lastUpdated.cleanup]
                            ]
                            Rectangle {
                                required property var modelData
                                width: lt.implicitWidth + 18; height: 28; radius: Store.r(8)
                                color: Store.colLayer2
                                SText { id: lt; anchors.centerIn: parent; text: parent.modelData[0] + ": " + Store.fmtTime(parent.modelData[1]); font.pixelSize: Store.sp(11); color: Store.colSubtext }
                            }
                        }
                    }
                }
                Card {
                    title: "Menedżer pamięci podręcznej KStore"
                    SettingRow {
                        icon: "database"; title: "Łącznie w ~/.cache/kstore"
                        subtitle: Store.cacheStats ? Store.fmtBytes(Store.cacheStats.total) + " · " + (Store.cacheStats.entries?.length ?? 0) + " pozycji" : "Kliknij Odśwież, aby obliczyć"
                        Row {
                            spacing: 6
                            Btn { kind: "outlined"; icon: "refresh"; text: "Przelicz"; busy: Store.cacheStatsLoading; onClicked: Store.loadCacheStats() }
                            Btn { kind: "tonal"; icon: "delete_sweep"; text: "Wyczyść wszystko"; onClicked: Store.clearCacheScope("all") }
                        }
                    }
                    Flow {
                        width: parent.width; spacing: 8
                        Repeater {
                            model: [["catalog", "Katalog"], ["games", "Gry"], ["icons", "Ikony"], ["downloads", "Instalatory"], ["tasks", "Historia zadań"]]
                            Btn {
                                required property var modelData
                                kind: "outlined"; icon: "delete"; text: modelData[1]
                                onClicked: Store.clearCacheScope(modelData[0])
                            }
                        }
                    }
                    Repeater {
                        model: (Store.cacheStats?.entries ?? []).slice(0, 10)
                        Rectangle {
                            required property var modelData
                            width: parent.width; height: 34; radius: Store.r(8); color: Store.colLayer2
                            SText { anchors { left: parent.left; leftMargin: 12; verticalCenter: parent.verticalCenter } text: parent.modelData.name; font.pixelSize: Store.sp(12) }
                            SText { anchors { right: parent.right; rightMargin: 12; verticalCenter: parent.verticalCenter } text: parent.modelData.scope + "  ·  " + Store.fmtBytes(parent.modelData.size); font.pixelSize: Store.sp(11); color: Store.colSubtext }
                        }
                    }
                }
            }

            // ============ 4: Źródła
            Column {
                visible: sv.tab === 4
                width: parent.width; spacing: 14
                Card {
                    title: "Preferowane źródło"
                    SText {
                        width: parent.width; color: Store.colSubtext; font.pixelSize: Store.sp(12); wrapMode: Text.WordWrap; bottomPadding: 4
                        text: "Gdy aplikacja występuje w kilku źródłach, przycisk „Zainstaluj” używa pierwszego z poniższej listy."
                    }
                    Repeater {
                        model: Store.preferredSources
                        Rectangle {
                            id: prow
                            required property string modelData
                            required property int index
                            width: parent.width; height: 48; radius: Store.r(12); color: Store.colLayer2
                            Row {
                                anchors { left: parent.left; leftMargin: 12; verticalCenter: parent.verticalCenter }
                                spacing: 10
                                SText { text: (prow.index + 1) + "."; font.pixelSize: Store.sp(14); font.weight: Font.Bold; color: Store.colPrimary; anchors.verticalCenter: parent.verticalCenter }
                                SourceBadge { source: prow.modelData; anchors.verticalCenter: parent.verticalCenter }
                                SText { text: Store.sourceInfo[prow.modelData]?.label ?? prow.modelData; anchors.verticalCenter: parent.verticalCenter }
                            }
                            Row {
                                anchors { right: parent.right; rightMargin: 6; verticalCenter: parent.verticalCenter }
                                Btn { kind: "text"; icon: "arrow_upward"; pad: 8; enabledState: prow.index > 0
                                    onClicked: { const l = Store.preferredSources.slice(); l.splice(prow.index - 1, 0, l.splice(prow.index, 1)[0]); Store.set("preferredSources", l); } }
                                Btn { kind: "text"; icon: "arrow_downward"; pad: 8; enabledState: prow.index < Store.preferredSources.length - 1
                                    onClicked: { const l = Store.preferredSources.slice(); l.splice(prow.index + 1, 0, l.splice(prow.index, 1)[0]); Store.set("preferredSources", l); } }
                            }
                        }
                    }
                }
                Card {
                    title: "Włączone źródła aplikacji"
                    Repeater {
                        model: Store.sourceOrder
                        SettingRow {
                            id: srow
                            required property string modelData
                            icon: Store.sourceInfo[modelData].icon
                            title: Store.sourceInfo[modelData].label
                            subtitle: modelData === "arch"
                                ? (Store.isArch ? "Oficjalne repozytoria (pacman, okno hasła KStore)" : (Store.nativeLabel + (Store.distro.nativePM === "nix" ? " (profil użytkownika, bez hasła)" : " (okno hasła KStore)")))
                                : modelData === "aur" ? "Pakiety społeczności (" + (Store.status.aurHelper || "brak helpera") + ")"
                                : modelData === "flatpak" ? (Store.status.flatpak ? "Flathub, instalacja dla użytkownika (bez hasła)" : "Flatpak nie jest zainstalowany")
                                : modelData === "github" ? "Najnowsze wydania z GitHuba (AppImage, .deb, .rpm, .exe)"
                                : "Katalog AppImageHub, pliki w ~/Applications" + (Store.status.fuse2 ? "" : " · brak fuse2")
                            Row {
                                spacing: 8
                                Btn {
                                    visible: srow.modelData === "flatpak" && !Store.status.flatpak
                                    kind: "tonal"; icon: "download"; text: "Zainstaluj"
                                    busy: Store.taskFor({ source: "system", id: "flatpak" }) !== null
                                    onClicked: Store.enqueue("flatpak", { source: "system", id: "flatpak", name: "flatpak" })
                                }
                                Btn {
                                    visible: srow.modelData === "appimage" && !Store.status.fuse2
                                    kind: "tonal"; icon: "download"; text: "Zainstaluj fuse2"
                                    busy: Store.taskFor({ source: "system", id: "fuse2" }) !== null
                                    onClicked: Store.enqueue("fuse2", { source: "system", id: "fuse2", name: "fuse2" })
                                }
                                Toggle { anchors.verticalCenter: parent.verticalCenter; checked: Store.sources[srow.modelData]; onToggled: Store.toggleSource(srow.modelData) }
                            }
                        }
                    }
                }
            }

            // ============ 5: Aktualizacje
            Column {
                visible: sv.tab === 5
                width: parent.width; spacing: 14
                Card {
                    title: "Auto-aktualizacja samego KStore"
                    SettingRow {
                        icon: "system_update"
                        title: Store.selfUpdatedNeedsRestart ? "Zaktualizowano – wymagany restart"
                            : (Store.selfUpdate?.hasUpdate ? "Dostępna nowa wersja: " + Store.selfUpdate.latest : "Masz wersję " + Store.version)
                        subtitle: Store.selfUpdate?.notes ? Store.selfUpdate.notes.split("\n")[0] : "GitHub Releases z weryfikacją SHA-256 i instalacją przez sudo -A"
                        Row {
                            spacing: 8
                            Btn { kind: "outlined"; icon: "refresh"; text: "Sprawdź"; busy: Store.selfChecking; onClicked: Store.checkSelfUpdate(true) }
                            Btn { visible: Store.selfUpdate?.hasUpdate ?? false; kind: "filled"; icon: "download"; text: "Zaktualizuj"; onClicked: Store.installSelfUpdate() }
                            Btn { visible: Store.selfUpdatedNeedsRestart; kind: "filled"; icon: "restart_alt"; text: "Restart"; onClicked: Store.restartApp() }
                        }
                    }
                    SettingRow { icon: "schedule"; title: "Automatycznie sprawdzaj nowe wydania KStore"; Toggle { checked: Store.selfAutoCheck; onToggled: Store.set("selfAutoCheck", !Store.selfAutoCheck) } }
                    SettingRow { icon: "auto_mode"; title: "Automatycznie instaluj aktualizacje KStore"; Toggle { checked: Store.selfAutoUpdate; onToggled: Store.set("selfAutoUpdate", !Store.selfAutoUpdate) } }
                    SettingRow {
                        visible: Store.selfAutoCheck; icon: "timer"; title: "Interwał sprawdzania KStore"
                        Segmented { options: [["1", "1 h"], ["6", "6 h"], ["12", "12 h"], ["24", "24 h"]]; value: String(Store.selfCheckHours); onPicked: v => Store.set("selfCheckHours", parseInt(v)) }
                    }
                }
                Card {
                    title: "Aktualizacje pakietów i powiadomienia"
                    SettingRow { icon: "notifications"; title: "Powiadomienia systemowe (notify-send)"; Toggle { checked: Store.desktopNotifications; onToggled: Store.set("desktopNotifications", !Store.desktopNotifications) } }
                    SettingRow { icon: "update"; title: "Sprawdzaj aktualizacje przy starcie"; Toggle { checked: Store.checkUpdatesOnStart; onToggled: Store.set("checkUpdatesOnStart", !Store.checkUpdatesOnStart) } }
                    SettingRow {
                        icon: "autorenew"; title: "Automatyczne aktualizacje aplikacji"
                        Segmented { options: [["off", "Wył."], ["start", "Start"], ["6h", "Co 6 h"], ["24h", "Co 24 h"]]; value: Store.autoUpdate; onPicked: v => Store.set("autoUpdate", v) }
                    }
                    SettingRow {
                        visible: Store.autoUpdate !== "off"; icon: "admin_panel_settings"
                        title: Store.isArch ? "Włącz także system (pacman + AUR)" : ("Włącz także system (" + Store.nativeShort + ")")
                        Toggle { checked: Store.autoUpdateSystem; onToggled: Store.set("autoUpdateSystem", !Store.autoUpdateSystem) }
                    }
                    SettingRow {
                        icon: "sync"; title: "Sprawdź aktualizacje teraz"
                        Btn { kind: "tonal"; icon: "sync"; text: "Sprawdź"; busy: Store.anyUpdatesLoading; onClicked: Store.checkUpdates(undefined, true) }
                    }
                }
            }

            // ============ 6: Porządki i Wine
            Column {
                visible: sv.tab === 6
                width: parent.width; spacing: 14
                Card {
                    title: "Bezpieczeństwo i Porządki"
                    SettingRow {
                        icon: "shield"; title: "Potwierdzaj operacje usuwające dane"
                        subtitle: "Pyta przed opróżnieniem kosza, usunięciem sierot i pełnym czyszczeniem pacmana"
                        Toggle { checked: Store.confirmDestructive; onToggled: Store.set("confirmDestructive", !Store.confirmDestructive) }
                    }
                    SettingRow {
                        visible: Store.isArch
                        icon: "cleaning_services"; title: "Domyślny tryb czyszczenia pacmana"
                        subtitle: "Tryb -Sc zachowuje zainstalowane wersje do ewentualnego cofnięcia"
                        Segmented {
                            options: [["keep", "Zachowaj (-Sc)"], ["all", "Usuń wszystko (-Scc)"]]
                            value: Store.cleanupKeepCache ? "keep" : "all"
                            onPicked: v => Store.set("cleanupKeepCache", v === "keep")
                        }
                    }
                    SettingRow {
                        icon: "mop"; title: "Przejdź do widoku Porządki"
                        Btn { kind: "tonal"; icon: "mop"; text: "Otwórz"; onClicked: Store.go("cleanup") }
                    }
                }
                Card {
                    title: "Wine i instalacja z pliku"
                    SettingRow {
                        icon: "window"; title: "Wine"
                        subtitle: Store.status.wine === false ? "Nie jest zainstalowany" : "Programy .exe i .msi (prefiksy w ~/.local/share/kstore/wine)"
                    }
                    SettingRow {
                        icon: "extension"; title: "Dodatki Wine"; subtitle: "wine-mono, wine-gecko, winetricks"
                        Btn { kind: "tonal"; icon: "download"; text: "Zainstaluj"
                            busy: Store.taskFor({ source: "system", id: "wineextras" }) !== null
                            onClicked: Store.enqueue("wineextras", { source: "system", id: "wineextras", name: "dodatki Wine" }) }
                    }
                    SettingRow { icon: "folder_shared"; title: "Wspólny prefiks dla wszystkich programów"; Toggle { checked: Store.wineSharedPrefix; onToggled: Store.set("wineSharedPrefix", !Store.wineSharedPrefix) } }
                    SettingRow {
                        icon: "format_size"; title: "Skalowanie DPI w Wine"
                        Segmented { options: [["96", "100%"], ["120", "125%"], ["144", "150%"], ["192", "200%"]]; value: String(Store.wineDpi); onPicked: v => Store.set("wineDpi", parseInt(v)) }
                    }
                    SettingRow {
                        icon: "upload_file"; title: "Zainstaluj plik z dysku"
                        subtitle: ".exe, .msi, AppImage, .deb, .rpm, .pkg.tar.zst, .flatpak, .zip/.tar/.7z"
                        Btn { kind: "tonal"; icon: "folder_open"; text: "Wybierz…"; onClicked: Store.pickFile() }
                    }
                }
            }

            // ============ 7: Kopia zapasowa, Diagnostyka i Skróty
            Column {
                visible: sv.tab === 7
                width: parent.width; spacing: 14
                Card {
                    title: "Kopia zapasowa listy pakietów i ustawień"
                    SettingRow {
                        icon: "tune"; title: "Dołącz ustawienia KStore do kopii JSON"
                        Toggle { checked: Store.backupIncludeSettings; onToggled: Store.set("backupIncludeSettings", !Store.backupIncludeSettings) }
                    }
                    SettingRow {
                        icon: "save"; title: "Eksportuj kopię"
                        subtitle: Store.backupInfo?.counts
                            ? ("Zapisano: " + Store.backupInfo.counts.arch + " " + Store.nativeShort + (Store.supportsAUR ? (" · " + Store.backupInfo.counts.aur + " AUR") : "") + " · " + Store.backupInfo.counts.flatpak + " Flatpak")
                            : "Zapisuje listę pakietów w ~/.config/kstore/backup-*.json"
                        Btn { kind: "tonal"; icon: "download"; text: "Eksportuj"; busy: Store.backupLoading; onClicked: Store.exportBackup() }
                    }
                    SettingRow {
                        icon: "restore"; title: "Wczytaj i przywróć"
                        subtitle: Store.backupInfo?.missing !== undefined
                            ? "Brakuje teraz " + Store.backupInfo.missing.length + " z " + Store.backupInfo.total + " pakietów"
                            : "Wybierz plik backup-*.json"
                        Row {
                            spacing: 8
                            Btn { visible: !!(Store.backupInfo?.hasSettings); kind: "outlined"; icon: "tune"; text: "Przywróć ustawienia"; onClicked: Store.applyBackupSettings() }
                            Btn { visible: (Store.backupInfo?.missing?.length ?? 0) > 0; kind: "filled"; icon: "install_desktop"; text: "Doinstaluj (" + (Store.backupInfo?.missing?.length ?? 0) + ")"; onClicked: Store.installBackupMissing() }
                            Btn { kind: "outlined"; icon: "folder_open"; text: "Wczytaj…"; busy: Store.backupLoading; onClicked: Store.importBackup() }
                        }
                    }
                }
                Card {
                    title: "Diagnostyka backendu Go"
                    SettingRow {
                        icon: "memory"; title: "KStore " + Store.version + " (backend: Go)"
                        subtitle: Store.diagnostics
                            ? ((Store.diagnostics.distro?.prettyName ?? "Linux") + " · " + (Store.diagnostics.distro?.nativeLabel ?? Store.nativeLabel) + " · " + Store.diagnostics.goVersion + " · " + Store.catalog.length + " pozycji")
                            : "Ładuję diagnostykę…"
                        Row {
                            spacing: 8
                            Btn { kind: "outlined"; icon: "refresh"; text: "Odśwież"; busy: Store.diagnosticsLoading; onClicked: Store.loadDiagnostics() }
                            Btn { kind: "outlined"; icon: "content_copy"; text: "Kopiuj"; onClicked: Store.copyText(JSON.stringify(Store.diagnostics ?? {}, null, 2)) }
                            Btn { kind: "tonal"; icon: "settings_backup_restore"; text: "Domyślne"; onClicked: Store.resetSettings() }
                            Btn { kind: "outlined"; icon: "restart_alt"; text: "Restart"; onClicked: Store.restartApp() }
                        }
                    }
                    Flow {
                        width: parent.width; spacing: 8
                        Repeater {
                            model: Store.diagnostics?.tools ?? []
                            Rectangle {
                                required property var modelData
                                width: Math.min(parent.width, toolRow.implicitWidth + 20)
                                height: 32; radius: Store.r(8); color: Store.colLayer2
                                Row {
                                    id: toolRow
                                    anchors.centerIn: parent; spacing: 6
                                    Rectangle { width: 7; height: 7; radius: 3.5; anchors.verticalCenter: parent.verticalCenter; color: parent.parent.modelData.ok ? Store.colPrimary : Store.colError }
                                    SText {
                                        text: parent.parent.modelData.name + (parent.parent.modelData.version ? " · " + parent.parent.modelData.version.slice(0, 32) : "")
                                        font.pixelSize: Store.sp(11); color: Store.colOnSurfaceVariant
                                    }
                                }
                            }
                        }
                    }
                }
                Card {
                    title: "Skróty klawiszowe"
                    Repeater {
                        model: [
                            ["Ctrl + F / Ctrl + K", "Szukaj"],
                            ["Ctrl + 1…7", "Przełącz zakładki (Odkrywaj → Ustawienia)"],
                            ["Ctrl + R", "Wymuś pełne odświeżenie"],
                            ["Ctrl + H", "Ukryj okno do tła"],
                            ["Ctrl + B", "Zwiń / rozwiń pasek boczny"],
                            ["Ctrl + D", "Panel pobierania"],
                            ["Ctrl + ,", "Ustawienia"],
                            ["Esc", "Wróć / zamknij"],
                            ["Ctrl + Q", "Zakończ KStore całkowicie"]
                        ]
                        SettingRow {
                            id: krow
                            required property var modelData
                            icon: "keyboard"; title: modelData[1]
                            Rectangle {
                                width: kt.implicitWidth + 18; height: 28; radius: Store.r(8); color: Store.colLayer2
                                SText { id: kt; anchors.centerIn: parent; text: krow.modelData[0]; font.pixelSize: Store.sp(11); font.weight: Font.DemiBold }
                            }
                        }
                    }
                }
            }
        }
    }
}
