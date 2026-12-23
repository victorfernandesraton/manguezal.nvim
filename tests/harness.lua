-- Zero-dependency test harness for Neovim Lua plugins.
--
-- Copy this file into the plugin project as `tests/harness.lua`.
-- A test file looks like:
--
--   local here = vim.fs.dirname(debug.getinfo(1, 'S').source:sub(2))
--   local H = dofile(vim.fs.joinpath(here, 'harness.lua'))
--
--   H.before(function() ... end)   -- setup, runs before EVERY case
--   H.after(function() ... end)    -- teardown, runs after EVERY case
--   H.test('should list worktrees when two exist', function()
--     assert(#result == 2, 'expected two worktrees, got ' .. #result)
--   end)
--
--   H.run()                        -- required, exactly once, at the end
--
-- Run one file from the project root:
--   nvim --headless -u NONE -l tests/<module>_test.lua +qa!
--
-- Exit code is 0 when every case passes, 1 otherwise.

local M = {
  _tests = {},
  _before = nil,
  _after = nil,
  passed = 0,
  failed = {},
}

function M.before(fn)
  M._before = fn
end

function M.after(fn)
  M._after = fn
end

function M.test(name, fn)
  table.insert(M._tests, { name = name, fn = fn })
end

-- Plain Lua has no luassert: `assert.equals(...)` etc. do NOT exist here.
-- Use `assert(cond, msg)` or the helper below.
function M.eq(expected, actual, msg)
  if actual ~= expected then
    error(msg or ('expected ' .. tostring(expected) .. ', got ' .. tostring(actual)), 2)
  end
end

local function safe(fn)
  local ok, err = pcall(fn)
  if not ok and type(err) == 'table' then
    err = tostring(err.err or err)
  end
  return ok, err
end

function M.run()
  for _, t in ipairs(M._tests) do
    local ok, err

    local ok_before, err_before = true, nil
    if M._before then
      ok_before, err_before = safe(M._before)
    end

    if ok_before then
      ok, err = safe(t.fn)
    else
      ok, err = false, 'before() failed: ' .. tostring(err_before)
    end

    if M._after then
      safe(M._after) -- teardown errors are reported but never mask case results
    end

    if ok then
      M.passed = M.passed + 1
      print('PASS  ' .. t.name)
    else
      M.failed[#M.failed + 1] = { name = t.name, err = tostring(err) }
      print('FAIL  ' .. t.name)
      print('      ' .. tostring(err))
    end
  end

  print(('\n%d passed, %d failed'):format(M.passed, #M.failed))
  os.exit(#M.failed == 0 and 0 or 1)
end

return M
