hl.config {
    decoration = {
        rounding = 2,
        active_opacity = 1,
        inactive_opacity = 1,
        dim_inactive = true,
        dim_strength = 0.06,
        dim_special = 0.40,
        blur = {
            enabled = true,
            xray = false,
            special = false,
            ignore_opacity = true,
            new_optimizations = true,
            popups = true,
            input_methods = true,
            size = 10,
            passes = 5,
            contrast = 0.85,
            vibrancy = 0.80,
            vibrancy_darkness = 0.80,
        },
        shadow = {
            enabled = false,
            range = 6,
        },
        glow = {
            enabled = false,
            range = 10,
            render_power = 3,
        },
    },
}
