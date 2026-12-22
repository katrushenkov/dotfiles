-- Shared Hammerspoon helpers.

local M = {}

-- OmniWM CLI path.
M.OMNIWMCTL = "/opt/homebrew/bin/omniwmctl"

-- Keep running tasks alive until they finish.
local tasks = {}

-- Collect streamed output for tasks that can exceed the pipe buffer.
function M.task(path, args, onDone, streamOutput)
	local task
	local chunks, errors = {}, {}
	local function done(code, out, err)
		tasks[task] = nil
		if streamOutput then
			chunks[#chunks + 1] = out
			out = table.concat(chunks)
			errors[#errors + 1] = err
			err = table.concat(errors)
		end
		if onDone then onDone(code, out, err) end
	end
	if streamOutput then
		task = hs.task.new(path, done, function(_, out, err)
			chunks[#chunks + 1] = out
			errors[#errors + 1] = err
			return true
		end, args or {})
	else
		task = hs.task.new(path, done, args or {})
	end
	if not task then
		hs.alert.show("not found: " .. path)
		return nil
	end
	tasks[task] = true
	if not task:start() then
		tasks[task] = nil
		hs.alert.show("failed to start: " .. path)
		return nil
	end
	return task
end

-- Physical ANSI US key codes work with every active layout.
local ANSI = {
	a = 0, s = 1, d = 2, f = 3, h = 4, g = 5, z = 6, x = 7, c = 8, v = 9,
	b = 11, q = 12, w = 13, e = 14, r = 15, y = 16, t = 17,
	["1"] = 18, ["2"] = 19, ["3"] = 20, ["4"] = 21, ["6"] = 22, ["5"] = 23,
	["="] = 24, ["9"] = 25, ["7"] = 26, ["-"] = 27, ["8"] = 28, ["0"] = 29,
	["]"] = 30, o = 31, u = 32, ["["] = 33, i = 34, p = 35, l = 37, j = 38,
	["'"] = 39, k = 40, [";"] = 41, ["\\"] = 42, [","] = 43, ["/"] = 44,
	n = 45, m = 46, ["."] = 47, ["`"] = 50,
}

-- Leave named keys and numeric key codes unchanged.
function M.key(k)
	if type(k) == "string" and #k == 1 then
		return ANSI[k:lower()] or k
	end
	return k
end

function M.errorLine(err, fallback)
	return (err or ""):match("[^\r\n]+") or tostring(fallback)
end

function M.queryWindows(selectors, callback)
	local args = { "query", "windows" }
	for _, value in ipairs(selectors) do args[#args + 1] = value end
	args[#args + 1] = "--format"
	args[#args + 1] = "json"
	if not M.task(M.OMNIWMCTL, args, function(code, out, err)
		if code ~= 0 then return callback(nil, M.errorLine(err, code)) end
		local ok, data = pcall(hs.json.decode, out or "")
		local result = ok and type(data) == "table" and data.result
		local payload = type(result) == "table" and result.payload
		local windows = type(payload) == "table" and payload.windows
		if type(windows) ~= "table" then return callback(nil, "invalid windows reply") end
		callback(windows)
	end) then callback(nil, "omniwmctl unavailable") end
end

return M
