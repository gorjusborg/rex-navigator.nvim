-- Specs for installing the Rex half and for :checkhealth. They run inside
-- Neovim through nlua: busted --run nvim

vim.opt.rtp:prepend(vim.fn.getcwd())

local function read(path)
  local f = assert(io.open(path, "rb"))
  local s = f:read("*a")
  f:close()
  return s
end

local function write(path, data)
  vim.fn.mkdir(vim.fs.dirname(path), "p")
  local f = assert(io.open(path, "wb"))
  f:write(data)
  f:close()
end

local saved_env = {}
local env_keys = { "REX_CONFIG", "XDG_CONFIG_HOME", "HOME", "REX_BLOCK", "TMUX", "REX_BIN_DIR" }

local function fresh(name)
  package.loaded["rex-navigator.env"] = nil
  package.loaded["rex-navigator.install"] = nil
  package.loaded["rex-navigator.health"] = nil
  return require(name)
end

describe("installing the Rex half", function()
  local dir, install, source

  before_each(function()
    for _, k in ipairs(env_keys) do saved_env[k] = vim.env[k] end
    dir = vim.fn.tempname()
    vim.env.REX_CONFIG = vim.fs.joinpath(dir, "rex", "init.lua")
    install = fresh("rex-navigator.install")
    source = read(require("rex-navigator.env").rex_source())
  end)

  after_each(function()
    for _, k in ipairs(env_keys) do vim.env[k] = saved_env[k] end
    vim.fn.delete(dir, "rf")
  end)

  local function target() return vim.fs.joinpath(dir, "rex", "rex-navigator.lua") end

  describe("Rex's config directory", function()
    it("is the directory of $REX_CONFIG when it's set", function()
      assert.are.equal(vim.fs.joinpath(dir, "rex"), require("rex-navigator.env").rex_config_dir())
    end)

    it("is $XDG_CONFIG_HOME/rex, then ~/.config/rex, without $REX_CONFIG", function()
      if vim.fn.has("win32") == 1 then return end
      local env = require("rex-navigator.env")
      vim.env.REX_CONFIG, vim.env.XDG_CONFIG_HOME = nil, "/xdg"
      assert.are.equal("/xdg/rex", env.rex_config_dir())
      vim.env.XDG_CONFIG_HOME, vim.env.HOME = nil, "/home/me"
      assert.are.equal("/home/me/.config/rex", env.rex_config_dir())
    end)
  end)

  it("copies the plugin's file when there's none, creating the directory", function()
    assert.are.equal("missing", (install.status()))
    local ok, msg = install.install()
    assert.is_true(ok)
    assert.are.equal(source, read(target()))
    assert.are.equal("current", (install.status()))
    assert.matches("rex config reload", msg, 1, true)
  end)

  it("says when the copy is already up to date", function()
    install.install()
    local ok, msg = install.install()
    assert.is_true(ok)
    assert.matches("already up to date", msg, 1, true)
  end)

  it("replaces an earlier copy", function()
    write(target(), install.header .. "\n-- an older version\n")
    assert.are.equal("outdated", (install.status()))
    assert.is_true((install.install()))
    assert.are.equal(source, read(target()))
  end)

  it("leaves a file that isn't a copy alone unless forced", function()
    write(target(), "-- my own rex-navigator.lua\n")
    assert.are.equal("foreign", (install.status()))
    local ok, msg = install.install()
    assert.is_false(ok)
    assert.matches("RexNavigatorInstall!", msg, 1, true)
    assert.are.equal("-- my own rex-navigator.lua\n", read(target()))

    assert.is_true((install.install({ force = true })))
    assert.are.equal(source, read(target()))
  end)

  it("reminds you to require it when init.lua doesn't", function()
    write(vim.fs.joinpath(dir, "rex", "init.lua"), 'rex.bind("ctrl+a>c", "client.tab.new")\n')
    assert.is_false(install.init_requires())
    local _, msg = install.install()
    assert.matches([[won't use it until .- calls require%("rex%-navigator"%)%.setup%(%)]], msg)
  end)

  it("doesn't remind you when init.lua already requires it", function()
    for _, line in ipairs({
      'require("rex-navigator").setup{}',
      "require 'rex-navigator'.setup()",
      'local ok, nav = pcall(require, "rex-navigator")',
    }) do
      write(vim.fs.joinpath(dir, "rex", "init.lua"), line .. "\n")
      assert.is_true(install.init_requires(), line)
      local _, msg = install.install()
      assert.is_nil(msg:find("won't use it", 1, true), line)
    end
  end)

  it("fails clearly when Rex's config directory can't be told", function()
    if vim.fn.has("win32") == 1 then return end
    vim.env.REX_CONFIG, vim.env.XDG_CONFIG_HOME, vim.env.HOME = nil, nil, nil
    local ok, msg = install.install()
    assert.is_false(ok)
    assert.matches("REX_CONFIG", msg, 1, true)
  end)
end)

describe(":checkhealth rex-navigator", function()
  local dir, reports, real_health, real_system

  -- Stub the rex CLI: `rex version` works, `rex actions` lists `actions`.
  local function stub_rex(actions)
    vim.system = function(cmd)
      local out = cmd[2] == "version" and "rex 0.1.0\n" or actions
      return { wait = function() return { code = 0, stdout = out, stderr = "" } end }
    end
  end

  local function run_check()
    reports = {}
    local function record(kind) return function(msg) reports[#reports + 1] = kind .. ": " .. msg end end
    vim.health = {
      start = record("start"), ok = record("ok"), warn = record("warn"),
      info = record("info"), error = record("error"),
    }
    fresh("rex-navigator.health").check()
    return table.concat(reports, "\n")
  end

  before_each(function()
    for _, k in ipairs(env_keys) do saved_env[k] = vim.env[k] end
    real_health, real_system = vim.health, vim.system
    dir = vim.fn.tempname()
    vim.env.REX_CONFIG = vim.fs.joinpath(dir, "rex", "init.lua")
    vim.env.REX_BLOCK, vim.env.TMUX = "block:test", nil
  end)

  after_each(function()
    vim.health, vim.system = real_health, real_system
    for _, k in ipairs(env_keys) do vim.env[k] = saved_env[k] end
    vim.fn.delete(dir, "rf")
  end)

  it("reports an installed, required and loaded Rex half as ok", function()
    stub_rex("rex_navigate   Navigate Pane (Vim-aware)\n")
    write(vim.fs.joinpath(dir, "rex", "init.lua"), 'require("rex-navigator").setup()\n')
    fresh("rex-navigator.install").install()
    local out = run_check()
    assert.matches("ok: The Rex half is installed and up to date", out, 1, true)
    assert.matches("ok: Rex's init.lua requires rex-navigator", out, 1, true)
    assert.matches("ok: Rex has the rex_navigate action loaded", out, 1, true)
    assert.is_nil(out:find("warn:", 1, true))
  end)

  it("warns about an out-of-date copy", function()
    stub_rex("rex_navigate\n")
    write(vim.fs.joinpath(dir, "rex", "rex-navigator.lua"),
      fresh("rex-navigator.install").header .. "\n-- older\n")
    assert.matches("warn: The Rex half at .- is out of date", run_check())
  end)

  it("warns when it isn't installed and Rex hasn't loaded it", function()
    stub_rex("flip_layout\n")
    local out = run_check()
    assert.matches("warn: The Rex half isn't installed", out, 1, true)
    assert.matches("warn: Rex hasn't loaded the rex_navigate action", out, 1, true)
  end)

  it("accepts a Rex half loaded from elsewhere, such as package.path", function()
    stub_rex("rex_navigate\n")
    local out = run_check()
    assert.matches("info: No copy at .-, but Rex has the action loaded from elsewhere", out)
    assert.is_nil(out:find("warn: The Rex half isn't installed", 1, true))
  end)
end)
