package main

import (
	"compress/gzip"
	"encoding/json"
	"encoding/xml"
	"fmt"
	"io"
	"net/url"
	"os"
	"path/filepath"
	"regexp"
	"sort"
	"strings"
	"sync"
	"time"
)

type curatedApp struct {
	ID        string
	Name      string
	Summary   string
	IconName  string
	Cats      []string
	Developer string
	Rank      int
}

type colPkg struct {
	Source string
	ID     string
	Label  string
}

type collectionDef struct {
	ID       string
	Group    string
	Title    string
	Subtitle string
	Icon     string
	Packages []colPkg
}

var normCatMap = map[string]string{
	"graphics": "graphics", "audiovideo": "multimedia", "audio": "multimedia", "video": "multimedia",
	"game": "games", "games": "games", "network": "internet", "office": "office",
	"development": "development", "education": "education", "science": "science",
	"system": "system", "settings": "system", "utility": "utility", "utilities": "utility",
}

func normCats(cats []string) []string {
	var res []string
	seen := map[string]bool{}
	for _, c := range cats {
		k := normCatMap[strings.ReplaceAll(strings.ToLower(strings.TrimSpace(c)), " ", "")]
		if k != "" && !seen[k] {
			seen[k] = true
			res = append(res, k)
		}
	}
	if res == nil {
		return []string{}
	}
	return res
}

var aurCatRules = []struct {
	cat string
	re  *regexp.Regexp
}{
	{"games", regexp.MustCompile(`(?i)\b(game|gaming|steam|proton|lutris|heroic|wine|minecraft|launcher|emulator|retro|fps|rpg|chess|tetris|godot|roblox|sober|vinegar|mangohud|gamescope|gamemode|mod|mods|modding|beammp|beamng|r2modman|thunderstore|nexus|reshade|vkbasalt|lsfg|pcsx2|rpcs3|duckstation|cemu|dolphin|ppsspp|openmw|gzdoom|devilution)\b`)},
	{"development", regexp.MustCompile(`(?i)\b(ide|editor|compiler|sdk|git|debug|programming|developer|agentic|antigravity|agy|python|rust|golang|node|npm|docker|kubernetes|neovim|vim|vscode|vscodium|zed|cursor|claude|copilot|api|postman|bruno|database|sql|terminal|shell|lsp|clang|cmake|dev|blockbench)\b`)},
	{"graphics", regexp.MustCompile(`(?i)\b(image|photo|paint|draw|svg|vector|3d|cad|blender|gimp|krita|inkscape|design|figma|screenshot|color|palette|upscale|upscaler|model|render|raw|exif|font)\b`)},
	{"multimedia", regexp.MustCompile(`(?i)\b(video|audio|music|player|mp3|flac|stream|streaming|podcast|radio|spotify|youtube|ffmpeg|obs|record|daw|synth|codec|subtitle|plex|jellyfin|stremio|tv|media|sound|pipewire|pulse|losslesscut)\b`)},
	{"internet", regexp.MustCompile(`(?i)\b(browser|web|http|vpn|proxy|torrent|mail|email|chat|discord|slack|telegram|signal|matrix|irc|ssh|ftp|sync|cloud|drive|dns|network|wifi|bluetooth|vesktop|equibop|zen-browser|chrome|brave|firefox|vivaldi|floorp|opera|arc|rustdesk|localsend|moonlight|sunshine)\b`)},
	{"office", regexp.MustCompile(`(?i)\b(office|pdf|document|markdown|note|notes|obsidian|logseq|notion|calendar|todo|task|spreadsheet|writer|presentation|latex|tex|book|ebook|reader|anki|dictionary|translate)\b`)},
	{"science", regexp.MustCompile(`(?i)\b(science|math|physics|chemistry|bio|gis|map|astronomy|matlab|julia|jupyter|ai|llm|ollama|cuda|rocm|neural|machine learning|whisper|stable diffusion)\b`)},
	{"education", regexp.MustCompile(`(?i)\b(education|learn|learning|flashcard|course|quiz|typing|school|university|study|language)\b`)},
	{"system", regexp.MustCompile(`(?i)\b(kernel|driver|nvidia|amdgpu|bootloader|grub|limine|systemd|hyprland|sway|wayland|xorg|wm|compositor|bar|waybar|rofi|launcher|theme|cursor|icon|gtk|qt|monitor|backup|snapshot|btrfs|timeshift|firewall|security|antivirus|polkit|daemon|service|pacman|aur|yay|paru|rgb|openrgb|cooling|coolercontrol|fan|gpu|overclock|lact|corectrl|sched|scx|remap)\b`)},
	{"utility", regexp.MustCompile(`(?i)\b(tool|utility|cli|archive|zip|clipboard|password|keepass|bitwarden|calculator|converter|finder|search|file manager|rename|diff|benchmark|disk|usb|iso|etcher|ventoy|qr|timer|clock|weather)\b`)},
}

func categorizeAUR(name, summary string) []string {
	text := name + " " + summary
	var cats []string
	for _, r := range aurCatRules {
		if r.re.MatchString(text) {
			cats = append(cats, r.cat)
			if len(cats) >= 2 {
				break
			}
		}
	}
	if len(cats) == 0 {
		return []string{"utility"}
	}
	return cats
}

var depFilter = map[string]bool{
	"avahi": true, "v4l-utils": true, "appstream": true, "cmake": true, "qt5-tools": true, "qt6-tools": true,
	"fwupd": true, "passim": true, "ethtool": true, "xorg-xkill": true, "nm-connection-editor": true,
	"gnome-keyring": true, "glib2": true, "gtk3": true, "gtk4": true, "gtk3-demos": true, "gtk4-demos": true,
	"qt6-base": true, "qt5-base": true, "electron": true, "openjdk-src": true, "bluez-utils": true,
	"hwloc": true, "lstopo": true, "util-linux": true, "htop": true, "xdg-desktop-portal-gtk": true,
	"uxterm": true, "xterm": true, "nvtop": true,
}

var extraArchCatalog = []curatedApp{
	{"antigravity", "Antigravity", "Google Antigravity 2.0: wieloagentowa platforma programistyczna", "antigravity", []string{"development", "science"}, "Google", 15},
	{"antigravity-cli", "Antigravity CLI", "Towarzyszące narzędzie CLI dla Google Antigravity (agy)", "antigravity", []string{"development", "science"}, "Google", 30},
	{"prismlauncher", "Prism Launcher", "Wieloinstancjowy launcher Minecraft open-source (Fabric, Forge, NeoForge, Modrinth, CurseForge)", "org.prismlauncher.PrismLauncher", []string{"games"}, "Prism Launcher", 40},
	{"modrinth-app", "Modrinth App", "Nowoczesny launcher Minecraft do modów i paczek modów Modrinth", "modrinth", []string{"games"}, "Modrinth", 42},
	{"heroic-games-launcher", "Heroic Games Launcher", "Open-source launcher do Epic Games, GOG i Amazon Games z obsługą Proton/Wine", "com.heroicgameslauncher.hgl", []string{"games"}, "Heroic", 20},
	{"faugus-launcher", "Faugus Launcher", "Lekki launcher gier Windows dla Linuksa (UMU / Proton)", "lutris", []string{"games"}, "Faugus", 26},
	{"protontricks", "Protontricks", "Narzędzie winetricks do prefiksów Proton (Steam): zależności i poprawki do gier", "com.github.Matoking.protontricks", []string{"games", "utility"}, "Matoking", 32},
	{"protonup-qt", "ProtonUp-Qt", "Instalator i menedżer GE-Proton, Luxtorpeda i Boxtron dla Steam i Lutris", "protonup-qt", []string{"games", "utility"}, "DavidoTek", 34},
	{"protonplus", "ProtonPlus", "Nowoczesny menedżer narzędzi zgodności Proton / Wine / DXVK", "protonplus", []string{"games", "utility"}, "Vysp3r", 36},
	{"obs-vkcapture", "OBS VkCapture", "Przechwytywanie gier Vulkan i OpenGL dla OBS Studio bez spadku FPS", "com.obsproject.Studio", []string{"games", "multimedia"}, "nowrep", 46},
	{"lact", "LACT", "Kontrola GPU (AMD/NVIDIA/Intel): taktowania, krzywe wentylatorów, limity mocy", "preferences-system-performance", []string{"system", "utility"}, "ilya-zlobintsev", 38},
	{"corectrl", "CoreCtrl", "Profile wydajności i napięć CPU/GPU per aplikacja", "corectrl", []string{"system", "utility"}, "CoreCtrl", 44},
	{"coolercontrol", "CoolerControl", "Monitorowanie temperatur i krzywe wentylatorów / chłodzenia wodnego", "org.coolercontrol.CoolerControl", []string{"system", "utility"}, "CoolerControl", 47},
	{"openrgb", "OpenRGB", "Sterowanie podświetleniem RGB klawiatur, myszek, płyt i kart bez oprogramowania producenta", "openrgb", []string{"system", "utility"}, "OpenRGB", 49},
	{"sunshine", "Sunshine", "Host streamingu gier o niskim opóźnieniu dla Moonlight", "com.moonlight_stream.Moonlight", []string{"games", "multimedia"}, "LizardByte", 50},
	{"moonlight-qt", "Moonlight", "Klient streamingu gier 4K/HDR z PC na inne urządzenia", "com.moonlight_stream.Moonlight", []string{"games", "internet"}, "Moonlight", 51},
	{"equibop", "Equibop", "Klient Discord z wbudowanym Equicord i poprawkami dla Linuksa/Waylanda", "discord", []string{"internet"}, "Equicord", 28},
	{"ghostty", "Ghostty", "Szybki, natywny emulator terminala z akceleracją GPU", "com.mitchellh.ghostty", []string{"development", "system"}, "Mitchell Hashimoto", 24},
	{"zed", "Zed", "Szybki edytor kodu i narzędzie do współpracy w czasie rzeczywistym", "zed", []string{"development"}, "Zed Industries", 22},
	{"rustdesk", "RustDesk", "Open-source pulpit zdalny napisany w Rust", "rustdesk", []string{"internet", "utility"}, "RustDesk", 39},
	{"dolphin-emu", "Dolphin Emulator", "Emulator konsol Nintendo GameCube i Wii z obsługą HD i modów tekstur", "dolphin-emu", []string{"games"}, "Dolphin Team", 53},
	{"ppsspp", "PPSSPP", "Szybki emulator konsoli PSP z obsługą wyższej rozdzielczości i shaderów", "org.ppsspp.PPSSPP", []string{"games"}, "PPSSPP", 54},
	{"openmw", "OpenMW", "Open-source silnik dla The Elder Scrolls III: Morrowind i nowoczesnych modów", "org.openmw.OpenMW.OpenCS", []string{"games"}, "OpenMW", 56},
}

var extraAURCatalog = []curatedApp{
	{"beammp-launcher", "BeamMP Launcher", "Oficjalny natywny launcher multiplayer BeamMP dla gry BeamNG.drive", "applications-games", []string{"games", "internet"}, "BeamMP", 12},
	{"r2modman-bin", "r2modman", "Menedżer modów Thunderstore dla Lethal Company, Risk of Rain 2, Valheim i innych gier", "applications-games", []string{"games", "utility"}, "ebkr", 16},
	{"nexusmods-app-bin", "Nexus Mods App", "Nowy oficjalny menedżer modów od Nexus Mods dla Linuksa i Windows", "applications-games", []string{"games", "utility"}, "Nexus Mods", 18},
	{"gale-bin", "Gale Mod Manager", "Lekki, nowoczesny klient Thunderstore do zarządzania paczkami modów", "applications-games", []string{"games", "utility"}, "Kesomannen", 25},
	{"limo", "Limo Mod Manager", "Prosty menedżer modów Qt dla gier na Linuksie (Nexus / profile)", "applications-games", []string{"games", "utility"}, "limo-dev", 35},
	{"modorganizer2-installer-bin", "Mod Organizer 2 Installer", "Instalator Mod Organizer 2 dla gier Bethesda (Skyrim, Fallout) pod Protonem", "applications-games", []string{"games", "utility"}, "rockerbacon", 37},
	{"hedgemodmanager-bin", "HedgeModManager", "Menedżer modów i kodów społeczności dla gier na silniku Hedgehog Engine", "applications-games", []string{"games", "utility"}, "thesupersonic16", 57},
	{"steamtinkerlaunch", "SteamTinkerLaunch", "Wrapper dla Steam: ReShade, mody, mangohud, własne skrypty i tweaki uruchamiania", "steam", []string{"games", "utility"}, "sonic2kk", 27},
	{"vkbasalt", "vkBasalt", "Warstwa post-processingu Vulkan: CAS sharpening, FXAA, SMAA, LUT i shadery ReShade", "preferences-desktop-display", []string{"games", "graphics"}, "DadSchoorse", 29},
	{"reshade-steam-proton-git", "ReShade for Proton", "Instalator ReShade i shaderów wizualnych do gier uruchamianych przez Steam / Proton", "preferences-desktop-display", []string{"games", "graphics"}, "kevinlekiller", 31},
	{"lsfg-vk", "lsfg-vk", "Generowanie klatek (Lossless Scaling Frame Generation) w grach na Linuksie", "speedometer", []string{"games", "system"}, "PancakeTAS", 33},
	{"pcsx2", "PCSX2", "Emulator konsoli PlayStation 2 z obsługą HD, wide-screen i patchy", "PCSX2", []string{"games"}, "PCSX2", 41},
	{"rpcs3-bin", "RPCS3", "Open-source emulator konsoli PlayStation 3", "rpcs3", []string{"games"}, "RPCS3", 43},
	{"duckstation-qt-bin", "DuckStation", "Szybki i dokładny emulator PlayStation 1 (PSX) z podbijaniem rozdzielczości", "applications-games", []string{"games"}, "Stenzek", 44},
	{"cemu", "Cemu", "Emulator konsoli Nintendo Wii U z pakietami graficznymi i modami", "applications-games", []string{"games"}, "Cemu", 46},
	{"gzdoom", "GZDoom", "Nowoczesny port silnika Doom obsługujący tysiące modów społeczności", "applications-games", []string{"games"}, "ZDoom", 52},
	{"devilutionx", "DevilutionX", "Open-source port Diablo i Hellfire z poprawkami HD i multiplayerem", "applications-games", []string{"games"}, "diasurgical", 59},
	{"input-remapper", "Input Remapper", "Mapowanie klawiszy, makr, myszek i padów dla X11 oraz Wayland", "input-gaming", []string{"system", "utility"}, "sezanzeb", 48},
	{"scx-manager-bin", "SCX Manager", "Graficzny menedżer schedulerów sched_ext (CachyOS) dla niższego input laga", "preferences-system-performance", []string{"system", "utility"}, "CachyOS", 50},
	{"bottles", "Bottles", "Wygodne zarządzanie środowiskami Wine / Proton i instalatorami Windows", "com.usebottles.bottles", []string{"games", "utility"}, "Bottles", 23},
	{"antigravity-ide", "Antigravity IDE", "Agentowe środowisko programistyczne Google (IDE)", "antigravity", []string{"development", "science"}, "Google", 45},
	{"minecraft-launcher", "Minecraft Launcher", "Oficjalny launcher Minecraft od Mojang / Microsoft", "minecraft-launcher", []string{"games"}, "Mojang Studios", 48},
	{"atlauncher-bin", "ATLauncher", "Launcher Minecraft z wbudowaną instalacją paczek modów", "atlauncher", []string{"games"}, "ATLauncher", 52},
	{"multimc-bin", "MultiMC", "Lekki launcher open-source do zarządzania wieloma instancjami Minecraft", "multimc", []string{"games"}, "MultiMC", 55},
	{"gdlauncher-carbon-bin", "GDLauncher Carbon", "Launcher Minecraft z nowoczesnym interfejsem i obsługą modpacków", "gdlauncher", []string{"games"}, "GorillaDevs", 58},
	{"xmclauncher-bin", "X Minecraft Launcher", "Nowoczesny launcher open-source (zgodny z EULA Mojang, konto Microsoft)", "minecraft", []string{"games"}, "Voxelum", 60},
	{"vesktop-bin", "Vesktop", "Klient Discord z wbudowanym Vencord i udostępnianiem ekranu z dźwiękiem", "dev.vencord.Vesktop", []string{"internet"}, "Vencord", 21},
	{"zen-browser-bin", "Zen Browser", "Szybka przeglądarka oparta na Firefox z pionowymi kartami i split-view", "firefox", []string{"internet"}, "Zen Team", 17},
	{"localsend-bin", "LocalSend", "Open-source zamiennik AirDrop do wysyłania plików w sieci lokalnej", "localsend", []string{"internet", "utility"}, "LocalSend", 19},
	{"blockbench-bin", "Blockbench", "Edytor modeli 3D low-poly i tekstur (m.in. mody i assety do gier)", "blockbench", []string{"graphics", "games"}, "JannisX11", 51},
	{"freetube-bin", "FreeTube", "Prywatny klient YouTube na pulpit bez reklam i śledzenia", "freetube", []string{"multimedia"}, "FreeTube", 36},
	{"spotube-bin", "Spotube", "Lekki open-source klient muzyki z obsługą wtyczek i tekstów piosenek", "spotube", []string{"multimedia"}, "KRTirtho", 42},
	{"stremio-linux-shell", "Stremio", "Centrum multimedialne z dodatkami do filmów, seriali i transmisji", "smartcode-stremio", []string{"multimedia"}, "Stremio", 44},
	{"losslesscut-bin", "LosslessCut", "Błyskawiczne przycinanie wideo i audio bez utraty jakości i ponownego kodowania", "losslesscut", []string{"multimedia"}, "mifi", 39},
	{"upscayl-bin", "Upscayl", "Powiększanie i wyostrzanie obrazów przy użyciu lokalnego AI", "upscayl", []string{"graphics", "science"}, "Upscayl", 40},
}

var iconOverrides = map[string]string{
	"antigravity": "antigravity", "antigravity-cli": "antigravity", "antigravity-ide": "antigravity",
	"prismlauncher": "org.prismlauncher.PrismLauncher", "modrinth-app": "modrinth",
	"atlauncher-bin": "atlauncher", "minecraft-launcher": "minecraft-launcher",
	"multimc-bin": "multimc", "gdlauncher-carbon-bin": "gdlauncher", "xmclauncher-bin": "minecraft",
	"beammp-launcher": "applications-games", "r2modman-bin": "applications-games",
	"nexusmods-app-bin": "applications-games", "gale-bin": "applications-games",
	"limo": "applications-games", "modorganizer2-installer-bin": "applications-games",
	"hedgemodmanager-bin": "applications-games", "steamtinkerlaunch": "steam",
	"vkbasalt": "preferences-desktop-display", "reshade-steam-proton-git": "preferences-desktop-display",
	"lsfg-vk": "speedometer", "heroic-games-launcher": "com.heroicgameslauncher.hgl",
	"faugus-launcher": "lutris", "protontricks": "com.github.Matoking.protontricks",
	"protonup-qt": "protonup-qt", "protonplus": "protonplus", "obs-vkcapture": "com.obsproject.Studio",
	"lact": "preferences-system-performance", "corectrl": "corectrl",
	"coolercontrol": "org.coolercontrol.CoolerControl", "openrgb": "openrgb",
	"sunshine": "com.moonlight_stream.Moonlight", "moonlight-qt": "com.moonlight_stream.Moonlight",
	"input-remapper": "input-gaming", "scx-manager-bin": "preferences-system-performance",
	"bottles": "com.usebottles.bottles", "pcsx2": "PCSX2", "dolphin-emu": "dolphin-emu",
	"rpcs3-bin": "rpcs3", "duckstation-qt-bin": "applications-games", "ppsspp": "org.ppsspp.PPSSPP",
	"cemu": "applications-games", "openmw": "org.openmw.OpenMW.OpenCS",
	"gzdoom": "applications-games", "devilutionx": "applications-games",
	"equibop": "discord", "vesktop-bin": "dev.vencord.Vesktop", "zen-browser-bin": "firefox",
	"ghostty": "com.mitchellh.ghostty", "zed": "zed", "rustdesk": "rustdesk", "localsend-bin": "localsend",
	"blockbench-bin": "blockbench", "freetube-bin": "freetube", "spotube-bin": "spotube",
	"stremio-linux-shell": "smartcode-stremio", "losslesscut-bin": "losslesscut", "upscayl-bin": "upscayl",
}

var archPicks = []string{
	"firefox", "chromium", "thunderbird", "discord", "telegram-desktop", "signal-desktop", "element-desktop",
	"qbittorrent", "transmission-gtk", "filezilla", "remmina",
	"vlc", "mpv", "gimp", "inkscape", "krita", "blender", "obs-studio", "kdenlive", "audacity", "handbrake",
	"darktable", "rawtherapee", "lmms", "shotcut", "flameshot", "ffmpeg", "yt-dlp",
	"libreoffice-fresh", "obsidian", "evince", "okular", "calibre", "zathura", "anki",
	"steam", "lutris", "gamemode", "mangohud", "gamescope", "wine", "winetricks", "goverlay",
	"retroarch", "prismlauncher", "modrinth-app", "godot",
	"heroic-games-launcher", "faugus-launcher", "protontricks", "protonup-qt", "protonplus",
	"obs-vkcapture", "sunshine", "moonlight-qt", "dolphin-emu", "ppsspp", "openmw",
	"neovim", "helix", "git", "lazygit", "github-cli", "ripgrep", "fd", "bat", "fzf", "jq", "eza", "zoxide",
	"starship", "tmux", "yazi", "docker", "podman", "python", "go", "rust", "cmake", "clang", "zed", "ghostty",
	"btop", "fastfetch", "htop", "keepassxc", "timeshift", "gparted", "baobab", "gnome-boxes", "virt-manager",
	"kitty", "alacritty", "foot", "waybar", "hyprlock", "hypridle", "grim", "slurp", "wl-clipboard", "cliphist",
	"swaync", "nwg-look", "ollama", "antigravity", "antigravity-cli",
	"lact", "corectrl", "coolercontrol", "openrgb", "equibop", "rustdesk",
}

var collections = []collectionDef{
	{
		ID: "gaming", Group: "gaming", Title: "Pakiet Gracza",
		Subtitle: "Steam, Lutris, MangoHud, GameMode, Wine i narzędzia do gier na Linuksie", Icon: "sports_esports",
		Packages: []colPkg{
			{"arch", "steam", "Steam"}, {"arch", "lutris", "Lutris"}, {"arch", "gamemode", "GameMode"},
			{"arch", "mangohud", "MangoHud"}, {"arch", "gamescope", "Gamescope"}, {"arch", "goverlay", "GOverlay"},
			{"arch", "wine", "Wine"}, {"arch", "winetricks", "Winetricks"}, {"arch", "discord", "Discord"},
			{"arch", "obs-studio", "OBS Studio"}, {"arch", "prismlauncher", "Prism Launcher"},
			{"aur", "heroic-games-launcher-bin", "Heroic Games Launcher"},
		},
	},
	{
		ID: "dev", Group: "dev", Title: "Programista",
		Subtitle: "Nowoczesne edytory, git, kontenery i szybkie narzędzia terminala", Icon: "code",
		Packages: []colPkg{
			{"arch", "neovim", "Neovim"}, {"arch", "helix", "Helix"}, {"arch", "git", "Git"},
			{"arch", "lazygit", "LazyGit"}, {"arch", "github-cli", "GitHub CLI"}, {"arch", "ripgrep", "ripgrep"},
			{"arch", "fd", "fd"}, {"arch", "bat", "bat"}, {"arch", "fzf", "fzf"}, {"arch", "eza", "eza"},
			{"arch", "jq", "jq"}, {"arch", "btop", "btop"}, {"arch", "starship", "Starship"},
			{"arch", "docker", "Docker"}, {"arch", "antigravity", "Antigravity"},
			{"arch", "antigravity-cli", "Antigravity CLI"}, {"aur", "antigravity-ide", "Antigravity IDE"},
			{"aur", "vscodium-bin", "VSCodium"},
		},
	},
	{
		ID: "creator", Group: "daily", Title: "Twórca i Multimedia",
		Subtitle: "Grafika 2D/3D, montaż wideo, audio i streaming", Icon: "palette",
		Packages: []colPkg{
			{"arch", "blender", "Blender"}, {"arch", "gimp", "GIMP"}, {"arch", "inkscape", "Inkscape"},
			{"arch", "krita", "Krita"}, {"arch", "kdenlive", "Kdenlive"}, {"arch", "obs-studio", "OBS Studio"},
			{"arch", "audacity", "Audacity"}, {"arch", "darktable", "Darktable"}, {"arch", "lmms", "LMMS"},
			{"arch", "handbrake", "HandBrake"}, {"arch", "vlc", "VLC"}, {"arch", "mpv", "mpv"},
		},
	},
	{
		ID: "daily", Group: "daily", Title: "Codzienny start",
		Subtitle: "Przeglądarka, komunikatory, hasła, biuro i udostępnianie plików", Icon: "home",
		Packages: []colPkg{
			{"arch", "firefox", "Firefox"}, {"arch", "thunderbird", "Thunderbird"},
			{"arch", "telegram-desktop", "Telegram"}, {"arch", "signal-desktop", "Signal"},
			{"arch", "qbittorrent", "qBittorrent"}, {"arch", "keepassxc", "KeePassXC"},
			{"arch", "libreoffice-fresh", "LibreOffice"}, {"arch", "flameshot", "Flameshot"},
			{"arch", "fastfetch", "fastfetch"}, {"aur", "localsend-bin", "LocalSend"},
		},
	},
	{
		ID: "wayland", Group: "system", Title: "Hyprland i Wayland",
		Subtitle: "Pasek, terminale, blokada ekranu, zrzuty i schowek dla Waylanda", Icon: "desktop_windows",
		Packages: []colPkg{
			{"arch", "waybar", "Waybar"}, {"arch", "kitty", "Kitty"}, {"arch", "foot", "Foot"},
			{"arch", "alacritty", "Alacritty"}, {"arch", "hyprlock", "hyprlock"}, {"arch", "hypridle", "hypridle"},
			{"arch", "grim", "grim"}, {"arch", "slurp", "slurp"}, {"arch", "wl-clipboard", "wl-clipboard"},
			{"arch", "cliphist", "cliphist"}, {"arch", "swaync", "SwayNC"}, {"arch", "nwg-look", "nwg-look"},
		},
	},
	{
		ID: "mods", Group: "gaming", Title: "BeamMP, Mody i Narzędzia do gier",
		Subtitle: "Multiplayer BeamMP, menedżery modów (r2modman, Nexus, MO2, Gale), shadery ReShade/vkBasalt i narzędzia Proton", Icon: "extension",
		Packages: []colPkg{
			{"aur", "beammp-launcher", "BeamMP Launcher"}, {"aur", "r2modman-bin", "r2modman"},
			{"aur", "nexusmods-app-bin", "Nexus Mods App"}, {"aur", "gale-bin", "Gale Mod Manager"},
			{"aur", "limo", "Limo Mod Manager"}, {"aur", "modorganizer2-installer-bin", "Mod Organizer 2"},
			{"aur", "hedgemodmanager-bin", "HedgeModManager"}, {"aur", "steamtinkerlaunch", "SteamTinkerLaunch"},
			{"aur", "vkbasalt", "vkBasalt"}, {"aur", "reshade-steam-proton-git", "ReShade for Proton"},
			{"arch", "protontricks", "Protontricks"}, {"arch", "protonup-qt", "ProtonUp-Qt"},
			{"arch", "protonplus", "ProtonPlus"}, {"aur", "lsfg-vk", "lsfg-vk"},
		},
	},
	{
		ID: "emulators", Group: "gaming", Title: "Emulatory i Klasyki",
		Subtitle: "RetroArch, PCSX2, Dolphin, RPCS3, DuckStation, PPSSPP, Cemu, OpenMW, GZDoom i DevilutionX", Icon: "stadia_controller",
		Packages: []colPkg{
			{"arch", "retroarch", "RetroArch"}, {"arch", "dolphin-emu", "Dolphin Emulator"},
			{"aur", "pcsx2", "PCSX2"}, {"aur", "rpcs3-bin", "RPCS3"}, {"aur", "duckstation-qt-bin", "DuckStation"},
			{"arch", "ppsspp", "PPSSPP"}, {"aur", "cemu", "Cemu"}, {"arch", "openmw", "OpenMW"},
			{"aur", "gzdoom", "GZDoom"}, {"aur", "devilutionx", "DevilutionX"},
		},
	},
	{
		ID: "streaming_hw", Group: "system", Title: "Sprzęt, RGB i Streaming",
		Subtitle: "Kontrola GPU/wentylatorów (LACT, CoreCtrl, CoolerControl), RGB, mapowanie padów i streaming gier", Icon: "memory",
		Packages: []colPkg{
			{"arch", "lact", "LACT"}, {"arch", "corectrl", "CoreCtrl"}, {"arch", "coolercontrol", "CoolerControl"},
			{"arch", "openrgb", "OpenRGB"}, {"aur", "input-remapper", "Input Remapper"},
			{"aur", "scx-manager-bin", "SCX Manager"}, {"arch", "sunshine", "Sunshine"},
			{"arch", "moonlight-qt", "Moonlight"}, {"arch", "obs-vkcapture", "OBS VkCapture"},
		},
	},
	{
		ID: "extras_apps", Group: "daily", Title: "Polecane aplikacje i Media",
		Subtitle: "Heroic, Faugus, Bottles, Vesktop, Equibop, Zen Browser, Ghostty, Zed, LocalSend, FreeTube, Upscayl i więcej", Icon: "auto_awesome",
		Packages: []colPkg{
			{"arch", "heroic-games-launcher", "Heroic Games Launcher"}, {"arch", "faugus-launcher", "Faugus Launcher"},
			{"aur", "bottles", "Bottles"}, {"arch", "equibop", "Equibop"}, {"aur", "vesktop-bin", "Vesktop"},
			{"aur", "zen-browser-bin", "Zen Browser"}, {"arch", "ghostty", "Ghostty"}, {"arch", "zed", "Zed"},
			{"arch", "rustdesk", "RustDesk"}, {"aur", "localsend-bin", "LocalSend"}, {"arch", "godot", "Godot"},
			{"aur", "blockbench-bin", "Blockbench"}, {"aur", "freetube-bin", "FreeTube"}, {"aur", "spotube-bin", "Spotube"},
			{"aur", "stremio-linux-shell", "Stremio"}, {"aur", "losslesscut-bin", "LosslessCut"}, {"aur", "upscayl-bin", "Upscayl"},
		},
	},
	{
		ID: "minecraft", Group: "gaming", Title: "Launchery Minecraft",
		Subtitle: "Oficjalne i open-source launchery Minecraft (wymagają konta Microsoft z licencją)", Icon: "deployed_code",
		Packages: []colPkg{
			{"arch", "prismlauncher", "Prism Launcher"}, {"arch", "modrinth-app", "Modrinth App"},
			{"aur", "minecraft-launcher", "Minecraft Launcher"}, {"aur", "atlauncher-bin", "ATLauncher"},
			{"aur", "multimc-bin", "MultiMC"}, {"aur", "gdlauncher-carbon-bin", "GDLauncher Carbon"},
			{"aur", "xmclauncher-bin", "X Minecraft Launcher"},
		},
	},
	{
		ID: "ai", Group: "dev", Title: "AI i Nauka",
		Subtitle: "Lokalne modele LLM, Python, notatki i środowiska obliczeniowe", Icon: "smart_toy",
		Packages: []colPkg{
			{"arch", "antigravity", "Antigravity"}, {"arch", "antigravity-cli", "Antigravity CLI"},
			{"aur", "antigravity-ide", "Antigravity IDE"}, {"arch", "ollama", "Ollama"},
			{"arch", "python", "Python"}, {"arch", "obsidian", "Obsidian"}, {"arch", "anki", "Anki"},
			{"arch", "zathura", "Zathura"}, {"arch", "calibre", "Calibre"}, {"aur", "lmstudio-bin", "LM Studio"},
		},
	},
}

// ---------- Data structures for cached feeds ----------

type feedEntry struct {
	Name    string   `json:"name"`
	Desc    string   `json:"desc"`
	Cat     []string `json:"cat"`
	Lic     string   `json:"lic"`
	Icon    string   `json:"icon"`
	Shots   []string `json:"shots"`
	Authors []string `json:"authors"`
	GH      string   `json:"gh"`
	DL      string   `json:"dl"`
}

func appImageFeed(force bool) ([]feedEntry, error) {
	return cachedLoad("appimage-feed-v2.json", 24*time.Hour, force, func() ([]feedEntry, error) {
		var raw struct {
			Items []struct {
				Name        string   `json:"name"`
				Description string   `json:"description"`
				Categories  []string `json:"categories"`
				License     string   `json:"license"`
				Icons       []string `json:"icons"`
				Screenshots []string `json:"screenshots"`
				Authors     []struct {
					Name any `json:"name"`
				} `json:"authors"`
				Links []struct {
					Type string `json:"type"`
					URL  string `json:"url"`
				} `json:"links"`
			} `json:"items"`
		}
		if err := httpJSON(feedURL, nil, nil, 60*time.Second, &raw); err != nil {
			return nil, err
		}
		slim := make([]feedEntry, 0, len(raw.Items))
		for _, it := range raw.Items {
			gh, dl := "", ""
			for _, l := range it.Links {
				switch l.Type {
				case "GitHub":
					gh = l.URL
				case "Download":
					dl = l.URL
				}
			}
			icon := ""
			if len(it.Icons) > 0 {
				icon = it.Icons[0]
			}
			var authors []string
			for _, a := range it.Authors {
				if a.Name != nil {
					if s := strings.TrimSpace(fmt.Sprint(a.Name)); s != "" {
						authors = append(authors, s)
					}
				}
			}
			slim = append(slim, feedEntry{
				Name: it.Name, Desc: stripHTML(it.Description), Cat: it.Categories,
				Lic: it.License, Icon: icon, Shots: it.Screenshots, Authors: authors, GH: gh, DL: dl,
			})
		}
		return slim, nil
	})
}

func appImageItemMap(it feedEntry, db map[string]map[string]any) map[string]any {
	inst, ok := db[it.Name]
	tag := ""
	if ok {
		tag = strFromMap(inst, "tag")
	}
	summ := strings.SplitN(it.Desc, "\n", 2)[0]
	if len([]rune(summ)) > 200 {
		summ = string([]rune(summ)[:200])
	}
	icon := ""
	if it.Icon != "" {
		icon = appImageDBURL + it.Icon
	}
	m := newItem("appimage", it.Name, it.Name, summ, tag, icon, "", ok)
	m["auto"] = it.GH != ""
	m["categories"] = it.Cat
	return m
}

type flathubCatEntry struct {
	ID       string   `json:"id"`
	Name     string   `json:"name"`
	Summary  string   `json:"summary"`
	Icon     string   `json:"icon"`
	Cats     []string `json:"cats"`
	Dev      string   `json:"dev"`
	Verified bool     `json:"verified"`
	Pop      int      `json:"pop"`
}

func catalogFlathub(force bool) ([]flathubCatEntry, error) {
	return cachedLoad("cat-flathub.json", 24*time.Hour, force, func() ([]flathubCatEntry, error) {
		stepMsg("Pobieram katalog Flathub…")
		var out []flathubCatEntry
		for page := 1; page <= 30; page++ {
			var d struct {
				TotalPages int `json:"totalPages"`
				Hits       []struct {
					AppID                string   `json:"app_id"`
					Name                 string   `json:"name"`
					Summary              string   `json:"summary"`
					Icon                 string   `json:"icon"`
					Type                 string   `json:"type"`
					MainCategories       string   `json:"main_categories"`
					SubCategories        []string `json:"sub_categories"`
					DeveloperName        string   `json:"developer_name"`
					VerificationVerified bool     `json:"verification_verified"`
					InstallsLastMonth    int      `json:"installs_last_month"`
				} `json:"hits"`
			}
			u := fmt.Sprintf("https://flathub.org/api/v2/collection/popular?page=%d&per_page=250", page)
			if err := httpJSON(u, nil, nil, 40*time.Second, &d); err != nil {
				if len(out) > 0 {
					break
				}
				return nil, err
			}
			for _, h := range d.Hits {
				tp := h.Type
				if tp == "" {
					tp = "desktop-application"
				}
				if tp != "desktop-application" && tp != "console-application" {
					continue
				}
				nm := h.Name
				if nm == "" {
					nm = h.AppID
				}
				rawCats := append([]string{h.MainCategories}, h.SubCategories...)
				out = append(out, flathubCatEntry{
					ID: h.AppID, Name: nm, Summary: h.Summary, Icon: h.Icon,
					Cats: normCats(rawCats), Dev: h.DeveloperName,
					Verified: h.VerificationVerified, Pop: h.InstallsLastMonth,
				})
			}
			if d.TotalPages <= 0 || page >= d.TotalPages {
				break
			}
		}
		return out, nil
	})
}

func mirrorURL(repo string) string {
	b, err := os.ReadFile("/etc/pacman.d/mirrorlist")
	if err == nil {
		re := regexp.MustCompile(`^\s*Server\s*=\s*(\S+)`)
		for _, line := range strings.Split(string(b), "\n") {
			if m := re.FindStringSubmatch(line); m != nil {
				u := strings.ReplaceAll(m[1], "$repo", repo)
				return strings.ReplaceAll(u, "$arch", "x86_64")
			}
		}
	}
	return fmt.Sprintf("https://geo.mirror.pkgbuild.com/%s/os/x86_64", repo)
}

type archCatEntry struct {
	ID      string   `json:"id"`
	Name    string   `json:"name"`
	Summary string   `json:"summary"`
	Icon    string   `json:"icon"`
	Cats    []string `json:"cats"`
	Repo    string   `json:"repo"`
	AppID   string   `json:"appid"`
}

func catalogArch(force bool) ([]archCatEntry, error) {
	_, o, _ := runCmd(20*time.Second, nil, "pacman", "-Si", "archlinux-appstream-data")
	infos := parsePacmanInfo(o)
	ver := ""
	if len(infos) > 0 {
		ver = infos[0]["Version"]
	}
	base := filepath.Join(cacheDir, "arch-appstream")
	stamp := filepath.Join(base, "version")
	outPath := filepath.Join(base, "apps.json")
	if !force {
		if sb, err := os.ReadFile(stamp); err == nil && strings.TrimSpace(string(sb)) == ver && ver != "" {
			if b, err := os.ReadFile(outPath); err == nil {
				var cached []archCatEntry
				if json.Unmarshal(b, &cached) == nil {
					return cached, nil
				}
			}
		}
	}
	if ver == "" {
		if b, err := os.ReadFile(outPath); err == nil {
			var stale []archCatEntry
			if json.Unmarshal(b, &stale) == nil {
				return stale, nil
			}
		}
		return nil, fmt.Errorf("brak archlinux-appstream-data w bazie pacmana")
	}
	stepMsg("Pobieram katalog aplikacji Arch (AppStream)…")
	_ = os.MkdirAll(base, 0o755)
	pkg := filepath.Join(base, "data.pkg.tar.zst")
	u := fmt.Sprintf("%s/archlinux-appstream-data-%s-any.pkg.tar.zst", mirrorURL("extra"), ver)
	data, err := httpBytes(u, nil, nil, 120*time.Second)
	if err != nil {
		return nil, err
	}
	if err := os.WriteFile(pkg, data, 0o644); err != nil {
		return nil, err
	}
	ex := filepath.Join(base, "x")
	_ = os.RemoveAll(ex)
	_ = os.MkdirAll(ex, 0o755)
	_, _, _ = runCmd(60*time.Second, nil, "bsdtar", "-xf", pkg, "-C", ex, "--include", "usr/share/swcatalog/*")
	_ = os.Remove(pkg)

	iconsDir := filepath.Join(base, "icons")
	_ = os.MkdirAll(iconsDir, 0o755)

	type convJob struct{ src, dst string }
	var toConvert []convJob
	apps := map[string]archCatEntry{}
	for _, repo := range []string{"core", "extra", "multilib"} {
		xp := filepath.Join(ex, "usr/share/swcatalog/xml", repo+".xml.gz")
		f, err := os.Open(xp)
		if err != nil {
			continue
		}
		gz, err := gzip.NewReader(f)
		if err != nil {
			f.Close()
			continue
		}
		var doc struct {
			Components []struct {
				Type    string `xml:"type,attr"`
				PkgName string `xml:"pkgname"`
				ID      string `xml:"id"`
				Names   []struct {
					Lang string `xml:"http://www.w3.org/XML/1998/namespace lang,attr"`
					Text string `xml:",chardata"`
				} `xml:"name"`
				Summaries []struct {
					Lang string `xml:"http://www.w3.org/XML/1998/namespace lang,attr"`
					Text string `xml:",chardata"`
				} `xml:"summary"`
				Cats  []string `xml:"categories>category"`
				Icons []struct {
					Type string `xml:"type,attr"`
					Text string `xml:",chardata"`
				} `xml:"icon"`
			} `xml:"component"`
		}
		_ = xml.NewDecoder(gz).Decode(&doc)
		gz.Close()
		f.Close()

		for _, c := range doc.Components {
			if c.Type != "desktop-application" && c.Type != "desktop" && c.Type != "console-application" {
				continue
			}
			if c.PkgName == "" {
				continue
			}
			if _, ok := apps[c.PkgName]; ok {
				continue
			}
			name := c.PkgName
			for _, n := range c.Names {
				if n.Lang == "" && strings.TrimSpace(n.Text) != "" {
					name = strings.TrimSpace(n.Text)
					break
				}
			}
			summ := ""
			for _, s := range c.Summaries {
				if s.Lang == "" && strings.TrimSpace(s.Text) != "" {
					summ = strings.TrimSpace(s.Text)
					break
				}
			}
			icon := ""
			for _, ic := range c.Icons {
				if ic.Type == "cached" && ic.Text != "" {
					src := filepath.Join(ex, "usr/share/swcatalog/icons", "archlinux-arch-"+repo, "64x64", ic.Text)
					if isFile(src) {
						stem := strings.TrimSuffix(ic.Text, filepath.Ext(ic.Text))
						dst := filepath.Join(iconsDir, stem+".png")
						if strings.HasSuffix(src, ".png") {
							_ = copyFile(src, dst)
						} else {
							toConvert = append(toConvert, convJob{src, dst})
						}
						icon = "file://" + dst
						break
					}
				}
			}
			apps[c.PkgName] = archCatEntry{
				ID: c.PkgName, Name: name, Summary: summ, Icon: icon,
				Cats: normCats(c.Cats), Repo: repo, AppID: c.ID,
			}
		}
	}
	if len(toConvert) > 0 && hasBin("djxl") {
		stepMsg(fmt.Sprintf("Przygotowuję ikony Arch (%d)…", len(toConvert)))
		for _, j := range toConvert {
			_, _, _ = runCmd(15*time.Second, nil, "djxl", j.src, j.dst, "--quiet")
		}
	}
	res := make([]archCatEntry, 0, len(apps))
	for _, a := range apps {
		if strings.HasPrefix(a.Icon, "file://") && !isFile(a.Icon[7:]) {
			a.Icon = ""
		}
		res = append(res, a)
	}
	_ = os.RemoveAll(ex)
	if b, err := json.Marshal(res); err == nil {
		_ = os.WriteFile(outPath, b, 0o644)
		_ = os.WriteFile(stamp, []byte(ver), 0o644)
	}
	return res, nil
}

func archPopularity(force bool) map[string]float64 {
	res, err := cachedLoad("arch-popularity.json", 7*24*time.Hour, force, func() (map[string]float64, error) {
		stepMsg("Pobieram statystyki popularności (pkgstats)…")
		pop := map[string]float64{}
		var mu sync.Mutex
		var wg sync.WaitGroup
		sem := make(chan struct{}, 4)
		for off := 0; off < 6000; off += 250 {
			wg.Add(1)
			go func(o int) {
				defer wg.Done()
				sem <- struct{}{}
				defer func() { <-sem }()
				var d struct {
					PackagePopularities []struct {
						Name       string  `json:"name"`
						Popularity float64 `json:"popularity"`
					} `json:"packagePopularities"`
				}
				u := fmt.Sprintf("https://pkgstats.archlinux.de/api/packages?limit=250&offset=%d", o)
				if err := httpJSON(u, nil, nil, 30*time.Second, &d); err == nil {
					mu.Lock()
					for _, p := range d.PackagePopularities {
						pop[p.Name] = p.Popularity
					}
					mu.Unlock()
				}
			}(off)
		}
		wg.Wait()
		if len(pop) == 0 {
			return nil, fmt.Errorf("pkgstats niedostępne")
		}
		return pop, nil
	})
	if err != nil {
		return map[string]float64{}
	}
	return res
}

type aurCatEntry struct {
	ID      string  `json:"id"`
	Name    string  `json:"name"`
	Summary string  `json:"summary"`
	Version string  `json:"version"`
	Pop     float64 `json:"pop"`
	Votes   int     `json:"votes"`
}

func catalogAUR(top int, force bool) ([]aurCatEntry, error) {
	return cachedLoad("cat-aur-v2.json", 24*time.Hour, force, func() ([]aurCatEntry, error) {
		stepMsg("Pobieram listę pakietów AUR…")
		raw, err := httpBytes("https://aur.archlinux.org/packages-meta-v1.json.gz", nil, nil, 120*time.Second)
		if err != nil {
			return nil, err
		}
		gz, err := gzip.NewReader(strings.NewReader(string(raw)))
		if err != nil {
			return nil, err
		}
		defer gz.Close()
		var data []struct {
			Name        string  `json:"Name"`
			Description string  `json:"Description"`
			Version     string  `json:"Version"`
			Popularity  float64 `json:"Popularity"`
			NumVotes    int     `json:"NumVotes"`
		}
		dec := json.NewDecoder(gz)
		if err := dec.Decode(&data); err != nil && err != io.EOF {
			return nil, err
		}
		filtered := make([]aurCatEntry, 0, len(data)/2)
		for _, d := range data {
			if d.Popularity <= 0 {
				continue
			}
			filtered = append(filtered, aurCatEntry{
				ID: d.Name, Name: d.Name, Summary: d.Description, Version: d.Version,
				Pop: float64(int(d.Popularity*1000+0.5)) / 1000, Votes: d.NumVotes,
			})
		}
		sort.Slice(filtered, func(i, j int) bool {
			return filtered[i].Pop > filtered[j].Pop
		})
		if len(filtered) > top {
			filtered = filtered[:top]
		}
		return filtered, nil
	})
}

type ghRepoEntry struct {
	FullName    string   `json:"full_name"`
	Name        string   `json:"name"`
	Description string   `json:"description"`
	Owner       struct {
		Login     string `json:"login"`
		AvatarURL string `json:"avatar_url"`
	} `json:"owner"`
	StargazersCount int      `json:"stargazers_count"`
	HTMLURL         string   `json:"html_url"`
	Topics          []string `json:"topics"`
	Archived        bool     `json:"archived"`
}

func ghItemMap(r ghRepoEntry, db map[string]map[string]any) map[string]any {
	key := "github:" + r.FullName
	_, inst := db[key]
	icon := ""
	if r.Owner.AvatarURL != "" {
		icon = r.Owner.AvatarURL + "&s=128"
	}
	m := newItem("github", r.FullName, r.Name, r.Description, "", icon, "", inst)
	m["stars"] = r.StargazersCount
	m["cats"] = []string{}
	m["developer"] = r.Owner.Login
	m["auto"] = true
	m["homepage"] = r.HTMLURL
	return m
}

func catalogGitHub(force bool) ([]ghRepoEntry, error) {
	return cachedLoad("cat-github-v2.json", 24*time.Hour, force, func() ([]ghRepoEntry, error) {
		stepMsg("Pobieram popularne projekty z GitHuba…")
		queries := []struct {
			q     string
			pages []int
		}{
			{"topic:appimage", []int{1, 2, 3}},
			{"topic:linux-app", []int{1, 2}},
			{"topic:hyprland", []int{1}},
			{"topic:wayland", []int{1}},
		}
		var mu sync.Mutex
		seen := map[string]ghRepoEntry{}
		var wg sync.WaitGroup
		sem := make(chan struct{}, 2)
		for _, q := range queries {
			for _, page := range q.pages {
				wg.Add(1)
				go func(query string, pg int) {
					defer wg.Done()
					sem <- struct{}{}
					defer func() { <-sem }()
					u := fmt.Sprintf("https://api.github.com/search/repositories?q=%s&sort=stars&per_page=100&page=%d",
						url.QueryEscape(query), pg)
					var d struct {
						Items []ghRepoEntry `json:"items"`
					}
					if err := httpJSON(u, nil, map[string]string{"Accept": "application/vnd.github+json"}, 25*time.Second, &d); err != nil {
						return
					}
					mu.Lock()
					for _, r := range d.Items {
						if r.Archived {
							continue
						}
						k := strings.ToLower(r.FullName)
						if _, ok := seen[k]; !ok {
							seen[k] = r
						}
					}
					mu.Unlock()
				}(q.q, page)
			}
		}
		wg.Wait()
		if len(seen) == 0 {
			return nil, fmt.Errorf("GitHub niedostępny")
		}
		out := make([]ghRepoEntry, 0, len(seen))
		for _, r := range seen {
			out = append(out, r)
		}
		sort.Slice(out, func(i, j int) bool {
			return out[i].StargazersCount > out[j].StargazersCount
		})
		if len(out) > 500 {
			out = out[:500]
		}
		return out, nil
	})
}

func cmdCatalog(force bool) map[string]any {
	t0 := time.Now()
	d := detectDistro()
	var instP map[string]string
	var instF map[string]flatpakEntry
	var db map[string]map[string]any

	var wgLocal sync.WaitGroup
	wgLocal.Add(3)
	go func() { defer wgLocal.Done(); instP = installedPackagesMap() }()
	go func() { defer wgLocal.Done(); instF = flatpakInstalled() }()
	go func() { defer wgLocal.Done(); db = dbLoad() }()

	var (
		flathub []flathubCatEntry
		fhErr   error
		arch    []archCatEntry
		archErr error
		pop     map[string]float64
		aiFeed  []feedEntry
		aiErr   error
		ghList  []ghRepoEntry
		ghErr   error
		aurList []aurCatEntry
		aurErr  error
	)
	var wg sync.WaitGroup
	if d.NativePM == "arch" {
		wg.Add(6)
		go func() { defer wg.Done(); flathub, fhErr = catalogFlathub(force) }()
		go func() { defer wg.Done(); arch, archErr = catalogArch(force) }()
		go func() { defer wg.Done(); pop = archPopularity(force) }()
		go func() { defer wg.Done(); aiFeed, aiErr = appImageFeed(force) }()
		go func() { defer wg.Done(); ghList, ghErr = catalogGitHub(force) }()
		go func() { defer wg.Done(); aurList, aurErr = catalogAUR(5000, force) }()
	} else {
		wg.Add(3)
		go func() { defer wg.Done(); flathub, fhErr = catalogFlathub(force) }()
		go func() { defer wg.Done(); aiFeed, aiErr = appImageFeed(force) }()
		go func() { defer wg.Done(); ghList, ghErr = catalogGitHub(force) }()
	}
	wg.Wait()
	wgLocal.Wait()

	res := make([]map[string]any, 0, len(flathub)+len(arch)+len(aiFeed)+len(ghList)+len(aurList)+64)
	errorsMap := map[string]string{}
	seenArch := map[string]bool{}
	seenAUR := map[string]bool{}

	if fhErr != nil {
		errorsMap["flatpak"] = fhErr.Error()
	} else {
		for i, a := range flathub {
			_, installed := instF[a.ID]
			m := newItem("flatpak", a.ID, a.Name, a.Summary, "", a.Icon, "", installed)
			m["cats"] = a.Cats
			m["developer"] = a.Dev
			m["verified"] = a.Verified
			m["rank"] = i
			res = append(res, m)
		}
	}

	if d.NativePM != "arch" {
		res = append(res, nativeCatalogItems(d, instP)...)
	} else {
		if archErr != nil {
			errorsMap["arch"] = archErr.Error()
		} else {
			for dep := range depFilter {
				delete(pop, dep)
			}
			sort.SliceStable(arch, func(i, j int) bool {
				pi, pj := pop[arch[i].ID], pop[arch[j].ID]
				if pi != pj {
					return pi > pj
				}
				return strings.ToLower(arch[i].Name) < strings.ToLower(arch[j].Name)
			})
			for i, a := range arch {
				seenArch[a.ID] = true
				_, installed := instP[a.ID]
				m := newItem("arch", a.ID, a.Name, a.Summary, "", a.Icon, a.ID, installed)
				m["cats"] = a.Cats
				m["repo"] = a.Repo
				m["rank"] = i
				m["appid"] = strings.TrimSuffix(a.AppID, ".desktop")
				res = append(res, m)
			}
		}

		var extraIDs []string
		for _, e := range extraArchCatalog {
			if !seenArch[e.ID] {
				extraIDs = append(extraIDs, e.ID)
			}
		}
		extraInfo := map[string]map[string]string{}
		if len(extraIDs) > 0 {
			cmdArgs := append([]string{"-Si"}, extraIDs...)
			_, eo, _ := runCmd(20*time.Second, nil, "pacman", cmdArgs...)
			for _, p := range parsePacmanInfo(eo) {
				if n := p["Name"]; n != "" {
					extraInfo[n] = p
				}
			}
		}
		for _, e := range extraArchCatalog {
			if seenArch[e.ID] {
				continue
			}
			_, installed := instP[e.ID]
			if pi, ok := extraInfo[e.ID]; ok {
				seenArch[e.ID] = true
				summ := e.Summary
				if summ == "" {
					summ = pi["Description"]
				}
				m := newItem("arch", e.ID, e.Name, summ, pi["Version"], "", e.IconName, installed)
				m["cats"] = e.Cats
				m["repo"] = pi["Repository"]
				m["developer"] = e.Developer
				m["rank"] = e.Rank
				m["appid"] = e.ID
				res = append(res, m)
			} else {
				seenAUR[e.ID] = true
				m := newItem("aur", e.ID, e.Name, e.Summary, "", "", e.IconName, installed)
				m["cats"] = e.Cats
				m["developer"] = e.Developer
				m["rank"] = e.Rank
				res = append(res, m)
			}
		}
	}

	if aiErr != nil {
		errorsMap["appimage"] = aiErr.Error()
	} else {
		fpop := map[string]int{}
		for i, a := range flathub {
			nk := normKey(a.Name)
			if _, ok := fpop[nk]; !ok {
				fpop[nk] = i
			}
		}
		type rankedAI struct {
			it   feedEntry
			p    int
			gh   int
			sh   int
			icon int
		}
		arr := make([]rankedAI, len(aiFeed))
		for i, it := range aiFeed {
			p, ok := fpop[normKey(it.Name)]
			if !ok {
				p = 1_000_000
			}
			gh, sh, ic := 1, 1, 1
			if it.GH != "" {
				gh = 0
			}
			if len(it.Shots) > 0 {
				sh = 0
			}
			if it.Icon != "" {
				ic = 0
			}
			arr[i] = rankedAI{it, p, gh, sh, ic}
		}
		sort.SliceStable(arr, func(i, j int) bool {
			if arr[i].p != arr[j].p {
				return arr[i].p < arr[j].p
			}
			if arr[i].gh != arr[j].gh {
				return arr[i].gh < arr[j].gh
			}
			if arr[i].sh != arr[j].sh {
				return arr[i].sh < arr[j].sh
			}
			return arr[i].icon < arr[j].icon
		})
		for i, r := range arr {
			x := appImageItemMap(r.it, db)
			x["cats"] = normCats(r.it.Cat)
			x["rank"] = i
			res = append(res, x)
		}
	}

	if ghErr != nil {
		errorsMap["github"] = ghErr.Error()
	} else {
		for i, r := range ghList {
			x := ghItemMap(r, db)
			x["rank"] = i
			res = append(res, x)
		}
	}

	if d.SupportsAUR {
		if aurErr != nil {
			errorsMap["aur"] = aurErr.Error()
		} else {
			for i, a := range aurList {
				if seenAUR[a.ID] {
					continue
				}
				seenAUR[a.ID] = true
				_, installed := instP[a.ID]
				m := newItem("aur", a.ID, a.Name, a.Summary, a.Version, "", a.ID, installed)
				m["cats"] = categorizeAUR(a.Name, a.Summary)
				m["votes"] = a.Votes
				m["pop"] = a.Pop
				m["rank"] = i
				res = append(res, m)
			}
		}

		for _, e := range extraAURCatalog {
			if seenAUR[e.ID] {
				continue
			}
			seenAUR[e.ID] = true
			_, installed := instP[e.ID]
			m := newItem("aur", e.ID, e.Name, e.Summary, "", "", e.IconName, installed)
			m["cats"] = e.Cats
			m["developer"] = e.Developer
			m["rank"] = e.Rank
			res = append(res, m)
		}
	}

	return map[string]any{
		"items":     res,
		"errors":    errorsMap,
		"elapsedMs": time.Since(t0).Milliseconds(),
		"updatedAt": time.Now().Unix(),
	}
}

func cmdCollections(force bool) []map[string]any {
	d := detectDistro()
	var instP map[string]string
	var instF map[string]flatpakEntry
	var wg sync.WaitGroup
	wg.Add(2)
	go func() { defer wg.Done(); instP = installedPackagesMap() }()
	go func() { defer wg.Done(); instF = flatpakInstalled() }()

	archInfo := map[string]map[string]string{}
	aurCache := map[string]aurCatEntry{}
	if d.NativePM == "arch" {
		archSet := map[string]bool{}
		for _, col := range collections {
			for _, p := range col.Packages {
				if p.Source == "arch" {
					archSet[p.ID] = true
				}
			}
		}
		archIDs := make([]string, 0, len(archSet))
		for id := range archSet {
			archIDs = append(archIDs, id)
		}
		sort.Strings(archIDs)
		if len(archIDs) > 0 {
			cmdArgs := append([]string{"-Si"}, archIDs...)
			_, o, _ := runCmd(30*time.Second, nil, "pacman", cmdArgs...)
			for _, p := range parsePacmanInfo(o) {
				if n := p["Name"]; n != "" {
					archInfo[n] = p
				}
			}
		}
		if list, err := catalogAUR(5000, force); err == nil {
			for _, a := range list {
				aurCache[a.ID] = a
			}
		}
	}
	wg.Wait()

	// On non-Arch distros, map curated universalApps by normalized name for native package names.
	uniByName := map[string]string{}
	if d.NativePM != "arch" && d.NativePM != "none" {
		for _, u := range universalApps {
			if pkg := u.pkg[d.NativePM]; pkg != "" {
				uniByName[normKey(u.name)] = pkg
				uniByName[normKey(u.icon)] = pkg
			}
		}
	}

	outCols := make([]map[string]any, 0, len(collections))
	for _, col := range collections {
		pkgs := make([]map[string]any, 0, len(col.Packages))
		instCnt := 0
		for _, p := range col.Packages {
			if d.NativePM != "arch" {
				if p.Source == "aur" {
					continue
				}
				pkgID := p.ID
				if mapped := uniByName[normKey(p.Label)]; mapped != "" {
					pkgID = mapped
				} else if mapped := uniByName[normKey(p.ID)]; mapped != "" {
					pkgID = mapped
				} else if d.NativePM == "none" {
					continue
				} else if instP[pkgID] == "" {
					continue
				}
				_, installed := instP[pkgID]
				if !installed {
					if idx := strings.IndexByte(pkgID, '/'); idx >= 0 {
						_, installed = instP[pkgID[idx+1:]]
					}
				}
				if installed {
					instCnt++
				}
				icName := iconOverrides[p.ID]
				if icName == "" {
					icName = p.ID
				}
				m := newItem("arch", pkgID, p.Label, "", instP[pkgID], "", icName, installed)
				m["repo"] = d.NativeShort
				m["pm"] = d.NativePM
				pkgs = append(pkgs, m)
				continue
			}
			installed := false
			if p.Source == "flatpak" {
				_, installed = instF[p.ID]
			} else {
				_, installed = instP[p.ID]
			}
			if installed {
				instCnt++
			}
			icName := iconOverrides[p.ID]
			if icName == "" {
				if strings.HasPrefix(p.ID, "antigravity") {
					icName = "antigravity"
				} else {
					icName = p.ID
				}
			}
			switch {
			case p.Source == "arch" && archInfo[p.ID] != nil:
				pi := archInfo[p.ID]
				m := newItem("arch", p.ID, p.Label, pi["Description"], pi["Version"], "", icName, installed)
				m["repo"] = pi["Repository"]
				pkgs = append(pkgs, m)
			case p.Source == "arch":
				if installed {
					pkgs = append(pkgs, newItem("arch", p.ID, p.Label, "", "", "", icName, true))
				} else if a, ok := aurCache[p.ID]; ok {
					m := newItem("aur", p.ID, p.Label, a.Summary, a.Version, "", icName, false)
					m["votes"] = a.Votes
					pkgs = append(pkgs, m)
				} else if strings.HasPrefix(p.ID, "antigravity") {
					pkgs = append(pkgs, newItem("aur", p.ID, p.Label, "Google Antigravity (AUR)", "", "", icName, false))
				}
			case p.Source == "aur":
				a := aurCache[p.ID]
				m := newItem("aur", p.ID, p.Label, a.Summary, a.Version, "", icName, installed)
				m["votes"] = a.Votes
				pkgs = append(pkgs, m)
			}
		}
		if d.NativePM != "arch" && len(pkgs) == 0 {
			continue
		}
		outCols = append(outCols, map[string]any{
			"id":             col.ID,
			"group":          col.Group,
			"title":          col.Title,
			"subtitle":       col.Subtitle,
			"icon":           col.Icon,
			"installedCount": instCnt,
			"totalCount":     len(pkgs),
			"items":          pkgs,
		})
	}
	return outCols
}

func cmdGames(force bool) map[string]any {
	res := map[string]any{
		"epic":          []any{},
		"steamSpecials": []any{},
		"steamTop":      []any{},
		"errors":        map[string]string{},
	}
	errs := map[string]string{}
	var epicList []map[string]any
	var steamData map[string][]map[string]any
	var epicErr, steamErr error
	var wg sync.WaitGroup
	wg.Add(2)
	go func() {
		defer wg.Done()
		epicList, epicErr = cachedLoad("games-epic.json", 3*time.Hour, force, func() ([]map[string]any, error) {
			var d struct {
				Data struct {
					Catalog struct {
						SearchStore struct {
							Elements []struct {
								Title       string `json:"title"`
								Description string `json:"description"`
								ProductSlug string `json:"productSlug"`
								URLSlug     string `json:"urlSlug"`
								CatalogNs   struct {
									Mappings []struct {
										PageSlug string `json:"pageSlug"`
									} `json:"mappings"`
								} `json:"catalogNs"`
								KeyImages []struct {
									Type string `json:"type"`
									URL  string `json:"url"`
								} `json:"keyImages"`
								Price struct {
									TotalPrice struct {
										FmtPrice struct {
											OriginalPrice string `json:"originalPrice"`
										} `json:"fmtPrice"`
									} `json:"totalPrice"`
								} `json:"price"`
								Promotions *struct {
									PromotionalOffers []struct {
										PromotionalOffers []struct {
											StartDate       string `json:"startDate"`
											EndDate         string `json:"endDate"`
											DiscountSetting struct {
												DiscountPercentage int `json:"discountPercentage"`
											} `json:"discountSetting"`
										} `json:"promotionalOffers"`
									} `json:"promotionalOffers"`
									UpcomingPromotionalOffers []struct {
										PromotionalOffers []struct {
											StartDate       string `json:"startDate"`
											EndDate         string `json:"endDate"`
											DiscountSetting struct {
												DiscountPercentage int `json:"discountPercentage"`
											} `json:"discountSetting"`
										} `json:"promotionalOffers"`
									} `json:"upcomingPromotionalOffers"`
								} `json:"promotions"`
							} `json:"elements"`
						} `json:"searchStore"`
					} `json:"Catalog"`
				} `json:"data"`
			}
			u := "https://store-site-backend-static.ak.epicgames.com/freeGamesPromotions?locale=pl&country=PL&allowCountries=PL"
			if err := httpJSON(u, nil, nil, 25*time.Second, &d); err != nil {
				return nil, err
			}
			out := []map[string]any{}
			for _, e := range d.Data.Catalog.SearchStore.Elements {
				if e.Promotions == nil {
					continue
				}
				var cur, up []struct {
					Start, End string
				}
				for _, p := range e.Promotions.PromotionalOffers {
					for _, o := range p.PromotionalOffers {
						if o.DiscountSetting.DiscountPercentage == 0 {
							cur = append(cur, struct{ Start, End string }{o.StartDate, o.EndDate})
						}
					}
				}
				for _, p := range e.Promotions.UpcomingPromotionalOffers {
					for _, o := range p.PromotionalOffers {
						if o.DiscountSetting.DiscountPercentage == 0 {
							up = append(up, struct{ Start, End string }{o.StartDate, o.EndDate})
						}
					}
				}
				if len(cur) == 0 && len(up) == 0 {
					continue
				}
				imgs := map[string]string{}
				for _, i := range e.KeyImages {
					imgs[i.Type] = i.URL
				}
				img := imgs["OfferImageWide"]
				if img == "" {
					img = imgs["DieselStoreFrontWide"]
				}
				if img == "" {
					img = imgs["Thumbnail"]
				}
				sl := e.ProductSlug
				if sl == "" && len(e.CatalogNs.Mappings) > 0 {
					sl = e.CatalogNs.Mappings[0].PageSlug
				}
				if sl == "" {
					sl = e.URLSlug
				}
				link := "https://store.epicgames.com/pl/free-games"
				if sl != "" {
					link = "https://store.epicgames.com/pl/p/" + sl
				}
				chosen := up
				if len(cur) > 0 {
					chosen = cur
				}
				out = append(out, map[string]any{
					"title": e.Title, "description": e.Description, "image": img, "url": link,
					"now": len(cur) > 0, "start": chosen[0].Start, "end": chosen[0].End,
					"price": e.Price.TotalPrice.FmtPrice.OriginalPrice,
				})
			}
			return out, nil
		})
	}()
	go func() {
		defer wg.Done()
		steamData, steamErr = cachedLoad("games-steam.json", 3*time.Hour, force, func() (map[string][]map[string]any, error) {
			type steamItem struct {
				ID                 int     `json:"id"`
				Name               string  `json:"name"`
				LargeCapsuleImage  string  `json:"large_capsule_image"`
				HeaderImage        string  `json:"header_image"`
				DiscountPercent    int     `json:"discount_percent"`
				FinalPrice         float64 `json:"final_price"`
				OriginalPrice      float64 `json:"original_price"`
				Currency           string  `json:"currency"`
				LinuxAvailable     bool    `json:"linux_available"`
			}
			var d struct {
				Specials struct {
					Items []steamItem `json:"items"`
				} `json:"specials"`
				TopSellers struct {
					Items []steamItem `json:"items"`
				} `json:"top_sellers"`
			}
			if err := httpJSON("https://store.steampowered.com/api/featuredcategories?cc=pl&l=polish", nil, nil, 25*time.Second, &d); err != nil {
				return nil, err
			}
			conv := func(lst []steamItem) []map[string]any {
				out := []map[string]any{}
				for _, x := range lst {
					if x.ID == 0 {
						continue
					}
					img := x.LargeCapsuleImage
					if img == "" {
						img = x.HeaderImage
					}
					cur := x.Currency
					if cur == "" {
						cur = "PLN"
					}
					out = append(out, map[string]any{
						"id": x.ID, "title": x.Name, "image": img, "discount": x.DiscountPercent,
						"price": x.FinalPrice / 100, "oldPrice": x.OriginalPrice / 100,
						"currency": cur, "linux": x.LinuxAvailable,
						"url": fmt.Sprintf("https://store.steampowered.com/app/%d", x.ID),
					})
					if len(out) >= 16 {
						break
					}
				}
				return out
			}
			return map[string][]map[string]any{
				"specials": conv(d.Specials.Items),
				"top":      conv(d.TopSellers.Items),
			}, nil
		})
	}()
	wg.Wait()
	if epicErr != nil {
		errs["epic"] = epicErr.Error()
	} else {
		res["epic"] = epicList
	}
	if steamErr != nil {
		errs["steam"] = steamErr.Error()
	} else {
		res["steamSpecials"] = steamData["specials"]
		res["steamTop"] = steamData["top"]
	}
	res["errors"] = errs
	return res
}

func cmdFeatured(force bool) []map[string]any {
	res, err := cachedLoad("featured.json", 24*time.Hour, force, func() ([]map[string]any, error) {
		hits, err := catalogFlathub(false)
		if err != nil {
			return nil, err
		}
		if len(hits) > 14 {
			hits = hits[:14]
		}
		out := []map[string]any{}
		for _, h := range hits {
			var a struct {
				Screenshots []struct {
					Sizes []struct {
						Width any    `json:"width"`
						Src   string `json:"src"`
					} `json:"sizes"`
				} `json:"screenshots"`
				Branding []struct {
					Value string `json:"value"`
				} `json:"branding"`
			}
			if err := httpJSON("https://flathub.org/api/v2/appstream/"+url.PathEscape(h.ID), nil, nil, 15*time.Second, &a); err != nil {
				continue
			}
			shot := ""
			for _, sc := range a.Screenshots {
				bestW, bestSrc, fallbackSrc := 0, "", ""
				for _, z := range sc.Sizes {
					w := 0
					switch v := z.Width.(type) {
					case float64:
						w = int(v)
					case string:
						fmt.Sscan(v, &w)
					}
					if fallbackSrc == "" || w > bestW {
						fallbackSrc = z.Src
					}
					if w >= 1000 && (bestSrc == "" || w < bestW) {
						bestW, bestSrc = w, z.Src
					} else if bestSrc == "" {
						bestW = w
					}
				}
				if bestSrc != "" {
					shot = bestSrc
				} else {
					shot = fallbackSrc
				}
				if shot != "" {
					break
				}
			}
			if shot == "" {
				continue
			}
			col := ""
			if len(a.Branding) > 0 {
				col = a.Branding[0].Value
			}
			out = append(out, map[string]any{"id": h.ID, "shot": shot, "color": col})
			if len(out) >= 8 {
				break
			}
		}
		return out, nil
	})
	if err != nil {
		return []map[string]any{}
	}
	return res
}

func cmdDiscover() map[string]any {
	d := detectDistro()
	res := map[string]any{}
	instF := flatpakInstalled()
	instP := installedPackagesMap()
	db := dbLoad()
	var dPop struct {
		Hits []struct {
			AppID                string `json:"app_id"`
			Name                 string `json:"name"`
			Summary              string `json:"summary"`
			Icon                 string `json:"icon"`
			DeveloperName        string `json:"developer_name"`
			VerificationVerified bool   `json:"verification_verified"`
		} `json:"hits"`
	}
	if err := httpJSON("https://flathub.org/api/v2/collection/popular?page=1&per_page=24", nil, nil, 20*time.Second, &dPop); err == nil {
		pop := make([]map[string]any, 0, len(dPop.Hits))
		for _, h := range dPop.Hits {
			_, installed := instF[h.AppID]
			nm := h.Name
			if nm == "" {
				nm = h.AppID
			}
			m := newItem("flatpak", h.AppID, nm, h.Summary, "", h.Icon, "", installed)
			m["developer"] = h.DeveloperName
			m["verified"] = h.VerificationVerified
			pop = append(pop, m)
		}
		res["flatpakPopular"] = pop
	} else {
		res["flatpakError"] = err.Error()
	}
	if f, err := appImageFeed(false); err == nil {
		var good []feedEntry
		for _, it := range f {
			if it.GH != "" && it.Icon != "" && len(it.Shots) > 0 {
				good = append(good, it)
			}
		}
		if len(good) > 0 {
			day := int(time.Now().Unix() / 86400)
			step := len(good) / 24
			if step < 1 {
				step = 1
			}
			n := min(24, len(good))
			ai := make([]map[string]any, 0, n)
			for i := 0; i < n; i++ {
				ai = append(ai, appImageItemMap(good[(day*7+i*step)%len(good)], db))
			}
			res["appimage"] = ai
		}
	} else {
		res["appimageError"] = err.Error()
	}
	var archOut []map[string]any
	if d.NativePM == "arch" {
		_, o, _ := runCmd(30*time.Second, nil, "pacman", append([]string{"-Si"}, archPicks...)...)
		for _, p := range parsePacmanInfo(o) {
			n := p["Name"]
			if n == "" {
				continue
			}
			_, installed := instP[n]
			m := newItem("arch", n, n, p["Description"], p["Version"], "", n, installed)
			m["repo"] = p["Repository"]
			archOut = append(archOut, m)
		}
	} else {
		archOut = nativeCatalogItems(d, instP)
	}
	res["arch"] = archOut
	return res
}
