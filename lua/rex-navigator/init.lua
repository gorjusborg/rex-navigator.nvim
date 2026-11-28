-- rex-navigator.nvim: the Neovim half.
--
-- Moves between Neovim windows with wincmd. At the edge of Neovim's layout it
-- asks Rex to move focus to the neighbouring pane instead.

local M = {}

local rex_direction = { h = "left", j = "down", k = "up", l = "right", p = "previous" }

-- In a Rex pane, and not inside tmux running in one. REX_BLOCK is inherited by
-- everything started from the pane, so inside tmux it names the pane tmux
-- runs in, and moving at Neovim's edge is tmux's job, not Rex's.
local function in_rex()
  local block, tmux = vim.env.REX_BLOCK, vim.env.TMUX
  return block ~= nil and block ~= "" and (tmux == nil or tmux == "")
end

local function rex_bin()
  local dir = vim.env.REX_BIN_DIR
  if dir and dir ~= "" and vim.fn.executable(dir .. "/rex") == 1 then
    return dir .. "/rex"
  end
  return "rex"
end

local function rex_script(direction)
  if direction == "p" then
    return 'rex.client.queue("client.navigate.back")'
  end
  return ('local r, e = rex.session.focus_direction{ direction = %q }\n'
    .. 'if r == nil then error(e, 0) end'):format(rex_direction[direction])
end

local function warn(msg)
  vim.notify("rex-navigator: " .. msg, vim.log.levels.WARN)
end

local function notify_failure(res)
  if res.code ~= 0 then
    vim.schedule(function()
      warn(vim.trim(res.stderr ~= "" and res.stderr or res.stdout))
    end)
  end
end

-- Warn only once when rex can't be started, rather than on every move.
local warned_spawn = false

--- Move one window in `direction` ("h", "j", "k", "l" or "p" for previous).
--- At the edge of Neovim's layout, hand the move to Rex.
function M.navigate(direction)
  if not rex_direction[direction] then
    error(("rex-navigator: direction must be h, j, k, l or p, not %s")
      :format(vim.inspect(direction)), 2)
  end
  local before = vim.api.nvim_get_current_win()
  local ok, err = pcall(vim.cmd.wincmd, direction)
  if not ok then
    vim.notify(err, vim.log.levels.ERROR)
    return
  end
  if vim.api.nvim_get_current_win() ~= before or not in_rex() then
    return
  end
  if vim.g.rex_navigator_save_on_switch == 1 then
    pcall(vim.cmd, "silent! update")
  elseif vim.g.rex_navigator_save_on_switch == 2 then
    pcall(vim.cmd, "silent! wall")
  end
  local started, spawn_err = pcall(vim.system,
    { rex_bin(), "do", "-e", rex_script(direction) }, { text = true }, notify_failure)
  if not started and not warned_spawn then
    warned_spawn = true
    warn("couldn't run the rex CLI, so moving to Rex panes won't work: " .. tostring(spawn_err))
  end
end

return M
