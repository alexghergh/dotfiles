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

-- advance the spinner in all statuslines and prompt winbars, even when the cursor isn't moving
local function spin()
    frame = frame % #glyphs.spinner + 1
    vim.cmd.redrawstatus({ bang = true })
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

    -- all chats and one-shot requests share a timer; a chat waiting for approval doesn't need it
    if working and not timer then
        timer = vim.fn.timer_start(120, spin, { ['repeat'] = -1 })
    elseif not working and timer then
        vim.fn.timer_stop(timer)
        timer = nil
        frame = 1
    end
    vim.cmd.redrawstatus({ bang = true })
end

-- keep the status indicator two cells wide so the text next to it doesn't move when the state changes
---@param state AgentChatState
local function chat_symbol(state)
    if state == 'waiting' then
        return glyphs.pending_tool_approval
    elseif state == 'working' then
        -- the other two glyphs occupy two cells
        return glyphs.spinner[frame] .. ' '
    end
    return glyphs.chat_ready
end

-- show the status of a single chat in its prompt winbar (see lua/modules/ai.lua);
-- the ID includes the plugin name, e.g. 'codecompanion:12' for buffer 12
---@param chat_id string
function M.render_chat(chat_id)
    local chat = sessions.persistent_chats[chat_id]
    return chat and chat_symbol(chat.state) or '  '
end

-- show one spinner per one-shot request, followed by the numbered chats; the numbers follow the order in which the plugin cycles through chats
function M.render()
    local parts = {}
    if requests > 0 then
        parts[1] = string.rep(glyphs.spinner[frame], requests, '  ')
        if #chats > 0 then
            parts[2] = ' | '
        end
    end

    for i, chat in ipairs(chats) do
        local entry = string.format(' %d %s ', i, chat_symbol(chat.state))
        -- switching windows can change which chat is focused without triggering AgentStatusChanged
        if chat.plugin.is_focused(chat.id) then
            entry = '%#CodeCompanionChatFocusedStatusLine#' .. entry .. '%#StatusLineColor3#'
        end
        parts[#parts + 1] = entry
    end
    return table.concat(parts) .. ' '
end

-- listen for changes to the agent sessions and pick up any requests already running at startup
function M.setup()
    vim.api.nvim_create_autocmd('User', {
        group = vim.api.nvim_create_augroup('AgentStatusline', { clear = true }),
        pattern = 'AgentStatusChanged',
        callback = refresh,
    })
    refresh()
end

return M
