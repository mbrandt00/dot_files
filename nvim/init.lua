vim.g.mapleader = " "
require "lazy-setup"
vim.opt.number = true
vim.opt.relativenumber = true
vim.opt.signcolumn = "yes"
vim.opt.wrap = true
vim.opt.textwidth = 90
vim.opt.ignorecase = true
vim.opt.softtabstop = 2
vim.opt.tabstop = 2 -- Width of a tab character
vim.opt.shiftwidth = 2 -- Width of indentation
vim.opt.expandtab = true -- Convert tabs to spaces
vim.opt.clipboard = "unnamed"
vim.api.nvim_set_keymap("n", "<leader>bd", ":bdelete<CR>", { noremap = true })

-- functions
local builtin = require "telescope.builtin"

vim.keymap.set(
  "n",
  "<leader>fn",
  function() builtin.find_files { cwd = vim.fn.stdpath "config" } end,
  { desc = "[F]ind in [N]eovim config" }
)
vim.cmd [[
augroup highlight_yank
autocmd!
au TextYankPost * silent! lua vim.hl.on_yank({higroup="Visual", timeout=400})
augroup END
]]
vim.keymap.set("n", "<leader>R", "<cmd>source $MYVIMRC<CR>", { silent = true, desc = "Reload config" })

-- Map Alt+j to move down the quickfix list
vim.keymap.set("n", "<A-j>", "<cmd>cnext<CR>", { noremap = true, silent = true, desc = "Next item in quickfix list" })

-- Map Alt+k to move up the quickfix list
vim.keymap.set(
  "n",
  "<A-k>",
  "<cmd>cprev<CR>",
  { noremap = true, silent = true, desc = "Previous item in quickfix list" }
)

vim.keymap.set("n", "<A-q>", "<cmd>copen<CR>", { noremap = true, silent = true, desc = "Open quickfix list" })
vim.keymap.set("n", "<A-c>", "<cmd>cclose<CR>", { noremap = true, silent = true, desc = "Close quickfix list" })

-- Branch review: every hunk this branch changes since it left the base branch
-- (committed and uncommitted) goes into the quickfix list, one entry per hunk,
-- and gitsigns moves its base to the same point so signs, ]c, <leader>hp and the
-- inline word diff show branch changes too. <leader>hB puts gitsigns back on the index.
-- :BranchDiff [base] defaults to origin's default branch, then main, then master
-- (the choice is made by ~/.config/tmux/review-base, shared with revdiff and tuicr).
local review_base = vim.fn.expand "~/.config/tmux/review-base"

-- gitsigns' global change_base/reset_base only reaches buffers opened afterwards,
-- so apply it to every buffer gitsigns has already attached to as well.
local function gitsigns_base(rev)
  local gs = require "gitsigns"
  if rev then gs.change_base(rev, true) else gs.reset_base(true) end
  for _, buf in ipairs(vim.api.nvim_list_bufs()) do
    if vim.api.nvim_buf_is_loaded(buf) and vim.b[buf].gitsigns_status_dict then
      vim.api.nvim_buf_call(buf, function()
        if rev then gs.change_base(rev) else gs.reset_base() end
      end)
    end
  end
end

local function branch_diff_qf(base)
  local function git(args)
    local out = vim.fn.systemlist(vim.list_extend({ "git" }, args))
    return vim.v.shell_error == 0 and out or nil
  end
  local root = (git { "rev-parse", "--show-toplevel" } or {})[1]
  if not root then return vim.notify("Not in a git repo", vim.log.levels.WARN) end
  local mb, label
  if base and base ~= "" then
    mb = (git { "merge-base", base, "HEAD" } or {})[1]
    label = base
  else
    local out = vim.fn.systemlist { review_base, "--any", root }
    mb, label = (out[1] or ""):match "^(%x+)\t(.*)$"
  end
  if not mb then return vim.notify("No base to compare against", vim.log.levels.WARN) end

  gitsigns_base(mb)

  local items, file, hunk = {}, nil, nil
  for _, line in ipairs(git { "-C", root, "diff", "-U0", "--no-color", "--no-ext-diff", mb } or {}) do
    local lnum, count = line:match "^@@ %-%S+ %+(%d+),?(%d*) @@"
    if lnum and file then
      hunk = { filename = file, lnum = math.max(tonumber(lnum), 1), deleted = count == "0" }
      table.insert(items, hunk)
    elseif line:match "^diff " then
      file, hunk = nil, nil
    elseif not hunk and line:match "^%+%+%+ " then
      local path = line:match "^%+%+%+ b/(.*)$"
      file = path and (root .. "/" .. path) -- nil for deleted files: nothing to jump to
    elseif hunk and not hunk.text then
      local sign, body = line:sub(1, 1), line:sub(2)
      if ((sign == "+" and not hunk.deleted) or (sign == "-" and hunk.deleted)) and body:match "%S" then
        hunk.text = (hunk.deleted and "deleted: " or "") .. vim.trim(body)
      end
    end
  end
  for _, it in ipairs(items) do
    it.text, it.deleted = it.text or "", nil
  end
  vim.fn.setqflist({}, " ", { title = "Changes: " .. label, items = items })
  if #items == 0 then return vim.notify("No changes: " .. label) end
  vim.cmd "copen"
end
vim.api.nvim_create_user_command("BranchDiff", function(o) branch_diff_qf(o.args) end, { nargs = "?" })
vim.keymap.set("n", "<leader>fG", branch_diff_qf, { desc = "Quickfix: branch changes vs base" })
vim.keymap.set("n", "<leader>hB", function()
  gitsigns_base(nil)
  vim.notify "gitsigns: back to comparing against the index"
end, { desc = "gitsigns: compare against index again" })

-- Review tools, same keys as tmux prefix+v/V/r/R and on the same worktree (the pane's
-- Claude worktree, else this pane's directory). Lowercase = uncommitted work,
-- uppercase = the whole branch since it left its base (like <leader>fg / <leader>fG).
if vim.env.TMUX and vim.env.TMUX_PANE then
  local function tmux(...) return vim.trim(vim.fn.system(vim.list_extend({ "tmux" }, { ... }))) end
  local function target()
    local pane = vim.env.TMUX_PANE
    local dir = tmux("display", "-p", "-t", pane, "#{?@claude_worktree,#{@claude_worktree},#{pane_current_path}}")
    return pane, dir, tmux("display", "-p", "#{client_name}")
  end
  local bin = vim.fn.expand "~/.config/tmux/"
  local function revdiff(mode)
    local pane, dir, client = target()
    vim.fn.jobstart({ bin .. "revdiff-popup", mode, pane, dir, client }, { detach = true })
  end
  local function tuicr(...)
    local _, dir = target()
    local cmd = table.concat(vim.list_extend({ vim.fn.shellescape(bin .. "tuicr-open") }, { ... }), " ")
    vim.fn.jobstart({ "tmux", "popup", "-d", dir, "-xC", "-yC", "-w95%", "-h95%", "-E", cmd }, { detach = true })
  end
  vim.keymap.set("n", "<leader>rv", function() revdiff "--tree" end, { desc = "revdiff: uncommitted" })
  vim.keymap.set("n", "<leader>rV", function() revdiff "--branch" end, { desc = "revdiff: branch vs base" })
  vim.keymap.set("n", "<leader>rr", function() tuicr "--tree" end, { desc = "tuicr: uncommitted" })
  vim.keymap.set("n", "<leader>rR", function() tuicr() end, { desc = "tuicr: branch or MR" })
end

-- black hole register mapping
vim.api.nvim_set_keymap("n", "<leader><leader>d", '"_d', { noremap = true, silent = true })
vim.api.nvim_set_keymap("n", "<leader><leader>c", '"_c', { noremap = true, silent = true })

-- easy exit out of insert mode
vim.api.nvim_set_keymap("i", "jj", "<Esc>", { noremap = false })
-- close all pop up windows
-- Close all floating windows
vim.api.nvim_create_user_command("CloseFloatingWindows", function(opts)
  for _, window_id in ipairs(vim.api.nvim_list_wins()) do
    if vim.api.nvim_win_get_config(window_id).relative ~= "" then vim.api.nvim_win_close(window_id, opts.bang) end
  end
end, { bang = true, nargs = 0 })

-- Keymap
vim.keymap.set("n", "<leader>cf", "<cmd>CloseFloatingWindows<CR>", { desc = "Close floating windows" })

require "claude-send"
