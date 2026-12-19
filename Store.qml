pragma Singleton
pragma ComponentBehavior: Bound
// Stan sklepu KStore: ustawienia, motyw, dane z backendu (kstore.py) i kolejka operacji.
import QtQuick
import Quickshell
import Quickshell.Io

Singleton {
    id: s

    readonly property string version: "7.2.0"
    readonly property string home: Quickshell.env("HOME")
    // katalog programu (działa zarówno lokalnie, jak i z pakietu /usr/share/kstore)
    readonly property string dir: String(Quickshell.shellDir).replace(/^file:\/\//, "").replace(/\/$/, "")
    readonly property string configHome: Quickshell.env("XDG_CONFIG_HOME") || home + "/.config"
    readonly property string cacheHome: Quickshell.env("XDG_CACHE_HOME") || home + "/.cache"
    readonly property string cacheDir: cacheHome + "/kstore"
    readonly property string py: dir + "/kstore.py"
    readonly property string backend: dir + "/kstore-backend"
    readonly property string settingsPath: configHome + "/kstore/settings.json"

    // ------------------------------------------------------------ ustawienia
    property string themeSource: "wallpaper"    // wallpaper | accent
    property string accent: "#6750a4"
    property string mode: "auto"                // auto | dark | light
    property string density: "normal"           // compact | normal | comfortable
    property string cardSize: "medium"          // small | medium | large
    property bool followShellTransparency: true
    property real transparency: 0.0             // 0..0.6 (gdy nie „jak w powłoce”)
    property real roundingScale: 1.0
    property bool animations: true
    property var sources: ({ arch: true, aur: true, flatpak: true, appimage: true, github: true })
    property string catalogSort: "recommended"  // recommended | az
    property var preferredSources: ["arch", "flatpak", "appimage", "aur", "github"]
    // układ
    property bool sidebarCollapsed: false
    property bool tabsCentered: true
    property bool showHero: true
    property var homeShelves: ({})          // { klucz półki: false } = ukryta
    // pobieranie i aktualizacje
    property bool desktopNotifications: true
    property bool checkUpdatesOnStart: true
    property string autoUpdate: "off"          // off | start | 6h | 24h
    property bool autoUpdateSystem: false      // także pacman/AUR (pyta o hasło)
    // Wine
    property bool wineSharedPrefix: false
    property int wineDpi: 96
    property bool hideInstalled: false
    property bool onlyVerified: false
    property var favorites: []
    // wygląd rozszerzony (7.0 / 7.1)
    property string bgStyle: "glass"           // tonal | glass | solid
    property string tabStyle: "pill"           // pill | underline | soft
    property string heroStyle: "banner"        // banner | compact
    property bool windowGradient: true
    property bool cardSourceTint: true
    property bool showSearchShortcut: true
    property bool showInstalledBadge: true
    property bool glassBorders: true
    property bool accentGlow: true
    property bool showStatusBar: true
    property bool showCardVotes: true
    property bool showQuickActions: true
    property bool heroAutoPlay: true
    property int heroInterval: 6               // sekundy (0 = wyłączone)
    property string defaultStartPage: "home"
    // auto-aktualizacje samego KStore
    property bool selfAutoCheck: true
    property bool selfAutoUpdate: false
    property int selfCheckHours: 6
    property string whatsNewSeen: ""

    property bool settingsLoaded: false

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

    readonly property var settingKeys: ["themeSource", "accent", "mode", "density", "cardSize",
        "followShellTransparency", "transparency", "roundingScale", "animations", "sources", "catalogSort", "hideInstalled", "onlyVerified", "favorites", "preferredSources",
        "sidebarCollapsed", "tabsCentered", "showHero", "homeShelves", "desktopNotifications", "checkUpdatesOnStart",
        "autoUpdate", "autoUpdateSystem", "wineSharedPrefix", "wineDpi",
        "bgStyle", "tabStyle", "heroStyle", "windowGradient", "cardSourceTint", "showSearchShortcut", "showInstalledBadge",
        "glassBorders", "accentGlow", "showStatusBar", "showCardVotes", "showQuickActions",
        "heroAutoPlay", "heroInterval", "defaultStartPage", "selfAutoCheck", "selfAutoUpdate", "selfCheckHours", "whatsNewSeen"]

    function resetSettings() {
        set("themeSource", "wallpaper");
        set("accent", "#6750a4");
        set("mode", "auto");
        set("density", "normal");
        set("cardSize", "medium");
        set("followShellTransparency", true);
        set("transparency", 0.0);
        set("roundingScale", 1.0);
        set("animations", true);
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
        set("showCardVotes", true);
        set("showQuickActions", true);
        set("heroAutoPlay", true);
        set("heroInterval", 6);
        set("defaultStartPage", "home");
        set("sidebarCollapsed", false);
        set("tabsCentered", true);
        set("showHero", true);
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
        interval: 400
        onTriggered: {
            const o = {};
            for (const k of s.settingKeys)
                o[k] = s[k];
            settingsFile.setText(JSON.stringify(o, null, 2) + "\n");
        }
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
        themeProc.command = ["python3", py, "theme", dark ? "dark" : "light",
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

    // Kolory z płynnym przejściem przy zmianie tapety / motywu
    property color colBackground: Qt.alpha(oled && useShellColors ? "#000000" : c("surface_container_low", dark ? "#1a1b21" : "#f4f3fa"), bgAlpha)
    property color colLayer1: c("surface_container", dark ? "#1e1f25" : "#eeedf4")
    property color colLayer2: c("surface_container_high", dark ? "#282a2f" : "#e9e7ef")
    property color colLayer3: c("surface_container_highest", dark ? "#33353a" : "#e3e1e9")
    property color colOnSurface: c("on_surface", dark ? "#e3e2e9" : "#1a1b21")
    property color colOnSurfaceVariant: c("on_surface_variant", dark ? "#c5c6d0" : "#45464f")
    property color colSubtext: c("outline", "#8f909a")
    property color colOutlineVariant: c("outline_variant", "#45464f")
    property color colPrimary: c("primary", "#b1c5ff")
    property color colOnPrimary: c("on_primary", "#162e60")
    property color colPrimaryContainer: c("primary_container", "#2f4578")
    property color colOnPrimaryContainer: c("on_primary_container", "#dae2ff")
    property color colSecondaryContainer: c("secondary_container", "#3f4759")
    property color colOnSecondaryContainer: c("on_secondary_container", "#dce2f9")
    property color colTertiaryContainer: c("tertiary_container", "#57395b")
    property color colOnTertiaryContainer: c("on_tertiary_container", "#fdd7fb")
    property color colErrorContainer: c("error_container", "#93000a")
    property color colOnErrorContainer: c("on_error_container", "#ffdad6")
    property color colError: c("error", "#ffb4ab")
    Behavior on colBackground { ColorAnimation { duration: 400 } }
    Behavior on colLayer1 { ColorAnimation { duration: 400 } }
    Behavior on colLayer2 { ColorAnimation { duration: 400 } }
    Behavior on colLayer3 { ColorAnimation { duration: 400 } }
    Behavior on colOnSurface { ColorAnimation { duration: 400 } }
    Behavior on colPrimary { ColorAnimation { duration: 400 } }
    Behavior on colPrimaryContainer { ColorAnimation { duration: 400 } }
    Behavior on colSecondaryContainer { ColorAnimation { duration: 400 } }
    Behavior on colTertiaryContainer { ColorAnimation { duration: 400 } }

    // Style powierzchni (glass / tonal / solid), obramowań i poświaty (7.0)
    readonly property color colPanelBg: bgStyle === "glass"
        ? Qt.alpha(colLayer1, Math.min(0.94, Math.max(0.68, bgAlpha)))
        : bgStyle === "solid" ? colLayer1 : Qt.alpha(colLayer1, Math.min(1, bgAlpha + 0.1))
    readonly property color colPanelBorder: glassBorders
        ? Qt.alpha(bgStyle === "glass" ? (dark ? "#ffffff" : colOnSurface) : colOutlineVariant, bgStyle === "glass" ? (dark ? 0.09 : 0.1) : 0.35)
        : "transparent"
    readonly property color colCardBg: bgStyle === "glass"
        ? Qt.alpha(colLayer2, dark ? 0.72 : 0.84) : colLayer2
    readonly property color colCardHover: bgStyle === "glass"
        ? Qt.alpha(colLayer3, dark ? 0.88 : 0.96) : colLayer3
    readonly property color colCardBorder: glassBorders
        ? Qt.alpha(dark ? "#ffffff" : colOnSurface, bgStyle === "glass" ? (dark ? 0.08 : 0.09) : 0.06)
        : "transparent"
    readonly property color colAccentGlow: accentGlow ? Qt.alpha(colPrimary, dark ? 0.24 : 0.15) : "transparent"

    readonly property string fontMain: "Google Sans Flex"
    readonly property string fontIcons: "Material Symbols Rounded"
    function r(v) { return Math.round(v * roundingScale); }
    readonly property var curveSpatial: [0.38, 1.21, 0.22, 1.00, 1, 1]
    readonly property var curveDecel: [0.05, 0.7, 0.1, 1, 1, 1]
    function dur(ms) { return animations ? ms : 0; }

    readonly property real densityFactor: density === "compact" ? 0.82 : density === "comfortable" ? 1.22 : 1
    readonly property int gap: Math.round(12 * densityFactor)
    readonly property int cardHeight: cardSize === "large" ? Math.round(214 * Math.min(densityFactor, 1.1))
        : cardSize === "small" ? Math.round(64 * densityFactor) : Math.round(116 * densityFactor)
    readonly property real minCardWidth: (cardSize === "large" ? 200 : cardSize === "small" ? 250 : 320) * densityFactor

    // ------------------------------------------------------------ źródła
    readonly property var sourceOrder: ["flatpak", "arch", "appimage", "github", "aur"]
    readonly property var pageOrderFiles: 0
    readonly property var sourceInfo: ({
        arch: { label: "Arch Linux", short: "Arch", icon: "inventory_2" },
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
            : src === "flatpak" ? colSecondaryContainer : src === "github" ? c("inverse_surface", "#e3e2e9") : colLayer3;
    }
    function sourceOnColor(src) {
        return src === "arch" ? colOnPrimaryContainer : src === "aur" ? colOnTertiaryContainer
            : src === "flatpak" ? colOnSecondaryContainer : src === "github" ? c("inverse_on_surface", "#2f3036") : colOnSurface;
    }

    // ------------------------------------------------------------ status systemu
    property var status: ({ flatpak: true, yay: true, fuse2: true, pacmanLocked: false })
    function refreshStatus() { statusProc.running = true; }
    Process {
        id: statusProc
        command: ["python3", s.py, "status"]
        stdout: StdioCollector {
            onStreamFinished: { try { s.status = JSON.parse(text); } catch (e) {} }
        }
    }

    // ------------------------------------------------------------ nawigacja
    property string page: "home"       // home | catalog | games | search | installed | updates | settings
    property string catalogSource: ""  // "" = wszystkie źródła
    property string backPage: "home"
    property string query: ""
    property var details: null          // element otwarty w widoku szczegółów
    property var lightbox: null         // { list: [adresy zrzutów], index }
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
    // kierunek przejścia stron (zgodny z kolejnością zakładek)
    readonly property var pageOrder: ({ home: 0, catalog: 1, collections: 1.5, games: 2, search: 1, installed: 3, favorites: 3.2, files: 3.5, updates: 4, cleanup: 4.5, settings: 5 })
    property int pageDir: 1
    function go(p, src) {
        pageDir = (pageOrder[p] ?? 0) >= (pageOrder[page] ?? 0) ? 1 : -1;
        details = null;
        if (page === "search" && p !== "search")
            query = "";
        page = p;
        if (p === "catalog") {
            catalogSource = src ?? "";
            category = "";
            refilterTimer.restart();
        }
        if (p === "collections" && collections.length === 0)
            loadCollections();
        if (p === "files")
            loadInstalled();
        if (p === "cleanup")
            loadCleanup();
        if (p === "installed" && installed.length === 0)
            loadInstalled();
        if (p === "updates" && !updatesChecked)
            checkUpdates();
    }

    // ------------------------------------------------------------ katalog (wszystkie aplikacje)
    property var catalog: []
    property var catalogView: []
    property var catalogErrors: ({})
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
    function loadCatalog() {
        catalogLoading = true;
        catalogStep = "Wczytuję katalog…";
        catalogProc.running = true;
    }
    Process {
        id: catalogProc
        command: ["python3", s.py, "catalog"]
        stdout: StdioCollector {
            onStreamFinished: {
                try {
                    const j = JSON.parse(text);
                    const items = j.items ?? [];
                    for (const x of items)
                        x._s = (x.name + " " + x.id + " " + x.summary).toLowerCase();
                    s.catalog = items;
                    s.apps = s.buildApps(items);
                    s.catalogErrors = j.errors ?? {};
                } catch (e) {
                    s.catalogErrors = { all: "Nie udało się wczytać katalogu" };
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
        interval: 120
        onTriggered: s.refilter()
    }
    // ---- scalanie tej samej aplikacji z różnych źródeł w jedną kartę ----
    // Klucz: identyfikator AppStream (Flathub ↔ Arch) albo znormalizowana nazwa.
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
            // nie łącz dwóch wariantów z tego samego źródła (np. dwa różne pakiety AUR)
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
    // wersja grupy widoczna na stronie konkretnego źródła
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
            if (q && !g._s.includes(q))
                continue;
            if (hideInstalled && g.variants.some(v => isInstalled(v)))
                continue;
            if (onlyVerified && !g.variants.some(v => v.verified))
                continue;
            for (const c of g.cats)
                counts[c] = (counts[c] ?? 0) + 1;
            counts[""] = (counts[""] ?? 0) + 1;
            if (category && !g.cats.includes(category))
                continue;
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
                    if (sa !== sb)
                        return sa - sb;
                }
                return a.rank - b.rank;
            });
        }
        categoryCounts = counts;
        catalogView = out;
    }

    // półki na stronie głównej (najpopularniejsze z kategorii)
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
    // podpowiedzi pod wyszukiwarką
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

    // ------------------------------------------------------------ wyszukiwanie
    property var results: ({ arch: [], aur: [], flatpak: [], appimage: [], github: [] })
    property var searching: ({})
    property var searchErrors: ({})
    property int searchSerial: 0
    Timer {
        id: searchTimer
        interval: 350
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
            if (page === "search")
                page = backPage;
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
                continue;
            }
            p.serial = searchSerial;
            p.command = ["python3", py, "search", src, q];
            searching = setKey(searching, src, true);
            p.running = true;
        }
    }
    readonly property var searchProcs: ({ arch: spArch, aur: spAur, flatpak: spFlatpak, appimage: spAppimage, github: spGithub })
    function onSearchDone(src, serial, text) {
        if (serial !== searchSerial)
            return;
        let list = [];
        let err = "";
        try {
            list = JSON.parse(text);
            if (list.length === 1 && list[0].error) {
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
    Process {
        id: spGithub
        property int serial: 0
        stdout: StdioCollector { onStreamFinished: s.onSearchDone("github", spGithub.serial, text) }
    }
    Process {
        id: spArch
        property int serial: 0
        stdout: StdioCollector { onStreamFinished: s.onSearchDone("arch", spArch.serial, text) }
    }
    Process {
        id: spAur
        property int serial: 0
        stdout: StdioCollector { onStreamFinished: s.onSearchDone("aur", spAur.serial, text) }
    }
    Process {
        id: spFlatpak
        property int serial: 0
        stdout: StdioCollector { onStreamFinished: s.onSearchDone("flatpak", spFlatpak.serial, text) }
    }
    Process {
        id: spAppimage
        property int serial: 0
        stdout: StdioCollector { onStreamFinished: s.onSearchDone("appimage", spAppimage.serial, text) }
    }

    // ------------------------------------------------------------ zainstalowane
    property var installed: []
    property var localAppImages: []
    property var localDebs: []
    property var localFiles: []
    property bool installedLoading: false
    function loadInstalled() {
        installedLoading = true;
        installedProc.running = true;
    }
    Process {
        id: installedProc
        command: ["python3", s.py, "installed"]
        stdout: StdioCollector {
            onStreamFinished: {
                try {
                    const j = JSON.parse(text);
                    s.installed = j.items ?? [];
                    s.localAppImages = j.local ?? [];
                    s.localDebs = j.debs ?? [];
                    s.localFiles = j.files ?? [];
                } catch (e) {}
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
    function checkUpdates(only) {
        updatesChecked = true;
        for (const src of sourceOrder) {
            if (only && only !== src)
                continue;
            if (!sources[src] || (src === "flatpak" && !status.flatpak)) {
                updates = setKey(updates, src, []);
                continue;
            }
            const p = updateProcs[src];
            if (p.running)
                continue;
            updatesLoading = setKey(updatesLoading, src, true);
            p.running = true;
        }
    }
    readonly property var updateProcs: ({ arch: upArch, aur: upAur, flatpak: upFlatpak, appimage: upAppimage, github: upGithub })
    function onUpdatesDone(src, text) {
        try {
            const j = JSON.parse(text);
            updates = setKey(updates, src, j.items ?? []);
            updateErrors = setKey(updateErrors, src, j.error ?? "");
        } catch (e) {}
        updatesLoading = setKey(updatesLoading, src, false);
    }
    Process {
        id: upGithub
        command: ["python3", s.py, "updates", "github"]
        stdout: StdioCollector { onStreamFinished: s.onUpdatesDone("github", text) }
    }
    Process {
        id: upArch
        command: ["python3", s.py, "updates", "arch"]
        stdout: StdioCollector { onStreamFinished: s.onUpdatesDone("arch", text) }
    }
    Process {
        id: upAur
        command: ["python3", s.py, "updates", "aur"]
        stdout: StdioCollector { onStreamFinished: s.onUpdatesDone("aur", text) }
    }
    Process {
        id: upFlatpak
        command: ["python3", s.py, "updates", "flatpak"]
        stdout: StdioCollector { onStreamFinished: s.onUpdatesDone("flatpak", text) }
    }
    Process {
        id: upAppimage
        command: ["python3", s.py, "updates", "appimage"]
        stdout: StdioCollector { onStreamFinished: s.onUpdatesDone("appimage", text) }
    }

    // ------------------------------------------------------------ szczegóły
    property var detailsData: null
    property bool detailsLoading: false
    function openDetails(it) {
        // dołącz inne źródła tej samej aplikacji, jeśli element przyszedł bez nich (np. z wyszukiwania)
        if (!it.variants) {
            const g = apps.find(a => a.variants.some(v => v.source === it.source && v.id === it.id));
            if (g) it = Object.assign({}, it, { variants: g.variants, cats: it.cats ?? g.cats });
        }
        closeMenu();
        details = it;
        detailsData = null;
        detailsLoading = true;
        detailsProc.running = false;
        detailsProc.command = ["python3", py, "details", it.source, it.id];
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
        Quickshell.execDetached(["python3", py, "launch", it.source, it.id]);
    }
    function openUrl(u) {
        if (u)
            Qt.openUrlExternally(u.startsWith("http") || u.startsWith("file:") ? u : "https://" + u);
    }


    // ------------------------------------------------------------ kolejka operacji
    // Zadania wykonuje niezależny proces (kstore-backend worker) – zamknięcie okna nie przerywa
    // pobierania. Stan czytamy z ~/.cache/kstore/tasks.json (odświeżany na żywo).
    property var tasks: []
    readonly property var activeTasks: tasks.filter(t => t.status === "queued" || t.status === "running")
    readonly property var current: tasks.find(t => t.status === "running") ?? null
    readonly property real progress: current ? (current.progress ?? -1) : -1
    readonly property string lastLine: current ? (current.line ?? "") : ""
    property var knownStatus: ({})
    property bool downloadsOpen: false
    property var toasts: []
    property int toastSerial: 0

    FileView {
        id: tasksFile
        path: s.cacheDir + "/tasks.json"
        printErrors: false
        watchChanges: true
        onFileChanged: reload()
        onLoaded: s.onTasks(text())
        onLoadFailed: s.tasks = []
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
        if (it.source === "system" && action === "cleanup") return ["python3", py, "cleanup", id];
        switch (it.source + "/" + action) {
        case "arch/install": return ["python3", py, "pacman", "-S", "--needed", "--noconfirm", id];
        case "arch/remove":
        case "aur/remove": return ["python3", py, "pacman", "-Rns", "--noconfirm", id];
        case "aur/install":
        case "aur/update": return ["python3", py, "yay", "-S", "--needed", id];
        case "flatpak/install": return ["python3", py, "flatpak-install", id];
        case "flatpak/remove": return ["flatpak", "uninstall", "-y", "--noninteractive",
            it.installation === "system" ? "--system" : "--user", id];
        case "flatpak/update": return ["flatpak", "update", "-y", "--noninteractive",
            it.installation === "system" ? "--system" : "--user", id];
        case "flatpak/updateall": return ["flatpak", "update", "-y", "--noninteractive"];
        case "appimage/install": return ["python3", py, "appimage-install", id];
        case "appimage/update": return ["python3", py, "appimage-update", id];
        case "appimage/remove": return ["python3", py, "appimage-remove", id];
        case "github/install": return ["python3", py, "gh-install", id];
        case "github/asset": return ["python3", py, "gh-install", id, it.asset];
        case "github/update": return ["python3", py, "gh-update", id];
        case "github/remove": return ["python3", py, "remove-entry", "github:" + id];
        case "wine/remove":
        case "portable/remove": return ["python3", py, "remove-entry", id];
        case "file/install": return ["python3", py, "file-install", id];
        case "system/wineextras": return ["python3", py, "pacman", "-S", "--needed", "--noconfirm", "wine-mono", "wine-gecko", "winetricks"];
        case "appimage-local/install": return ["python3", py, "appimage-add", id];
        case "deb/install": return ["sh", dir + "/deb-install.sh", id];
        case "github/deb": return ["sh", dir + "/deb-install.sh", "github:" + id];
        case "system/update": return status.yay ? ["python3", py, "yay", "-Syu"] : ["python3", py, "pacman", "-Syu", "--noconfirm"];
        case "system/flatpak": return ["python3", py, "pacman", "-S", "--needed", "--noconfirm", "flatpak"];
        case "system/fuse2": return ["python3", py, "pacman", "-S", "--needed", "--noconfirm", "fuse2"];
        case "kstore/selfupdate": return ["python3", py, "self-update"];
        }
        return null;
    }
    readonly property var actionLabels: ({ cleanup: "Porządki", asset: "Instalacja", wineextras: "Instalacja", deb: "Instalacja .deb", install: "Instalacja", remove: "Usuwanie", update: "Aktualizacja",
        updateall: "Aktualizacja", flatpak: "Instalacja", fuse2: "Instalacja", selfupdate: "Aktualizacja KStore" })

    function enqueue(action, it) {
        if (taskFor(it))
            return;
        const cmd = commandFor(action, it);
        if (!cmd)
            return;
        const slim = { source: it.source, id: it.id, name: it.name, icon: it.icon ?? "", installation: it.installation ?? "" };
        const t = { key: key(it), label: (actionLabels[action] ?? action) + ": " + it.name, action: action,
            item: slim, cmd: cmd,
            root: cmd[2] === "pacman" || (cmd[2] === "cleanup" && (cmd[3] === "orphans" || cmd[3] === "pacman-cache")) };
        // natychmiastowa informacja w UI, zanim worker zapisze stan
        tasks = tasks.concat([Object.assign({ id: "pending-" + Date.now(), status: "queued", progress: -1, line: "Dodano do kolejki" }, t)]);
        Quickshell.execDetached([backend, "enqueue", JSON.stringify(t)]);
        toast(action === "remove" ? "delete" : "download", t.label, cmd.includes("pacman") || cmd.includes("yay") || cmd[0] === "sh" ? "Dodano do kolejki – może pojawić się okno z hasłem" : "Dodano do pobierania", null);
    }
    function cancel(t) { Quickshell.execDetached([backend, "cancel", t.id]); }
    function retry(t) { Quickshell.execDetached([backend, "retry", t.id]); }
    function cancelQueued() { Quickshell.execDetached([backend, "cancel-queued"]); }
    function clearFinished() { Quickshell.execDetached([backend, "clear"]); }
    function updateAll(src) {
        if (src === "flatpak")
            enqueue("updateall", { source: "flatpak", id: "*", name: "wszystkie Flatpaki" });
        else if (src === "arch" || src === "aur")
            enqueue("update", { source: "system", id: "update", name: "system (pacman + AUR)" });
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
            toast("rocket_launch", "Zaktualizowano KStore!", "Uruchom ponownie w Ustawieniach lub kliknij ikonę restartu", null);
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
            checkUpdates(src === "system" ? undefined : (src === "appimage-local" ? "appimage" : src));
        if (details && key(details) === t.key)
            openDetails(details);
        if (page === "cleanup")
            loadCleanup();
    }

    // powiadomienia w oknie (dymki na dole)
    function toast(icon, title, body, openItem, error) {
        const tt = { id: ++toastSerial, icon: icon, title: title, body: body ?? "", item: openItem, error: !!error };
        toasts = toasts.concat([tt]).slice(-4);
    }
    function dismissToast(id) { toasts = toasts.filter(x => x.id !== id); }

    // ------------------------------------------------------------ wyniki wyszukiwania scalone w jedną listę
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

    // ------------------------------------------------------------ menu kontekstowe karty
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
        case "arch": return "sudo pacman -S " + it.id;
        case "aur": return (status.aurHelper || "yay") + " -S " + it.id;
        case "flatpak": return "flatpak install flathub " + it.id;
        case "github": return "kstore --github " + it.id;
        default: return it.id;
        }
    }
    function isFavorite(it) {
        if (!it) return false;
        const k = key(it);
        return (favorites ?? []).includes(k);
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
    function loadCollections() {
        collectionsLoading = true;
        collectionsProc.running = false;
        collectionsProc.running = true;
    }
    Process {
        id: collectionsProc
        command: ["python3", s.py, "collections"]
        stdout: StdioCollector {
            onStreamFinished: {
                try { s.collections = JSON.parse(text); } catch (e) { s.collections = []; }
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
        backupExportProc.running = true;
    }
    function importBackup() {
        backupLoading = true;
        backupImportProc.running = false;
        backupImportProc.running = true;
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
        command: ["python3", s.py, "backup-export"]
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
        command: ["python3", s.py, "backup-import"]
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
    function loadCleanup() { if (!cleanupProc.running) { cleanupLoading = true; cleanupProc.running = true; } }
    Process {
        id: cleanupProc
        command: ["python3", s.py, "cleanup-info"]
        stdout: StdioCollector {
            onStreamFinished: { try { s.cleanup = JSON.parse(text); } catch (e) {} s.cleanupLoading = false; }
        }
    }
    function runCleanup(what, label) { enqueue("cleanup", { source: "system", id: what, name: label }); }
    function fmtBytes(b) {
        b = b ?? 0;
        return b >= 1073741824 ? (b / 1073741824).toFixed(1) + " GB" : b >= 1048576 ? Math.round(b / 1048576) + " MB" : Math.round(b / 1024) + " KB";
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
        command: ["python3", s.py, "pick-file"]
        stdout: StdioCollector {
            onStreamFinished: { try { const j = JSON.parse(text); if (j.path) s.installFile(j.path); } catch (e) {} }
        }
    }
    // podgląd wydania GitHub: { repo, tag, name, description, avatar, assets: [...] }
    property var ghInfo: null
    property string ghError: ""
    property bool ghLoading: false
    function ghLookup(repo) {
        repo = repo.trim();
        if (!repo) return;
        ghLoading = true;
        ghError = "";
        ghInfo = null;
        ghProc.command = ["python3", py, "gh-assets", repo];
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
    function loadGames() {
        if (gamesLoading) return;
        gamesLoading = true;
        gamesProc.running = true;
    }
    Process {
        id: gamesProc
        command: ["python3", s.py, "games"]
        stdout: StdioCollector {
            onStreamFinished: {
                try { s.games = JSON.parse(text); } catch (e) {}
                s.gamesLoading = false;
            }
        }
    }
    // launchery gier: [id katalogu Flathub, nazwa, opis]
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
    Process {
        id: featuredProc
        command: ["python3", s.py, "featured"]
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
    Timer { interval: 650; running: true; onTriggered: s.minSplashDone = true }
    readonly property bool showSplash: !(ready && minSplashDone)
    onCatalogLoadingChanged: if (!catalogLoading) ready = true

    // przenoszenie okna przeciąganiem (przez Hyprland). offX/offY = przesunięcie kursora
    // względem punktu chwycenia; po przesunięciu okna kursor wraca do tego punktu.
    Process { id: moveProc }
    function dragWindow(offX, offY) {
        if (!Quickshell.env("HYPRLAND_INSTANCE_SIGNATURE") || moveProc.running || (Math.abs(offX) < 1 && Math.abs(offY) < 1))
            return;
        moveProc.command = ["hyprctl", "dispatch", 'hl.dsp.window.move({x=' + Math.round(offX) + ', y=' + Math.round(offY)
            + ', relative=true, window="title:^(KStore)$"})'];
        moveProc.running = true;
    }

    // ------------------------------------------------------------ auto-aktualizacje samego KStore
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
        Quickshell.execDetached(["sh", "-c", "sleep 0.35; if command -v kstore >/dev/null 2>&1; then exec kstore; else exec quickshell -p \"$1/shell.qml\"; fi", "sh", dir]);
        Qt.quit();
    }
    Process {
        id: selfCheckProc
        property bool manual: false
        command: ["python3", s.py, "self-check", s.version]
        stdout: StdioCollector {
            onStreamFinished: {
                s.selfChecking = false;
                try {
                    const j = JSON.parse(text);
                    s.selfUpdate = j;
                    if (j.hasUpdate) {
                        if (!s.selfNotifiedOnce || selfCheckProc.manual) {
                            s.selfNotifiedOnce = true;
                            s.toast("system_update", "Dostępny KStore " + j.latest, s.selfAutoUpdate ? "Rozpoczynam automatyczną aktualizację…" : "Kliknij „Nowa wersja” na górnym pasku", null);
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
        id: startupUpdates; interval: 4000
        onTriggered: {
            if (s.autoUpdate !== "off") s.autoPending = true;
            if (s.checkUpdatesOnStart || s.autoUpdate !== "off") s.checkUpdates();
            if (s.selfAutoCheck) s.checkSelfUpdate(false);
        }
    }
    function clearCache() {
        Quickshell.execDetached(["sh", "-c", 'cd "$1" 2>/dev/null && rm -f cat-*.json featured.json games-*.json flathub-*.json appimage-feed*.json arch-popularity.json', "sh", s.cacheDir]);
        catalog = []; apps = []; catalogView = [];
        cacheReload.start();
    }
    Timer { id: cacheReload; interval: 600; onTriggered: { s.loadCatalog(); s.loadGames(); } }
    Component.onCompleted: {
        refreshStatus();
        loadCatalog();
        loadCollections();
        startupUpdates.start();
        featuredProc.running = true;
        loadGames();
        if (defaultStartPage && defaultStartPage !== "home")
            go(defaultStartPage);
    }
}
