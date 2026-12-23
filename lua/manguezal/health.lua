-- SPDX-License-Identifier: GPL-3.0-or-later
-- Copyright (c) 2026 Victor Raton
-- manguezal.health — :checkhealth manguezal

local M = {}

function M.check()
  vim.health.start('manguezal')

  -- setup chamado?
  local mt = require('manguezal')
  if mt._setup_done then
    vim.health.ok('setup() called')
  else
    vim.health.error('setup() not called', {
      'add require("manguezal").setup({}) to your config',
    })
  end

  -- nvim version
  if vim.fn.has('nvim-0.10') == 1 then
    vim.health.ok('neovim >= 0.10 (' .. tostring(vim.version()) .. ')')
  else
    vim.health.error('neovim >= 0.10 required', {
      'upgrade neovim',
    })
  end

  -- git (única dependência dura)
  if vim.fn.executable('git') == 1 then
    local out = vim.system({ 'git', '--version' }):wait()
    vim.health.ok('git: ' .. vim.fn.trim(out.stdout or ''))
  else
    vim.health.error('git not found in PATH', {
      'install git — the core (indicator, create/remove, branch, diff) needs it',
    })
  end

  -- picker
  local picker = require('manguezal.picker')
  if picker.backend == 'telescope' then
    vim.health.ok('picker: telescope')
  elseif picker.backend == false then
    if vim.fn.executable('git') == 1 then
      vim.health.warn('picker unavailable', {
        'install telescope.nvim to enable <leader>oL (the worktree picker)',
        'core features (statusline, create/remove via API) still work',
      })
    end
  else
    vim.health.info('picker disabled by config (picker = false)')
  end

  -- integração fugitive
  local cfg = mt.config
  if cfg.integrations.fugitive == false then
    vim.health.info('fugitive integration disabled by config')
  elseif vim.fn.exists(':Git') == 2 then
    vim.health.ok('fugitive integration: vim-fugitive detected')
  else
    vim.health.warn('fugitive integration inactive', {
      'install vim-fugitive to make the :Git status follow worktree switches',
    })
  end

  -- integração opencode
  if cfg.integrations.opencode == false then
    vim.health.info('opencode integration disabled by config')
  elseif vim.fn.executable('opencode') == 1 then
    local ok_oc = pcall(require, 'opencode')
    if ok_oc then
      vim.health.ok('opencode integration: CLI + plugin detected')
    else
      vim.health.warn('opencode CLI found but opencode.nvim not loaded', {
        'install sudo-tee/opencode.nvim to make the chat session follow switches',
      })
    end
  else
    vim.health.warn('opencode integration inactive', {
      'install the opencode CLI + sudo-tee/opencode.nvim to make the chat '
        .. 'session follow worktree switches',
    })
  end

  -- keymaps
  if cfg.keymaps then
    for name, lhs in pairs(cfg.keymaps) do
      if lhs and vim.fn.maparg(lhs, 'n') ~= '' then
        vim.health.ok(('keymap %s (%s) registered'):format(lhs, name))
      elseif lhs then
        vim.health.warn(('keymap %s (%s) NOT registered'):format(lhs, name))
      end
    end
  end

  -- autocmds de invalidação
  if cfg.autocmds ~= false then
    local ok_auc, aucs = pcall(vim.api.nvim_get_autocmds, { group = 'manguezal_git_status' })
    if ok_auc and #aucs > 0 then
      local events = {}
      for _, a in ipairs(aucs) do
        events[a.event] = true
      end
      if events.DirChanged and events.FocusGained and events.BufWritePost then
        vim.health.ok('cache invalidation autocmds registered')
      else
        vim.health.warn('invalidation autocmds incomplete', {
          'expected DirChanged + FocusGained + BufWritePost',
        })
      end
    else
      vim.health.warn('cache invalidation autocmds not found', {
        'group manguezal_git_status is empty — re-run setup()',
      })
    end
  else
    vim.health.info('autocmds disabled by config — call require("manguezal").invalidate() manually')
  end

  -- statusline em uso? (dica, não problema)
  local ok_lualine, lualine = pcall(require, 'lualine')
  if ok_lualine and lualine.get_config then
    local lb = lualine.get_config().tabline.lualine_b or {}
    local uses_mt = false
    for _, comp in ipairs(lb) do
      if type(comp) == 'function' then
        local info = debug.getinfo(comp, 'S')
        if info and info.source:find('manguezal', 1, true) then
          uses_mt = true
        end
      end
    end
    if uses_mt then
      vim.health.ok('lualine tabline uses manguezal components')
    else
      vim.health.info('lualine detected but tabline does not use manguezal components', {
        'see :h manguezal-statusline — native branch/diff desync on :cd between worktrees',
      })
    end
  end
end

return M
