# Start Hyprland automatically when logging in on tty1 (no display manager).
# Each launcher is checked explicitly (early return style): prefer uwsm when
# installed (Arch), then a plain D-Bus session (Void, which has no uwsm
# package); if neither exists, stay in the login shell.

if [[ -n "$DISPLAY" || "$(tty)" != "/dev/tty1" ]]; then
    return
fi

if command -v uwsm >/dev/null 2>&1; then
    exec uwsm start hyprland.desktop
fi

if command -v dbus-run-session >/dev/null 2>&1; then
    exec dbus-run-session start-hyprland
fi
