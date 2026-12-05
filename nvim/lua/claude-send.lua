-- Ask the Claude pane that opened this nvim (tmux prefix+e) about the selection or file.
--   <leader>k  ask and submit        <leader>K  paste as a draft, no Enter (add more, then send)
-- tmux/editor-toggle.sh sets CLAUDE_PANE; without it, fall back to a Claude pane in this window.
-- The target is checked at send time: it must still be running Claude (a pane whose Claude exited
-- is a shell, which would run the text), and it must not be at a permission prompt (Enter would
-- answer it). Otherwise the text stays in tmux buffer "nvim-claude" for prefix+] by hand.
local M = {}
local BUF = "nvim-claude"

local function tmux(args, stdin)
  local res = vim.system(vim.list_extend({ "tmux" }, args), { stdin = stdin, text = true }):wait()
  return res.code == 0 and vim.trim(res.stdout or "") or nil, res.stderr
end

-- tmux/claude-paste does the checks and the paste; it exits 2 with no Claude pane, 3 at a prompt.
local PASTE = vim.fn.expand "~/.config/tmux/claude-paste"
local FAILED = {
  [2] = "No Claude running in this window. Saved to tmux buffer " .. BUF,
  [3] = "Claude is at a permission prompt. Saved: prefix+] in its pane pastes it",
}

local function send(text, submit)
  if not vim.env.TMUX then return vim.notify("Not inside tmux", vim.log.levels.ERROR) end
  tmux({ "load-buffer", "-b", BUF, "-" }, text)
  local pane = vim.env.CLAUDE_PANE
  if not pane or pane == "" then pane = vim.env.TMUX_PANE end
  local argv = submit and { PASTE, "--submit", pane, BUF } or { PASTE, pane, BUF }
  vim.system(argv, {}, function(res)
    if res.code == 0 then return end
    local msg = FAILED[res.code] or ("claude-paste failed: " .. res.code)
    vim.schedule(function() vim.notify(msg, vim.log.levels.WARN) end)
  end)
end

local function diagnostics(s, e)
  local out = {}
  for _, d in ipairs(vim.diagnostic.get(0)) do
    if d.lnum + 1 >= s and d.lnum + 1 <= e then
      table.insert(out, ("- line %d [%s]: %s"):format(d.lnum + 1, vim.diagnostic.severity[d.severity], d.message))
    end
  end
  return out
end

function M.ask(visual, submit)
  local path = vim.fn.expand "%:." -- relative to nvim's cwd, the session's worktree
  local s, e = vim.fn.line ".", vim.fn.line "."
  local where, code
  if visual then
    s, e = vim.fn.line "v", vim.fn.line "."
    if s > e then s, e = e, s end
    vim.api.nvim_feedkeys(vim.keycode "<Esc>", "nx", false)
    where = ("`%s` lines %d-%d"):format(path, s, e)
    code = table.concat(vim.api.nvim_buf_get_lines(0, s - 1, e, false), "\n")
  else
    where = ("`%s` (cursor on line %d)"):format(path, s)
  end
  local diags = diagnostics(s, e)
  local function build(question)
    local msg = { "In " .. where .. ":" }
    if code then vim.list_extend(msg, { "```" .. vim.bo.filetype, code, "```" }) end
    if #diags > 0 then vim.list_extend(msg, { "Diagnostics:", unpack(diags) }) end
    if question ~= "" then table.insert(msg, question) end
    return table.concat(msg, "\n")
  end
  if not submit then return send(build "", false) end -- draft: type the question in Claude
  vim.ui.input({ prompt = "Ask Claude about " .. where .. ": " }, function(question)
    if question and question ~= "" then send(build(question), true) end
  end)
end

vim.keymap.set("n", "<leader>k", function() M.ask(false, true) end, { desc = "Ask Claude about this line" })
vim.keymap.set("x", "<leader>k", function() M.ask(true, true) end, { desc = "Ask Claude about selection" })
vim.keymap.set("n", "<leader>K", function() M.ask(false, false) end, { desc = "Draft Claude prompt: this line" })
vim.keymap.set("x", "<leader>K", function() M.ask(true, false) end, { desc = "Draft Claude prompt: selection" })

return M
