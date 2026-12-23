# KStore dla Windows (1.0.0)

Natywna edycja **KStore** dla **Windows 10 i Windows 11**, skompilowana jako pojedynczy plik wykonywalny Go (`CGO_ENABLED=0`, zero zależności Python, Node ani Electron). Interfejs otwiera się jako osobne okno aplikacji (Microsoft Edge / Chrome `--app=` lub domyślna przeglądarka).

## Instalacja jednym poleceniem (PowerShell)

```powershell
irm https://raw.githubusercontent.com/RedPands2221/kstore/main/windows/install.ps1 | iex
```

Skrypt pobiera `kstore-windows-amd64.exe` (lub `arm64`), weryfikuje sumę kontrolną **SHA-256**, instaluje do `%LOCALAPPDATA%\Programs\KStore\kstore.exe` i tworzy skróty w Menu Start oraz na Pulpicie.

## Funkcje

- **Menedżery pakietów Windows**: `winget`, `Scoop`, `Chocolatey` (wyszukiwanie, lista zainstalowanych, sprawdzanie aktualizacji, instalacja, usuwanie, aktualizacja zbiorcza).
- **GitHub Releases**: wyszukiwanie projektów i automatyczny dobór plików Windows (`.msix`, `.msi`, `.exe`, `.zip`) z równoległym pobieraniem.
- **Katalog i 8 zestawów startowych**: *Niezbędnik Windows*, *Gracze i Launchery*, *Launchery Minecraft* (wyłącznie oficjalne / EULA-compliant), *Mody i Emulatory* (BeamMP, r2modman, Vortex, RetroArch, PCSX2, Dolphin, PPSSPP), *Programista*, *Twórca i Multimedia*, *Internet i Komunikacja*, *Narzędzia systemowe*.
- **Pliki lokalne**: skanowanie folderu *Pobrane* i *Pulpit* (`.exe`, `.msi`, `.msix`, `.appx`, `.zip`) oraz natywne okno wyboru pliku Windows.
- **Porządki**: pobrane instalatory KStore, `%TEMP%`, pamięć podręczna `winget` / `Scoop` / `Chocolatey` oraz Kosz Windows (z potwierdzeniem).
- **Kopia zapasowa**: eksport i import listy pakietów oraz ustawień do pliku JSON.
- **Autostart i powiadomienia**: opcjonalny wpis w `HKCU\...\Run`, powiadomienia toast Windows oraz motyw jasny / ciemny / automatyczny z 7 presetami kolorów.
- **Auto-aktualizacja**: sprawdza wydania `windows-v*` w GitHub Releases z weryfikacją SHA-256 i bezpieczną podmianą `.exe`.

## Budowanie ze źródeł

Na Linuksie (cross-kompilacja):

```sh
./windows/build.sh
```

Na Windows (PowerShell + Go):

```powershell
cd windows
go test ./...
$env:CGO_ENABLED=0
go build -trimpath -ldflags="-s -w -H=windowsgui" -o kstore.exe .
```
