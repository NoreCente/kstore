#!/bin/sh
# Publikuje KStore na GitHubie i przygotowuje/publikuje pakiet AUR, aby działało `yay -S kstore`.
# Użycie:
#   ./publish.sh                  # publikuje kod i tag na GitHub + aktualizuje packaging/aur/{PKGBUILD,.SRCINFO}
#   ./publish.sh --aur            # jw. + wypycha packaging/aur do ssh://aur@aur.archlinux.org/kstore.git
#   ./publish.sh --aur-git        # wypycha dodatkowo packaging/aur-git do kstore-git.git w AUR
#   ./publish.sh --pacman-repo    # dodaje rolujące wydanie „repo” z bazą pacmana [kstore]
#   KSTORE_REPO=user/kstore ./publish.sh --aur
set -eu

PKG_DIR=$(dirname "$(readlink -f "$0")")
ROOT_DIR=$(dirname "$PKG_DIR")
cd "$PKG_DIR"

REPO="${KSTORE_REPO:-RedPands2221/kstore}"
URL="https://github.com/$REPO"
case "$REPO" in
    *TWOJ_LOGIN*|*YOUR_USER*|*" "*)
        echo "BŁĄD: podaj prawdziwy login GitHub w KSTORE_REPO (np. KSTORE_REPO=RedPands2221/kstore)" >&2
        exit 2
        ;;
esac
PUSH_AUR=0
PUSH_AUR_GIT=0
PUSH_PACMAN_REPO=0

for arg in "$@"; do
    case "$arg" in
        --aur) PUSH_AUR=1 ;;
        --aur-git) PUSH_AUR_GIT=1 ;;
        --pacman-repo) PUSH_PACMAN_REPO=1 ;;
        -h|--help)
            sed -n '2,8p' "$0"
            exit 0
            ;;
        *)
            echo "Nieznana opcja: $arg" >&2
            exit 2
            ;;
    esac
done

for tool in git makepkg curl sha256sum; do
    command -v "$tool" >/dev/null 2>&1 || { echo "BŁĄD: brak wymaganego narzędzia: $tool" >&2; exit 1; }
done
command -v gh >/dev/null 2>&1 || { echo "BŁĄD: brak GitHub CLI (gh). Zainstaluj: sudo pacman -S github-cli && gh auth login" >&2; exit 1; }
gh auth status >/dev/null 2>&1 || { echo "BŁĄD: nie jesteś zalogowany w gh. Uruchom: gh auth login" >&2; exit 1; }

VER=$(sed -n 's/^pkgver=//p' PKGBUILD)
REL=$(sed -n 's/^pkgrel=//p' PKGBUILD)
TAG="v$VER"

cd "$ROOT_DIR"
if [ ! -d .git ]; then
    echo "== Inicjalizuję repozytorium git"
    git init -b main
fi
if [ -n "$(git status --porcelain)" ]; then
    echo "BŁĄD: w repozytorium są niezatwierdzone zmiany. Najpierw wykonaj git add/commit." >&2
    exit 1
fi

cd "$PKG_DIR"
sed -i "s|^url=.*|url=\"$URL\"|" PKGBUILD aur/PKGBUILD aur-git/PKGBUILD
cd "$ROOT_DIR"
if [ -n "$(git status --porcelain)" ]; then
    echo "== Aktualizuję URL w plikach PKGBUILD -> $URL"
    ( cd "$PKG_DIR/aur" && makepkg --printsrcinfo > .SRCINFO )
    ( cd "$PKG_DIR/aur-git" && makepkg --printsrcinfo > .SRCINFO )
    git add packaging/PKGBUILD packaging/aur/PKGBUILD packaging/aur/.SRCINFO packaging/aur-git/PKGBUILD packaging/aur-git/.SRCINFO
    git commit -m "Set repository URL to $REPO"
fi

if ! gh repo view "$REPO" >/dev/null 2>&1; then
    echo "== Tworzę publiczne repozytorium GitHub: $REPO"
    gh repo create "$REPO" --public --source . --remote origin --push \
        --description "KStore – sklep z aplikacjami dla Arch/CachyOS + Quickshell: pacman, AUR, Flathub, AppImage, GitHub, zestawy startowe, .deb/.rpm/.exe"
else
    git remote get-url origin >/dev/null 2>&1 || git remote add origin "$URL.git"
    git push -u origin main
fi

if ! git rev-parse "$TAG" >/dev/null 2>&1; then
    git tag -a "$TAG" -m "KStore $VER"
fi
git push origin "$TAG"

echo "== Pobieram archiwum taga $TAG i liczę SHA256"
TAR_URL="$URL/archive/refs/tags/$TAG.tar.gz"
TMP_TAR=$(mktemp)
trap 'rm -f "$TMP_TAR"' EXIT
curl -fsSL "$TAR_URL" -o "$TMP_TAR"
SUM=$(sha256sum "$TMP_TAR" | awk '{print $1}')

cd "$PKG_DIR"
sed -i "s/^pkgver=.*/pkgver=$VER/" aur/PKGBUILD
sed -i "s/^pkgrel=.*/pkgrel=$REL/" aur/PKGBUILD
sed -i "s/^sha256sums=.*/sha256sums=('$SUM')/" aur/PKGBUILD
( cd aur && makepkg --printsrcinfo > .SRCINFO )
( cd aur-git && makepkg --printsrcinfo > .SRCINFO )

echo "== Zaktualizowano packaging/aur/PKGBUILD (sha256: $SUM) i pliki .SRCINFO"

if [ "$PUSH_PACMAN_REPO" -eq 1 ]; then
    ARCH=$(uname -m)
    PKG="kstore-$VER-$REL-$ARCH.pkg.tar.zst"
    UTAR="kstore-$VER-linux-$ARCH.tar.gz"
    echo "== Buduję pakiet $PKG i uniwersalne archiwum $UTAR"
    rm -f ./*.pkg.tar.*
    makepkg -fc --noconfirm
    R=$(mktemp -d)
    trap 'rm -f "$TMP_TAR"; rm -rf "$R"' EXIT
    cp "$PKG" "$R/"
    mkdir -p "$R/tarstage"
    bsdtar -xf "$R/$PKG" -C "$R/tarstage" \
        usr/share/kstore \
        usr/share/applications/kstore.desktop \
        usr/share/icons/hicolor/scalable/apps/kstore.svg \
        usr/share/doc/kstore/README.md \
        usr/share/licenses/kstore/LICENSE
    tar -C "$R/tarstage/usr" -czf "$R/$UTAR" share
    ( cd "$R" && sha256sum "$PKG" > "$PKG.sha256" && sha256sum "$UTAR" > "$UTAR.sha256" && repo-add -q kstore.db.tar.gz "$PKG" && cp -L kstore.db a && mv a kstore.db && cp -L kstore.files a && mv a kstore.files )
    if ! gh release view "$TAG" --repo "$REPO" >/dev/null 2>&1; then
        gh release create "$TAG" --repo "$REPO" --latest --title "KStore $VER" \
            --notes "Instalacja na dowolnej dystrybucji (Arch, Ubuntu/Debian, Fedora, openSUSE, Nix, Gentoo, Void, Alpine, Solus): \`curl -fsSL https://raw.githubusercontent.com/$REPO/main/install.sh | sh\`" \
            "$R/$PKG" "$R/$PKG.sha256" "$R/$UTAR" "$R/$UTAR.sha256"
    else
        gh release upload "$TAG" --repo "$REPO" --clobber "$R/$PKG" "$R/$PKG.sha256" "$R/$UTAR" "$R/$UTAR.sha256"
    fi
    if ! gh release view repo --repo "$REPO" >/dev/null 2>&1; then
        gh release create repo --repo "$REPO" --latest=false --title "Repozytorium pacmana [kstore]" \
            --notes "Dodaj do /etc/pacman.conf (lub uruchom install.sh --repo): [kstore] / SigLevel = Optional TrustAll / Server = $URL/releases/download/repo"
    fi
    gh release upload repo --repo "$REPO" --clobber \
        "$R/kstore.db" "$R/kstore.files" "$R/kstore.db.tar.gz" "$R/kstore.files.tar.gz" "$R/$PKG" "$R/$PKG.sha256"
fi

push_aur_dir() {
    local sub="$1" aur_pkg="$2" tmp
    tmp=$(mktemp -d)
    echo "== Wypycham $sub do ssh://aur@aur.archlinux.org/$aur_pkg.git"
    if ! git clone "ssh://aur@aur.archlinux.org/$aur_pkg.git" "$tmp/repo"; then
        echo "BŁĄD: nie udało się sklonować AUR ($aur_pkg). Sprawdź klucz SSH na aur.archlinux.org." >&2
        rm -rf "$tmp"
        return 1
    fi
    cp "$PKG_DIR/$sub/PKGBUILD" "$PKG_DIR/$sub/.SRCINFO" "$tmp/repo/"
    (
        cd "$tmp/repo"
        git add PKGBUILD .SRCINFO
        if git diff --cached --quiet; then
            echo "Brak zmian w $aur_pkg"
        else
            git commit -m "Update $aur_pkg to $VER-$REL"
            git push -u origin HEAD:master
        fi
    )
    rm -rf "$tmp"
}

if [ "$PUSH_AUR" -eq 1 ]; then
    push_aur_dir aur kstore
fi
if [ "$PUSH_AUR_GIT" -eq 1 ]; then
    push_aur_dir aur-git kstore-git
fi

echo
echo "Gotowe: $URL"
if [ "$PUSH_AUR" -eq 1 ]; then
    echo "Teraz na dowolnym Arch/CachyOS:  yay -S kstore"
fi
