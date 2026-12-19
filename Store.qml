pragma Singleton
pragma ComponentBehavior: Bound
// Stan sklepu KStore 7.3: ustawienia, motyw, dane z backendu Go (kstore-backend), kolejka i tryb w tle.
import QtQuick
import Quickshell
import Quickshell.Io

Singleton {
    id: s

    readonly property string version: "7.4.0"
    readonly property string home: Quickshell.env("HOME")
    readonly property string dir: String(Quickshell.shellDir).replace(/^file:\/\//, "").replace(/\/$/, "")
    readonly property string configHome: Quickshell.env("XDG_CONFIG_HOME") || home + "/.config"
    readonly property string cacheHome: Quickshell.env("XDG_CACHE_HOME") || home + "/.cache"
    readonly property string cacheDir: cacheHome + "/kstore"
    readonly property string backend: dir + "/kstore-backend"
    readonly property string settingsPath: configHome + "/kstore/settings.json"

    // ------------------------------------------------------------ ustawienia
    property string themeSource: "wallpaper"    // wallpaper | accent
    property string accent: "#6750a4"
    property string mode: "auto"                // auto | dark | light
    property string density: "normal"           // compact | normal | comfortable
    property string cardSize: "medium"          // small | medium | large
    property bool followShellTransparency: true
    property real transparency: 0.0             // 0..0.6
    property real roundingScale: 1.0
    property real fontScale: 1.0                // 0.9..1.2 (7.3)
    property bool animations: true
    property string animationSpeed: "normal"    // off | fast | normal | smooth (7.3)
    property string accentStyle: "vivid"        // vivid | muted | outline (7.3)
    property var sources: ({ arch: true, aur: true, flatpak: true, appimage: true, github: true })
    property string catalogSort: "recommended"  // recommended | popular | az
    property var preferredSources: ["arch", "flatpak", "appimage", "aur", "github"]
    // układ
    property bool sidebarCollapsed: false
    property string sidebarWidth: "normal"      // narrow | normal | wide (7.3)
    property bool catalogShowCounts: true       // liczniki na pasku bocznym (7.3)
    property bool tabsCentered: true
    property bool showHero: true
    property var homeShelves: ({})
    property string defaultStartPage: "home"
    property string defaultCatalogSource: ""    // 7.3
    property bool rememberLastPage: false       // 7.3
    property string lastPage: "home"            // 7.3
    // pobieranie, odświeżanie i aktualizacje
    property bool desktopNotifications: true
    property bool checkUpdatesOnStart: true
    property string autoUpdate: "off"           // off | start | 6h | 24h
    property bool autoUpdateSystem: false
    property int autoRefreshMinutes: 15         // 0 | 5 | 15 | 30 | 60 (7.3)
    property bool updatesParallel: true         // (7.3)
    // porządki i bezpieczeństwo (7.3)
    property bool cleanupKeepCache: true        // pacman -Sc zamiast -Scc
    property bool confirmDestructive: true      // potwierdzenie przed usuwaniem
    // kopia zapasowa
    property bool backupIncludeSettings: true   // (7.3)
    // Wine
    property bool wineSharedPrefix: false
    property int wineDpi: 96
    // filtry i ulubione
    property bool hideInstalled: false
    property bool onlyVerified: false
    property var favorites: []
    // wygląd rozszerzony (7.0 / 7.1 / 7.3)
    property string bgStyle: "glass"            // tonal | glass | solid
    property string tabStyle: "pill"            // pill | underline | soft
    property string heroStyle: "banner"         // banner | compact
    property bool windowGradient: true
    property bool cardSourceTint: true
    property bool showSearchShortcut: true
    property bool showInstalledBadge: true
    property bool glassBorders: true
    property bool accentGlow: true
    property bool showStatusBar: true
    property bool showBackendBadge: true        // (7.3)
    property bool showCardVotes: true
    property bool showQuickActions: true
    property bool heroAutoPlay: true
    property int heroInterval: 6
    // działanie w tle i animowana ikona (7.3)
    property bool runInBackground: true
    property string bgOrbMode: "hidden"         // hidden | always | off
    property string bgOrbCorner: "bottom-right" // bottom-right | bottom-left | top-right | top-left
    property string bgOrbAnim: "orbit"          // orbit | pulse | breathe | static
    property string bgOrbSize: "normal"         // compact | normal
    // auto-aktualizacje samego KStore
    property bool selfAutoCheck: true
    property bool selfAutoUpdate: false
    property int selfCheckHours: 6
    property string whatsNewSeen: ""

    property bool settingsLoaded: false
    property bool windowVisible: true
    property bool orbMenuOpen: false

    readonly property var colorPresets: [
        ["violet", "Fiolet", "#6750a4"],
        ["ocean", "Ocean", "#2f6fed"],
        ["emerald", "Szmaragd", "#0f9d76"],
        ["amber", "Bursztyn", "#e08b14"],
        ["rose", "Różany", "#d83b72"],
        ["nord", "Nord", "#5e81ac"],
        ["graphite", "Grafit", "#607080"]
    ]
    function applyPreset(hex) {
        set("themeSource", "accent");
        set("accent", hex);
    }

    readonly property var settingKeys: [
        "themeSource", "accent", "mode", "density", "cardSize",
        "followShellTransparency", "transparency", "roundingScale", "fontScale", "animations", "animationSpeed", "accentStyle",
        "sources", "catalogSort", "hideInstalled", "onlyVerified", "favorites", "preferredSources",
        "sidebarCollapsed", "sidebarWidth", "catalogShowCounts", "tabsCentered", "showHero", "homeShelves",
        "desktopNotifications", "checkUpdatesOnStart", "autoUpdate", "autoUpdateSystem", "autoRefreshMinutes", "updatesParallel",
        "cleanupKeepCache", "confirmDestructive", "backupIncludeSettings",
        "wineSharedPrefix", "wineDpi",
        "bgStyle", "tabStyle", "heroStyle", "windowGradient", "cardSourceTint", "showSearchShortcut", "showInstalledBadge",
        "glassBorders", "accentGlow", "showStatusBar", "showBackendBadge", "showCardVotes", "showQuickActions",
        "heroAutoPlay", "heroInterval", "defaultStartPage", "defaultCatalogSource", "rememberLastPage", "lastPage",
        "runInBackground", "bgOrbMode", "bgOrbCorner", "bgOrbAnim", "bgOrbSize",
        "selfAutoCheck", "selfAutoUpdate", "selfCheckHours", "whatsNewSeen"
    ]

    function resetSettings() {
        set("themeSource", "wallpaper");
        set("accent", "#6750a4");
        set("mode", "auto");
        set("density", "normal");
        set("cardSize", "medium");
        set("followShellTransparency", true);
        set("transparency", 0.0);
        set("roundingScale", 1.0);
        set("fontScale", 1.0);
        set("animations", true);
        set("animationSpeed", "normal");
        set("accentStyle", "vivid");
        set("bgStyle", "glass");
        set("tabStyle", "pill");
        set("heroStyle", "banner");
        set("windowGradient", true);
        set("cardSourceTint", true);
        set("showSearchShortcut", true);
        set("showInstalledBadge", true);
        set("glassBorders", true);
        set("accentGlow", true);
        set("showStatusBar", true);
        set("showBackendBadge", true);
        set("showCardVotes", true);
        set("showQuickActions", true);
        set("heroAutoPlay", true);
        set("heroInterval", 6);
        set("defaultStartPage", "home");
        set("defaultCatalogSource", "");
        set("rememberLastPage", false);
        set("sidebarCollapsed", false);
        set("sidebarWidth", "normal");
        set("catalogShowCounts", true);
        set("tabsCentered", true);
        set("showHero", true);
        set("autoRefreshMinutes", 15);
        set("updatesParallel", true);
        set("cleanupKeepCache", true);
        set("confirmDestructive", true);
        set("backupIncludeSettings", true);
        set("runInBackground", true);
        set("bgOrbMode", "hidden");
        set("bgOrbCorner", "bottom-right");
        set("bgOrbAnim", "orbit");
        set("bgOrbSize", "normal");
        set("selfAutoCheck", true);
        set("selfAutoUpdate", false);
        set("selfCheckHours", 6);
        set("hideInstalled", false);
        set("onlyVerified", false);
        toast("restart_alt", "Przywrócono domyślne ustawienia", "Ulubione i źródła pozostały bez zmian", null);
    }

    function set(key, value) {
        s[key] = value;
        if (key === "catalogSort" || key === "hideInstalled" || key === "onlyVerified")
            refilterTimer.restart();
        if (key === "preferredSources") {
            apps = buildApps(catalog);
            refilterTimer.restart();
        }
        if (key === "themeSource" || key === "accent" || key === "mode")
            updateTheme();
        saveTimer.restart();
    }
    function toggleSource(src) {
        const n = Object.assign({}, sources);
        n[src] = !n[src];
        set("sources", n);
        if (page === "search" && query.trim() !== "")
            runSearch();
        refilterTimer.restart();
    }

    // ------------------------------------------------------------ tryb w tle
    function hideToBackground() {
        orbMenuOpen = false;
        windowVisible = false;
    }
    function showWindow() {
        orbMenuOpen = false;
        windowVisible = true;
    }
    function toggleWindow() {
        if (windowVisible) hideToBackground();
        else showWindow();
    }
    function quitApp() {
        saveNow();
        Qt.quit();
    }
    function saveNow() {
        const o = {};
        for (const k of s.settingKeys)
            o[k] = s[k];
        settingsFile.setText(JSON.stringify(o, null, 2) + "\n");
    }

    FileView {
        id: settingsFile
        path: s.settingsPath
        printErrors: false
        blockLoading: true
        onLoaded: {
            try {
                const j = JSON.parse(text());
                for (const k of s.settingKeys)
                    if (j[k] !== undefined)
                        s[k] = (k === "sources") ? Object.assign({}, s.sources, j[k]) : j[k];
            } catch (e) {}
            s.settingsLoaded = true;
            s.updateTheme();
        }
        onLoadFailed: {
            s.settingsLoaded = true;
            s.updateTheme();
        }
    }
    Timer {
        id: saveTimer
        interval: 350
        onTriggered: s.saveNow()
    }

    // ------------------------------------------------------------ motyw
    property var shellColors: ({})
    property var generated: ({})
    property real shellTransparency: 0
    property bool oled: false
    readonly property bool shellDark: lum(shellColors.background ?? "#111318") < 0.5
    readonly property bool dark: mode === "auto" ? shellDark : mode === "dark"
    readonly property bool useShellColors: themeSource === "wallpaper" && mode === "auto"
    readonly property var pal: useShellColors || Object.keys(generated).length === 0 ? shellColors : generated

    function lum(c) {
        const x = Qt.color(c);
        return 0.2126 * x.r + 0.7152 * x.g + 0.0722 * x.b;
    }
    function updateTheme() {
        if (useShellColors) {
            generated = ({});
            return;
        }
        themeProc.running = false;
        themeProc.command = [backend, "theme", dark ? "dark" : "light",
            themeSource === "accent" ? accent : "wallpaper"];
        themeProc.running = true;
    }
    Process {
        id: themeProc
        stdout: StdioCollector {
            onStreamFinished: {
                try {
                    const j = JSON.parse(text);
                    if (j.primary)
                        s.generated = j;
                } catch (e) {}
            }
        }
    }
    FileView {
        path: s.home + "/.local/state/quickshell/user/generated/colors.json"
        printErrors: false
        watchChanges: true
        onFileChanged: reload()
        onLoaded: {
            try {
                s.shellColors = JSON.parse(text());
                if (!s.useShellColors)
                    s.updateTheme();
            } catch (e) {}
        }
    }
    FileView {
        path: s.home + "/.config/illogical-impulse/config.json"
        printErrors: false
        watchChanges: true
        onFileChanged: reload()
        onLoaded: {
            try {
                const a = JSON.parse(text()).appearance ?? {};
                const t = a.transparency ?? {};
                s.shellTransparency = t.enable ? (t.automatic ? 0.12 : (t.backgroundTransparency ?? 0)) : 0;
                s.oled = a.uiBackground === "oled";
            } catch (e) {}
        }
    }

    function c(name, fallback) {
        return pal[name] !== undefined ? pal[name] : fallback;
    }
    function mix(a, b, p) {
        const x = Qt.color(a), y = Qt.color(b);
        return Qt.rgba(x.r * p + y.r * (1 - p), x.g * p + y.g * (1 - p), x.b * p + y.b * (1 - p), x.a * p + y.a * (1 - p));
    }
    readonly property real bgAlpha: 1 - (followShellTransparency ? shellTransparency : transparency)

    property color colBackground: Qt.alpha(oled && useShellColors ? "#000000" : c("surface_container_low", dark ? "#14161b" : "#f4f4f8"), bgAlpha)
    property color colLayer1: c("surface_container", dark ? "#1b1d23" : "#ededf3")
    property color colLayer2: c("surface_container_high", dark ? "#24272f" : "#e5e5ed")
    property color colLayer3: c("surface_container_highest", dark ? "#2f323b" : "#dcdce6")
    property color colOnSurface: c("on_surface", dark ? "#e7e8ee" : "#181920")
    property color colOnSurfaceVariant: c("on_surface_variant", dark ? "#c2c5d0" : "#444650")
    property color colSubtext: c("outline", dark ? "#9396a2" : "#5e616e")
    property color colOutlineVariant: c("outline_variant", dark ? "#3f424d" : "#c7c9d4")
    property color colPrimaryRaw: c("primary", "#8bb2ff")
    property color colPrimary: accentStyle === "muted" ? mix(colPrimaryRaw, colOnSurface, 0.68) : colPrimaryRaw
    property color colOnPrimary: c("on_primary", "#0f244f")
    property color colPrimaryContainer: c("primary_container", "#243b6b")
    property color colOnPrimaryContainer: c("on_primary_container", "#dae4ff")
    property color colSecondaryContainer: c("secondary_container", "#333a4a")
    property color colOnSecondaryContainer: c("on_secondary_container", "#dde4f7")
    property color colTertiaryContainer: c("tertiary_container", "#4b3352")
    property color colOnTertiaryContainer: c("on_tertiary_container", "#fbd9fc")
    property color colErrorContainer: c("error_container", "#8c1d18")
    property color colOnErrorContainer: c("on_error_container", "#ffdcd7")
    property color colError: c("error", "#ff9b93")
    Behavior on colBackground { ColorAnimation { duration: 350 } }
    Behavior on colLayer1 { ColorAnimation { duration: 350 } }
    Behavior on colLayer2 { ColorAnimation { duration: 350 } }
    Behavior on colLayer3 { ColorAnimation { duration: 350 } }
    Behavior on colOnSurface { ColorAnimation { duration: 350 } }
    Behavior on colPrimary { ColorAnimation { duration: 350 } }
    Behavior on colPrimaryContainer { ColorAnimation { duration: 350 } }
    Behavior on colSecondaryContainer { ColorAnimation { duration: 350 } }
    Behavior on colTertiaryContainer { ColorAnimation { duration: 350 } }

    readonly property color colPanelBg: bgStyle === "glass"
        ? Qt.alpha(colLayer1, Math.min(0.95, Math.max(0.72, bgAlpha)))
        : bgStyle === "solid" ? colLayer1 : Qt.alpha(colLayer1, Math.min(1, bgAlpha + 0.08))
    readonly property color colPanelBorder: glassBorders
        ? Qt.alpha(bgStyle === "glass" ? (dark ? "#ffffff" : colOnSurface) : colOutlineVariant, bgStyle === "glass" ? (dark ? 0.08 : 0.1) : 0.42)
        : "transparent"
    readonly property color colCardBg: bgStyle === "glass"
        ? Qt.alpha(colLayer2, dark ? 0.78 : 0.9) : colLayer2
    readonly property color colCardHover: bgStyle === "glass"
        ? Qt.alpha(colLayer3, dark ? 0.92 : 0.98) : colLayer3
    readonly property color colCardBorder: glassBorders
        ? Qt.alpha(dark ? "#ffffff" : colOnSurface, bgStyle === "glass" ? (dark ? 0.07 : 0.09) : 0.08)
        : "transparent"
    readonly property color colAccentGlow: accentGlow ? Qt.alpha(colPrimary, dark ? 0.2 : 0.13) : "transparent"

    readonly property string fontMain: "Google Sans Flex"
    readonly property string fontIcons: "Material Symbols Rounded"
    function r(v) { return Math.round(v * roundingScale); }
    function sp(px) { return Math.max(9, Math.round(px * fontScale)); }
    readonly property var curveSpatial: [0.38, 1.18, 0.22, 1.00, 1, 1]
    readonly property var curveDecel: [0.05, 0.7, 0.1, 1, 1, 1]
    readonly property real animFactor: !animations || animationSpeed === "off" ? 0
        : animationSpeed === "fast" ? 0.55 : animationSpeed === "smooth" ? 1.35 : 1.0
    function dur(ms) { return Math.round(ms * animFactor); }

    readonly property real densityFactor: density === "compact" ? 0.84 : density === "comfortable" ? 1.18 : 1
    readonly property int gap: Math.round(12 * densityFactor)
    readonly property int cardHeight: cardSize === "large" ? Math.round(216 * Math.min(densityFactor, 1.1))
        : cardSize === "small" ? Math.round(64 * densityFactor) : Math.round(114 * densityFactor)
    readonly property real minCardWidth: (cardSize === "large" ? 204 : cardSize === "small" ? 250 : 320) * densityFactor
    readonly property int sidebarExpandedWidth: sidebarWidth === "narrow" ? 214 : sidebarWidth === "wide" ? 286 : 246

    // ------------------------------------------------------------ dystrybucja i źródła (7.4)
    readonly property var distro: status.distro ?? ({
        prettyName: "Linux", family: "arch", nativePM: "arch",
        nativeLabel: "Arch Linux", nativeShort: "Arch",
        supportsAUR: true, supportsDeb: true, supportsRPM: true,
        availablePMs: ["arch"], universalMode: false
    })
    readonly property bool isArch: (distro.nativePM ?? "arch") === "arch"
    readonly property bool supportsAUR: distro.supportsAUR ?? true
    readonly property string nativeLabel: distro.nativeLabel ?? "Arch Linux"
    readonly property string nativeShort: distro.nativeShort ?? "Arch"
    readonly property var sourceOrder: supportsAUR ? ["flatpak", "arch", "appimage", "github", "aur"] : ["flatpak", "arch", "appimage", "github"]
    readonly property var sourceInfo: ({
        arch: { label: nativeLabel, short: nativeShort, icon: "inventory_2" },
        aur: { label: "AUR", short: "AUR", icon: "construction" },
        flatpak: { label: "Flathub", short: "Flatpak", icon: "package_2" },
        appimage: { label: "AppImage", short: "AppImage", icon: "rocket_launch" },
        github: { label: "GitHub", short: "GitHub", icon: "code_blocks" },
        system: { label: "System", short: "System", icon: "settings" },
        "appimage-local": { label: "Plik AppImage", short: "Plik", icon: "draft" },
        deb: { label: "Pakiet .deb", short: ".deb", icon: "deployed_code_update" },
        file: { label: "Plik", short: "Plik", icon: "draft" },
        wine: { label: "Windows (Wine)", short: "Wine", icon: "window" },
        portable: { label: "Programy przenośne", short: "Przenośny", icon: "folder_zip" }
    })
    function sourceColor(src) {
        return src === "arch" ? colPrimaryContainer : src === "aur" ? colTertiaryContainer
            : src === "flatpak" ? colSecondaryContainer : src === "github" ? Qt.alpha(colOnSurface, dark ? 0.14 : 0.1) : colLayer3;
    }
    function sourceOnColor(src) {
        return src === "arch" ? colOnPrimaryContainer : src === "aur" ? colOnTertiaryContainer
            : src === "flatpak" ? colOnSecondaryContainer : src === "github" ? colOnSurface : colOnSurface;
    }

    // ------------------------------------------------------------ świeżość danych i odświeżanie (7.3)
    property var lastUpdated: ({})
    property bool globalRefreshing: statusProc.running || catalogLoading || installedLoading || anyUpdatesLoading || cleanupLoading || collectionsLoading || gamesLoading
    function markUpdated(key) {
        const n = Object.assign({}, lastUpdated);
        n[key] = Math.floor(Date.now() / 1000);
        lastUpdated = n;
    }
    function fmtTime(ts) {
        if (!ts) return "jeszcze nie";
        const d = new Date(ts * 1000);
        return String(d.getHours()).padStart(2, "0") + ":" + String(d.getMinutes()).padStart(2, "0") + ":" + String(d.getSeconds()).padStart(2, "0");
    }
    function fmtAgo(ts) {
        if (!ts) return "brak";
        const diff = Math.max(0, Math.floor(Date.now() / 1000) - ts);
        if (diff < 15) return "przed chwilą";
        if (diff < 60) return diff + " s temu";
        if (diff < 3600) return Math.floor(diff / 60) + " min temu";
        return Math.floor(diff / 3600) + " h temu";
    }
    function refreshAll(force) {
        const f = !!force;
        refreshStatus();
        loadCatalog(f);
        loadCollections(f);
        loadInstalled();
        checkUpdates(undefined, f);
        loadGames(f);
        loadFeatured(f);
        if (page === "cleanup" || cleanup !== null)
            loadCleanup();
        if (page === "settings") {
            loadCacheStats();
            loadDiagnostics();
        }
        if (f) toast("sync", "Odświeżam wszystkie dane", "Backend Go pobiera świeże informacje…", null);
    }
    Timer {
        id: autoRefreshTimer
        interval: Math.max(1, s.autoRefreshMinutes) * 60 * 1000
        repeat: true
        running: s.settingsLoaded && s.autoRefreshMinutes > 0
        onTriggered: {
            s.refreshStatus();
            s.checkUpdates(undefined, false);
            if (s.page === "cleanup") s.loadCleanup();
            if (s.page === "installed" || s.page === "files") s.loadInstalled();
        }
    }

    // ------------------------------------------------------------ status systemu
    property var status: ({ flatpak: false, yay: false, fuse2: true, pacmanLocked: false, goBackend: true, backendVersion: version })
    property bool statusLoading: false
    function refreshStatus() {
        if (statusProc.running) return;
        statusLoading = true;
        statusProc.running = true;
    }
    Process {
        id: statusProc
        command: [s.backend, "status"]
        stdout: StdioCollector {
            onStreamFinished: {
                s.statusLoading = false;
                try {
                    s.status = JSON.parse(text);
                    s.markUpdated("status");
                } catch (e) {}
            }
        }
    }

    // ------------------------------------------------------------ nawigacja
    property string page: "home"
    property string catalogSource: ""
    property string backPage: "home"
    property string query: ""
    property var details: null
    property var lightbox: null
    onQueryChanged: {
        if (page === "search") {
            if (query.trim() === "")
                page = backPage;
            else
                searchTimer.restart();
        } else if (page === "catalog") {
            refilterTimer.restart();
        }
    }
    readonly property var pageOrder: ({ home: 0, catalog: 1, collections: 1.5, games: 2, search: 1, installed: 3, favorites: 3.2, files: 3.5, updates: 4, cleanup: 4.5, settings: 5 })
    property int pageDir: 1
    function go(p, src) {
        pageDir = (pageOrder[p] ?? 0) >= (pageOrder[page] ?? 0) ? 1 : -1;
        details = null;
        if (page === "search" && p !== "search")
            query = "";
        page = p;
        if (rememberLastPage && p !== "search")
            set("lastPage", p);
        if (p === "catalog") {
            catalogSource = src !== undefined ? src : defaultCatalogSource;
            category = "";
            refilterTimer.restart();
        }
        if (p === "collections" && collections.length === 0)
            loadCollections(false);
        if (p === "files" || (p === "installed" && installed.length === 0))
            loadInstalled();
        if (p === "cleanup")
            loadCleanup();
        if (p === "updates" && !updatesChecked)
            checkUpdates(undefined, false);
        if (p === "settings") {
            loadCacheStats();
            loadDiagnostics();
        }
    }

    // ------------------------------------------------------------ katalog
    property var catalog: []
    property var catalogView: []
    property var catalogErrors: ({})
    property string catalogErrorText: ""
    property var categoryCounts: ({})
    property bool catalogLoading: false
    property string catalogStep: ""
    property string category: ""
    readonly property var categories: [
        ["", "Wszystkie", "apps"], ["graphics", "Grafika", "brush"], ["multimedia", "Multimedia", "movie"],
        ["games", "Gry", "sports_esports"], ["internet", "Internet", "language"], ["office", "Biuro", "description"],
        ["development", "Programowanie", "code"], ["education", "Edukacja", "school"], ["science", "Nauka", "science"],
        ["system", "System", "settings"], ["utility", "Narzędzia", "build"]]
    function setCategory(c) {
        category = c;
        refilterTimer.restart();
    }
    function loadCatalog(force) {
        if (catalogProc.running && !force) return;
        catalogProc.running = false;
        catalogLoading = true;
        catalogErrorText = "";
        catalogStep = force ? "Odświeżam katalog w Go…" : "Wczytuję katalog w Go…";
        catalogProc.command = force ? [backend, "catalog", "--refresh"] : [backend, "catalog"];
        catalogProc.running = true;
    }
    Process {
        id: catalogProc
        stdout: StdioCollector {
            onStreamFinished: {
                try {
                    const j = JSON.parse(text);
                    if (j.error && !j.items) {
                        s.catalogErrorText = j.error;
                        s.catalogErrors = { all: j.error };
                    } else {
                        const items = j.items ?? [];
                        for (const x of items)
                            x._s = (x.name + " " + x.id + " " + x.summary).toLowerCase();
                        s.catalog = items;
                        s.apps = s.buildApps(items);
                        s.catalogErrors = j.errors ?? {};
                        s.catalogErrorText = "";
                        s.markUpdated("catalog");
                    }
                } catch (e) {
                    s.catalogErrorText = "Nie udało się odczytać katalogu z backendu Go";
                    s.catalogErrors = { all: s.catalogErrorText };
                }
                s.catalogLoading = false;
                s.refilter();
            }
        }
        stderr: SplitParser {
            onRead: line => { if (line.startsWith("STEP ")) s.catalogStep = line.slice(5); }
        }
    }
    Timer {
        id: refilterTimer
        interval: 100
        onTriggered: s.refilter()
    }

    property var apps: []
    readonly property var srcWeight: ({ flatpak: 1, arch: 1.5, appimage: 2.5, github: 6, aur: 3 })
    function norm(n) { return (n ?? "").toLowerCase().replace(/[^a-z0-9]/g, ""); }
    function sourceRank(src) {
        const i = preferredSources.indexOf(src);
        return i < 0 ? 9 : i;
    }
    function pickPrimary(vars) {
        const inst = vars.find(v => isInstalled(v));
        if (inst) return inst;
        return vars.slice().sort((a, b) => sourceRank(a.source) - sourceRank(b.source))[0];
    }
    function makeGroup(vars) {
        const p = pickPrimary(vars);
        const meta = vars.find(v => v.source === "flatpak") ?? vars.find(v => v.icon) ?? p;
        const cats = [];
        for (const v of vars) for (const c of v.cats ?? []) if (!cats.includes(c)) cats.push(c);
        let rank = 1e9;
        for (const v of vars) rank = Math.min(rank, (v.rank ?? 1e6) * (srcWeight[v.source] ?? 5));
        return Object.assign({}, p, {
            name: meta.name || p.name,
            summary: meta.summary || p.summary,
            icon: p.icon || meta.icon || (vars.find(v => v.icon)?.icon ?? ""),
            developer: meta.developer || p.developer || "",
            verified: vars.some(v => v.verified),
            votes: vars.reduce((m, v) => Math.max(m, v.votes ?? 0), 0),
            cats: cats, rank: rank, variants: vars,
            _s: vars.map(v => v._s).join(" ")
        });
    }
    function buildApps(items) {
        const res = mergeItems(items);
        const sc = { "": res.length }, cc = {};
        for (const g of res) {
            for (const v of g.variants) sc[v.source] = (sc[v.source] ?? 0) + 1;
            for (const c of g.cats) cc[c] = (cc[c] ?? 0) + 1;
        }
        sourceCounts = sc;
        catCounts = cc;
        return res;
    }
    function mergeItems(items) {
        const groups = [];
        const byId = {}, byName = {};
        const order = ["arch", "flatpak", "appimage", "aur", "github"];
        const sorted = items.slice().sort((a, b) => order.indexOf(a.source) - order.indexOf(b.source));
        for (const x of sorted) {
            const idKey = x.source === "flatpak" ? x.id.toLowerCase() : (x.appid ? x.appid.toLowerCase() : "");
            const nk = norm(x.name);
            let g = (idKey && byId[idKey]) || (nk.length >= 3 ? byName[nk] : undefined);
            if (g && g.some(v => v.source === x.source)) g = undefined;
            if (!g) { g = []; groups.push(g); }
            g.push(x);
            if (idKey && !byId[idKey]) byId[idKey] = g;
            if (nk.length >= 3 && !byName[nk]) byName[nk] = g;
        }
        return groups.map(makeGroup);
    }
    property var sourceCounts: ({})
    property var catCounts: ({})
    function groupAs(g, src) {
        const v = g.variants.find(x => x.source === src);
        return v ? Object.assign({}, g, v, { variants: g.variants, name: v.name || g.name,
            icon: v.icon || g.icon, summary: v.summary || g.summary, cats: g.cats, rank: (v.rank ?? 0) }) : null;
    }
    function refilter() {
        const q = page === "catalog" ? query.trim().toLowerCase() : "";
        const src = catalogSource;
        const counts = {};
        const out = [];
        for (const g0 of apps) {
            let g = g0;
            if (src) {
                g = groupAs(g0, src);
                if (!g) continue;
            } else if (!g0.variants.some(v => sources[v.source])) {
                continue;
            }
            if (q && !g._s.includes(q)) continue;
            if (hideInstalled && g.variants.some(v => isInstalled(v))) continue;
            if (onlyVerified && !g.variants.some(v => v.verified)) continue;
            for (const c of g.cats) counts[c] = (counts[c] ?? 0) + 1;
            counts[""] = (counts[""] ?? 0) + 1;
            if (category && !g.cats.includes(category)) continue;
            out.push(g);
        }
        if (catalogSort === "az") {
            out.sort((a, b) => a.name.localeCompare(b.name, "pl", { sensitivity: "base" }));
        } else if (catalogSort === "popular") {
            out.sort((a, b) => ((b.votes ?? 0) - (a.votes ?? 0)) || (a.rank - b.rank));
        } else {
            out.sort((a, b) => {
                if (q) {
                    const an = a.name.toLowerCase(), bn = b.name.toLowerCase();
                    const sa = an === q ? 0 : an.startsWith(q) ? 1 : an.includes(q) ? 2 : 3;
                    const sb = bn === q ? 0 : bn.startsWith(q) ? 1 : bn.includes(q) ? 2 : 3;
                    if (sa !== sb) return sa - sb;
                }
                return a.rank - b.rank;
            });
        }
        categoryCounts = counts;
        catalogView = out;
    }
    function shelf(cat, n, src) {
        const out = [];
        const list = apps.filter(g => (!cat || g.cats.includes(cat)) && (src ? g.variants.some(v => v.source === src) : g.variants.some(v => sources[v.source])));
        list.sort((a, b) => a.rank - b.rank);
        for (const g of list) {
            out.push(src ? groupAs(g, src) : g);
            if (out.length >= (n ?? 18)) break;
        }
        return out;
    }
    function suggest(q, n) {
        q = q.trim().toLowerCase();
        if (q.length < 2) return [];
        const hits = apps.filter(g => g._s.includes(q));
        hits.sort((a, b) => {
            const an = a.name.toLowerCase(), bn = b.name.toLowerCase();
            const sa = an === q ? 0 : an.startsWith(q) ? 1 : an.includes(q) ? 2 : 3;
            const sb = bn === q ? 0 : bn.startsWith(q) ? 1 : bn.includes(q) ? 2 : 3;
            return (sa - sb) || (a.rank - b.rank);
        });
        return hits.slice(0, n ?? 6);
    }

    // ------------------------------------------------------------ wyszukiwanie (Go równolegle!)
    property var results: ({ arch: [], aur: [], flatpak: [], appimage: [], github: [] })
    property var searching: ({})
    property var searchErrors: ({})
    property int searchSerial: 0
    Timer {
        id: searchTimer
        interval: 300
        onTriggered: s.runSearch()
    }
    function setKey(obj, k, v) {
        const n = Object.assign({}, obj);
        n[k] = v;
        return n;
    }
    function runSearch() {
        const q = query.trim();
        searchSerial++;
        if (q === "") {
            if (page === "search") page = backPage;
            return;
        }
        if (page !== "search") {
            backPage = page;
            page = "search";
        }
        for (const src of sourceOrder) {
            const p = searchProcs[src];
            p.running = false;
            if (!sources[src]) {
                results = setKey(results, src, []);
                searching = setKey(searching, src, false);
                continue;
            }
            p.serial = searchSerial;
            p.command = [backend, "search", src, q];
            searching = setKey(searching, src, true);
            p.running = true;
        }
    }
    readonly property var searchProcs: ({ arch: spArch, aur: spAur, flatpak: spFlatpak, appimage: spAppimage, github: spGithub })
    function onSearchDone(src, serial, text) {
        if (serial !== searchSerial) return;
        let list = [];
        let err = "";
        try {
            list = JSON.parse(text);
            if (Array.isArray(list) && list.length === 1 && list[0].error) {
                err = list[0].error;
                list = [];
            }
        } catch (e) {
            err = "Błąd odpowiedzi";
        }
        results = setKey(results, src, list);
        searchErrors = setKey(searchErrors, src, err);
        searching = setKey(searching, src, false);
    }
    Process { id: spGithub; property int serial: 0; stdout: StdioCollector { onStreamFinished: s.onSearchDone("github", spGithub.serial, text) } }
    Process { id: spArch; property int serial: 0; stdout: StdioCollector { onStreamFinished: s.onSearchDone("arch", spArch.serial, text) } }
    Process { id: spAur; property int serial: 0; stdout: StdioCollector { onStreamFinished: s.onSearchDone("aur", spAur.serial, text) } }
    Process { id: spFlatpak; property int serial: 0; stdout: StdioCollector { onStreamFinished: s.onSearchDone("flatpak", spFlatpak.serial, text) } }
    Process { id: spAppimage; property int serial: 0; stdout: StdioCollector { onStreamFinished: s.onSearchDone("appimage", spAppimage.serial, text) } }

    // ------------------------------------------------------------ zainstalowane
    property var installed: []
    property var installedDeps: []
    property var localAppImages: []
    property var localDebs: []
    property var localFiles: []
    property bool installedLoading: false
    property string installedError: ""
    function loadInstalled() {
        if (installedProc.running) return;
        installedLoading = true;
        installedError = "";
        installedProc.running = true;
    }
    Process {
        id: installedProc
        command: [s.backend, "installed"]
        stdout: StdioCollector {
            onStreamFinished: {
                try {
                    const j = JSON.parse(text);
                    if (j.error) {
                        s.installedError = j.error;
                    } else {
                        s.installed = j.items ?? [];
                        s.installedDeps = j.deps ?? [];
                        s.localAppImages = j.local ?? [];
                        s.localDebs = j.debs ?? [];
                        s.localFiles = j.files ?? [];
                        s.installedError = "";
                        s.markUpdated("installed");
                    }
                } catch (e) {
                    s.installedError = "Nie udało się odczytać listy zainstalowanych aplikacji";
                }
                s.installedLoading = false;
            }
        }
    }

    // ------------------------------------------------------------ aktualizacje
    property var updates: ({ arch: [], aur: [], flatpak: [], appimage: [], github: [] })
    property var updateErrors: ({})
    property var updatesLoading: ({})
    property bool updatesChecked: false
    readonly property int updateCount: sourceOrder.reduce((n, k) => n + (sources[k] ? (updates[k]?.length ?? 0) : 0), 0)
    readonly property bool anyUpdatesLoading: sourceOrder.some(k => updatesLoading[k])
    function checkUpdates(only, force) {
        updatesChecked = true;
        if (!only && updatesParallel && !force) {
            if (upAllProc.running) return;
            for (const src of sourceOrder) {
                if (sources[src] && !(src === "flatpak" && !status.flatpak))
                    updatesLoading = setKey(updatesLoading, src, true);
                else
                    updates = setKey(updates, src, []);
            }
            upAllProc.command = [backend, "updates", "all"];
            upAllProc.running = true;
            return;
        }
        for (const src of sourceOrder) {
            if (only && only !== src) continue;
            if (!sources[src] || (src === "flatpak" && !status.flatpak)) {
                updates = setKey(updates, src, []);
                continue;
            }
            const p = updateProcs[src];
            if (p.running) continue;
            p.command = force ? [backend, "updates", src, "--refresh"] : [backend, "updates", src];
            updatesLoading = setKey(updatesLoading, src, true);
            p.running = true;
        }
    }
    Process {
        id: upAllProc
        stdout: StdioCollector {
            onStreamFinished: {
                try {
                    const j = JSON.parse(text);
                    const up = j.updates ?? {};
                    const er = j.errors ?? {};
                    for (const src of s.sourceOrder) {
                        if (s.sources[src] && !(src === "flatpak" && !s.status.flatpak)) {
                            s.updates = s.setKey(s.updates, src, up[src] ?? []);
                            s.updateErrors = s.setKey(s.updateErrors, src, er[src] ?? "");
                        }
                    }
                    s.markUpdated("updates");
                } catch (e) {}
                for (const src of s.sourceOrder)
                    s.updatesLoading = s.setKey(s.updatesLoading, src, false);
            }
        }
    }
    readonly property var updateProcs: ({ arch: upArch, aur: upAur, flatpak: upFlatpak, appimage: upAppimage, github: upGithub })
    function onUpdatesDone(src, text) {
        try {
            const j = JSON.parse(text);
            updates = setKey(updates, src, j.items ?? []);
            updateErrors = setKey(updateErrors, src, j.error ?? "");
            markUpdated("updates");
        } catch (e) {}
        updatesLoading = setKey(updatesLoading, src, false);
    }
    Process { id: upGithub; stdout: StdioCollector { onStreamFinished: s.onUpdatesDone("github", text) } }
    Process { id: upArch; stdout: StdioCollector { onStreamFinished: s.onUpdatesDone("arch", text) } }
    Process { id: upAur; stdout: StdioCollector { onStreamFinished: s.onUpdatesDone("aur", text) } }
    Process { id: upFlatpak; stdout: StdioCollector { onStreamFinished: s.onUpdatesDone("flatpak", text) } }
    Process { id: upAppimage; stdout: StdioCollector { onStreamFinished: s.onUpdatesDone("appimage", text) } }

    // ------------------------------------------------------------ szczegóły
    property var detailsData: null
    property bool detailsLoading: false
    function openDetails(it) {
        if (!it.variants) {
            const g = apps.find(a => a.variants.some(v => v.source === it.source && v.id === it.id));
            if (g) it = Object.assign({}, it, { variants: g.variants, cats: it.cats ?? g.cats });
        }
        closeMenu();
        details = it;
        detailsData = null;
        detailsLoading = true;
        detailsProc.running = false;
        detailsProc.command = [backend, "details", it.source, it.id];
        detailsProc.running = true;
    }
    Process {
        id: detailsProc
        stdout: StdioCollector {
            onStreamFinished: {
                try { s.detailsData = JSON.parse(text); } catch (e) {}
                s.detailsLoading = false;
            }
        }
    }
    function launch(it) {
        Quickshell.execDetached([backend, "launch", it.source, it.id]);
    }
    function openUrl(u) {
        if (u)
            Qt.openUrlExternally(u.startsWith("http") || u.startsWith("file:") ? u : "https://" + u);
    }

    // ------------------------------------------------------------ kolejka operacji (niezawodny watch + poll!)
    property var tasks: []
    readonly property var activeTasks: tasks.filter(t => t.status === "queued" || t.status === "running")
    readonly property var current: tasks.find(t => t.status === "running") ?? null
    readonly property real progress: current ? (current.progress ?? -1) : -1
    readonly property string lastLine: current ? (current.line ?? "") : ""
    property var knownStatus: ({})
    property bool downloadsOpen: false
    property var toasts: []
    property int toastSerial: 0
    property int taskPollBoost: 0

    FileView {
        id: tasksFile
        path: s.cacheDir + "/tasks.json"
        printErrors: false
        watchChanges: true
        onFileChanged: reload()
        onLoaded: s.onTasks(text())
        onLoadFailed: s.tasks = []
    }
    // Dodatkowy lekki polling podczas aktywnych zadań chroni przed utratą zdarzeń inotify po rename()
    Timer {
        id: tasksPoll
        interval: 450
        repeat: true
        running: s.activeTasks.length > 0 || s.taskPollBoost > 0
        onTriggered: {
            if (s.taskPollBoost > 0) s.taskPollBoost--;
            tasksFile.reload();
        }
    }
    function onTasks(txt) {
        let list = [];
        try { list = JSON.parse(txt).tasks ?? []; } catch (e) { return; }
        const ks = Object.assign({}, knownStatus);
        const first = Object.keys(ks).length === 0 && tasks.length === 0;
        for (const t of list) {
            const prev = ks[t.id];
            if (!first && prev !== undefined && prev !== t.status && (t.status === "done" || t.status === "failed" || t.status === "cancelled"))
                taskFinished(t);
            ks[t.id] = t.status;
        }
        knownStatus = ks;
        tasks = list;
    }

    function key(it) { return it.source + ":" + it.id; }
    function taskFor(it) {
        const k = key(it);
        for (let i = tasks.length - 1; i >= 0; i--)
            if (tasks[i].key === k && (tasks[i].status === "queued" || tasks[i].status === "running"))
                return tasks[i];
        return null;
    }
    property var overrides: ({})
    function isInstalled(it) {
        const o = overrides[key(it)];
        return o !== undefined ? o : it.installed;
    }

    function commandFor(action, it) {
        const id = it.id;
        if (it.source === "system" && action === "cleanup") return [backend, "cleanup", id];
        switch (it.source + "/" + action) {
        case "arch/install": return isArch ? [backend, "pacman", "-S", "--needed", "--noconfirm", id] : [backend, "native", "install", id];
        case "arch/remove": return isArch ? [backend, "pacman", "-Rns", "--noconfirm", id] : [backend, "native", "remove", id];
        case "aur/remove": return [backend, "pacman", "-Rns", "--noconfirm", id];
        case "aur/install":
        case "aur/update": return [backend, "yay", "-S", "--needed", id];
        case "flatpak/install": return [backend, "flatpak-install", id];
        case "flatpak/remove": return ["flatpak", "uninstall", "-y", "--noninteractive",
            it.installation === "system" ? "--system" : "--user", id];
        case "flatpak/update": return ["flatpak", "update", "-y", "--noninteractive",
            it.installation === "system" ? "--system" : "--user", id];
        case "flatpak/updateall": return ["flatpak", "update", "-y", "--noninteractive"];
        case "appimage/install": return [backend, "appimage-install", id];
        case "appimage/update": return [backend, "appimage-update", id];
        case "appimage/remove": return [backend, "appimage-remove", id];
        case "github/install": return [backend, "gh-install", id];
        case "github/asset": return [backend, "gh-install", id, it.asset];
        case "github/update": return [backend, "gh-update", id];
        case "github/remove": return [backend, "remove-entry", "github:" + id];
        case "wine/remove":
        case "portable/remove": return [backend, "remove-entry", id];
        case "file/install": return [backend, "file-install", id];
        case "system/wineextras": return isArch ? [backend, "pacman", "-S", "--needed", "--noconfirm", "wine-mono", "wine-gecko", "winetricks"] : [backend, "native", "install", "winetricks"];
        case "appimage-local/install": return [backend, "appimage-add", id];
        case "deb/install": return distro.nativePM === "apt" ? [backend, "file-install", id] : ["sh", dir + "/deb-install.sh", id];
        case "github/deb": return ["sh", dir + "/deb-install.sh", "github:" + id];
        case "system/update": return isArch ? (status.yay ? [backend, "yay", "-Syu"] : [backend, "pacman", "-Syu", "--noconfirm"]) : [backend, "native", "update-all"];
        case "system/flatpak": return isArch ? [backend, "pacman", "-S", "--needed", "--noconfirm", "flatpak"] : [backend, "native", "install", "flatpak"];
        case "system/fuse2": return isArch ? [backend, "pacman", "-S", "--needed", "--noconfirm", "fuse2"] : [backend, "native", "install", distro.nativePM === "apt" ? "libfuse2t64" : distro.nativePM === "dnf" ? "fuse-libs" : "fuse2"];
        case "kstore/selfupdate": return [backend, "self-update"];
        }
        return null;
    }
    readonly property var actionLabels: ({ cleanup: "Porządki", asset: "Instalacja", wineextras: "Instalacja", deb: "Instalacja .deb", install: "Instalacja", remove: "Usuwanie", update: "Aktualizacja",
        updateall: "Aktualizacja", flatpak: "Instalacja", fuse2: "Instalacja", selfupdate: "Aktualizacja KStore" })

    function enqueue(action, it) {
        if (taskFor(it)) return;
        const cmd = commandFor(action, it);
        if (!cmd) return;
        const slim = { source: it.source, id: it.id, name: it.name, icon: it.icon ?? "", installation: it.installation ?? "" };
        const isRootCmd = isArch && (cmd.includes("pacman") || (cmd.includes("cleanup") && idIsRoot(it.id)));
        const needsAuth = isRootCmd || cmd.includes("yay") || cmd[0] === "sh" || (cmd.includes("native") && distro.nativePM !== "nix");
        const t = { key: key(it), label: (actionLabels[action] ?? action) + ": " + it.name, action: action,
            item: slim, cmd: cmd, root: isRootCmd };
        tasks = tasks.concat([Object.assign({ id: "pending-" + Date.now(), status: "queued", progress: -1, line: "Dodano do kolejki" }, t)]);
        taskPollBoost = 25;
        Quickshell.execDetached([backend, "enqueue", JSON.stringify(t)]);
        toast(action === "remove" ? "delete" : "download", t.label, needsAuth ? "Dodano do kolejki (okno hasła KStore)" : "Dodano do pobierania", null);
    }
    function idIsRoot(id) { return id === "orphans" || id === "pacman-cache" || id === "pacman-cache-keep"; }
    function cancel(t) { taskPollBoost = 10; Quickshell.execDetached([backend, "cancel", t.id]); }
    function retry(t) { taskPollBoost = 20; Quickshell.execDetached([backend, "retry", t.id]); }
    function cancelQueued() { taskPollBoost = 10; Quickshell.execDetached([backend, "cancel-queued"]); }
    function clearFinished() { taskPollBoost = 6; Quickshell.execDetached([backend, "clear"]); }
    function updateAll(src) {
        if (src === "flatpak")
            enqueue("updateall", { source: "flatpak", id: "*", name: "wszystkie Flatpaki" });
        else if (src === "arch" || src === "aur")
            enqueue("update", { source: "system", id: "update", name: isArch ? "system (pacman + AUR)" : ("system (" + nativeShort + ")") });
        else
            for (const it of updates[src] ?? [])
                enqueue("update", it);
    }

    function taskFinished(t) {
        const it = t.item ?? {};
        if (t.status === "done") {
            const o = Object.assign({}, overrides);
            if (t.action === "install") o[t.key] = true;
            else if (t.action === "remove") o[t.key] = false;
            overrides = o;
        }
        if (t.status === "done" && t.action === "selfupdate") {
            selfUpdatedNeedsRestart = true;
            if (selfUpdate) selfUpdate = Object.assign({}, selfUpdate, { hasUpdate: false });
            toast("rocket_launch", "Zaktualizowano KStore!", "Kliknij Restart, aby uruchomić nową wersję", null);
            return;
        }
        toast(t.status === "done" ? "check_circle" : t.status === "cancelled" ? "block" : "error",
            t.label + (t.status === "done" ? "" : t.status === "cancelled" ? " – anulowano" : " – nie udało się"),
            t.line ?? "", t.status === "done" && t.action === "install" && it.source !== "system" ? it : null,
            t.status === "failed");
        const src = it.source;
        if (src === "system" || t.action === "flatpak" || t.action === "fuse2")
            refreshStatus();
        if (page === "search" && query.trim() !== "")
            runSearch();
        loadInstalled();
        if (updatesChecked)
            checkUpdates(src === "system" ? undefined : (src === "appimage-local" ? "appimage" : src), false);
        if (details && key(details) === t.key)
            openDetails(details);
        if (t.action === "cleanup" || page === "cleanup")
            loadCleanup();
        if (page === "settings")
            loadCacheStats();
    }

    function toast(icon, title, body, openItem, error) {
        const tt = { id: ++toastSerial, icon: icon, title: title, body: body ?? "", item: openItem, error: !!error };
        toasts = toasts.concat([tt]).slice(-4);
    }
    function dismissToast(id) { toasts = toasts.filter(x => x.id !== id); }

    // ------------------------------------------------------------ wyniki wyszukiwania
    readonly property bool anySearching: sourceOrder.some(k => searching[k])
    readonly property var searchMerged: {
        const all = [];
        for (const src of sourceOrder) {
            if (!sources[src]) continue;
            const list = results[src] ?? [];
            for (let i = 0; i < list.length; i++) {
                const x = list[i];
                all.push(Object.assign({ rank: i, cats: [], _s: (x.name + " " + x.id + " " + (x.summary ?? "")).toLowerCase() }, x));
            }
        }
        const q = query.trim().toLowerCase();
        const out = mergeItems(all);
        out.sort((a, b) => {
            const an = a.name.toLowerCase(), bn = b.name.toLowerCase();
            const sa = an === q ? 0 : an.startsWith(q) ? 1 : an.includes(q) ? 2 : 3;
            const sb = bn === q ? 0 : bn.startsWith(q) ? 1 : bn.includes(q) ? 2 : 3;
            return (sa - sb) || (b.variants.length - a.variants.length) || (a.rank - b.rank);
        });
        return out;
    }

    // ------------------------------------------------------------ menu kontekstowe, schowek, ulubione
    property var menuItem: null
    property real menuX: 0
    property real menuY: 0
    function openMenu(it, x, y) { menuItem = it; menuX = x; menuY = y; }
    function closeMenu() { menuItem = null; }
    function copyText(t) {
        if (!t) return;
        Quickshell.execDetached(["sh", "-c", 'if command -v wl-copy >/dev/null 2>&1; then printf "%s" "$1" | wl-copy; elif command -v xclip >/dev/null 2>&1; then printf "%s" "$1" | xclip -selection clipboard; elif command -v xsel >/dev/null 2>&1; then printf "%s" "$1" | xsel --clipboard --input; fi', "sh", t]);
        toast("content_copy", "Skopiowano", t, null);
    }
    function installCommand(it) {
        if (!it) return "";
        switch (it.source) {
        case "arch":
            switch (distro.nativePM) {
            case "apt": return "sudo apt install " + it.id;
            case "dnf": return "sudo dnf install " + it.id;
            case "zypper": return "sudo zypper install " + it.id;
            case "nix": return "nix profile install nixpkgs#" + it.id;
            case "portage": return "sudo emerge " + it.id;
            case "xbps": return "sudo xbps-install " + it.id;
            case "apk": return "sudo apk add " + it.id;
            case "eopkg": return "sudo eopkg install " + it.id;
            default: return "sudo pacman -S " + it.id;
            }
        case "aur": return (status.aurHelper || "yay") + " -S " + it.id;
        case "flatpak": return "flatpak install flathub " + it.id;
        case "github": return "kstore --github " + it.id;
        default: return it.id;
        }
    }
    function isFavorite(it) {
        if (!it) return false;
        return (favorites ?? []).includes(key(it));
    }
    function toggleFavorite(it) {
        if (!it) return;
        const k = key(it);
        const cur = (favorites ?? []).slice();
        const idx = cur.indexOf(k);
        if (idx >= 0) {
            cur.splice(idx, 1);
            toast("heart_broken", "Usunięto z ulubionych", it.name, null);
        } else {
            cur.push(k);
            toast("favorite", "Dodano do ulubionych", it.name, null);
        }
        set("favorites", cur);
    }
    readonly property var favoriteItems: {
        const favs = new Set(favorites ?? []);
        if (favs.size === 0) return [];
        const out = [];
        for (const g of apps)
            if (g.variants.some(v => favs.has(key(v))))
                out.push(g);
        return out;
    }

    // ------------------------------------------------------------ zestawy startowe
    property var collections: []
    property bool collectionsLoading: false
    property string collectionsError: ""
    function loadCollections(force) {
        collectionsLoading = true;
        collectionsError = "";
        collectionsProc.running = false;
        collectionsProc.command = force ? [backend, "collections", "--refresh"] : [backend, "collections"];
        collectionsProc.running = true;
    }
    Process {
        id: collectionsProc
        stdout: StdioCollector {
            onStreamFinished: {
                try {
                    const j = JSON.parse(text);
                    if (Array.isArray(j)) {
                        s.collections = j;
                        s.markUpdated("collections");
                    } else {
                        s.collectionsError = j.error ?? "Błąd odpowiedzi";
                    }
                } catch (e) {
                    s.collectionsError = "Nie udało się wczytać zestawów";
                }
                s.collectionsLoading = false;
            }
        }
    }
    function installCollection(col) {
        if (!col || !col.items) return;
        let queued = 0;
        for (const it of col.items) {
            if (!isInstalled(it) && !taskFor(it)) {
                enqueue("install", it);
                queued++;
            }
        }
        if (queued === 0)
            toast("check_circle", col.title, "Wszystkie pakiety z zestawu są już zainstalowane", null);
        else
            toast("inventory_2", col.title, "Dodano " + queued + " pakietów do kolejki", null);
    }

    // ------------------------------------------------------------ kopia zapasowa
    property var backupInfo: null
    property bool backupLoading: false
    function exportBackup() {
        backupLoading = true;
        backupExportProc.running = false;
        backupExportProc.command = backupIncludeSettings ? [backend, "backup-export", "", "with-settings"] : [backend, "backup-export"];
        backupExportProc.running = true;
    }
    function importBackup() {
        backupLoading = true;
        backupImportProc.running = false;
        backupImportProc.running = true;
    }
    function applyBackupSettings() {
        const bs = backupInfo?.settings;
        if (!bs) return;
        for (const k of settingKeys)
            if (bs[k] !== undefined)
                s[k] = (k === "sources") ? Object.assign({}, s.sources, bs[k]) : bs[k];
        updateTheme();
        saveNow();
        toast("tune", "Przywrócono ustawienia KStore", "Zapisano ustawienia z kopii zapasowej", null);
    }
    function installBackupMissing() {
        const miss = backupInfo?.missing ?? [];
        let n = 0;
        for (const it of miss) {
            if (!isInstalled(it) && !taskFor(it)) {
                enqueue("install", it);
                n++;
            }
        }
        toast("restore", "Przywracanie kopii", n > 0 ? "Dodano " + n + " pakietów do kolejki" : "Brak brakujących pakietów", null);
    }
    Process {
        id: backupExportProc
        stdout: StdioCollector {
            onStreamFinished: {
                s.backupLoading = false;
                try {
                    const j = JSON.parse(text);
                    if (j.ok) {
                        s.backupInfo = j;
                        s.toast("save", "Zapisano kopię zapasową", j.path.replace(s.home, "~"), null);
                    } else {
                        s.toast("error", "Błąd eksportu", j.error ?? "", null, true);
                    }
                } catch (e) {
                    s.toast("error", "Błąd eksportu", "Nie udało się odczytać odpowiedzi", null, true);
                }
            }
        }
    }
    Process {
        id: backupImportProc
        command: [s.backend, "backup-import"]
        stdout: StdioCollector {
            onStreamFinished: {
                s.backupLoading = false;
                try {
                    const j = JSON.parse(text);
                    if (j.ok) {
                        s.backupInfo = j;
                        s.toast("restore", "Wczytano kopię zapasową", j.missing.length + " brakujących z " + j.total, null);
                    } else {
                        s.toast("error", "Kopia zapasowa", j.error ?? "", null, true);
                    }
                } catch (e) {
                    s.toast("error", "Błąd importu", "Nieprawidłowy plik kopii", null, true);
                }
            }
        }
    }

    function installedVariant(it) { return (it.variants ?? [it]).find(v => isInstalled(v)) ?? null; }

    // ------------------------------------------------------------ porządki
    property var cleanup: null
    property bool cleanupLoading: false
    property string cleanupError: ""
    function loadCleanup() {
        if (cleanupProc.running) return;
        cleanupLoading = true;
        cleanupError = "";
        cleanupProc.running = true;
    }
    Process {
        id: cleanupProc
        command: [s.backend, "cleanup-info"]
        stdout: StdioCollector {
            onStreamFinished: {
                try {
                    const j = JSON.parse(text);
                    if (j.error) {
                        s.cleanupError = j.error;
                    } else {
                        s.cleanup = j;
                        s.cleanupError = "";
                        s.markUpdated("cleanup");
                    }
                } catch (e) {
                    s.cleanupError = "Nie udało się obliczyć rozmiaru danych do czyszczenia";
                }
                s.cleanupLoading = false;
            }
        }
    }
    function runCleanup(what, label) { enqueue("cleanup", { source: "system", id: what, name: label }); }
    function fmtBytes(b) {
        b = b ?? 0;
        return b >= 1073741824 ? (b / 1073741824).toFixed(1) + " GB"
            : b >= 1048576 ? Math.round(b / 1048576) + " MB"
            : Math.max(0, Math.round(b / 1024)) + " KB";
    }

    // ------------------------------------------------------------ cache stats & diagnostyka (7.3)
    property var cacheStats: null
    property bool cacheStatsLoading: false
    function loadCacheStats() {
        if (cacheStatsProc.running) return;
        cacheStatsLoading = true;
        cacheStatsProc.running = true;
    }
    Process {
        id: cacheStatsProc
        command: [s.backend, "cache-stats"]
        stdout: StdioCollector {
            onStreamFinished: {
                s.cacheStatsLoading = false;
                try { s.cacheStats = JSON.parse(text); } catch (e) {}
            }
        }
    }
    function clearCacheScope(scope) {
        clearCacheProc.scope = scope;
        clearCacheProc.command = [backend, "clear-cache", scope];
        clearCacheProc.running = false;
        clearCacheProc.running = true;
    }
    Process {
        id: clearCacheProc
        property string scope: "all"
        stdout: StdioCollector {
            onStreamFinished: {
                s.loadCacheStats();
                if (clearCacheProc.scope === "all" || clearCacheProc.scope === "catalog") {
                    s.catalog = []; s.apps = []; s.catalogView = [];
                    s.loadCatalog(true);
                }
                if (clearCacheProc.scope === "all" || clearCacheProc.scope === "games")
                    s.loadGames(true);
                if (clearCacheProc.scope === "tasks")
                    tasksFile.reload();
                s.toast("delete_sweep", "Wyczyszczono pamięć podręczną", "Zakres: " + clearCacheProc.scope, null);
            }
        }
    }

    property var diagnostics: null
    property bool diagnosticsLoading: false
    function loadDiagnostics() {
        if (diagProc.running) return;
        diagnosticsLoading = true;
        diagProc.running = true;
    }
    Process {
        id: diagProc
        command: [s.backend, "diagnostics"]
        stdout: StdioCollector {
            onStreamFinished: {
                s.diagnosticsLoading = false;
                try { s.diagnostics = JSON.parse(text); } catch (e) {}
            }
        }
    }

    // ------------------------------------------------------------ pliki i GitHub
    function fileItem(path) {
        const fn = path.split("/").pop();
        return { source: "file", id: path, name: fn, icon: "", installed: false };
    }
    function installFile(path) {
        path = path.replace(/^file:\/\//, "");
        try { path = decodeURIComponent(path); } catch (e) {}
        if (path) enqueue("install", fileItem(path));
    }
    function pickFile() { if (!pickProc.running) pickProc.running = true; }
    Process {
        id: pickProc
        command: [s.backend, "pick-file"]
        stdout: StdioCollector {
            onStreamFinished: { try { const j = JSON.parse(text); if (j.path) s.installFile(j.path); } catch (e) {} }
        }
    }
    property var ghInfo: null
    property string ghError: ""
    property bool ghLoading: false
    function ghLookup(repo) {
        repo = repo.trim();
        if (!repo) return;
        ghLoading = true;
        ghError = "";
        ghInfo = null;
        ghProc.running = false;
        ghProc.command = [backend, "gh-assets", repo];
        ghProc.running = true;
    }
    Process {
        id: ghProc
        stdout: StdioCollector {
            onStreamFinished: {
                try {
                    const j = JSON.parse(text);
                    if (j.error) s.ghError = j.error; else s.ghInfo = j;
                } catch (e) { s.ghError = "Błąd odpowiedzi"; }
                s.ghLoading = false;
            }
        }
    }
    function ghItem(info) {
        return { source: "github", id: info.repo, name: info.name || info.repo, summary: info.description ?? "",
            icon: info.avatar ?? "", installed: false, auto: true };
    }
    function installAsset(info, asset) {
        enqueue("asset", Object.assign(ghItem(info), { asset: asset.name }));
    }

    // ------------------------------------------------------------ aktualizuj wszystko / automatycznie
    function updateEverything(includeSystem) {
        let n = 0;
        if (includeSystem && ((updates.arch?.length ?? 0) + (updates.aur?.length ?? 0)) > 0) { updateAll("arch"); n++; }
        if ((updates.flatpak?.length ?? 0) > 0) { updateAll("flatpak"); n++; }
        for (const src of ["appimage", "github"])
            for (const it of updates[src] ?? []) { enqueue("update", it); n++; }
        if (n === 0) toast("check_circle", "Wszystko aktualne", "", null);
        return n;
    }
    property bool autoPending: false
    Timer {
        id: autoTimer
        interval: s.autoUpdate === "6h" ? 6 * 3600 * 1000 : 24 * 3600 * 1000
        running: s.autoUpdate === "6h" || s.autoUpdate === "24h"
        repeat: true
        onTriggered: { s.autoPending = true; s.checkUpdates(); }
    }
    onAnyUpdatesLoadingChanged: {
        if (!anyUpdatesLoading && autoPending) {
            autoPending = false;
            const n = updateEverything(autoUpdateSystem);
            if (n > 0) toast("autorenew", "Automatyczne aktualizacje", "Dodano do kolejki: " + n, null);
        }
    }

    // ------------------------------------------------------------ gry i polecane
    property var games: ({})
    property bool gamesLoading: false
    property string gamesError: ""
    function loadGames(force) {
        if (gamesProc.running && !force) return;
        gamesProc.running = false;
        gamesLoading = true;
        gamesError = "";
        gamesProc.command = force ? [backend, "games", "--refresh"] : [backend, "games"];
        gamesProc.running = true;
    }
    Process {
        id: gamesProc
        stdout: StdioCollector {
            onStreamFinished: {
                try {
                    s.games = JSON.parse(text);
                    s.markUpdated("games");
                } catch (e) {
                    s.gamesError = "Nie udało się pobrać ofert gier";
                }
                s.gamesLoading = false;
            }
        }
    }
    readonly property var launchers: [
        ["com.valvesoftware.Steam", "Steam", "Największy sklep z grami, Proton uruchamia gry z Windows"],
        ["com.heroicgameslauncher.hgl", "Heroic", "Epic Games, GOG i Amazon Prime Gaming na Linuksie"],
        ["net.lutris.Lutris", "Lutris", "Jedno miejsce na gry z wielu sklepów i emulatorów"],
        ["com.usebottles.bottles", "Bottles", "Programy i gry z Windows w izolowanych butelkach"],
        ["io.itch.itch", "itch.io", "Niezależne gry prosto od twórców"],
        ["org.prismlauncher.PrismLauncher", "Prism Launcher", "Minecraft z modami i wieloma instancjami"],
        ["org.libretro.RetroArch", "RetroArch", "Emulatory konsol w jednym programie"],
        ["org.vinegarhq.Sober", "Sober", "Roblox na Linuksie"]]
    function catalogItem(source, id) {
        return catalog.find(x => x.source === source && x.id === id) ?? null;
    }

    property var featured: []
    function loadFeatured(force) {
        featuredProc.running = false;
        featuredProc.command = force ? [backend, "featured", "--refresh"] : [backend, "featured"];
        featuredProc.running = true;
    }
    Process {
        id: featuredProc
        stdout: StdioCollector {
            onStreamFinished: { try { s.featured = JSON.parse(text); } catch (e) {} }
        }
    }
    readonly property var featuredItems: featured.map(f => {
        const g = apps.find(a => a.variants.some(v => v.source === "flatpak" && v.id === f.id));
        return g ? Object.assign({ shot: f.shot }, g) : null;
    }).filter(x => x !== null)

    // ------------------------------------------------------------ ekran startowy
    property bool ready: false
    property bool minSplashDone: false
    Timer { interval: 550; running: true; onTriggered: s.minSplashDone = true }
    readonly property bool showSplash: !(ready && minSplashDone)
    onCatalogLoadingChanged: if (!catalogLoading) ready = true

    Process { id: moveProc }
    function dragWindow(offX, offY) {
        if (!Quickshell.env("HYPRLAND_INSTANCE_SIGNATURE") || moveProc.running || (Math.abs(offX) < 1 && Math.abs(offY) < 1))
            return;
        moveProc.command = ["hyprctl", "dispatch", 'hl.dsp.window.move({x=' + Math.round(offX) + ', y=' + Math.round(offY)
            + ', relative=true, window="title:^(KStore)$"})'];
        moveProc.running = true;
    }

    // ------------------------------------------------------------ auto-aktualizacje KStore
    property var selfUpdate: ({ ok: false, current: version, latest: version, hasUpdate: false, notes: "", htmlUrl: "https://github.com/RedPands2221/kstore/releases" })
    property bool selfChecking: false
    property bool selfUpdatedNeedsRestart: false
    property bool selfNotifiedOnce: false
    function checkSelfUpdate(manual) {
        selfChecking = true;
        selfCheckProc.manual = !!manual;
        selfCheckProc.running = false;
        selfCheckProc.running = true;
    }
    function installSelfUpdate() {
        const it = { source: "kstore", id: "self", name: "KStore " + (selfUpdate?.latest || ""), icon: "" };
        if (taskFor(it)) return;
        enqueue("selfupdate", it);
    }
    function restartApp() {
        saveNow();
        Quickshell.execDetached(["sh", "-c", "sleep 0.35; if command -v kstore >/dev/null 2>&1; then exec kstore; else exec quickshell -p \"$1/shell.qml\"; fi", "sh", dir]);
        Qt.quit();
    }
    Process {
        id: selfCheckProc
        property bool manual: false
        command: [s.backend, "self-check", s.version]
        stdout: StdioCollector {
            onStreamFinished: {
                s.selfChecking = false;
                try {
                    const j = JSON.parse(text);
                    s.selfUpdate = j;
                    if (j.hasUpdate) {
                        if (!s.selfNotifiedOnce || selfCheckProc.manual) {
                            s.selfNotifiedOnce = true;
                            s.toast("system_update", "Dostępny KStore " + j.latest, s.selfAutoUpdate ? "Rozpoczynam automatyczną aktualizację…" : "Kliknij przycisk aktualizacji", null);
                        }
                        if (s.selfAutoUpdate && !s.selfUpdatedNeedsRestart)
                            s.installSelfUpdate();
                    } else if (selfCheckProc.manual) {
                        if (j.ok) s.toast("verified", "KStore jest aktualny", "Masz najnowszą wersję " + s.version, null);
                        else s.toast("error", "Nie udało się sprawdzić wersji", j.error ?? "", null, true);
                    }
                } catch (e) {
                    if (selfCheckProc.manual) s.toast("error", "Błąd sprawdzania aktualizacji", "Nieprawidłowa odpowiedź", null, true);
                }
            }
        }
    }
    Timer {
        id: selfCheckTimer
        interval: Math.max(1, s.selfCheckHours) * 3600 * 1000
        repeat: true
        running: s.selfAutoCheck && s.settingsLoaded
        onTriggered: s.checkSelfUpdate(false)
    }

    Timer {
        id: startupUpdates; interval: 3200
        onTriggered: {
            if (s.autoUpdate !== "off") s.autoPending = true;
            if (s.checkUpdatesOnStart || s.autoUpdate !== "off") s.checkUpdates();
            if (s.selfAutoCheck) s.checkSelfUpdate(false);
        }
    }
    function clearCache() { clearCacheScope("all"); }

    Component.onCompleted: {
        if (Quickshell.env("KSTORE_START_HIDDEN") === "1")
            windowVisible = false;
        refreshStatus();
        loadCatalog(false);
        loadCollections(false);
        loadFeatured(false);
        loadGames(false);
        startupUpdates.start();
        const start = rememberLastPage && lastPage ? lastPage : defaultStartPage;
        if (start && start !== "home")
            go(start);
    }
}
