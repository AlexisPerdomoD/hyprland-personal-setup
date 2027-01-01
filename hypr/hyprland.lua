-- GLOBAL COMMANDS -------------------------------------------------------------
TERM_CMD = 'alacritty'
FANCY_TERM_CMD = 'kitty'
FILE_MANAGER_CMD = 'thunar'
MAIN_EDITOR_CMD = 'neovide'
MENU_CMD = 'killall wofi; wofi --show drun --prompt Search --height 16% --width 20%   --insensitive # --allow-images'
SCREEN_SHOT_CMD = 'hyprshot -m region -o ~/Pictures/Screenshots'
SCREEN_RECORDER_CMD = '~/.config/hypr/scripts/screen_recorder.sh'

-- STARTUP ---------------------------------------------------------------------
hl.on('hyprland.start', function()
    hl.exec_cmd 'dms run'
    hl.exec_cmd 'python3 ~/.config/hypr/scripts/workspace_osd.py'
    hl.exec_cmd '~/.config/hypr/scripts/pipewire_startup.sh'
    hl.exec_cmd 'ln -s $XDG_RUNTIME_DIR/hypr /tmp/hypr &'
    hl.exec_cmd 'dbus-update-activation-environment --systemd WAYLAND_DISPLAY DISPLAY XDG_CURRENT_DESKTOP XDG_SESSION_TYPE XDG_SESSION_DESKTOP GDK_BACKEND QT_QPA_PLATFORM SDL_VIDEODRIVER _JAVA_AWT_WM_NONREPARENTING QT_QPA_PLATFORMTHEME'

    hl.env('XDG_CURRENT_DESKTOP', 'Hyprland')
    hl.env('XDG_SESSION_TYPE', 'wayland')
    hl.env('XDG_SESSION_DESKTOP', 'Hyprland')
    hl.env('GDK_BACKEND', 'wayland,x11')
    hl.env('QT_QPA_PLATFORM', 'wayland')
    hl.env('OZONE_PLATFORM', 'wayland')
    hl.env('SDL_VIDEODRIVER', 'wayland')
    hl.env('_JAVA_AWT_WM_NONREPARENTING', 1)
    hl.env('QT_QPA_PLATFORMTHEME', 'qt5ct')
    -- hl.env('HYPRCURSOR_THEME', 'breeze_cursors')
    -- hl.env('XCURSOR_SIZE', 18)
    -- hl.env('HYPRCURSOR_SIZE', 18)
    hl.env('ELECTRON_OZONE_PLATFORM_HINT', 'auto')
end)

-- GENERAL ---------------------------------------------------------------------
hl.monitor {
    output = '',
    mode = 'preferred',
    position = 'auto',
    scale = 'auto',
}

hl.config {
    general = {
        resize_on_border = true,
        allow_tearing = false,
        layout = 'master',
    },

    master = {
        new_status = 'inherit',
        orientation = 'right',
        mfact = 0.70,
    },

    misc = {
        disable_hyprland_logo = false,
        font_family = 'Terminess Nerd Font',
        on_focus_under_fullscreen = 1,
        focus_on_activate = true,
        vrr = 2,
    },

    input = {
        repeat_delay = 110,
        repeat_rate = 180,
        accel_profile = 'adaptive',
        kb_layout = 'us',
        follow_mouse = 1,
        sensitivity = 0.7,
        touchpad = {
            natural_scroll = true,
        },
    },

    cursor = {
        inactive_timeout = 20,
        hide_on_key_press = true,
    },

    gestures = {
        workspace_swipe_touch = true,
        workspace_swipe_distance = 300,
        workspace_swipe_cancel_ratio = 0.5,
        workspace_swipe_min_speed_to_force = 20,
        workspace_swipe_direction_lock = true,
    },
}

-- MODULES ---------------------------------------------------------------------
require 'modules.animations'
require 'modules.decorations'
require 'modules.keybindings'
require 'modules.windowrules'

-- DMS OVERRIDES ----------------------------------------------------------------
pcall(require, 'dms.outputs')
pcall(require, 'dms.windowrules')
pcall(require, 'dms.colors')
pcall(require, 'dms.layout')
pcall(require, 'dms.cursor')
pcall(require, 'dms.input')

-- BORDER OVERRIDES -------------------------------------------------------------
-- Loaded after DMS colors. The active border keeps the generated theme color;
-- only the inactive one is softened so it stops competing for attention.
local function first_color(value)
    if type(value) == 'table' then
        local colors = value.colors or value
        return colors[1]
    end
    return value
end

local function with_alpha(value, alpha)
    local color = first_color(value)
    local hex
    if type(color) == 'number' then
        hex = string.format('%08x', color)
    elseif type(color) == 'string' then
        hex = color:match '0x(%x+)' or color:match 'rgba?%((%x+)%)' or color:match '^#?(%x+)$'
    end
    if not hex then
        return nil
    end
    local rgb = #hex == 8 and hex:sub(3) or hex
    if #rgb ~= 6 then
        return nil
    end
    return string.format('rgba(%s%02x)', rgb, math.floor(alpha * 255 + 0.5))
end

-- Shared helper: read a role from the live DMS palette (respecting mode).
local function palette_hex(role)
    local file = io.open(os.getenv 'HOME' .. '/.cache/dms/dms-colors.json', 'r')
    if not file then
        return nil
    end
    local data = file:read '*a'
    file:close()
    local mode = data:match '"mode"%s*:%s*"([^"]+)"' or 'dark'
    local colors_start = data:find '"colors"%s*:' or 1
    local palette = data:match('"' .. mode .. '"%s*:%s*{(.-)}', colors_start)
    if not palette then
        return nil
    end
    return palette:match('"' .. role .. '"%s*:%s*"#(%x+)"')
end

-- Inactive border: subtle 2-stop gradient, angle synced with borderangle (speed 80).
local function tinted_hex(hex, alpha)
    if not hex then
        return nil
    end
    return 'rgba(' .. hex .. string.format('%02x', math.floor(alpha * 255 + 0.5)) .. ')'
end

local inactive_a = tinted_hex(palette_hex 'primary', 0.30)
local inactive_b = tinted_hex(palette_hex 'tertiary', 0.30)
if inactive_a and inactive_b then
    hl.config {
        general = {
            col = {
                inactive_border = { colors = { inactive_a, inactive_b }, angle = 0 },
            },
        },
    }
else
    local softened_inactive = with_alpha(hl.get_config 'general.col.inactive_border', 0.30)
    if softened_inactive then
        hl.config { general = { col = { inactive_border = softened_inactive } } }
    end
end

-- Active border: slow rotating gradient read from the live DMS palette.

local function dank_hex(key)
    local file = io.open(os.getenv 'HOME' .. '/.cache/dms/dms-colors.json', 'r')
    if not file then
        return nil
    end
    local data = file:read '*a'
    file:close()
    local mode = data:match '"mode"%s*:%s*"([^"]+)"' or 'dark'
    local entry = data:match('"' .. key .. '"%s*:%s*{([^}]*)}') or ''
    return entry:match('"' .. mode .. '"%s*:%s*"#(%x+)"')
end

local border_from = palette_hex 'primary'
local border_mid = dank_hex 'color1' or palette_hex 'secondary'
local border_to = palette_hex 'tertiary' or border_from
if border_from and border_mid then
    hl.config {
        general = {
            col = {
                active_border = {
                    colors = {
                        'rgba(' .. border_from .. 'ff)',
                        'rgba(' .. border_mid .. 'ff)',
                        'rgba(' .. border_to .. 'ff)',
                    },
                    angle = 0,
                },
            },
        },
    }
end
