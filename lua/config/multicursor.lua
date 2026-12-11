-- ╭────────────────────────────────────────────────────────╮
-- │         Native Multicursor — Neovim 0.13 Keymaps       │
-- ╰────────────────────────────────────────────────────────╯
-- Neovim 0.13 内置多光标取代了 multicursor.nvim：光标就是
-- nvim.multicursor 命名空间里的 extmark，主光标仍是普通光标。
-- 这里把原先插件的键位逐一对到原生命令/API 上，保持操作习惯不变。

local M = {}

local ns = vim.api.nvim_create_namespace("nvim.multicursor")

local function has_cursors()
  return #vim.api.nvim_buf_get_extmarks(0, ns, 0, -1, {}) > 0
end

--- 匹配当前 <cword> 的所有位置（遵循 'iskeyword'，中英文都适用）
---@param word string
---@return table[] { lnum, byteidx } 均为 0-based
local function word_matches(word)
  local pat = "\\V\\<" .. vim.fn.escape(word, "\\") .. "\\>"
  return vim.fn.matchbufline("%", pat, 1, "$")
end

--- 相对主光标找下一个/上一个匹配位置
---@param dir number 1 向前，-1 向后
---@return integer[]|nil { row, col } row 为 1-based，col 为 0-based
local function next_match(dir)
  local word = vim.fn.expand("<cword>")
  if word == "" then
    return nil
  end
  local cur = vim.api.nvim_win_get_cursor(0)
  local row, col = cur[1] - 1, cur[2]
  local matches = word_matches(word)
  local found

  if dir > 0 then
    for _, m in ipairs(matches) do
      if m.lnum - 1 > row or (m.lnum - 1 == row and m.byteidx > col) then
        found = m
        break
      end
    end
  else
    for i = #matches, 1, -1 do
      local m = matches[i]
      if m.lnum - 1 < row or (m.lnum - 1 == row and m.byteidx < col) then
        found = m
        break
      end
    end
  end

  if not found then
    return nil
  end
  return { found.lnum, found.byteidx }
end

--- 把主光标当前位置留成一个光标，主光标再移到目标位置
---@param pos integer[] { row(1-based), col(0-based) }
local function split_to(pos)
  local cur = vim.api.nvim_win_get_cursor(0)
  vim.api.nvim_buf_set_extmark(0, ns, cur[1] - 1, cur[2], {})
  vim.api.nvim_win_set_cursor(0, pos)
end

--- 加光标并移到下一个/上一个匹配（原 matchAddCursor）
local function add_match(dir)
  local pos = next_match(dir)
  if pos then
    split_to(pos)
  end
end

--- 只跳过到下一个/上一个匹配（原 matchSkipCursor）
local function skip_match(dir)
  local pos = next_match(dir)
  if pos then
    vim.api.nvim_win_set_cursor(0, pos)
  end
end

--- 加光标并移动主光标（原 lineAddCursor）：1Q 保证只加不切换
local function add_line(dir)
  vim.cmd("normal! 1Q" .. (dir > 0 and "j" or "k"))
end

--- 去掉主光标所在位置的光标（原 deleteCursor）
local function delete_cursor()
  if has_cursors() then
    vim.cmd("normal! 2Q")
  end
end

--- 清空 / 恢复上次的光标（原 toggleCursor）
local function toggle_cursors()
  if has_cursors() then
    vim.api.nvim_buf_clear_namespace(0, ns, 0, -1)
  else
    vim.cmd("normal! gQ")
  end
end

--- 在光标间跳转，没有光标时退回普通左右移动（原 prevCursor/nextCursor）
local function jump_cursor(dir)
  if has_cursors() then
    vim.cmd("normal! " .. (dir > 0 and "]C" or "[C"))
  else
    vim.api.nvim_feedkeys(vim.keycode(dir > 0 and "<Right>" or "<Left>"), "n", false)
  end
end

M.setup = function()
  local keys = require("config.keymaps").multicursor
  local set = vim.keymap.set
  local opts = function(desc)
    return { noremap = true, silent = true, desc = desc }
  end

  -- 光标按行增删
  set({ "n", "x" }, keys.addCursorAbove, function() add_line(-1) end, opts("Add Cursor Above"))
  set({ "n", "x" }, keys.addCursorBelow, function() add_line(1) end, opts("Add Cursor Below"))
  set({ "n", "x" }, keys.skipCursorAbove, function() vim.cmd("normal! k") end, opts("Skip Cursor Above"))
  set({ "n", "x" }, keys.skipCursorBelow, function() vim.cmd("normal! j") end, opts("Skip Cursor Below"))

  -- 光标按匹配增删（逐个，等价原 matchAddCursor / matchSkipCursor）
  set("n", keys.addNextMatch, function() add_match(1) end, opts("Add Cursor Next Match"))
  set("n", keys.addPrevMatch, function() add_match(-1) end, opts("Add Cursor Prev Match"))
  set("n", keys.skipNextMatch, function() skip_match(1) end, opts("Skip Cursor Next Match"))
  set("n", keys.skipPrevMatch, function() skip_match(-1) end, opts("Skip Cursor Prev Match"))

  -- 选区内每个匹配各放一个光标（原生只有“一次全放”，没有逐个）
  set("x", keys.addNextMatch, "zq*", opts("Add Cursors In Selection"))

  -- 鼠标加/减光标由原生 <C-LeftMouse> 提供，无需映射
  -- 在光标间跳转
  set({ "n", "x" }, keys.prevCursor, function() jump_cursor(-1) end, opts("Prev Cursor"))
  set({ "n", "x" }, keys.nextCursor, function() jump_cursor(1) end, opts("Next Cursor"))
  set({ "n", "x" }, keys.deleteCursor, delete_cursor, opts("Delete Cursor"))

  -- 清空 / 恢复
  set({ "n", "x" }, keys.toggleCursor, toggle_cursors, opts("Toggle Cursors"))

  -- 收起光标：<C-l>（原生）；恢复：gQ
end

return M
