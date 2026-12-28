-- Remember the input source per app. Inspect with inputByApp.dump().
local M = {}

local US = "com.apple.keylayout.US"
local RU = "com.apple.keylayout.Russian"
local SETTINGS_KEY = "inputByApp.memory"

local force = {
	["net.kovidgoyal.kitty-quick-access"] = US,
}
local ignore = {
	["org.hammerspoon.Hammerspoon"] = true,
	["com.apple.Spotlight"] = true,
}

local memory = hs.settings.get(SETTINGS_KEY) or {}
local active
local pending

local function remember(id, source)
	if source and memory[id] ~= source then
		memory[id] = source
		hs.settings.set(SETTINGS_KEY, memory)
	end
end

local function frontApp()
	return hs.application.frontmostApplication()
end

local function isFront(state)
	local front = frontApp()
	return front and front:pid() == state.pid
end

local function apply(state, source)
	if hs.keycodes.currentSourceID() ~= source and not hs.keycodes.currentSourceID(source) then return false end
	state.source = source
	return true
end

local function commit()
	if pending then
		remember(pending.state.id, pending.source)
		pending.state.source = pending.source
		pending = nil
	end
end

local settle = hs.timer.delayed.new(0.06, function()
	if pending and active == pending.state and isFront(active)
		and hs.keycodes.currentSourceID() == pending.source then
		commit()
	else
		pending = nil
	end
end)

local function activate(app)
	local id = app:bundleID()
	local state = { id = id, pid = app:pid() }
	if not isFront(state) then return end
	commit()
	settle:stop()
	active = state
	if id and not ignore[id] then
		local want = force[id] or memory[id] or US
		if not apply(state, want) and not apply(state, US) then state.source = hs.keycodes.currentSourceID() end
	end
end

hs.keycodes.inputSourceChanged(function()
	local state = active
	if not state or not state.id or ignore[state.id] or not isFront(state) then return end
	if force[state.id] then
		apply(state, force[state.id])
		return
	end
	local source = hs.keycodes.currentSourceID()
	if source == state.source then
		pending = nil
		settle:stop()
	elseif source then
		pending = { state = state, source = source }
		settle:start()
	end
end)

M.watcher = hs.application.watcher.new(function(_, event, app)
	if event == hs.application.watcher.activated and app then activate(app) end
end):start()

local front = frontApp()
if front then
	-- Observe the startup layout without switching it during reload.
	active = { id = front:bundleID(), pid = front:pid(), source = hs.keycodes.currentSourceID() }
end

function M.toggle()
	local app = frontApp()
	if not app then return end
	local id = app:bundleID()
	if id and force[id] then return end
	local state = { id = id, pid = app:pid() }
	local source = hs.keycodes.currentSourceID() == US and RU or US
	if apply(state, source) then
		pending = nil
		settle:stop()
		active = state
		if id and not ignore[id] then remember(id, source) end
	else
		hs.alert.show("Раскладка недоступна: " .. source)
	end
end

function M.dump()
	for id, source in pairs(memory) do print(id, source) end
end

function M.reset()
	pending = nil
	settle:stop()
	memory = {}
	hs.settings.set(SETTINGS_KEY, memory)
end

return M
