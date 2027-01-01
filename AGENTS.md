# AGENTS.md — Hyprland Personal Setup

Static dotfiles repo managed via symlinks. No build system, no tests, no package manager.

## Setup

- Run the installer **from repo root** — uses `$(pwd)` for symlink targets, so `cd /repo && ./install_arch.sh` (Arch) or `cd /repo && ./void_install.sh` (Void).
- **Arch (`install_arch.sh`)**: installs packages from the official repos via `pacman` (no AUR helper), then creates `ln -sf` from repo dirs → `~/.config/<app>`.
- **Void (`void_install.sh`)**: uses XBPS binary repos (no local builds) — Blackhole (`mirror.black-hole.dev`, the community repo recommended by the Hyprland wiki; currently ships Hyprland 0.56.2, slightly behind the 0.57.2 config here, Lua configs supported since 0.55) and `https://void.duxlabs.dev/{dms,dux-repo}/current` for DMS — plus `nerd-fonts-ttf`, `hyprshot` (packaged by Blackhole), runit services `dbus` + `elogind`, and the same symlinks. Session is TTY-based: `dbus-run-session Hyprland`. Optional extras (adw-gtk3, ani-cli) are commented at the end of the script.
- Re-running either installer is safe; it refreshes symlinks.
- `clean_arch.sh` is the Arch-only cleanup script.

## Design log

- **`DESIGN.md` is the design-system log**: every look & feel change (borders, radii, opacity, blur, spacing, colors, animations) must be recorded there in the same commit.
- It also lists the canonical settings and the values that must stay synchronized (e.g. window rounding ↔ DMS `radiusStrength`). When changing one, update its consumers or document the exception.
- Never hardcode theme colors: read them from the generated config at runtime.

## Architecture

| Dir                   | Symlinked to                   | Notes                                              |
| --------------------- | ------------------------------ | -------------------------------------------------- |
| `hypr/`               | `~/.config/hypr`               | Main compositor config; entrypoint `hyprland.conf` |
| `shell/`              | `~/.bashrc`, `~/.config/zsh/.zshrc` + `.zprofile` (also `~/.zprofile`) | Shell configs; `.zprofile` autostarts Hyprland on tty1 |
| `alacritty/`          | `~/.config/alacritty`          | Imports `dank-theme.toml`                          |
| `foot/`               | `~/.config/foot`               | Imports `dank-colors.ini`                          |
| `kitty/`              | `~/.config/kitty`              | Kitty config; `dank-*.conf` are generated          |
| `thunar/`             | `~/.config/Thunar`             | File manager bindings                              |
| `xdg-desktop-portal/` | `~/.config/xdg-desktop-portal` | Wayland portal config                              |
| `DankMaterialShell/`  | `~/.config/DankMaterialShell`  | Active shell/panel system                          |
| `Wallpapers/`         | `~/Documents/Wallpapers`       | Local-only (gitignored); installers bootstrap it via `fetch_wallpapers.sh` if empty |

## Keypoints

- **DankMaterialShell (DMS)** is the active panel/shell system. Settings in `DankMaterialShell/settings.json`. `hypr/hyprland.lua` loads DMS fragments for outputs, windowrules, colors, layout, cursor and input; `dms.binds` is intentionally omitted (keybindings live in `hypr/modules/keybindings.lua`).
- **`hypr/scheme/current.conf`** is **generated** (by matugen) and gitignored — sourced first by `hyprland.conf`. Agent must not edit it.
- **`.gitignore`** covers generated color files: `hypr/scheme`, `mako/colors`, `wofi/colors.css`, `waybar/colors.css`, `.config/`.
- **`hyprland.conf`** sources: `scheme/current.conf`, `modules/*.conf`, `dms/*.conf`.
- **Monitor:** DP-2 at 2560x1440@144Hz. Master layout, mfact 0.70.
- **Terminal:** alacritty (primary), foot (secondary). Both use Nerd Fonts.
- **Shell:** zsh with starship prompt, fzf, zsh-autosuggestions (auto-cloned on first run).
- **Color system:** matugen (Material You) via DMS templates. Old `set_wallpaper.sh` uses pywal (legacy pipeline).

## Scripts (`hypr/scripts/`)

- `set_wallpaper.sh` — cycles wallpapers via pywal (legacy). Reads from `~/Documents/Wallpapers/`.
- `brightness.sh` — external monitor brightness via `ddcutil` (requires `sudo`). Args: `up`/`down`.
- `screen_recorder.sh` — toggles wf-recorder with slurp region select. Has 300s auto-stop fallback.

## Keybindings (notable)

- `SUPER + D` — DMS island launcher
- `SUPER + SHIFT + D` — DMS floating launcher (spotlight)
- `SUPER + W` — DMS island wallpaper picker
- `SUPER + C` — DMS island control center
- `SUPER + SHIFT + P` — DMS power menu
- `SUPER + hjkl` — focus Vim-style
- `SUPER + S` — toggle scratchpad
- `CTRL + SHIFT + T` — open terminal
- `SUPER + Z` — neovide
- `SUPER + E` — thunar
- `CTRL + ALT + S` — region screenshot (hyprshot)
- `CTRL + ALT + SHIFT + R` — screen record toggle
- `SUPER + V` — toggle float, `SUPER + F` — fullscreen, `SUPER + X` — kill

## Environment

Wayland-native stack: `GDK_BACKEND=wayland,x11`, `QT_QPA_PLATFORM=wayland`, `OZONE_PLATFORM=wayland`. Cursor: `breeze_cursors` 18px (from `breeze-qt6` on Void / `breeze-cursors` on Arch), selected in DMS.
