-- Specs for the Rex half, rex/rex-navigator.lua. They run on plain Lua 5.1,
-- the Lua Rex uses, with Rex's API replaced by a stub.

local function stub_rex(state)
  return {
    block = {
      call = function() return { child = { pid = 1 } } end,
    },
    exec = function(argv)
      if argv[3] == "tty=" then return { ok = true, stdout = "ttys001\n" } end
      return { ok = true, stdout = state.ps }
    end,
    client = {
      queue = function(name, args) state.queued[#state.queued + 1] = { name, args } end,
    },
    action = function(a) state.action = a end,
    bind = function(key, name, args) state.binds[key] = args end,
  }
end

describe("rex-navigator (Rex half)", function()
  local state, nav

  before_each(function()
    state = { queued = {}, binds = {}, ps = "" }
    _G.rex = stub_rex(state)
    package.loaded["rex-navigator"] = nil
    nav = require("rex-navigator")
  end)

  -- Press a key with these processes on the pane's terminal ("STATE NAME"
  -- lines, as ps prints them) and return the client action Rex queued.
  local function press(processes, direction)
    state.ps = table.concat(processes, "\n") .. "\n"
    state.queued = {}
    state.action.run({ block_id = "block:test" },
      { key = "ctrl+h", direction = direction or "left" })
    return state.queued[1]
  end

  local function passes_through(cfg, name)
    nav.setup(cfg)
    local q = press({ "Ss   -bash", "S+   /usr/local/bin/" .. name })
    return q[1] == "pane.send_key"
  end

  describe("the action", function()
    before_each(function() nav.setup() end)

    it("passes the key to an editor in the pane", function()
      assert.are.same({ "pane.send_key", { key = "ctrl+h" } },
        press({ "Ss   -bash", "S+   /opt/homebrew/bin/nvim" }))
    end)

    it("moves focus when no editor is in the pane", function()
      assert.are.same({ "pane.focus", { direction = "left" } },
        press({ "Ss   -bash", "S+   /usr/bin/top" }))
    end)

    it("navigates back for previous when no editor is in the pane", function()
      assert.are.same({ "client.navigate.back" },
        { press({ "Ss+  -bash" }, "previous")[1] })
    end)

    it("finds an editor started through a wrapper", function()
      assert.are.same("pane.send_key",
        press({ "Ss   -bash", "S+   /bin/sh", "S+   nvim" })[1])
    end)

    it("ignores a stopped or zombie editor", function()
      assert.are.same("pane.focus",
        press({ "Ss+  -bash", "T    nvim", "Z    vim" })[1])
    end)
  end)

  describe("default_programs", function()
    -- Every name vim-tmux-navigator's ^g?(view|l?n?vim?x?|fzf)(diff)?$ matches.
    local function tmux_names()
      local names = {}
      for _, g in ipairs({ "", "g" }) do
        for _, d in ipairs({ "", "diff" }) do
          names[#names + 1] = g .. "view" .. d
          names[#names + 1] = g .. "fzf" .. d
          for _, l in ipairs({ "", "l" }) do
            for _, n in ipairs({ "", "n" }) do
              for _, m in ipairs({ "", "m" }) do
                for _, x in ipairs({ "", "x" }) do
                  names[#names + 1] = g .. l .. n .. "vi" .. m .. x .. d
                end
              end
            end
          end
        end
      end
      return names
    end

    it("match every name vim-tmux-navigator's is_vim matches", function()
      local names = tmux_names()
      assert.are.equal(72, #names)
      for _, name in ipairs(names) do
        assert.is_true(passes_through(nil, name), name)
      end
    end)

    it("reject names that only look similar", function()
      for _, name in ipairs({ "vimtutor", "nvim-qt", "xvim", "vimdif", "fzf-tmux", "views", "v" }) do
        assert.is_false(passes_through(nil, name), name)
      end
    end)

    it("ignore case, so MacVim's Vim matches", function()
      assert.is_true(passes_through(nil, "Vim"))
    end)
  end)

  describe("programs", function()
    it("replaces the defaults", function()
      assert.is_true(passes_through({ programs = { "lazygit" } }, "lazygit"))
      assert.is_false(passes_through({ programs = { "lazygit" } }, "nvim"))
    end)

    it("can extend a copy of the defaults", function()
      local programs = { "lazygit" }
      for _, p in ipairs(nav.default_programs) do programs[#programs + 1] = p end
      assert.is_true(passes_through({ programs = programs }, "lazygit"))
      assert.is_true(passes_through({ programs = programs }, "nvim"))
    end)

    it("passes nothing through when empty", function()
      assert.is_false(passes_through({ programs = {} }, "nvim"))
    end)

    it("matches whole names only", function()
      assert.is_false(passes_through({ programs = { "vim" } }, "nvim"))
      assert.is_true(passes_through({ programs = { "n?vim" } }, "nvim"))
    end)

    it("accepts patterns written with their own anchors", function()
      for _, p in ipairs({ "^nvim$", "^nvim", "nvim$" }) do
        assert.is_true(passes_through({ programs = { p } }, "nvim"), p)
      end
      assert.is_false(passes_through({ programs = { "^nvim$" } }, "nvim-qt"))
    end)

    it("keeps an escaped %$ as a literal $", function()
      assert.is_true(passes_through({ programs = { "cost%$" } }, "cost$"))
      assert.is_false(passes_through({ programs = { "cost%$" } }, "cost"))
      assert.is_true(passes_through({ programs = { "a%%$" } }, "a%"))
    end)

    it("rejects a malformed pattern when setup runs", function()
      for _, p in ipairs({ "lazy[git", "vim%", "%b(", "(vim", "vim)" }) do
        assert.has_error(function() nav.setup({ programs = { p } }) end)
      end
      local ok, err = pcall(nav.setup, { programs = { "nvim", "lazy[git" } })
      assert.is_false(ok)
      assert.matches('programs%[2%] "lazy%[git" is not a valid Lua pattern', err)
    end)

    it("accepts valid patterns that look unusual", function()
      for _, p in ipairs({ "%[x", "[%]]", "[]a]", "[^]a]", "%bxy", "%f[%w]vim", "(n)vim", "git%-delta" }) do
        assert.has_no_error(function() nav.setup({ programs = { p } }) end, p)
      end
    end)

    it("rejects values that aren't a list of strings", function()
      local ok, err = pcall(nav.setup, { programs = "nvim" })
      assert.is_false(ok)
      assert.matches("programs must be a list of Lua patterns, not a string", err)
      ok, err = pcall(nav.setup, { programs = { "nvim", 42 } })
      assert.is_false(ok)
      assert.matches("programs%[2%] must be a string pattern, not a number", err)
    end)
  end)

  describe("keys", function()
    it("binds all five keys by default", function()
      nav.setup()
      assert.are.same({
        ["ctrl+h"] = { key = "ctrl+h", direction = "left" },
        ["ctrl+j"] = { key = "ctrl+j", direction = "down" },
        ["ctrl+k"] = { key = "ctrl+k", direction = "up" },
        ["ctrl+l"] = { key = "ctrl+l", direction = "right" },
        ["ctrl+\\"] = { key = "ctrl+\\", direction = "previous" },
      }, state.binds)
    end)

    it("keeps the other defaults when some are overridden, and false unbinds", function()
      nav.setup({ keys = { left = "alt+h", previous = false } })
      local bound = {}
      for key in pairs(state.binds) do bound[#bound + 1] = key end
      table.sort(bound)
      assert.are.same({ "alt+h", "ctrl+j", "ctrl+k", "ctrl+l" }, bound)
    end)
  end)
end)
