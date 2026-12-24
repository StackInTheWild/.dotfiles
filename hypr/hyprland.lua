-- Hyprland config, ported from hyprland.conf (kept beside this file for reference).
-- API reference: /usr/share/hypr/stubs/hl.meta.lua

---- This machine ----
-- machine.lua links to one of the files in machines/. Without it, plain defaults apply.
local found, machine = pcall(require, "machine")
if not found then
    if not tostring(machine):find("module 'machine' not found", 1, true) then error(machine) end
    machine = {}
end
local scale = machine.scale or 1

---- Monitor ----
hl.monitor({ output = "", mode = "preferred", position = "auto", scale = scale })

---- Programs ----
local terminal    = "ghostty"
local fileManager = "nautilus --new-window"
local editor      = "ghostty --class=dev.dotfiles.editor -e nvim"
local menu        = "rofi -show drun -theme ~/Repositories/.dotfiles/rofi/launcher.rasi"

---- Autostart ----
-- systemd restarts these if they crash and stops them at logout.
hl.on("hyprland.start", function()
    hl.exec_cmd("systemctl --user start hyprpaper.service hypridle.service waybar.service")
    hl.exec_cmd("systemd-run --user --collect --unit=volume-osd -p PartOf=graphical-session.target -p Restart=always -p RestartSec=2 ~/.config/hypr/volume-osd.py")
    -- Apps opened at login, each on its own workspace ("silent" = don't switch to it).
    -- Icons for these workspaces are in waybar/config.jsonc.
    hl.exec_cmd(terminal, { workspace = "1 silent" })
    hl.exec_cmd("firefox-developer-edition", { workspace = "2 silent" })
    hl.exec_cmd(editor)  -- placed by the "editor-workspace" rule below
    hl.exec_cmd(fileManager, { workspace = "4 silent" })
end)

---- Environment ----
hl.env("XCURSOR_SIZE", "24")
hl.env("HYPRCURSOR_SIZE", "24")
hl.env("ELECTRON_OZONE_PLATFORM_HINT", "auto")  -- Electron apps draw natively (sharp) instead of through X11
-- X11 apps draw at the screen's real resolution (sharp) instead of being enlarged. They have to
-- scale themselves, so Steam gets the monitor scale.
hl.config({ xwayland = { force_zero_scaling = true } })
hl.env("STEAM_FORCE_DESKTOPUI_SCALING", tostring(scale))
for name, value in pairs(machine.env or {}) do hl.env(name, value) end

---- Look ----
hl.config({
    general = {
        gaps_in = 4,
        gaps_out = 10,
        border_size = 1,
        col = {
            active_border   = "rgba(b4befecc)",
            inactive_border = "rgba(45475a99)",
        },
        resize_on_border = false,
        allow_tearing = false,
        layout = "dwindle",
    },
    decoration = {
        rounding = 10,
        rounding_power = 2,
        active_opacity = 1.0,
        inactive_opacity = 1.0,
        shadow = { enabled = true, range = 18, render_power = 3, color = "rgba(11111b80)" },
        blur = { enabled = true, size = 6, passes = 3, vibrancy = 0.17 },
    },
    animations = { enabled = true },
    dwindle = { preserve_split = true },
    master = { new_status = "master" },
    misc = { force_default_wallpaper = 0, disable_hyprland_logo = true },
    input = {
        kb_layout = "us",
        follow_mouse = 1,
        sensitivity = 0,
        touchpad = { natural_scroll = true },
    },
})

hl.device({ name = "epic-mouse-v1", sensitivity = -0.5 })

-- Three-finger swipe left/right follows your fingers between workspaces
hl.gesture({ fingers = 3, direction = "horizontal", action = "workspace" })
-- Finger travel for one full workspace; lower = shorter swipe (default 300)
hl.config({ gestures = { workspace_swipe_distance = 25 } })

---- Animations ----
hl.curve("easeOutQuint",   { type = "bezier", points = { { 0.23, 1 },    { 0.32, 1 } } })
hl.curve("easeInOutCubic", { type = "bezier", points = { { 0.65, 0.05 }, { 0.36, 1 } } })
hl.curve("linear",         { type = "bezier", points = { { 0, 0 },       { 1, 1 } } })
hl.curve("almostLinear",   { type = "bezier", points = { { 0.5, 0.5 },   { 0.75, 1 } } })
hl.curve("quick",          { type = "bezier", points = { { 0.15, 0 },    { 0.1, 1 } } })

local function anim(leaf, speed, bezier, style)
    hl.animation({ leaf = leaf, enabled = true, speed = speed, bezier = bezier, style = style })
end
anim("global",        10,   "default")
anim("border",        5.39, "easeOutQuint")
anim("windows",       4.79, "easeOutQuint")
anim("windowsIn",     4.1,  "easeOutQuint", "popin 87%")
anim("windowsOut",    1.49, "linear",       "popin 87%")
anim("fadeIn",        1.73, "almostLinear")
anim("fadeOut",       1.46, "almostLinear")
anim("fade",          3.03, "quick")
anim("layers",        3.81, "easeOutQuint")
anim("layersIn",      4,    "easeOutQuint", "fade")
anim("layersOut",     1.5,  "linear",       "fade")
anim("fadeLayersIn",  1.79, "almostLinear")
anim("fadeLayersOut", 1.39, "almostLinear")
anim("workspaces",    1.94, "almostLinear", "fade")
anim("workspacesIn",  1.21, "almostLinear", "fade")
anim("workspacesOut", 1.94, "almostLinear", "fade")

---- Keys ----
local mod = "SUPER + "
local function run(keys, cmd, opts) hl.bind(keys, hl.dsp.exec_cmd(cmd), opts) end

run(mod .. "Return", terminal)
run(mod .. "F", fileManager)
run(mod .. "A", menu)
run(mod .. "SHIFT + B", "firefox-developer-edition --private-window")
-- Wallpaper: W = next, Shift+W = move this one out of the rotation
run(mod .. "W", "~/.config/hypr/wallpaper.sh next")
run(mod .. "SHIFT + W", "~/.config/hypr/wallpaper.sh reject")
hl.bind(mod .. "C", hl.dsp.window.close())
hl.bind(mod .. "M", hl.dsp.exit())
hl.bind(mod .. "V", hl.dsp.window.float({ action = "toggle" }))
hl.bind(mod .. "P", hl.dsp.window.pseudo())
hl.bind(mod .. "J", hl.dsp.layout("togglesplit"))

hl.bind(mod .. "H", hl.dsp.focus({ direction = "left" }))
hl.bind(mod .. "L", hl.dsp.focus({ direction = "right" }))
hl.bind(mod .. "K", hl.dsp.focus({ direction = "up" }))
hl.bind(mod .. "J", hl.dsp.focus({ direction = "down" }))

for i = 1, 10 do
    local key = i % 10
    hl.bind(mod .. key, hl.dsp.focus({ workspace = i }))
    hl.bind(mod .. "SHIFT + " .. key, hl.dsp.window.move({ workspace = i }))
end

hl.bind(mod .. "S", hl.dsp.workspace.toggle_special("magic"))
hl.bind(mod .. "SHIFT + S", hl.dsp.window.move({ workspace = "special:magic" }))
hl.bind(mod .. "mouse_down", hl.dsp.focus({ workspace = "e+1" }))
hl.bind(mod .. "mouse_up", hl.dsp.focus({ workspace = "e-1" }))
hl.bind(mod .. "mouse:272", hl.dsp.window.drag(), { mouse = true })
hl.bind(mod .. "mouse:273", hl.dsp.window.resize(), { mouse = true })

-- Media keys (also work on the lock screen)
local held, once = { locked = true, repeating = true }, { locked = true }
local osd = "; systemctl --user kill -s USR1 --kill-whom=main volume-osd"  -- show the slider even at 0 or 100%
run("XF86AudioRaiseVolume", "wpctl set-mute @DEFAULT_AUDIO_SINK@ 0; wpctl set-volume -l 1 @DEFAULT_AUDIO_SINK@ 5%+" .. osd, held)
run("XF86AudioLowerVolume", "wpctl set-volume @DEFAULT_AUDIO_SINK@ 5%-" .. osd, held)
run("XF86AudioMute", "wpctl set-mute @DEFAULT_AUDIO_SINK@ toggle", once)
run("XF86AudioMicMute", "wpctl set-mute @DEFAULT_AUDIO_SOURCE@ toggle", once)
local brightnessOsd = "; systemctl --user kill -s USR2 --kill-whom=main volume-osd"
run("XF86MonBrightnessUp", "brightnessctl -q -n0 set 5%+" .. brightnessOsd, held)
run("XF86MonBrightnessDown", "brightnessctl -q -n0 set 5%-" .. brightnessOsd, held)  -- -n0: may go fully dark
if machine.kbd_backlight then
    run("XF86KbdBrightnessUp", "brightnessctl -d " .. machine.kbd_backlight .. " set +33%", held)
    run("XF86KbdBrightnessDown", "brightnessctl -d " .. machine.kbd_backlight .. " set 33%-", held)
end
run("XF86AudioNext", "playerctl next", once)
run("XF86AudioPause", "playerctl play-pause", once)
run("XF86AudioPlay", "playerctl play-pause", once)
run("XF86AudioPrev", "playerctl previous", once)

-- Lid: screen off/on. Locking is done by logind -> hypridle -> hyprlock.
hl.bind("switch:on:Lid Switch", hl.dsp.dpms({ action = "off" }), { locked = true })
hl.bind("switch:off:Lid Switch", hl.dsp.dpms({ action = "on" }), { locked = true })

-- Resize mode: SUPER+R, then h/j/k/l, Escape or Return to leave
hl.bind(mod .. "R", hl.dsp.submap("resize"))
hl.define_submap("resize", function()
    local function resize(key, x, y)
        hl.bind(key, hl.dsp.window.resize({ x = x, y = y, relative = true }), { repeating = true })
    end
    resize("L", 10, 0)
    resize("H", -10, 0)
    resize("J", 0, 10)
    resize("K", 0, -10)
    hl.bind("Escape", hl.dsp.submap("reset"))
    hl.bind("Return", hl.dsp.submap("reset"))
end)

---- Rules ----
hl.window_rule({ name = "suppress-maximize", match = { class = ".*" }, suppress_event = "maximize" })
hl.window_rule({
    name = "fix-xwayland-drags",
    match = { class = "^$", title = "^$", xwayland = true, float = true, fullscreen = false, pin = false },
    no_focus = true,
})
-- Surfshark has a fixed size and can't be tiled, so it sits centred on its own workspace instead of floating over others
hl.window_rule({ name = "surfshark-workspace", match = { class = "^[Ss]urfshark$" }, workspace = "5", float = true, center = true })
hl.layer_rule({ name = "bar-blur", match = { namespace = "^waybar$" }, blur = true, ignore_alpha = 0.2 })
hl.layer_rule({ name = "calendar-blur", match = { namespace = "^calendar$" }, blur = true, ignore_alpha = 0.2 })
hl.layer_rule({ name = "osd-blur", match = { namespace = "^volume-osd$" }, blur = true, ignore_alpha = 0.2 })
hl.layer_rule({ name = "menu-blur", match = { namespace = "^rofi$" }, blur = true, ignore_alpha = 0.2 })
hl.window_rule({ name = "editor-workspace", match = { class = "^dev\\.dotfiles\\.editor$" }, workspace = "3 silent" })
