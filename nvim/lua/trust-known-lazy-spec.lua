-- Worktrees put the same .lazy.lua at a new path, and vim.secure trusts by path, so every new
-- worktree hits the "exrc: Found untrusted code" prompt. Trust the file lazy.nvim will load
-- (the nearest .lazy.lua at or above cwd, as lazy's find_local_spec does) when the trust db
-- already allows its exact contents at another path. Changed contents still prompt.
local file = vim.fs.find(".lazy.lua", { upward = true, path = vim.uv.cwd(), type = "file" })[1]
if not file then return end
file = vim.uv.fs_realpath(file)
if not file then return end

local fd = io.open(file, "rb")
if not fd then return end
local hash = vim.fn.sha256(fd:read "*a")
fd:close()

local db = vim.fs.joinpath(vim.fn.stdpath "state", "trust")
if not vim.uv.fs_stat(db) then return end
local known = false
for line in io.lines(db) do
  local h, p = line:match "^(%S+) (.+)$"
  if p == file then return end -- already decided (allowed or denied): leave it alone
  if h == hash then known = true end
end
if not known then return end

local out = io.open(db, "a")
if out then
  out:write(hash, " ", file, "\n")
  out:close()
end
