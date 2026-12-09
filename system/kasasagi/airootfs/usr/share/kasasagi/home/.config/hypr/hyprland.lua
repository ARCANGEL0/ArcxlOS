-- Hyprland config (Lua, 0.55+). Quickshell draws the bar, lock, notifications and OSD; mode looks are applied
-- live by covert.sh and blackice.sh over the Replika defaults here. Keys at the bottom; CheatSheet.qml mirrors
-- them by hand.

local mod = "SUPER"
local term = "kitty"
local hypr_dir = "~/.config/hypr"

-- ---------------------------------------------------------------- monitors
-- the external screen goes left of the laptop, whatever it's called
hl.monitor({ output = "eDP-1", mode = "preferred", position = "auto", scale = 1.2 })
hl.monitor({ output = "", mode = "preferred", position = "auto-right", scale = 1 })
-- the display organizer's saved layout, over the defaults above
local displays = loadfile(os.getenv("HOME") .. "/.local/state/hypr/monitors.lua")
if displays then
    displays()
end

-- 1-5 laptop, 6-10 external (monitors.py moves them, or follows the organizer's plan)
for i = 1, 5 do
    hl.workspace_rule({ workspace = tostring(i), monitor = "eDP-1", default = (i == 1) })
end

-- ---------------------------------------------------------------- startup
-- the rice installer's session settings on other distros (release branch: share/session.lua); returns the variables
-- it set, for the activation environment below
local session = loadfile(os.getenv("HOME") .. "/.config/kasasagi/session.lua")
local sessionVars = session and session() or ""

hl.env("XCURSOR_THEME", "Bibata-Modern-Ice")
hl.env("XCURSOR_SIZE", "24")
hl.env("HYPRCURSOR_THEME", "Bibata-Modern-Ice")
hl.env("HYPRCURSOR_SIZE", "24")

-- the screen-share picker is the Quickshell one (SharePicker.qml, share-picker.sh); the portal wants an absolute
-- path and expands nothing, so xdph.conf is written here for whoever runs this
if io then
    local home = os.getenv("HOME")
    local path = home .. "/.config/hypr/xdph.conf"
    local want = "screencopy {\n    custom_picker_binary = " .. home .. "/.config/hypr/share-picker.sh\n    max_fps = 30\n}\n"
    local f = io.open(path, "r")
    local have = f and f:read("*a")
    if f then f:close() end
    if have ~= want then
        f = io.open(path, "w")
        if f then
            f:write(want)
            f:close()
        end
    end
end

hl.on("hyprland.start", function()
    hl.exec_cmd("dbus-update-activation-environment --systemd WAYLAND_DISPLAY XDG_CURRENT_DESKTOP XDG_SESSION_TYPE HYPRLAND_INSTANCE_SIGNATURE" .. sessionVars)
    hl.exec_cmd("~/.config/hypr/monitors.py")
    hl.exec_cmd("~/.config/quickshell/run.sh")
    -- boot chime, once per session (after a moment so PipeWire is up)
    hl.exec_cmd("sh -c 'sleep 2; [ \"$(cat ~/.local/state/quickshell/covert 2>/dev/null)\" = on ] || pw-play --volume=0.5 ~/.config/quickshell/sounds/boot.wav'")
    hl.exec_cmd("sh -c 'command -v cliphist >/dev/null && wl-paste --type text --watch cliphist store'")
    hl.exec_cmd("sh -c 'command -v cliphist >/dev/null && wl-paste --type image --watch cliphist store'")
    hl.exec_cmd("hypridle")
    -- password prompts (Arch and Fedora ship the agent as a user unit) and the user folders
    hl.exec_cmd("sh -c 'systemctl --user start hyprpolkitagent 2>/dev/null; command -v xdg-user-dirs-update >/dev/null && xdg-user-dirs-update'")
    -- NixOS adds its own (polkit agent by store path, kwallet): desktop.nix
    local extra = loadfile("/etc/hypr/autostart.lua")
    if extra then
        extra()
    end
end)

-- ---------------------------------------------------------------- look
hl.config({
    general = {
        border_size = 2,
        -- windows edge to edge in Replika and bartmoss (covert.sh gives covert its gaps)
        gaps_in = 0,
        gaps_out = 0,
        -- blackice.sh mirrors these
        col = {
            active_border = "rgb(D41900)",
            inactive_border = "rgb(2a2a2a)",
        },
        layout = "dwindle",
        resize_on_border = true,
    },
    decoration = {
        -- square, like the shell (Hyprland can't chamfer)
        rounding = 0,
        active_opacity = 1.0,
        inactive_opacity = 1.0,
        shadow = { enabled = false, range = 18, render_power = 3, color = "rgba(00000099)" },
        blur = { enabled = true, size = 8, passes = 3, noise = 0.02, brightness = 0.9 },
        dim_inactive = false,
        dim_strength = 0.15,
    },
    -- tabbed groups (Super+W): yellow borders so a stack reads apart; tabs as flat blocks in the shell's font
    group = {
        col = {
            border_active = "rgb(f0d22a)",
            border_inactive = "rgb(4d430d)",
            border_locked_active = "rgb(D41900)",
            border_locked_inactive = "rgb(4a1208)",
        },
        groupbar = {
            enabled = true,
            render_titles = true,
            font_family = "monoMMM_5",
            font_size = 14,
            height = 22,
            gradients = true,
            rounding = 0,
            gradient_rounding = 0,
            indicator_height = 0,
            gaps_in = 2,
            gaps_out = 2,
            keep_upper_gap = true,
            middle_click_close = true,
            col = {
                active = "rgb(f0d22a)",
                inactive = "rgb(242424)",
                locked_active = "rgb(D41900)",
                locked_inactive = "rgb(2a1410)",
            },
            text_color = "rgb(141414)",
            text_color_inactive = "rgb(8a8a86)",
            text_color_locked_active = "rgb(ffffff)",
            text_color_locked_inactive = "rgb(8a8a86)",
        },
    },
    animations = { enabled = true },
    dwindle = { preserve_split = true },
    misc = {
        disable_hyprland_logo = true,
        disable_splash_rendering = true,
        force_default_wallpaper = 0,
        background_color = "rgb(161616)",
        focus_on_activate = false,
        mouse_move_enables_dpms = true,
        key_press_enables_dpms = true,
        middle_click_paste = false,
        -- a restarted Quickshell (run.sh) or hyprlock may take over a dead client's lock
        allow_session_lock_restore = true,
    },
    cursor = { inactive_timeout = 0 },
    xwayland = { force_zero_scaling = true },
})

hl.curve("out", { type = "bezier", points = { { 0.16, 1 }, { 0.3, 1 } } })
hl.curve("snap", { type = "bezier", points = { { 0.2, 0.9 }, { 0.1, 1 } } })
hl.animation({ leaf = "windowsIn", enabled = true, speed = 4, bezier = "out", style = "slide" })
hl.animation({ leaf = "windowsOut", enabled = true, speed = 2.5, bezier = "snap", style = "popin 90%" })
hl.animation({ leaf = "windowsMove", enabled = true, speed = 4, bezier = "out" })
hl.animation({ leaf = "border", enabled = true, speed = 8, bezier = "out" })
hl.animation({ leaf = "fade", enabled = true, speed = 4, bezier = "snap" })
hl.animation({ leaf = "layers", enabled = true, speed = 4, bezier = "out", style = "slide" })
-- overlays fade instead of sliding. covert's see-through panels: blurred only where translucent (ignore_alpha)
hl.layer_rule({ name = "blur-panels", match = { namespace = "^qs-(switcher|clipboard|cheatsheet|displays|panel|launcher|notifications)$" }, blur = true, ignore_alpha = 0.3 })
-- screenshot layers fade; the bartmoss transition, OSD, save screen and SSH alert animate themselves, so no
-- Hyprland animation on them
hl.layer_rule({ name = "blackice-instant", match = { namespace = "^qs-(blackice|osd|hotcorner|ssh-alert)$" }, no_anim = true })
hl.layer_rule({ name = "fade-selection", match = { namespace = "^(selection|hyprpicker)$" }, animation = "fade" })
hl.layer_rule({ name = "fade-switcher", match = { namespace = "^qs-(switcher|cheatsheet|displays|organizer|panel)$" }, animation = "fade" })
hl.animation({ leaf = "workspaces", enabled = true, speed = 5, bezier = "out", style = "slidefade 8%" })
hl.animation({ leaf = "specialWorkspace", enabled = true, speed = 5, bezier = "out", style = "slidevert" })

-- ---------------------------------------------------------------- input
hl.config({
    input = {
        -- Super+Space switches via the shell's Keymap (every keyboard, remembered)
        kb_layout = "latam,us",
        numlock_by_default = true,
        follow_mouse = 1,
        natural_scroll = true,
        touchpad = {
            clickfinger_behavior = true,
            natural_scroll = true,
            tap_to_click = true,
        },
    },
})

-- three fingers: sideways workspaces, up opens the switcher, down closes it
-- one workspace per swipe, wrapping round this monitor's like Super+, / Super+. (Hyprland's live swipe can't wrap)
hl.gesture({ fingers = 3, direction = "left", action = function() hl.dispatch(hl.dsp.focus({ workspace = "m+1" })) end })
hl.gesture({ fingers = 3, direction = "right", action = function() hl.dispatch(hl.dsp.focus({ workspace = "m-1" })) end })
hl.gesture({ fingers = 3, direction = "up", action = function() hl.dispatch(hl.dsp.exec_cmd("qs ipc call switcher reveal")) end })
hl.gesture({ fingers = 3, direction = "down", action = function() hl.dispatch(hl.dsp.exec_cmd("qs ipc call switcher dismiss")) end })

-- ---------------------------------------------------------------- window rules
hl.window_rule({ name = "no-maximize", match = { class = ".*" }, suppress_event = "maximize" })
hl.window_rule({ name = "browsers-inhibit-idle", match = { class = "^(zen|zen-beta|firefox|librewolf|helium)$" }, idle_inhibit = "fullscreen" })
hl.window_rule({ name = "pavucontrol", match = { class = "^org.pulseaudio.pavucontrol$" }, float = true, center = true })
hl.window_rule({ name = "polkit", match = { class = "^(org.kde.polkit-kde-authentication-agent-1|hyprpolkitagent)$" }, float = true, center = true })
hl.window_rule({ name = "ark-extract", match = { class = "^org.kde.ark$", title = "^Extract" }, float = true })
-- drop-down terminal in its own special workspace (scratch.sh)
hl.window_rule({
    name = "scratchterm",
    match = { class = "^scratchterm$" },
    float = true,
    size = { "monitor_w*0.9", "monitor_h*0.45" },
    center = true,
    workspace = "special:scratchterm",
})

-- xwaylandvideobridge (a KDE helper that some sessions autostart) lives on a hidden special workspace, so it neither
-- covers the desktop nor counts as a window for the backdrop
hl.window_rule({
    name = "xwaylandvideobridge",
    match = { class = "^xwaylandvideobridge$" },
    float = true,
    workspace = "special:bridge silent",
})

-- ---------------------------------------------------------------- keys
local function run(keys, cmd, opts)
    hl.bind(keys, hl.dsp.exec_cmd(cmd), opts)
end

run(mod .. " + F1", "qs ipc call cheatsheet toggle")
run(mod .. " + Tab", "qs ipc call switcher toggle")
run(mod .. " + SHIFT + Tab", "qs ipc call switcher last")
run(mod .. " + SHIFT + V", "qs ipc call clipboard toggle")
run(mod .. " + M", "qs ipc call media toggle")
run(mod .. " + SPACE", "qs ipc call redteam-launcher toggle || qs ipc call launcher toggle")
run(mod .. " + SHIFT + SPACE", "qs ipc call layout next || hyprctl switchxkblayout all next", { locked = true })
run(mod .. " + I", "qs ipc call status toggle")
run(mod .. " + CTRL + H", "qs ipc call backdrop toggle")  -- the desktop's title block and OS stamp away / back
run(mod .. " + CTRL + S", "qs ipc call backdrop alt")  -- the layer's logo on a plain ground: Replika's Penrose, bartmoss's Ono-Sendai
-- the bar's panels, one key each: opened this way they take the keyboard (J / K, Enter, H / L, Esc)
run(mod .. " + CTRL + C", "qs ipc call calendar toggle")
run(mod .. " + CTRL + A", "qs ipc call audio toggle")
run(mod .. " + CTRL + T", "qs ipc call bluetooth toggle")
run(mod .. " + CTRL + N", "qs ipc call network toggle")
run(mod .. " + CTRL + B", "qs ipc call battery toggle")
run(mod .. " + CTRL + X", "qs ipc call covert toggle")
run(mod .. " + CTRL + W", "qs ipc call vpn toggle")
run(mod .. " + P", "qs ipc call paranoid toggle")  -- ICE: arm / disarm paranoid mode (intrusion countermeasures)
run(mod .. " + Return", "rio")
run(mod .. " + T", "rio")
run(mod .. " + N", term .. " -e " .. hypr_dir .. "/yazi.sh")  -- in the mode's yazi theme
run(mod .. " + SHIFT + N", "dolphin")
run(mod .. " + D", "qs ipc call launcher toggle")
run(mod .. " + SHIFT + D", "qs ipc call displays toggle")
run(mod .. " + SHIFT + B", "librewolf")
run(mod .. " + SHIFT + E", "bash -c 'for c in thunar dolphin nautilus; do command -v $c >/dev/null && exec $c; done'")

run(mod .. " + SHIFT + S", hypr_dir .. "/screenshot.sh area")
run(mod .. " + SHIFT + A", hypr_dir .. "/screenshot.sh edit")
run("Print", hypr_dir .. "/screenshot.sh output")
run(mod .. " + SHIFT + R", hypr_dir .. "/record.sh")

run(mod .. " + Escape", "~/.config/quickshell/lock.sh")
run(mod .. " + CTRL + L", "~/.config/quickshell/lock.sh")

hl.bind(mod .. " + SHIFT + Q", hl.dsp.window.close())
-- reload Hyprland and restart the shell (live reload crashes it; run.sh brings it back)
run(mod .. " + SHIFT + C", "hyprctl reload; qs kill")
run(mod .. " + SHIFT + E", "qs ipc call power toggle")
run(mod .. " + Q", "qs ipc call quickhack toggle")  -- bartmoss: the focused window's quickhacks (nothing in the other modes)

-- focus / move windows
local dirs = { h = "left", j = "down", k = "up", l = "right", Left = "left", Down = "down", Up = "up", Right = "right" }
for key, dir in pairs(dirs) do
    hl.bind(mod .. " + " .. key, hl.dsp.focus({ direction = dir }))
    hl.bind(mod .. " + SHIFT + " .. key, hl.dsp.window.move({ direction = dir }))
end

-- workspaces
for i = 1, 10 do
    local key = i % 10
    hl.bind(mod .. " + " .. key, hl.dsp.focus({ workspace = i }))
    hl.bind(mod .. " + SHIFT + " .. key, hl.dsp.window.move({ workspace = i }))
end
-- the previous / next workspace on this monitor, wrapping
hl.bind(mod .. " + comma", hl.dsp.focus({ workspace = "m-1" }))
hl.bind(mod .. " + period", hl.dsp.focus({ workspace = "m+1" }))

-- layout: next split direction, split toggle, tabs (groups), fullscreen, floating
hl.bind(mod .. " + B", hl.dsp.layout("preselect r"))
hl.bind(mod .. " + V", hl.dsp.layout("preselect d"))
hl.bind(mod .. " + E", hl.dsp.layout("togglesplit"))
hl.bind(mod .. " + W", hl.dsp.group.toggle())
hl.bind(mod .. " + S", hl.dsp.group.next())
-- groups: Super+Alt + H J K L pulls the window into the group on that side, Super+Shift+W takes it back out
for key, dir in pairs({ H = "l", J = "d", K = "u", L = "r" }) do
    hl.bind(mod .. " + ALT + " .. key, hl.dsp.window.move({ into_group = dir }))
end
hl.bind(mod .. " + SHIFT + W", hl.dsp.window.move({ out_of_group = true }))
hl.bind(mod .. " + F", hl.dsp.window.fullscreen())
hl.bind(mod .. " + SHIFT + space", hl.dsp.window.float({ action = "toggle" }))
hl.bind(mod .. " + A", hl.dsp.window.pseudo())

-- scratchpad = special workspace; Super+Z is the drop-down terminal
hl.bind(mod .. " + SHIFT + X", hl.dsp.window.move({ workspace = "special:scratch" }))
hl.bind(mod .. " + X", hl.dsp.workspace.toggle_special("scratch"))
run(mod .. " + Z", hypr_dir .. "/scratch.sh")

-- Super + drag moves, Super + right-drag resizes
hl.bind(mod .. " + mouse:272", hl.dsp.window.drag(), { mouse = true })
hl.bind(mod .. " + mouse:273", hl.dsp.window.resize(), { mouse = true })
-- Alt + drag too (a middle-click drag would swallow middle clicks in apps)
hl.bind("ALT + mouse:272", hl.dsp.window.drag(), { mouse = true })
hl.bind("ALT + mouse:273", hl.dsp.window.resize(), { mouse = true })
-- dropping a floating window on a screen edge tiles it there
hl.bind(mod .. " + mouse:272", hl.dsp.exec_cmd(hypr_dir .. "/snap.sh"), { release = true })
hl.bind("ALT + mouse:272", hl.dsp.exec_cmd(hypr_dir .. "/snap.sh"), { release = true })
-- Super + scroll grows / shrinks the focused window
hl.bind(mod .. " + mouse_up", hl.dsp.window.resize({ x = 40, y = 0, relative = true }))
hl.bind(mod .. " + mouse_down", hl.dsp.window.resize({ x = -40, y = 0, relative = true }))
hl.bind(mod .. " + SHIFT + mouse_up", hl.dsp.window.resize({ x = 0, y = 40, relative = true }))
hl.bind(mod .. " + SHIFT + mouse_down", hl.dsp.window.resize({ x = 0, y = -40, relative = true }))

-- resize mode
hl.bind(mod .. " + R", hl.dsp.submap("resize"))
hl.define_submap("resize", function()
    local step = 20
    local moves = {
        h = { -step, 0 }, Left = { -step, 0 },
        j = { 0, step }, Down = { 0, step },
        k = { 0, -step }, Up = { 0, -step },
        l = { step, 0 }, Right = { step, 0 },
    }
    for key, d in pairs(moves) do
        hl.bind(key, hl.dsp.window.resize({ x = d[1], y = d[2], relative = true }), { repeating = true })
    end
    hl.bind("Return", hl.dsp.submap("reset"))
    hl.bind("Escape", hl.dsp.submap("reset"))
end)

-- brightness, volume (boost past 100%), media
local held = { locked = true, repeating = true }
run("XF86MonBrightnessDown", "brightnessctl -q set 5%- && qs ipc call osd brightness", held)
run("XF86MonBrightnessUp", "brightnessctl -q set +5% && qs ipc call osd brightness", held)
run("XF86AudioRaiseVolume", "wpctl set-volume -l 1.5 @DEFAULT_AUDIO_SINK@ 5%+", held)
run("XF86AudioLowerVolume", "wpctl set-volume @DEFAULT_AUDIO_SINK@ 5%-", held)
-- Super + '+' / '-' volume, + Shift brightness. '+' is its own key on latam, Shift+'=' on us: both bound
for _, key in ipairs({ "plus", "equal", "KP_Add" }) do
    run(mod .. " + " .. key, "wpctl set-volume -l 1.5 @DEFAULT_AUDIO_SINK@ 5%+", held)
    run(mod .. " + SHIFT + " .. key, "brightnessctl -q set +5% && qs ipc call osd brightness", held)
end
for _, key in ipairs({ "minus", "KP_Subtract" }) do
    run(mod .. " + " .. key, "wpctl set-volume @DEFAULT_AUDIO_SINK@ 5%-", held)
    run(mod .. " + SHIFT + " .. key, "brightnessctl -q set 5%- && qs ipc call osd brightness", held)
end
run("XF86AudioMute", "wpctl set-mute @DEFAULT_AUDIO_SINK@ toggle", { locked = true })
run("XF86AudioMicMute", "wpctl set-mute @DEFAULT_AUDIO_SOURCE@ toggle", { locked = true })
run("XF86AudioPlay", "playerctl play-pause", { locked = true })
run("XF86AudioStop", "playerctl stop", { locked = true })
run("XF86AudioNext", "playerctl next", { locked = true })
run("XF86AudioPrev", "playerctl previous", { locked = true })
run("XF86AudioPause", "playerctl pause", { locked = true })
