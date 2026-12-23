-- SPDX-License-Identifier: GPL-3.0-or-later
-- Copyright (c) 2026 Victor Raton
-- manguezal.git — core git: worktrees, branch, diff, toplevel/gitdir.
-- Zero dependências de plugins: tudo via subprocessos git.

local M = {}

-- caches keyed por cwd (2+ subprocessos git por redraw seria caro).
-- invalidação central disparada em DirChanged/FocusGained/BufWritePost.
local _wt_cache = { cwd = nil, value = nil }
local _branch_cache = { cwd = nil, value = nil }
local _diff_cache = { cwd = nil, value = nil }
local _gitdir_cache = { cwd = nil, value = nil }
local _toplevel_cache = { cwd = nil, value = nil }
local _main_cache = { cwd = nil, value = nil }

---Limpa todos os caches git-based (chamado no DirChanged/FocusGained/BufWritePost).
function M.invalidate()
  _wt_cache.cwd = nil
  _branch_cache.cwd = nil
  _diff_cache.cwd = nil
  _gitdir_cache.cwd = nil
  _toplevel_cache.cwd = nil
  _main_cache.cwd = nil
end

-- path real da main worktree. Quirk do git (≤2.47): dentro de um SUBMÓDULO a
-- main worktree é listada como o próprio gitdir (`/super/.git/modules/<nome>`)
-- e o path real do checkout é `<super>/<nome>` (gsub cobre aninhados).
function M.main_worktree_path(cwd)
  cwd = cwd or vim.fn.getcwd()
  if _main_cache.cwd == cwd then return _main_cache.value end

  local list = vim.system({ 'git', 'worktree', 'list', '--porcelain' }, { cwd = cwd }):wait()
  local main_path
  if list.code == 0 and list.stdout and list.stdout ~= '' then
    main_path = list.stdout:match('^worktree ([^\n]+)')

    local common = vim.system({ 'git', 'rev-parse', '--path-format=absolute', '--git-common-dir' },
      { cwd = cwd }):wait()
    local common_dir = (common.code == 0 and common.stdout and common.stdout ~= '')
        and vim.fn.trim(common.stdout) or nil
    if main_path and common_dir and main_path == common_dir then
      local super, relname = common_dir:match('^(.+)/%.git/modules/(.+)$')
      if super then
        main_path = vim.fs.joinpath(super, (relname:gsub('/modules/', '/')))
      end
    end
  end
  _main_cache = { cwd = cwd, value = main_path }
  return main_path
end

---Toplevel absoluto do repo do cwd (nil fora de repo git).
function M.toplevel(cwd)
  cwd = cwd or vim.fn.getcwd()
  if _toplevel_cache.cwd == cwd then return _toplevel_cache.value end

  local value
  local out = vim.system({ 'git', 'rev-parse', '--path-format=absolute', '--show-toplevel' },
    { cwd = cwd }):wait()
  if out.code == 0 and out.stdout and out.stdout ~= '' then
    value = vim.fn.trim(out.stdout)
  end
  _toplevel_cache = { cwd = cwd, value = value }
  return value
end

-- git dir absoluto do cwd (o fugitive não escuta DirChanged; usamos p/ re-vincular)
function M.gitdir(cwd)
  cwd = cwd or vim.fn.getcwd()
  if _gitdir_cache.cwd == cwd then return _gitdir_cache.value end

  local value
  local out = vim.system({ 'git', 'rev-parse', '--absolute-git-dir' },
    { cwd = cwd }):wait()
  if out.code == 0 and out.stdout and out.stdout ~= '' then
    value = vim.fn.trim(out.stdout)
  end
  _gitdir_cache = { cwd = cwd, value = value }
  return value
end

---Parse do `git worktree list --porcelain`
---→ { { path, branch?, bare?, detached?, main? } }
function M.parse_worktrees(cwd)
  cwd = cwd or vim.fn.getcwd()
  local out = vim.system({ 'git', 'worktree', 'list', '--porcelain' }, { cwd = cwd }):wait()
  if out.code ~= 0 then return {} end

  local wts, cur = {}, nil
  for line in (out.stdout or ''):gmatch('[^\n]+') do
    if line == 'bare' or line == 'detached' then
      if cur then cur[line] = true end
    else
      local key, val = line:match('^(%w+) (.*)$')
      if key == 'worktree' then
        cur = { path = val }
        wts[#wts + 1] = cur
      elseif key == 'branch' and cur then
        cur.branch = val:gsub('^refs/heads/', '')
      end
    end
  end

  -- a main worktree é sempre a primeira entrada do porcelain (garantia do git);
  -- corrige o path quando o git lista o gitdir do submódulo
  local main_path = M.main_worktree_path(cwd)
  if wts[1] then
    wts[1].main = true
    if main_path then wts[1].path = main_path end
  end
  return wts
end

---Cria um worktree (não-interativo; a UI de prompts vive no picker).
---@param wt_name string nome do diretório (irmão do cwd ou de `from`)
---@param branch? string branch (default: nome do worktree)
---@param base? string branch base (default: 'main')
---@param from? string diretório base do git (default: vim.fn.getcwd())
---@return string|nil wt_path, string|nil err
function M.create(wt_name, branch, base, from)
  branch = branch ~= '' and branch or wt_name
  base = base ~= '' and base or 'main'
  from = from or vim.fn.getcwd()

  -- irmão do diretório atual (../<worktree>)
  local wt_path = vim.fs.joinpath(vim.fs.dirname(from), wt_name)
  local out = vim.system({ 'git', 'worktree', 'add', '-b', branch, wt_path, base },
    { cwd = from }):wait()
  if out.code ~= 0 then
    return nil, vim.fn.trim(out.stderr or '')
  end
  M.invalidate()
  return wt_path, nil
end

---Branch do repo do cwd ('detached@<sha>' em detached HEAD), '' fora de repo.
function M.branch(cwd)
  cwd = cwd or vim.fn.getcwd()
  if _branch_cache.cwd == cwd then return _branch_cache.value end

  local value = ''
  local out = vim.system({ 'git', 'rev-parse', '--abbrev-ref', 'HEAD' }, { cwd = cwd }):wait()
  if out.code == 0 and out.stdout and out.stdout ~= '' then
    value = vim.fn.trim(out.stdout)
    if value == 'HEAD' then -- detached HEAD
      local sha = vim.system({ 'git', 'rev-parse', '--short', 'HEAD' }, { cwd = cwd }):wait()
      value = (sha.code == 0 and sha.stdout ~= '') and ('detached@' .. vim.fn.trim(sha.stdout)) or 'detached'
    end
  end
  _branch_cache = { cwd = cwd, value = value }
  return value
end

---Resumo +/- do repositório INTEIRO do cwd (unstaged + staged), '' quando limpo.
function M.diff_summary(cwd)
  cwd = cwd or vim.fn.getcwd()
  if _diff_cache.cwd == cwd then return _diff_cache.value end

  local ins, del = 0, 0
  for _, args in ipairs({
    { 'git', 'diff', '--shortstat' },
    { 'git', 'diff', '--cached', '--shortstat' },
  }) do
    local out = vim.system(args, { cwd = cwd }):wait()
    if out.code == 0 and out.stdout then
      ins = ins + (tonumber(out.stdout:match('(%d+) insertion')) or 0)
      del = del + (tonumber(out.stdout:match('(%d+) deletion')) or 0)
    end
  end
  local value = (ins + del > 0) and ('+' .. ins .. ' -' .. del) or ''
  _diff_cache = { cwd = cwd, value = value }
  return value
end

---Remove um worktree. Tentativa segura; suja recusa e exige `force = true`.
---@return boolean ok, string|nil err
function M.remove(wt_path, force)
  -- `-C wt_path`: o subprocesso precisa de repo — o cwd do nvim pode não ser
  -- (e remover de dentro da própria worktree funciona)
  local out = vim.system({ 'git', '-C', wt_path, 'worktree', 'remove', wt_path },
    { cwd = wt_path }):wait()
  if out.code == 0 then
    M.invalidate()
    return true, nil
  end

  local err = vim.fn.trim(out.stderr or '')
  if not force then return false, err end

  -- --force cobre modificado/não-rastreado; --force --force cobre submódulos
  -- e worktrees travados
  for _, extra in ipairs({ { '--force' }, { '--force', '--force' } }) do
    local args = { 'git', '-C', wt_path, 'worktree', 'remove', wt_path }
    vim.list_extend(args, extra)
    out = vim.system(args, { cwd = wt_path }):wait()
    if out.code == 0 then
      M.invalidate()
      return true, nil
    end
  end
  return false, vim.fn.trim(out.stderr or '')
end

return M
