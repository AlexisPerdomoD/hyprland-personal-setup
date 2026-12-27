#!/usr/bin/env bash

# ==============================================================================
# Void Linux installer for the Hyprland personal setup.
#
# Follows Void's native approach: XBPS repositories (third-party binaries, no
# local builds), runit services and plain symlinks into ~/.config.
#
# Usage:
#   cd /path/to/HyprlandDesktop && ./void_install.sh
#
# Notes:
#   - Run from the repo root; symlink targets use the repo path.
#   - Re-running is safe and idempotent.
#   - Assumes a TTY-based session: start Hyprland with `dbus-run-session Hyprland`.
#   - Optional extras (Bibata cursor, adw-gtk3, ani-cli) are commented out at
#     the bottom of this file; uncomment them if you want them.
# ==============================================================================

set -euo pipefail

REPO_PATH="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)"

# -----------------------------
# Pre-flight checks
# -----------------------------

if ! command -v xbps-install >/dev/null 2>&1; then
    echo "error: xbps-install not found." >&2
    exit 1
fi

if ! command -v sudo >/dev/null 2>&1; then
    echo "error: sudo is required. As root run 'xbps-install -Sy sudo', add your user to the wheel group and configure sudo." >&2
    exit 1
fi

# -----------------------------
# XBPS repositories
# -----------------------------
# Hyprland is not in Void's official repos. Blackhole is the community binary
# repo recommended by the Hyprland wiki for Void Linux (signed XBPS repo, CI
# builds for all four architectures). Its README asks for the mirror line to be
# placed first in 00-repository-main.conf so its packages take priority over
# the official ones they replace/upgrade (e.g. hyprutils, hyprlang).
# DMS ships its own official Void repositories.

BLACKHOLE_URL="https://mirror.black-hole.dev/$(xbps-uhelper arch)"
MAIN_REPO_CONF="/etc/xbps.d/00-repository-main.conf"

sudo mkdir -p /etc/xbps.d
if [[ ! -f "$MAIN_REPO_CONF" ]]; then
    sudo cp /usr/share/xbps.d/00-repository-main.conf "$MAIN_REPO_CONF"
fi
if ! grep -qxF "repository=${BLACKHOLE_URL}" "$MAIN_REPO_CONF"; then
    sudo sed -i "1i repository=${BLACKHOLE_URL}" "$MAIN_REPO_CONF"
fi

add_xbps_repo() {
    local name="$1" url="$2"
    local file="/etc/xbps.d/${name}.conf" line="repository=${url}"

    if [[ ! -f "$file" ]] || [[ "$(cat "$file")" != "$line" ]]; then
        printf '%s\n' "$line" | sudo tee "$file" >/dev/null
    fi
}

add_xbps_repo dms "https://void.duxlabs.dev/dms/current"
add_xbps_repo dux "https://void.duxlabs.dev/dux-repo/current"

# -----------------------------
# Packages
# -----------------------------
# First sync asks to trust each new repository's signing key; answer 'y'.
# The `dms` package pulls dux-qt-runtime, accountsservice, matugen, dbus,
# elogind and mesa-dri as dependencies.

CORE_PKGS=(
    # Compositor + portals
    hyprland
    hyprland-guiutils
    xdg-desktop-portal-hyprland
    xdg-desktop-portal
    xdg-desktop-portal-gtk
    # Shell / panel
    dms
    # Terminals
    alacritty
    kitty
    foot
    # File manager
    Thunar
    thunar-volman
    tumbler
    gvfs
    # GTK / Qt / Python bindings (workspace_osd.py uses GTK 3 via PyGObject)
    gtk+3
    gtk4
    gtk-layer-shell
    python3-gobject
    qt5ct
    qt6ct
    qt6-wayland
    lxappearance
    # Screenshot / clipboard / recording
    grim
    slurp
    wl-clipboard
    jq
    libnotify
    wf-recorder
    hyprpicker
    hyprshot
    # Theme, launcher and tooling used by keybindings / DMS widgets
    matugen
    cava
    dmenu
    wofi
    fastfetch
    neovide
    zellij
    playerctl
    brightnessctl
    ddcutil
    xclip
    # Session, audio and graphics runtime
    dbus
    elogind
    pipewire
    wireplumber
    mesa-dri
    vulkan-loader
    xorg-server-xwayland
    # Shell environment from shell/.zshrc and shell/.bashrc
    zsh
    starship
    fzf
    neovim
    git
    curl
    unzip
    wget
)

FONT_PKGS=(
    # Provides FantasqueSansMono (alacritty/kitty), GoMono (foot),
    # Terminess (hyprland misc font) and other Nerd Font families.
    nerd-fonts-ttf
    fontconfig
    dejavu-fonts-ttf
    cantarell-fonts
    noto-fonts-emoji
)

sudo xbps-install -Sy "${CORE_PKGS[@]}" "${FONT_PKGS[@]}"
fc-cache -f >/dev/null 2>&1 || true

# -----------------------------
# runit services
# -----------------------------
# D-Bus (system bus) and elogind (seat + XDG_RUNTIME_DIR session) are required
# for a Wayland session started from a TTY. Do not enable seatd at the same
# time: pick one seat manager.

enable_runit_service() {
    local svc="$1"
    if [[ -d "/etc/sv/${svc}" && ! -e "/var/service/${svc}" ]]; then
        sudo ln -s "/etc/sv/${svc}" "/var/service/${svc}"
    fi
}

enable_runit_service dbus
enable_runit_service elogind

# -----------------------------
# PipeWire configuration (Void/runit)
# -----------------------------
# Void does not ship these links by default. Hyprland's startup script runs
# `pipewire` on non-systemd systems; these drop-ins make that single process
# spawn WirePlumber (session manager, required for audio devices) and
# pipewire-pulse (PulseAudio compatibility for apps).

PIPEWIRE_CONF_DIR="/etc/pipewire/pipewire.conf.d"
sudo mkdir -p "$PIPEWIRE_CONF_DIR"
if [[ -f /usr/share/examples/wireplumber/10-wireplumber.conf ]]; then
    sudo ln -sfn /usr/share/examples/wireplumber/10-wireplumber.conf \
        "$PIPEWIRE_CONF_DIR/10-wireplumber.conf"
fi
if [[ -f /usr/share/examples/pipewire/20-pipewire-pulse.conf ]]; then
    sudo ln -sfn /usr/share/examples/pipewire/20-pipewire-pulse.conf \
        "$PIPEWIRE_CONF_DIR/20-pipewire-pulse.conf"
fi

# -----------------------------
# Clean stale links
# -----------------------------
# Remove dangling symlinks in ~/.config and links to the old clone location.

for link in "$HOME"/.config/*; do
    [[ -L "$link" ]] || continue
    target="$(readlink "$link")"
    if [[ ! -e "$link" || "$target" == *"/repos/hyprland-personal-setup/"* ]]; then
        echo "Removing stale symlink: $link -> $target"
        rm -- "$link"
    fi
done

# -----------------------------
# Links
# -----------------------------

link_config() {
    local src="$1" dst="$2"
    if [[ ! -e "$src" ]]; then
        echo "Skipping $dst: $src does not exist"
        return 0
    fi
    mkdir -p -- "$(dirname "$dst")"
    if [[ "$(readlink "$dst" 2>/dev/null)" != "$src" ]]; then
        ln -sfn -- "$src" "$dst"
    fi
}

# Wallpapers (local-only, gitignored). Prefer the repo copy when present;
# otherwise make sure a real directory exists and bootstrap it on first
# install so the wallpaper picker never starts empty. fastfetch is also
# local-only; link_config skips it if absent.
WALLPAPERS_DEST="$HOME/Documents/Wallpapers"
if [[ -L "$WALLPAPERS_DEST" && ! -e "$WALLPAPERS_DEST" ]]; then
    echo "Removing stale wallpaper symlink: $WALLPAPERS_DEST -> $(readlink "$WALLPAPERS_DEST")"
    rm -- "$WALLPAPERS_DEST"
fi
if [[ -e "$REPO_PATH/Wallpapers" ]]; then
    link_config "$REPO_PATH/Wallpapers" "$WALLPAPERS_DEST"
else
    mkdir -p -- "$WALLPAPERS_DEST"
fi

if ! find -L "$WALLPAPERS_DEST" -maxdepth 1 -type f | grep -q .; then
    echo "No wallpapers in $WALLPAPERS_DEST; fetching an initial set..."
    "$REPO_PATH/fetch_wallpapers.sh" ||
        echo "warning: wallpaper fetch failed (network?); run fetch_wallpapers.sh later" >&2
fi
link_config "$REPO_PATH/shell/.bashrc" "$HOME/.bashrc"
link_config "$REPO_PATH/shell/.zshrc" "$HOME/.zshrc"
# zsh reads .zprofile from $ZDOTDIR (usually ~/.config/zsh) or $HOME when
# ZDOTDIR is unset; link both so the tty1 autostart works either way.
link_config "$REPO_PATH/shell/.zprofile" "$HOME/.zprofile"
link_config "$REPO_PATH/hypr" "$HOME/.config/hypr"
link_config "$REPO_PATH/xdg-desktop-portal" "$HOME/.config/xdg-desktop-portal"
link_config "$REPO_PATH/fastfetch" "$HOME/.config/fastfetch"
link_config "$REPO_PATH/alacritty" "$HOME/.config/alacritty"
link_config "$REPO_PATH/thunar" "$HOME/.config/Thunar"
link_config "$REPO_PATH/foot" "$HOME/.config/foot"
link_config "$REPO_PATH/kitty" "$HOME/.config/kitty"
link_config "$REPO_PATH/DankMaterialShell" "$HOME/.config/DankMaterialShell"

# -----------------------------
# Wayland compatibility (only if the app is installed)
# -----------------------------

SLACK_DESKTOP="/usr/share/applications/slack.desktop"
INSOMNIA_DESKTOP="/usr/share/applications/insomnia.desktop"

[[ -f "$SLACK_DESKTOP" ]] &&
    sudo sed -i 's|^Exec=slack|Exec=slack --enable-features=WaylandWindowDecorations --ozone-platform=wayland|' "$SLACK_DESKTOP"

[[ -f "$INSOMNIA_DESKTOP" ]] &&
    sudo sed -i 's|^Exec=insomnia|Exec=insomnia --enable-features=WaylandWindowDecorations --ozone-platform=wayland|' "$INSOMNIA_DESKTOP"

# -----------------------------
# Next steps
# -----------------------------

cat <<'EOF'

Void install finished. Next steps:

  1. Log out and back in (or reboot) so elogind starts your session and sets
     XDG_RUNTIME_DIR.
  2. Log in on tty1: shell/.zprofile starts Hyprland automatically
     (dbus-run-session Hyprland on Void; uwsm on Arch). Manual fallback:
       dbus-run-session Hyprland
  3. PipeWire starts from Hyprland's startup script (hypr/scripts/pipewire_startup.sh);
     WirePlumber and pipewire-pulse are launched by PipeWire via the config
     drop-ins linked in /etc/pipewire/pipewire.conf.d. Check with `wpctl status`.
  4. On first run, DMS + matugen generate the gitignored theme files:
       ~/.cache/dms/dms-colors.json, hypr/dms/*.lua,
       alacritty/dank-theme.toml, foot/dank-colors.ini, kitty/dank-*.conf

Optional extras (not installed by default; see the commented block at the end
of this script): Bibata cursor theme, adw-gtk3 theme, ani-cli.
EOF

# ==============================================================================
# OPTIONAL EXTRAS (commented out; uncomment and re-run if needed)
# ==============================================================================
#
# --- Bibata cursor theme ---
# hypr/hyprland.lua runs `hyprctl setcursor Bibata-Modern-Classic 16`; without
# this theme Hyprland silently keeps the default cursor.
# BIBATA_VERSION="v2.0.7"
# mkdir -p "$HOME/.local/share/icons"
# curl -fsSL "https://github.com/ful1e5/Bibata_Cursor/releases/download/${BIBATA_VERSION}/Bibata-Modern-Classic.tar.xz" \
#     | tar -xJ -C "$HOME/.local/share/icons"
#
# --- adw-gtk3 theme (Arch's adw-gtk-theme equivalent) ---
# ADW_GTK3_VERSION="v6.5"
# mkdir -p "$HOME/.local/share/themes"
# curl -fsSL "https://github.com/lassekongo83/adw-gtk3/releases/download/${ADW_GTK3_VERSION}/adw-gtk3v6.5.tar.xz" \
#     | tar -xJ -C "$HOME/.local/share/themes"
#
# --- ani-cli (SUPER+A keybinding; needs mpv) ---
# sudo xbps-install -Sy mpv
# ani_cli_tmp="$(mktemp)"
# curl -fsSL https://raw.githubusercontent.com/pystardust/ani-cli/master/ani-cli -o "$ani_cli_tmp"
# sudo install -Dm755 "$ani_cli_tmp" /usr/local/bin/ani-cli
# rm -f "$ani_cli_tmp"
