-- hidutil maps Caps Lock to F18. Hold for the Hyper modal or tap for Escape.
-- Hyper works inside Hammerspoon and leaves ordinary modifiers free for synthetic shortcuts.
-- Keep Caps Lock Key set to Caps Lock in System Settings. No Action takes precedence over hidutil.

local util = require("util")

local M = {}

local TAP_TIMEOUT = 0.3 -- Longer holds never send Escape.

-- Apply per HID service. Preserve the Fn-to-Ctrl mapping from System Settings.
local MATCHING = '{"PrimaryUsagePage":1,"PrimaryUsage":6}'
local MAPPING = '{"UserKeyMapping":['
	.. '{"HIDKeyboardModifierMappingSrc":0x700000039,"HIDKeyboardModifierMappingDst":0x70000006D},' -- CapsLock → F18
	.. '{"HIDKeyboardModifierMappingSrc":0xFF00000003,"HIDKeyboardModifierMappingDst":0x7000000E4},' -- Fn → Right Ctrl
	.. '{"HIDKeyboardModifierMappingSrc":0xFF0100000003,"HIDKeyboardModifierMappingDst":0x7000000E0}' -- → Left Ctrl
	.. "]}"

local modal = hs.hotkey.modal.new()
local used, pressedAt = false, 0

local log = hs.logger.new("hyper", "warning")

-- Skip concurrent runs of a named HID task.
local function runTask(name, path, args, onDone)
	if M[name] then return false end
	M[name] = util.task(path, args, function(code, out, err)
		M[name] = nil
		onDone(code, out, err)
	end, true)
	return M[name] ~= nil
end

-- Check each keyboard for Caps Lock mapped to No Action. Query HID drivers asynchronously.
local CAPS, NO_ACTION = "30064771129", "30064771072"
local function checkSettings()
	-- Filter ioreg before returning its output to hs.task.
	runTask("checkTask", "/bin/sh", { "-c", "/usr/sbin/ioreg -r -c AppleHIDKeyboardEventDriverV2 -l -w0"
		.. " | /usr/bin/grep -o 'HIDKeyboardModifierMappingPairs\"=([^)]*)'" },
		function(_, out)
			for pair in (out or ""):gmatch("{[^{}]*MappingSrc[^{}]*}") do
				if pair:find('MappingSrc"=' .. CAPS, 1, true) and pair:find('MappingDst"=' .. NO_ACTION, 1, true) then
					hs.alert.show("Hyper: в System Settings Caps Lock Key = \"No Action\" — верни \"Caps Lock\"", 6)
					return
				end
			end
		end)
end

local applyAgain = false
local function applyMapping()
	if M.applyTask then
		applyAgain = true
		return
	end
	runTask("applyTask", "/usr/bin/hidutil", { "property", "--matching", MATCHING, "--set", MAPPING },
		function(code, _, err)
			if code == 0 then checkSettings() else log.w("hidutil property: " .. util.errorLine(err, code)) end
			if applyAgain then
				applyAgain = false
				applyMapping()
			end
		end)
end

-- Another key makes this a chord rather than an Escape tap.
local keyTap = hs.eventtap.new({ hs.eventtap.event.types.keyDown }, function()
	used = true
end)

M.f18 = hs.hotkey.bind({}, "f18", function()
	used, pressedAt = false, hs.timer.absoluteTime()
	keyTap:start()
	modal:enter()
end, function()
	modal:exit()
	keyTap:stop()
	if not used and hs.timer.absoluteTime() - pressedAt < TAP_TIMEOUT * 1e9 then
		hs.eventtap.keyStroke({}, "escape", 0)
	end
end)

-- M.bind([mods,] key, fn [, repeat]) binds keys within the modal.
-- Mark the chord used here too because a registered hotkey can consume keyDown.
function M.bind(mods, key, fn, rep)
	if type(mods) ~= "table" then
		mods, key, fn, rep = {}, mods, key, fn
	end
	local pressed = function()
		used = true
		fn()
	end
	local repeated
	if rep then
		repeated = function()
			used = true
			if type(rep) == "function" then rep() else fn() end
		end
	end
	modal:bind(mods, util.key(key), pressed, nil, repeated)
end

M.reapply = applyMapping

-- Restore the hidutil mapping after wake.
M.wakeWatcher = hs.caffeinate.watcher.new(function(event)
	if event == hs.caffeinate.watcher.systemDidWake then
		modal:exit()
		keyTap:stop()
		used = true
		applyMapping()
	end
end):start()

-- Poll service IDs for both USB and Bluetooth keyboards.
local knownServices
local function pollKeyboards(startup)
	local started = runTask("listTask", "/usr/bin/hidutil", { "list", "--ndjson", "--matching", MATCHING },
		function(code, out, err)
			if code ~= 0 then
				log.w("hidutil list: " .. util.errorLine(err, code))
				if startup then applyMapping() end
				return
			end
			local ids = {}
			for line in (out or ""):gmatch("[^\r\n]+") do
				local ok, record = pcall(hs.json.decode, line)
				if not ok or type(record) ~= "table" or (record.type == "service" and not record.IORegistryEntryID) then
					log.w("hidutil list returned invalid NDJSON")
					if startup then applyMapping() end
					return
				end
				if record.type == "service" then ids[record.IORegistryEntryID] = true end
			end
			local fresh = startup
			for id in pairs(ids) do
				if not knownServices or not knownServices[id] then fresh = true end
			end
			if next(ids) then knownServices = ids end
			if fresh then applyMapping() end
		end)
	if not started and startup then applyMapping() end
end

M.keyboardTimer = hs.timer.doEvery(10, pollKeyboards)
pollKeyboards(true)

return M
