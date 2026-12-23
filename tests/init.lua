-- Minimal init to test a REAL plugin under development, without the user's
-- config. Prevents tests from depending on (or breaking) the user's setup.
--
-- Copy into the plugin project as `tests/init.lua`. Run from the project root:
--   nvim --headless -u tests/init.lua -l tests/<module>_test.lua +qa!
--
-- The plugin root (parent of tests/) is prepended to 'runtimepath', so
-- `require('<lib>')` resolves the code under test.

local plugin_root = vim.fs.dirname(vim.fs.dirname(debug.getinfo(1, 'S').source:sub(2)))
vim.opt.runtimepath:prepend(plugin_root)

-- Isolate writes so tests never touch the user's real state:
vim.opt.swapfile = false
vim.opt.backup = false
vim.opt.writebackup = false
vim.opt.undofile = false

-- Quiet: no LSP/log noise during test runs
-- (vim.lsp.set_log_level is deprecated in 0.12; use the new log API when present)
if vim.lsp.log and vim.lsp.log.set_level then
  vim.lsp.log.set_level('off')
end

-- Required when tests drive plugins that check the terminal (e.g. image or
-- terminal-detection code paths): headless has no TTY, so guard those tests
-- instead of forcing it.
