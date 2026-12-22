-- Hyper + 1…0, -, = → F1…F12.
-- Fn is remapped to Ctrl. The media row sends systemDefined events, so map Hyper+digits to F1–F12.

local keys = { "1", "2", "3", "4", "5", "6", "7", "8", "9", "0", "-", "=" }

for i, key in ipairs(keys) do
	hyperF18.bind(key, function()
		hs.eventtap.keyStroke({}, "f" .. i, 0)
	end)
end
