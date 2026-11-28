-- :checkhealth rex-navigator

local env = require("rex-navigator.env")
local install = require("rex-navigator.install")

local M = {}

local health = vim.health

-- Run the rex CLI and return its output, or nil and why it failed.
local function rex(args)
  local ok, proc = pcall(vim.system, vim.list_extend({ env.rex_bin() }, args), { text = true })
  if not ok then return nil, tostring(proc) end
  local res = proc:wait(3000)
  if res.code ~= 0 then
    return nil, vim.trim(res.stderr ~= "" and res.stderr or res.stdout or "")
  end
  return res.stdout
end

function M.check()
  health.start("rex-navigator: Neovim")

  if vim.fn.has("nvim-0.10") == 1 then
    health.ok("Neovim " .. tostring(vim.version()))
  else
    health.error("Neovim 0.10 or later is required")
  end

  local in_pane = vim.env.REX_BLOCK ~= nil and vim.env.REX_BLOCK ~= ""
  if not in_pane then
    health.info("Not in a Rex pane ($REX_BLOCK isn't set), so the keys only move between Neovim windows")
  elseif not env.in_rex() then
    health.info("Inside tmux in a Rex pane ($TMUX is set), so moving past Neovim's edge is left to tmux")
  else
    health.ok("In a Rex pane")
  end

  local version, verr = rex({ "version" })
  if version then
    health.ok(("rex CLI: %s (%s)"):format(vim.trim(version):match("[^\n]*"), env.rex_bin()))
  else
    health.error(("Can't run the rex CLI (%s): %s"):format(env.rex_bin(), verr),
      { "Install Rex, or put its rex command on PATH" })
  end

  health.start("rex-navigator: Rex config")

  local dir = env.rex_config_dir()
  if dir then
    health.info("Rex config directory: " .. dir)
  end

  -- Whether Rex has the action loaded, which also covers a Rex half loaded
  -- from somewhere other than the copy, such as through package.path.
  local loaded
  if version then
    local actions = rex({ "actions" })
    loaded = actions and actions:find("rex_navigate", 1, true) ~= nil
  end

  local status, target = install.status()
  if status == "current" then
    health.ok("The Rex half is installed and up to date: " .. target)
  elseif status == "outdated" then
    health.warn("The Rex half at " .. target .. " is out of date",
      { "Run :RexNavigatorInstall, then `rex config reload`" })
  elseif status == "foreign" then
    health.warn(target .. " isn't a copy of rex-navigator's Rex half",
      { "Run :RexNavigatorInstall! to replace it" })
  elseif status == "missing" and loaded then
    health.info("No copy at " .. target .. ", but Rex has the action loaded from elsewhere "
      .. "(for example through package.path), so its version can't be checked")
  elseif status == "missing" then
    health.warn("The Rex half isn't installed at " .. target,
      { "Run :RexNavigatorInstall, then `rex config reload`" })
  elseif status == "no_config_dir" then
    health.warn("Can't tell where Rex's config is", { "Set $REX_CONFIG to the path of its init.lua" })
  else
    health.error("Can't read the plugin's Rex half at " .. tostring(target))
  end

  local requires = install.init_requires()
  if requires then
    health.ok("Rex's init.lua requires rex-navigator")
  elseif requires == false then
    health.warn("Rex's init.lua doesn't require rex-navigator",
      { [[Add require("rex-navigator").setup() to it, then run `rex config reload`]] })
  else
    health.warn("There's no init.lua in Rex's config directory",
      { [[Create it with require("rex-navigator").setup(), then run `rex config reload`]] })
  end

  if loaded then
    health.ok("Rex has the rex_navigate action loaded")
  elseif loaded == false then
    health.warn("Rex hasn't loaded the rex_navigate action", {
      "Run `rex config reload`",
      "If setup() is given a different action name, this check doesn't apply",
    })
  end
end

return M
