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

-- Claude Code's process name is its version, e.g. 2.1.4 (same rule as editor-toggle.sh).
local function is_claude(cmd) return cmd and cmd:match "^%d+%.%d+%.%d+$" ~= nil end

local function pane_info(pane)
  local out = tmux { "display", "-p", "-t", pane, "#{pane_id}\t#{pane_current_command}\t#{pane_in_mode}\t#{@claude_state}" }
  if not out then return end
  local id, cmd, in_mode, state = unpack(vim.split(out, "\t"))
  return { id = id, cmd = cmd, in_mode = in_mode == "1", state = state }
end

local function claude_pane()
  local pane = vim.env.CLAUDE_PANE
  if pane and pane ~= "" then
    local info = pane_info(pane)
    if info and is_claude(info.cmd) then return info end
  end
  local panes = tmux { "list-panes", "-t", vim.env.TMUX_PANE or "", "-F", "#{pane_id} #{pane_current_command}" }
  for line in (panes or ""):gmatch "[^\n]+" do
    local id, cmd = line:match "^(%S+) (%S+)$"
    if is_claude(cmd) then return pane_info(id) end
  end
end

local function send(text, submit)
  if not vim.env.TMUX then return vim.notify("Not inside tmux", vim.log.levels.ERROR) end
  tmux({ "load-buffer", "-b", BUF, "-" }, text)
  local p = claude_pane()
  if not p then
    return vim.notify("No Claude running in this window. Saved to tmux buffer " .. BUF, vim.log.levels.WARN)
  end
  if p.state == "blocked" then
    return vim.notify("Claude is at a permission prompt. Saved: prefix+] in its pane pastes it", vim.log.levels.WARN)
  end
  if p.in_mode then tmux { "send-keys", "-t", p.id, "-X", "cancel" } end -- leave copy mode first
  -- -p: bracketed paste, so newlines stay in the prompt instead of submitting it early.
  tmux { "paste-buffer", "-p", "-b", BUF, "-t", p.id }
  vim.defer_fn(function()
    if submit then tmux { "send-keys", "-t", p.id, "Enter" } end
    tmux { "select-pane", "-Z", "-t", p.id }
  end, 150)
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
