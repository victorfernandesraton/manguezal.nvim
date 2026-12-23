-- SPDX-License-Identifier: GPL-3.0-or-later
-- Copyright (c) 2026 Victor Raton
-- manguezal.fugitive — integração OPCIONAL com vim-fugitive:
-- faz o status do fugitive seguir o cwd após trocar de worktree.
-- Silenciosamente no-op quando o vim-fugitive não está instalado.

local git = require('manguezal.git')

local M = {}

local function available()
  return vim.fn.exists(':Git') == 2 and vim.fn.exists('*FugitiveDetect') == 1
end

-- faz o fugitive seguir o cwd após trocar de worktree:
--   - fecha janelas de status do repo antigo (ft=fugitive, preso ao b:git_dir delas)
--   - re-vincula o buffer SEM arquivo ao repo do novo cwd (FugitiveDetect não
--     sobrescreve b:git_dir válido, então dá unlet antes)
--   - reabre o :Git se havia status aberto (agora na branch da worktree)
-- Buffers COM arquivo ficam no repo do arquivo (correto: :Gwrite/diff dele).
function M.follow_cwd()
  if not available() then return end
  local cwd_git_dir = git.gitdir()
  if not cwd_git_dir then return end

  local had_status = false
  for _, win in ipairs(vim.api.nvim_tabpage_list_wins(0)) do
    local wbuf = vim.api.nvim_win_get_buf(win)
    if vim.bo[wbuf].filetype == 'fugitive' then
      had_status = true
      pcall(vim.api.nvim_win_close, win, true)
    end
  end

  if vim.api.nvim_buf_get_name(0) == '' then
    vim.b.git_dir = nil
    pcall(vim.fn.FugitiveDetect, cwd_git_dir)
  end

  if had_status then
    vim.cmd('Git')
  end
end

return M
