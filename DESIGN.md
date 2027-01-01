# DESIGN.md — Bitácora de look & feel

Pseudo design system de este setup. Registra las decisiones visuales y las
settings canónicas que deben mantenerse sincronizadas entre Hyprland y
DankMaterialShell (DMS).

## Regla

- **Todo cambio de look & feel se documenta aquí en el mismo commit** que lo
  aplica: qué cambió, con qué valores, en qué archivos y por qué.
- Si un valor está sincronizado con otro (ver [Sincronización](#sincronización)),
  se actualizan todos sus consumidores o se justifica la excepción en la entrada.
- Los valores que vienen de tema/matugen **no se hardcodean**: se leen de la
  config generada en runtime.
- Este archivo no duplica la config: describe la intención y apunta a la fuente.

## Fuentes de verdad

| Aspecto                     | Fuente                                                 | Clave / archivo                                                    | Valor actual                    |
| --------------------------- | ------------------------------------------------------ | ------------------------------------------------------------------ | ------------------------------- |
| Radio de ventanas Hyprland  | `DankMaterialShell/settings.json`                      | `hyprlandLayoutRadiusOverride` → `hypr/dms/layout.lua`             | `8`                             |
| Fuerza de radios DMS        | `DankMaterialShell/settings.json`                      | `radiusStrength`                                                   | `25`                            |
| Borde de ventanas           | `DankMaterialShell/settings.json`                      | `hyprlandLayoutBorderSize` → `hypr/dms/layout.lua`                 | `3`                             |
| Gaps                        | `DankMaterialShell/settings.json`                      | `hyprlandLayoutGapsOverride`                                       | `4`                             |
| Color de bordes             | `hypr/hyprland.lua` + `~/.cache/dms/dms-colors.json`    | `general.col.active_border` / `inactive_border`                    | gradiente dinámico / α `0.25`   |
| Giro del borde activo       | `hypr/modules/animations.lua`                          | `borderangle`                                                      | `speed 80`, `borderFlow`, `loop` |
| Atenuado del borde inactivo | `hypr/hyprland.lua`                                    | bloque `BORDER OVERRIDES`                                          | gradiente `primary`/`tertiary`, alpha `0.30` |
| Glow de ventanas            | `hypr/modules/decorations.lua`                         | `decoration.glow`                                                  | desactivado                     |
| Blur de ventanas            | `hypr/modules/decorations.lua` + `hypr/dms/layout.lua` | `decoration.blur`                                                  | `passes = 2` (DMS), `size = 10` |
| Opacidad isla               | `DankMaterialShell/settings.json`                      | `barConfigs[0].transparency`                                       | `0.7`                           |
| Opacidad widgets barra      | `DankMaterialShell/settings.json`                      | `barConfigs[0].widgetTransparency`                                 | `0.7`                           |
| Superficie isla/widgets     | `DankMaterialShell/settings.json`                      | `islandPalette`, `surfaceColor`, `widgetBackgroundColor`           | `default`, `sc`, `sc`           |
| Fondo de la barra           | `DankMaterialShell/settings.json`                      | `barConfigs[0].noBackground`                                       | `false`                         |
| Opacidad popups             | `DankMaterialShell/settings.json`                      | `popupTransparency`                                                | `0.7`                           |
| Opacidad ventanas flotantes | `DankMaterialShell/settings.json`                      | `floatingWindowTransparency`                                       | `0.7`                           |
| Blur de superficies DMS     | `DankMaterialShell/settings.json`                      | `blurEnabled`                                                      | `true`                          |
| Movimiento DMS              | `DankMaterialShell/settings.json`                      | `motionDuration`, `reduceMotion`                                   | `0`, `false`                    |
| Reserva de la isla          | `DankMaterialShell/settings.json`                      | `barConfigs[0].islandReserveThickness`                             | `30`                            |
| Altura isla compacta        | `DankMaterialShell/settings.json`                      | `barConfigs[0].islandCompactThickness`                             | `22`                            |
| Inset de la barra           | `DankMaterialShell/settings.json`                      | `barConfigs[0].barInsetPadding`                                    | `4`                             |
| Opacidad kitty              | `kitty/kitty.conf`                                     | `background_opacity`                                               | `0.88`                          |
| OSD de workspace            | `hypr/scripts/workspace_osd.py`                        | píldora superior centrada                                          | ver script                      |
| Colores del OSD             | `~/.cache/dms/dms-colors.json`                         | roles `primary`, `surface_container`, `on_surface`, … según `mode` | dinámico                        |
| Radio del OSD               | `DankMaterialShell/settings.json`                      | `radiusStrength` / `fixedRadius`                                   | `8`                             |
| Cursor (tema y tamaño)      | `DankMaterialShell/settings.json`                      | `cursorSettings.theme` / `cursorSettings.size` → `hypr/dms/cursor.lua` | `breeze_cursors`, `18`      |

Los archivos `hypr/dms/*.lua` son **generados** por DMS (gitignored): no editarlos
a mano. Se cambian desde `DankMaterialShell/settings.json`.

`hypr/hyprland.lua` carga los fragments `dms.outputs`, `dms.windowrules`,
`dms.colors`, `dms.layout`, `dms.cursor` y `dms.input`. `dms.binds` /
`dms.binds-user` **se omiten a propósito**: los atajos viven en
`hypr/modules/keybindings.lua`, así que los atajos globales de DMS no se aplican
(es lo que reporta `dms doctor`).

## Sincronización

### Radio de esquinas

Hyprland y DMS usan escalas distintas, pero deben coincidir visualmente:

- Ventanas Hyprland: `decoration.rounding = hyprlandLayoutRadiusOverride`.
- DMS: `scale = radiusStrength / 50` sobre una base Material
  (`xxs 2, xs 4, s 8, m 12, L 16, L+ 20, XL 28, XL+ 32, XXL 48`).
- Regla: **`rounding = cornerRadiusL = 16 × (radiusStrength / 50)`**
  → `radiusStrength = 50 × rounding / 16`.
- Valores actuales: `rounding = 8`, `radiusStrength = 25` (= 50 × 8 / 16). ✔

### Opacidades

- Superficies equivalentes comparten opacidad: isla, widgets, popups y ventanas
  flotantes = **0.7**.
- Para que una opacidad propia se respete, `followInterfaceStyle` y
  `widgetFollowInterfaceStyle` deben estar en `false`.
- Al bajar la opacidad, mantener `blurEnabled = true` para el efecto esmerilado.

### Radios fuera de DMS

- El OSD de workspace (GTK, `hypr/scripts/workspace_osd.py`) también sigue el
  token: `radius = 16 × (radiusStrength / 50)` (o `fixedRadius` si
  `radiusMode = fixed`), con tope visual de la mitad de la altura.
- Con `radiusStrength = 25` → **8 px**, igual que ventanas y widgets DMS.

### Alineación de la barra con los gaps

- `barConfigs[0].spacing = 4` = `gaps_in = 4` (separación entre pills).
- `barConfigs[0].barInsetPadding = 4` = `gaps_out = 4` (margen al borde del monitor).
- `barConfigs[0].islandReserveThickness = 30` deja el mismo espacio (4 px) entre
  ventana y barra que entre barra y borde: `reserva = 2 × barInsetPadding +
  altura isla − gaps_out`.
- `barConfigs[0].islandCompactThickness = 22` da 26 px de altura a la isla en
  standby frente a los 24 px fijos de las pills: 1 px por lado, centradas.
  Es el mínimo alcanzable desde settings (`islandHomeCompactTight` las deja
  demasiado bajas); para igualdad exacta habría que parchear el QML de DMS.

### Colores

- Nunca hardcodear un color del tema. Ejemplo aplicado: el borde inactivo se
  atenúa leyendo el color generado con `hl.get_config()` en `hypr/hyprland.lua`.
- El borde inactivo es un gradiente sutil de 2 paradas (`primary` → `tertiary`
  al 30%), compartiendo los extremos del gradiente activo; `dim_strength = 0.06`.
  `borderangle loop` solo rota el borde activo, así que el inactivo permanece
  estático en `angle = 0` (a propósito: más calma y menos renders).
- El borde activo es un gradiente de 3 paradas (`primary`, `color1` de `dank16`,
  `tertiary`) leído de `~/.cache/dms/dms-colors.json` según `mode`, aplicado
  después de `dms.colors` para sobrevivir a cambios de wallpaper. `borderangle`
  lo rota en `loop` a `speed 80` (~8 s por vuelta). Notas: `loop` obliga a
  renderizar continuamente, y solo arranca en ventanas nuevas tras activarlo.
- El OSD lee la paleta viva de `~/.cache/dms/dms-colors.json` (respetando
  `mode`), con `hypr/scheme/current.conf` solo como fallback.
- Si un color debe derivarse del tema, hazlo en runtime y tolera formatos
  (`rgb(rrggbb)`, `rgba(rrggbbaa)`, número ARGB o tabla de gradiente).

## Bitácora

| Fecha      | Cambio                                                                              | Valores clave                                          | Archivos                                                                               |
| ---------- | ----------------------------------------------------------------------------------- | ------------------------------------------------------ | -------------------------------------------------------------------------------------- |
| 2026-12-14 | Transiciones de workspace en vertical, popin de ventanas y fades de popups          | `slidefadevert`, `factor 0.2`, `animationDuration 190` | `hypr/modules/animations.lua`, `DankMaterialShell/settings.json`                       |
| 2026-12-14 | OSD de workspace (píldora + dots, scratchpad, `SUPER+SPACE`) y fix de click-through | overlay superior centrado, 900 ms                      | `hypr/scripts/workspace_osd.py`, `hypr/hyprland.lua`, `hypr/modules/keybindings.lua`   |
| 2026-12-14 | Se quitó el workspace switcher de la barra DMS                                      | —                                                      | `DankMaterialShell/settings.json`                                                      |
| 2026-12-22 | Config de kitty versionada                                                          | `background_opacity 0.88`                              | `kitty/kitty.conf`, `install.sh`                                                       |
| 2026-12-22 | Ajuste de bordes de ventana                                                         | borde `3`, radio `8`, inactivo al 25%, glow apagado    | `DankMaterialShell/settings.json`, `hypr/hyprland.lua`, `hypr/modules/decorations.lua` |
| 2026-12-22 | Isla translúcida con blur                                                           | isla `0.7`, `radiusStrength 25`                        | `DankMaterialShell/settings.json`                                                      |
| 2026-12-22 | Superficies de widgets alineadas con la isla                                        | widgets `0.7`, `noBackground false`, `sc`              | `DankMaterialShell/settings.json`                                                      |
| 2026-12-22 | Popups y ventanas flotantes translúcidas                                            | `0.7`                                                  | `DankMaterialShell/settings.json`                                                      |
| 2026-12-22 | OSD de workspace alineado al tema y al token de radio                               | colores desde `dms-colors.json`, radio `8`             | `hypr/scripts/workspace_osd.py`, `DESIGN.md`                                           |
| 2026-12-24 | Alineación de isla y pills con los gaps de ventanas                                  | `islandCompactThickness 22`, `barInsetPadding 4`, `islandReserveThickness 30` | `DankMaterialShell/settings.json`, `DESIGN.md`                         |
| 2026-12-24 | Borde activo con gradiente giratorio del tema                                        | 3 paradas desde `dms-colors.json`, `borderangle speed 80` | `hypr/hyprland.lua`, `hypr/modules/animations.lua`, `DESIGN.md`         |
| 2026-12-24 | Borde inactivo más legible                                                           | `on_surface_variant` al `0.40`, `dim_strength 0.06`       | `hypr/hyprland.lua`, `hypr/modules/decorations.lua`, `DESIGN.md`        |
| 2026-12-26 | Gradiente sutil en el borde inactivo                                                 | `primary`/`tertiary` al `0.30`, estático                  | `hypr/hyprland.lua`, `DESIGN.md`                                        |
| 2027-01-01 | Cursor triangular desde repos oficiales (XBPS/pacman), sin AUR ni tarballs          | `breeze_cursors` `16 px` (`breeze-qt6` / `breeze-cursors`); `yay` retirado del instalador de Arch | `void_install.sh`, `install_arch.sh`, `DankMaterialShell/settings.json`, `AGENTS.md`, `KNOWLEDGE.md`, `DESIGN.md` |
| 2027-01-01 | Alineación del tamaño de cursor y carga de `dms.input`                              | `18 px` (tamaño nativo de `breeze_cursors`); `dms.binds` omitido a propósito | `DankMaterialShell/settings.json`, `hypr/hyprland.lua`, `AGENTS.md`, `DESIGN.md` |

## Pendientes / notas

- `hypr/scheme/current.conf` es la fuente de colores del OSD, pero puede quedar
  desactualizado frente a `hypr/dms/colors.lua` (regenerado por DMS). Si el OSD
  no coincide con el tema, revisar primero ese archivo.
- `AGENTS.md` aún menciona `hyprland.conf` y scripts ya retirados; pendiente de
  limpieza aparte.
