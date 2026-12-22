-- Check the whole config before reload. The chooser reads its items on demand.
local M = {}
local DEBOUNCE = 0.5
local SKIP = { ["chooser_items.lua"] = true }

local function isModule(name)
	return name:match("^[%w_%-]+%.lua$") and not SKIP[name]
end

local function check()
	local paths = { ["init.lua"] = true }
	for name in hs.fs.dir(hs.configdir) do
		if isModule(name) then paths[name] = true end
	end
	for name in pairs(paths) do
		local chunk, err = loadfile(hs.configdir .. "/" .. name)
		if not chunk then
			hs.alert.show("Hammerspoon: reload отменён\n" .. tostring(err), 8)
			return
		end
	end
	hs.reload()
end

local timer = hs.timer.delayed.new(DEBOUNCE, check)

M.watcher = hs.pathwatcher.new(hs.configdir, function(paths)
	for _, path in ipairs(paths) do
		local name = path:match("[^/]+$") or ""
		if isModule(name) then
			timer:start()
			return
		end
	end
end):start()

return M
