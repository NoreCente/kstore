#!/bin/sh
# Instalacja pliku .deb na Archu – w tle, z postępem w KStore (bez terminala):
# kstore.py deb-build buduje z .deb pakiet Arch (makepkg, zależności przetłumaczone na nazwy z Arch),
# potem sudo -A pacman -U (okno hasła KStore, z fallbackiem na pkexec) – pacman sam doinstaluje brakujące zależności.
# Użycie: deb-install.sh /ścieżka/plik.deb   albo   deb-install.sh github:właściciel/repo
set -e
HERE=$(dirname "$(readlink -f "$0")")
src="$1"

if [ -e /var/lib/pacman/db.lck ]; then
    echo "BŁĄD: Inny program używa teraz pacmana – spróbuj za chwilę"; exit 1
fi
echo "PROGRESS 0.02"
case "$src" in
github:*)
    echo "Pobieram plik .deb z GitHuba…"
    out=$(python3 "$HERE/kstore.py" gh-deb "${src#github:}" | tee /dev/stderr | grep '^DEBFILE ' | cut -d' ' -f2-)
    [ -n "$out" ] || { echo "BŁĄD: Nie udało się pobrać pliku .deb"; exit 1; }
    src="$out" ;;
esac
[ -f "$src" ] || { echo "BŁĄD: Brak pliku: $src"; exit 1; }

log=$(mktemp)
rc_file=$(mktemp)
trap 'rm -f "$log" "$rc_file"' EXIT
{ python3 "$HERE/kstore.py" deb-build "$src"; echo $? > "$rc_file"; } | tee "$log"
[ "$(cat "$rc_file" 2>/dev/null)" = "0" ] || { echo "BŁĄD: budowanie pakietu z .deb nie powiodło się"; exit 1; }
pkg=$(grep '^PKGFILE ' "$log" | cut -d' ' -f2-)
[ -n "$pkg" ] || { echo "BŁĄD: nie udało się zbudować pakietu"; exit 1; }

echo "Instaluję $(basename "$pkg") – wpisz hasło w oknie…"
echo "PROGRESS 0.8"
if command -v sudo >/dev/null 2>&1 && [ -x "$HERE/askpass.sh" ]; then
    SUDO_ASKPASS="$HERE/askpass.sh" sudo -A pacman -U --noconfirm "$pkg"
else
    pkexec pacman -U --noconfirm "$pkg"
fi
rm -rf "$(dirname "$pkg")"
echo "PROGRESS 1"
echo "Zainstalowano $(basename "$pkg")"
