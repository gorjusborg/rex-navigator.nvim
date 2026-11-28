-- Installs the Rex half: copies the plugin's rex/rex-navigator.lua into Rex's
-- config directory, where Rex's require finds it. A copy rather than a link,
-- so it works the same on every platform; run the install again after
-- updating the plugin (a lazy.nvim build hook can do this).

local env = require("rex-navigator.env")

local M = {}

-- The first line of the Rex half. A file at the target that starts with it is
-- an earlier copy, safe to replace; anything else is left alone without force.
M.header = "-- rex-navigator.nvim: the Rex half."

local function read(path)
  local f = io.open(path, "rb")
  if not f then return nil end
  local s = f:read("*a")
  f:close()
  return s
end

--- Where the copy goes, or nil when Rex's config directory can't be told.
function M.target()
  local dir = env.rex_config_dir()
  return dir and vim.fs.joinpath(dir, "rex-navigator.lua") or nil
end

--- The state of the installed copy, and its path:
---   "current"   the same as the plugin's file
---   "outdated"  an earlier copy, different from the plugin's file
---   "foreign"   a file that isn't a copy of the Rex half
---   "missing"   no file there
---   "no_config_dir", "no_source"   it can't be checked
function M.status()
  local source = read(env.rex_source())
  if not source then return "no_source", env.rex_source() end
  local target = M.target()
  if not target then return "no_config_dir" end
  local copy = read(target)
  if not copy then return "missing", target end
  if copy == source then return "current", target end
  if copy:sub(1, #M.header) == M.header then return "outdated", target end
  return "foreign", target
end

--- Whether Rex's init.lua requires the Rex half: true, false, or nil when
--- there's no init.lua. It finds require("rex-navigator"), require
--- "rex-navigator" and pcall(require, "rex-navigator"). A require that is
--- commented out still counts.
function M.init_requires()
  local dir = env.rex_config_dir()
  local init = dir and read(vim.fs.joinpath(dir, "init.lua"))
  if not init then return nil end
  return init:find("require%s*%(?%s*[\"']rex%-navigator[\"']") ~= nil
    or init:find("require%s*,%s*[\"']rex%-navigator[\"']") ~= nil
end

local function write_atomically(path, data)
  local tmp = path .. ".tmp"
  local f, err = io.open(tmp, "wb")
  if not f then return false, err end
  local ok, werr = f:write(data)
  f:close()
  if not ok then
    os.remove(tmp)
    return false, werr
  end
  local renamed, rerr = vim.uv.fs_rename(tmp, path)
  if not renamed then
    os.remove(tmp)
    return false, rerr
  end
  return true
end

--- Copy the Rex half into Rex's config directory. Returns ok and a message.
--- opts.force replaces a file that isn't a copy of the Rex half.
function M.install(opts)
  opts = opts or {}
  local status, target = M.status()
  if status == "no_source" then
    return false, ("can't read the plugin's Rex half at %s"):format(target)
  elseif status == "no_config_dir" then
    return false, "can't tell where Rex's config is; set $REX_CONFIG to the path of its init.lua"
  elseif status == "foreign" and not opts.force then
    return false, ("%s isn't a copy of rex-navigator's Rex half, so it was left alone; "
      .. "run :RexNavigatorInstall! to replace it"):format(target)
  end

  local msg
  if status == "current" then
    msg = ("the Rex half at %s is already up to date"):format(target)
  else
    local dir = vim.fs.dirname(target)
    if vim.fn.isdirectory(dir) == 0 and vim.fn.mkdir(dir, "p") == 0 then
      return false, ("couldn't create %s"):format(dir)
    end
    local ok, err = write_atomically(target, read(env.rex_source()))
    if not ok then
      return false, ("couldn't write %s: %s"):format(target, tostring(err))
    end
    msg = ("copied the Rex half to %s; run `rex config reload` to load it"):format(target)
  end

  if not M.init_requires() then
    msg = msg .. ([[. Rex won't use it until %s calls require("rex-navigator").setup()]])
      :format(vim.fs.joinpath(vim.fs.dirname(target), "init.lua"))
  end
  return true, msg
end

return M
