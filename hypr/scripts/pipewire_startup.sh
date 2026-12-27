#!/bin/sh

# SYSTEMD/UWSM SESSIONS START PIPEWIRE THROUGH THEIR USER UNITS/SOCKET ACTIVATION.
[ -d /run/systemd/system ] && exit 0

exec pipewire
