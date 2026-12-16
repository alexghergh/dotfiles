-- statusline for the chats and one-shot requests in `lua/shared/agent_sessions.lua`
--
-- call `setup()` once, then use `%{%v:lua.require'shared.agent_statusline'.render()%}`
-- in the statusline so Neovim interprets the focused chat's highlight

local sessions = require('shared.agent_sessions')
local glyphs = require('shared.glyphs').codecompanion
local M = {}

local chats = {}
local requests = 0
local frame = 1
local timer

-- CodeCompanion cycles through chats in buffer order, e.g. 2 before 10
local function chat_order(a, b)
    if a.plugin.name == b.plugin.name then
        return a.id < b.id
    end
    return a.plugin.name < b.plugin.name
end

local function spin()
    frame = frame % #glyphs.spinner + 1
    vim.cmd.redrawstatus()
end

-- sort on session changes, since Neovim also evaluates the statusline on cursor movement
local function refresh()
    requests = vim.tbl_count(sessions.one_shot_requests)
    local working = requests > 0
    chats = {}
    for _, chat in pairs(sessions.persistent_chats) do
        chats[#chats + 1] = chat
        working = working or chat.state == 'working'
    end
    table.sort(chats, chat_order)

    if working and not timer then
        timer = vim.fn.timer_start(120, spin, { ['repeat'] = -1 })
    elseif not working and timer then
        vim.fn.timer_stop(timer)
        timer = nil
        frame = 1
    end
    vim.cmd.redrawstatus()
end

function M.render()
    local spinner = glyphs.spinner[frame]
    local parts = {}
    if requests > 0 then
        parts[1] = string.rep(spinner, requests, '  ')
        if #chats > 0 then
            parts[2] = ' | '
        end
    end

    for i, chat in ipairs(chats) do
        local symbol = glyphs.chat_ready
        if chat.state == 'waiting' then
            symbol = glyphs.pending_tool_approval
        elseif chat.state == 'working' then
            -- the other two glyphs occupy two cells
            symbol = spinner .. ' '
        end

        local entry = string.format(' %d %s ', i, symbol)
        if chat.plugin.is_focused(chat.id) then
            entry = '%#CodeCompanionChatFocusedStatusLine#' .. entry .. '%#StatusLineColor3#'
        end
        parts[#parts + 1] = entry
    end
    return table.concat(parts) .. ' '
end

function M.setup()
    vim.api.nvim_create_autocmd('User', {
        group = vim.api.nvim_create_augroup('AgentStatusline', { clear = true }),
        pattern = 'AgentStatusChanged',
        callback = refresh,
    })
    refresh()
end

return M
