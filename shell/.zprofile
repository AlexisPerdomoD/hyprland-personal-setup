# Start Hyprland automatically when logging in on tty1 (no display manager).
# Arch ships uwsm (Wayland session manager); Void has no uwsm package, so fall
# back to a plain D-Bus session, which is the TTY-based launch path there.
if [[ -z "$DISPLAY" && "$(tty)" = "/dev/tty1" ]]; then
    if command -v uwsm >/dev/null 2>&1; then
        exec uwsm start hyprland.desktop
    else
        exec dbus-run-session Hyprland
    fi
fi
