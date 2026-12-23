-- SPDX-License-Identifier: GPL-3.0-or-later
-- Copyright (c) 2026 Victor Raton
-- manguezal.nvim — git worktrees for the editor you're in.
--
--   ∅  no worktree (main checkout)
--   wt:<name>  inside a linked worktree
--
-- Core is git-only (no plugin dependencies). Optional integrations: telescope
-- (picker), vim-fugitive (status follows the switch), opencode.nvim (the chat
-- session follows the switch).

local git = require('manguezal.git')
local statusline = require('manguezal.statusline')

local M = { statusline = statusline }

---@class ManguezalConfig
local defaults = {
  -- picker backend: 'auto' | 'telescope' | false
  picker = 'auto',
  integrations = {
    -- make the fugitive status follow the editor's worktree switch
    fugitive = true,
    -- make the opencode chat session follow the switch + register /worktree
    opencode = true,
  },
  keymaps = {
    create = '<leader>oW', -- create worktree (2 prompts) + open a session in it
    list = '<leader>oL',   -- worktree picker
  },
  -- statusline autocmds that invalidate cwd-keyed caches; set to false to
  -- manage invalidation yourself (e.g. M.invalidate())
  autocmds = true,
}

-- Live config after setup(); kept public so tests assert real state.
M.config = vim.deepcopy(defaults)

-- whether setup() ran (drives :checkhealth manguezal)
M._setup_done = false

---Merge user options over defaults and activate the plugin.
---@param opts? ManguezalConfig
---@return table M
function M.setup(opts)
  M.config = vim.tbl_deep_extend('force', M.config, opts or {})
  M._setup_done = true
  local cfg = M.config

  if cfg.autocmds ~= false then
    vim.api.nvim_create_augroup('manguezal_git_status', { clear = true })
    vim.api.nvim_create_autocmd({ 'DirChanged', 'FocusGained', 'BufWritePost' }, {
      group = 'manguezal_git_status',
      callback = function() git.invalidate() end,
    })
  end

  local picker = require('manguezal.picker')
  picker.setup(cfg.picker)

  if cfg.integrations.fugitive ~= false then
    -- fugitive.lua no-ops by itself when vim-fugitive is absent
    require('manguezal.fugitive')
  end

  if cfg.integrations.opencode ~= false then
    require('manguezal.opencode').register_slash_command()
  end

  if cfg.keymaps then
    if cfg.keymaps.create then
      vim.keymap.set('n', cfg.keymaps.create, function()
        local wt_path = picker.create_interactive()
        if wt_path then
          require('manguezal.opencode').open_new_session(wt_path)
        end
      end, { desc = 'Create worktree (+ open session in it)' })
    end
    if cfg.keymaps.list then
      vim.keymap.set('n', cfg.keymaps.list, picker.open,
        { desc = 'Worktree picker' })
    end
  end

  return M
end

---Clear every cwd-keyed cache (manual invalidation when autocmds = false).
function M.invalidate()
  git.invalidate()
end

---Parse of `git worktree list --porcelain` with submodule fixups applied.
M.parse_worktrees = git.parse_worktrees

---Create a worktree programmatically (nil interactive UI).
---@param name string directory name (sibling of the cwd)
---@param branch? string branch name (defaults to name)
---@param base? string base branch (defaults to 'main')
---@return string|nil path, string|nil err
M.create = git.create

---Remove a worktree; pass force = true to discard dirty state and delete.
---@return boolean ok, string|nil err
M.remove = git.remove

---Full context switch: :cd + buffers + fugitive + opencode session.
M.switch_to = function(wt_path) return require('manguezal.switch').to_worktree(wt_path, M.config.integrations) end

return M
