#!/bin/env bash

set -euo pipefail

REPO_PATH="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)"

########## CORE ##############
sudo pacman -S --needed --noconfirm hyprland \
    alacritty \
    kitty \
    gtk3 \
    gtk4 \
    gtk-layer-shell \
    python-gobject \
    slurp \
    zellij \
    thunar \
    bibata-cursor-theme \
    qt5ct \
    qt6ct \
    lxappearance \
    fastfetch \
    foot \
    neovide \
    dux-shell \
    adw-gtk-theme \
    cava \
    matugen \
    dmenu \
    playerctl

########### FONTS ############
sudo pacman -S --needed --noconfirm ttf-meslo-nerd \
    ttf-fantasque-nerd \
    ttf-martian-mono-nerd \
    ttf-profont-nerd \
    ttf-jetbrains-mono-nerd \
    ttf-terminus-nerd \
    ttf-hack-nerd \
    ttf-monofur-nerd \
    ttf-iosevka-nerd

yay -S --needed --noconfirm hyprland bibata-cursor-theme

########## CLEAN STALE LINKS ##########
# Remove dangling symlinks in ~/.config and links to the old clone location
for link in "$HOME"/.config/*; do
    [[ -L "$link" ]] || continue
    target="$(readlink "$link")"
    if [[ ! -e "$link" || "$target" == *"/repos/hyprland-personal-setup/"* ]]; then
        echo "Removing stale symlink: $link -> $target"
        rm -- "$link"
    fi
done

########## LINKS ############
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

# Wallpapers
link_config "$REPO_PATH/Wallpapers" "$HOME/Documents/Wallpapers"
link_config "$REPO_PATH/shell/.bashrc" "$HOME/.bashrc"
link_config "$REPO_PATH/shell/.zshrc" "$HOME/.config/zsh/.zshrc"
link_config "$REPO_PATH/hypr" "$HOME/.config/hypr"
link_config "$REPO_PATH/xdg-desktop-portal" "$HOME/.config/xdg-desktop-portal"
link_config "$REPO_PATH/fastfetch" "$HOME/.config/fastfetch"
link_config "$REPO_PATH/alacritty" "$HOME/.config/alacritty"
link_config "$REPO_PATH/thunar" "$HOME/.config/Thunar"
link_config "$REPO_PATH/foot" "$HOME/.config/foot"
link_config "$REPO_PATH/kitty" "$HOME/.config/kitty"
link_config "$REPO_PATH/DankMaterialShell" "$HOME/.config/DankMaterialShell"
########### WAYLAND COMPATIBILITY #############
INSOMNIA_DESKTOP="/usr/share/applications/insomnia.desktop"
SLACK_DESKTOP="/usr/share/applications/slack.desktop"

[[ -f "$SLACK_DESKTOP" ]] &&
    sudo sed -i 's|^Exec=slack|Exec=slack --enable-features=WaylandWindowDecorations --ozone-platform=wayland|' "$SLACK_DESKTOP"

[[ -f "$INSOMNIA_DESKTOP" ]] &&
    sudo sed -i 's|^Exec=insomnia|Exec=insomnia --enable-features=WaylandWindowDecorations --ozone-platform=wayland|' "$INSOMNIA_DESKTOP"
