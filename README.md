# manguezal.nvim

Git worktrees for the editor you're in. Show where you are, jump between
worktrees with full context switching, create and delete them — core works
with nothing but `git`.

- **Statusline components** — `∅` in the main checkout, `wt:<name>` inside a
  linked worktree, plus cwd-based branch and repo-wide diff that stay
  consistent when you `:cd` between worktrees (the native lualine `branch`/
  `diff` follow the buffer's file repo and desync)
- **Picker** (`<leader>oL`) — list worktrees with markers for where the editor
  is (▶) and where the active opencode chat lives (◆); `<CR>` switches
  everything, `<C-s>` switches only the chat, `<C-w>` creates, `<C-d>` removes
- **Full context switch** — on `<CR>`: `:cd` + open buffers re-pointed to the
  equivalent file in the target worktree + fugitive status re-opened on the
  new repo + opencode chat session follows
- **Submodule-safe** — resolves the real main worktree path that git
  misreports inside submodules

## Requirements

- Neovim >= 0.10
- `git` in PATH

Optional integrations (absent = silent degradation):

| Plugin | Enables |
| --- | --- |
| telescope.nvim | the worktree picker |
| vim-fugitive | status follows the worktree switch |
| opencode.nvim | chat session follows the switch; `/worktree` slash command |

## Install (vim.pack)

```lua
vim.pack.add({ 'https://github.com/v-raton/manguezal.nvim' })
```

## Setup

```lua
require('manguezal').setup({
  picker = 'auto',            -- 'auto' | 'telescope' | false
  integrations = {
    fugitive = true,          -- status follows the switch
    opencode = true,          -- chat follows the switch + /worktree command
  },
  keymaps = {
    create = '<leader>oW',    -- create worktree (2 prompts) + open a session
    list = '<leader>oL',      -- worktree picker
  },
  -- autocmds = true,         -- DirChanged/FocusGained/BufWritePost cache invalidation
})

-- statusline components (lualine example):
require('lualine').setup({
  tabline = {
    lualine_b = {
      require('manguezal').statusline.worktree,
      require('manguezal').statusline.branch,
      require('manguezal').statusline.diff,
    },
  },
})
```

Note for lualine: add `DirChanged` to `options.refresh.events` or the tabline
won't re-evaluate after `:cd`.

## Health check

```sh
:checkhealth manguezal
```

Reports the nvim/git requirements, whether `setup()` ran, the resolved picker
backend, each optional integration's status (with install advice when
inactive), registered keymaps, and the cache-invalidation autocmds.

## API

```lua
local mt = require('manguezal')

mt.parse_worktrees([cwd])              -- { { path, branch, bare, detached, main }, ... }
mt.create(name[, branch[, base[, from]]])  -- returns path, err
mt.remove(path[, force])               -- force discards dirty state and deletes
mt.switch_to(path)                     -- full context switch
mt.invalidate()                        -- clear cwd-keyed caches
```

## Tests

```sh
nvim --headless -u tests/init.lua -l tests/git_test.lua +qa!
```

## Why "manguezal"

Because your worktrees are a mess — but so is a mangrove, and the mangrove
feeds the Bay.

## License

[GPL-3.0-or-later](LICENSE) © Victor Raton

This program is free software: you can redistribute it and/or modify it under
the terms of the GNU General Public License as published by the Free Software
Foundation, either version 3 of the License, or (at your option) any later
version. Derivative works must remain free under the same terms.
