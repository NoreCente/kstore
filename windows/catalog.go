package main

import (
	"context"
	"fmt"
	"net/url"
	"path/filepath"
	"runtime"
	"strings"
	"time"
)

type Collection struct {
	ID       string    `json:"id"`
	Title    string    `json:"title"`
	Subtitle string    `json:"subtitle"`
	Items    []AppItem `json:"items"`
}

var curatedCatalog = []AppItem{
	// Internet i komunikacja
	{Source: "winget", ID: "Mozilla.Firefox", Name: "Firefox", Summary: "Szybka i prywatna przeglądarka Mozilla", Cats: []string{"internet"}, Developer: "Mozilla"},
	{Source: "winget", ID: "Brave.Brave", Name: "Brave", Summary: "Przeglądarka Chromium z blokowaniem reklam", Cats: []string{"internet"}, Developer: "Brave"},
	{Source: "winget", ID: "zen-team.Zen-Browser", Name: "Zen Browser", Summary: "Minimalistyczna przeglądarka oparta na Firefox", Cats: []string{"internet"}, Developer: "Zen Team"},
	{Source: "winget", ID: "Google.Chrome", Name: "Google Chrome", Summary: "Przeglądarka Google z synchronizacją konta", Cats: []string{"internet"}, Developer: "Google"},
	{Source: "winget", ID: "Mozilla.Thunderbird", Name: "Thunderbird", Summary: "Klient poczty, kalendarza i kanałów RSS", Cats: []string{"internet", "office"}, Developer: "Mozilla"},
	{Source: "winget", ID: "Discord.Discord", Name: "Discord", Summary: "Komunikator głosowy i tekstowy", Cats: []string{"internet", "games"}, Developer: "Discord"},
	{Source: "winget", ID: "Telegram.TelegramDesktop", Name: "Telegram Desktop", Summary: "Szybki komunikator desktopowy", Cats: []string{"internet"}, Developer: "Telegram"},
	{Source: "winget", ID: "OpenWhisperSystems.Signal", Name: "Signal", Summary: "Szyfrowany komunikator open-source", Cats: []string{"internet"}, Developer: "Signal"},
	{Source: "winget", ID: "LocalSend.LocalSend", Name: "LocalSend", Summary: "Przesyłanie plików w sieci lokalnej bez chmury", Cats: []string{"internet", "utility"}, Developer: "LocalSend"},
	{Source: "winget", ID: "RustDesk.RustDesk", Name: "RustDesk", Summary: "Open-source pulpit zdalny", Cats: []string{"internet", "system"}, Developer: "RustDesk"},
	{Source: "winget", ID: "qBittorrent.qBittorrent", Name: "qBittorrent", Summary: "Lekki klient BitTorrent bez reklam", Cats: []string{"internet"}, Developer: "qBittorrent"},

	// Gry, launchery i emulatory (wyłącznie oficjalne / EULA-compliant)
	{Source: "winget", ID: "Valve.Steam", Name: "Steam", Summary: "Platforma dystrybucji gier PC", Cats: []string{"games"}, Developer: "Valve"},
	{Source: "winget", ID: "EpicGames.EpicGamesLauncher", Name: "Epic Games Launcher", Summary: "Launcher sklepu Epic Games i Unreal Engine", Cats: []string{"games"}, Developer: "Epic Games"},
	{Source: "winget", ID: "HeroicGamesLauncher.HeroicGamesLauncher", Name: "Heroic Games Launcher", Summary: "Open-source launcher Epic, GOG i Amazon Games", Cats: []string{"games"}, Developer: "Heroic"},
	{Source: "winget", ID: "GOG.Galaxy", Name: "GOG Galaxy", Summary: "Klient biblioteki gier DRM-free GOG", Cats: []string{"games"}, Developer: "GOG"},
	{Source: "winget", ID: "Playnite.Playnite", Name: "Playnite", Summary: "Jednolita biblioteka wszystkich gier i emulatorów", Cats: []string{"games"}, Developer: "Playnite"},
	{Source: "winget", ID: "PrismLauncher.PrismLauncher", Name: "Prism Launcher", Summary: "Wieloinstancjowy launcher Minecraft open-source", Cats: []string{"games"}, Developer: "Prism Launcher"},
	{Source: "winget", ID: "Modrinth.ModrinthApp", Name: "Modrinth App", Summary: "Oficjalny launcher modów i paczek Modrinth", Cats: []string{"games"}, Developer: "Modrinth"},
	{Source: "winget", ID: "Mojang.MinecraftLauncher", Name: "Minecraft Launcher", Summary: "Oficjalny launcher Mojang/Microsoft", Cats: []string{"games"}, Developer: "Mojang"},
	{Source: "winget", ID: "ATLauncher.ATLauncher", Name: "ATLauncher", Summary: "Launcher paczek modów Minecraft", Cats: []string{"games"}, Developer: "ATLauncher"},
	{Source: "winget", ID: "BeamMP.BeamMP", Name: "BeamMP Launcher", Summary: "Klient multiplayer dla gry BeamNG.drive", Cats: []string{"games"}, Developer: "BeamMP"},
	{Source: "winget", ID: "ebkr.r2modman", Name: "r2modman", Summary: "Menedżer modów Thunderstore dla gier PC", Cats: []string{"games"}, Developer: "ebkr"},
	{Source: "winget", ID: "NexusMods.Vortex", Name: "Vortex Mod Manager", Summary: "Oficjalny menedżer modów Nexus Mods", Cats: []string{"games"}, Developer: "Nexus Mods"},
	{Source: "winget", ID: "Libretro.RetroArch", Name: "RetroArch", Summary: "Frontend emulatorów konsol retro", Cats: []string{"games"}, Developer: "Libretro"},
	{Source: "winget", ID: "PCSX2Team.PCSX2", Name: "PCSX2", Summary: "Emulator PlayStation 2", Cats: []string{"games"}, Developer: "PCSX2 Team"},
	{Source: "winget", ID: "DolphinEmulator.Dolphin", Name: "Dolphin", Summary: "Emulator GameCube i Wii", Cats: []string{"games"}, Developer: "Dolphin Team"},
	{Source: "winget", ID: "PPSSPPTeam.PPSSPP", Name: "PPSSPP", Summary: "Emulator PlayStation Portable", Cats: []string{"games"}, Developer: "PPSSPP"},
	{Source: "winget", ID: "MoonlightGameStreamingProject.Moonlight", Name: "Moonlight", Summary: "Klient streamingu gier z PC w wysokiej jakości", Cats: []string{"games", "multimedia"}, Developer: "Moonlight"},
	{Source: "winget", ID: "LizardByte.Sunshine", Name: "Sunshine", Summary: "Serwer streamingu gier dla Moonlight", Cats: []string{"games", "multimedia"}, Developer: "LizardByte"},

	// Programowanie
	{Source: "winget", ID: "Microsoft.VisualStudioCode", Name: "Visual Studio Code", Summary: "Edytor kodu Microsoft z tysiącami rozszerzeń", Cats: []string{"development"}, Developer: "Microsoft"},
	{Source: "winget", ID: "VSCodium.VSCodium", Name: "VSCodium", Summary: "Open-source wydanie VS Code bez telemetrii", Cats: []string{"development"}, Developer: "VSCodium"},
	{Source: "winget", ID: "ZedIndustries.Zed", Name: "Zed", Summary: "Szybki edytor kodu", Cats: []string{"development"}, Developer: "Zed"},
	{Source: "winget", ID: "Git.Git", Name: "Git", Summary: "System kontroli wersji dla Windows", Cats: []string{"development"}, Developer: "Git"},
	{Source: "winget", ID: "GitHub.cli", Name: "GitHub CLI", Summary: "Oficjalne narzędzie wiersza poleceń GitHub", Cats: []string{"development"}, Developer: "GitHub"},
	{Source: "winget", ID: "Microsoft.WindowsTerminal", Name: "Windows Terminal", Summary: "Nowoczesny terminal z kartami dla PowerShell i WSL", Cats: []string{"development", "system"}, Developer: "Microsoft"},
	{Source: "winget", ID: "Neovim.Neovim", Name: "Neovim", Summary: "Rozszerzalny edytor terminalowy", Cats: []string{"development"}, Developer: "Neovim"},
	{Source: "winget", ID: "GoLang.Go", Name: "Go", Summary: "Kompilator i narzędzia języka Go", Cats: []string{"development"}, Developer: "Google"},
	{Source: "winget", ID: "OpenJS.NodeJS.LTS", Name: "Node.js LTS", Summary: "Środowisko uruchomieniowe JavaScript", Cats: []string{"development"}, Developer: "OpenJS"},
	{Source: "winget", ID: "Python.Python.3.13", Name: "Python 3.13", Summary: "Interpreter języka Python", Cats: []string{"development"}, Developer: "Python Software Foundation"},
	{Source: "winget", ID: "Rustlang.Rustup", Name: "Rust (rustup)", Summary: "Instalator łańcucha narzędzi Rust", Cats: []string{"development"}, Developer: "Rust"},
	{Source: "winget", ID: "Docker.DockerDesktop", Name: "Docker Desktop", Summary: "Kontenery Docker i Compose dla Windows", Cats: []string{"development", "system"}, Developer: "Docker"},
	{Source: "winget", ID: "Postman.Postman", Name: "Postman", Summary: "Testowanie i dokumentowanie API", Cats: []string{"development"}, Developer: "Postman"},
	{Source: "winget", ID: "GodotEngine.GodotEngine", Name: "Godot Engine", Summary: "Open-source silnik gier 2D/3D", Cats: []string{"development", "games"}, Developer: "Godot"},
	{Source: "winget", ID: "JannisX11.Blockbench", Name: "Blockbench", Summary: "Edytor modeli 3D low-poly", Cats: []string{"development", "graphics"}, Developer: "JannisX11"},

	// Multimedia i grafika
	{Source: "winget", ID: "VideoLAN.VLC", Name: "VLC Media Player", Summary: "Odtwarzacz wideo i audio z wbudowanymi kodekami", Cats: []string{"multimedia"}, Developer: "VideoLAN"},
	{Source: "winget", ID: "mpv.net", Name: "mpv.net", Summary: "Lekki odtwarzacz wideo oparty na mpv", Cats: []string{"multimedia"}, Developer: "mpv.net"},
	{Source: "winget", ID: "OBSProject.OBSStudio", Name: "OBS Studio", Summary: "Nagrywanie ekranu i streaming na żywo", Cats: []string{"multimedia", "games"}, Developer: "OBS Project"},
	{Source: "winget", ID: "Audacity.Audacity", Name: "Audacity", Summary: "Edytor i rejestrator dźwięku", Cats: []string{"multimedia"}, Developer: "Audacity"},
	{Source: "winget", ID: "Spotify.Spotify", Name: "Spotify", Summary: "Streaming muzyki i podcastów", Cats: []string{"multimedia"}, Developer: "Spotify"},
	{Source: "winget", ID: "KDE.Kdenlive", Name: "Kdenlive", Summary: "Nieliniowy montaż wideo open-source", Cats: []string{"multimedia"}, Developer: "KDE"},
	{Source: "winget", ID: "HandBrake.HandBrake", Name: "HandBrake", Summary: "Konwerter formatów wideo", Cats: []string{"multimedia", "utility"}, Developer: "HandBrake"},
	{Source: "winget", ID: "GIMP.GIMP", Name: "GIMP", Summary: "Edytor grafiki rastrowej i zdjęć", Cats: []string{"graphics"}, Developer: "GIMP"},
	{Source: "winget", ID: "Inkscape.Inkscape", Name: "Inkscape", Summary: "Edytor grafiki wektorowej SVG", Cats: []string{"graphics"}, Developer: "Inkscape"},
	{Source: "winget", ID: "KDE.Krita", Name: "Krita", Summary: "Program do malowania cyfrowego", Cats: []string{"graphics"}, Developer: "KDE"},
	{Source: "winget", ID: "BlenderFoundation.Blender", Name: "Blender", Summary: "Grafika 3D, rzeźbienie, animacja i render", Cats: []string{"graphics", "multimedia"}, Developer: "Blender Foundation"},
	{Source: "winget", ID: "dotPDN.PaintDotNet", Name: "Paint.NET", Summary: "Szybki edytor obrazów dla Windows", Cats: []string{"graphics"}, Developer: "dotPDN"},
	{Source: "winget", ID: "ShareX.ShareX", Name: "ShareX", Summary: "Zrzuty ekranu, nagrywanie i adnotacje", Cats: []string{"graphics", "utility"}, Developer: "ShareX"},

	// Biuro i notatki
	{Source: "winget", ID: "TheDocumentFoundation.LibreOffice", Name: "LibreOffice", Summary: "Pełny pakiet biurowy open-source", Cats: []string{"office"}, Developer: "Document Foundation"},
	{Source: "winget", ID: "Obsidian.Obsidian", Name: "Obsidian", Summary: "Baza wiedzy i notatki w Markdown", Cats: []string{"office"}, Developer: "Obsidian"},
	{Source: "winget", ID: "Logseq.Logseq", Name: "Logseq", Summary: "Lokalna aplikacja do notatek i grafów wiedzy", Cats: []string{"office"}, Developer: "Logseq"},
	{Source: "winget", ID: "SumatraPDF.SumatraPDF", Name: "SumatraPDF", Summary: "Ultralekki czytnik PDF, EPUB i CBZ", Cats: []string{"office", "utility"}, Developer: "SumatraPDF"},

	// Narzędzia systemowe
	{Source: "winget", ID: "7zip.7zip", Name: "7-Zip", Summary: "Archiwizator 7z, ZIP, RAR, TAR", Cats: []string{"utility"}, Developer: "Igor Pavlov"},
	{Source: "winget", ID: "Microsoft.PowerToys", Name: "PowerToys", Summary: "Zestaw narzędzi dla zaawansowanych użytkowników Windows", Cats: []string{"utility", "system"}, Developer: "Microsoft"},
	{Source: "winget", ID: "voidtools.Everything", Name: "Everything", Summary: "Błyskawiczna wyszukiwarka plików na dysku NTFS", Cats: []string{"utility", "system"}, Developer: "voidtools"},
	{Source: "winget", ID: "KeePassXCTeam.KeePassXC", Name: "KeePassXC", Summary: "Lokalny menedżer haseł open-source", Cats: []string{"utility", "system"}, Developer: "KeePassXC"},
	{Source: "winget", ID: "Bitwarden.Bitwarden", Name: "Bitwarden", Summary: "Menedżer haseł z synchronizacją", Cats: []string{"utility", "system"}, Developer: "Bitwarden"},
	{Source: "winget", ID: "Notepad++.Notepad++", Name: "Notepad++", Summary: "Lekki edytor tekstu i kodu", Cats: []string{"utility", "development"}, Developer: "Notepad++"},
	{Source: "winget", ID: "CrystalDewWorld.CrystalDiskInfo", Name: "CrystalDiskInfo", Summary: "Diagnostyka SMART dysków SSD i HDD", Cats: []string{"system", "utility"}, Developer: "Crystal Dew World"},
	{Source: "winget", ID: "REALiX.HWiNFO", Name: "HWiNFO", Summary: "Szczegółowy monitoring sprzętu i temperatur", Cats: []string{"system"}, Developer: "REALiX"},
	{Source: "winget", ID: "Rufus.Rufus", Name: "Rufus", Summary: "Tworzenie bootowalnych nośników USB", Cats: []string{"system", "utility"}, Developer: "Pete Batard"},
	{Source: "winget", ID: "AntibodySoftware.WizTree", Name: "WizTree", Summary: "Szybka analiza zajętego miejsca na dysku", Cats: []string{"system", "utility"}, Developer: "Antibody Software"},
}

func curatedWithInstalled(installed map[string]AppItem) []AppItem {
	out := make([]AppItem, len(curatedCatalog))
	for i, it := range curatedCatalog {
		it.Command = managerCommandHint(it.Source, it.ID)
		if _, ok := installed[strings.ToLower(it.ID)]; ok {
			it.Installed = true
		}
		out[i] = it
	}
	return out
}

func lookupCurated(id string) *AppItem {
	for _, it := range curatedCatalog {
		if strings.EqualFold(it.ID, id) {
			cp := it
			cp.Command = managerCommandHint(cp.Source, cp.ID)
			return &cp
		}
	}
	return nil
}

func buildCollections(installed map[string]AppItem) []Collection {
	pick := func(ids ...string) []AppItem {
		res := []AppItem{}
		for _, id := range ids {
			if it := lookupCurated(id); it != nil {
				if _, ok := installed[strings.ToLower(it.ID)]; ok {
					it.Installed = true
				}
				res = append(res, *it)
			}
		}
		return res
	}
	return []Collection{
		{
			ID:       "essentials",
			Title:    "Niezbędnik Windows",
			Subtitle: "Podstawowe programy na świeży system Windows 10/11",
			Items:    pick("Mozilla.Firefox", "7zip.7zip", "VideoLAN.VLC", "Microsoft.PowerToys", "voidtools.Everything", "ShareX.ShareX", "LocalSend.LocalSend", "SumatraPDF.SumatraPDF"),
		},
		{
			ID:       "gaming",
			Title:    "Gracze i Launchery",
			Subtitle: "Sklepy gier, biblioteki i streaming na Windows",
			Items:    pick("Valve.Steam", "EpicGames.EpicGamesLauncher", "HeroicGamesLauncher.HeroicGamesLauncher", "GOG.Galaxy", "Playnite.Playnite", "Discord.Discord", "MoonlightGameStreamingProject.Moonlight", "LizardByte.Sunshine"),
		},
		{
			ID:       "minecraft",
			Title:    "Launchery Minecraft",
			Subtitle: "Oficjalne i open-source launchery Minecraft",
			Items:    pick("PrismLauncher.PrismLauncher", "Modrinth.ModrinthApp", "Mojang.MinecraftLauncher", "ATLauncher.ATLauncher"),
		},
		{
			ID:       "mods-emu",
			Title:    "Mody i Emulatory",
			Subtitle: "BeamMP, menedżery modów i emulatory retro",
			Items:    pick("BeamMP.BeamMP", "ebkr.r2modman", "NexusMods.Vortex", "Libretro.RetroArch", "PCSX2Team.PCSX2", "DolphinEmulator.Dolphin", "PPSSPPTeam.PPSSPP"),
		},
		{
			ID:       "dev",
			Title:    "Programista",
			Subtitle: "Edytory, języki, Git, terminal i kontenery",
			Items:    pick("Microsoft.VisualStudioCode", "ZedIndustries.Zed", "Git.Git", "GitHub.cli", "Microsoft.WindowsTerminal", "GoLang.Go", "OpenJS.NodeJS.LTS", "Python.Python.3.13", "Rustlang.Rustup", "Docker.DockerDesktop", "Postman.Postman"),
		},
		{
			ID:       "creator",
			Title:    "Twórca i Multimedia",
			Subtitle: "Grafika 2D/3D, audio, montaż wideo i streaming",
			Items:    pick("OBSProject.OBSStudio", "BlenderFoundation.Blender", "GIMP.GIMP", "Inkscape.Inkscape", "KDE.Krita", "KDE.Kdenlive", "Audacity.Audacity", "HandBrake.HandBrake", "JannisX11.Blockbench"),
		},
		{
			ID:       "internet",
			Title:    "Internet i Komunikacja",
			Subtitle: "Przeglądarki, poczta, komunikatory i zdalny pulpit",
			Items:    pick("Mozilla.Firefox", "Brave.Brave", "zen-team.Zen-Browser", "Mozilla.Thunderbird", "Telegram.TelegramDesktop", "OpenWhisperSystems.Signal", "RustDesk.RustDesk", "qBittorrent.qBittorrent"),
		},
		{
			ID:       "system",
			Title:    "Narzędzia systemowe",
			Subtitle: "Bezpieczeństwo, diagnostyka dysków i analiza miejsca",
			Items:    pick("KeePassXCTeam.KeePassXC", "Bitwarden.Bitwarden", "CrystalDewWorld.CrystalDiskInfo", "REALiX.HWiNFO", "AntibodySoftware.WizTree", "Rufus.Rufus", "Notepad++.Notepad++"),
		},
	}
}

// ---------- GitHub Releases (Windows assets) ----------

type GHAsset struct {
	Name               string `json:"name"`
	Size               int64  `json:"size"`
	BrowserDownloadURL string `json:"browser_download_url"`
	Kind               string `json:"kind"`
}

func classifyWindowsAsset(name string) (kind string, score int) {
	ln := strings.ToLower(name)
	if strings.Contains(ln, "darwin") || strings.Contains(ln, "macos") || strings.Contains(ln, "linux") ||
		strings.HasSuffix(ln, ".dmg") || strings.HasSuffix(ln, ".appimage") ||
		strings.HasSuffix(ln, ".deb") || strings.HasSuffix(ln, ".rpm") ||
		strings.HasSuffix(ln, ".sha256") || strings.HasSuffix(ln, ".sig") ||
		strings.HasSuffix(ln, ".txt") || strings.HasSuffix(ln, ".json") {
		return "", 0
	}
	arch := runtime.GOARCH
	archBonus := 0
	switch arch {
	case "amd64":
		if strings.Contains(ln, "x64") || strings.Contains(ln, "amd64") || strings.Contains(ln, "x86_64") || strings.Contains(ln, "win64") {
			archBonus = 30
		} else if strings.Contains(ln, "arm64") || strings.Contains(ln, "aarch64") {
			return "", 0
		}
	case "arm64":
		if strings.Contains(ln, "arm64") || strings.Contains(ln, "aarch64") {
			archBonus = 30
		}
	}
	if strings.Contains(ln, "win") || strings.Contains(ln, "windows") {
		archBonus += 15
	}
	switch {
	case strings.HasSuffix(ln, ".msix"), strings.HasSuffix(ln, ".msixbundle"), strings.HasSuffix(ln, ".appx"):
		return "msix", 90 + archBonus
	case strings.HasSuffix(ln, ".msi"):
		return "msi", 85 + archBonus
	case strings.HasSuffix(ln, ".exe"):
		return "exe", 80 + archBonus
	case strings.HasSuffix(ln, ".zip") && (strings.Contains(ln, "win") || archBonus > 0):
		return "zip", 50 + archBonus
	}
	return "", 0
}

func bestWindowsAsset(assets []GHAsset) (GHAsset, bool) {
	bestScore := 0
	var best GHAsset
	for _, a := range assets {
		k, sc := classifyWindowsAsset(a.Name)
		if sc > bestScore {
			bestScore = sc
			best = a
			best.Kind = k
		}
	}
	return best, bestScore > 0
}

func searchGitHubWindows(ctx context.Context, query string) ([]AppItem, error) {
	var d struct {
		Items []struct {
			FullName    string `json:"full_name"`
			Name        string `json:"name"`
			Description string `json:"description"`
			HTMLURL     string `json:"html_url"`
			Stars       int    `json:"stargazers_count"`
			Owner       struct {
				Login string `json:"login"`
			} `json:"owner"`
			Archived bool `json:"archived"`
		} `json:"items"`
	}
	u := "https://api.github.com/search/repositories?sort=stars&per_page=20&q=" + url.QueryEscape(query+" windows")
	if err := httpJSON(ctx, u, map[string]string{"Accept": "application/vnd.github+json"}, 15*time.Second, &d); err != nil {
		return nil, err
	}
	out := make([]AppItem, 0, len(d.Items))
	for _, r := range d.Items {
		if r.Archived {
			continue
		}
		out = append(out, AppItem{
			Source:    "github",
			ID:        r.FullName,
			Name:      r.Name,
			Summary:   r.Description,
			Developer: r.Owner.Login,
			URL:       r.HTMLURL,
			Stars:     r.Stars,
			Command:   r.HTMLURL + "/releases/latest",
		})
	}
	return out, nil
}

func githubAssets(ctx context.Context, repo string) (map[string]any, error) {
	repo = normalizeGHRepo(repo)
	if !strings.Contains(repo, "/") {
		return nil, fmt.Errorf("podaj repozytorium jako wlasciciel/nazwa")
	}
	var rel struct {
		TagName string    `json:"tag_name"`
		Body    string    `json:"body"`
		HTMLURL string    `json:"html_url"`
		Assets  []GHAsset `json:"assets"`
	}
	u := "https://api.github.com/repos/" + repo + "/releases/latest"
	if err := httpJSON(ctx, u, map[string]string{"Accept": "application/vnd.github+json"}, 15*time.Second, &rel); err != nil {
		return nil, err
	}
	winAssets := []GHAsset{}
	for _, a := range rel.Assets {
		if k, sc := classifyWindowsAsset(a.Name); sc > 0 {
			a.Kind = k
			winAssets = append(winAssets, a)
		}
	}
	best, hasBest := bestWindowsAsset(rel.Assets)
	var bestVal any
	if hasBest {
		bestVal = best
	}
	return map[string]any{
		"repo":    repo,
		"tag":     rel.TagName,
		"htmlUrl": rel.HTMLURL,
		"notes":   truncateRunes(rel.Body, 1200),
		"assets":  winAssets,
		"best":    bestVal,
	}, nil
}

func githubDetails(ctx context.Context, repo string) map[string]any {
	info, err := githubAssets(ctx, repo)
	if err != nil {
		return map[string]any{
			"source":  "github",
			"id":      repo,
			"name":    repo,
			"summary": "Nie udało się pobrać wydania: " + err.Error(),
			"fields":  [][]string{},
		}
	}
	fields := [][]string{
		{"Repozytorium", strOf(info, "repo")},
		{"Wydanie", strOf(info, "tag")},
	}
	if best, ok := info["best"].(GHAsset); ok {
		fields = append(fields, []string{"Zalecany plik", best.Name})
	}
	return map[string]any{
		"source":   "github",
		"id":       strOf(info, "repo"),
		"name":     strOf(info, "repo"),
		"summary":  strOf(info, "notes"),
		"homepage": strOf(info, "htmlUrl"),
		"fields":   fields,
		"assets":   info["assets"],
		"command":  strOf(info, "htmlUrl"),
	}
}

func installGitHubAsset(ctx context.Context, repo, assetName string, onLine func(string), onProg func(float64, string)) error {
	info, err := githubAssets(ctx, repo)
	if err != nil {
		return err
	}
	assets, _ := info["assets"].([]GHAsset)
	var chosen GHAsset
	found := false
	if assetName != "" {
		for _, a := range assets {
			if a.Name == assetName {
				chosen = a
				found = true
				break
			}
		}
	} else if best, ok := info["best"].(GHAsset); ok {
		chosen = best
		found = true
	}
	if !found {
		return fmt.Errorf("brak instalatora Windows (.exe/.msi/.msix/.zip) w najnowszym wydaniu")
	}
	dlDir := filepath.Join(appDataDir(), "downloads")
	dest := filepath.Join(dlDir, filepath.Base(chosen.Name))
	onLine("Pobieram " + chosen.Name + "…")
	if err := downloadFile(ctx, chosen.BrowserDownloadURL, dest, onProg); err != nil {
		return err
	}
	if !osSupportsNativeInstall() {
		onLine("Pobrano do: " + dest + " (uruchamianie instalatora działa na Windows)")
		return nil
	}
	onLine("Uruchamiam instalator " + chosen.Name + "…")
	if chosen.Kind == "zip" {
		return openFolder(filepath.Dir(dest))
	}
	return launchLocalInstaller(dest, chosen.Kind)
}

func normalizeGHRepo(raw string) string {
	s := strings.TrimSpace(raw)
	s = strings.TrimPrefix(s, "https://github.com/")
	s = strings.TrimPrefix(s, "http://github.com/")
	s = strings.TrimSuffix(s, ".git")
	s = strings.Trim(s, "/")
	parts := strings.Split(s, "/")
	if len(parts) >= 2 {
		return parts[0] + "/" + parts[1]
	}
	return s
}

func truncateRunes(s string, max int) string {
	r := []rune(strings.TrimSpace(s))
	if len(r) > max {
		return string(r[:max]) + "…"
	}
	return string(r)
}
