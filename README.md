# rex-navigator.nvim

Move between Neovim splits and [Rex](https://www.superlogical.com/rex) panes
with the same keys, `ctrl+h/j/k/l` and `ctrl+\`, the way
[vim-tmux-navigator](https://github.com/christoomey/vim-tmux-navigator) does
for tmux.

| Key      | Moves to       |
| -------- | -------------- |
| `ctrl+h` | Left           |
| `ctrl+j` | Down           |
| `ctrl+k` | Up             |
| `ctrl+l` | Right          |
| `ctrl+\` | Previous pane  |

It comes in two halves, and both are needed:

- **Rex** binds the keys. If vim, neovim or fzf is running in the focused pane,
  Rex passes the key through; otherwise it moves focus between Rex panes.
- **Neovim** moves between its windows. At the edge of its layout it asks Rex,
  through the `rex` CLI, to move to the neighbouring pane.

Neovim only: requires Neovim 0.10 or later. Vim is not supported.

## Installation

### Neovim

With [lazy.nvim](https://github.com/folke/lazy.nvim):

```lua
{
  "<owner>/rex-navigator.nvim",
  cmd = {
    "RexNavigateLeft",
    "RexNavigateDown",
    "RexNavigateUp",
    "RexNavigateRight",
    "RexNavigatePrevious",
  },
  keys = {
    { "<c-h>", "<cmd>RexNavigateLeft<cr>", desc = "Navigate left" },
    { "<c-j>", "<cmd>RexNavigateDown<cr>", desc = "Navigate down" },
    { "<c-k>", "<cmd>RexNavigateUp<cr>", desc = "Navigate up" },
    { "<c-l>", "<cmd>RexNavigateRight<cr>", desc = "Navigate right" },
    { "<c-\\>", "<cmd>RexNavigatePrevious<cr>", desc = "Navigate previous" },
  },
}
```

Any other plugin manager works too: the plugin sets its own mappings when it
loads.

### Rex

Rex's `require` loads files beside `init.lua`, so add the plugin's `rex/`
directory to the search path, then call `setup`:

```lua
-- ~/.config/rex/init.lua
package.path = "/path/to/rex-navigator.nvim/rex/?.lua;" .. package.path
require("rex-navigator").setup()
```

Or copy `rex/rex-navigator.lua` next to your `init.lua` and only
`require` it. Then run `rex config reload`.

## Configuration

### Rex

```lua
require("rex-navigator").setup{
  -- Keys to bind. Set one to false to leave it unbound.
  keys = {
    left     = "ctrl+h",
    down     = "ctrl+j",
    up       = "ctrl+k",
    right    = "ctrl+l",
    previous = "ctrl+\\",
  },
  -- Lua patterns for the programs that should receive the keys. Defaults to
  -- require("rex-navigator").default_programs.
  programs = { "n?vim", "fzf" },
}
```

The keys go through to any process on the pane's terminal whose name matches
one of the `programs` patterns. The check looks at every process on the
terminal, not only the foreground one, so editors started through a wrapper
script are found too.

Each entry is a [Lua pattern](https://www.lua.org/manual/5.1/manual.html#5.4.1)
that must match the whole name, so `"vim"` matches `vim` but not `nvim` or
`vimtutor`. Names are compared in lower case, so write patterns in lower case.
A plain name with no special characters matches only itself. Escape `-`, `.`,
`+`, `*`, `?`, `[`, `^`, `$`, `(`, `)` and `%` with `%`, as in `"git%-delta"`.
A pattern Lua can't read stops the config from loading, with an error naming it.

By default `programs` is `default_programs`, which matches the same names as
vim-tmux-navigator's `is_vim` check (`vim`, `nvim`, `vi`, `view`, `vimdiff`,
`nvimdiff`, `lvim`, `vimx`, `gvim`, `fzf` and the like). Setting `programs`
replaces that list. To add to it instead, copy it and extend the copy:

```lua
local nav = require("rex-navigator")

local programs = { "lazygit" }
for _, name in ipairs(nav.default_programs) do
  programs[#programs + 1] = name
end

nav.setup{ programs = programs }
```

Only Neovim has the editor half, so a plain Vim in the pane receives the keys
but can't hand back to Rex at its edge. The Vim names are in the default list
for setups where `vim` or `vi` runs Neovim, such as a symlink to `nvim`.

### Neovim

| Variable                            | Effect                                                               |
| ----------------------------------- | -------------------------------------------------------------------- |
| `g:rex_navigator_no_mappings = 1`   | Don't create the default mappings. Map the commands yourself.        |
| `g:rex_navigator_save_on_switch = 1`| Write the current buffer (`:update`) before moving to a Rex pane.    |
| `g:rex_navigator_save_on_switch = 2`| Write all buffers (`:wall`) before moving to a Rex pane.             |

Outside Rex (no `$REX_BLOCK`), the commands just move between neovim windows.

## Notes

- `ctrl+\` from neovim's last window uses Rex's *Navigate Back*, which returns
  to the previously focused pane in any tab or session. Run from the CLI, this
  needs **Remote Control** turned on in Rex's settings.

## License

MIT. See [LICENSE](LICENSE).
