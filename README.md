# KStore (AppStore dla Quickshell) — wersja dla Arch / CachyOS

Sklep z aplikacjami dla Arch Linux / CachyOS + Quickshell: repozytoria Arch, AUR (`yay` lub `paru`),
Flathub, AppImageHub, GitHub, pliki `.deb`/`.rpm`/`.pkg.tar.*`/`.flatpak`, archiwa oraz programy
Windows `.exe`/`.msi` przez Wine. Kolory z tapety (Material You), równoległe pobieranie przez backend Go.

Nazwa pakietu: **`kstore`** (z aliasem `/usr/bin/appstore` oraz zgodnością danych w `~/.config/appstore`
i `~/.cache/appstore`).

## Szybka instalacja przez `curl` (bez konta AUR)

Gotowy pakiet z najnowszego wydania GitHub (z weryfikacją `sha256sum`):

```sh
curl -fsSL https://raw.githubusercontent.com/RedPands2221/kstore/main/install.sh | sh
```

Budowanie lokalnie ze źródeł (`git` + `makepkg`):

```sh
curl -fsSL https://raw.githubusercontent.com/RedPands2221/kstore/main/install.sh | sh -s -- --source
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

*(Uwaga bezpieczeństwa: repozytorium GitHub Releases jest bez podpisu GPG — jeśli chcesz, później możesz dodać podpisywanie kluczem.)*

## Instalacja ręczna przez `git`

```sh
git clone https://github.com/RedPands2221/kstore.git
cd kstore/packaging
makepkg -si
```

## Instalacja z AUR (opcjonalnie, gdy rejestracja w AUR będzie otwarta)

```sh
yay -S kstore
# wersja rozwojowa z gałęzi main:
yay -S kstore-git
```

## Publikacja wydań

```sh
# Wydanie GitHub + gotowy pakiet + baza pacmana [kstore] (działa bez AUR):
./packaging/publish.sh --pacman-repo

# Dodatkowo do AUR (gdy konto/klucz SSH w AUR są aktywne):
./packaging/publish.sh --pacman-repo --aur
```

## Wymagania

Obowiązkowe: `quickshell`, `qt6-declarative`, `python`, `libarchive` (bsdtar), `polkit` (`pkexec`),
`libnotify`, `fakeroot`, `glib2`, `desktop-file-utils`, `pacman`. Do budowania: `go`.

Opcjonalne: `flatpak`, `yay` **albo** `paru`, `wine`, `zenity`/`kdialog`, `matugen`, `libjxl`,
`fuse2`, `hyprland`, `ttf-material-symbols-variable-git`.

## Uruchamianie

```sh
kstore
# albo:
appstore
```

## Pliki danych użytkownika

- ustawienia: `~/.config/appstore/settings.json`
- pamięć podręczna i kolejka zadań: `~/.cache/appstore/`
- AppImage i programy przenośne: `~/Applications/`, prefiksy Wine: `~/.local/share/appstore/wine/`

## Zmiany w 5.2.0

- Przygotowano pełne pakowanie `kstore` (`PKGBUILD`, `kstore.desktop`, `kstore.svg`, `aur/`, `aur-git/`, `publish.sh`),
  kompilujące `appstore-backend` (Go) i instalujące `iconfile.py`/`iconfile.sh`.
- Naprawiono obsługę `paru` (flagi `--skipreview` zamiast niekompatybilnych flag `yay`).
- Naprawiono uruchamianie programów CLI (wykrywanie `$TERMINAL` oraz fallback zamiast samego `kitty`).
- Dodano przycisk ponawiania nieudanych/anulowanych zadań w panelu pobierania.
- Backend Go: limity czasu HTTP, natychmiastowe kończenie przy 4xx (bez zbędnych ponowień), fallback na 405/416 przy `Range`,
  czyszczenie `.part`, synchronizacja paska postępu, sprawdzanie `bootId` przy osieroconych zadaniach, pełne usuwanie OSC/ANSI,
  poprawiona walidacja argumentów w `root-helper`, testy jednostkowe (`go test`).
- Poprawiono obsługę `XDG_CACHE_HOME`, inicjalizację `tasks.json` przy pierwszym starcie, `flatpak update --noninteractive`
  z właściwym zakresem (`--user`/`--system`), dzielenie zapytań AUR RPC po 100 pakietów oraz obsługę `hyprctl` poza Hyprlandem.
