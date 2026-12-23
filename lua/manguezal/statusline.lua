-- SPDX-License-Identifier: GPL-3.0-or-later
-- Copyright (c) 2026 Victor Raton
-- manguezal.statusline — componentes p/ statusline/tabline (ex.: lualine).
-- Delegação fina do manguezal.git: os caches vivem SÓ lá (invalidação em um
-- único ponto — cachear por cima do git.* criava dois estados divergentes).
-- Cada componente é barato e retorna '' quando não há o que mostrar — o
-- lualine esconde componentes vazios.
--
--   lualine_b = {
--     require('manguezal').statusline.worktree,
--     require('manguezal').statusline.branch,
--     require('manguezal').statusline.diff,
--   }

local git = require('manguezal.git')

local M = {}

---Limpa os caches dos componentes (alias do git.invalidate — fontes únicas).
M.invalidate = git.invalidate

---Indicador da tabline: '∅' no checkout principal, 'wt:<nome>' em worktree,
---'' fora de repo git.
function M.worktree()
  local cwd = vim.fn.getcwd()
  local top = git.toplevel(cwd)
  if not top then return '' end

  local main_path = git.main_worktree_path(cwd)
  if not main_path then return '' end
  return (top == main_path) and '∅' or ('wt:' .. vim.fs.basename(top))
end

---Branch do repositório do cwd (mesma fonte do worktree — o 'branch' nativo
---do lualine usa cache por buffer e resolve o git dir pelo arquivo, o que
---dessincroniza ao trocar de worktree via :cd).
function M.branch()
  return git.branch(vim.fn.getcwd())
end

---+/- do repositório INTEIRO do cwd (unstaged + staged). O 'diff' nativo do
---lualine mostra o diff do buffer via gitsigns — também dessincroniza no cd.
function M.diff()
  return git.diff_summary(vim.fn.getcwd())
end

return M
