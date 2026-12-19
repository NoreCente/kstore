#!/bin/sh
# Natywne okno hasła administratora KStore (SUDO_ASKPASS):
# używa nowoczesnego okna Quickshell (askpass.qml) w motywie KStore,
# z fallbackiem na zenity / kdialog, gdy brak Waylanda lub quickshell.
set -u
HERE=$(dirname "$(readlink -f "$0")")
PROMPT="${1:-}"

QS_BIN=""
if command -v qs >/dev/null 2>&1; then
    QS_BIN="qs"
elif command -v quickshell >/dev/null 2>&1; then
    QS_BIN="quickshell"
fi

if [ -n "$QS_BIN" ] && [ -n "${WAYLAND_DISPLAY:-}" ] && [ -f "$HERE/askpass.qml" ]; then
    BASE="${XDG_RUNTIME_DIR:-/tmp}"
    TD=$(mktemp -d "$BASE/kstore-pw.XXXXXX") || exit 1
    chmod 700 "$TD"
    OUT="$TD/pw"
    : > "$OUT"
    chmod 600 "$OUT"
    trap 'rm -rf "$TD"' EXIT INT TERM HUP
    KSTORE_ASKPASS_OUT="$OUT" KSTORE_ASKPASS_PROMPT="$PROMPT" "$QS_BIN" -p "$HERE/askpass.qml" >/dev/null 2>&1
    if [ -s "$OUT" ]; then
        cat "$OUT"
        rm -rf "$TD"
        exit 0
    fi
    rm -rf "$TD"
    exit 1
fi

if command -v zenity >/dev/null 2>&1; then
    exec zenity --password --title="KStore – hasło administratora" 2>/dev/null
elif command -v kdialog >/dev/null 2>&1; then
    exec kdialog --password "KStore – hasło administratora"
fi
echo "BŁĄD: Brak quickshell, zenity lub kdialog – nie można otworzyć okna hasła." >&2
exit 1
