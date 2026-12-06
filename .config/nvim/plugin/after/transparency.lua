-- Make highlight groups transparent while preserving their other attributes
local function make_transparent(name)
	local ok, hl = pcall(vim.api.nvim_get_hl, 0, { name = name, link = false })
	if ok then
		hl.bg = nil
		vim.api.nvim_set_hl(0, name, hl)
	end
end

local groups = {
	-- transparent background
	"Normal",
	"NormalFloat",
	"FloatBorder",
	"Pmenu",
	"Terminal",
	"EndOfBuffer",
	"FoldColumn",
	"Folded",
	"SignColumn",
	"LineNr",
	"CursorLineNr",
	"StatusLine",
	"StatusLineNC",
	"NormalNC",
	"WhichKeyFloat",
	-- snacks.nvim (picker, explorer, zen, image, notifier history — all floating windows)
	"SnacksNormal",
	"SnacksNormalNC",
	"SnacksWinBar",
	"SnacksTitle",
	"SnacksFooter",
	"SnacksWinSeparator",
	"SnacksNotifierHistory",
}

-- The current line goes see-through too, leaving its number to mark it.
-- Snacks pickers mark their selection with Visual, so they keep a highlight.
table.insert(groups, "CursorLine")

for _, name in ipairs(groups) do
	make_transparent(name)
end
