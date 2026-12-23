//go:build !windows

package main

import (
	"fmt"
	"os"
	"os/exec"
	"path/filepath"
	"strings"
)

func hideCmdWindow(_ *exec.Cmd) {}

func appDataDir() string {
	if v := os.Getenv("XDG_CACHE_HOME"); v != "" {
		return filepath.Join(v, "kstore-windows")
	}
	h, _ := os.UserHomeDir()
	return filepath.Join(h, ".cache", "kstore-windows")
}

func configDataDir() string {
	if v := os.Getenv("XDG_CONFIG_HOME"); v != "" {
		return filepath.Join(v, "kstore-windows")
	}
	h, _ := os.UserHomeDir()
	return filepath.Join(h, ".config", "kstore-windows")
}

func userDownloadsDirs() []string {
	h, _ := os.UserHomeDir()
	if h == "" {
		return nil
	}
	return []string{
		filepath.Join(h, "Downloads"),
		filepath.Join(h, "Pobrane"),
	}
}

func tempDirs() []string {
	return nil
}

func openAppWindow(url string) error {
	for _, bin := range []string{"xdg-open", "google-chrome", "chromium"} {
		if _, err := exec.LookPath(bin); err == nil {
			cmd := exec.Command(bin, url)
			if err := cmd.Start(); err == nil {
				_ = cmd.Process.Release()
				return nil
			}
		}
	}
	return fmt.Errorf("nie znaleziono przeglądarki (otwórz ręcznie: %s)", url)
}

func openExternalURL(url string) error {
	if !strings.HasPrefix(url, "https://") && !strings.HasPrefix(url, "http://") {
		return fmt.Errorf("niedozwolony protokół URL")
	}
	return openAppWindow(url)
}

func openFolder(path string) error {
	return exec.Command("xdg-open", path).Start()
}

func clearRecycleBin() error {
	return fmt.Errorf("czyszczenie Kosza Windows działa wyłącznie na systemie Windows")
}

func recycleBinInfo() (int64, int) {
	return 0, 0
}

func pickLocalFile() (string, error) {
	return "", fmt.Errorf("natywne okno wyboru pliku Windows działa wyłącznie na systemie Windows")
}

func notifyDesktop(_, _ string) {}

func getAutostart() bool { return false }

func setAutostart(_ bool) error {
	return fmt.Errorf("autostart rejestru Windows działa wyłącznie na systemie Windows")
}

func winPlatformInfo() map[string]any {
	return map[string]any{
		"name":    "Tryb podglądu (poza Windows)",
		"version": "",
		"build":   "",
	}
}

func launchLocalInstaller(_ string, _ string) error {
	return fmt.Errorf("uruchamianie instalatorów .exe/.msi/.msix działa wyłącznie na systemie Windows")
}

func elevateSelfRestart(_ string) error {
	return fmt.Errorf("restart aplikacji działa automatycznie po uruchomieniu na Windows")
}

func isAdmin() bool { return false }

func osSupportsNativeInstall() bool { return false }

func wingetCacheDirs() []string { return nil }
func scoopCacheDir() string    { return "" }
func chocoCacheDir() string    { return "" }
