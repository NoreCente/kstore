#!/bin/sh
# Buduje KStore dla Windows (amd64 + arm64) w czystym Go (CGO_ENABLED=0, bez okna konsoli).
# Użycie: ./windows/build.sh
set -eu

WIN_DIR=$(dirname "$(readlink -f "$0")")
DIST_DIR="$WIN_DIR/dist"
VER="1.0.0"

cd "$WIN_DIR"
rm -rf "$DIST_DIR"
mkdir -p "$DIST_DIR"

echo "== go vet ./..."
go vet ./...

echo "== go test -v ./..."
go test -v ./...

echo "== Buduję kstore-windows-amd64.exe"
CGO_ENABLED=0 GOOS=windows GOARCH=amd64 go build -trimpath -ldflags="-s -w -H=windowsgui" -o "$DIST_DIR/kstore-windows-amd64.exe" .

echo "== Buduję kstore-windows-arm64.exe"
CGO_ENABLED=0 GOOS=windows GOARCH=arm64 go build -trimpath -ldflags="-s -w -H=windowsgui" -o "$DIST_DIR/kstore-windows-arm64.exe" .

echo "== Pakuję archiwum ZIP i generuję sumy SHA-256"
if command -v zip >/dev/null 2>&1; then
    (
        cd "$DIST_DIR"
        zip -q "kstore-windows-v${VER}-amd64.zip" kstore-windows-amd64.exe
        cp "$WIN_DIR/install.ps1" "$WIN_DIR/README.md" .
        zip -q -u "kstore-windows-v${VER}-amd64.zip" install.ps1 README.md
        rm -f install.ps1 README.md
    )
elif command -v python3 >/dev/null 2>&1; then
    python3 - "$WIN_DIR" "$DIST_DIR" "$VER" <<'PY'
import os, sys, zipfile
win_dir, dist_dir, ver = sys.argv[1], sys.argv[2], sys.argv[3]
zpath = os.path.join(dist_dir, f"kstore-windows-v{ver}-amd64.zip")
with zipfile.ZipFile(zpath, "w", zipfile.ZIP_DEFLATED) as zf:
    zf.write(os.path.join(dist_dir, "kstore-windows-amd64.exe"), "kstore-windows-amd64.exe")
    zf.write(os.path.join(win_dir, "install.ps1"), "install.ps1")
    zf.write(os.path.join(win_dir, "README.md"), "README.md")
PY
fi

(
    cd "$DIST_DIR"
    for f in kstore-windows-amd64.exe kstore-windows-arm64.exe kstore-windows-v${VER}-amd64.zip; do
        [ -f "$f" ] && sha256sum "$f" > "$f.sha256"
    done
)

ls -lh "$DIST_DIR"
