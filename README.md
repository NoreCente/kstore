# KStore (dla Quickshell) — wielodystrybucyjny sklep z aplikacjami

Sklep z aplikacjami dla Linuksa + Quickshell (100% statyczny backend w Go, zero zależności Python):
**Arch / CachyOS (+ AUR: `yay`/`paru`)**, **Ubuntu / Debian / Mint / Pop!_OS (`apt`/`dpkg`)**,
**Fedora / Nobara / Bazzite / RHEL (`dnf`/`dnf5`/`rpm`)**, **openSUSE (`zypper`)**, **NixOS / Nix (`nixpkgs` + `flake.nix`)**,
**Gentoo (`portage` + ebuild)**, **Void (`xbps`)**, **Alpine (`apk`)**, **Solus (`eopkg`)**,
plus **Flathub**, **AppImageHub**, **GitHub Releases**, pliki `.deb`/`.rpm`/`.pkg.tar.*`/`.flatpak`,
archiwa oraz programy Windows `.exe`/`.msi` przez Wine.

Nazwa pakietu i polecenia: **`kstore`** (dane w `~/.config/kstore`, `~/.cache/kstore`, `~/Applications/.kstore.json`,
`~/.local/share/kstore/wine` — automatyczna jednorazowa migracja ze starszych wersji).

## Szybka instalacja przez `curl` (dowolna dystrybucja)

Automatycznie wykrywa system i instaluje pakiet Arch (`.pkg.tar.zst`) lub uniwersalne archiwum z weryfikacją `sha256sum`:

```sh
curl -fsSL https://raw.githubusercontent.com/RedPands2221/kstore/main/install.sh | sh
```

Opcje:
- `--user` — instalacja do `~/.local/share/kstore` bez uprawnień roota (poza Arch)
- `--source` — kompilacja backendu Go ze źródeł (`git` + `go` lub `makepkg -si`)
- `--repo` — dodaje repozytorium `[kstore]` na Arch/CachyOS (`yay kstore`, `sudo pacman -Syu`)

### NixOS / Nix (Flakes)

```sh
nix run github:RedPands2221/kstore
# lub na stałe:
nix profile install github:RedPands2221/kstore
```

### Gentoo (Portage)

Skopiuj `packaging/gentoo/kstore-7.4.0.ebuild` do lokalnego repozytorium/overlay i uruchom `emerge kstore`.

### Ubuntu / Debian / Linux Mint / Pop!_OS

```sh
git clone https://github.com/RedPands2221/kstore.git
cd kstore
./packaging/debian/build-deb.sh
sudo apt install ./packaging/debian/kstore_7.4.0_*.deb
```

### Fedora / openSUSE / RHEL

Gotowy plik spec RPM: `packaging/fedora/kstore.spec` (oraz uniwersalny `install.sh`).

### Windows 10 / 11

Osobna edycja **KStore dla Windows** (pojedynczy plik `.exe` w Go z obsługą `winget`, `Scoop`, `Chocolatey`, GitHub Releases i zestawów startowych) znajduje się w katalogu [windows/](windows/README.md):

```powershell
irm https://raw.githubusercontent.com/RedPands2221/kstore/main/windows/install.ps1 | iex
```

## Instalacja i aktualizacje przez `yay kstore` / `pacman` (bez konta AUR)

Dodaje własne repozytorium `[kstore]` hostowane na GitHub Releases i instaluje pakiet (po tym działają
`yay kstore`, `yay -S kstore` oraz aktualizacje przez `yay -Syu` / `sudo pacman -Syu`):

```sh
curl -fsSL https://raw.githubusercontent.com/RedPands2221/kstore/main/install.sh | sh -s -- --repo
```

Ręcznie w `/etc/pacman.conf`:

```ini
[kstore]
SigLevel = Optional TrustAll
Server = https://github.com/RedPands2221/kstore/releases/download/repo
```

## Instalacja ręczna przez `git`

```sh
git clone https://github.com/RedPands2221/kstore.git
cd kstore/packaging
makepkg -si
```

## Uruchamianie

```sh
kstore
```

## Nowości w 7.4.0

- **Wsparcie dla wielu dystrybucji Linuksa (`backend/distro.go`)**: automatyczne wykrywanie systemu z `/etc/os-release` i dostępnego menedżera pakietów — **Arch/CachyOS (+ AUR)**, **Ubuntu/Debian/Mint/Pop!_OS (`apt`/`dpkg`)**, **Fedora/Nobara/Bazzite/RHEL (`dnf`/`dnf5`/`rpm`)**, **openSUSE (`zypper`)**, **NixOS/Nix (`nix` / `nix-env`)**, **Gentoo (`portage` / `eix` / `emerge`)**, **Void (`xbps`)**, **Alpine (`apk`)**, **Solus (`eopkg`)** oraz tryb uniwersalny (Flathub + AppImageHub + GitHub + Wine).
- **Adaptacyjny interfejs QML**: nazwy źródeł, filtry, pasek boczny, półki na stronie głównej, polecenia instalacji, widok Porządki, kopia zapasowa i diagnostyka dynamicznie dopasowują się do wykrytej dystrybucji i ukrywają AUR poza Arch Linux.
- **Natywna instalacja `.deb` (APT) i `.rpm` (DNF/Zypper)** w `installFile` bez konwersji oraz bezpieczne uruchamianie aplikacji z innych dystrybucji (`dpkg -L`, `rpm -ql`, profile Nix).
- **Nowe pliki pakietowania**: `flake.nix` (NixOS/Nix), `packaging/gentoo/kstore-7.4.0.ebuild`, `packaging/fedora/kstore.spec`, `packaging/debian/build-deb.sh` oraz uniwersalne archiwum `kstore-<ver>-linux-<arch>.tar.gz` w wydaniach GitHub i wielodystrybucyjny `install.sh` (z trybem `--user`).

## Nowości w 7.3.2

- **Poprawiona pływająca ikona w tle (`BackgroundOrb.qml`)**: stały kwadratowy rozmiar `PanelWindow` z pełnym marginesem na orbitę i falę pulsu (zero zniekształcenia owalu i zero przycinania łuku), tooltip i szybkie menu przeniesione do osobnych `PopupWindow`, reset kąta obrotu ikony (`rotation = 0`) przy powrocie z `sync` do `storefront`, plus pełny koncentryczny tor w orbicie i podglądzie w Ustawieniach.

## Nowości w 7.3.1

- **Biblioteka (`Zainstalowane`) widzi też aplikacje z metapakietów CachyOS/Arch** (`faugus-launcher`, `heroic-games-launcher`, `lutris`, `mpv` itd. instalowane jako zależności): `kstore-backend installed` wykrywa właścicieli plików `/usr/share/applications/*.desktop` i dołącza je do listy aplikacji (pozostałe zależności są wyszukiwalne podczas filtrowania).
- **Wyszukiwanie w Bibliotece i Aktualizacjach**: `Enter` w polu wyszukiwania uruchamia globalne szukanie w całym sklepie; puste sekcje są ukrywane przy filtrowaniu, a na górze pojawia się przycisk „Szukaj w całym sklepie”.
- **Wizualne poprawki**: płynny radialny gradient tła okna bez ostrych krawędzi kół, stonowana plakietka GitHub w ciemnym motywie oraz wygładzona rotacja ikony odświeżania.

## Nowości w 7.3.0

- **100% backend w Go (zero zależności Python)**: wszystkie komendy (`catalog`, `collections`, `search`, `search-all`, `installed`, `updates`, `details`, `launch`, `cleanup-info`, `cleanup`, `theme`, `icons`, `backup-export`/`import`, `self-check`/`self-update`, `deb-build`, `rpm-build`, `wine`, `portable`, `appimage`, `github`, `cache-stats`, `clear-cache`, `diagnostics`) przeniesiono do statycznego pliku binarnego `kstore-backend`. Usunięto `kstore.py`, `iconfile.py` oraz wymóg pakietu `python`.
- **Działanie w tle z animowaną ikoną (`BackgroundOrb.qml`)**: zamykanie okna chowa KStore do pływającej kapsuły Wayland (`orbit` / `pulse` / `breathe` / `static`) z kółkiem postępu, licznikiem aktualizacji, szybkim menu pod prawym kliknięciem i flagą `kstore --background`.
- **Nowy front i poprawione odświeżanie**: odświeżone `TopBar.qml`, `SideBar.qml`, `HomeView.qml`, `Splash.qml`, `CleanupView.qml` (wykres podziału dysku, bezpieczne `-Sc` + pełne `-Scc`, potwierdzenie usuwania, rozwijane sieroty, dziennik systemd) oraz niezawodny polling `tasks.json`, znaczniki czasu odświeżania, `Ctrl+R` (wymuś wszystko), `Ctrl+H` (ukryj do tła) i okresowe auto-odświeżanie.
- **Rozbudowane Ustawienia (8 zakładek)**: wyszukiwarka zakładek, podgląd na żywo animowanej ikony tła, menedżer pamięci podręcznej (`cache-stats`), skala czcionki, tempo animacji, szerokość paska bocznego, potwierdzenia usuwania, kopia zapasowa z ustawieniami oraz żywa diagnostyka backendu Go.

## Nowości w 7.2.1

- Zaktualizowano przestarzałe opisy „okno polkit” w widokach **Porządki** (`CleanupView.qml`) i **Ustawienia** (`SettingsView.qml`) oraz komentarze/dokumentację w `kstore.py` i `deb-install.sh` na **okno hasła KStore** (`sudo -A` + `askpass.qml`).

## Nowości w 7.2.0

- **Jednolite natywne okno hasła KStore dla wszystkich operacji roota**:
  `backend/worker.go` (`root-helper`), `kstore.py` (`install_file`, `self-update`, `cmd_pacman`) i `deb-install.sh`
  korzystają teraz z `sudo -A` + `askpass.qml` (z fallbackiem na `pkexec`), więc nie pojawia się już systemowe
  okno Polkit („Authentication Required”) ani `zenity`. `sudo` zapamiętuje też sesję, ograniczając liczbę pytań o hasło.
- **Poprawione ikony Material Symbols**: `renderType: Text.QtRendering` w `MIcon.qml` i `askpass.qml`
  eliminuje przycinanie i artefakty ikon (np. ikona błędu w dymkach powiadomień).
- **Przycisk `Log` w dymkach błędów** (`Toasts.qml`): jednym kliknięciem otwiera panel pobierania z logiem zadania.

## Nowości w 7.1.1

- **Nowe natywne okno hasła administratora ([askpass.qml](askpass.qml) + [askpass.sh](askpass.sh))**:
  zastępuje systemowe okno `zenity --password` szklanym dialogiem Quickshell dopasowanym do motywu KStore
  (kolory z tapety lub presetu, tryb jasny/ciemny, ikona kłódki z poświatą, podgląd hasła, animacja potrząsania
  przy pustym polu, obsługa ponawiania po błędnym haśle, `Enter`/`Esc`, bezpieczny plik `0600` w tmpfs `$XDG_RUNTIME_DIR`).
  Zachowano fallback na `zenity`/`kdialog` poza Waylandem lub bez `quickshell`.

## Nowości w 7.1.0

- **BeamMP i menedżery modów** (nowy zestaw `BeamMP, Mody i Narzędzia do gier`): `beammp-launcher`,
  `r2modman-bin`, `nexusmods-app-bin`, `gale-bin`, `limo`, `modorganizer2-installer-bin`,
  `hedgemodmanager-bin`, `steamtinkerlaunch`, `vkbasalt`, `reshade-steam-proton-git`, `protontricks`,
  `protonup-qt`, `protonplus`, `lsfg-vk`.
- **Emulatory i klasyki**: `retroarch`, `dolphin-emu`, `pcsx2`, `rpcs3-bin`, `duckstation-qt-bin`,
  `ppsspp`, `cemu`, `openmw`, `gzdoom`, `devilutionx`.
- **Sprzęt, RGB i streaming**: `lact`, `corectrl`, `coolercontrol`, `openrgb`, `input-remapper`,
  `scx-manager-bin`, `sunshine`, `moonlight-qt`, `obs-vkcapture`.
- **Polecane aplikacje i media**: `heroic-games-launcher`, `faugus-launcher`, `bottles`, `equibop`,
  `vesktop-bin`, `zen-browser-bin`, `ghostty`, `zed`, `rustdesk`, `localsend-bin`, `godot`,
  `blockbench-bin`, `freetube-bin`, `spotube-bin`, `stremio-linux-shell`, `losslesscut-bin`, `upscayl-bin`.
- **Launchery Minecraft**: `prismlauncher`, `modrinth-app`, `minecraft-launcher`, `atlauncher-bin`,
  `multimc-bin`, `gdlauncher-carbon-bin`, `xmclauncher-bin`.
- **Nowe opcje wizualne i UX**: 3 style zakładek (`Pill / Linia / Soft`), gradient ambientowy okna,
  tint źródła na kartach, kropka zainstalowanej aplikacji, podpowiedź `Ctrl+K` w wyszukiwarce,
  rozmiar banera Hero (`Pełny / Kompaktowy`) oraz wyszukiwarka + filtry kategorii w widoku **Zestawy startowe** (11 kolekcji).

## Nowości w 7.0.0

- **Automatyczne aktualizacje samego KStore (`self-check` / `self-update`)**:
  - sprawdzanie najnowszej wersji na GitHub Releases przy starcie i cyklicznie (`1 h / 6 h / 12 h / 24 h`),
  - weryfikacja **SHA-256** przed instalacją przez `pkexec pacman -U`,
  - opcja pełnego auto-update, pigułka nowej wersji w górnym pasku, baner na stronie głównej i przycisk **Restart**.
- **Przebudowany wygląd (Glass / Tonal / Solid)**:
  - nowy ekran powitalny **KStore 7.0**, ambientowa aura, pigułki źródeł i odznaka wersji;
  - przeprojektowany `HomeView` (baner „Co nowego”, 4 kafelki statystyk, gradientowy baner zestawów);
  - dolny **pasek stanu** (`Arch`, `AUR`/`yay`/`paru`, `Flatpak`, `Wine`, bieżące pobieranie, status wersji KStore);
  - szklane obramowania, subtelna poświata akcentu na kartach, aktywny znacznik w pasku bocznym, szybkie serduszko ulubionych i głosy AUR na kartach;
  - **7 gotowych presetów kolorystycznych** (*Fiolet, Ocean, Szmaragd, Bursztyn, Różany, Nord, Grafit*) obok tapety i własnego HEX.
- **Pełne opcje w Ustawieniach**: wybór stylu powierzchni, szklane obramowania, poświata, strona startowa, autoodtwarzanie karuzeli (`Wył. / 4 / 6 / 10 s`), pasek stanu, szybkie akcje i głosy na kartach, przycisk **Przywróć domyślne** i **Restart**.
- **Pakiety Antigravity (6.0.1+)**: `antigravity`, `antigravity-cli`, `antigravity-ide` w katalogu oraz zestawach *Programista* i *AI i Nauka*.

## Nowości w 6.0.0

- **Pełny rebranding na `KStore`**: `kstore.sh`, `kstore.py`, `kstore-backend`, `target: "kstore"`,
  tytuł okna `KStore`, powiadomienia `KStore`, ścieżki `~/.config/kstore`, `~/.cache/kstore`,
  `~/Applications/.kstore.json`, `~/.local/share/kstore/wine` z automatyczną migracją starych danych.
- **Krytyczna poprawka backendu Go (`spawnWorker`)**: przekazywanie pełnego środowiska (`PATH`, `HOME`,
  `DISPLAY`, `WAYLAND_DISPLAY`, `DBUS_SESSION_BUS_ADDRESS`) do procesu `worker` — naprawia błąd
  `BŁĄD: Flatpak nie jest zainstalowany` oraz wykonywanie zadań `yay`/`paru`/`notify-send`/`zenity`.
- **Więcej pakietów i lepszy katalog**:
  - AUR rozszerzone z 2 000 do **5 000** najpopularniejszych pakietów z **automatyczną kategoryzacją**;
  - GitHub rozszerzony o tematy `appimage`, `linux-app`, `hyprland`, `wayland` (do 500 projektów);
  - `ARCH_PICKS` rozszerzone z 24 do **~85** popularnych pakietów Arch/CachyOS;
  - rozszerzona mapa zależności `.deb` (`DEB_MAP`, w tym biblioteki `t64` z Ubuntu 24.04/26.04).
- **Zestawy startowe (`CollectionsView`)**: 6 gotowych pakietów (*Pakiet Gracza*, *Programista*,
  *Twórca i Multimedia*, *Codzienny start*, *Hyprland i Wayland*, *AI i Nauka*) z paskiem postępu
  i instalacją brakujących jednym kliknięciem.
- **Ulubione**: serduszko w szczegółach i menu karty, półka na stronie głównej i osobny widok w pasku bocznym.
- **Kopia zapasowa listy aplikacji** (Ustawienia): eksport i import JSON (Arch, AUR, Flatpak, AppImage) z instalacją brakujących.
- **Filtry i sortowanie**: chip **Zweryfikowane**, sortowanie po **głosach AUR**, liczba głosów w szczegółach.
- **Menu i pobieranie**: kopiowanie komendy instalacji (`sudo pacman -S` / `yay -S` / `flatpak install`),
  przycisk **Anuluj kolejkę**, rozwijany podgląd logu w panelu pobierania.
- **Nowe skróty klawiszowe**: `Ctrl+K`, `Ctrl+1…7`, `Ctrl+R`, `Ctrl+,`.
