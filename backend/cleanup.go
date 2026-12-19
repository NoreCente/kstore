package main

import (
	"fmt"
	"io/fs"
	"os"
	"path/filepath"
	"regexp"
	"strconv"
	"strings"
	"sync"
	"time"
)

func dirSize(root string) (int64, int) {
	var total int64
	var count int
	_ = filepath.WalkDir(root, func(p string, d fs.DirEntry, err error) error {
		if err != nil || d.IsDir() {
			return nil
		}
		if info, ierr := d.Info(); ierr == nil && info.Mode().IsRegular() {
			total += info.Size()
			count++
		}
		return nil
	})
	return total, count
}

func parsePacmanSize(s string) int64 {
	fields := strings.Fields(s)
	if len(fields) < 2 {
		return 0
	}
	numStr := strings.ReplaceAll(fields[0], ",", ".")
	val, err := strconv.ParseFloat(numStr, 64)
	if err != nil {
		return 0
	}
	mult := map[string]float64{"B": 1, "KiB": 1024, "MiB": 1024 * 1024, "GiB": 1024 * 1024 * 1024}[fields[1]]
	if mult == 0 {
		mult = 1
	}
	return int64(val * mult)
}

func cmdCleanupInfo() map[string]any {
	d := detectDistro()
	nativeCache := nativeCacheDir(d)
	var (
		orphans      = []string{}
		orphansSize  int64
		pacmanSize   int64
		pacmanFiles  int
		yaySize      int64
		storeSize    int64
		dlSize       int64
		trashSize    int64
		trashCount   int
		journalSize  int64
		fpUnused     = []string{}
		wg           sync.WaitGroup
	)
	wg.Add(7)
	go func() {
		defer wg.Done()
		if d.NativePM == "arch" {
			_, o, _ := runCmd(20*time.Second, nil, "pacman", "-Qdtq")
			orphans = strings.Fields(o)
			if len(orphans) > 0 {
				_, qi, _ := runCmd(20*time.Second, nil, "pacman", append([]string{"-Qi"}, orphans...)...)
				for _, p := range parsePacmanInfo(qi) {
					orphansSize += parsePacmanSize(p["Installed Size"])
				}
			} else {
				orphans = []string{}
			}
		} else if d.NativePM == "apt" && hasBin("apt-get") {
			_, o, _ := runCmd(20*time.Second, nil, "apt-get", "-s", "autoremove")
			for _, ln := range strings.Split(o, "\n") {
				if strings.HasPrefix(ln, "Remv ") {
					f := strings.Fields(ln)
					if len(f) >= 2 {
						orphans = append(orphans, f[1])
					}
				}
			}
		}
	}()
	go func() {
		defer wg.Done()
		if nativeCache != "" {
			pacmanSize, pacmanFiles = dirSize(nativeCache)
		}
	}()
	go func() {
		defer wg.Done()
		if d.SupportsAUR {
			y1, _ := dirSize(filepath.Join(cacheHome, "yay"))
			y2, _ := dirSize(filepath.Join(cacheHome, "paru"))
			yaySize = y1 + y2
		}
	}()
	go func() {
		defer wg.Done()
		storeSize, _ = dirSize(cacheDir)
		dlSize, _ = dirSize(dlDir)
	}()
	go func() {
		defer wg.Done()
		trashDir := filepath.Join(dataHome, "Trash")
		trashSize, _ = dirSize(trashDir)
		if ents, err := os.ReadDir(filepath.Join(trashDir, "files")); err == nil {
			trashCount = len(ents)
		}
	}()
	go func() {
		defer wg.Done()
		journalSize, _ = dirSize("/var/log/journal")
	}()
	go func() {
		defer wg.Done()
		if !hasBin("flatpak") {
			return
		}
		_, o, _ := runCmd(25*time.Second, nil, "flatpak", "uninstall", "--unused", "--user")
		re := regexp.MustCompile(`(?m)^\s*\d+\.\s+\S*\s*(\S+)`)
		for _, m := range re.FindAllStringSubmatch(o, -1) {
			if len(m) > 1 {
				fpUnused = append(fpUnused, m[1])
			}
		}
	}()
	wg.Wait()

	return map[string]any{
		"nativePM":         d.NativePM,
		"nativeLabel":      d.NativeLabel,
		"nativeCachePath":  nativeCache,
		"orphans":          orphans,
		"orphansSize":      orphansSize,
		"pacmanCache":      pacmanSize,
		"pacmanCacheFiles": pacmanFiles,
		"yayCache":         yaySize,
		"storeCache":       storeSize,
		"downloadsCache":   dlSize,
		"flatpakUnused":    fpUnused,
		"trash":            trashSize,
		"trashCount":       trashCount,
		"journal":          journalSize,
		"total":            orphansSize + pacmanSize + yaySize + trashSize + storeSize,
		"updatedAt":        time.Now().Unix(),
	}
}

func emptyTrashNative() error {
	trash := filepath.Join(dataHome, "Trash")
	for _, sub := range []string{"files", "info", "expunged"} {
		dir := filepath.Join(trash, sub)
		ents, err := os.ReadDir(dir)
		if err != nil {
			continue
		}
		for _, e := range ents {
			if err := os.RemoveAll(filepath.Join(dir, e.Name())); err != nil {
				return err
			}
		}
	}
	return nil
}

func clearStoreCacheFiles(scope string) {
	ents, err := os.ReadDir(cacheDir)
	if err != nil {
		return
	}
	for _, e := range ents {
		fn := e.Name()
		full := filepath.Join(cacheDir, fn)
		remove := false
		switch scope {
		case "downloads":
			remove = fn == "downloads" || fn == "deb" || fn == "debbuild" || fn == "rpmbuild"
		case "catalog":
			remove = strings.HasPrefix(fn, "cat-") || fn == "featured.json" || fn == "arch-appstream" ||
				strings.HasPrefix(fn, "flathub-") || strings.HasPrefix(fn, "appimage-feed") || fn == "arch-popularity.json"
		case "games":
			remove = strings.HasPrefix(fn, "games-")
		case "icons":
			remove = fn == "icon-files-v1.json"
		case "store":
			remove = strings.HasPrefix(fn, "cat-") || strings.HasPrefix(fn, "games-") ||
				strings.HasPrefix(fn, "flathub-") || strings.HasPrefix(fn, "appimage-feed") ||
				fn == "featured.json" || fn == "arch-popularity.json" || fn == "arch-appstream" ||
				fn == "downloads" || fn == "deb" || fn == "debbuild" || fn == "rpmbuild" || fn == "icon-files-v1.json"
		}
		if remove {
			_ = os.RemoveAll(full)
		}
	}
}

func cmdCleanup(what string) error {
	d := detectDistro()
	switch what {
	case "orphans":
		if d.NativePM == "apt" {
			argv, env := elevateCmd([]string{"apt-get", "autoremove", "-y"})
			if rc := runStream(env, "", argv[0], argv[1:]...); rc != 0 {
				return fmt.Errorf("apt-get autoremove zakończył się kodem %d", rc)
			}
			say("Usunięto nieużywane zależności APT")
			return nil
		}
		if d.NativePM != "arch" {
			return fmt.Errorf("Usuwanie osieroconych pakietów nie jest automatyczne w %s", d.NativeLabel)
		}
		_, o, _ := runCmd(20*time.Second, nil, "pacman", "-Qdtq")
		orphans := strings.Fields(o)
		if len(orphans) == 0 {
			say("Brak osieroconych pakietów")
			return nil
		}
		return cmdPacman(append([]string{"-Rns", "--noconfirm"}, orphans...))
	case "native-cache":
		return cmdNative([]string{"clean"})
	case "pacman-cache":
		if d.NativePM != "arch" {
			return cmdNative([]string{"clean"})
		}
		return cmdPacman([]string{"-Scc", "--noconfirm"})
	case "pacman-cache-keep":
		if d.NativePM != "arch" {
			return cmdNative([]string{"clean"})
		}
		return cmdPacman([]string{"-Sc", "--noconfirm"})
	case "yay-cache":
		_ = os.RemoveAll(filepath.Join(cacheHome, "yay"))
		_ = os.RemoveAll(filepath.Join(cacheHome, "paru"))
		say("Wyczyszczono pamięć podręczną yay/paru")
		return nil
	case "flatpak-unused":
		if !hasBin("flatpak") {
			return fmt.Errorf("Flatpak nie jest zainstalowany")
		}
		rc := runStream(ensureEnv(os.Environ()), "", "flatpak", "uninstall", "--unused", "--user", "-y")
		if rc != 0 {
			return fmt.Errorf("flatpak zakończył się kodem %d", rc)
		}
		say("Usunięto nieużywane runtime'y Flatpak")
		return nil
	case "trash":
		if hasBin("gio") {
			if rc := runStream(ensureEnv(os.Environ()), "", "gio", "trash", "--empty"); rc == 0 {
				say("Opróżniono kosz")
				return nil
			}
		}
		if err := emptyTrashNative(); err != nil {
			return fmt.Errorf("Nie udało się opróżnić kosza: %w", err)
		}
		say("Opróżniono kosz")
		return nil
	case "downloads-cache":
		clearStoreCacheFiles("downloads")
		say("Usunięto pobrane instalatory z pamięci podręcznej")
		return nil
	case "icon-cache":
		clearStoreCacheFiles("icons")
		say("Wyczyszczono pamięć podręczną ikon")
		return nil
	case "store-cache":
		clearStoreCacheFiles("store")
		say("Wyczyszczono pamięć podręczną KStore")
		return nil
	default:
		return fmt.Errorf("Nieznane zadanie porządków: %s", what)
	}
}
