
smallorbig = "small"

local window = hs.window.focusedWindow()

hs.hotkey.bind({"ctrl", "option"}, "space", function()
  local app = hs.application.get("zed")

  if app:mainWindow() ~= nil then
    if app then
      local win = app:mainWindow()
      local appscreen = win:screen()
      local mousescreen = hs.mouse.getCurrentScreen()

      if appscreen == mousescreen then
        if app:isFrontmost() then
          app:hide()
        else
          app:activate()
        end
      else

        if app:isHidden() and appscreen ~= mousescreen then
          win:moveToScreen(mousescreen)
        elseif appscreen ~= mousescreen and app:isFrontmost() == false then
          app:activate()
        elseif app:isFrontmost() then
          app:hide()
        end
      end
    end
  else
    app:mainWindow():moveToUnit'[100,50,0,100]'
    local mousescreen = hs.mouse.getCurrentScreen()
    local win = app:mainWindow()
    local appscreen = win:screen() 
    win:moveToScreen(mousescreen)
    app:mainWindow():moveToUnit'[100,50,0,100]'

  end

end)

-- Force-activate emacs by PID via System Events.  Bare-daemon emacs
-- has no .app bundle so `app:activate()` and `osascript ... by-name`
-- both fail; the PID route is the working path (and only works once
-- the daemon owns at least one visible window).
local function activateEmacsByPID(pid)
  if not pid then return false end
  return hs.osascript.applescript(string.format(
    'tell application "System Events"\n' ..
    '  set p to first process whose unix id is %d\n' ..
    '  set visible of p to true\n' ..
    '  set frontmost of p to true\n' ..
    'end tell',
    pid))
end

-- System Events quits itself after a few idle minutes; the next hotkey
-- press then waited ~400ms for it to relaunch (measured, vs ~90ms warm).
-- Quit delay 0 keeps it running.
hs.osascript.applescript('tell application "System Events" to set quit delay to 0')

local function findEmacsPID()
  local out = hs.execute(
    "/usr/bin/pgrep -f 'emacs-stable.*--fg-daemon' | /usr/bin/head -n 1")
  local pid = out and tonumber((out:gsub("%s+", "")))
  return pid and pid > 0 and pid or nil
end

-- ctrl-shift-space → focus emacs (focus-only; silent no-op if no GUI frame).
-- The daemon PID is remembered so pgrep only runs when it has changed
-- (first press, or after the daemon restarts).
local emacsPID = nil
hs.hotkey.bind({"ctrl", "shift"}, "space", function()
  if emacsPID and activateEmacsByPID(emacsPID) then return end
  emacsPID = findEmacsPID()
  if not emacsPID then
    hs.alert.show("emacs daemon not running", 1)
  else
    activateEmacsByPID(emacsPID)
  end
end)

hs.hotkey.bind({"ctrl"}, "space", function()
  local app = hs.application.find("WezTerm") or hs.application.find("wezterm")
  if app then
    app:activate()
  else
    hs.application.launchOrFocus("WezTerm")
  end
end)



hs.hotkey.bind({"ctrl"}, "\\", function()
  local app = hs.application.get("wezterm")
	local fwindow = app:mainWindow()
	if fwindow:isVisible() then
		if smallorbig == "small" then
			app:mainWindow():moveToUnit'[100,50,0,100]'
			smallorbig = "big"
		else
			local apps = app:mainWindow()
			fwindow:maximize()
			smallorbig = "small"
		end
	end
end)

local function sendSystemKey(key)
    hs.eventtap.event.newSystemKeyEvent(key, true):post()
    hs.eventtap.event.newSystemKeyEvent(key, false):post()
end

local volume = {
    up   = function() sendSystemKey("SOUND_UP") end,
    down = function() sendSystemKey("SOUND_DOWN") end,
    mute = function() sendSystemKey("MUTE") end,
}
hs.hotkey.bind({}, "f10", volume.mute)
-- F11 is held by macOS at the system level (RegisterEventHotKey -9878
-- "eventHotKeyExistsErr").  Hammerspoon can't override it, and the
-- binding error spams the log on every reload.  Mac hardware/media-
-- key handler already maps F11 to volume-down — this binding was a
-- redundant no-op.  Disabled.
-- hs.hotkey.bind({}, "f11", volume.down, nil, volume.down)
hs.hotkey.bind({}, "f12", volume.up, nil, volume.up)

local function focusBrowser(target)
  if target.bundleID and hs.application.launchOrFocusByBundleID(target.bundleID) then
    return
  end

  for _, name in ipairs(target.names or {}) do
    local app = hs.application.find(name)
    if app then
      app:activate()
      return
    end
  end

  for _, name in ipairs(target.names or {}) do
    if hs.application.launchOrFocus(name) then
      return
    end
  end
end

hs.hotkey.bind({"cmd", "shift"}, "f", function()
  focusBrowser({ bundleID = "app.zen-browser.zen", names = {"Zen Browser", "Zen"} })
end)

hs.hotkey.bind({"cmd", "shift"}, "g", function()
  focusBrowser({ bundleID = "org.chromium.Thorium", names = {"Thorium", "Thorium Browser"} })
end)

hs.hotkey.bind({"cmd", "shift"}, "y", function()
  focusBrowser({ bundleID = "io.freetubeapp.freetube", names = {"FreeTube", "freetube"} })
end)

hs.hotkey.bind({"ctrl", "cmd"}, "space", function()
  if hs.application.launchOrFocusByBundleID("com.sublimetext.4") then
    return
  end

  local app = hs.application.find("Sublime Text") or hs.application.find("sublime_text")
  if app then
    app:activate()
  else
    hs.application.launchOrFocus("Sublime Text")
  end
end)

-- Caps Lock navigation layer (replaces kanata).  hidutil remaps the
-- physical Caps Lock to F18 (see nix-config/modules/home/macos/hidutil.nix);
-- while F18 is held the keys below are rewritten.  Tap does nothing.
local fnLayer = {
  ["5"] = "f5",   ["6"] = "f6",
  u = "pageup",   i = "pagedown",
  g = "home",     h = "left", j = "down", k = "up", l = "right", [";"] = "end",
}
-- Caps + key actions that press a hotkey chord instead of a single key.
-- They only fire with no other modifier held, so the chord posted here is
-- not caught by this layer again.
local function chord(mods, key)
  return function()
    return { hs.eventtap.event.newKeyEvent(mods, key, true),
             hs.eventtap.event.newKeyEvent(mods, key, false) }
  end
end
local fnActions = {
  -- Annotate's global hotkeys (pinned in
  -- nix-config/modules/home/macos/annotate.nix).
  space = chord({ "ctrl", "alt", "cmd" }, "a"),   -- toggle the drawing overlay
  z     = chord({ "ctrl", "alt", "cmd" }, "z"),   -- Always-On Mode
  -- Emacs leader from any state (insert, the terminal): presses
  -- Option+Space, which emacs binds to the same map as Space.
  f     = chord({ "alt" }, "space"),
}
local fnKeyCode = hs.keycodes.map.f18
local fnHeld = false
local pressedInLayer = {}   -- keycode -> target, so key-up matches key-down
local actionHeld = {}       -- keycode -> true, so repeats and key-up are swallowed

local function flagList(flags)
  local out = {}
  for name, on in pairs(flags) do if on then out[#out + 1] = name end end
  return out
end

capsLayerTap = hs.eventtap.new(
  { hs.eventtap.event.types.keyDown, hs.eventtap.event.types.keyUp },
  function(e)
    local code = e:getKeyCode()
    local isDown = e:getType() == hs.eventtap.event.types.keyDown
    if code == fnKeyCode then
      fnHeld = isDown
      return true
    end
    if isDown and fnHeld then
      if code == hs.keycodes.map["return"] then
        hs.hid.capslock.toggle()
        return true
      end
      local action = fnActions[hs.keycodes.map[code]]
      local f = e:getFlags()
      if action and not (f.cmd or f.ctrl or f.alt or f.shift) then
        if actionHeld[code] then return true end   -- key repeat
        actionHeld[code] = true
        return true, action()
      end
      local target = fnLayer[hs.keycodes.map[code]]
      if target then
        pressedInLayer[code] = target
        return true, { hs.eventtap.event.newKeyEvent(flagList(e:getFlags()), target, true) }
      end
    elseif not isDown and actionHeld[code] then
      actionHeld[code] = nil
      return true
    elseif not isDown and pressedInLayer[code] then
      local target = pressedInLayer[code]
      pressedInLayer[code] = nil
      return true, { hs.eventtap.event.newKeyEvent(flagList(e:getFlags()), target, false) }
    end
    return false
  end
)
capsLayerTap:start()
