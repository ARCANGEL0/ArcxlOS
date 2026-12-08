-- Loaded by hyprland.lua from ~/.config/kasasagi/session.lua (the installer links it there). The session's own KDE,
-- Kvantum and GTK settings live in ~/.config/kasasagi, read after the user's ~/.config, so a desktop of theirs alongside
-- keeps its look; covert.sh and blackice.sh switch modes there. Returns the variables it set, for the activation
-- environment (D-Bus activated apps and portals see them too).
local rice = os.getenv("HOME") .. "/.config/kasasagi"
local dirs = os.getenv("XDG_CONFIG_DIRS") or "/etc/xdg"
-- a config reload runs this again over the environment it already set
if dirs:sub(1, #rice + 1) ~= rice .. ":" then
    dirs = rice .. ":" .. dirs
end
-- the rice's commands (grimblast, snow, qs-restart) are linked into ~/.local/bin
local bin = os.getenv("HOME") .. "/.local/bin"
local path = os.getenv("PATH") or "/usr/bin"
if path:sub(1, #bin + 1) ~= bin .. ":" then
    path = bin .. ":" .. path
end
hl.env("PATH", path)
hl.env("KASASAGI_CONFIG", rice)
hl.env("XDG_CONFIG_DIRS", dirs)
hl.env("QT_QPA_PLATFORMTHEME", "kde")
hl.env("GTK_THEME", "adw-gtk3-dark")
-- the radio, with this session only (starting a running unit does nothing, so a config reload is harmless)
hl.exec_cmd("systemctl --user start signal-radio")
return " PATH KASASAGI_CONFIG XDG_CONFIG_DIRS QT_QPA_PLATFORMTHEME GTK_THEME"
