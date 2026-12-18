# KStore (AppStore dla Quickshell) — wersja dla Arch / CachyOS

Sklep z aplikacjami dla Arch Linux / CachyOS + Quickshell: repozytoria Arch, AUR (`yay` lub `paru`),
Flathub, AppImageHub, GitHub, pliki `.deb`/`.rpm`/`.pkg.tar.*`/`.flatpak`, archiwa oraz programy
Windows `.exe`/`.msi` przez Wine. Kolory z tapety (Material You), równoległe pobieranie przez backend Go.

Nazwa pakietu: **`kstore`** (z aliasem `/usr/bin/appstore` oraz zgodnością danych w `~/.config/appstore`
i `~/.cache/appstore`).

## Instalacja z AUR (`yay`)

Po opublikowaniu pakietu w AUR:

```sh
yay -S kstore
# albo wyszukaj i wybierz:
yay kstore
# wersja rozwojowa z gałęzi main:
yay -S kstore-git
```

## Budowanie i instalacja lokalna (`.pkg.tar.zst`)

```sh
cd packaging
makepkg -si
```

## Publikacja na GitHub + AUR (aby działało `yay kstore`)

Wymagania: konto GitHub + `github-cli` (`gh auth login`), konto na https://aur.archlinux.org z dodanym
kluczem SSH (`~/.ssh/id_ed25519.pub`).

```sh
# 1. Zatwierdź zmiany w git (w katalogu głównym projektu)
git add . && git commit -m "KStore 5.2.0"

# 2. Opublikuj repozytorium i tag na GitHub + wypchnij pakiet kstore do AUR
KSTORE_REPO=TWOJ_LOGIN/kstore ./packaging/publish.sh --aur
```

Opcjonalnie `--aur-git` wypycha też `kstore-git`, a `--pacman-repo` tworzy rolujące wydanie `repo`
z bazą pacmana `[kstore]` na GitHub Releases.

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
