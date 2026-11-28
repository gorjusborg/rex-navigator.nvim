-- Where things are: Rex, its CLI, its config directory, and this plugin.

local M = {}

-- In a Rex pane, and not inside tmux running in one. REX_BLOCK is inherited by
-- everything started from the pane, so inside tmux it names the pane tmux
-- runs in, and moving at Neovim's edge is tmux's job, not Rex's.
function M.in_rex()
  local block, tmux = vim.env.REX_BLOCK, vim.env.TMUX
  return block ~= nil and block ~= "" and (tmux == nil or tmux == "")
end

function M.rex_bin()
  local dir = vim.env.REX_BIN_DIR
  if dir and dir ~= "" then
    local bin = vim.fs.joinpath(dir, "rex")
    if vim.fn.executable(bin) == 1 then return bin end
  end
  return "rex"
end

local function set(v) return v ~= nil and v ~= "" end

--- Rex's config directory, found the way Rex finds init.lua: the directory of
--- $REX_CONFIG when it's set, otherwise %AppData%\rex on Windows and
--- $XDG_CONFIG_HOME/rex or ~/.config/rex elsewhere. Nil if it can't be told.
function M.rex_config_dir()
  if set(vim.env.REX_CONFIG) then
    return vim.fs.dirname(vim.fs.normalize(vim.env.REX_CONFIG))
  end
  if vim.fn.has("win32") == 1 then
    return set(vim.env.APPDATA) and vim.fs.joinpath(vim.env.APPDATA, "rex") or nil
  end
  if set(vim.env.XDG_CONFIG_HOME) then
    return vim.fs.joinpath(vim.env.XDG_CONFIG_HOME, "rex")
  end
  local home = vim.env.HOME
  return set(home) and vim.fs.joinpath(home, ".config", "rex") or nil
end

--- The plugin's own rex/rex-navigator.lua, found from this file's location.
function M.rex_source()
  local here = debug.getinfo(1, "S").source:sub(2) -- lua/rex-navigator/env.lua
  local root = vim.fn.fnamemodify(here, ":p:h:h:h")
  return vim.fs.joinpath(root, "rex", "rex-navigator.lua")
end

return M
