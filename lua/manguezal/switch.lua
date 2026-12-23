-- SPDX-License-Identifier: GPL-3.0-or-later
-- Copyright (c) 2026 Victor Raton
-- manguezal.switch — troca de contexto ao pular para um worktree.
-- Orquestra: :cd + buffers da aba + fugitive + sessão do chat opencode.

local git = require('manguezal.git')

local M = {}

-- troca os buffers da ABA ATUAL pelo arquivo equivalente na nova worktree
-- (mesmo caminho relativo ao toplevel). O git/fugitive/gitsigns passam a
-- apontar pra worktree porque o arquivo agora é de lá. Buffers modificados
-- e arquivos que não existem na worktree são mantidos.
function M.switch_buffers(old_top, new_top)
  if not old_top or not new_top or old_top == new_top then return end

  local cur_win = vim.api.nvim_get_current_win()
  local switched = 0
  for _, win in ipairs(vim.api.nvim_tabpage_list_wins(0)) do
    local buf = vim.api.nvim_win_get_buf(win)
    local name = vim.api.nvim_buf_get_name(buf)
    if name ~= '' and not vim.bo[buf].modified
        and name:sub(1, #old_top + 1) == old_top .. '/' then
      local rel = name:sub(#old_top + 2)
      local candidate = vim.fs.joinpath(new_top, rel)
      if vim.uv.fs_stat(candidate) then
        vim.api.nvim_set_current_win(win)
        vim.cmd.edit(vim.fn.fnameescape(candidate))
        switched = switched + 1
      end
    end
  end
  pcall(vim.api.nvim_set_current_win, cur_win)

  if switched > 0 then
    vim.notify(('%d buffer(s) trocados para a worktree'):format(switched),
      vim.log.levels.INFO)
  end
end

---Context switch completo para um worktree: editor, buffers, fugitive e chat.
---@param wt_path string
---@param opts? { fugitive?: boolean, opencode?: boolean }
function M.to_worktree(wt_path, opts)
  opts = opts or {}

  local old_top = git.toplevel()
  vim.cmd.cd(vim.fn.fnameescape(wt_path))
  M.switch_buffers(old_top, git.toplevel())

  -- pcall(require, ...) retorna (ok, módulo): precisa capturar ANTES de
  -- chamar — indexar o primeiro valor seria indexar o boolean `ok`
  if opts.fugitive ~= false then
    local ok, fugitive = pcall(require, 'manguezal.fugitive')
    if ok then fugitive.follow_cwd() end
  end
  if opts.opencode ~= false then
    local ok, opencode = pcall(require, 'manguezal.opencode')
    if ok then opencode.open_session(wt_path) end
  end
end

return M
