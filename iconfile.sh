#!/usr/bin/env bash
set -eu
exec python3 "$(dirname -- "$(readlink -f -- "$0")")/iconfile.py" "$@"
