-- rex-navigator.nvim: the Neovim half.
--
-- Moves between neovim windows with wincmd. At the edge of neovim's layout it
-- asks Rex to move focus to the neighbouring pane instead.

local M = {}

local rex_direction = { h = "left", j = "down", k = "up", l = "right" }

local function in_rex()
  return vim.env.REX_BLOCK ~= nil and vim.env.REX_BLOCK ~= ""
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

local function notify_failure(res)
  if res.code ~= 0 then
    vim.schedule(function()
      local msg = vim.trim(res.stderr ~= "" and res.stderr or res.stdout)
      vim.notify("rex-navigator: " .. msg, vim.log.levels.WARN)
    end)
  end
end

--- Move one window in `direction` ("h", "j", "k", "l" or "p" for previous).
--- At the edge of neovim's layout, hand the move to Rex.
function M.navigate(direction)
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
  vim.system({ rex_bin(), "do", "-e", rex_script(direction) }, { text = true }, notify_failure)
end

return M
