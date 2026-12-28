local util = require("util")

local M = {}
local HOME = os.getenv("HOME")
local EMACS = "org.gnu.Emacs"
local EMACSCLIENT = "/Applications/Emacs.app/Contents/MacOS/bin/emacsclient"
local KITTY = "net.kovidgoyal.kitty"
local KITTY_APP = "/Applications/kitty.app"
local KITTEN = KITTY_APP .. "/Contents/MacOS/kitten"
local HERDR = "/opt/homebrew/bin/herdr"
local HERDR_TITLE = "Herdr"

local function frontPID()
	local app = hs.application.frontmostApplication()
	return app and app:pid()
end

local function appWindow(app)
	local win = app:mainWindow()
	if win and win:isStandard() then return win end
	for _, candidate in ipairs(app:allWindows()) do
		if candidate:isStandard() then return candidate end
	end
end

local emacsBusy = false
local function emacsDone()
	emacsBusy = false
end

local function mayFocus(app, origin)
	local front = frontPID()
	return not front or front == origin or front == app:pid()
end

local function focusEmacsWindow(app, origin, id)
	if not mayFocus(app, origin) then return emacsDone() end
	local function nativeFocus()
		if mayFocus(app, origin) then
			local win = appWindow(app)
			if win then win:unminimize():focus() else app:activate() end
		end
		emacsDone()
	end
	if not id then return nativeFocus() end
	if not util.task(util.OMNIWMCTL, { "window", "focus", id }, function(code)
		if code ~= 0 then return nativeFocus() end
		emacsDone()
	end) then nativeFocus() end
end

local function queryEmacs(app, callback)
	util.queryWindows({ "--bundle-id", EMACS, "--sort", "mru", "--fields", "id,pid" }, function(windows)
		for _, win in ipairs(windows or {}) do
			if win.pid == app:pid() then return callback(win.id) end
		end
		callback()
	end)
end

local function awaitEmacsFrame(app, origin, attempt)
	if not mayFocus(app, origin) then return emacsDone() end
	queryEmacs(app, function(id)
		if id then return focusEmacsWindow(app, origin, id) end
		if attempt < 6 then
			return hs.timer.doAfter(0.12, function() awaitEmacsFrame(app, origin, attempt + 1) end)
		end
		if not appWindow(app) and mayFocus(app, origin) then hs.alert.show("Emacs: окно не появилось") end
		focusEmacsWindow(app, origin)
	end)
end

-- Check inside Emacs before creating a frame. Accessibility only sees the current Space.
local ensureFrame = [[
(let ((frame (catch 'gui
               (dolist (f (frame-list))
                 (when (display-graphic-p f) (throw 'gui f))))))
  (unless frame (setq frame (make-frame '((window-system . ns)))))
  (select-frame-set-input-focus frame)
  t)
]]

local function openEmacsFrame(app, origin)
	if not mayFocus(app, origin) then return emacsDone() end
	local function fallback(err)
		if not mayFocus(app, origin) then return emacsDone() end
		if not appWindow(app) and not app:selectMenuItem({ "File", "New Frame" }) then
			hs.alert.show("Emacs: " .. util.errorLine(err, "не удалось создать окно"))
			return emacsDone()
		end
		awaitEmacsFrame(app, origin, 1)
	end
	if not util.task(EMACSCLIENT, { "--timeout=2", "--eval", ensureFrame }, function(code, _, err)
		if code ~= 0 then return fallback(err) end
		awaitEmacsFrame(app, origin, 1)
	end) then fallback() end
end

function M.focusEmacs(launch)
	if emacsBusy then return end
	local app = hs.application.get(EMACS)
	emacsBusy = true
	if not app then
		if not launch then return emacsDone() end
		if not util.task(HOME .. "/.local/bin/doom-mac", {}, function(code, _, err)
			if code ~= 0 then
				hs.alert.show("Doom Emacs: " .. util.errorLine(err, code))
				return emacsDone()
			end
			hs.timer.doAfter(0.6, emacsDone)
		end) then emacsDone() end
		return
	end

	local origin = frontPID()
	if app:isHidden() then
		app:unhide()
		app:activate()
	end
	queryEmacs(app, function(id)
		if id or appWindow(app) then return focusEmacsWindow(app, origin, id) end
		openEmacsFrame(app, origin)
	end)
end

local function kittySocket(app)
	local tmp = os.getenv("TMPDIR") or "/tmp/"
	local path = tmp:gsub("/+$", "") .. "/kitty-" .. app:pid()
	if hs.fs.attributes(path, "mode") == "socket" then return "unix:" .. path end
end

local herdrBusy = false

function M.focusHerdr()
	if herdrBusy then return end
	if not hs.fs.attributes(HERDR) then
		hs.alert.show("Herdr TUI: brew install herdr")
		return
	end
	herdrBusy = true
	local origin = frontPID()
	local match = "cmdline:^" .. HERDR .. "$"
	local targets = {}
	for _, app in ipairs(hs.application.applicationsForBundleID(KITTY)) do
		local socket = kittySocket(app)
		if socket then targets[#targets + 1] = { app = app, socket = socket } end
	end
	local function done()
		herdrBusy = false
	end
	local function focusWindow(app, attempts)
		util.queryWindows({ "--bundle-id", KITTY, "--fields", "id,pid,title" }, function(windows)
			for _, win in ipairs(windows or {}) do
				if win.title == HERDR_TITLE and (not app or win.pid == app:pid()) then
					local target = app or hs.application.get(win.pid)
					if not target or not mayFocus(target, origin) then return done() end
					local function focused(code)
						if code ~= 0 and mayFocus(target, origin) then target:activate() end
						done()
					end
					if not util.task(util.OMNIWMCTL, { "window", "focus", win.id }, focused) then focused(1) end
					return
				end
			end
			if windows and attempts > 1 then
				return hs.timer.doAfter(0.12, function() focusWindow(app, attempts - 1) end)
			end
			if app and mayFocus(app, origin) then app:activate() end
			done()
		end)
	end
	local function launched(code, err, app)
		if code ~= 0 then
			hs.alert.show("Herdr TUI: " .. util.errorLine(err, code))
			return done()
		end
		focusWindow(app, app and 5 or 12)
	end
	if #targets == 0 then
		if not util.task("/usr/bin/open", { "-n", "-a", KITTY_APP, "--args", "--title=" .. HERDR_TITLE,
			"--directory=" .. HOME, HERDR }, function(code, _, err) launched(code, err) end) then done() end
		return
	end
	local function launch(target)
		if not util.task(KITTEN, { "@", "--to", target.socket, "launch", "--type=os-window",
			"--focus-existing=" .. match, "--os-window-title=" .. HERDR_TITLE, "--cwd=" .. HOME, HERDR },
			function(code, _, err) launched(code, err, target.app) end) then done() end
	end
	if #targets == 1 then return launch(targets[1]) end

	local function focusExisting(index)
		local target = targets[index]
		if not target then return launch(targets[1]) end
		if not util.task(KITTEN, { "@", "--to", target.socket, "focus-window", "--match", match }, function(code)
			if code == 0 then return focusWindow(target.app, 5) end
			focusExisting(index + 1)
		end) then done() end
	end
	focusExisting(1)
end

local function windowIDs(app)
	local ids = {}
	for _, win in ipairs(app:allWindows()) do
		local id = win:id()
		if id then ids[id] = true end
	end
	return ids
end

local kittyPending = 0
local kittyBusy = false
local runKitty

local function kittyDone()
	kittyBusy = false
	if kittyPending > 0 then hs.timer.doAfter(0, runKitty) end
end

local function waitForKitty(attempt)
	local app = hs.application.get(KITTY)
	if (app and appWindow(app)) or attempt >= 20 then return kittyDone() end
	hs.timer.doAfter(0.1, function() waitForKitty(attempt + 1) end)
end

local function launchKitty()
	if not hs.application.launchOrFocusByBundleID(KITTY) then
		hs.alert.show("Kitty: запуск не удался")
		return kittyDone()
	end
	waitForKitty(1)
end

local function kittyFallback(pid, origin, attempt)
	local app = hs.application.get(pid)
	if not app then
		app = hs.application.get(KITTY)
		if not app then return launchKitty() end
		pid = app:pid()
	end
	if not mayFocus(app, origin) then return kittyDone() end
	if frontPID() == pid then
		-- Use Kitty's native New OS Window shortcut.
		hs.eventtap.keyStroke({ "cmd" }, util.key("n"), 0, app)
		return kittyDone()
	end
	if attempt >= 8 then
		hs.alert.show("Kitty: не удалось активировать приложение")
		return kittyDone()
	end
	if attempt == 1 then
		app:unhide()
		app:activate()
	end
	hs.timer.doAfter(0.05, function() kittyFallback(pid, origin, attempt + 1) end)
end

runKitty = function()
	if kittyBusy or kittyPending == 0 then return end
	kittyBusy = true
	kittyPending = kittyPending - 1
	local running = hs.application.applicationsForBundleID(KITTY)
	if #running == 0 then return launchKitty() end

	local origin = frontPID()
	local app = running[1]
	for _, candidate in ipairs(running) do
		if candidate:pid() == origin then
			app = candidate
			break
		end
	end
	local socket = kittySocket(app)
	if not socket and app:pid() ~= origin then
		for _, candidate in ipairs(running) do
			local candidateSocket = kittySocket(candidate)
			if candidateSocket then
				app, socket = candidate, candidateSocket
				break
			end
		end
	end
	local pid = app:pid()
	if not socket then return kittyFallback(pid, origin, 1) end

	local previous = windowIDs(app)
	local function fallback()
		local current = hs.application.get(pid)
		if current then
			for id in pairs(windowIDs(current)) do
				if not previous[id] then
					if mayFocus(current, origin) then current:activate() end
					return kittyDone()
				end
			end
		end
		kittyFallback(pid, origin, 1)
	end

	local timeout, finished
	local task = util.task(KITTEN, { "@", "--to", socket, "launch", "--type=os-window", "--cwd=" .. HOME },
		function(code)
			if finished then return end
			finished = true
			timeout:stop()
			if code ~= 0 then return hs.timer.doAfter(0.12, fallback) end
			local current = hs.application.get(pid)
			if current and mayFocus(current, origin) then current:activate() end
			kittyDone()
		end)
	if not task then return fallback() end
	timeout = hs.timer.doAfter(1.5, function()
		finished = true
		task:terminate()
		hs.timer.doAfter(0.12, fallback)
	end)
end

function M.newKittyWindow()
	kittyPending = kittyPending + 1
	runKitty()
end

return M
