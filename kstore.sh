#!/bin/sh
# KStore – uruchamia sklep albo (gdy już działa) przełącza na jego okno.
DIR=$(dirname "$(readlink -f "$0")")
CFG_BASE="${XDG_CONFIG_HOME:-$HOME/.config}"
CACHE_BASE="${XDG_CACHE_HOME:-$HOME/.cache}"
DATA_BASE="${XDG_DATA_HOME:-$HOME/.local/share}"
CONF="$CFG_BASE/kstore"
CACHE="$CACHE_BASE/kstore"

# Jednorazowa migracja danych ze starszych wersji (AppStore → KStore).
if [ ! -e "$CONF/settings.json" ] && [ -e "$CFG_BASE/appstore/settings.json" ]; then
    mkdir -p "$CONF"
    cp -a "$CFG_BASE/appstore/settings.json" "$CONF/settings.json"
fi
if [ ! -e "$CACHE" ] && [ -d "$CACHE_BASE/appstore" ]; then
    mkdir -p "$CACHE"
    for f in cat-*.json featured.json games-*.json icon-files-v1.json appimage-feed-v2.json arch-popularity.json; do
        [ -e "$CACHE_BASE/appstore/$f" ] && cp -a "$CACHE_BASE/appstore/$f" "$CACHE/"
    done
    [ -d "$CACHE_BASE/appstore/arch-appstream" ] && cp -a "$CACHE_BASE/appstore/arch-appstream" "$CACHE/"
fi
if [ ! -e "$HOME/Applications/.kstore.json" ] && [ -e "$HOME/Applications/.appstore.json" ]; then
    cp -a "$HOME/Applications/.appstore.json" "$HOME/Applications/.kstore.json"
fi
if [ ! -e "$DATA_BASE/icons/kstore" ] && [ -d "$DATA_BASE/icons/appstore" ]; then
    mkdir -p "$DATA_BASE/icons"
    cp -a "$DATA_BASE/icons/appstore" "$DATA_BASE/icons/kstore"
fi
if [ ! -e "$DATA_BASE/kstore/wine" ] && [ -d "$DATA_BASE/appstore/wine" ]; then
    mkdir -p "$DATA_BASE/kstore"
    cp -a "$DATA_BASE/appstore/wine" "$DATA_BASE/kstore/wine"
fi

mkdir -p "$CONF" "$CACHE"
# FileView w Qt niezawodnie obserwuje plik tylko wtedy, gdy istnieje już przy starcie.
[ -f "$CACHE/tasks.json" ] || printf '{"tasks":[]}\n' > "$CACHE/tasks.json"

ESC_DIR=$(printf '%s' "$DIR" | sed 's/[.[\*^$()+?{|]/\\&/g')
if pgrep -f "(^|/)(qs|quickshell) -p $ESC_DIR/shell\.qml([[:space:]]|\$)" >/dev/null; then
    if command -v hyprctl >/dev/null 2>&1 && [ -n "${HYPRLAND_INSTANCE_SIGNATURE:-}" ]; then
        out=$(hyprctl dispatch 'hl.dsp.focus({window="title:^(KStore)$"})' 2>&1 || true)
        case "$out" in
            ok*) exit 0 ;;
            *"not found"*) ;;
            *) hyprctl dispatch 'focuswindow title:^(KStore)$' >/dev/null 2>&1 && exit 0 ;;
        esac
    fi
fi

export PATH="${PATH:-/usr/local/sbin:/usr/local/bin:/usr/bin:/bin}"
if command -v qs >/dev/null 2>&1; then
    exec qs -p "$DIR/shell.qml" "$@"
fi
exec quickshell -p "$DIR/shell.qml" "$@"
