if vim.fn.has("linux") == 1 then
  require("config.remote_clipboard").setup()
end
-- Options are automatically loaded before lazy.nvim startup
-- Default options that are always set: https://github.com/LazyVim/LazyVim/blob/main/lua/lazyvim/config/options.lua
vim.filetype.add({
  filename = {
    [".yamllint"] = "yaml",
    [".yamlfmt"] = "yaml",
  },
})

vim.opt.relativenumber = false
vim.opt.spell = false
vim.opt.spelllang = {}
vim.opt.number = true
vim.opt.wrap = true
vim.opt.timeoutlen = 300
vim.g.autoformat = false
vim.opt.swapfile = false
vim.opt.backup = false
vim.opt.writebackup = false
vim.opt.autowrite = false
vim.opt.autowriteall = false
