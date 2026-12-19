// Ustawienia KStore – zakładki po lewej, karty z opcjami po prawej (zapis: settings.json)
import QtQuick
import QtQuick.Controls

Item {
    id: sv
    property int tab: 0
    readonly property var swatches: ["#6750a4", "#3d6ff0", "#0288d1", "#00897b", "#2e7d32", "#9e9d24",
        "#f9a825", "#ef6c00", "#d32f2f", "#c2185b", "#8e24aa", "#6d4c41", "#546e7a"]
    readonly property var tabsModel: [["palette", "Wygląd", "Kolory, styl szkła, poświata"], ["dashboard", "Układ", "Okno, karuzela, karty, pasek"],
        ["hub", "Źródła", "Kolejność i włączanie źródeł"], ["download", "Aktualizacje", "KStore auto-update i pobieranie"], ["info", "Kopia i Info", "Backup, ścieżki, skróty"], ["window", "Wine i pliki", "Programy Windows (.exe)"]]

    // ---------- zakładki
    Column {
        id: tabCol
        anchors { left: parent.left; top: parent.top; leftMargin: 24 }
        width: 250
        spacing: 6
        SText { text: "Ustawienia"; font.pixelSize: 28; font.weight: Font.Bold; bottomPadding: 12 }
        Repeater {
            model: sv.tabsModel
            Rectangle {
                id: tb
                required property var modelData
                required property int index
                readonly property bool active: sv.tab === index
                width: tabCol.width
                height: 62
                radius: Store.r(20)
                color: active ? Store.colSecondaryContainer : tma.containsMouse ? Store.colLayer2 : "transparent"
                Behavior on color { ColorAnimation { duration: Store.dur(180) } }
                Rectangle {
                    id: tic
                    anchors { left: parent.left; leftMargin: 12; verticalCenter: parent.verticalCenter }
                    width: 40; height: 40; radius: Store.r(13)
                    color: tb.active ? Store.colPrimary : Store.colLayer3
                    MIcon { anchors.centerIn: parent; text: tb.modelData[0]; fill: tb.active ? 1 : 0; color: tb.active ? Store.colOnPrimary : Store.colOnSurfaceVariant }
                }
                Column {
                    anchors { left: tic.right; leftMargin: 12; right: parent.right; rightMargin: 8; verticalCenter: parent.verticalCenter }
                    SText { text: tb.modelData[1]; font.pixelSize: 15; font.weight: Font.DemiBold; color: tb.active ? Store.colOnSecondaryContainer : Store.colOnSurface }
                    SText { width: parent.width; text: tb.modelData[2]; font.pixelSize: 11; color: tb.active ? Store.colOnSecondaryContainer : Store.colSubtext; elide: Text.ElideRight; opacity: 0.85 }
                }
                MouseArea { id: tma; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: { sv.tab = tb.index; f.contentY = 0; } }
            }
        }
    }

    // ---------- zawartość
    Flickable {
        id: f
        anchors { left: tabCol.right; leftMargin: 24; right: parent.right; rightMargin: 24; top: parent.top; bottom: parent.bottom }
        contentHeight: col.implicitHeight + 60
        clip: true
        boundsBehavior: Flickable.StopAtBounds
        ScrollBar.vertical: ScrollBar {}
        Column {
            id: col
            width: Math.min(f.width, 860)
            spacing: 16
            opacity: 1
            // przejście przy zmianie zakładki
            property int shownTab: sv.tab
            onShownTabChanged: { opacity = 0; fadeIn.restart(); }
            NumberAnimation on opacity { id: fadeIn; to: 1; duration: Store.dur(250); running: false }
                Column {
                    visible: sv.tab === 0
                    width: parent.width
                    spacing: 16
                    Card {
                        title: "Kolory"
                        SettingRow {
                            icon: "palette"
                            title: "Źródło kolorów"
                            subtitle: "Z tapety – zmieniają się razem z motywem end4-pC"
                            Segmented {
                                options: [["wallpaper", "Z tapety", "wallpaper"], ["accent", "Własny akcent", "colorize"]]
                                value: Store.themeSource
                                onPicked: v => Store.set("themeSource", v)
                            }
                        }
                        Flow {
                            width: parent.width
                            spacing: 8
                            leftPadding: 40
                            bottomPadding: 4
                            Repeater {
                                model: Store.colorPresets
                                Chip {
                                    required property var modelData
                                    text: modelData[1]
                                    icon: "circle"
                                    checked: Store.themeSource === "accent" && Store.accent.toLowerCase() === modelData[2]
                                    onClicked: Store.applyPreset(modelData[2])
                                }
                            }
                        }
                        Flow {
                            visible: Store.themeSource === "accent"
                            width: parent.width
                            spacing: 10
                            leftPadding: 40
                            bottomPadding: 6
                            Repeater {
                                model: sv.swatches
                                Rectangle {
                                    required property string modelData
                                    readonly property bool sel: Store.accent.toLowerCase() === modelData
                                    width: 40
                                    height: 40
                                    radius: sel ? Store.r(12) : 20
                                    color: modelData
                                    border.width: sel ? 3 : 0
                                    border.color: Store.colOnSurface
                                    Behavior on radius { NumberAnimation { duration: Store.dur(250) } }
                                    MIcon { anchors.centerIn: parent; visible: parent.sel; text: "check"; color: "white"; size: 20 }
                                    MouseArea { anchors.fill: parent; cursorShape: Qt.PointingHandCursor; onClicked: Store.set("accent", parent.modelData) }
                                }
                            }
                            Rectangle {
                                width: 120
                                height: 40
                                radius: 20
                                color: Store.colLayer2
                                TextField {
                                    anchors { fill: parent; leftMargin: 14; rightMargin: 10 }
                                    background: null
                                    verticalAlignment: TextInput.AlignVCenter
                                    text: Store.accent
                                    color: Store.colOnSurface
                                    font.family: Store.fontMain
                                    font.pixelSize: 14
                                    onAccepted: if (/^#[0-9a-fA-F]{6}$/.test(text)) Store.set("accent", text.toLowerCase())
                                }
                            }
                        }
                        SettingRow {
                            icon: "contrast"
                            title: "Tryb"
                            subtitle: "„Jak powłoka” używa trybu jasnego/ciemnego z end4-pC"
                            Segmented {
                                options: [["auto", "Jak powłoka", "routine"], ["dark", "Ciemny", "dark_mode"], ["light", "Jasny", "light_mode"]]
                                value: Store.mode
                                onPicked: v => Store.set("mode", v)
                            }
                        }
                    }
                    Card {
                        title: "Styl powierzchni i efekty (7.1)"
                        SettingRow {
                            icon: "layers"
                            title: "Styl paneli i kart"
                            subtitle: "Glass dodaje półprzezroczystą głębię, Tonal używa warstw Material 3, Solid jest w pełni kryjący"
                            Segmented {
                                options: [["glass", "Glass", "blur_on"], ["tonal", "Tonal", "layers"], ["solid", "Solid", "crop_square"]]
                                value: Store.bgStyle
                                onPicked: v => Store.set("bgStyle", v)
                            }
                        }
                        SettingRow {
                            icon: "tab"
                            title: "Styl zakładek na górnym pasku"
                            subtitle: "Wybierz wygląd aktywnej zakładki: pigułka, podkreślenie lub miękkie tło"
                            Segmented {
                                options: [["pill", "Pill"], ["underline", "Linia"], ["soft", "Soft"]]
                                value: Store.tabStyle
                                onPicked: v => Store.set("tabStyle", v)
                            }
                        }
                        SettingRow {
                            icon: "gradient"
                            title: "Gradient ambientowy okna"
                            subtitle: "Subtelna poświata kolorów motywu w rogach tła"
                            Toggle { checked: Store.windowGradient; onToggled: Store.set("windowGradient", !Store.windowGradient) }
                        }
                        SettingRow {
                            icon: "palette"
                            title: "Tint źródła na kartach"
                            subtitle: "Po najechaniu na kartę ramka przybiera kolor źródła (Arch / AUR / Flatpak / GitHub)"
                            Toggle { checked: Store.cardSourceTint; onToggled: Store.set("cardSourceTint", !Store.cardSourceTint) }
                        }
                        SettingRow {
                            icon: "border_style"
                            title: "Szklane obramowania"
                            subtitle: "Delikatna ramka wokół paneli, paska zakładek i kart"
                            Toggle { checked: Store.glassBorders; onToggled: Store.set("glassBorders", !Store.glassBorders) }
                        }
                        SettingRow {
                            icon: "flare"
                            title: "Poświata akcentu na kartach"
                            subtitle: "Subtelny blask w kolorze motywu po najechaniu na kartę"
                            Toggle { checked: Store.accentGlow; onToggled: Store.set("accentGlow", !Store.accentGlow) }
                        }
                        SettingRow {
                            icon: "animation"
                            title: "Animacje interfejsu"
                            subtitle: "Płynne przejścia stron, kart i karuzeli"
                            Toggle { checked: Store.animations; onToggled: Store.set("animations", !Store.animations) }
                        }
                    }
                    Card {
                        title: "Przezroczystość"
                        SettingRow {
                            icon: "blur_on"
                            title: "Jak w powłoce"
                            subtitle: "Bierze ustawienie przezroczystości z end4-pC"
                            Toggle { checked: Store.followShellTransparency; onToggled: Store.set("followShellTransparency", !Store.followShellTransparency) }
                        }
                        SettingRow {
                            visible: !Store.followShellTransparency
                            icon: "opacity"
                            title: "Przezroczystość tła"
                            subtitle: Math.round(Store.transparency * 100) + "%"
                            MSlider {
                                from: 0; to: 0.6; stepSize: 0.01
                                value: Store.transparency
                                onMoved: Store.set("transparency", value)
                            }
                        }
                    }
                }
                Column {
                    visible: sv.tab === 1
                    width: parent.width
                    spacing: 16
                    Card {
                        title: "Okno i nawigacja"
                        SettingRow {
                            icon: "left_panel_close"
                            title: "Zwinięty pasek boczny"
                            subtitle: "Same ikony – więcej miejsca na aplikacje (Ctrl+B)"
                            Toggle { checked: Store.sidebarCollapsed; onToggled: Store.set("sidebarCollapsed", !Store.sidebarCollapsed) }
                        }
                        SettingRow {
                            icon: "tab"
                            title: "Zakładki na środku paska"
                            subtitle: "Wyłączone – zakładki zaraz obok logo"
                            Toggle { checked: Store.tabsCentered; onToggled: Store.set("tabsCentered", !Store.tabsCentered) }
                        }
                        SettingRow {
                            icon: "bottom_panel_open"
                            title: "Dolny pasek stanu"
                            subtitle: "Pokazuje status Arch/AUR/Flatpak/Wine, postęp i nową wersję KStore"
                            Toggle { checked: Store.showStatusBar; onToggled: Store.set("showStatusBar", !Store.showStatusBar) }
                        }
                        SettingRow {
                            icon: "home"
                            title: "Strona startowa"
                            subtitle: "Który widok otwiera się po uruchomieniu KStore"
                            Segmented {
                                options: [["home", "Odkrywaj"], ["catalog", "Katalog"], ["collections", "Zestawy"], ["updates", "Aktualizacje"]]
                                value: Store.defaultStartPage
                                onPicked: v => Store.set("defaultStartPage", v)
                            }
                        }
                        SettingRow {
                            icon: "favorite"
                            title: "Szybkie serduszko na kartach"
                            subtitle: "Pokazuje przycisk ulubionych po najechaniu kursorem"
                            Toggle { checked: Store.showQuickActions; onToggled: Store.set("showQuickActions", !Store.showQuickActions) }
                        }
                        SettingRow {
                            icon: "verified"
                            title: "Odznaki i głosy AUR na kartach"
                            subtitle: "Wyświetla gwiazdki GitHub, głosy AUR i ikonę weryfikacji"
                            Toggle { checked: Store.showCardVotes; onToggled: Store.set("showCardVotes", !Store.showCardVotes) }
                        }
                        SettingRow {
                            icon: "check_circle"
                            title: "Kropka zainstalowanej aplikacji"
                            subtitle: "Pokazuje mały znacznik obok nazwy aplikacji już zainstalowanej"
                            Toggle { checked: Store.showInstalledBadge; onToggled: Store.set("showInstalledBadge", !Store.showInstalledBadge) }
                        }
                        SettingRow {
                            icon: "keyboard"
                            title: "Podpowiedź Ctrl+K w wyszukiwarce"
                            subtitle: "Wyświetla mały skrót klawiszowy w pustym polu wyszukiwania"
                            Toggle { checked: Store.showSearchShortcut; onToggled: Store.set("showSearchShortcut", !Store.showSearchShortcut) }
                        }
                    }
                    Card {
                        title: "Strona główna"
                        SettingRow {
                            icon: "view_carousel"
                            title: "Karuzela polecanych"
                            subtitle: "Duże banery z popularnymi aplikacjami z Flathub"
                            Toggle { checked: Store.showHero; onToggled: Store.set("showHero", !Store.showHero) }
                        }
                        SettingRow {
                            visible: Store.showHero
                            icon: "aspect_ratio"
                            title: "Rozmiar banera polecanych"
                            subtitle: "Pełny baner kinowy albo kompaktowy pasek"
                            Segmented {
                                options: [["banner", "Pełny"], ["compact", "Kompaktowy"]]
                                value: Store.heroStyle
                                onPicked: v => Store.set("heroStyle", v)
                            }
                        }
                        SettingRow {
                            visible: Store.showHero
                            icon: "play_circle"
                            title: "Autoodtwarzanie karuzeli"
                            subtitle: "Automatyczna zmiana slajdu co wybrany czas (pauza pod kursorem)"
                            Segmented {
                                options: [["0", "Wył."], ["4", "4 s"], ["6", "6 s"], ["10", "10 s"]]
                                value: Store.heroAutoPlay ? String(Store.heroInterval) : "0"
                                onPicked: v => {
                                    const n = parseInt(v);
                                    Store.set("heroAutoPlay", n > 0);
                                    Store.set("heroInterval", n);
                                }
                            }
                        }
                        SText { text: "Półki"; font.pixelSize: 14; font.weight: Font.DemiBold; color: Store.colOnSurfaceVariant; topPadding: 6 }
                        Flow {
                            width: parent.width
                            spacing: 8
                            Repeater {
                                model: [["popular","Popularne"],["games","Gry"],["graphics","Grafika"],["multimedia","Muzyka i wideo"],["internet","Internet"],["development","Programowanie"],["office","Biuro"],["utility","Narzędzia"],["aur","AUR"],["github","GitHub"],["appimage","AppImage"]]
                                Chip {
                                    required property var modelData
                                    text: modelData[1]
                                    icon: "shelves"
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
                            Card {
                        title: "Układ"
                        SettingRow {
                            icon: "grid_view"
                            title: "Gęstość siatki"
                            subtitle: "Odstępy i szerokość kart"
                            Segmented {
                                options: [["compact", "Ciasna"], ["normal", "Normalna"], ["comfortable", "Luźna"]]
                                value: Store.density
                                onPicked: v => Store.set("density", v)
                            }
                        }
                        SettingRow {
                            icon: "aspect_ratio"
                            title: "Rozmiar kart"
                            Segmented {
                                options: [["small", "Małe", "view_list"], ["medium", "Średnie", "view_agenda"], ["large", "Duże", "view_module"]]
                                value: Store.cardSize
                                onPicked: v => Store.set("cardSize", v)
                            }
                        }
                        SettingRow {
                            icon: "rounded_corner"
                            title: "Zaokrąglenie rogów"
                            subtitle: Math.round(Store.roundingScale * 100) + "%"
                            MSlider {
                                from: 0.3; to: 1.6; stepSize: 0.05
                                value: Store.roundingScale
                                onMoved: Store.set("roundingScale", value)
                            }
                        }
                        SettingRow {
                            icon: "animation"
                            title: "Animacje"
                            subtitle: "Otwieranie okna, karty, przejścia"
                            Toggle { checked: Store.animations; onToggled: Store.set("animations", !Store.animations) }
                        }
                    }
                }
                Column {
                    visible: sv.tab === 2
                    width: parent.width
                    spacing: 16
                    Card {
                        title: "Preferowane źródło"
                        SText {
                            width: parent.width
                            text: "Gdy aplikacja jest w kilku miejscach, przycisk „Zainstaluj” wybiera pierwsze źródło z tej listy (inne wybierzesz w szczegółach aplikacji)."
                            color: Store.colSubtext
                            font.pixelSize: 13
                            wrapMode: Text.WordWrap
                            bottomPadding: 6
                        }
                        Repeater {
                            model: Store.preferredSources
                            Rectangle {
                                id: prow
                                required property string modelData
                                required property int index
                                width: parent.width
                                height: 50
                                radius: Store.r(14)
                                color: Store.colLayer2
                                Row {
                                    anchors { left: parent.left; leftMargin: 12; verticalCenter: parent.verticalCenter }
                                    spacing: 12
                                    SText { text: (prow.index + 1) + "."; font.pixelSize: 15; font.weight: Font.Bold; color: Store.colPrimary; anchors.verticalCenter: parent.verticalCenter }
                                    SourceBadge { source: prow.modelData; anchors.verticalCenter: parent.verticalCenter }
                                    SText { text: Store.sourceInfo[prow.modelData]?.label ?? prow.modelData; anchors.verticalCenter: parent.verticalCenter }
                                }
                                Row {
                                    anchors { right: parent.right; rightMargin: 6; verticalCenter: parent.verticalCenter }
                                    Btn {
                                        kind: "text"; icon: "arrow_upward"; pad: 8
                                        enabledState: prow.index > 0
                                        onClicked: {
                                            const l = Store.preferredSources.slice();
                                            l.splice(prow.index - 1, 0, l.splice(prow.index, 1)[0]);
                                            Store.set("preferredSources", l);
                                        }
                                    }
                                    Btn {
                                        kind: "text"; icon: "arrow_downward"; pad: 8
                                        enabledState: prow.index < Store.preferredSources.length - 1
                                        onClicked: {
                                            const l = Store.preferredSources.slice();
                                            l.splice(prow.index + 1, 0, l.splice(prow.index, 1)[0]);
                                            Store.set("preferredSources", l);
                                        }
                                    }
                                }
                            }
                        }
                    }
                            Card {
                        title: "Źródła aplikacji"
                        Repeater {
                            model: Store.sourceOrder
                            SettingRow {
                                id: srow
                                required property string modelData
                                icon: Store.sourceInfo[modelData].icon
                                title: Store.sourceInfo[modelData].label
                                subtitle: modelData === "arch" ? "Oficjalne repozytoria (pacman, przez okno polkit)"
                                    : modelData === "aur" ? "Pakiety społeczności – budowane przez yay/paru w tle"
                                    : modelData === "flatpak" ? (Store.status.flatpak ? "Flathub, instalacja dla użytkownika (bez hasła)" : "Flatpak nie jest zainstalowany")
                                    : modelData === "github" ? "Najnowsze wydania z GitHuba (AppImage albo .deb przez debtap)"
                                    : "Katalog AppImageHub, pliki w ~/Applications" + (Store.status.fuse2 ? "" : " · brak fuse2: starsze AppImage rozpakują się przy starcie")
                                Row {
                                    spacing: 10
                                    Btn {
                                        visible: srow.modelData === "flatpak" && !Store.status.flatpak
                                        kind: "tonal"; icon: "download"; text: "Zainstaluj Flatpak"
                                        busy: Store.taskFor({ source: "system", id: "flatpak" }) !== null
                                        onClicked: Store.enqueue("flatpak", { source: "system", id: "flatpak", name: "flatpak" })
                                    }
                                    Btn {
                                        visible: srow.modelData === "appimage" && !Store.status.fuse2
                                        kind: "tonal"; icon: "download"; text: "Zainstaluj fuse2"
                                        busy: Store.taskFor({ source: "system", id: "fuse2" }) !== null
                                        onClicked: Store.enqueue("fuse2", { source: "system", id: "fuse2", name: "fuse2" })
                                    }
                                    Toggle {
                                        anchors.verticalCenter: parent.verticalCenter
                                        checked: Store.sources[srow.modelData]
                                        onToggled: Store.toggleSource(srow.modelData)
                                    }
                                }
                            }
                        }
                    }
                }
                Column {
                    visible: sv.tab === 3
                    width: parent.width
                    spacing: 16
                    Card {
                        title: "Aktualizacje samego KStore (Auto-Update)"
                        SettingRow {
                            icon: "system_update"
                            title: Store.selfUpdatedNeedsRestart
                                ? "Zaktualizowano – wymagany restart"
                                : (Store.selfUpdate?.hasUpdate
                                    ? "Dostępna nowa wersja: " + Store.selfUpdate.latest
                                    : "Masz wersję " + Store.version)
                            subtitle: Store.selfUpdate?.notes
                                ? Store.selfUpdate.notes.split("\n")[0]
                                : "Sprawdza GitHub Releases i weryfikuje SHA-256 przed instalacją"
                            Row {
                                spacing: 8
                                Btn {
                                    kind: "outlined"; icon: "refresh"; text: "Sprawdź"
                                    busy: Store.selfChecking
                                    onClicked: Store.checkSelfUpdate(true)
                                }
                                Btn {
                                    visible: Store.selfUpdate?.hasUpdate ?? false
                                    kind: "filled"; icon: "download"; text: "Zaktualizuj"
                                    onClicked: Store.installSelfUpdate()
                                }
                                Btn {
                                    visible: Store.selfUpdatedNeedsRestart
                                    kind: "filled"; icon: "restart_alt"; text: "Restart"
                                    onClicked: Store.restartApp()
                                }
                            }
                        }
                        SettingRow {
                            icon: "schedule"
                            title: "Automatyczne sprawdzanie nowych wersji KStore"
                            subtitle: "Sprawdza GitHub przy uruchomieniu i okresowo w tle"
                            Toggle { checked: Store.selfAutoCheck; onToggled: Store.set("selfAutoCheck", !Store.selfAutoCheck) }
                        }
                        SettingRow {
                            icon: "auto_mode"
                            title: "Automatycznie instaluj aktualizacje KStore"
                            subtitle: "Po wykryciu nowej wersji pobierze pakiet, zweryfikuje SHA-256 i uruchomi okno hasła"
                            Toggle { checked: Store.selfAutoUpdate; onToggled: Store.set("selfAutoUpdate", !Store.selfAutoUpdate) }
                        }
                        SettingRow {
                            visible: Store.selfAutoCheck
                            icon: "timer"
                            title: "Interwał sprawdzania KStore"
                            subtitle: "Jak często szukać nowej wersji w tle"
                            Segmented {
                                options: [["1", "1 h"], ["6", "6 h"], ["12", "12 h"], ["24", "24 h"]]
                                value: String(Store.selfCheckHours)
                                onPicked: v => Store.set("selfCheckHours", parseInt(v))
                            }
                        }
                    }
                    Card {
                        title: "Pobieranie"
                        SettingRow {
                            icon: "notifications"
                            title: "Powiadomienia systemowe"
                            subtitle: "Postęp i zakończenie instalacji w powiadomieniach end4-pC"
                            Toggle { checked: Store.desktopNotifications; onToggled: Store.set("desktopNotifications", !Store.desktopNotifications) }
                        }
                        SettingRow {
                            icon: "history"
                            title: "Historia pobierania"
                            subtitle: "Zakończone zadania w panelu pobierania"
                            Btn { kind: "tonal"; icon: "delete_sweep"; text: "Wyczyść"; onClicked: Store.clearFinished() }
                        }
                    }
                    Card {
                        title: "Aktualizacje"
                        SettingRow {
                            icon: "update"
                            title: "Sprawdzaj przy uruchomieniu"
                            subtitle: "Licznik aktualizacji pojawi się na zakładce „Aktualizacje”"
                            Toggle { checked: Store.checkUpdatesOnStart; onToggled: Store.set("checkUpdatesOnStart", !Store.checkUpdatesOnStart) }
                        }
                        SettingRow {
                            icon: "autorenew"
                            title: "Automatyczne aktualizacje"
                            subtitle: "Flatpak, AppImage i GitHub aktualizują się same w tle"
                            Segmented {
                                options: [["off", "Wyłączone"], ["start", "Przy starcie"], ["6h", "Co 6 h"], ["24h", "Raz dziennie"]]
                                value: Store.autoUpdate
                                onPicked: v => Store.set("autoUpdate", v)
                            }
                        }
                        SettingRow {
                            visible: Store.autoUpdate !== "off"
                            icon: "admin_panel_settings"
                            title: "Także system (pacman + AUR)"
                            subtitle: "Wymaga wpisania hasła w oknie przy każdej aktualizacji"
                            Toggle { checked: Store.autoUpdateSystem; onToggled: Store.set("autoUpdateSystem", !Store.autoUpdateSystem) }
                        }
                        SettingRow {
                            icon: "refresh"
                            title: "Sprawdź teraz"
                            Btn { kind: "tonal"; icon: "sync"; text: "Sprawdź"; busy: Store.anyUpdatesLoading; onClicked: Store.checkUpdates() }
                        }
                    }
                    Card {
                        title: "Pamięć podręczna"
                        SettingRow {
                            icon: "cached"
                            title: "Odśwież katalog"
                            subtitle: "Pobiera od nowa listy Flathub, AppImageHub, GitHub, AUR i gry (~15 s)"
                            Btn { kind: "tonal"; icon: "restart_alt"; text: "Odśwież"; busy: Store.catalogLoading; onClicked: Store.clearCache() }
                        }
                    }
                }
                Column {
                    visible: sv.tab === 4
                    width: parent.width
                    spacing: 16
                    Card {
                        title: "Kopia zapasowa listy aplikacji"
                        SettingRow {
                            icon: "save"
                            title: "Eksportuj zainstalowane pakiety"
                            subtitle: Store.backupInfo?.counts
                                ? "Zapisano: " + Store.backupInfo.counts.arch + " Arch · " + Store.backupInfo.counts.aur + " AUR · " + Store.backupInfo.counts.flatpak + " Flatpak (" + Store.backupInfo.path.replace(Store.home, "~") + ")"
                                : "Zapisuje listę pakietów Arch, AUR, Flatpak i AppImage do pliku JSON w ~/.config/kstore"
                            Btn { kind: "tonal"; icon: "download"; text: "Eksportuj"; busy: Store.backupLoading; onClicked: Store.exportBackup() }
                        }
                        SettingRow {
                            icon: "restore"
                            title: "Wczytaj i przywróć z kopii"
                            subtitle: Store.backupInfo?.missing !== undefined
                                ? "W kopii brakuje teraz " + Store.backupInfo.missing.length + " z " + Store.backupInfo.total + " pakietów"
                                : "Wybierz plik backup-*.json, aby sprawdzić i doinstalować brakujące aplikacje"
                            Row {
                                spacing: 8
                                Btn {
                                    visible: (Store.backupInfo?.missing?.length ?? 0) > 0
                                    kind: "filled"; icon: "install_desktop"; text: "Doinstaluj (" + (Store.backupInfo?.missing?.length ?? 0) + ")"
                                    onClicked: Store.installBackupMissing()
                                }
                                Btn { kind: "outlined"; icon: "folder_open"; text: "Wczytaj…"; busy: Store.backupLoading; onClicked: Store.importBackup() }
                            }
                        }
                    }
                    Card {
                        title: "KStore"
                        SettingRow {
                            icon: "storefront"
                            title: "Wersja " + Store.version
                            subtitle: Store.catalog.length + " pozycji w katalogu, " + Store.apps.length + " aplikacji po scaleniu źródeł"
                            Row {
                                spacing: 8
                                Btn { kind: "outlined"; icon: "restart_alt"; text: "Restart"; onClicked: Store.restartApp() }
                                Btn { kind: "tonal"; icon: "settings_backup_restore"; text: "Domyślne"; onClicked: Store.resetSettings() }
                            }
                        }
                        SettingRow { icon: "folder"; title: "Pliki programu"; subtitle: Store.dir.replace(Store.home, "~") }
                        SettingRow { icon: "tune"; title: "Ustawienia"; subtitle: Store.settingsPath.replace(Store.home, "~") }
                        SettingRow { icon: "rocket_launch"; title: "AppImage"; subtitle: "~/Applications (wpisy w menu: ~/.local/share/applications/kstore-*.desktop)" }
                        SettingRow { icon: "database"; title: "Pamięć podręczna i kolejka"; subtitle: "~/.cache/kstore" }
                    }
                    Card {
                        title: "Skróty klawiszowe"
                        Repeater {
                            model: [
                                ["Super + Shift + I", "Otwórz KStore"],
                                ["Ctrl + F / Ctrl + K", "Szukaj"],
                                ["Ctrl + 1…7", "Przełącz zakładki (Odkrywaj → Ustawienia)"],
                                ["Ctrl + R", "Sprawdź aktualizacje i status"],
                                ["Ctrl + ,", "Ustawienia"],
                                ["Ctrl + B", "Zwiń / rozwiń pasek boczny"],
                                ["Ctrl + D", "Panel pobierania"],
                                ["Esc", "Wróć / zamknij"],
                                ["Ctrl + Q", "Zamknij KStore"]
                            ]
                            SettingRow {
                                id: krow
                                required property var modelData
                                icon: "keyboard"
                                title: modelData[1]
                                Rectangle {
                                    width: kt.implicitWidth + 20; height: 30; radius: 10
                                    color: Store.colLayer2
                                    SText { id: kt; anchors.centerIn: parent; text: krow.modelData[0]; font.pixelSize: 12; font.weight: Font.DemiBold }
                                }
                            }
                        }
                    }
                }
                Column {
                    visible: sv.tab === 5
                    width: parent.width
                    spacing: 16
                    Card {
                        title: "Wine"
                        SettingRow {
                            icon: "window"
                            title: "Wine"
                            subtitle: Store.status.wine === false ? "Nie jest zainstalowany" : "Programy .exe i .msi przez Wine (prefiksy w ~/.local/share/kstore/wine)"
                        }
                        SettingRow {
                            icon: "extension"
                            title: "Dodatki Wine"
                            subtitle: "wine-mono (.NET), wine-gecko (strony HTML w programach), winetricks"
                            Btn { kind: "tonal"; icon: "download"; text: "Zainstaluj"
                                busy: Store.taskFor({ source: "system", id: "wineextras" }) !== null
                                onClicked: Store.enqueue("wineextras", { source: "system", id: "wineextras", name: "dodatki Wine" }) }
                        }
                        SettingRow {
                            icon: "folder_shared"
                            title: "Wspólny prefiks dla wszystkich programów"
                            subtitle: "Wyłączone: każdy program ma własny, odizolowany prefiks (bezpieczniej, łatwiej usunąć)"
                            Toggle { checked: Store.wineSharedPrefix; onToggled: Store.set("wineSharedPrefix", !Store.wineSharedPrefix) }
                        }
                        SettingRow {
                            icon: "format_size"
                            title: "Skalowanie programów Windows"
                            subtitle: "DPI ustawiane przy instalacji"
                            Segmented {
                                options: [["96", "100%"], ["120", "125%"], ["144", "150%"], ["192", "200%"]]
                                value: String(Store.wineDpi)
                                onPicked: v => Store.set("wineDpi", parseInt(v))
                            }
                        }
                    }
                    Card {
                        title: "Instalacja z pliku"
                        SettingRow {
                            icon: "upload_file"
                            title: "Obsługiwane formaty"
                            subtitle: ".exe .msi (Wine) · AppImage · .deb · .rpm · .pkg.tar.zst · .flatpak/.flatpakref · .zip/.tar.gz/.7z (Linux i Windows)"
                        }
                        SettingRow {
                            icon: "drag_pan"
                            title: "Przeciągnij i upuść"
                            subtitle: "Upuść plik w dowolnym miejscu okna KStore, żeby go zainstalować"
                            Btn { kind: "tonal"; icon: "folder_open"; text: "Wybierz plik…"; onClicked: Store.pickFile() }
                        }
                    }
                }
        }
    }
}
