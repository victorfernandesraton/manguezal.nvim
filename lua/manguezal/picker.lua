-- SPDX-License-Identifier: GPL-3.0-or-later
-- Copyright (c) 2026 Victor Raton
-- manguezal.picker — adapter do picker de worktrees.
-- v0.1.0: telescope (lazy require no uso). 'auto' detecta o telescope;
-- sem picker disponível, degrada com notify (o core continua funcionando).

local git = require('manguezal.git')
local switch = require('manguezal.switch')

local M = {
  backend = nil, -- 'telescope' | false
}

local function detect(pref)
  if pref == false then return false end
  if pref == 'auto' or pref == 'telescope' then
    local ok = pcall(require, 'telescope.pickers')
    if ok then return 'telescope' end
    if pref == 'telescope' then
      vim.notify('manguezal: telescope não encontrado para o picker', vim.log.levels.WARN)
      return false
    end
  end
  return false
end

function M.setup(opts)
  M.backend = detect(opts)
end

-- 2 prompts (diretório do worktree + branch, base opcional); retorna o caminho ou nil
function M.create_interactive()
  local wt = vim.trim(vim.fn.input('Nome do worktree (diretório): '))
  if wt == '' then return nil end
  local branch = vim.trim(vim.fn.input('Nome da branch [default: ' .. wt .. ']: '))
  local base = vim.trim(vim.fn.input('Branch base [default: main]: '))

  local wt_path, err = git.create(wt, branch, base)
  if not wt_path then
    vim.notify('git worktree add falhou:\n' .. (err or ''), vim.log.levels.ERROR)
    return nil
  end
  vim.notify('Worktree criado: ' .. wt_path, vim.log.levels.INFO)
  return wt_path
end

function M.open()
  if not M.backend then
    vim.notify('manguezal: nenhum picker disponível (instale telescope.nvim)', vim.log.levels.WARN)
    return
  end

  local wts = git.parse_worktrees()
  if #wts == 0 then
    vim.notify('Sem worktrees (não é um repositório git?)', vim.log.levels.WARN)
    return
  end

  -- snapshot do estado atual p/ os marcadores (▶ editor · ◆ chat)
  local cwd = vim.fn.getcwd()
  local chat_dir
  do
    local ok, session_tabs = pcall(require, 'opencode.state.session_tabs')
    if ok then
      local rt = session_tabs.current()
      local sess = rt and rt.active_session
      chat_dir = sess and sess.directory or nil
    end
  end

  local pickers = require('telescope.pickers')
  local finders = require('telescope.finders')
  local conf = require('telescope.config').values
  local actions = require('telescope.actions')
  local action_state = require('telescope.actions.state')

  pickers.new({}, {
    prompt_title = 'Git Worktrees  (▶ editor aqui · ◆ chat)',
    finder = finders.new_table({
      results = wts,
      entry_maker = function(wt)
        local name = wt.bare and '(bare)' or (wt.branch or '(detached)')
        local marker = ' '
        if wt.path == cwd then
          marker = '▶'
        elseif chat_dir and wt.path == chat_dir then
          marker = '◆'
        end
        return {
          value = wt,
          ordinal = name .. ' ' .. wt.path,
          display = string.format('%s %-24s %s%s', marker, name, wt.path,
            wt.main and '   [principal]' or ''),
          path = wt.path,
        }
      end,
    }),
    sorter = conf.generic_sorter({}),
    previewer = conf.file_previewer({}),
    attach_mappings = function(prompt_bufnr, map)
      local function selected_wt()
        local entry = action_state.get_selected_entry()
        return entry and entry.value or nil
      end
      -- <CR>: cd global para o worktree + tudo acompanha: buffers da aba
      -- (arquivo equivalente na worktree), fugitive (reabre no repo novo)
      -- e o chat opencode (sessão daquele diretório)
      map('i', '<CR>', function()
        local wt = selected_wt()
        actions.close(prompt_bufnr)
        if not wt then return end
        switch.to_worktree(wt.path)
      end)
      -- <C-s>: retoma a sessão opencode do worktree (editor fica onde está)
      map('i', '<C-s>', function()
        local wt = selected_wt()
        actions.close(prompt_bufnr)
        if wt then require('manguezal.opencode').open_session(wt.path) end
      end)
      -- <C-w>: criar worktree e reabrir o picker
      map('i', '<C-w>', function()
        actions.close(prompt_bufnr)
        vim.schedule(function()
          if M.create_interactive() then M.open() end
        end)
      end)
      -- <C-d>: remover worktree / deletar a pasta. Tentativa segura
      -- primeiro; se o git recusar (suja: modificado/não-rastreado),
      -- oferece descartar as mudanças e deletar (--force cobre o caso
      -- comum; --force --force cobre submódulos e worktrees travados).
      map('i', '<C-d>', function()
        local wt = selected_wt()
        if not wt then return end
        if wt.main then
          vim.notify('O worktree principal não pode ser removido', vim.log.levels.WARN)
          return
        end
        if wt.path == vim.fn.getcwd() then
          vim.notify('Você está dentro desse worktree — :cd para fora antes de remover',
            vim.log.levels.WARN)
          return
        end
        local answer = vim.fn.input('Remover "' .. wt.path .. '"? (y/N): ')
        if answer:lower() ~= 'y' then return end
        local ok, err = git.remove(wt.path, false)
        if ok then
          vim.notify('Worktree removido: ' .. wt.path, vim.log.levels.INFO)
        else
          local force = vim.fn.input(
            'git recusou (worktree suja):\n' .. (err or '') .. '\n'
                .. 'Descartar as mudanças e DELETAR a pasta? (y/N): ')
          if force:lower() ~= 'y' then return end
          ok, err = git.remove(wt.path, true)
          if not ok then
            vim.notify('Falhou mesmo com --force:\n' .. (err or ''), vim.log.levels.ERROR)
            return
          end
          vim.notify('Pasta deletada (mudanças descartadas): ' .. wt.path, vim.log.levels.INFO)
        end
        actions.close(prompt_bufnr)
        vim.schedule(M.open)
      end)
      return true
    end,
  }):find()
end

return M
