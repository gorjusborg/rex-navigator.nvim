-- Specs for the Neovim half, plugin/ and lua/rex-navigator/. They run inside
-- Neovim through nlua: busted --run nvim

local repo = vim.fn.getcwd()
vim.opt.rtp:prepend(repo)

-- Source plugin/rex-navigator.lua again, as Neovim does at startup.
local function load_plugin()
  vim.g.loaded_rex_navigator = nil
  vim.cmd.runtime("plugin/rex-navigator.lua")
end

describe("rex-navigator (Neovim half)", function()
  local nav, calls, notes
  local real_system, real_notify = vim.system, vim.notify
  local saved_env = {}

  before_each(function()
    for _, k in ipairs({ "REX_BLOCK", "TMUX", "REX_BIN_DIR", "PATH" }) do saved_env[k] = vim.env[k] end
    vim.env.REX_BLOCK, vim.env.TMUX = "block:test", nil
    calls, notes = {}, {}
    vim.system = function(cmd) calls[#calls + 1] = cmd; return {} end
    vim.notify = function(msg) notes[#notes + 1] = msg end
    vim.cmd("silent! only")
    package.loaded["rex-navigator"] = nil
    nav = require("rex-navigator")
  end)

  after_each(function()
    vim.system, vim.notify = real_system, real_notify
    for k, v in pairs(saved_env) do vim.env[k] = v end
    vim.g.rex_navigator_terminal_mappings = nil
  end)

  describe("navigate", function()
    it("asks Rex to move at the edge of the layout", function()
      nav.navigate("h")
      assert.are.equal(1, #calls)
      assert.are.same({ "do", "-e" }, { calls[1][2], calls[1][3] })
      assert.matches('focus_direction{ direction = "left" }', calls[1][4], 1, true)
    end)

    it("uses Rex's navigate back for previous", function()
      nav.navigate("p")
      assert.matches("client.navigate.back", calls[1][4], 1, true)
    end)

    it("stays in Neovim when there's a window in that direction", function()
      vim.cmd("vsplit")
      nav.navigate("l")
      assert.are.equal(0, #calls)
      assert.are.equal(2, vim.fn.winnr())
    end)

    it("doesn't ask Rex outside Rex", function()
      vim.env.REX_BLOCK = nil
      nav.navigate("h")
      assert.are.equal(0, #calls)
    end)

    it("doesn't ask Rex inside tmux running in a Rex pane", function()
      vim.env.TMUX = "/tmp/tmux-501/default,1,0"
      nav.navigate("h")
      assert.are.equal(0, #calls)
    end)

    it("rejects an unknown direction without running wincmd", function()
      vim.cmd("vsplit")
      local first = vim.api.nvim_get_current_win()
      local ok, err = pcall(nav.navigate, "x")
      assert.is_false(ok)
      assert.matches('direction must be h, j, k, l or p, not "x"', err, 1, true)
      assert.are.equal(first, vim.api.nvim_get_current_win())
      assert.are.equal(0, #calls)
    end)

    it("warns once, without an error, when rex can't be started", function()
      vim.system = real_system
      vim.env.REX_BIN_DIR, vim.env.PATH = "", "/nonexistent"
      assert.has_no_error(function() nav.navigate("h") end)
      assert.has_no_error(function() nav.navigate("h") end)
      assert.are.equal(1, #notes)
      assert.matches("couldn't run the rex CLI", notes[1], 1, true)
    end)
  end)

  describe("mappings", function()
    it("maps the keys in normal mode", function()
      load_plugin()
      assert.are.equal("<Cmd>RexNavigateLeft<CR>", vim.fn.maparg("<C-h>", "n"))
      assert.are.equal("<Cmd>RexNavigatePrevious<CR>", vim.fn.maparg("<C-\\>", "n"))
    end)

    it("leaves terminal mode alone unless asked", function()
      vim.cmd("silent! tunmap <C-h>")
      load_plugin()
      assert.are.equal("", vim.fn.maparg("<C-h>", "t"))
    end)

    it("maps ctrl+h/j/k/l but never ctrl+\\ in terminal mode when asked", function()
      vim.g.rex_navigator_terminal_mappings = 1
      load_plugin()
      assert.are.equal("<Cmd>RexNavigateLeft<CR>", vim.fn.maparg("<C-h>", "t"))
      assert.are.equal("", vim.fn.maparg("<C-\\>", "t"))
    end)
  end)
end)
