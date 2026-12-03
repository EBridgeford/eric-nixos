-- Hyprland >= 0.57 Lua config. Appended to the generated ~/.config/hypr/hyprland.lua.
-- API reference: https://wiki.hypr.land/Configuring/  (binds, dispatchers, monitors)
--
-- systemd session target is handled by home-manager (wayland.windowManager.hyprland.
-- systemd.enable); the hl.on("hyprland.start") hook it adds imports our env and
-- starts hyprland-session.target, which is what brings up waybar/hypridle/etc.

local mod = "SUPER"
local terminal = "ghostty"
local browser = "firefox"
local launcher = "fuzzel"
local powermenu = "powermenu"

-- Monitors: any output, preferred mode, auto placement, automatic scale.
-- Add per-output lines as needed (scale is parsed as a string):
--   hl.monitor({ output = "DP-1", mode = "2560x1440@144", position = "0x0", scale = "1" })
hl.monitor({ output = "", mode = "preferred", position = "auto", scale = "auto" })

hl.env("XCURSOR_SIZE", "24")
hl.env("HYPRCURSOR_SIZE", "24")
-- GUI apps launched by Hyprland (editors, git GUIs) need the gcr ssh-agent
-- socket too; Hyprland is started by greetd, not by systemd, so it does not
-- inherit the user-manager env that gcr-ssh-agent sets.
hl.env("SSH_AUTH_SOCK", (os.getenv("XDG_RUNTIME_DIR") or "") .. "/gcr/ssh")

hl.config({
  general = {
    gaps_in = 4,
    gaps_out = 8,
    border_size = 2,
  },
  decoration = {
    rounding = 6,
    -- Blur/shadow/dim cost some GPU time; if the nvidia host drops frames,
    -- set blur.enabled and dim_inactive to false (or drop this block).
    blur = {
      enabled = true,
      size = 8,
      passes = 3,
      new_optimizations = true,
    },
    shadow = {
      enabled = true,
      range = 12,
      render_power = 3,
    },
    dim_inactive = true,
    dim_strength = 0.05,
  },
  input = {
    kb_layout = "us",
    follow_mouse = 1,
    repeat_delay = 300,
    repeat_rate = 40,
  },
  misc = {
    disable_hyprland_logo = true,
    force_default_wallpaper = 0,
  },
  -- NVIDIA only, if the cursor flickers/disappears:
  -- cursor = { no_hardware_cursors = true },
})

-- Window rules (https://wiki.hypr.land/configuring/core/rules/)
-- Float and center common dialogs and utility windows.
hl.window_rule({
  name = "float-dialogs",
  match = {
    class = [[^(org\.pulseaudio\.pavucontrol|pavucontrol|\.blueman-manager-wrapped|blueman-manager|nm-connection-editor|org\.gnome\.seahorse\.Application)$]],
  },
  float = true,
  center = true,
  size = "900 600",
})

hl.window_rule({
  name = "file-dialogs",
  match = {
    title = [[^(Open File|Open Files|Save File|Save As|Open Folder|Select a File|File Upload.*|Choose Files)$]],
  },
  float = true,
  center = true,
})

-- Do not blank/lock while a fullscreen video or game is up.
hl.window_rule({
  name = "idle-inhibit-fullscreen",
  match = { class = ".*" },
  idle_inhibit = "fullscreen",
})

-- Ignore maximize requests from all apps.
hl.window_rule({
  name = "suppress-maximize-events",
  match = { class = ".*" },
  suppress_event = "maximize",
})

-- Fix some dragging issues with XWayland.
hl.window_rule({
  name = "fix-xwayland-drags",
  match = {
    class = "^$",
    title = "^$",
    xwayland = true,
    float = true,
    fullscreen = false,
    pin = false,
  },
  no_focus = true,
})

-- Apps
hl.bind(mod .. " + RETURN", hl.dsp.exec_cmd(terminal))
hl.bind(mod .. " + B", hl.dsp.exec_cmd(browser))
hl.bind(mod .. " + SPACE", hl.dsp.exec_cmd(launcher))
hl.bind(mod .. " + E", hl.dsp.exec_cmd("nautilus"))

-- Windows
-- SUPER+Q is deliberately unbound (it used to close windows); close is SUPER+W.
hl.bind(mod .. " + W", hl.dsp.window.close())
hl.bind(mod .. " + F", hl.dsp.window.fullscreen())
hl.bind(mod .. " + SHIFT + F", hl.dsp.window.float())
hl.bind(mod .. " + P", hl.dsp.window.pin())
hl.bind(mod .. " + T", hl.dsp.layout("togglesplit")) -- dwindle only

-- Alt-Tab: cycle focus forward/back, Alt+` jumps to the last focused window.
hl.bind("ALT + TAB", hl.dsp.window.cycle_next())
hl.bind("ALT + SHIFT + TAB", hl.dsp.window.cycle_next({ next = false }))
hl.bind("ALT + GRAVE", hl.dsp.focus({ last = true }))

-- Clipboard: macOS-style copy/paste in any app.
-- Ctrl/Shift+Insert are the CUA clipboard keys that GTK, Firefox and Chromium/Electron
-- honor, and unlike Ctrl+C they don't send SIGINT in terminals. Ghostty's Shift+Insert is
-- remapped to paste the clipboard in modules/programs/terminal.nix.
hl.bind(mod .. " + C", hl.dsp.send_shortcut({ mods = "CTRL", key = "Insert" }))
hl.bind(mod .. " + V", hl.dsp.send_shortcut({ mods = "SHIFT", key = "Insert" }))
hl.bind(mod .. " + SHIFT + V", hl.dsp.exec_cmd("cliphist list | fuzzel --dmenu | cliphist decode | wl-copy"))

-- Scratchpad (special workspace "magic")
hl.bind(mod .. " + S", hl.dsp.workspace.toggle_special("magic"))
hl.bind(mod .. " + SHIFT + S", hl.dsp.window.move({ workspace = "special:magic" }))

-- Session: SUPER+SHIFT+E opens the fuzzel power menu; the full combo exits (emergency)
hl.bind(mod .. " + SHIFT + E", hl.dsp.exec_cmd(powermenu))
hl.bind(mod .. " + SHIFT + CTRL + E", hl.dsp.exit())
hl.bind(mod .. " + ESCAPE", hl.dsp.exec_cmd("loginctl lock-session"))

-- Screenshots (hyprshot): PRINT selects a region and annotates it in satty
-- (output-filename in satty's config saves a copy), SHIFT+PRINT sends the region
-- straight to the clipboard, SUPER+PRINT saves a whole monitor.
hl.bind("PRINT", hl.dsp.exec_cmd("hyprshot -m region --raw | satty --filename -"))
hl.bind("SHIFT + PRINT", hl.dsp.exec_cmd("hyprshot -m region --clipboard-only"))
hl.bind(mod .. " + PRINT", hl.dsp.exec_cmd("hyprshot -m output -o ~/Pictures/Screenshots"))

-- Notifications (swaync): toggle panel / do-not-disturb
hl.bind(mod .. " + N", hl.dsp.exec_cmd("swaync-client -t -sw"))
hl.bind(mod .. " + SHIFT + N", hl.dsp.exec_cmd("swaync-client -d -sw"))

-- Capture: screen recording toggle, color picker, emoji picker
hl.bind(mod .. " + SHIFT + R", hl.dsp.exec_cmd("record-screen"))
hl.bind(mod .. " + SHIFT + C", hl.dsp.exec_cmd("hyprpicker -a"))
hl.bind(mod .. " + PERIOD", hl.dsp.exec_cmd("smile"))

-- Focus / move with vim keys and arrows
local dirs = {
  H = "left", J = "down", K = "up", L = "right",
  LEFT = "left", DOWN = "down", UP = "up", RIGHT = "right",
}
for key, dir in pairs(dirs) do
  hl.bind(mod .. " + " .. key, hl.dsp.focus({ direction = dir }))
  hl.bind(mod .. " + SHIFT + " .. key, hl.dsp.window.move({ direction = dir }))
end

-- Keyboard resize with the same vim keys (relative steps, repeat while held)
local resizes = {
  H = { x = -40, y = 0 },
  J = { x = 0, y = 40 },
  K = { x = 0, y = -40 },
  L = { x = 40, y = 0 },
}
for key, delta in pairs(resizes) do
  hl.bind(mod .. " + CTRL + " .. key, hl.dsp.window.resize({ x = delta.x, y = delta.y, relative = true }), { repeating = true })
end

-- Workspaces 1-9
for i = 1, 9 do
  local ws = tostring(i)
  hl.bind(mod .. " + " .. ws, hl.dsp.focus({ workspace = ws }))
  hl.bind(mod .. " + SHIFT + " .. ws, hl.dsp.window.move({ workspace = ws, follow = false }))
end

-- Mouse: SUPER + LMB drag, SUPER + RMB resize, SUPER + scroll cycles workspaces
hl.bind(mod .. " + mouse:272", hl.dsp.window.drag(), { mouse = true })
hl.bind(mod .. " + mouse:273", hl.dsp.window.resize(), { mouse = true })
hl.bind(mod .. " + mouse_down", hl.dsp.focus({ workspace = "e+1" }))
hl.bind(mod .. " + mouse_up", hl.dsp.focus({ workspace = "e-1" }))

-- Media keys (work on the lock screen too).
-- Volume/brightness repeat while held; mute toggles and playerctl do not.
local mediaRepeating = {
  XF86AudioRaiseVolume = "swayosd-client --output-volume raise",
  XF86AudioLowerVolume = "swayosd-client --output-volume lower",
  XF86MonBrightnessUp = "swayosd-client --brightness raise",
  XF86MonBrightnessDown = "swayosd-client --brightness lower",
}
for key, cmd in pairs(mediaRepeating) do
  hl.bind(key, hl.dsp.exec_cmd(cmd), { locked = true, repeating = true })
end

local media = {
  XF86AudioMute = "swayosd-client --output-volume mute-toggle",
  XF86AudioMicMute = "swayosd-client --input-volume mute-toggle",
  XF86AudioPlay = "playerctl play-pause",
  XF86AudioNext = "playerctl next",
  XF86AudioPrev = "playerctl previous",
}
for key, cmd in pairs(media) do
  hl.bind(key, hl.dsp.exec_cmd(cmd), { locked = true })
end
