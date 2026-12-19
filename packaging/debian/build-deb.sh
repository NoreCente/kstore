#!/bin/sh
# Buduje pakiet .deb dla Ubuntu / Debian / Linux Mint / Pop!_OS.
# Użycie: ./packaging/debian/build-deb.sh
set -eu

SCRIPT_DIR=$(dirname "$(readlink -f "$0")")
ROOT_DIR=$(dirname "$(dirname "$SCRIPT_DIR")")
cd "$ROOT_DIR"

for tool in go dpkg-deb; do
    command -v "$tool" >/dev/null 2>&1 || { echo "BŁĄD: brak wymaganego narzędzia: $tool" >&2; exit 1; }
done

VER=$(sed -n 's/^pkgver=//p' packaging/PKGBUILD)
UNAME_ARCH=$(uname -m)
case "$UNAME_ARCH" in
    x86_64) DEB_ARCH="amd64" ;;
    aarch64) DEB_ARCH="arm64" ;;
    *) DEB_ARCH=$(dpkg --print-architecture 2>/dev/null || echo "$UNAME_ARCH") ;;
esac

STAGE=$(mktemp -d)
trap 'rm -rf "$STAGE"' EXIT

PKG_ROOT="$STAGE/kstore_${VER}_${DEB_ARCH}"
mkdir -p \
    "$PKG_ROOT/DEBIAN" \
    "$PKG_ROOT/usr/share/kstore" \
    "$PKG_ROOT/usr/bin" \
    "$PKG_ROOT/usr/share/applications" \
    "$PKG_ROOT/usr/share/icons/hicolor/scalable/apps" \
    "$PKG_ROOT/usr/share/doc/kstore"

echo "== Buduję kstore-backend (CGO_ENABLED=0)"
( cd "$ROOT_DIR/backend" && CGO_ENABLED=0 go build -trimpath -ldflags="-s -w" -o "$PKG_ROOT/usr/share/kstore/kstore-backend" . )

install -m644 "$ROOT_DIR"/*.qml "$PKG_ROOT/usr/share/kstore/"
install -m755 \
    "$ROOT_DIR/kstore.sh" \
    "$ROOT_DIR/run-appimage.sh" \
    "$ROOT_DIR/deb-install.sh" \
    "$ROOT_DIR/askpass.sh" \
    "$ROOT_DIR/iconfile.sh" \
    "$PKG_ROOT/usr/share/kstore/"
ln -s /usr/share/kstore/kstore.sh "$PKG_ROOT/usr/bin/kstore"
install -m644 "$ROOT_DIR/packaging/kstore.desktop" "$PKG_ROOT/usr/share/applications/kstore.desktop"
install -m644 "$ROOT_DIR/packaging/kstore.svg" "$PKG_ROOT/usr/share/icons/hicolor/scalable/apps/kstore.svg"
install -m644 "$ROOT_DIR/README.md" "$PKG_ROOT/usr/share/doc/kstore/README.md"
install -m644 "$ROOT_DIR/LICENSE" "$PKG_ROOT/usr/share/doc/kstore/copyright"

cat > "$PKG_ROOT/DEBIAN/control" <<EOF
Package: kstore
Version: ${VER}
Section: utils
Priority: optional
Architecture: ${DEB_ARCH}
Maintainer: RedPands2221 <RedPands2221@users.noreply.github.com>
Depends: libarchive-tools, libnotify-bin, libglib2.0-bin, desktop-file-utils
Recommends: quickshell, flatpak, wine, zenity, curl, wl-clipboard, sudo
Description: Wielodystrybucyjny sklep z aplikacjami (Quickshell + backend Go)
 KStore obsługuje APT/DEB, DNF, Zypper, Pacman/AUR, Nix, Portage, XBPS, APK,
 eopkg, Flathub, AppImageHub, GitHub Releases oraz programy Windows przez Wine.
 Uwaga: interfejs wymaga Quickshell (qs / quickshell).
EOF

OUT="$SCRIPT_DIR/kstore_${VER}_${DEB_ARCH}.deb"
dpkg-deb --build --root-owner-group "$PKG_ROOT" "$OUT"
echo "Zbudowano: $OUT"
echo "Instalacja: sudo apt install ./$OUT"
