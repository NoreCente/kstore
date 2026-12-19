#!/bin/sh
# Wielodystrybucyjny instalator KStore (Arch, Ubuntu/Debian, Fedora, openSUSE, NixOS, Gentoo, Void, Alpine, Solus i inne).
# Użycie:
#   curl -fsSL https://raw.githubusercontent.com/RedPands2221/kstore/main/install.sh | sh
#   curl -fsSL https://raw.githubusercontent.com/RedPands2221/kstore/main/install.sh | sh -s -- --user
#   curl -fsSL https://raw.githubusercontent.com/RedPands2221/kstore/main/install.sh | sh -s -- --source
#   curl -fsSL https://raw.githubusercontent.com/RedPands2221/kstore/main/install.sh | sh -s -- --repo     # Arch/CachyOS
set -eu

main() {
    REPO="${KSTORE_REPO:-RedPands2221/kstore}"
    MODE="prebuilt"
    USER_ONLY=0
    for arg in "$@"; do
        case "$arg" in
            --source) MODE="source" ;;
            --repo) MODE="repo" ;;
            --prebuilt) MODE="prebuilt" ;;
            --user) USER_ONLY=1 ;;
            -h|--help)
                sed -n '2,7p' "$0" 2>/dev/null || printf 'Opcje: --prebuilt (domyślnie), --source, --user, --repo (Arch)\n'
                return 0
                ;;
            *)
                printf 'Nieznana opcja: %s\n' "$arg" >&2
                return 2
                ;;
        esac
    done

    command -v curl >/dev/null 2>&1 || { printf 'BŁĄD: brak curl.\n' >&2; return 1; }

    # Wykrycie dystrybucji i menedżera pakietów
    OS_ID=""
    OS_LIKE=""
    if [ -r /etc/os-release ]; then
        # shellcheck disable=SC1091
        . /etc/os-release
        OS_ID="${ID:-}"
        OS_LIKE="${ID_LIKE:-}"
    fi
    HAY="$OS_ID $OS_LIKE"
    PM="none"
    if command -v pacman >/dev/null 2>&1 && printf '%s' "$HAY" | grep -qiE 'arch|cachyos|manjaro|endeavour|garuda|artix|steamos'; then
        PM="arch"
    elif command -v apt-get >/dev/null 2>&1; then
        PM="apt"
    elif command -v dnf5 >/dev/null 2>&1 || command -v dnf >/dev/null 2>&1; then
        PM="dnf"
    elif command -v zypper >/dev/null 2>&1; then
        PM="zypper"
    elif command -v emerge >/dev/null 2>&1; then
        PM="portage"
    elif command -v xbps-install >/dev/null 2>&1; then
        PM="xbps"
    elif command -v apk >/dev/null 2>&1; then
        PM="apk"
    elif command -v eopkg >/dev/null 2>&1; then
        PM="eopkg"
    elif command -v nix >/dev/null 2>&1 || command -v nix-env >/dev/null 2>&1; then
        PM="nix"
    elif command -v pacman >/dev/null 2>&1; then
        PM="arch"
    fi

    cleanup_stale_local_links() {
        bin_link="$HOME/.local/bin/appstore"
        desk="$HOME/.local/share/applications/appstore.desktop"
        if [ -f "$bin_link" ] && grep -q '/.config/hypr/custom/appstore/appstore.sh' "$bin_link" 2>/dev/null && [ ! -e "$HOME/.config/hypr/custom/appstore/appstore.sh" ]; then
            rm -f "$bin_link"
            printf 'Usunięto nieaktualny skrót: %s\n' "$bin_link"
        fi
        if [ -f "$desk" ] && grep -q '/.config/hypr/custom/appstore/appstore.sh' "$desk" 2>/dev/null && [ ! -e "$HOME/.config/hypr/custom/appstore/appstore.sh" ]; then
            rm -f "$desk"
            printf 'Usunięto nieaktualny plik .desktop: %s\n' "$desk"
        fi
    }

    run_tty() {
        if [ -r /dev/tty ]; then
            "$@" </dev/tty
        else
            "$@"
        fi
    }

    print_hints() {
        if ! command -v qs >/dev/null 2>&1 && ! command -v quickshell >/dev/null 2>&1; then
            printf '\nUwaga: nie znaleziono Quickshell (qs/quickshell) – zainstaluj go przed uruchomieniem:\n'
            case "$PM" in
                arch) printf '  sudo pacman -S quickshell qt6-declarative libarchive libnotify\n' ;;
                apt) printf '  Zainstaluj quickshell (repo/PPA lub ze źródeł) oraz: sudo apt install libarchive-tools libnotify-bin libglib2.0-bin desktop-file-utils flatpak\n' ;;
                dnf) printf '  sudo dnf install quickshell libarchive libnotify glib2 desktop-file-utils flatpak\n' ;;
                zypper) printf '  sudo zypper install quickshell bsdtar libnotify-tools glib2-tools desktop-file-utils flatpak\n' ;;
                nix) printf '  Użyj flake: nix run github:%s   lub dodaj quickshell do konfiguracji NixOS\n' "$REPO" ;;
                portage) printf '  sudo emerge gui-apps/quickshell app-arch/libarchive x11-libs/libnotify dev-util/desktop-file-utils\n' ;;
                xbps) printf '  sudo xbps-install -S quickshell bsdtar libnotify desktop-file-utils flatpak\n' ;;
                apk) printf '  sudo apk add quickshell libarchive libnotify desktop-file-utils flatpak\n' ;;
                eopkg) printf '  sudo eopkg install quickshell libarchive libnotify desktop-file-utils flatpak\n' ;;
                *) printf '  Zainstaluj quickshell, libarchive (bsdtar), libnotify, glib2 i flatpak.\n' ;;
            esac
        fi
        case "$PM" in
            nix) printf 'Wskazówka NixOS / Nix: możesz też uruchomić bezpośrednio: nix run github:%s\n' "$REPO" ;;
            portage) printf 'Wskazówka Gentoo: ebuild znajdziesz w repozytorium: packaging/gentoo/\n' ;;
            apt) printf 'Wskazówka Ubuntu/Debian: możesz też zbudować lokalny .deb: ./packaging/debian/build-deb.sh\n' ;;
            dnf|zypper) printf 'Wskazówka Fedora/openSUSE: spec RPM znajdziesz w: packaging/fedora/kstore.spec\n' ;;
        esac
    }

    TMP=$(mktemp -d)
    trap 'rm -rf "$TMP"' EXIT

    # --- Ścieżka Arch Linux / CachyOS ---
    if [ "$PM" = "arch" ] && [ "$USER_ONLY" -eq 0 ]; then
        if [ "$MODE" = "repo" ]; then
            if grep -q '^\[kstore\]' /etc/pacman.conf 2>/dev/null; then
                printf 'Repozytorium [kstore] jest już skonfigurowane w /etc/pacman.conf.\n'
            else
                printf 'Dodaję repozytorium [kstore] do /etc/pacman.conf (HTTPS, bez podpisu GPG)…\n'
                printf '\n[kstore]\nSigLevel = Optional TrustAll\nServer = https://github.com/%s/releases/download/repo\n' "$REPO" > "$TMP/kstore-repo.conf"
                run_tty sudo sh -c 'cat "$1" >> /etc/pacman.conf' sh "$TMP/kstore-repo.conf"
            fi
            run_tty sudo pacman -Sy --needed kstore
            cleanup_stale_local_links
            printf '\nGotowe! Uruchom: kstore\nOd teraz działają też: yay kstore, yay -S kstore oraz aktualizacje przez yay -Syu / sudo pacman -Syu.\n'
            return 0
        fi

        ARCH=$(uname -m)
        if [ "$MODE" = "prebuilt" ]; then
            printf 'Sprawdzam najnowsze wydanie %s (%s, Arch)…\n' "$REPO" "$ARCH"
            META=$(curl -fsSL "https://api.github.com/repos/$REPO/releases/latest" 2>/dev/null || true)
            if command -v jq >/dev/null 2>&1; then
                PKG_URL=$(printf '%s' "$META" | jq -r --arg arch "$ARCH" '.assets[]? | select(.name | startswith("kstore-") and endswith("-" + $arch + ".pkg.tar.zst")) | .browser_download_url' 2>/dev/null | head -n 1 || true)
            else
                PKG_URL=$(printf '%s' "$META" | grep -oE '"browser_download_url"[[:space:]]*:[[:space:]]*"[^"]*kstore-[^"]*-'"$ARCH"'\.pkg\.tar\.zst"' 2>/dev/null | head -n 1 | sed 's/.*"browser_download_url"[[:space:]]*:[[:space:]]*"//;s/"$//' || true)
            fi
            if [ -n "$PKG_URL" ]; then
                SHA_URL="${PKG_URL}.sha256"
                PKG_NAME=$(basename "$PKG_URL")
                printf 'Pobieram %s…\n' "$PKG_NAME"
                curl -fsSL "$PKG_URL" -o "$TMP/$PKG_NAME"
                if curl -fsSL "$SHA_URL" -o "$TMP/$PKG_NAME.sha256" 2>/dev/null; then
                    ( cd "$TMP" && sha256sum -c "$PKG_NAME.sha256" )
                else
                    printf 'Ostrzeżenie: brak pliku .sha256 w wydaniu – pomijam weryfikację sumy.\n' >&2
                fi
                run_tty sudo pacman -U --needed "$TMP/$PKG_NAME"
                cleanup_stale_local_links
                printf '\nGotowe! Uruchom: kstore\n'
                return 0
            fi
            printf 'Brak gotowego pakietu Arch dla %s – buduję ze źródeł (git + makepkg).\n' "$ARCH"
        fi

        command -v git >/dev/null 2>&1 || { printf 'BŁĄD: brak git. Zainstaluj: sudo pacman -S git\n' >&2; return 1; }
        command -v makepkg >/dev/null 2>&1 || { printf 'BŁĄD: brak makepkg. Zainstaluj: sudo pacman -S base-devel\n' >&2; return 1; }
        git clone --depth 1 "https://github.com/$REPO.git" "$TMP/kstore"
        cd "$TMP/kstore/packaging"
        run_tty makepkg -si
        cleanup_stale_local_links
        printf '\nGotowe! Uruchom: kstore\n'
        return 0
    fi

    # --- Ścieżka uniwersalna (Ubuntu/Debian, Fedora, openSUSE, NixOS, Gentoo, Void, Alpine, Solus, --user) ---
    if [ "$MODE" = "repo" ]; then
        printf 'Opcja --repo dotyczy tylko Arch Linux / CachyOS. Na tym systemie (%s) użyj domyślnej instalacji.\n' "$PM" >&2
        return 1
    fi

    if [ "$PM" = "nix" ] && [ "$USER_ONLY" -eq 0 ]; then
        printf 'Wykryto Nix/NixOS (%s). Zalecany sposób: nix profile install github:%s\n' "${OS_ID:-nix}" "$REPO"
        printf 'Kontynuuję instalację do ~/.local (tryb użytkownika)…\n'
        USER_ONLY=1
    fi

    if [ "$USER_ONLY" -eq 1 ]; then
        PREFIX="$HOME/.local"
        SUDO_CMD=""
    else
        PREFIX="/usr/local"
        if [ "$(id -u)" -eq 0 ]; then
            SUDO_CMD=""
        else
            SUDO_CMD="sudo"
        fi
    fi

    install_prefix_from_stage() {
        src_stage="$1"
        if [ -n "$SUDO_CMD" ]; then
            run_tty $SUDO_CMD mkdir -p "$PREFIX/share/kstore" "$PREFIX/bin" "$PREFIX/share/applications" "$PREFIX/share/icons/hicolor/scalable/apps"
            run_tty $SUDO_CMD cp -a "$src_stage/share/kstore/." "$PREFIX/share/kstore/"
            run_tty $SUDO_CMD ln -sf "$PREFIX/share/kstore/kstore.sh" "$PREFIX/bin/kstore"
            run_tty $SUDO_CMD cp -f "$src_stage/share/applications/kstore.desktop" "$PREFIX/share/applications/kstore.desktop"
            run_tty $SUDO_CMD cp -f "$src_stage/share/icons/hicolor/scalable/apps/kstore.svg" "$PREFIX/share/icons/hicolor/scalable/apps/kstore.svg"
            if command -v update-desktop-database >/dev/null 2>&1; then
                run_tty $SUDO_CMD update-desktop-database "$PREFIX/share/applications" >/dev/null 2>&1 || true
            fi
        else
            mkdir -p "$PREFIX/share/kstore" "$PREFIX/bin" "$PREFIX/share/applications" "$PREFIX/share/icons/hicolor/scalable/apps"
            cp -a "$src_stage/share/kstore/." "$PREFIX/share/kstore/"
            ln -sf "$PREFIX/share/kstore/kstore.sh" "$PREFIX/bin/kstore"
            cp -f "$src_stage/share/applications/kstore.desktop" "$PREFIX/share/applications/kstore.desktop"
            cp -f "$src_stage/share/icons/hicolor/scalable/apps/kstore.svg" "$PREFIX/share/icons/hicolor/scalable/apps/kstore.svg"
            if command -v update-desktop-database >/dev/null 2>&1; then
                update-desktop-database "$PREFIX/share/applications" >/dev/null 2>&1 || true
            fi
        fi
    }

    ARCH=$(uname -m)
    if [ "$MODE" = "prebuilt" ]; then
        printf 'Sprawdzam uniwersalne wydanie KStore (%s, system: %s)…\n' "$ARCH" "$PM"
        META=$(curl -fsSL "https://api.github.com/repos/$REPO/releases/latest" 2>/dev/null || true)
        if command -v jq >/dev/null 2>&1; then
            TAR_URL=$(printf '%s' "$META" | jq -r --arg arch "$ARCH" '.assets[]? | select(.name | startswith("kstore-") and endswith("-linux-" + $arch + ".tar.gz")) | .browser_download_url' 2>/dev/null | head -n 1 || true)
        else
            TAR_URL=$(printf '%s' "$META" | grep -oE '"browser_download_url"[[:space:]]*:[[:space:]]*"[^"]*kstore-[^"]*-linux-'"$ARCH"'\.tar\.gz"' 2>/dev/null | head -n 1 | sed 's/.*"browser_download_url"[[:space:]]*:[[:space:]]*"//;s/"$//' || true)
        fi
        if [ -n "$TAR_URL" ]; then
            TAR_NAME=$(basename "$TAR_URL")
            SHA_URL="${TAR_URL}.sha256"
            printf 'Pobieram %s…\n' "$TAR_NAME"
            curl -fsSL "$TAR_URL" -o "$TMP/$TAR_NAME"
            if curl -fsSL "$SHA_URL" -o "$TMP/$TAR_NAME.sha256" 2>/dev/null; then
                ( cd "$TMP" && sha256sum -c "$TAR_NAME.sha256" )
            else
                printf 'Ostrzeżenie: brak pliku .sha256 – pomijam weryfikację sumy.\n' >&2
            fi
            mkdir -p "$TMP/extract"
            tar -xzf "$TMP/$TAR_NAME" -C "$TMP/extract"
            install_prefix_from_stage "$TMP/extract"
            cleanup_stale_local_links
            printf '\nGotowe! Zainstalowano KStore w %s/share/kstore (uruchom: %s/bin/kstore)\n' "$PREFIX" "$PREFIX"
            print_hints
            return 0
        fi
        printf 'Brak gotowego archiwum uniwersalnego dla %s – buduję ze źródeł (git + go).\n' "$ARCH"
    fi

    command -v git >/dev/null 2>&1 || { printf 'BŁĄD: brak git.\n' >&2; return 1; }
    command -v go >/dev/null 2>&1 || { printf 'BŁĄD: brak Go (wymagany do zbudowania backendu kstore-backend).\n' >&2; return 1; }
    git clone --depth 1 "https://github.com/$REPO.git" "$TMP/src"
    mkdir -p "$TMP/stage/share/kstore" "$TMP/stage/share/applications" "$TMP/stage/share/icons/hicolor/scalable/apps"
    ( cd "$TMP/src/backend" && CGO_ENABLED=0 go build -trimpath -ldflags="-s -w" -o "$TMP/stage/share/kstore/kstore-backend" . )
    cp "$TMP/src"/*.qml "$TMP/stage/share/kstore/"
    for s in kstore.sh run-appimage.sh deb-install.sh askpass.sh iconfile.sh; do
        install -m755 "$TMP/src/$s" "$TMP/stage/share/kstore/$s"
    done
    install -m644 "$TMP/src/packaging/kstore.desktop" "$TMP/stage/share/applications/kstore.desktop"
    install -m644 "$TMP/src/packaging/kstore.svg" "$TMP/stage/share/icons/hicolor/scalable/apps/kstore.svg"
    install_prefix_from_stage "$TMP/stage"
    cleanup_stale_local_links
    printf '\nGotowe! Zainstalowano KStore w %s/share/kstore (uruchom: %s/bin/kstore)\n' "$PREFIX" "$PREFIX"
    print_hints
}

main "$@"
