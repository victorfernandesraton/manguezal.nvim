-- SPDX-License-Identifier: GPL-3.0-or-later
-- Copyright (c) 2026 Victor Raton
-- manguezal.opencode — integração OPCIONAL com opencode.nvim:
-- retoma (ou cria) a sessão do chat de um worktree e registra o slash
-- command `/worktree` no painel. Silenciosamente no-op sem o CLI.

local M = {}

function M.available()
  return vim.fn.executable('opencode') == 1
end

---Retoma (ou cria, se não houver) a sessão do opencode para um worktree.
---O lock_session_to_directory do opencode impede o :cd sozinho de trocar a
---sessão do painel — a troca é explícita, aqui.
---CLI presente mas plugin ausente → no-op silencioso (health denuncia).
function M.open_session(wt_path)
  if not M.available() then return end
  local ok, api = pcall(require, 'opencode.api')
  if not ok then return end
  api.open_session({
    directory = wt_path,
    new = false,
    title = vim.fs.basename(wt_path),
  })
end

---Abre uma sessão NOVA no worktree (usado ao criar o worktree).
function M.open_new_session(wt_path)
  if not M.available() then return end
  local ok, api = pcall(require, 'opencode.api')
  if not ok then return end
  api.open_session({
    directory = wt_path,
    new = true,
    title = vim.fs.basename(wt_path),
  })
end

---Registra o slash command `/worktree <caminho>` no painel do opencode.
---Chamado pelo setup() quando a integração está habilitada.
function M.register_slash_command()
  if not M.available() then return end
  local ok, opencode = pcall(require, 'opencode')
  if not ok or not opencode.register_slash_command then return end

  opencode.register_slash_command({
    name = 'worktree',
    desc = 'Resume a session in an existing worktree',
    args = true,
    fn = function(args)
      local directory = table.concat(args, ' ')
      assert(directory ~= '', 'Usage: /worktree /absolute/path/to/worktree')
      return require('opencode.api').open_session({ directory = directory })
    end,
  })
end

return M
