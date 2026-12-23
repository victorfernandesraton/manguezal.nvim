local here = vim.fs.dirname(debug.getinfo(1, 'S').source:sub(2))
local H = dofile(vim.fs.joinpath(here, 'harness.lua'))

local git = require('manguezal.git')
local statusline = require('manguezal.statusline')

local ROOT = '/var/tmp/opencode/manguezal-sl-' .. os.time()
local MAIN = ROOT .. '/main'
local WT = ROOT .. '/feature-login'

local function run(cmd, cwd)
  local out = vim.system(cmd, { cwd = cwd }):wait()
  assert(out.code == 0, 'setup failed: ' .. vim.fn.trim(out.stderr or ''))
end

H.before(function()
  run({ 'mkdir', '-p', ROOT })
  run({ 'git', 'init', '-q', '-b', 'main', MAIN })
  run({ 'git', '-C', MAIN, '-c', 'user.email=t@t', '-c', 'user.name=t',
    'commit', '-qm', 'init', '--allow-empty' })
  run({ 'git', '-C', MAIN, 'worktree', 'add', '-b', 'feature-login', WT, 'main' })
end)

H.after(function()
  vim.system({ 'rm', '-rf', ROOT }):wait()
end)

H.test('should show the empty marker in the main checkout', function()
  vim.cmd.cd(MAIN)
  H.eq('∅', statusline.worktree())
end)

H.test('should show the wt: marker inside a linked worktree', function()
  vim.cmd.cd(WT)
  H.eq('wt:feature-login', statusline.worktree())
end)

H.test('should show empty string outside a git repo', function()
  vim.cmd.cd('/var/tmp')
  H.eq('', statusline.worktree())
  H.eq('', statusline.branch())
end)

H.test('should show the cwd branch, not the buffer repo branch', function()
  vim.cmd.cd(MAIN)
  H.eq('main', statusline.branch())
  vim.cmd.cd(WT)
  H.eq('feature-login', statusline.branch())
end)

H.test('should refresh the worktree marker after cd (cache re-keyed by cwd)', function()
  vim.cmd.cd(MAIN)
  H.eq('∅', statusline.worktree())
  vim.cmd.cd(WT)
  H.eq('wt:feature-login', statusline.worktree())
  vim.cmd.cd(MAIN)
  H.eq('∅', statusline.worktree())
end)

H.test('should show +/- only when the repo has changes', function()
  vim.cmd.cd(MAIN)
  H.eq('', statusline.diff())

  -- untracked não aparece no `git diff --shortstat`: precisa estar staged
  local f = io.open(MAIN .. '/f.txt', 'w')
  f:write('one\n')
  f:close()
  run({ 'git', '-C', MAIN, 'add', 'f.txt' })
  require('manguezal').invalidate() -- simula o autocmd de invalidação
  H.eq('+1 -0', statusline.diff())
end)

H.run()
