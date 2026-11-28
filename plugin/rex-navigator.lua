if vim.g.loaded_rex_navigator == 1 then
  return
end
vim.g.loaded_rex_navigator = 1

local function nav(direction)
  return function() require("rex-navigator").navigate(direction) end
end

local commands = {
  RexNavigateLeft     = "h",
  RexNavigateDown     = "j",
  RexNavigateUp       = "k",
  RexNavigateRight    = "l",
  RexNavigatePrevious = "p",
}

for name, direction in pairs(commands) do
  vim.api.nvim_create_user_command(name, nav(direction), { desc = "Rex-aware window navigation" })
end

-- Copies the Rex half into Rex's config directory. With !, replaces a file
-- there that isn't a copy of it. Headless (nvim --headless +RexNavigatorInstall
-- +qa), the result is printed, since there's no UI to show a notification.
vim.api.nvim_create_user_command("RexNavigatorInstall", function(o)
  local ok, msg = require("rex-navigator.install").install({ force = o.bang })
  if #vim.api.nvim_list_uis() == 0 then
    (ok and io.stdout or io.stderr):write("rex-navigator: " .. msg .. "\n")
  else
    vim.notify("rex-navigator: " .. msg, ok and vim.log.levels.INFO or vim.log.levels.ERROR)
  end
end, { bang = true, desc = "Copy rex-navigator's Rex half into Rex's config directory" })

if vim.g.rex_navigator_no_mappings ~= 1 then
  local maps = {
    ["<C-h>"]  = { "RexNavigateLeft", "Navigate left (Rex-aware)" },
    ["<C-j>"]  = { "RexNavigateDown", "Navigate down (Rex-aware)" },
    ["<C-k>"]  = { "RexNavigateUp", "Navigate up (Rex-aware)" },
    ["<C-l>"]  = { "RexNavigateRight", "Navigate right (Rex-aware)" },
    ["<C-\\>"] = { "RexNavigatePrevious", "Navigate to previous (Rex-aware)" },
  }
  for lhs, m in pairs(maps) do
    vim.keymap.set("n", lhs, "<cmd>" .. m[1] .. "<cr>", { silent = true, desc = m[2] })
  end
end

-- Opt in: in a terminal window, keys go to the program running in it, so
-- ctrl+h/j/k/l can't leave the window without these. Off by default because it
-- takes those keys from programs in the terminal, such as ctrl+l to clear the
-- screen. ctrl+\ stays unmapped: it starts ctrl+\ ctrl+n, which leaves
-- terminal mode.
if vim.g.rex_navigator_terminal_mappings == 1 then
  local tmaps = {
    ["<C-h>"] = { "RexNavigateLeft", "Navigate left (Rex-aware)" },
    ["<C-j>"] = { "RexNavigateDown", "Navigate down (Rex-aware)" },
    ["<C-k>"] = { "RexNavigateUp", "Navigate up (Rex-aware)" },
    ["<C-l>"] = { "RexNavigateRight", "Navigate right (Rex-aware)" },
  }
  for lhs, m in pairs(tmaps) do
    vim.keymap.set("t", lhs, "<cmd>" .. m[1] .. "<cr>", { silent = true, desc = m[2] })
  end
end
