#!/bin/sh
# Uruchamia AppImage. Bez libfuse2 (pakiet fuse2) starsze AppImage nie wystartują
# przez FUSE, więc wtedy rozpakowują się do /tmp przy każdym starcie (wolniej, ale działa).
[ -e /usr/lib/libfuse.so.2 ] || export APPIMAGE_EXTRACT_AND_RUN=1
exec "$@"
