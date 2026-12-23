#!/usr/bin/env python3
"""Small on-screen indicator shown when the active Hyprland workspace changes."""

import fcntl
import json
import os
import re
import signal
import socket
import subprocess
import sys
import threading
import time

import gi

gi.require_version("Gtk", "3.0")
gi.require_version("GtkLayerShell", "0.1")
from gi.repository import GLib, Gtk, GtkLayerShell

try:
    import cairo
except ImportError:
    cairo = None

SCHEME_FILE = os.path.expanduser("~/.config/hypr/scheme/current.conf")
DMS_COLORS_FILE = os.path.expanduser("~/.cache/dms/dms-colors.json")
DMS_SETTINGS_FILE = os.path.expanduser("~/.config/DankMaterialShell/settings.json")
HYPRCTL = "hyprctl"
# CSS color name -> role written by DMS/matugen.
DMS_COLOR_ROLES = {
    "surfaceContainer": "surface_container",
    "onSurface": "on_surface",
    "onSurfaceVariant": "on_surface_variant",
    "outlineVariant": "outline_variant",
    "primary": "primary",
}
FALLBACK_RADIUS = 8
TOP_MARGIN = 44
SLIDE_PX = 8
SHOW_MS = 900
FADE_IN_MS = 140
FADE_OUT_MS = 180
BASE_WORKSPACES = 9
MAX_DOTS = 24

FALLBACK_COLORS = {
    "surfaceContainer": "261d20",
    "onSurface": "eedfe2",
    "onSurfaceVariant": "d5c2c7",
    "outlineVariant": "504348",
    "primary": "ffb0d0",
}


def lock_path():
    runtime_dir = os.environ.get("XDG_RUNTIME_DIR", "/tmp")
    return os.path.join(runtime_dir, "workspace-osd.lock")


def acquire_lock():
    lock_file = open(lock_path(), "w")
    try:
        fcntl.flock(lock_file, fcntl.LOCK_EX | fcntl.LOCK_NB)
    except BlockingIOError:
        return None
    lock_file.write(str(os.getpid()))
    lock_file.flush()
    return lock_file


def signal_running_instance():
    try:
        with open(lock_path(), encoding="utf-8") as handle:
            pid = int(handle.read().strip())
        os.kill(pid, signal.SIGUSR1)
        return 0
    except (OSError, ValueError):
        return 1


def load_colors():
    colors = dict(FALLBACK_COLORS)
    try:
        with open(SCHEME_FILE, encoding="utf-8") as handle:
            for raw_line in handle:
                line = raw_line.strip()
                if not line.startswith("$"):
                    continue
                name, sep, value = line[1:].partition("=")
                if not sep:
                    continue
                value = value.strip()
                if re.fullmatch(r"[0-9a-fA-F]{6}", value):
                    colors[name.strip()] = value
    except OSError:
        pass

    # The DMS cache is the live theme; current.conf may be stale.
    try:
        with open(DMS_COLORS_FILE, encoding="utf-8") as handle:
            data = json.load(handle)
        mode = data.get("mode") or "dark"
        palette = (data.get("colors") or {}).get(mode) or {}
        for css_name, role in DMS_COLOR_ROLES.items():
            value = palette.get(role)
            if isinstance(value, str):
                match = re.fullmatch(r"#([0-9a-fA-F]{6})", value.strip())
                if match:
                    colors[css_name] = match.group(1)
    except (OSError, ValueError):
        pass
    return colors


def load_radius():
    try:
        with open(DMS_SETTINGS_FILE, encoding="utf-8") as handle:
            settings = json.load(handle)
    except (OSError, ValueError):
        return FALLBACK_RADIUS

    if settings.get("radiusMode") == "fixed":
        fixed = settings.get("fixedRadius")
        if isinstance(fixed, (int, float)):
            return max(0, int(round(fixed)))

    strength = settings.get("radiusStrength", 50)
    if not isinstance(strength, (int, float)):
        return FALLBACK_RADIUS
    # Same token as the window rounding: cornerRadiusL = 16 * strength / 50.
    return max(0, int(round(16 * strength / 50)))


def rgba(hex_color, alpha=1.0):
    value = hex_color.lstrip("#")
    red, green, blue = (int(value[i : i + 2], 16) for i in (0, 2, 4))
    return f"rgba({red}, {green}, {blue}, {alpha:.2f})"


def build_css(colors, radius=FALLBACK_RADIUS):
    return f"""
    window {{
        background-color: transparent;
    }}
    .osd-outer {{
        padding: 0;
    }}
    .osd-pill {{
        background-color: {rgba(colors['surfaceContainer'], 0.94)};
        border: 1px solid {rgba(colors['primary'], 0.28)};
        border-radius: {radius}px;
        padding: 8px 18px;
    }}
    .osd-title {{
        font-family: "Adwaita Sans", "Cantarell", sans-serif;
        font-size: 9px;
        font-weight: 700;
        color: {rgba(colors['onSurfaceVariant'], 0.85)};
    }}
    .osd-value {{
        font-family: "Adwaita Sans", "Cantarell", sans-serif;
        font-size: 18px;
        font-weight: 700;
        color: {rgba(colors['primary'], 1.0)};
    }}
    .osd-value-special {{
        font-size: 15px;
    }}
    .osd-sep {{
        background-color: {rgba(colors['outlineVariant'], 0.75)};
        min-width: 1px;
        min-height: 16px;
    }}
    .dot {{
        min-width: 6px;
        min-height: 6px;
        border-radius: 999px;
        background-color: {rgba(colors['outlineVariant'], 0.55)};
    }}
    .dot-occupied {{
        background-color: {rgba(colors['onSurfaceVariant'], 0.75)};
    }}
    .dot-active {{
        background-color: {rgba(colors['primary'], 1.0)};
    }}
    """


def read_hypr_json(*args):
    try:
        output = subprocess.check_output(
            [HYPRCTL, "-j", *args], timeout=0.5, stderr=subprocess.DEVNULL
        )
        return json.loads(output)
    except (OSError, subprocess.SubprocessError, ValueError):
        return None


def find_hypr_socket():
    runtime_dir = os.environ.get("XDG_RUNTIME_DIR", f"/run/user/{os.getuid()}")
    signature = os.environ.get("HYPRLAND_INSTANCE_SIGNATURE")
    candidates = []
    if signature:
        candidates.append(os.path.join(runtime_dir, "hypr", signature, ".socket2.sock"))
        candidates.append(os.path.join("/tmp/hypr", signature, ".socket2.sock"))
    for base in (os.path.join(runtime_dir, "hypr"), "/tmp/hypr"):
        try:
            for entry in os.listdir(base):
                candidates.append(os.path.join(base, entry, ".socket2.sock"))
        except OSError:
            pass
    existing = [path for path in candidates if os.path.exists(path)]
    if not existing:
        return None
    return max(existing, key=os.path.getmtime)


class WorkspaceOsd:
    def __init__(self):
        self.opacity = 0.0
        self.offset = SLIDE_PX
        self.animation_source = 0
        self.hide_source = 0
        self.special_workspace = None
        self.visible = False
        self.monitor_width = 0
        self.left_margin = -1

        self.window = Gtk.Window()
        self.window.set_title("workspace-osd")
        self.window.set_decorated(False)
        self.window.set_resizable(False)
        self.window.set_app_paintable(True)
        self.window.set_accept_focus(False)
        self.window.set_focus_on_map(False)

        screen = self.window.get_screen()
        visual = screen.get_rgba_visual()
        if visual and screen.is_composited():
            self.window.set_visual(visual)

        GtkLayerShell.init_for_window(self.window)
        GtkLayerShell.set_namespace(self.window, "workspace-osd")
        GtkLayerShell.set_layer(self.window, GtkLayerShell.Layer.OVERLAY)
        GtkLayerShell.set_anchor(self.window, GtkLayerShell.Edge.TOP, True)
        GtkLayerShell.set_anchor(self.window, GtkLayerShell.Edge.LEFT, True)
        GtkLayerShell.set_margin(self.window, GtkLayerShell.Edge.TOP, TOP_MARGIN)
        GtkLayerShell.set_exclusive_zone(self.window, -1)
        GtkLayerShell.set_keyboard_mode(self.window, GtkLayerShell.KeyboardMode.NONE)

        self.css_provider = Gtk.CssProvider()
        Gtk.StyleContext.add_provider_for_screen(
            screen,
            self.css_provider,
            Gtk.STYLE_PROVIDER_PRIORITY_APPLICATION,
        )

        self.outer = Gtk.Box(orientation=Gtk.Orientation.HORIZONTAL)
        self.outer.set_halign(Gtk.Align.CENTER)
        self.outer.set_valign(Gtk.Align.START)
        self.outer.get_style_context().add_class("osd-outer")

        self.pill = Gtk.Box(orientation=Gtk.Orientation.HORIZONTAL, spacing=10)
        self.pill.set_valign(Gtk.Align.CENTER)
        self.pill.get_style_context().add_class("osd-pill")

        self.title_label = Gtk.Label(label="WORKSPACE")
        self.title_label.set_valign(Gtk.Align.CENTER)
        self.title_label.get_style_context().add_class("osd-title")

        self.value_label = Gtk.Label(label="")
        self.value_label.set_valign(Gtk.Align.CENTER)
        self.value_label.get_style_context().add_class("osd-value")

        self.separator = Gtk.Box()
        self.separator.set_valign(Gtk.Align.CENTER)
        self.separator.get_style_context().add_class("osd-sep")

        self.dots_box = Gtk.Box(orientation=Gtk.Orientation.HORIZONTAL, spacing=5)
        self.dots_box.set_valign(Gtk.Align.CENTER)

        self.pill.pack_start(self.title_label, False, False, 0)
        self.pill.pack_start(self.value_label, False, False, 0)
        self.pill.pack_start(self.separator, False, False, 0)
        self.pill.pack_start(self.dots_box, False, False, 0)

        self.outer.pack_start(self.pill, False, False, 0)
        self.window.add(self.outer)
        self.window.connect("map-event", self._on_map_event)
        self.window.connect("size-allocate", self._on_size_allocate)
        self.window.connect("delete-event", self._on_delete)

        self._update_content(None, "1", False, {"workspaces": [], "ids": set()}, 0)
        self.window.show_all()
        self.window.hide()
        self.outer.set_opacity(0.0)
        self._apply_margin(SLIDE_PX)

    def _on_map_event(self, *_args):
        self._make_click_through()
        return False

    def _on_size_allocate(self, _widget, allocation):
        self._recenter(allocation.width)

    def _recenter(self, width=None):
        if width is None or width <= 1:
            width = self.window.get_allocated_width()
        if width <= 1 or self.monitor_width <= 0:
            return
        left = max(0, (self.monitor_width - width) // 2)
        if left != self.left_margin:
            self.left_margin = left
            GtkLayerShell.set_margin(self.window, GtkLayerShell.Edge.LEFT, left)

    def _current_monitor_width(self):
        monitors = read_hypr_json("monitors") or []
        for monitor in monitors:
            if monitor.get("focused"):
                scale = monitor.get("scale", 1) or 1
                try:
                    return int(round(monitor.get("width", 0) / scale))
                except (TypeError, ValueError):
                    break
        try:
            return int(self.window.get_screen().get_width())
        except (TypeError, ValueError):
            return 0

    def _make_click_through(self):
        gdk_window = self.window.get_window()
        if gdk_window is None:
            return
        try:
            gdk_window.set_pass_through(True)
        except (AttributeError, TypeError):
            pass
        if cairo is not None:
            try:
                gdk_window.input_shape_combine_region(cairo.Region(), 0, 0)
            except (AttributeError, TypeError):
                pass

    def _fit_window(self):
        _, width = self.outer.get_preferred_width()
        _, height = self.outer.get_preferred_height()
        self.window.resize(max(1, width), max(1, height))

    def _refresh_overlay(self):
        self._fit_window()
        self._recenter()
        self._make_click_through()
        return GLib.SOURCE_REMOVE

    def _on_delete(self, *_args):
        Gtk.main_quit()
        return True

    def _apply_margin(self, offset):
        GtkLayerShell.set_margin(
            self.window, GtkLayerShell.Edge.TOP, int(round(TOP_MARGIN + offset))
        )

    def _resolve_workspace(self, ws_id, name, special, workspaces):
        if not special:
            if ws_id is None or ws_id <= 0:
                for workspace in workspaces:
                    if workspace.get("name") == name:
                        ws_id = workspace.get("id")
                        break
            return ws_id, name, False

        if name.startswith("special:"):
            return None, name.partition(":")[2] or name, True
        return None, name, True

    def _update_content(self, ws_id, name, special, occupied, active_id):
        if special:
            self.title_label.hide()
            self.separator.hide()
            self.dots_box.hide()
            self.value_label.get_style_context().add_class("osd-value-special")
            self.value_label.set_text("Especial")
            return

        self.title_label.show()
        self.value_label.get_style_context().remove_class("osd-value-special")
        self.value_label.set_text(str(name))

        numeric_ids = [
            workspace.get("id")
            for workspace in occupied["workspaces"]
            if workspace.get("type", "normal") == "normal"
            and isinstance(workspace.get("id"), int)
            and workspace.get("id", 0) > 0
        ]
        highest = max([active_id or 0, *numeric_ids] or [BASE_WORKSPACES])
        if highest > MAX_DOTS:
            self.separator.hide()
            self.dots_box.hide()
            return

        self.separator.show()
        self.dots_box.show()

        for child in self.dots_box.get_children():
            self.dots_box.remove(child)

        count = max(BASE_WORKSPACES, highest)
        for index in range(1, count + 1):
            dot = Gtk.Box()
            dot.set_valign(Gtk.Align.CENTER)
            context = dot.get_style_context()
            context.add_class("dot")
            if index == active_id:
                context.add_class("dot-active")
                dot.set_size_request(18, 6)
            elif index in occupied["ids"]:
                context.add_class("dot-occupied")
                dot.set_size_request(6, 6)
            else:
                dot.set_size_request(6, 6)
            self.dots_box.pack_start(dot, False, False, 0)
            dot.show()

    def show_active_workspace(self):
        if self.special_workspace:
            self.show_workspace(None, self.special_workspace, True)
            return
        active = read_hypr_json("activeworkspace") or {}
        ws_id = active.get("id")
        name = active.get("name", "")
        special = active.get("type") == "special" or str(name).startswith("special:")
        self.show_workspace(ws_id, name, special)

    def show_workspace(self, ws_id, name, special):
        workspaces = read_hypr_json("workspaces") or []
        occupied = {
            "workspaces": workspaces,
            "ids": {
                workspace.get("id")
                for workspace in workspaces
                if workspace.get("type", "normal") == "normal"
                and workspace.get("windows", 0) > 0
                and isinstance(workspace.get("id"), int)
                and workspace.get("id", 0) > 0
            },
        }
        ws_id, name, special = self._resolve_workspace(
            ws_id, name, special, workspaces
        )
        if ws_id is None and not special:
            active = read_hypr_json("activeworkspace") or {}
            if active:
                ws_id = active.get("id")
                name = active.get("name", name)

        colors = load_colors()
        radius = load_radius()
        css = build_css(colors, radius).encode("utf-8")
        try:
            self.css_provider.load_from_data(css)
        except TypeError:
            self.css_provider.load_from_data(build_css(colors, radius))

        self._update_content(
            ws_id, name, special, occupied, ws_id if isinstance(ws_id, int) else None
        )

        if self.hide_source:
            GLib.source_remove(self.hide_source)
            self.hide_source = 0
        self.hide_source = GLib.timeout_add(SHOW_MS, self._begin_hide)

        if not self.visible:
            self.visible = True
            self.monitor_width = self._current_monitor_width()
            self.left_margin = -1
            self.opacity = 0.0
            self.offset = SLIDE_PX
            self.outer.set_opacity(0.0)
            self._apply_margin(SLIDE_PX)
            self._fit_window()
            self.window.show()
            GLib.idle_add(self._refresh_overlay)
        else:
            self._fit_window()

        if self.opacity < 0.999 or self.offset != 0.0:
            self._start_transition(1.0, 0.0, FADE_IN_MS)
        else:
            self.outer.set_opacity(1.0)

    def _begin_hide(self):
        self.hide_source = 0
        self._start_transition(0.0, -4.0, FADE_OUT_MS)
        return GLib.SOURCE_REMOVE

    def _start_transition(self, target_opacity, target_offset, duration_ms):
        if self.animation_source:
            GLib.source_remove(self.animation_source)
            self.animation_source = 0

        self._anim_from_opacity = self.opacity
        self._anim_to_opacity = target_opacity
        self._anim_from_offset = self.offset
        self._anim_to_offset = target_offset
        self._anim_started = time.monotonic()
        self._anim_duration = max(duration_ms, 1) / 1000.0
        self.animation_source = GLib.timeout_add(16, self._tick_animation)

    def _tick_animation(self):
        progress = min(1.0, (time.monotonic() - self._anim_started) / self._anim_duration)
        eased = 1.0 - (1.0 - progress) ** 3
        self.opacity = self._anim_from_opacity + (
            self._anim_to_opacity - self._anim_from_opacity
        ) * eased
        self.offset = self._anim_from_offset + (
            self._anim_to_offset - self._anim_from_offset
        ) * eased
        self.outer.set_opacity(self.opacity)
        self._apply_margin(self.offset)

        if progress >= 1.0:
            self.animation_source = 0
            if self._anim_to_opacity <= 0.001:
                self.outer.set_opacity(0.0)
                self.opacity = 0.0
                self.offset = SLIDE_PX
                self._apply_margin(SLIDE_PX)
                self.visible = False
                self.window.hide()
            return GLib.SOURCE_REMOVE
        return GLib.SOURCE_CONTINUE


def handle_event(line, osd):
    if line.startswith("workspacev2>>"):
        payload = line.split(">>", 1)[1]
        ws_id_text, sep, name = payload.partition(",")
        if not sep:
            return
        try:
            ws_id = int(ws_id_text)
        except ValueError:
            ws_id = None
        special = name.startswith("special:") or (ws_id is not None and ws_id < 0)
        osd.special_workspace = name if special else None
        GLib.idle_add(osd.show_workspace, ws_id, name, special)
    elif line.startswith("workspace>>"):
        name = line.split(">>", 1)[1]
        special = name.startswith("special:")
        ws_id = None
        if not special:
            try:
                ws_id = int(name)
            except ValueError:
                pass
        osd.special_workspace = name if special else None
        GLib.idle_add(osd.show_workspace, ws_id, name, special)
    elif line.startswith("activespecial"):
        payload = line.split(">>", 1)[1]
        name = payload.split(",", 1)[0]
        if name.startswith("special:"):
            osd.special_workspace = name
            GLib.idle_add(osd.show_workspace, None, name, True)
        else:
            osd.special_workspace = None
            GLib.idle_add(osd.show_workspace, None, "", False)


def listen_events(osd):
    while True:
        sock = None
        try:
            path = find_hypr_socket()
            if not path:
                time.sleep(1)
                continue
            sock = socket.socket(socket.AF_UNIX, socket.SOCK_STREAM)
            sock.connect(path)
            buffer = b""
            while True:
                data = sock.recv(4096)
                if not data:
                    break
                buffer += data
                while b"\n" in buffer:
                    raw_line, buffer = buffer.split(b"\n", 1)
                    handle_event(raw_line.decode("utf-8", "replace"), osd)
        except OSError:
            time.sleep(1)
        finally:
            if sock is not None:
                try:
                    sock.close()
                except OSError:
                    pass


def main():
    if "--show" in sys.argv:
        return signal_running_instance()

    lock_file = acquire_lock()
    if lock_file is None:
        return 0

    osd = WorkspaceOsd()

    def handle_show_request(_signum, _frame):
        GLib.idle_add(osd.show_active_workspace)

    signal.signal(signal.SIGUSR1, handle_show_request)
    thread = threading.Thread(target=listen_events, args=(osd,), daemon=True)
    thread.start()
    Gtk.main()
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
