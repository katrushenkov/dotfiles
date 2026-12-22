local util = require("util")

local M = {}
local READ_DELAY = 0.35 -- Allow Electron, JetBrains and remote apps to read Cmd+V.
local KEY_DELAY = 0.05
local keys = { tab = 48, ["return"] = 36, enter = 36, space = 49 }
local pending, restoreTimer, actionTimer

function M.target(window)
	if not window then return {} end
	local app = window:application()
	return { pid = app and app:pid(), id = window:id() }
end

function M.focusedWindow()
	local target = M.target(hs.window.focusedWindow())
	if target.pid and target.id then return ("%d %d"):format(target.pid, target.id) end
	return ""
end

function M.focusedApp(target)
	if not target.pid or not target.id then return end
	local app = hs.application.frontmostApplication()
	if not app or app:pid() ~= target.pid then return end
	local window = app:focusedWindow()
	if window and window:id() == target.id then return app end
end

local function cancelAction()
	if actionTimer then actionTimer:stop() end
	actionTimer = nil
end

local function restore()
	local snapshot = pending
	pending, restoreTimer = nil, nil
	if not snapshot or hs.pasteboard.changeCount() ~= snapshot.count then return end
	if snapshot.data and next(snapshot.data) then
		hs.pasteboard.writeAllData(snapshot.data)
	else
		hs.pasteboard.clearContents()
	end
end

local function putTemporary(text)
	local count = hs.pasteboard.changeCount()
	local snapshot = pending
	if not snapshot or snapshot.count ~= count then
		snapshot = { data = hs.pasteboard.readAllData() }
	end

	if hs.pasteboard.changeCount() ~= count then return false end
	if not hs.pasteboard.writeAllData({
		["public.utf8-plain-text"] = text,
		["org.nspasteboard.TransientType"] = "",
	}) then
		return false
	end
	snapshot.count = hs.pasteboard.changeCount()
	pending = snapshot
	if restoreTimer then restoreTimer:stop() end
	restoreTimer = nil
	return true
end

local function parse(action, payload)
	if action == "paste" then return { { paste = payload } } end
	if action ~= "autotype" then return end
	local steps = {}
	for line in payload:gmatch("[^\n]+") do
		local verb, arg = line:match("^(%a+) (.*)$")
		local step
		if verb == "paste" and arg:match("^[%w+/]*=?=?$") then
			local text = hs.base64.decode(arg)
			if type(text) ~= "string" then return end
			step = { paste = text }
		elseif verb == "key" and keys[arg] then
			step = { key = keys[arg] }
		elseif verb == "delay" and arg:match("^%d+%.?%d*$") then
			local delay = tonumber(arg)
			if not delay or delay > 60 then return end
			step = { delay = delay }
		else
			return
		end
		steps[#steps + 1] = step
	end
	if #steps > 0 then return steps end
end

function M.deliver(action, payload, pid, id, restoreDelay, startDelay)
	if type(payload) ~= "string" then return false end
	if action == "copy" then
		cancelAction()
		if restoreDelay and restoreDelay > 0 then
			if not putTemporary(payload) then return false end
			restoreTimer = hs.timer.doAfter(restoreDelay, restore)
			return true
		end
		if not hs.pasteboard.setContents(payload) then return false end
		if restoreTimer then restoreTimer:stop() end
		pending, restoreTimer = nil, nil
		return true
	end

	local steps = parse(action, payload)
	if not steps then return false end
	cancelAction()

	local target = { pid = pid, id = id }
	local index = 1
	local function advance()
		actionTimer = nil
		local step = steps[index]
		if not step then return end
		local app = M.focusedApp(target)
		if not app then
			hs.alert.show("Paste cancelled: the original window is no longer focused")
			return
		end

		local pause = step.delay or KEY_DELAY
		if step.paste then
			if not putTemporary(step.paste) then
				hs.alert.show("Paste cancelled: could not write to the clipboard")
				return
			end
			app = M.focusedApp(target)
			if not app then
				restore()
				hs.alert.show("Paste cancelled: the original window is no longer focused")
				return
			end
			hs.eventtap.keyStroke({ "cmd" }, util.key("v"), 20000, app)
			pause = READ_DELAY
			restoreTimer = hs.timer.doAfter(math.max(restoreDelay or 0, READ_DELAY), restore)
		elseif step.key then
			hs.eventtap.keyStroke({}, step.key, 20000, app)
		end

		index = index + 1
		if steps[index] then actionTimer = hs.timer.doAfter(pause, advance) end
	end
	actionTimer = hs.timer.doAfter(startDelay or 0.15, advance)
	return true
end

function M.pasteText(text, target)
	target = target or M.target(hs.window.focusedWindow())
	return M.deliver("paste", text, target.pid, target.id)
end

return M
