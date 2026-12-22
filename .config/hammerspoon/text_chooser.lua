-- Hyper+X snippets and actions from chooser_items.lua.

local util = require("util")
local pickerPaste = require("picker_paste")

local M = {}

local ITEMS_FILE = hs.configdir .. "/chooser_items.lua"
local USAGE_KEY = "textChooser.usage" -- Selection count by ID.


-- Wait up to one second for Shift to be released before typing.
local function typeWhenShiftReleased(text, target, tries)
	tries = tries or 50
	if hs.eventtap.checkKeyboardModifiers().shift then
		if tries > 0 then hs.timer.doAfter(0.02, function() typeWhenShiftReleased(text, target, tries - 1) end) end
		return
	end
	local app = pickerPaste.focusedApp(target)
	if app then hs.eventtap.keyStrokes(text, app) end
end

local items, prevWin, prevTarget = {}, nil, {}

M.pasteText = pickerPaste.pasteText

local function loadItems()
	local ok, res = pcall(dofile, ITEMS_FILE)
	if not ok or type(res) ~= "table" then
		hs.alert.show("chooser_items.lua: " .. tostring(res), 5)
		return items -- Keep the previous working list.
	end
	return res
end

local function itemId(item)
	return item.id or item.text
end

-- Expand placeholders. A cancelled input dialog returns nil.
local function expand(s)
	local cancelled = false
	local out = s:gsub("{(%a+):?([^}]*)}", function(name, arg)
		if cancelled then return nil end
		if name == "date" then return os.date("%Y-%m-%d") end
		if name == "time" then return os.date("%H:%M") end
		if name == "datetime" then return os.date("%Y-%m-%d %H:%M") end
		if name == "clipboard" then return hs.pasteboard.getContents() or "" end
		if name == "input" then
			hs.focus()
			local button, value = hs.dialog.textPrompt("Hyper+X", arg ~= "" and arg or "Значение:", "", "OK", "Отмена")
			if button ~= "OK" then
				cancelled = true
				return nil
			end
			return value
		end
		return nil -- Keep unknown placeholders verbatim.
	end)
	if cancelled then return nil end
	-- Restore focus after the input dialog.
	if out ~= s and prevWin then prevWin:focus() end
	return out
end

local function runShell(cmd)
	util.task(os.getenv("SHELL") or "/bin/zsh", { "-lc", cmd }, function(code, _, err)
		if code ~= 0 then
			hs.alert.show("shell (" .. code .. "): " .. ((err or ""):match("[^\n]+") or cmd), 5)
		end
	end)
end

-- mode: "paste" (Enter), "copy" (⌥Enter), "type" (⇧Enter)
local function deliver(text, mode)
	if mode == "copy" then
		if pickerPaste.deliver("copy", text) then hs.alert.show("Скопировано") end
	elseif mode == "type" then
		typeWhenShiftReleased(text, prevTarget)
	else
		M.pasteText(text, prevTarget)
	end
end

local function perform(item, mode)
	if item.fn then
		item.fn(prevTarget)
	elseif item.shell then
		if mode == "copy" then return deliver(item.shell, "copy") end
		runShell(item.shell)
	elseif item.open then
		local target = expand(item.open)
		if not target then return end
		if mode == "copy" then return deliver(target, "copy") end
		util.task("/usr/bin/open", { target })
	elseif item.app then
		if not hs.application.launchOrFocusByBundleID(item.app) then
			hs.alert.show("not installed: " .. item.app)
		end
	else
		local text = expand(item.paste or item.text)
		if text then deliver(text, mode) end
	end
end

local function describe(item)
	if item.subText and item.subText ~= "" then return item.subText end
	if item.shell then return "shell: " .. item.shell end
	if item.open then return "open: " .. item.open end
	if item.app then return "app: " .. item.app end
	if item.fn then return "lua" end
	return ""
end

-- Sort by frequency, then by file order.
local function buildChoices()
	local usage = hs.settings.get(USAGE_KEY) or {}
	local order = {}
	for i, item in ipairs(items) do
		order[#order + 1] = { i = i, n = usage[itemId(item)] or 0 }
	end
	table.sort(order, function(a, b)
		if a.n ~= b.n then return a.n > b.n end
		return a.i < b.i
	end)
	local choices = {}
	for _, o in ipairs(order) do
		local item = items[o.i]
		-- Pass strings and the item index to hs.chooser.
		choices[#choices + 1] = { text = item.text, subText = describe(item), idx = o.i }
	end
	return choices
end

local function bump(item)
	local usage = hs.settings.get(USAGE_KEY) or {}
	local id = itemId(item)
	usage[id] = (usage[id] or 0) + 1
	hs.settings.set(USAGE_KEY, usage)
end

local chooser = hs.chooser.new(function(choice)
	if not choice then return end
	local item = items[choice.idx]
	if not item then return end
	local m = hs.eventtap.checkKeyboardModifiers()
	local mode = m.alt and "copy" or m.shift and "type" or "paste"
	bump(item)
	perform(item, mode)
end)
chooser:searchSubText(true)
M.chooser = chooser

function M.show()
	prevWin = hs.window.focusedWindow()
	prevTarget = pickerPaste.target(prevWin)
	items = loadItems()
	chooser:choices(buildChoices())
	chooser:query("")
	chooser:show()
end

-- Reset usage with hs -c 'textChooser.resetUsage()'.
function M.resetUsage()
	hs.settings.clear(USAGE_KEY)
end

return M
