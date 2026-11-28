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
