-- Omarchy's window and app keys act on omaplane's plane while omaplane has the focus, and work as ever elsewhere.
-- Hyprland takes a bound key before any window sees it, so each of these is bound again: with omaplane active the
-- key is handed to it (../src/super_keys.blood), else it does what Omarchy's does.
--
-- Load it with one line at the end of ~/.config/hypr/bindings.lua, and delete the line to undo it:
--   pcall(dofile, os.getenv("HOME") .. "/.local/share/omaplane-app/hypr/omaplane.lua")   (or this file, where you have it)
--
-- A key you bound to something of your own keeps that only if you say so before the line, with a command, a
-- function or a dispatcher; false leaves the key alone altogether (omaplane then does not get it):
--   omaplane_elsewhere = { ["SUPER + SHIFT + F"] = "my-file-manager", ["SUPER + M"] = false }

if not (o and o.rebind and o.bind_commands and hl and hl.unbind and hl.dsp and hl.dsp.pass) then return end

-- omaplane says this as it starts (../../outside/src/hyprland.blood), and reading the configuration again, as an
-- update of Omarchy does, forgets it: bars started after that would lie over omaplane. (An older Hyprland has no such
-- option.)
pcall(hl.config, { layers = { allow_new_top_layers_over_existing_fullscreen = false } })

local window = hl.dsp.window
-- what omaplane's apps are sent for copy and paste: terminals and other apps alike take these, where the Ctrl+C
-- Omarchy sends a window that is no terminal would stop the program in a terminal on the plane
local function send(mods)
  return o.send_app_shortcut and o.send_app_shortcut(mods, "Insert") or false
end

-- key, Omarchy's description, what it does elsewhere (`lua`: the same as an expression, for the keybindings
-- menu), and with `inside` what is done with omaplane active in place of handing it the key
local rows = {
  { "SUPER + SPACE", "Omarchy menu", "omarchy-menu toggle root" },
  { "SUPER + RETURN", "Terminal", o.launch_terminal and o.launch_terminal() },
  { "SUPER + SHIFT + RETURN", "Browser", "omarchy-launch-browser" },
  { "SUPER + SHIFT + B", "Browser", "omarchy-launch-browser" },
  { "SUPER + SHIFT + F", "File manager", "omarchy-launch-files" },
  { "SUPER + SHIFT + N", "Editor", "omarchy-launch-editor" },
  { "SUPER + W", "Close window", window.close(), lua = "hl.dsp.window.close()" },
  { "SUPER + Q", "Close window", window.close(), lua = "hl.dsp.window.close()" },
  { "SUPER + F", "Full screen", window.fullscreen({ mode = "fullscreen" }), lua = 'hl.dsp.window.fullscreen({ mode = "fullscreen" })' },
  { "SUPER + M", "Minimize window to the dock", "omarchy-hyprland-window-minimize" },
  { "SUPER + LEFT", "Focus on left window", hl.dsp.focus({ direction = "l" }), lua = 'hl.dsp.focus({ direction = "l" })' },
  { "SUPER + RIGHT", "Focus on right window", hl.dsp.focus({ direction = "r" }), lua = 'hl.dsp.focus({ direction = "r" })' },
  { "SUPER + UP", "Focus on above window", hl.dsp.focus({ direction = "u" }), lua = 'hl.dsp.focus({ direction = "u" })' },
  { "SUPER + DOWN", "Focus on below window", hl.dsp.focus({ direction = "d" }), lua = 'hl.dsp.focus({ direction = "d" })' },
  { "SUPER + D", "Omavoice", "omarchy-voice toggle" },
  { "SUPER + C", "Universal copy", o.universal_copy, inside = send("CTRL") },
  { "SUPER + V", "Universal paste", o.universal_paste, inside = send("SHIFT") },
}

local function run(what)
  if type(what) == "string" then
    hl.exec_cmd(what)
  elseif type(what) == "function" then
    what()
  else
    hl.dispatch(what)
  end
end

local function bind(keys, description, elsewhere, inside, expression)
  local function pressed()
    local active = hl.get_active_window()
    if not (active and active.class == "omaplane") then
      run(elsewhere)
    elseif inside then
      inside()
    else
      hl.dispatch(hl.dsp.pass({ window = active }))
    end
  end

  -- for the keybindings menu, which cannot run a Lua function
  if type(elsewhere) == "string" then
    o.bind_commands[pressed] = elsewhere
  elseif o.bind_commands[elsewhere] then
    o.bind_commands[pressed] = o.bind_commands[elsewhere]
  elseif expression and o.bind_expressions then
    o.bind_expressions[pressed] = expression
  end
  o.rebind(keys, description, pressed)
end

local theirs = omaplane_elsewhere or {}
for _, row in ipairs(rows) do
  local keys, elsewhere, expression = row[1], theirs[row[1]], nil
  -- without Omarchy's bindings there is nothing to stand in for: only what was said is taken
  if elsewhere == nil and omarchy_default_bindings ~= false then
    elsewhere, expression = row[3], row.lua
  end
  -- `inside = false`: its helper is missing, and the key is left as it is
  if elsewhere and row.inside ~= false then
    bind(keys, row[2], elsewhere, row.inside, expression)
  end
end
