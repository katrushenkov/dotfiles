-- Раскладка по приложениям: каждое приложение помнит свою последнюю раскладку,
-- при переключении на него она восстанавливается (как per-window layout на Linux).
--
-- Запоминание — через hs.keycodes.inputSourceChanged: любая смена раскладки
-- (системный шорткат, Hyper+Space, Hyper+B) записывается за frontmost-приложением.
-- Так не важен порядок событий activated/deactivated у application.watcher.
-- Память по bundle ID в hs.settings — переживает reload и перезапуск.
--
-- Отладка: hs -c 'inputByApp.dump()', сброс: hs -c 'inputByApp.reset()'.

local M = {}

local US = "com.apple.keylayout.US"
local SETTINGS_KEY = "inputByApp.memory"

-- Раскладка для приложения, которое ещё ничего не запомнило.
local DEFAULT = US

-- Всегда эта раскладка при переключении на приложение, память игнорируется.
-- Например: ["net.kovidgoyal.kitty"] = US.
local force = {
	-- popup terminal-picker (kitty panel): fzf всегда с US
	["net.kovidgoyal.kitty-quick-access"] = US,
}

-- Не трогать раскладку вовсе (ни запоминать, ни восстанавливать).
local ignore = {
	["org.hammerspoon.Hammerspoon"] = true, -- chooser, алерты
	["com.apple.Spotlight"] = true,
}

local memory = hs.settings.get(SETTINGS_KEY) or {}

local function save()
	hs.settings.set(SETTINGS_KEY, memory)
end

local function frontBundle()
	local app = hs.application.frontmostApplication()
	return app and app:bundleID()
end

hs.keycodes.inputSourceChanged(function()
	local id = frontBundle()
	if not id or ignore[id] or force[id] then return end
	local source = hs.keycodes.currentSourceID()
	if memory[id] ~= source then
		memory[id] = source
		save()
	end
end)

M.watcher = hs.application.watcher.new(function(_, event, app)
	if event ~= hs.application.watcher.activated or not app then return end
	local id = app:bundleID()
	if not id or ignore[id] then return end
	local want = force[id] or memory[id] or DEFAULT
	if hs.keycodes.currentSourceID() ~= want then
		hs.keycodes.currentSourceID(want)
	end
end)
M.watcher:start()

function M.dump()
	for id, source in pairs(memory) do print(id, source) end
end

function M.reset()
	memory = {}
	save()
end

return M
