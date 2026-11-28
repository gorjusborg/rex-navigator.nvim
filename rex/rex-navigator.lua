-- rex-navigator.nvim: the Rex half.
--
-- Binds ctrl+h/j/k/l/\ in Rex. When vim, neovim or fzf is running in the
-- focused pane, the key is passed through so the editor can move between its
-- own splits (and hand back to Rex at its edge). Otherwise Rex moves focus.
--
-- Usage, in ~/.config/rex/init.lua:
--
--   require("rex-navigator").setup()
--
-- See the README for options. :RexNavigatorInstall in Neovim copies this
-- file into Rex's config directory and replaces earlier copies, so pass
-- options to setup() in init.lua rather than editing a copy.

local M = {}

-- Programs that receive the keys. Each entry is a Lua pattern that must match
-- the whole process name, compared in lower case. Together these match what
-- vim-tmux-navigator's is_vim pattern does, ^g?(view|l?n?vim?x?|fzf)(diff)?$
-- (Lua patterns can't make "diff" optional, so each comes with and without
-- it). Copy and extend this list to pass the keys to more programs; see the
-- README.
M.default_programs = {
  "g?l?n?vim?x?", "g?l?n?vim?x?diff",
  "g?view",       "g?viewdiff",
  "g?fzf",        "g?fzfdiff",
}

local defaults = {
  keys = {
    left     = "ctrl+h",
    down     = "ctrl+j",
    up       = "ctrl+k",
    right    = "ctrl+l",
    previous = "ctrl+\\",
  },
  -- Lua patterns for the process names (basename, as ps shows it) that should
  -- receive the keys. Replaces the defaults; build on M.default_programs to
  -- keep them.
  programs = M.default_programs,
  -- Name of the Rex action that is defined and bound.
  action = "rex_navigate",
}

-- Why a Lua pattern is malformed, or nil. Lua only reports a bad pattern when
-- matching reaches the bad part, so a trial match can't be relied on to find
-- it; this reads the whole pattern instead.
local function pattern_error(p)
  local i, depth = 1, 0
  while i <= #p do
    local c = p:sub(i, i)
    if c == "%" then
      local nx = p:sub(i + 1, i + 1)
      if nx == "" then return "it ends with %" end
      if nx == "b" then
        if #p < i + 3 then return "%b needs two characters after it" end
        i = i + 4
      elseif nx == "f" then
        if p:sub(i + 2, i + 2) ~= "[" then return "%f needs a [set] after it" end
        i = i + 2
      else
        i = i + 2
      end
    elseif c == "[" then
      local j = i + 1
      if p:sub(j, j) == "^" then j = j + 1 end
      if p:sub(j, j) == "]" then j = j + 1 end -- a ] first is a literal ]
      while true do
        local d = p:sub(j, j)
        if d == "" then return "a [set] is missing its ]" end
        if d == "]" then break end
        j = j + (d == "%" and 2 or 1)
      end
      i = j + 1
    elseif c == "(" then
      depth, i = depth + 1, i + 1
    elseif c == ")" then
      depth, i = depth - 1, i + 1
      if depth < 0 then return "a ) has no matching (" end
    else
      i = i + 1
    end
  end
  if depth > 0 then return "a ( has no matching )" end
end

-- The pattern without a leading ^ or a trailing $ (unless that $ is escaped as
-- %$). setup anchors every pattern itself, and a second anchor would be read as
-- a literal ^ or $, so a pattern written with its own anchors, like "^nvim$",
-- would never match.
local function unanchor(p)
  if p:sub(1, 1) == "^" then p = p:sub(2) end
  if p:sub(-1) == "$" then
    local percents = #p:sub(1, -2):match("%%*$")
    if percents % 2 == 0 then p = p:sub(1, -2) end
  end
  return p
end

local function merge(base, over)
  local out = {}
  for k, v in pairs(base) do out[k] = v end
  for k, v in pairs(over or {}) do
    -- Merge into tables of named fields, such as keys; replace lists.
    local b = base[k]
    if type(v) == "table" and type(b) == "table" and next(b) ~= nil and #b == 0 then
      out[k] = merge(b, v)
    else
      out[k] = v
    end
  end
  return out
end

-- The tty of the pane, found from the process the terminal started.
local function pane_tty(ctx)
  local p = rex.block.call("com.superlogical.terminal", "process",
    { block_id = ctx.block_id })
  local child = p and (p.child or p.foreground)
  if not child then return nil end
  local r = rex.exec({ "ps", "-o", "tty=", "-p", tostring(child.pid) }, { timeout = 2 })
  if not r or not r.ok then return nil end
  local tty = r.stdout:match("%S+")
  if not tty or tty == "??" or tty == "?" then return nil end
  return tty
end

-- Like tmux's is_vim: any live (not stopped, dead or zombie) process on the
-- pane's tty whose name matches. This also finds editors started through a
-- wrapper, where the editor is not the foreground process group leader.
local function editor_in_pane(ctx, matches)
  local tty = pane_tty(ctx)
  if not tty then return false end
  local r = rex.exec({ "ps", "-o", "state=", "-o", "comm=", "-t", tty }, { timeout = 2 })
  if not r or not r.ok then return false end
  for line in r.stdout:gmatch("[^\n]+") do
    local state, comm = line:match("^%s*(%S+)%s+(.-)%s*$")
    if state and not state:match("^[TXZ]") then
      local name = comm:match("([^/]+)$")
      if name and matches(name) then return true end
    end
  end
  return false
end

function M.setup(opts)
  local cfg = merge(defaults, opts)

  -- Anchor each pattern so it matches whole names, and check it now so a bad
  -- one is reported when the config loads rather than on the first key press.
  if type(cfg.programs) ~= "table" then
    error(("rex-navigator: programs must be a list of Lua patterns, not a %s")
      :format(type(cfg.programs)), 2)
  end
  local patterns = {}
  for i, p in ipairs(cfg.programs) do
    if type(p) ~= "string" then
      error(("rex-navigator: programs[%d] must be a string pattern, not a %s")
        :format(i, type(p)), 2)
    end
    local body = unanchor(p)
    local err = pattern_error(body)
    if err then
      error(("rex-navigator: programs[%d] %q is not a valid Lua pattern: %s")
        :format(i, p, err), 2)
    end
    patterns[i] = "^" .. body .. "$"
  end
  local function matches(name)
    name = name:lower()
    for _, p in ipairs(patterns) do
      -- pcall: a mistake pattern_error missed must not break the action.
      local ok, found = pcall(string.match, name, p)
      if ok and found then return true end
    end
    return false
  end

  rex.action{
    name        = cfg.action,
    title       = "Navigate Pane (Vim-aware)",
    description = "Move to the pane in a direction, or pass the key to vim, neovim or fzf.",
    category    = "Panes",
    args        = { key = "string", direction = "string" },
    run         = function(ctx, args)
      if editor_in_pane(ctx, matches) then
        rex.client.queue("pane.send_key", { key = args.key })
      elseif args.direction == "previous" then
        rex.client.queue("client.navigate.back")
      else
        rex.client.queue("pane.focus", { direction = args.direction })
      end
    end,
  }

  for direction, key in pairs(cfg.keys) do
    if key then
      rex.bind(key, cfg.action, { key = key, direction = direction })
    end
  end
end

return M
