#!/bin/sh
# Instalator KStore dla Arch Linux / CachyOS + Quickshell.
# Użycie:
#   curl -fsSL https://raw.githubusercontent.com/RedPands2221/kstore/main/install.sh | sh
#   curl -fsSL https://raw.githubusercontent.com/RedPands2221/kstore/main/install.sh | sh -s -- --source
#   curl -fsSL https://raw.githubusercontent.com/RedPands2221/kstore/main/install.sh | sh -s -- --repo
set -eu

main() {
    REPO="${KSTORE_REPO:-RedPands2221/kstore}"
    MODE="prebuilt"
    for arg in "$@"; do
        case "$arg" in
            --source) MODE="source" ;;
            --repo) MODE="repo" ;;
            --prebuilt) MODE="prebuilt" ;;
            -h|--help)
                sed -n '2,6p' "$0" 2>/dev/null || printf 'Opcje: --prebuilt (domyślnie), --source, --repo\n'
                return 0
                ;;
            *)
                printf 'Nieznana opcja: %s\n' "$arg" >&2
                return 2
                ;;
        esac
    done

    command -v pacman >/dev/null 2>&1 || { printf 'BŁĄD: ten instalator jest przeznaczony dla Arch Linux / CachyOS (brak pacman).\n' >&2; return 1; }
    command -v curl >/dev/null 2>&1 || { printf 'BŁĄD: brak curl.\n' >&2; return 1; }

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

    TMP=$(mktemp -d)
    trap 'rm -rf "$TMP"' EXIT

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
        printf 'Sprawdzam najnowsze wydanie %s (%s)…\n' "$REPO" "$ARCH"
        META=$(curl -fsSL "https://api.github.com/repos/$REPO/releases/latest" 2>/dev/null || true)
        if command -v jq >/dev/null 2>&1; then
            PKG_URL=$(printf '%s' "$META" | jq -r --arg arch "$ARCH" '.assets[]? | select(.name | startswith("kstore-") and endswith("-" + $arch + ".pkg.tar.zst")) | .browser_download_url' 2>/dev/null | head -n 1 || true)
        else
            PKG_URL=$(printf '%s' "$META" | grep -oE '"browser_download_url"[[:space:]]*:[[:space:]]*"[^"]*kstore-[^"]*-'"$ARCH"'\.pkg\.tar\.zst"' 2>/dev/null | head -n 1 | sed 's/.*"browser_download_url"[[:space:]]*:[[:space:]]*"//;s/"$//' || true)
        fi
        SHA_URL=""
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
        printf 'Brak gotowego pakietu dla %s – buduję ze źródeł (git + makepkg).\n' "$ARCH"
    fi

    command -v git >/dev/null 2>&1 || { printf 'BŁĄD: brak git. Zainstaluj: sudo pacman -S git\n' >&2; return 1; }
    command -v makepkg >/dev/null 2>&1 || { printf 'BŁĄD: brak makepkg. Zainstaluj: sudo pacman -S base-devel\n' >&2; return 1; }
    git clone --depth 1 "https://github.com/$REPO.git" "$TMP/kstore"
    cd "$TMP/kstore/packaging"
    run_tty makepkg -si
    cleanup_stale_local_links
    printf '\nGotowe! Uruchom: kstore\n'
}

main "$@"
