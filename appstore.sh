#!/bin/sh
# KStore (AppStore) – uruchamia sklep albo (gdy już działa) przełącza na jego okno.
DIR=$(dirname "$(readlink -f "$0")")
CONF="${XDG_CONFIG_HOME:-$HOME/.config}/appstore"
CACHE="${XDG_CACHE_HOME:-$HOME/.cache}/appstore"
mkdir -p "$CONF" "$CACHE"
# FileView w Qt niezawodnie obserwuje plik tylko wtedy, gdy istnieje już przy starcie.
[ -f "$CACHE/tasks.json" ] || printf '{"tasks":[]}\n' > "$CACHE/tasks.json"
# przeniesienie ustawień ze starej lokalizacji
[ -e "$CONF/settings.json" ] || { [ -e "$HOME/.config/hypr/custom/appstore/settings.json" ] && cp "$HOME/.config/hypr/custom/appstore/settings.json" "$CONF/settings.json"; }
ESC_DIR=$(printf '%s' "$DIR" | sed 's/[.[\*^$()+?{|]/\\&/g')
if pgrep -f "(^|/)(qs|quickshell) -p $ESC_DIR/shell\.qml([[:space:]]|\$)" >/dev/null; then
    if command -v hyprctl >/dev/null 2>&1 && [ -n "${HYPRLAND_INSTANCE_SIGNATURE:-}" ]; then
        out=$(hyprctl dispatch 'hl.dsp.focus({window="title:^(AppStore)$"})' 2>&1 || true)
        case "$out" in
            ok*) exit 0 ;;
            *"not found"*) ;;
            *) hyprctl dispatch 'focuswindow title:^(AppStore)$' >/dev/null 2>&1 && exit 0 ;;
        esac
    fi
fi
if command -v qs >/dev/null 2>&1; then
    exec qs -p "$DIR/shell.qml" "$@"
fi
exec quickshell -p "$DIR/shell.qml" "$@"
