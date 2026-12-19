package main

import (
	"encoding/json"
	"fmt"
	"os"
	"os/exec"
	"path/filepath"
	"regexp"
	"sort"
	"strconv"
	"strings"
	"sync"
	"time"
)

type DistroInfo struct {
	ID            string   `json:"id"`
	IDLike        string   `json:"idLike"`
	PrettyName    string   `json:"prettyName"`
	VersionID     string   `json:"versionId"`
	Family        string   `json:"family"`
	NativePM      string   `json:"nativePM"`
	NativeLabel   string   `json:"nativeLabel"`
	NativeShort   string   `json:"nativeShort"`
	SupportsAUR   bool     `json:"supportsAUR"`
	SupportsDeb   bool     `json:"supportsDeb"`
	SupportsRPM   bool     `json:"supportsRPM"`
	AvailablePMs  []string `json:"availablePMs"`
	UniversalMode bool     `json:"universalMode"`
}

var (
	distroOnce sync.Once
	distroVal  DistroInfo
)

func parseOSRelease(content string) map[string]string {
	res := map[string]string{}
	for _, line := range strings.Split(content, "\n") {
		line = strings.TrimSpace(line)
		if line == "" || strings.HasPrefix(line, "#") {
			continue
		}
		i := strings.IndexByte(line, '=')
		if i <= 0 {
			continue
		}
		k := strings.TrimSpace(line[:i])
		v := strings.TrimSpace(line[i+1:])
		v = strings.Trim(v, `"'`)
		res[k] = v
	}
	return res
}

func detectDistroFrom(osRel map[string]string, has func(string) bool) DistroInfo {
	id := strings.ToLower(osRel["ID"])
	idLike := strings.ToLower(osRel["ID_LIKE"])
	pretty := osRel["PRETTY_NAME"]
	if pretty == "" {
		pretty = osRel["NAME"]
	}
	if pretty == "" {
		pretty = "Linux"
	}
	ver := osRel["VERSION_ID"]
	hay := id + " " + idLike

	var avail []string
	for _, kv := range [][2]string{
		{"pacman", "arch"},
		{"apt-get", "apt"},
		{"dnf", "dnf"},
		{"dnf5", "dnf"},
		{"zypper", "zypper"},
		{"nix", "nix"},
		{"nix-env", "nix"},
		{"emerge", "portage"},
		{"xbps-install", "xbps"},
		{"apk", "apk"},
		{"eopkg", "eopkg"},
		{"flatpak", "flatpak"},
	} {
		if has(kv[0]) {
			seen := false
			for _, x := range avail {
				if x == kv[1] {
					seen = true
					break
				}
			}
			if !seen {
				avail = append(avail, kv[1])
			}
		}
	}

	family, pm, label, short := "generic", "none", "System", "Sys"
	switch {
	case (strings.Contains(hay, "arch") || strings.Contains(hay, "cachyos") || strings.Contains(hay, "manjaro") || strings.Contains(hay, "endeavouros") || strings.Contains(hay, "garuda") || strings.Contains(hay, "artix") || strings.Contains(hay, "steamos")) && has("pacman"):
		family, pm, label, short = "arch", "arch", "Arch Linux", "Arch"
	case (strings.Contains(hay, "ubuntu") || strings.Contains(hay, "debian") || strings.Contains(hay, "mint") || strings.Contains(hay, "pop") || strings.Contains(hay, "kali") || strings.Contains(hay, "elementary") || strings.Contains(hay, "zorin") || strings.Contains(hay, "mx")) && has("apt-get"):
		family, pm, label, short = "debian", "apt", "APT ("+shortName(pretty, "Debian")+")", "APT"
	case (strings.Contains(hay, "fedora") || strings.Contains(hay, "rhel") || strings.Contains(hay, "centos") || strings.Contains(hay, "rocky") || strings.Contains(hay, "almalinux") || strings.Contains(hay, "nobara") || strings.Contains(hay, "bazzite") || strings.Contains(hay, "ultramarine")) && (has("dnf") || has("dnf5")):
		family, pm, label, short = "fedora", "dnf", "DNF ("+shortName(pretty, "Fedora")+")", "DNF"
	case strings.Contains(hay, "suse") && has("zypper"):
		family, pm, label, short = "suse", "zypper", "Zypper ("+shortName(pretty, "openSUSE")+")", "Zypper"
	case strings.Contains(hay, "nixos") && (has("nix") || has("nix-env")):
		family, pm, label, short = "nix", "nix", "NixOS (nixpkgs)", "Nix"
	case strings.Contains(hay, "gentoo") || strings.Contains(hay, "funtoo") || strings.Contains(hay, "calculate"):
		if has("emerge") {
			family, pm, label, short = "gentoo", "portage", "Gentoo (Portage)", "Portage"
		}
	case strings.Contains(hay, "void") && has("xbps-install"):
		family, pm, label, short = "void", "xbps", "Void Linux (XBPS)", "XBPS"
	case (strings.Contains(hay, "alpine") || strings.Contains(hay, "postmarketos")) && has("apk"):
		family, pm, label, short = "alpine", "apk", "Alpine Linux (APK)", "APK"
	case strings.Contains(hay, "solus") && has("eopkg"):
		family, pm, label, short = "solus", "eopkg", "Solus (eopkg)", "eopkg"
	}

	// Fallback by available package manager if /etc/os-release didn't match a known ID.
	if pm == "none" {
		switch {
		case has("pacman"):
			family, pm, label, short = "arch", "arch", "Arch Linux", "Arch"
		case has("apt-get"):
			family, pm, label, short = "debian", "apt", "APT", "APT"
		case has("dnf") || has("dnf5"):
			family, pm, label, short = "fedora", "dnf", "DNF", "DNF"
		case has("zypper"):
			family, pm, label, short = "suse", "zypper", "Zypper", "Zypper"
		case has("emerge"):
			family, pm, label, short = "gentoo", "portage", "Portage", "Portage"
		case has("xbps-install"):
			family, pm, label, short = "void", "xbps", "XBPS", "XBPS"
		case has("apk"):
			family, pm, label, short = "alpine", "apk", "APK", "APK"
		case has("eopkg"):
			family, pm, label, short = "solus", "eopkg", "eopkg", "eopkg"
		case has("nix") || has("nix-env"):
			family, pm, label, short = "nix", "nix", "Nix (nixpkgs)", "Nix"
		}
	}

	return DistroInfo{
		ID:            id,
		IDLike:        idLike,
		PrettyName:    pretty,
		VersionID:     ver,
		Family:        family,
		NativePM:      pm,
		NativeLabel:   label,
		NativeShort:   short,
		SupportsAUR:   pm == "arch",
		SupportsDeb:   pm == "apt" || pm == "arch",
		SupportsRPM:   pm == "dnf" || pm == "zypper" || pm == "arch",
		AvailablePMs:  avail,
		UniversalMode: pm != "arch",
	}
}

func shortName(pretty, fallback string) string {
	f := strings.Fields(pretty)
	if len(f) == 0 {
		return fallback
	}
	return f[0]
}

func detectDistro() DistroInfo {
	distroOnce.Do(func() {
		rel := map[string]string{}
		for _, p := range []string{"/etc/os-release", "/usr/lib/os-release"} {
			if b, err := os.ReadFile(p); err == nil {
				rel = parseOSRelease(string(b))
				break
			}
		}
		distroVal = detectDistroFrom(rel, hasBin)
	})
	return distroVal
}

func dnfBin() string {
	if hasBin("dnf5") {
		return "dnf5"
	}
	return "dnf"
}

// ---------- Cross-distro curated apps (for non-Arch distros without AppStream) ----------

var universalApps = []struct {
	name, summary, icon string
	cats                []string
	pkg                 map[string]string
}{
	{"Firefox", "Szybka i prywatna przeglądarka internetowa Mozilla", "firefox", []string{"internet"}, map[string]string{"apt": "firefox", "dnf": "firefox", "zypper": "MozillaFirefox", "nix": "firefox", "portage": "www-client/firefox", "xbps": "firefox", "apk": "firefox", "eopkg": "firefox"}},
	{"Chromium", "Open-source przeglądarka internetowa", "chromium", []string{"internet"}, map[string]string{"apt": "chromium", "dnf": "chromium", "zypper": "chromium", "nix": "chromium", "portage": "www-client/chromium", "xbps": "chromium", "apk": "chromium"}},
	{"Thunderbird", "Klient poczty, kalendarza i RSS od Mozilli", "thunderbird", []string{"internet", "office"}, map[string]string{"apt": "thunderbird", "dnf": "thunderbird", "zypper": "MozillaThunderbird", "nix": "thunderbird", "portage": "mail-client/thunderbird", "xbps": "thunderbird"}},
	{"VLC", "Odtwarzacz multimedialny obsługujący prawie wszystkie formaty", "vlc", []string{"multimedia"}, map[string]string{"apt": "vlc", "dnf": "vlc", "zypper": "vlc", "nix": "vlc", "portage": "media-video/vlc", "xbps": "vlc", "apk": "vlc", "eopkg": "vlc"}},
	{"mpv", "Lekki i szybki odtwarzacz wideo", "mpv", []string{"multimedia"}, map[string]string{"apt": "mpv", "dnf": "mpv", "zypper": "mpv", "nix": "mpv", "portage": "media-video/mpv", "xbps": "mpv", "apk": "mpv"}},
	{"GIMP", "Edytor grafiki rastrowej i zdjęć", "gimp", []string{"graphics"}, map[string]string{"apt": "gimp", "dnf": "gimp", "zypper": "gimp", "nix": "gimp", "portage": "media-gfx/gimp", "xbps": "gimp", "apk": "gimp", "eopkg": "gimp"}},
	{"Inkscape", "Edytor grafiki wektorowej SVG", "inkscape", []string{"graphics"}, map[string]string{"apt": "inkscape", "dnf": "inkscape", "zypper": "inkscape", "nix": "inkscape", "portage": "media-gfx/inkscape", "xbps": "inkscape", "apk": "inkscape"}},
	{"Krita", "Profesjonalny program do malowania cyfrowego", "krita", []string{"graphics"}, map[string]string{"apt": "krita", "dnf": "krita", "zypper": "krita", "nix": "krita", "portage": "media-gfx/krita", "xbps": "krita"}},
	{"Blender", "Tworzenie grafiki 3D, animacji i renderowania", "blender", []string{"graphics", "multimedia"}, map[string]string{"apt": "blender", "dnf": "blender", "zypper": "blender", "nix": "blender", "portage": "media-gfx/blender", "xbps": "blender"}},
	{"OBS Studio", "Nagrywanie ekranu i streaming na żywo", "com.obsproject.Studio", []string{"multimedia", "games"}, map[string]string{"apt": "obs-studio", "dnf": "obs-studio", "zypper": "obs-studio", "nix": "obs-studio", "portage": "media-video/obs-studio", "xbps": "obs-studio"}},
	{"Kdenlive", "Nieliniowy edytor montażu wideo", "kdenlive", []string{"multimedia"}, map[string]string{"apt": "kdenlive", "dnf": "kdenlive", "zypper": "kdenlive", "nix": "kdenlive", "portage": "kde-apps/kdenlive", "xbps": "kdenlive"}},
	{"Audacity", "Edytor i rejestrator dźwięku", "audacity", []string{"multimedia"}, map[string]string{"apt": "audacity", "dnf": "audacity", "zypper": "audacity", "nix": "audacity", "portage": "media-sound/audacity", "xbps": "audacity"}},
	{"LibreOffice", "Pełny pakiet biurowy (Writer, Calc, Impress)", "libreoffice-startcenter", []string{"office"}, map[string]string{"apt": "libreoffice", "dnf": "libreoffice", "zypper": "libreoffice", "nix": "libreoffice", "portage": "app-office/libreoffice", "xbps": "libreoffice", "apk": "libreoffice"}},
	{"Steam", "Platforma gier Steam z Proton", "steam", []string{"games"}, map[string]string{"apt": "steam", "dnf": "steam", "zypper": "steam", "nix": "steam", "portage": "games-util/steam-launcher", "xbps": "steam"}},
	{"Lutris", "Menedżer gier Wine, Proton i emulatorów", "lutris", []string{"games"}, map[string]string{"apt": "lutris", "dnf": "lutris", "zypper": "lutris", "nix": "lutris", "portage": "games-util/lutris", "xbps": "lutris"}},
	{"Prism Launcher", "Wieloinstancjowy launcher Minecraft open-source", "org.prismlauncher.PrismLauncher", []string{"games"}, map[string]string{"nix": "prismlauncher", "dnf": "prismlauncher", "xbps": "prismlauncher", "portage": "games-action/prismlauncher"}},
	{"RetroArch", "Frontend emulatorów konsol retro", "retroarch", []string{"games"}, map[string]string{"apt": "retroarch", "dnf": "retroarch", "zypper": "retroarch", "nix": "retroarch", "portage": "games-emulation/retroarch", "xbps": "retroarch"}},
	{"Godot", "Open-source silnik do tworzenia gier 2D/3D", "godot", []string{"development", "games"}, map[string]string{"apt": "godot3", "dnf": "godot", "zypper": "godot", "nix": "godot_4", "portage": "games-engines/godot", "xbps": "godot"}},
	{"Neovim", "Nowoczesny, rozszerzalny edytor kodu", "nvim", []string{"development"}, map[string]string{"apt": "neovim", "dnf": "neovim", "zypper": "neovim", "nix": "neovim", "portage": "app-editors/neovim", "xbps": "neovim", "apk": "neovim"}},
	{"Git", "Rozproszony system kontroli wersji", "git", []string{"development"}, map[string]string{"apt": "git", "dnf": "git", "zypper": "git", "nix": "git", "portage": "dev-vcs/git", "xbps": "git", "apk": "git", "eopkg": "git"}},
	{"btop", "Nowoczesny monitor zasobów CPU/RAM/GPU w terminalu", "btop", []string{"system", "utility"}, map[string]string{"apt": "btop", "dnf": "btop", "zypper": "btop", "nix": "btop", "portage": "sys-process/btop", "xbps": "btop", "apk": "btop"}},
	{"fastfetch", "Szybkie informacje o systemie w terminalu", "utilities-terminal", []string{"system", "utility"}, map[string]string{"apt": "fastfetch", "dnf": "fastfetch", "zypper": "fastfetch", "nix": "fastfetch", "portage": "app-misc/fastfetch", "xbps": "fastfetch", "apk": "fastfetch"}},
	{"KeePassXC", "Lokalny menedżer haseł open-source", "keepassxc", []string{"utility", "system"}, map[string]string{"apt": "keepassxc", "dnf": "keepassxc", "zypper": "keepassxc", "nix": "keepassxc", "portage": "app-admin/keepassxc", "xbps": "keepassxc", "apk": "keepassxc"}},
	{"qBittorrent", "Lekki klient BitTorrent", "qbittorrent", []string{"internet"}, map[string]string{"apt": "qbittorrent", "dnf": "qbittorrent", "zypper": "qbittorrent", "nix": "qbittorrent", "portage": "net-p2p/qbittorrent", "xbps": "qbittorrent", "apk": "qbittorrent"}},
	{"Kitty", "Szybki emulator terminala z akceleracją GPU", "kitty", []string{"system", "development"}, map[string]string{"apt": "kitty", "dnf": "kitty", "zypper": "kitty", "nix": "kitty", "portage": "x11-terms/kitty", "xbps": "kitty", "apk": "kitty"}},
	{"Alacritty", "Minimalistyczny terminal GPU w Rust", "Alacritty", []string{"system", "development"}, map[string]string{"apt": "alacritty", "dnf": "alacritty", "zypper": "alacritty", "nix": "alacritty", "portage": "x11-terms/alacritty", "xbps": "alacritty", "apk": "alacritty"}},
	{"Wine", "Uruchamianie programów Windows (.exe / .msi)", "wine", []string{"games", "utility"}, map[string]string{"apt": "wine", "dnf": "wine", "zypper": "wine", "nix": "wine", "portage": "virtual/wine", "xbps": "wine"}},
	{"Telegram", "Szybki komunikator desktopowy", "telegram", []string{"internet"}, map[string]string{"apt": "telegram-desktop", "dnf": "telegram-desktop", "zypper": "telegram-desktop", "nix": "telegram-desktop", "portage": "net-im/telegram-desktop", "xbps": "telegram-desktop"}},
	{"GParted", "Edytor partycji dyskowych", "gparted", []string{"system"}, map[string]string{"apt": "gparted", "dnf": "gparted", "zypper": "gparted", "nix": "gparted", "portage": "sys-block/gparted", "xbps": "gparted"}},
	{"Flameshot", "Narzędzie do zrzutów ekranu z adnotacjami", "flameshot", []string{"utility", "graphics"}, map[string]string{"apt": "flameshot", "dnf": "flameshot", "zypper": "flameshot", "nix": "flameshot", "portage": "media-gfx/flameshot", "xbps": "flameshot"}},
	{"Discord", "Komunikator głosowy i tekstowy dla graczy i zespołów", "discord", []string{"internet", "games"}, map[string]string{"nix": "discord", "portage": "net-im/discord", "xbps": "discord"}},
	{"Zed", "Szybki edytor kodu", "zed", []string{"development"}, map[string]string{"nix": "zed-editor"}},
	{"Ghostty", "Natywny emulator terminala z akceleracją GPU", "com.mitchellh.ghostty", []string{"development", "system"}, map[string]string{"nix": "ghostty", "dnf": "ghostty", "apk": "ghostty"}},
}

func nativeCatalogItems(d DistroInfo, installed map[string]string) []map[string]any {
	if d.NativePM == "none" || d.NativePM == "arch" {
		return nil
	}
	var out []map[string]any
	for i, app := range universalApps {
		pkg := app.pkg[d.NativePM]
		if pkg == "" {
			continue
		}
		ver, inst := installed[pkg]
		if !inst {
			// Check short basename for Gentoo category/pkg
			if idx := strings.IndexByte(pkg, '/'); idx >= 0 {
				ver, inst = installed[pkg[idx+1:]]
			}
		}
		m := newItem("arch", pkg, app.name, app.summary, ver, "", app.icon, inst)
		m["cats"] = app.cats
		m["repo"] = d.NativeShort
		m["pm"] = d.NativePM
		m["rank"] = i
		out = append(out, m)
	}
	return out
}

// ---------- Native Installed ----------

func nativeInstalledMap(pm string) map[string]string {
	res := map[string]string{}
	switch pm {
	case "apt":
		_, o, _ := runCmd(20*time.Second, nil, "dpkg-query", "-W", "-f=${Package}\t${Version}\n")
		for _, ln := range strings.Split(o, "\n") {
			p := strings.SplitN(ln, "\t", 2)
			if len(p) == 2 && p[0] != "" {
				res[p[0]] = p[1]
			}
		}
	case "dnf", "zypper":
		_, o, _ := runCmd(20*time.Second, nil, "rpm", "-qa", "--qf", "%{NAME}\t%{VERSION}-%{RELEASE}\n")
		for _, ln := range strings.Split(o, "\n") {
			p := strings.SplitN(ln, "\t", 2)
			if len(p) == 2 && p[0] != "" {
				res[p[0]] = p[1]
			}
		}
	case "nix":
		if hasBin("nix") {
			rc, o, _ := runCmd(15*time.Second, nil, "nix", "profile", "list", "--json")
			if rc == 0 {
				var parsed struct {
					Elements map[string]struct {
						AttrPath string `json:"attrPath"`
					} `json:"elements"`
				}
				if json.Unmarshal([]byte(o), &parsed) == nil {
					for k, e := range parsed.Elements {
						name := k
						if e.AttrPath != "" {
							parts := strings.Split(e.AttrPath, ".")
							name = parts[len(parts)-1]
						}
						res[name] = "nix"
					}
					return res
				}
			}
		}
		if hasBin("nix-env") {
			_, o, _ := runCmd(15*time.Second, nil, "nix-env", "-q")
			for _, ln := range strings.Fields(o) {
				res[ln] = "nix"
			}
		}
	case "portage":
		if hasBin("qlist") {
			_, o, _ := runCmd(20*time.Second, nil, "qlist", "-Iv")
			for _, ln := range strings.Fields(o) {
				res[ln] = ""
			}
		} else if ents, err := os.ReadDir("/var/db/pkg"); err == nil {
			for _, cat := range ents {
				if !cat.IsDir() {
					continue
				}
				pkgs, _ := os.ReadDir(filepath.Join("/var/db/pkg", cat.Name()))
				for _, p := range pkgs {
					res[cat.Name()+"/"+p.Name()] = ""
				}
			}
		}
	case "xbps":
		_, o, _ := runCmd(20*time.Second, nil, "xbps-query", "-l")
		for _, ln := range strings.Split(o, "\n") {
			f := strings.Fields(ln)
			if len(f) >= 2 {
				nv := f[1]
				if idx := strings.LastIndexByte(nv, '-'); idx > 0 {
					res[nv[:idx]] = nv[idx+1:]
				}
			}
		}
	case "apk":
		_, o, _ := runCmd(15*time.Second, nil, "apk", "info", "-v")
		re := regexp.MustCompile(`^(.+?)-(\d.*)$`)
		for _, ln := range strings.Split(o, "\n") {
			ln = strings.TrimSpace(ln)
			if m := re.FindStringSubmatch(ln); m != nil {
				res[m[1]] = m[2]
			}
		}
	case "eopkg":
		_, o, _ := runCmd(15*time.Second, nil, "eopkg", "list-installed")
		for _, ln := range strings.Split(o, "\n") {
			f := strings.Fields(ln)
			if len(f) >= 3 {
				res[f[0]] = f[2]
			}
		}
	}
	return res
}

func nativeInstalledItems(d DistroInfo) ([]map[string]any, []map[string]any) {
	items := []map[string]any{}
	deps := []map[string]any{}
	switch d.NativePM {
	case "apt":
		_, o, _ := runCmd(25*time.Second, nil, "dpkg-query", "-W", "-f=${Package}\t${Version}\t${binary:Summary}\t${Installed-Size}\t${db:Status-Abbrev}\n")
		for _, ln := range strings.Split(o, "\n") {
			p := strings.Split(ln, "\t")
			if len(p) < 5 || !strings.HasPrefix(p[4], "ii") {
				continue
			}
			it := newItem("arch", p[0], p[0], p[2], p[1], "", p[0], true)
			if kb, err := strconv.Atoi(strings.TrimSpace(p[3])); err == nil {
				it["size"] = fmt.Sprintf("%.1f MiB", float64(kb)/1024)
			}
			it["pm"] = "apt"
			if strings.HasPrefix(p[0], "lib") {
				deps = append(deps, it)
			} else {
				items = append(items, it)
			}
		}
	case "dnf", "zypper":
		_, o, _ := runCmd(25*time.Second, nil, "rpm", "-qa", "--qf", "%{NAME}\t%{VERSION}-%{RELEASE}\t%{SUMMARY}\t%{SIZE}\n")
		for _, ln := range strings.Split(o, "\n") {
			p := strings.Split(ln, "\t")
			if len(p) < 4 || p[0] == "" {
				continue
			}
			it := newItem("arch", p[0], p[0], p[2], p[1], "", p[0], true)
			if b, err := strconv.ParseInt(strings.TrimSpace(p[3]), 10, 64); err == nil {
				it["size"] = fmt.Sprintf("%.1f MiB", float64(b)/1048576)
			}
			it["pm"] = d.NativePM
			if strings.HasPrefix(p[0], "lib") {
				deps = append(deps, it)
			} else {
				items = append(items, it)
			}
		}
	default:
		for name, ver := range nativeInstalledMap(d.NativePM) {
			it := newItem("arch", name, name, "", ver, "", name, true)
			it["pm"] = d.NativePM
			items = append(items, it)
		}
		sort.Slice(items, func(i, j int) bool { return strFromMap(items[i], "name") < strFromMap(items[j], "name") })
	}
	return items, deps
}

// ---------- Native Search ----------

func nativeSearch(d DistroInfo, q string) ([]map[string]any, error) {
	if q == "" {
		return []map[string]any{}, nil
	}
	inst := nativeInstalledMap(d.NativePM)
	res := []map[string]any{}
	switch d.NativePM {
	case "apt":
		_, o, _ := runCmd(25*time.Second, nil, "apt-cache", "search", "--", q)
		for _, ln := range strings.Split(o, "\n") {
			p := strings.SplitN(ln, " - ", 2)
			if len(p) == 2 && p[0] != "" {
				nm := strings.TrimSpace(p[0])
				ver, ok := inst[nm]
				it := newItem("arch", nm, nm, strings.TrimSpace(p[1]), ver, "", nm, ok)
				it["repo"] = "APT"
				it["pm"] = "apt"
				res = append(res, it)
			}
		}
	case "dnf":
		_, o, _ := runCmd(35*time.Second, nil, dnfBin(), "search", "-q", q)
		for _, ln := range strings.Split(o, "\n") {
			p := strings.SplitN(ln, " : ", 2)
			if len(p) == 2 {
				nm := strings.SplitN(strings.TrimSpace(p[0]), ".", 2)[0]
				if nm == "" || strings.Contains(nm, " ") {
					continue
				}
				ver, ok := inst[nm]
				it := newItem("arch", nm, nm, strings.TrimSpace(p[1]), ver, "", nm, ok)
				it["repo"] = "DNF"
				it["pm"] = "dnf"
				res = append(res, it)
			}
		}
	case "zypper":
		_, o, _ := runCmd(30*time.Second, nil, "zypper", "--no-refresh", "search", q)
		for _, ln := range strings.Split(o, "\n") {
			if !strings.Contains(ln, "|") || strings.HasPrefix(strings.TrimSpace(ln), "S ") || strings.HasPrefix(strings.TrimSpace(ln), "--") {
				continue
			}
			p := strings.Split(ln, "|")
			if len(p) >= 3 {
				nm := strings.TrimSpace(p[1])
				desc := strings.TrimSpace(p[2])
				if nm == "" {
					continue
				}
				ver, ok := inst[nm]
				it := newItem("arch", nm, nm, desc, ver, "", nm, ok)
				it["repo"] = "Zypper"
				it["pm"] = "zypper"
				res = append(res, it)
			}
		}
	case "nix":
		if hasBin("nix") {
			rc, o, _ := runCmd(40*time.Second, nil, "nix", "--extra-experimental-features", "nix-command flakes", "search", "--json", "nixpkgs", q)
			if rc == 0 {
				var m map[string]struct {
					Pname       string `json:"pname"`
					Version     string `json:"version"`
					Description string `json:"description"`
				}
				if json.Unmarshal([]byte(o), &m) == nil {
					for attr, v := range m {
						parts := strings.Split(attr, ".")
						nm := v.Pname
						if nm == "" {
							nm = parts[len(parts)-1]
						}
						attrKey := parts[len(parts)-1]
						_, ok := inst[nm]
						it := newItem("arch", attrKey, nm, v.Description, v.Version, "", nm, ok)
						it["repo"] = "nixpkgs"
						it["pm"] = "nix"
						res = append(res, it)
						if len(res) >= listLimit {
							break
						}
					}
					break
				}
			}
		}
		if hasBin("nix-env") {
			_, o, _ := runCmd(40*time.Second, nil, "nix-env", "-qaP", "--description", ".*"+q+".*")
			for _, ln := range strings.Split(o, "\n") {
				f := strings.Fields(ln)
				if len(f) >= 2 {
					attr := strings.TrimPrefix(f[0], "nixos.")
					attr = strings.TrimPrefix(attr, "nixpkgs.")
					desc := ""
					if len(f) >= 3 {
						desc = strings.Join(f[2:], " ")
					}
					_, ok := inst[attr]
					it := newItem("arch", attr, f[1], desc, "", "", attr, ok)
					it["repo"] = "nixpkgs"
					it["pm"] = "nix"
					res = append(res, it)
				}
			}
		}
	case "portage":
		if hasBin("eix") {
			_, o, _ := runCmd(25*time.Second, nil, "eix", "--nocolor", "--compact", q)
			re := regexp.MustCompile(`^\S*\s+(\S+/\S+)\s+\[.*?\]\s+(?:\S+\s+)?(.*)$`)
			for _, ln := range strings.Split(o, "\n") {
				if m := re.FindStringSubmatch(ln); m != nil {
					pkg := m[1]
					nm := pkg[strings.LastIndexByte(pkg, '/')+1:]
					_, ok := inst[pkg]
					it := newItem("arch", pkg, nm, strings.TrimSpace(m[2]), "", "", nm, ok)
					it["repo"] = "Portage"
					it["pm"] = "portage"
					res = append(res, it)
				}
			}
		} else {
			_, o, _ := runCmd(40*time.Second, nil, "emerge", "--search", "--nocolor", q)
			var curPkg, curDesc string
			for _, ln := range strings.Split(o, "\n") {
				t := strings.TrimSpace(ln)
				if strings.HasPrefix(t, "*  ") {
					if curPkg != "" {
						nm := curPkg[strings.LastIndexByte(curPkg, '/')+1:]
						_, ok := inst[curPkg]
						it := newItem("arch", curPkg, nm, curDesc, "", "", nm, ok)
						it["repo"] = "Portage"
						it["pm"] = "portage"
						res = append(res, it)
					}
					curPkg = strings.Fields(strings.TrimPrefix(t, "*  "))[0]
					curDesc = ""
				} else if strings.HasPrefix(t, "Description:") {
					curDesc = strings.TrimSpace(strings.TrimPrefix(t, "Description:"))
				}
			}
			if curPkg != "" {
				nm := curPkg[strings.LastIndexByte(curPkg, '/')+1:]
				_, ok := inst[curPkg]
				it := newItem("arch", curPkg, nm, curDesc, "", "", nm, ok)
				it["repo"] = "Portage"
				it["pm"] = "portage"
				res = append(res, it)
			}
		}
	case "xbps":
		_, o, _ := runCmd(25*time.Second, nil, "xbps-query", "-Rs", q)
		for _, ln := range strings.Split(o, "\n") {
			f := strings.Fields(ln)
			if len(f) >= 3 {
				nv := f[1]
				nm, ver := nv, ""
				if idx := strings.LastIndexByte(nv, '-'); idx > 0 {
					nm, ver = nv[:idx], nv[idx+1:]
				}
				_, ok := inst[nm]
				it := newItem("arch", nm, nm, strings.Join(f[2:], " "), ver, "", nm, ok)
				it["repo"] = "XBPS"
				it["pm"] = "xbps"
				res = append(res, it)
			}
		}
	case "apk":
		_, o, _ := runCmd(20*time.Second, nil, "apk", "search", "-v", q)
		re := regexp.MustCompile(`^(\S+)-(\d\S*)\s+-\s+(.*)$`)
		for _, ln := range strings.Split(o, "\n") {
			if m := re.FindStringSubmatch(strings.TrimSpace(ln)); m != nil {
				_, ok := inst[m[1]]
				it := newItem("arch", m[1], m[1], m[3], m[2], "", m[1], ok)
				it["repo"] = "APK"
				it["pm"] = "apk"
				res = append(res, it)
			}
		}
	case "eopkg":
		_, o, _ := runCmd(25*time.Second, nil, "eopkg", "search", q)
		for _, ln := range strings.Split(o, "\n") {
			p := strings.SplitN(ln, " - ", 2)
			if len(p) == 2 && p[0] != "" {
				nm := strings.TrimSpace(p[0])
				ver, ok := inst[nm]
				it := newItem("arch", nm, nm, strings.TrimSpace(p[1]), ver, "", nm, ok)
				it["repo"] = "eopkg"
				it["pm"] = "eopkg"
				res = append(res, it)
			}
		}
	default:
		return []map[string]any{}, nil
	}
	ranked := rankMaps(res, q, func(m map[string]any) string { return strFromMap(m, "name") })
	if len(ranked) > listLimit {
		ranked = ranked[:listLimit]
	}
	return ranked, nil
}

// ---------- Native Updates ----------

func nativeUpdates(d DistroInfo) ([]map[string]any, string) {
	res := []map[string]any{}
	switch d.NativePM {
	case "apt":
		_, o, _ := runCmd(30*time.Second, nil, "apt", "list", "--upgradable")
		re := regexp.MustCompile(`^([^/\s]+)/\S+\s+(\S+)\s+\S+\s+\[upgradable from:\s+([^\]]+)\]`)
		for _, ln := range strings.Split(o, "\n") {
			if m := re.FindStringSubmatch(ln); m != nil {
				it := newItem("arch", m[1], m[1], "", m[2], "", m[1], true)
				it["oldVersion"] = m[3]
				it["pm"] = "apt"
				res = append(res, it)
			}
		}
		return res, ""
	case "dnf":
		rc, o, _ := runCmd(60*time.Second, nil, dnfBin(), "check-update", "-q")
		if rc == 0 {
			return res, ""
		}
		inst := nativeInstalledMap("dnf")
		for _, ln := range strings.Split(o, "\n") {
			f := strings.Fields(ln)
			if len(f) >= 3 && !strings.HasPrefix(f[0], "Last") && strings.Contains(f[0], ".") {
				nm := strings.SplitN(f[0], ".", 2)[0]
				it := newItem("arch", nm, nm, "", f[1], "", nm, true)
				it["oldVersion"] = inst[nm]
				it["pm"] = "dnf"
				res = append(res, it)
			}
		}
		return res, ""
	case "zypper":
		_, o, _ := runCmd(40*time.Second, nil, "zypper", "--no-refresh", "list-updates")
		for _, ln := range strings.Split(o, "\n") {
			p := strings.Split(ln, "|")
			if len(p) >= 5 && strings.TrimSpace(p[0]) == "v" {
				nm := strings.TrimSpace(p[2])
				it := newItem("arch", nm, nm, "", strings.TrimSpace(p[4]), "", nm, true)
				it["oldVersion"] = strings.TrimSpace(p[3])
				it["pm"] = "zypper"
				res = append(res, it)
			}
		}
		return res, ""
	case "xbps":
		_, o, _ := runCmd(30*time.Second, nil, "xbps-install", "-un")
		for _, ln := range strings.Split(o, "\n") {
			f := strings.Fields(ln)
			if len(f) >= 2 && f[1] == "update" {
				nv := f[0]
				if idx := strings.LastIndexByte(nv, '-'); idx > 0 {
					nm := nv[:idx]
					it := newItem("arch", nm, nm, "", nv[idx+1:], "", nm, true)
					it["pm"] = "xbps"
					res = append(res, it)
				}
			}
		}
		return res, ""
	case "apk":
		_, o, _ := runCmd(25*time.Second, nil, "apk", "version", "-l", "<")
		re := regexp.MustCompile(`^(\S+)-(\d\S*)\s+<\s+(\S+)`)
		for _, ln := range strings.Split(o, "\n") {
			if m := re.FindStringSubmatch(strings.TrimSpace(ln)); m != nil {
				it := newItem("arch", m[1], m[1], "", m[3], "", m[1], true)
				it["oldVersion"] = m[2]
				it["pm"] = "apk"
				res = append(res, it)
			}
		}
		return res, ""
	case "eopkg":
		_, o, _ := runCmd(25*time.Second, nil, "eopkg", "list-upgrades")
		for _, ln := range strings.Split(o, "\n") {
			f := strings.Fields(ln)
			if len(f) >= 2 {
				it := newItem("arch", f[0], f[0], "", f[1], "", f[0], true)
				it["pm"] = "eopkg"
				res = append(res, it)
			}
		}
		return res, ""
	case "nix":
		return res, "W NixOS system aktualizuje się deklaratywnie (sudo nixos-rebuild switch --upgrade); pakiety użytkownika: nix profile upgrade --all."
	case "portage":
		return res, "W Gentoo użyj „Aktualizuj system” (emaint sync + emerge -uDN @world) albo zaktualizuj pakiety ręcznie."
	default:
		return res, ""
	}
}

// ---------- Native Details ----------

func nativeDetails(d DistroInfo, id string) map[string]any {
	fields := [][]string{}
	desc := ""
	hp := ""
	addF := func(k, v string) {
		v = strings.TrimSpace(v)
		if v != "" {
			fields = append(fields, []string{k, v})
		}
	}
	switch d.NativePM {
	case "apt":
		_, o, _ := runCmd(15*time.Second, nil, "apt-cache", "show", id)
		for _, ln := range strings.Split(o, "\n") {
			if strings.TrimSpace(ln) == "" && len(fields) > 0 {
				break
			}
			if i := strings.IndexByte(ln, ':'); i > 0 {
				k, v := strings.TrimSpace(ln[:i]), strings.TrimSpace(ln[i+1:])
				switch k {
				case "Description-en", "Description":
					if desc == "" {
						desc = v
					}
				case "Homepage":
					hp = v
				case "Version":
					addF("Wersja", v)
				case "Section":
					addF("Sekcja", v)
				case "Installed-Size":
					addF("Rozmiar", v+" KB")
				}
			}
		}
	case "dnf", "zypper":
		cmd := []string{"rpm", "-qi", id}
		if d.NativePM == "dnf" && !isInstalledRPM(id) {
			cmd = []string{dnfBin(), "info", "-q", id}
		} else if d.NativePM == "zypper" && !isInstalledRPM(id) {
			cmd = []string{"zypper", "--no-refresh", "info", id}
		}
		_, o, _ := runCmd(20*time.Second, nil, cmd[0], cmd[1:]...)
		for _, ln := range strings.Split(o, "\n") {
			if i := strings.IndexByte(ln, ':'); i > 0 {
				k, v := strings.TrimSpace(ln[:i]), strings.TrimSpace(ln[i+1:])
				switch k {
				case "Summary":
					if desc == "" {
						desc = v
					}
				case "URL":
					hp = v
				case "Version":
					addF("Wersja", v)
				case "License":
					addF("Licencja", v)
				case "Size":
					addF("Rozmiar", v)
				}
			}
		}
	case "xbps":
		_, o, _ := runCmd(15*time.Second, nil, "xbps-query", "-RS", id)
		for _, ln := range strings.Split(o, "\n") {
			if i := strings.IndexByte(ln, ':'); i > 0 {
				k, v := strings.TrimSpace(ln[:i]), strings.TrimSpace(ln[i+1:])
				switch k {
				case "short_desc":
					desc = v
				case "homepage":
					hp = v
				case "pkgver":
					addF("Wersja", v)
				case "license":
					addF("Licencja", v)
				}
			}
		}
	case "nix":
		addF("Źródło", "nixpkgs")
		addF("Atrybut", id)
		addF("Instalacja", "nix profile install nixpkgs#"+id)
	case "portage":
		addF("Źródło", "Portage (Gentoo)")
		addF("Atom", id)
		addF("Instalacja", "emerge --ask "+id)
	case "apk":
		_, o, _ := runCmd(15*time.Second, nil, "apk", "info", "-d", "-w", id)
		lines := strings.Split(strings.TrimSpace(o), "\n")
		if len(lines) > 0 {
			desc = lines[0]
		}
		for _, l := range lines {
			if strings.HasPrefix(l, "http") {
				hp = l
				break
			}
		}
	}
	return map[string]any{
		"source": "arch", "id": id, "description": desc,
		"screenshots": []string{}, "homepage": hp, "fields": fields,
	}
}

func isInstalledRPM(id string) bool {
	rc, _, _ := runCmd(5*time.Second, nil, "rpm", "-q", id)
	return rc == 0
}

// ---------- Native Install / Remove / Update-All ----------

func cmdNative(args []string) error {
	if len(args) == 0 {
		return fmt.Errorf("użycie: kstore-backend native install|remove|update-all|clean [pakiet]")
	}
	d := detectDistro()
	op := args[0]
	pkg := ""
	if len(args) > 1 {
		pkg = args[1]
	}
	runRootCmd := func(argv []string) error {
		cmd, env := elevateCmd(argv)
		rc := runStream(env, "", cmd[0], cmd[1:]...)
		if rc != 0 {
			return fmt.Errorf("%s zakończył się kodem %d", argv[0], rc)
		}
		return nil
	}
	runUserCmd := func(argv []string) error {
		rc := runStream(ensureEnv(os.Environ()), "", argv[0], argv[1:]...)
		if rc != 0 {
			return fmt.Errorf("%s zakończył się kodem %d", argv[0], rc)
		}
		return nil
	}

	switch d.NativePM {
	case "arch":
		switch op {
		case "install":
			return cmdPacman([]string{"-S", "--needed", "--noconfirm", pkg})
		case "remove":
			return cmdPacman([]string{"-Rns", "--noconfirm", pkg})
		case "update-all":
			if aurHelper() != "" {
				return cmdYay([]string{"-Syu"})
			}
			return cmdPacman([]string{"-Syu", "--noconfirm"})
		case "clean":
			return cmdPacman([]string{"-Sc", "--noconfirm"})
		}
	case "apt":
		switch op {
		case "install":
			return runRootCmd([]string{"apt-get", "install", "-y", pkg})
		case "remove":
			return runRootCmd([]string{"apt-get", "remove", "-y", pkg})
		case "update-all":
			if err := runRootCmd([]string{"apt-get", "update"}); err != nil {
				return err
			}
			return runRootCmd([]string{"apt-get", "upgrade", "-y"})
		case "clean":
			return runRootCmd([]string{"apt-get", "clean"})
		}
	case "dnf":
		bin := dnfBin()
		switch op {
		case "install":
			return runRootCmd([]string{bin, "install", "-y", pkg})
		case "remove":
			return runRootCmd([]string{bin, "remove", "-y", pkg})
		case "update-all":
			return runRootCmd([]string{bin, "upgrade", "-y"})
		case "clean":
			return runRootCmd([]string{bin, "clean", "all"})
		}
	case "zypper":
		switch op {
		case "install":
			return runRootCmd([]string{"zypper", "--non-interactive", "install", pkg})
		case "remove":
			return runRootCmd([]string{"zypper", "--non-interactive", "remove", pkg})
		case "update-all":
			return runRootCmd([]string{"zypper", "--non-interactive", "update"})
		case "clean":
			return runRootCmd([]string{"zypper", "--non-interactive", "clean", "--all"})
		}
	case "nix":
		switch op {
		case "install":
			if hasBin("nix") {
				return runUserCmd([]string{"nix", "--extra-experimental-features", "nix-command flakes", "profile", "install", "nixpkgs#" + pkg})
			}
			return runUserCmd([]string{"nix-env", "-iA", "nixpkgs." + pkg})
		case "remove":
			if hasBin("nix") {
				if err := runUserCmd([]string{"nix", "--extra-experimental-features", "nix-command flakes", "profile", "remove", pkg}); err == nil {
					return nil
				}
			}
			return runUserCmd([]string{"nix-env", "-e", pkg})
		case "update-all":
			if hasBin("nix") {
				return runUserCmd([]string{"nix", "--extra-experimental-features", "nix-command flakes", "profile", "upgrade", ".*"})
			}
			return runUserCmd([]string{"nix-env", "-u"})
		case "clean":
			return runUserCmd([]string{"nix-collect-garbage", "-d"})
		}
	case "portage":
		switch op {
		case "install":
			return runRootCmd([]string{"emerge", "--noreplace", pkg})
		case "remove":
			return runRootCmd([]string{"emerge", "--deselect", pkg})
		case "update-all":
			return runRootCmd([]string{"emerge", "--sync"})
		case "clean":
			return fmt.Errorf("W Gentoo użyj: sudo eclean-dist --deep")
		}
	case "xbps":
		switch op {
		case "install":
			return runRootCmd([]string{"xbps-install", "-Sy", pkg})
		case "remove":
			return runRootCmd([]string{"xbps-remove", "-Ry", pkg})
		case "update-all":
			return runRootCmd([]string{"xbps-install", "-Syu"})
		case "clean":
			return runRootCmd([]string{"xbps-remove", "-Oo"})
		}
	case "apk":
		switch op {
		case "install":
			return runRootCmd([]string{"apk", "add", pkg})
		case "remove":
			return runRootCmd([]string{"apk", "del", pkg})
		case "update-all":
			if err := runRootCmd([]string{"apk", "update"}); err != nil {
				return err
			}
			return runRootCmd([]string{"apk", "upgrade"})
		case "clean":
			return runRootCmd([]string{"apk", "cache", "clean"})
		}
	case "eopkg":
		switch op {
		case "install":
			return runRootCmd([]string{"eopkg", "install", "-y", pkg})
		case "remove":
			return runRootCmd([]string{"eopkg", "remove", "-y", pkg})
		case "update-all":
			return runRootCmd([]string{"eopkg", "upgrade", "-y"})
		case "clean":
			return runRootCmd([]string{"eopkg", "delete-cache"})
		}
	}
	return fmt.Errorf("Nieobsługiwany menedżer pakietów (%s) – użyj Flatpak, AppImage lub GitHub", d.NativePM)
}

func nativeCacheDir(d DistroInfo) string {
	switch d.NativePM {
	case "arch":
		return "/var/cache/pacman/pkg"
	case "apt":
		return "/var/cache/apt/archives"
	case "dnf":
		return "/var/cache/dnf"
	case "zypper":
		return "/var/cache/zypp/packages"
	case "xbps":
		return "/var/cache/xbps"
	case "apk":
		return "/var/cache/apk"
	case "eopkg":
		return "/var/cache/eopkg/packages"
	case "portage":
		return "/var/cache/distfiles"
	default:
		return ""
	}
}

func nativeInstallHint(d DistroInfo, pkg string) string {
	switch d.NativePM {
	case "arch":
		return "sudo pacman -S " + pkg
	case "apt":
		return "sudo apt install " + pkg
	case "dnf":
		return "sudo " + dnfBin() + " install " + pkg
	case "zypper":
		return "sudo zypper install " + pkg
	case "nix":
		return "nix profile install nixpkgs#" + pkg
	case "portage":
		return "sudo emerge " + pkg
	case "xbps":
		return "sudo xbps-install " + pkg
	case "apk":
		return "sudo apk add " + pkg
	case "eopkg":
		return "sudo eopkg install " + pkg
	default:
		return pkg
	}
}

func installedPackagesMap() map[string]string {
	d := detectDistro()
	if d.NativePM == "arch" {
		return pacmanInstalled()
	}
	return nativeInstalledMap(d.NativePM)
}

func nativePackageFiles(d DistroInfo, id string) []string {
	var cmd []string
	switch d.NativePM {
	case "apt":
		cmd = []string{"dpkg", "-L", id}
	case "dnf", "zypper":
		cmd = []string{"rpm", "-ql", id}
	case "xbps":
		cmd = []string{"xbps-query", "-f", id}
	case "apk":
		cmd = []string{"apk", "info", "-L", id}
	case "eopkg":
		cmd = []string{"eopkg", "info", "-f", id}
	case "portage":
		if hasBin("equery") {
			cmd = []string{"equery", "files", id}
		} else if hasBin("qlist") {
			cmd = []string{"qlist", id}
		}
	}
	if len(cmd) == 0 {
		return nil
	}
	_, o, _ := runCmd(15*time.Second, nil, cmd[0], cmd[1:]...)
	var out []string
	for _, l := range strings.Split(o, "\n") {
		l = strings.TrimSpace(l)
		if strings.HasPrefix(l, "/") {
			out = append(out, l)
		}
	}
	return out
}

func nativeFindDesktopOrBin(d DistroInfo, id string) (desktopPath string, binPath string) {
	reDesk := regexp.MustCompile(`\.desktop$`)
	for _, l := range nativePackageFiles(d, id) {
		if strings.Contains(l, "/applications/") && reDesk.MatchString(l) && isFile(l) {
			return l, ""
		}
		if binPath == "" && (strings.HasPrefix(l, "/usr/bin/") || strings.HasPrefix(l, "/bin/")) && !strings.HasSuffix(l, "/") && isFile(l) {
			binPath = l
		}
	}
	// Fallback by matching name in standard desktop dirs (useful on NixOS, Gentoo, etc.)
	baseName := id
	if i := strings.LastIndexByte(id, '/'); i >= 0 {
		baseName = id[i+1:]
	}
	for _, dir := range []string{
		"/usr/share/applications",
		"/usr/local/share/applications",
		"/run/current-system/sw/share/applications",
		filepath.Join(homeDir, ".nix-profile/share/applications"),
		desktopDir,
	} {
		for _, cand := range []string{baseName + ".desktop", strings.ToLower(baseName) + ".desktop"} {
			p := filepath.Join(dir, cand)
			if isFile(p) {
				return p, ""
			}
		}
	}
	for _, cand := range []string{baseName, strings.ToLower(baseName)} {
		if p, err := exec.LookPath(cand); err == nil {
			return "", p
		}
	}
	return "", ""
}

func nativeLaunch(d DistroInfo, id string) map[string]any {
	desk, bin := nativeFindDesktopOrBin(d, id)
	if desk != "" {
		if hasBin("gio") {
			if err := spawnDetached("gio", "launch", desk); err == nil {
				return map[string]any{"ok": true}
			}
		}
		if hasBin("gtk-launch") {
			did := strings.TrimSuffix(filepath.Base(desk), ".desktop")
			if err := spawnDetached("gtk-launch", did); err == nil {
				return map[string]any{"ok": true}
			}
		}
		return map[string]any{"ok": false, "error": "Brak gio/gtk-launch do uruchomienia aplikacji"}
	}
	if bin != "" {
		tcmd := terminalCommand(bin)
		if len(tcmd) == 0 {
			return map[string]any{"ok": false, "error": "Nie znaleziono emulatora terminala (ustaw $TERMINAL)"}
		}
		if err := spawnDetached(tcmd[0], tcmd[1:]...); err != nil {
			return map[string]any{"ok": false, "error": err.Error()}
		}
		return map[string]any{"ok": true}
	}
	return map[string]any{"ok": false, "error": "Ten pakiet nie ma programu do uruchomienia"}
}
