#!/bin/sh
# Skrót zgodności – rozwiązywanie ikon przez natywny backend Go.
exec "$(dirname -- "$(readlink -f -- "$0")")/kstore-backend" icons "$@"
