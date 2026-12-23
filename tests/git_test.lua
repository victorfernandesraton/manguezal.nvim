local here = vim.fs.dirname(debug.getinfo(1, 'S').source:sub(2))
local H = dofile(vim.fs.joinpath(here, 'harness.lua'))

local git = require('manguezal.git')

local ROOT = '/var/tmp/opencode/manguezal-test-' .. os.time()
local MAIN = ROOT .. '/main'
local WT = ROOT .. '/feature-login'
local SUB = ROOT .. '/subtest'
local SUBMOD = SUB .. '/super/submod'
local SUBWT = SUB .. '/super/submod-wt1'

local function run(cmd, cwd)
  local out = vim.system(cmd, { cwd = cwd }):wait()
  assert(out.code == 0, 'setup failed: ' .. table.concat(cmd, ' ') .. ' → ' .. vim.fn.trim(out.stderr or ''))
  return out
end

H.before(function()
  -- fixture 1: repo principal + worktree linkada
  run({ 'mkdir', '-p', ROOT })
  run({ 'git', 'init', '-q', '-b', 'main', MAIN })
  run({ 'git', '-C', MAIN, '-c', 'user.email=t@t', '-c', 'user.name=t',
    'commit', '-qm', 'init', '--allow-empty' })
  run({ 'git', '-C', MAIN, 'worktree', 'add', '-b', 'feature-login', WT, 'main' })

  -- fixture 2: superprojeto + SUBMÓDULO + worktree do submódulo
  -- (o quirk do git lista a main worktree do submódulo como o gitdir)
  run({ 'mkdir', '-p', SUB .. '/lib' })
  run({ 'git', 'init', '-q', '-b', 'main', SUB .. '/lib' })
  run({ 'git', '-C', SUB .. '/lib', '-c', 'user.email=t@t', '-c', 'user.name=t',
    'commit', '-qm', 'lib', '--allow-empty' })
  run({ 'git', 'init', '-q', '-b', 'main', SUB .. '/super' })
  run({ 'git', '-C', SUB .. '/super', '-c', 'protocol.file.allow=always',
    'submodule', 'add', '../lib', 'submod' })
  run({ 'git', '-C', SUB .. '/super', '-c', 'user.email=t@t', '-c', 'user.name=t',
    'commit', '-qm', 'super' })
  run({ 'git', '-C', SUBMOD, 'worktree', 'add', '-b', 'sm-wt1', '../submod-wt1', 'main' })
end)

H.after(function()
  vim.system({ 'rm', '-rf', ROOT }):wait()
end)

H.test('should list worktrees with main first when two exist', function()
  local wts = git.parse_worktrees(MAIN)
  H.eq(2, #wts)
  H.eq(true, wts[1].main, 'first porcelain entry must be marked main')
  H.eq(MAIN, wts[1].path)
  H.eq('feature-login', wts[2].branch)
  H.eq(nil, wts[2].main)
end)

H.test('should resolve the real submodule main worktree path (gitdir quirk)', function()
  local wts = git.parse_worktrees(SUBMOD)
  H.eq(SUBMOD, wts[1].path, 'git lists the gitdir; path must be fixed to the checkout')
  H.eq(true, wts[1].main)
  H.eq('sm-wt1', wts[2].branch)
end)

H.test('should return empty list outside a git repo', function()
  H.eq(0, #git.parse_worktrees('/var/tmp'))
end)

H.test('should create a worktree as a sibling of the repo parent', function()
  local path, err = git.create('bugfix-cache', 'feature/cache', 'main', MAIN)
  assert(path, 'create failed: ' .. tostring(err))
  -- semântica original: ../<worktree> — irmão do diretório do repo base
  H.eq(vim.fs.dirname(MAIN) .. '/bugfix-cache', path)
  local wts = git.parse_worktrees(MAIN)
  H.eq(3, #wts)
  -- git não garante a ordem das linkadas (só a main é sempre primeira)
  local found
  for _, w in ipairs(wts) do
    if w.branch == 'feature/cache' then found = w end
  end
  assert(found, 'created worktree must be listed')
  H.eq(path, found.path)
  -- cleanup so before() of the next case stays valid
  git.remove(path, true)
end)

H.test('should report an error when creating with a duplicate branch', function()
  local _, err = git.create('feature-login-dup', 'feature-login', 'main', MAIN)
  assert(err, 'expected git to refuse duplicate branch')
end)

H.test('should remove a clean worktree without force', function()
  local path, err = git.create('tmp-wt', 'tmp-wt', 'main', MAIN)
  assert(path, 'setup: ' .. tostring(err))
  local ok, err2 = git.remove(path, false)
  assert(ok, 'clean worktree must remove without force: ' .. tostring(err2))
end)

H.test('should require force to delete a dirty worktree', function()
  local path, err = git.create('dirty-wt', 'dirty-wt', 'main', MAIN)
  assert(path, 'setup: ' .. tostring(err))
  local f = io.open(path .. '/new-file', 'w')
  f:write('untracked\n')
  f:close()

  local ok, reason = git.remove(path, false)
  H.eq(false, ok, 'git must refuse dirty worktrees without force')
  assert(reason:find('force', 1, true), 'refusal should point at --force: ' .. reason)

  ok = git.remove(path, true)
  H.eq(true, ok, 'force must delete the dirty worktree folder')
end)

H.test('should return the branch of the cwd repo', function()
  H.eq('main', git.branch(MAIN))
  H.eq('feature-login', git.branch(WT))
end)

H.test('should summarize unstaged and staged diff of the whole repo', function()
  local f = io.open(MAIN .. '/f.txt', 'w')
  f:write('one\n')
  f:close()
  run({ 'git', '-C', MAIN, 'add', 'f.txt' })
  H.eq('+1 -0', git.diff_summary(MAIN))

  run({ 'git', '-C', MAIN, '-c', 'user.email=t@t', '-c', 'user.name=t',
    'commit', '-qm', 'add f' })
  -- o autocmd DirChanged/FocusGained/BufWritePost invalida os caches em
  -- produção; no teste simulamos a invalidação
  git.invalidate()
  H.eq('', git.diff_summary(MAIN), 'clean repo must show no diff')
end)

H.run()
