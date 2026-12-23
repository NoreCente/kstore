//go:build windows

package main

import (
	"fmt"
	"os"
	"os/exec"
	"path/filepath"
	"strings"
	"syscall"
)

func hideCmdWindow(cmd *exec.Cmd) {
	if cmd.SysProcAttr == nil {
		cmd.SysProcAttr = &syscall.SysProcAttr{}
	}
	cmd.SysProcAttr.HideWindow = true
	cmd.SysProcAttr.CreationFlags = 0x08000000 // CREATE_NO_WINDOW
}

func appDataDir() string {
	if v := os.Getenv("LOCALAPPDATA"); v != "" {
		return filepath.Join(v, "KStore")
	}
	h, _ := os.UserHomeDir()
	return filepath.Join(h, "AppData", "Local", "KStore")
}

func configDataDir() string {
	if v := os.Getenv("APPDATA"); v != "" {
		return filepath.Join(v, "KStore")
	}
	return appDataDir()
}

func userDownloadsDirs() []string {
	h, _ := os.UserHomeDir()
	if h == "" {
		return nil
	}
	return []string{
		filepath.Join(h, "Downloads"),
		filepath.Join(h, "Pobrane"),
		filepath.Join(h, "Desktop"),
	}
}

func tempDirs() []string {
	var dirs []string
	if t := os.Getenv("TEMP"); t != "" {
		dirs = append(dirs, t)
	}
	if t := os.Getenv("TMP"); t != "" && !strings.EqualFold(t, os.Getenv("TEMP")) {
		dirs = append(dirs, t)
	}
	return dirs
}

func findBrowserAppBinary() string {
	pf := os.Getenv("ProgramFiles")
	pfx86 := os.Getenv("ProgramFiles(x86)")
	local := os.Getenv("LOCALAPPDATA")
	candidates := []string{
		filepath.Join(pfx86, "Microsoft", "Edge", "Application", "msedge.exe"),
		filepath.Join(pf, "Microsoft", "Edge", "Application", "msedge.exe"),
		filepath.Join(pf, "Google", "Chrome", "Application", "chrome.exe"),
		filepath.Join(pfx86, "Google", "Chrome", "Application", "chrome.exe"),
		filepath.Join(local, "Google", "Chrome", "Application", "chrome.exe"),
		filepath.Join(pf, "BraveSoftware", "Brave-Browser", "Application", "brave.exe"),
	}
	for _, p := range candidates {
		if p != "" && fileExists(p) {
			return p
		}
	}
	return ""
}

func openAppWindow(url string) error {
	if browser := findBrowserAppBinary(); browser != "" {
		profileDir := filepath.Join(appDataDir(), "window-profile")
		_ = os.MkdirAll(profileDir, 0o755)
		cmd := exec.Command(browser,
			"--app="+url,
			"--user-data-dir="+profileDir,
			"--window-size=1280,820",
			"--no-first-run",
			"--disable-features=TranslateUI",
		)
		hideCmdWindow(cmd)
		if err := cmd.Start(); err == nil {
			_ = cmd.Process.Release()
			return nil
		}
	}
	cmd := exec.Command("rundll32", "url.dll,FileProtocolHandler", url)
	hideCmdWindow(cmd)
	return cmd.Start()
}

func openExternalURL(url string) error {
	if !strings.HasPrefix(url, "https://") && !strings.HasPrefix(url, "http://") {
		return fmt.Errorf("niedozwolony protokół URL")
	}
	cmd := exec.Command("rundll32", "url.dll,FileProtocolHandler", url)
	hideCmdWindow(cmd)
	return cmd.Start()
}

func openFolder(path string) error {
	cmd := exec.Command("explorer.exe", filepath.Clean(path))
	hideCmdWindow(cmd)
	return cmd.Start()
}

func clearRecycleBin() error {
	cmd := exec.Command("powershell", "-NoProfile", "-NonInteractive", "-Command", "Clear-RecycleBin -Force -ErrorAction SilentlyContinue")
	hideCmdWindow(cmd)
	return cmd.Run()
}

func recycleBinInfo() (int64, int) {
	ps := `$s = (New-Object -ComObject Shell.Application).NameSpace(0xA); if ($null -eq $s) { "0|0"; exit }; $items = $s.Items(); $c = $items.Count; $b = 0; foreach ($i in $items) { try { $b += [int64]$i.Size } catch {} }; "$b|$c"`
	cmd := exec.Command("powershell", "-NoProfile", "-NonInteractive", "-Command", ps)
	hideCmdWindow(cmd)
	out, err := cmd.Output()
	if err != nil {
		return 0, 0
	}
	parts := strings.Split(strings.TrimSpace(string(out)), "|")
	if len(parts) != 2 {
		return 0, 0
	}
	var sz int64
	var cnt int
	fmt.Sscan(parts[0], &sz)
	fmt.Sscan(parts[1], &cnt)
	return sz, cnt
}

func pickLocalFile() (string, error) {
	ps := `Add-Type -AssemblyName System.Windows.Forms; $d = New-Object System.Windows.Forms.OpenFileDialog; $d.Title = 'KStore - wybierz instalator'; $d.Filter = 'Instalatory Windows (*.exe;*.msi;*.msix;*.appx;*.msixbundle;*.zip)|*.exe;*.msi;*.msix;*.appx;*.msixbundle;*.zip|Wszystkie pliki (*.*)|*.*'; if ($d.ShowDialog() -eq [System.Windows.Forms.DialogResult]::OK) { Write-Output $d.FileName }`
	cmd := exec.Command("powershell", "-NoProfile", "-Command", ps)
	hideCmdWindow(cmd)
	out, err := cmd.Output()
	if err != nil {
		return "", err
	}
	return strings.TrimSpace(string(out)), nil
}

func notifyDesktop(title, body string) {
	ps := `[void][Windows.UI.Notifications.ToastNotificationManager, Windows.UI.Notifications, ContentType = WindowsRuntime]; $t = [Windows.UI.Notifications.ToastNotificationManager]::GetTemplateContent([Windows.UI.Notifications.ToastTemplateType]::ToastText02); $nodes = $t.GetElementsByTagName('text'); $nodes.Item(0).AppendChild($t.CreateTextNode($env:KSTORE_T)) | Out-Null; $nodes.Item(1).AppendChild($t.CreateTextNode($env:KSTORE_B)) | Out-Null; $toast = [Windows.UI.Notifications.ToastNotification]::new($t); [Windows.UI.Notifications.ToastNotificationManager]::CreateToastNotifier('KStore').Show($toast)`
	cmd := exec.Command("powershell", "-NoProfile", "-NonInteractive", "-Command", ps)
	cmd.Env = append(os.Environ(), "KSTORE_T="+title, "KSTORE_B="+body)
	hideCmdWindow(cmd)
	_ = cmd.Run()
}

const autostartRegKey = `HKCU\Software\Microsoft\Windows\CurrentVersion\Run`

func getAutostart() bool {
	cmd := exec.Command("reg", "query", autostartRegKey, "/v", "KStore")
	hideCmdWindow(cmd)
	return cmd.Run() == nil
}

func setAutostart(enabled bool) error {
	if !enabled {
		cmd := exec.Command("reg", "delete", autostartRegKey, "/v", "KStore", "/f")
		hideCmdWindow(cmd)
		_ = cmd.Run()
		return nil
	}
	exe, err := os.Executable()
	if err != nil {
		return err
	}
	val := fmt.Sprintf(`"%s" --background`, exe)
	cmd := exec.Command("reg", "add", autostartRegKey, "/v", "KStore", "/t", "REG_SZ", "/d", val, "/f")
	hideCmdWindow(cmd)
	return cmd.Run()
}

func winPlatformInfo() map[string]any {
	ps := `$os = Get-CimInstance Win32_OperatingSystem -ErrorAction SilentlyContinue; if ($os) { "$($os.Caption)|$($os.Version)|$($os.BuildNumber)" } else { "Windows||" }`
	cmd := exec.Command("powershell", "-NoProfile", "-NonInteractive", "-Command", ps)
	hideCmdWindow(cmd)
	out, err := cmd.Output()
	if err != nil {
		return map[string]any{"name": "Windows", "version": "", "build": ""}
	}
	parts := strings.Split(strings.TrimSpace(string(out)), "|")
	res := map[string]any{"name": "Windows", "version": "", "build": ""}
	if len(parts) > 0 && parts[0] != "" {
		res["name"] = strings.TrimSpace(parts[0])
	}
	if len(parts) > 1 {
		res["version"] = strings.TrimSpace(parts[1])
	}
	if len(parts) > 2 {
		res["build"] = strings.TrimSpace(parts[2])
	}
	return res
}

func launchLocalInstaller(path string, kind string) error {
	switch kind {
	case "msi":
		cmd := exec.Command("msiexec", "/i", path)
		return cmd.Start()
	case "msix", "appx":
		ps := `Add-AppxPackage -Path $env:KSTORE_PKG`
		cmd := exec.Command("powershell", "-NoProfile", "-NonInteractive", "-Command", ps)
		cmd.Env = append(os.Environ(), "KSTORE_PKG="+path)
		hideCmdWindow(cmd)
		return cmd.Run()
	default:
		cmd := exec.Command("explorer.exe", path)
		hideCmdWindow(cmd)
		return cmd.Start()
	}
}

func elevateSelfRestart(exe string) error {
	cmd := exec.Command(exe)
	hideCmdWindow(cmd)
	if err := cmd.Start(); err != nil {
		return err
	}
	_ = cmd.Process.Release()
	return nil
}

func isAdmin() bool {
	cmd := exec.Command("net", "session")
	hideCmdWindow(cmd)
	return cmd.Run() == nil
}

func osSupportsNativeInstall() bool {
	return true
}

func wingetCacheDirs() []string {
	local := os.Getenv("LOCALAPPDATA")
	if local == "" {
		return nil
	}
	return []string{
		filepath.Join(local, "Packages", "Microsoft.DesktopAppInstaller_8wekyb3d8bbwe", "LocalState", "cache"),
		filepath.Join(os.Getenv("TEMP"), "WinGet"),
	}
}

func scoopCacheDir() string {
	if v := os.Getenv("SCOOP_CACHE"); v != "" {
		return v
	}
	h, _ := os.UserHomeDir()
	return filepath.Join(h, "scoop", "cache")
}

func chocoCacheDir() string {
	if t := os.Getenv("TEMP"); t != "" {
		return filepath.Join(t, "chocolatey")
	}
	return ""
}
