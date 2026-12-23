local here = vim.fs.dirname(debug.getinfo(1, 'S').source:sub(2))
local H = dofile(vim.fs.joinpath(here, 'harness.lua'))

local switch = require('manguezal.switch')

local ROOT = '/var/tmp/opencode/manguezal-sw-' .. os.time()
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
  -- src/foo.lua é commitado ANTES das worktrees: worktrees criadas depois
  -- já nascem com o arquivo (worktree add congela o HEAD de origem)
  run({ 'mkdir', '-p', MAIN .. '/src' })
  run({ 'touch', MAIN .. '/src/foo.lua' })
  run({ 'git', '-C', MAIN, 'add', '-A' })
  run({ 'git', '-C', MAIN, '-c', 'user.email=t@t', '-c', 'user.name=t',
    'commit', '-qm', 'add src/foo' })
  run({ 'git', '-C', MAIN, 'worktree', 'add', '-b', 'feature-login', WT, 'main' })
  run({ 'git', '-C', MAIN, 'worktree', 'add', '-b', 'wt2', ROOT .. '/wt2', 'main' })
end)

H.after(function()
  vim.system({ 'rm', '-rf', ROOT }):wait()
end)

H.test('should swap buffers to the equivalent file in the new worktree', function()
  vim.cmd.cd(MAIN)
  vim.cmd('edit! src/foo.lua')
  assert(vim.api.nvim_buf_get_name(0) == MAIN .. '/src/foo.lua')

  switch.switch_buffers(MAIN, WT)

  H.eq(WT .. '/src/foo.lua', vim.api.nvim_buf_get_name(0))
end)

H.test('should keep buffers whose file does not exist in the new worktree', function()
  vim.cmd.cd(MAIN)
  vim.cmd.edit('so_main.txt')
  local f = io.open(MAIN .. '/so_main.txt', 'w')
  f:write('only in main\n')
  f:close()

  switch.switch_buffers(MAIN, WT)

  H.eq(MAIN .. '/so_main.txt', vim.api.nvim_buf_get_name(0))
end)

H.test('should keep modified buffers (no lost edits on switch)', function()
  vim.cmd.cd(MAIN)
  vim.cmd('edit! src/foo.lua')
  vim.api.nvim_buf_set_lines(0, 0, -1, false, { 'edited, unsaved' })
  assert(vim.bo.modified)

  switch.switch_buffers(MAIN, WT)

  H.eq(MAIN .. '/src/foo.lua', vim.api.nvim_buf_get_name(0))
  H.eq(true, vim.bo.modified, 'unsaved edits must survive the switch')
end)

-- regressão: to_worktree com pcall(require, ...) solto indexava o boolean ok
H.test('should switch full context when integrations are disabled', function()
  vim.cmd.cd(MAIN)
  vim.cmd('edit! src/foo.lua')

  switch.to_worktree(WT, { fugitive = false, opencode = false })

  H.eq(WT, vim.fn.getcwd(), 'cwd must follow the worktree')
  H.eq(WT .. '/src/foo.lua', vim.api.nvim_buf_get_name(0), 'buffer must follow too')
end)

H.test('should switch full context with integrations enabled (default)', function()
  vim.cmd.cd(MAIN)
  vim.cmd('edit! src/foo.lua')

  switch.to_worktree(WT) -- opts nil: integrações ativas (guards internos)

  H.eq(WT, vim.fn.getcwd())
  H.eq(WT .. '/src/foo.lua', vim.api.nvim_buf_get_name(0))
end)

H.run()
