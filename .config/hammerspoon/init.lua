require("hs.ipc")

-- Suppress the hotkey log burst when the Hyper modal toggles.
hs.hotkey.setLogLevel("warning")

-- Reload when Lua config files change.
autoreload = require("autoreload")

-- Hold Caps Lock for Hyper. The module is global for hs CLI commands.
hyperF18 = require("hyper_f18")
local bindHyper = hyperF18.bind

-- Hyper plus the number row sends F1–F12.
require("fkeys")

local util = require("util")
local pickerPaste = require("picker_paste")
local appWindows = require("app_windows")
inputByApp = require("input_by_app")
local HOME = os.getenv("HOME")
local OMNIWMCTL = util.OMNIWMCTL

local function bin(name)
	return HOME .. "/.local/bin/" .. name
end

-- Launch asynchronously to keep hotkeys responsive.
local function run(path, ...)
	util.task(path, { ... })
end

-- Kitty is the primary popup backend. WezTerm supports the same picker options.
local PICKER_BACKEND = "kitty"
local function pick(...)
	local target = pickerPaste.target(hs.window.focusedWindow())
	util.task(bin("terminal-picker"), { "--backend", PICKER_BACKEND, "--emit", ... },
		function(code, out)
			if code ~= 0 or not out or out == "" then return end
			local action, payload = out:match("^([a-z]+)\n(.*)$")
			if not action or not pickerPaste.deliver(action, hs.base64.decode(payload), target.pid, target.id) then
				hs.alert.show("Invalid picker result")
			end
		end, true)
end

-- Warm the popup process at startup.
run(bin("terminal-picker"), "--backend", PICKER_BACKEND, "--warm")

-- Default to Cancel so Cmd+F11 followed by Return is safe.
hs.hotkey.bind({ "cmd" }, "F11", function()
	hs.focus() -- Put the confirmation in front of the active window.
	local answer = hs.dialog.blockAlert("Перезагрузить Mac?", "Несохранённые данные в приложениях могут потеряться.",
		"Отмена", "Перезагрузить", "warning")
	if answer == "Перезагрузить" then
		hs.caffeinate.restartSystem()
	end
end)

bindHyper("G", function()
	pick("--literal", bin("go-datagrip-mac"))
end)

-- Focus the running Doom Emacs through OmniWM or launch its macOS config.
bindHyper("E", function() appWindows.focusEmacs(true) end)

local vicinaeTask
local function pickVicinae(script, onSelection, loginShell)
	if vicinaeTask then return end
	local target = pickerPaste.target(hs.window.focusedWindow())
	local path, args = bin(script), {}
	if loginShell then
		-- gopass uses PASSWORD_STORE_DIR from the login shell.
		args = { "-lc", 'exec "$0"', path }
		path = os.getenv("SHELL") or "/bin/zsh"
	end
	vicinaeTask = util.task(path, args, function(code, out, err)
		vicinaeTask = nil
		-- Vicinae can keep macOS focus after its menu closes.
		local front = hs.application.frontmostApplication()
		if target.id and front and front:bundleID() == "com.vicinaehq.Vicinae" then
			local window = hs.window.get(target.id)
			if window and pickerPaste.target(window).pid == target.pid then window:focus() end
		end
		if code ~= 0 then
			if code ~= 1 or err:match("%S") then
				hs.alert.show("Vicinae: " .. util.errorLine(err, code))
			end
			return
		end
		if onSelection and out ~= "" then onSelection(out, target) end
	end, true)
end

local function deliverVicinae(out, target)
	local action, payload = out:match("^(%a+)\n(.+)$")
	if action == "open" then
		util.task("/usr/bin/open", { "--", payload }, function(code)
			if code ~= 0 then hs.alert.show("Vicinae: could not open the selected URL") end
		end)
	elseif not action or not pickerPaste.deliver(action, payload, target.pid, target.id) then
		hs.alert.show("Invalid Vicinae picker result")
	end
end

bindHyper("I", function()
	pickVicinae("snippets-mac", deliverVicinae)
end)

bindHyper("Y", function()
	pickVicinae("snippets-files-mac")
end)

bindHyper("P", function()
	pickVicinae("gopass-mac", deliverVicinae, true)
end)

-- input_by_app forces US for the popup without changing the source app’s layout.
bindHyper("B", function()
	-- The bookmark picker opens and focuses the browser.
	pick("--no-restore", bin("bookmarks-web-mac"), "-s")
end)

-- Select a tag, then a bookmark.
bindHyper({ "shift" }, "B", function()
	pick("--no-restore", bin("bookmarks-web-mac"), "-st")
end)

bindHyper("space", inputByApp.toggle)

-- Invoke the system Spotlight shortcut.
bindHyper("D", function()
	hs.eventtap.keyStroke({ "cmd" }, "space", 0)
end)

-- Keep window commands in order and drop auto-repeat while one is in flight.
local omniLog = hs.logger.new("omniwm", "warning")
local omniQueue = {}
local omniBusy = false
local lastOmni = 0

local function dispatchOmni()
	if omniBusy or #omniQueue == 0 then return end
	local args = table.remove(omniQueue, 1)
	omniBusy = true
	lastOmni = hs.timer.absoluteTime()
	local function done(code, _, err)
		if code ~= 0 then omniLog.w(table.concat(args, " ") .. ": " .. util.errorLine(err, code)) end
		omniBusy = false
		dispatchOmni()
	end
	if not util.task(OMNIWMCTL, args, done) then done(-1, nil, "failed to start") end
end

local function bindOmni(mods, key, repeats, ...)
	local args = { "command", ... }
	local function press()
		omniQueue[#omniQueue + 1] = args
		dispatchOmni()
	end
	local function repeatPress()
		if not omniBusy and hs.timer.absoluteTime() - lastOmni >= 55e6 then press() end
	end
	bindHyper(mods, key, press, repeats and repeatPress or nil)
end

bindOmni({}, "Right", false, "move-to-monitor", "right")
bindOmni({}, "Left", false, "move-to-monitor", "left")
bindOmni({}, "F", false, "toggle-fullscreen")
bindOmni({}, "[", true, "set-container-primary-span", "-10%")
bindOmni({}, "]", true, "set-container-primary-span", "+10%")
bindOmni({}, "J", true, "switch-workspace", "next")
bindOmni({}, "K", true, "switch-workspace", "prev")
bindOmni({}, "H", true, "focus", "left")
bindOmni({}, "L", true, "focus", "right")
bindOmni({ "shift" }, "H", true, "move-column", "left")
bindOmni({ "shift" }, "L", true, "move-column", "right")
bindOmni({}, "/", false, "open-command-palette")
bindOmni({ "shift" }, "/", false, "open-menu-anywhere")
bindOmni({}, "S", false, "scratchpad", "toggle", "1")

local scratchpadBusy = false
bindHyper({ "shift" }, "S", function()
	if scratchpadBusy then return end
	local win = hs.window.focusedWindow()
	local app = win and win:application()
	local id = win and win:id()
	if not app or not id then return hs.alert.show("Scratchpad: нет окна в фокусе") end
	local pid = app:pid()
	scratchpadBusy = true
	local function finish(message)
		scratchpadBusy = false
		hs.alert.show("Scratchpad: " .. message)
	end
	util.queryWindows({ "--focused", "--fields", "id,pid,window-id,is-scratchpad,scratchpad-index" },
		function(windows, err)
			if not windows then return finish(err) end
			local target = windows[1]
			if not target or target.pid ~= pid or target.windowId ~= id or not target.id then
				return finish("фокус изменился или окно недоступно в OmniWM")
			end
			local removing = target.isScratchpad and (target.scratchpadIndex == nil or target.scratchpadIndex == 1)
			if not util.task(OMNIWMCTL, { "window", "assign-to-scratchpad", target.id, "1" }, function(code, _, stderr)
				if code ~= 0 then return finish(util.errorLine(stderr, code)) end
				finish(removing and "окно убрано" or "окно добавлено")
			end) then finish("omniwmctl недоступен") end
		end)
end)

-- Bundle IDs survive app renames and localization.
local apps = {
	w = "com.vivaldi.Vivaldi",
	o = "net.kovidgoyal.kitty",
	v = "com.vivaldi.Vivaldi",
	t = "ru.keepcoder.Telegram",
	c = "com.TickTick.task.mac",
}

for key, app in pairs(apps) do
	bindHyper(key, function()
		if not hs.application.launchOrFocusByBundleID(app) then hs.alert.show("not installed: " .. app) end
	end)
end

bindHyper("A", appWindows.focusHerdr)
bindHyper("Return", appWindows.newKittyWindow)

-- Defer reload until the Hyper callback completes.
bindHyper("R", function()
	hs.timer.doAfter(0, hs.reload)
end)

-- Hyper+X opens the action chooser. The module is global for hs CLI commands.
textChooser = require("text_chooser")
pasteText = textChooser.pasteText

bindHyper("X", textChooser.show)
