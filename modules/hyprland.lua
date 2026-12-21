-- Hyprland >= 0.57 config, appended to the generated ~/.config/hypr/hyprland.lua.
-- modules/state-env.nix reads each hl.env("NAME", ...) call below, so keep that form.
local mod = "SUPER"
local terminal = "ghostty"
local browser = "firefox"
local launcher = "fuzzel"
local powermenu = "powermenu"

hl.monitor({ output = "", mode = "preferred", position = "auto", scale = "auto" })

hl.env("XCURSOR_SIZE", "24")
hl.env("HYPRCURSOR_SIZE", "24")
-- greetd skips the user-manager environment, so GUI apps need gcr's ssh-agent socket set here.
hl.env("SSH_AUTH_SOCK", (os.getenv("XDG_RUNTIME_DIR") or "") .. "/gcr/ssh")

hl.config({
  general = { gaps_in = 5, gaps_out = 10, border_size = 2 },
  decoration = {
    rounding = 6,
    blur = { enabled = true, size = 5, passes = 2, new_optimizations = true },
    shadow = { enabled = true, range = 6, render_power = 3 },
    dim_inactive = true,
    dim_strength = 0.05,
  },
  input = { kb_layout = "us", follow_mouse = 1, repeat_delay = 300, repeat_rate = 40 },
  cursor = { hide_on_key_press = true },
  misc = {
    disable_hyprland_logo = true,
    disable_splash_rendering = true,
    disable_scale_notification = true,
    force_default_wallpaper = 0,
  },
  -- NVIDIA only, if the cursor flickers: cursor = { no_hardware_cursors = true },
})

-- Hyprspace (loaded by modules/desktop.nix). Its options exist only once the plugin has loaded,
-- which is after the first config pass; guard the block or that pass fails with "unknown config key".
-- `palette` (base16 hex, no #) is a Lua table generated from stylix and prepended by modules/desktop.nix.
if hl.plugin and hl.plugin.overview then
  hl.config({
    plugin = {
      overview = {
        panelColor = "rgba(" .. palette.base00 .. "b3)",
        panelBorderColor = "rgb(" .. palette.base03 .. ")",
        workspaceActiveBackground = "rgba(" .. palette.base02 .. "80)",
        workspaceInactiveBackground = "rgba(" .. palette.base00 .. "66)",
        workspaceActiveBorder = "rgb(" .. palette.base0D .. ")",
        workspaceInactiveBorder = "rgba(" .. palette.base03 .. "66)",
        workspaceMargin = 16,
        workspaceBorderSize = 2,
        showSpecialWorkspace = true,
        exitOnSwitch = true,
      },
    },
  })
end

-- Motion: short, eased and springy; no overshoot on windows.
hl.curve("easeOutQuint", { type = "bezier", points = { { 0.23, 1 }, { 0.32, 1 } } })
hl.curve("snap", { type = "bezier", points = { { 0.2, 0 }, { 0, 1 } } })
hl.curve("pop", { type = "spring", mass = 1, stiffness = 260, damping = 26 })

hl.animation({ leaf = "global", enabled = true, speed = 10, bezier = "default" })
hl.animation({ leaf = "border", enabled = true, speed = 5, bezier = "easeOutQuint" })
hl.animation({ leaf = "windows", enabled = true, speed = 4.5, spring = "pop" })
hl.animation({ leaf = "windowsIn", enabled = true, speed = 3.5, bezier = "snap", style = "popin 80%" })
hl.animation({ leaf = "windowsOut", enabled = true, speed = 3, bezier = "snap", style = "popin 90%" })
hl.animation({ leaf = "windowsMove", enabled = true, speed = 4, spring = "pop" })
hl.animation({ leaf = "fade", enabled = true, speed = 2.5, bezier = "snap" })
hl.animation({ leaf = "fadeIn", enabled = true, speed = 2.5, bezier = "snap" })
hl.animation({ leaf = "fadeOut", enabled = true, speed = 2, bezier = "snap" })
hl.animation({ leaf = "layers", enabled = true, speed = 3, bezier = "easeOutQuint" })
hl.animation({ leaf = "layersIn", enabled = true, speed = 3, bezier = "easeOutQuint", style = "fade" })
hl.animation({ leaf = "layersOut", enabled = true, speed = 2, bezier = "snap", style = "fade" })
hl.animation({ leaf = "workspaces", enabled = true, speed = 3.5, bezier = "easeOutQuint", style = "slide" })
hl.animation({ leaf = "specialWorkspace", enabled = true, speed = 3.5, bezier = "easeOutQuint", style = "slidevert" })

-- Blur behind the shell; ignore_alpha keeps translucent layer pixels from smearing. The launcher fades, not slides.
hl.layer_rule({ name = "blur-waybar", match = { namespace = "^waybar$" }, blur = true, ignore_alpha = 0.4 })
hl.layer_rule({ name = "blur-launcher", match = { namespace = "^launcher$" }, blur = true, ignore_alpha = 0.4, animation = "fade" })
hl.layer_rule({ name = "blur-swaync-center", match = { namespace = "^swaync-control-center$" }, blur = true, ignore_alpha = 0.4, animation = "fade" })
hl.layer_rule({ name = "blur-swaync-window", match = { namespace = "^swaync-notification-window$" }, blur = true, ignore_alpha = 0.3, animation = "fade" })

-- Float and centre dialogs, portal file choosers and utility windows.
hl.window_rule({ name = "float-dialogs", match = { class = [[^(org\.pulseaudio\.pavucontrol|pavucontrol|com\.github\.wwmm\.pwvucontrol|pwvucontrol|\.blueman-manager-wrapped|blueman-manager|nm-connection-editor|org\.gnome\.seahorse\.Application)$]] }, float = true, center = true, size = "900 600", })

-- Portal file choosers take the class of their portal backend.
hl.window_rule({ name = "float-portals", match = { class = [[^(xdg-desktop-portal-gtk|xdg-desktop-portal-gnome|xdg-desktop-portal-kde|xdg-desktop-portal-hyprland)$]] }, float = true, center = true, size = "900 600", })

hl.window_rule({ name = "file-dialogs", match = { title = [[^(Open File|Open Files|Save File|Save As|Open Folder|Select a File|File Upload.*|Choose Files)$]] }, float = true, center = true, })

-- Picture-in-Picture: small, pinned, aspect kept, parked bottom-right with a 20px inset.
hl.window_rule({ name = "float-pip", match = { title = [[^\(?Picture-in-Picture\)?$]] }, float = true, pin = true, keep_aspect_ratio = true, size = "480 270", move = "monitor_w-500 monitor_h-290", })

-- Video and games skip blur and shadow (GPU cost, banding) and stay opaque.
hl.window_rule({ name = "video-no-blur", match = { class = [[^(mpv|io\.mpv\.mpv)$]] }, no_blur = true, no_shadow = true, opaque = true, })

hl.window_rule({ name = "games-no-blur", match = { class = [[^(steam_app_.*|gamescope)$]] }, no_blur = true, no_shadow = true, opaque = true, })

-- Firefox gets its own workspace without taking focus.
hl.window_rule({ name = "firefox-workspace", match = { class = [[^(firefox|firefox-nightly|Navigator)$]] }, workspace = "2 silent" })

-- No blanking or locking while a fullscreen video or game is up.
hl.window_rule({ name = "idle-inhibit-fullscreen", match = { class = ".*" }, idle_inhibit = "fullscreen" })
hl.window_rule({ name = "suppress-maximize-events", match = { class = ".*" }, suppress_event = "maximize" })
hl.window_rule({ name = "fix-xwayland-drags", match = { class = "^$", title = "^$", xwayland = true, float = true, fullscreen = false, pin = false }, no_focus = true })

-- Every bind carries a description: `hyprctl binds -j` reports it, and the "keybinds" cheatsheet reads that.
local function bind(key, dispatcher, desc, opts)
  opts = opts or {}
  opts.description = desc
  return hl.bind(key, dispatcher, opts)
end

-- Apps
bind(mod .. " + RETURN", hl.dsp.exec_cmd(terminal), "Open terminal")
bind(mod .. " + B", hl.dsp.exec_cmd(browser), "Open browser")
bind(mod .. " + SPACE", hl.dsp.exec_cmd(launcher), "Open launcher")
bind(mod .. " + E", hl.dsp.exec_cmd("nautilus"), "Open file manager")
bind(mod .. " + SLASH", hl.dsp.exec_cmd("keybinds"), "Keybind cheatsheet")

-- Windows. SUPER+Q is deliberately unbound; close is SUPER+W.
bind(mod .. " + W", hl.dsp.window.close(), "Close window")
bind(mod .. " + F", hl.dsp.window.fullscreen(), "Toggle fullscreen")
bind(mod .. " + SHIFT + F", hl.dsp.window.float(), "Toggle floating")
bind(mod .. " + P", hl.dsp.window.pin(), "Pin window")
bind(mod .. " + T", hl.dsp.layout("togglesplit"), "Toggle split (dwindle)")

-- Alt-Tab cycles focus; Alt+GRAVE jumps to the last focused window.
bind("ALT + TAB", hl.dsp.window.cycle_next(), "Focus next window")
bind("ALT + SHIFT + TAB", hl.dsp.window.cycle_next({ next = false }), "Focus previous window")
bind("ALT + GRAVE", hl.dsp.focus({ last = true }), "Focus last window")

-- Ctrl/Shift+Insert are the CUA clipboard keys GTK, Firefox and Electron honour; unlike Ctrl+C they
-- do not send SIGINT in terminals. Ghostty maps Shift+Insert to paste.
bind(mod .. " + C", hl.dsp.send_shortcut({ mods = "CTRL", key = "Insert" }), "Copy")
bind(mod .. " + V", hl.dsp.send_shortcut({ mods = "SHIFT", key = "Insert" }), "Paste")
bind(mod .. " + SHIFT + V", hl.dsp.exec_cmd("clip-menu"), "Clipboard history (with previews)")

-- Scratchpad (special workspace "magic")
bind(mod .. " + S", hl.dsp.workspace.toggle_special("magic"), "Toggle scratchpad")
bind(mod .. " + SHIFT + S", hl.dsp.window.move({ workspace = "special:magic" }), "Move window to scratchpad")

-- Hyprspace overview. Wrapped in a function so the bind still parses before the plugin registers
-- hl.plugin.overview.
bind(mod .. " + TAB", function()
  hl.plugin.overview.toggle()
end, "Toggle workspace overview")

-- Session. SUPER+SHIFT+CTRL+E is the emergency exit that skips the power menu.
bind(mod .. " + SHIFT + E", hl.dsp.exec_cmd(powermenu), "Power menu")
bind(mod .. " + SHIFT + CTRL + E", hl.dsp.exit(), "Exit Hyprland (emergency)")
bind(mod .. " + ESCAPE", hl.dsp.exec_cmd("loginctl lock-session"), "Lock screen")
bind(mod .. " + CTRL + R", hl.dsp.reload_config(), "Reload config")

-- Screenshots (hyprshot): PRINT region to satty, SHIFT+PRINT region to clipboard, SUPER+PRINT monitor.
bind("PRINT", hl.dsp.exec_cmd("hyprshot -m region --raw | satty --filename -"), "Screenshot region (annotate)")
bind("SHIFT + PRINT", hl.dsp.exec_cmd("hyprshot -m region --clipboard-only"), "Screenshot region to clipboard")
bind(mod .. " + PRINT", hl.dsp.exec_cmd("hyprshot -m output -o ~/Pictures/Screenshots"), "Screenshot monitor to file")

-- Notifications (swaync)
bind(mod .. " + N", hl.dsp.exec_cmd("swaync-client -t -sw"), "Toggle notification panel")
bind(mod .. " + SHIFT + N", hl.dsp.exec_cmd("swaync-client -d -sw"), "Toggle do-not-disturb")

-- Capture: screen recording, colour picker, emoji picker
bind(mod .. " + SHIFT + R", hl.dsp.exec_cmd("record-screen"), "Record screen (toggle)")
bind(mod .. " + SHIFT + ALT + R", hl.dsp.exec_cmd("record-screen region"), "Record screen region")
bind(mod .. " + SHIFT + C", hl.dsp.exec_cmd("hyprpicker -a"), "Pick color")
bind(mod .. " + PERIOD", hl.dsp.exec_cmd("smile"), "Emoji picker")

-- Focus and move with vim keys and arrows
local dirs = { H = "left", J = "down", K = "up", L = "right", LEFT = "left", DOWN = "down", UP = "up", RIGHT = "right" }
for key, dir in pairs(dirs) do
  bind(mod .. " + " .. key, hl.dsp.focus({ direction = dir }), "Focus " .. dir)
  bind(mod .. " + SHIFT + " .. key, hl.dsp.window.move({ direction = dir }), "Move window " .. dir)
end

-- Keyboard resize with the vim keys (relative steps, repeats while held)
local resizes = { H = { x = -40, y = 0 }, J = { x = 0, y = 40 }, K = { x = 0, y = -40 }, L = { x = 40, y = 0 } }
for key, delta in pairs(resizes) do
  bind(mod .. " + CTRL + " .. key, hl.dsp.window.resize({ x = delta.x, y = delta.y, relative = true }), "Resize window", { repeating = true })
end

-- Workspaces 1-9
for i = 1, 9 do
  bind(mod .. " + " .. i, hl.dsp.focus({ workspace = tostring(i) }), "Switch to workspace " .. i)
  bind(mod .. " + SHIFT + " .. i, hl.dsp.window.move({ workspace = tostring(i), follow = false }), "Move window to workspace " .. i)
end

-- Mouse: SUPER + LMB drags, SUPER + RMB resizes, SUPER + scroll cycles workspaces
bind(mod .. " + mouse:272", hl.dsp.window.drag(), "Drag window", { mouse = true })
bind(mod .. " + mouse:273", hl.dsp.window.resize(), "Resize window (drag)", { mouse = true })
bind(mod .. " + mouse_down", hl.dsp.focus({ workspace = "e+1" }), "Next workspace")
bind(mod .. " + mouse_up", hl.dsp.focus({ workspace = "e-1" }), "Previous workspace")

-- Media keys work on the lock screen too; volume and brightness repeat while held.
local mediaRepeating = {
  XF86AudioRaiseVolume = { "swayosd-client --output-volume raise", "Volume up" },
  XF86AudioLowerVolume = { "swayosd-client --output-volume lower", "Volume down" },
  XF86MonBrightnessUp = { "swayosd-client --brightness raise", "Brightness up" },
  XF86MonBrightnessDown = { "swayosd-client --brightness lower", "Brightness down" },
}
for key, entry in pairs(mediaRepeating) do
  bind(key, hl.dsp.exec_cmd(entry[1]), entry[2], { locked = true, repeating = true })
end

local media = {
  XF86AudioMute = { "swayosd-client --output-volume mute-toggle", "Mute output" },
  XF86AudioMicMute = { "swayosd-client --input-volume mute-toggle", "Mute microphone" },
  XF86AudioPlay = { "playerctl play-pause", "Play/pause media" },
  XF86AudioNext = { "playerctl next", "Next track" },
  XF86AudioPrev = { "playerctl previous", "Previous track" },
}
for key, entry in pairs(media) do
  bind(key, hl.dsp.exec_cmd(entry[1]), entry[2], { locked = true })
end