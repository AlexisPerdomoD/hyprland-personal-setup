#!/bin/env bash

set -euo pipefail

REPO_PATH="$(pwd)"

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

########## LINKS ############
# Wallpapers
[ "$(readlink "$HOME/Documents/Wallpapers")" != "$REPO_PATH/Wallpapers" ] &&
    ln -sf "$REPO_PATH/Wallpapers" "$HOME/Documents/Wallpapers"

[ "$(readlink "$HOME/.bashrc")" != "$REPO_PATH/shell/.bashrc" ] &&
    ln -sf "$REPO_PATH/shell/.bashrc" "$HOME/.bashrc"

[ "$(readlink "$HOME/.config/zsh/.zshrc")" != "$REPO_PATH/shell/.zshrc" ] &&
    ln -sf "$REPO_PATH/shell/.zshrc" "$HOME/.config/zsh/.zshrc"

[ "$(readlink "$HOME/.config/hypr")" != "$REPO_PATH/hypr" ] &&
    ln -sf "$REPO_PATH/hypr" "$HOME/.config/hypr"

[ "$(readlink "$HOME/.config/xdg-desktop-portal")" != "$REPO_PATH/xdg-desktop-portal" ] &&
    ln -sf "$REPO_PATH/xdg-desktop-portal" "$HOME/.config/xdg-desktop-portal"

[ "$(readlink "$HOME/.config/fastfetch")" != "$REPO_PATH/fastfetch" ] &&
    ln -sf "$REPO_PATH/fastfetch" "$HOME/.config/fastfetch"

[ "$(readlink "$HOME/.config/alacritty")" != "$REPO_PATH/alacritty" ] &&
    ln -sf "$REPO_PATH/alacritty" "$HOME/.config/alacritty"

[ "$(readlink "$HOME/.config/Thunar")" != "$REPO_PATH/thunar" ] &&
    ln -sf "$REPO_PATH/thunar" "$HOME/.config/Thunar"

[ "$(readlink "$HOME/.config/foot")" != "$REPO_PATH/foot" ] &&
    ln -sf "$REPO_PATH/foot" "$HOME/.config/foot"

[ "$(readlink "$HOME/.config/kitty")" != "$REPO_PATH/kitty" ] &&
    ln -sf "$REPO_PATH/kitty" "$HOME/.config/kitty"

[ "$(readlink "$HOME/.config/DankMaterialShell")" != "$REPO_PATH/DankMaterialShell" ] &&
    ln -sf "$REPO_PATH/DankMaterialShell" "$HOME/.config/DankMaterialShell"
########### WAYLAND COMPATIBILITY #############
INSOMNIA_DESKTOP="/usr/share/applications/insomnia.desktop"
SLACK_DESKTOP="/usr/share/applications/slack.desktop"

[[ -f "$SLACK_DESKTOP" ]] &&
    sudo sed -i 's|^Exec=slack|Exec=slack --enable-features=WaylandWindowDecorations --ozone-platform=wayland|' "$SLACK_DESKTOP"

[[ -f "$INSOMNIA_DESKTOP" ]] &&
    sudo sed -i 's|^Exec=insomnia|Exec=insomnia --enable-features=WaylandWindowDecorations --ozone-platform=wayland|' "$INSOMNIA_DESKTOP"
