-- shared agent session information for the statusline, terminal tabs and desktop notifications;
-- roughly, a sketch of how the information flows:
--
--                    agent plugin (e.g. CodeCompanion)
--                                 |
--                                 v
--                 shared/agent_sessions.lua (this file)
--                        |                |
--                  current state       events
--                        |                |
--                 +------+----------------+------+
--                 |                              |
--                 v                              v
--      shared/agent_statusline.lua  shared/agent_notifications.lua
--                 |                              |
--                 |                       +------+------+
--                 v                       |             |
--            statusline                WezTerm         KDE
--
-- the state and events roughly follow ACP's logic
--
-- each agent plugin should register once, with:
--
-- local cc = require('shared.agent_sessions').register({
--     name = 'codecompanion',
--     is_visible = is_chat_visible,
--     is_focused = is_chat_focused,
--     open = open_chat,
-- })
--
-- each plugin reports one state for the whole chat, including subagents
--   - `waiting` if any agent needs an approval or an answer
--   - `working` if no one needs an answer and at least one agent is running
--   - `idle` otherwise
--
-- e.g. two consecutive approvals fire two `AgentApprovalRequested` events, even though
-- the statusline only needs one `AgentStatusChanged` to show that the chat is waiting
--
-- cc:update_chat(17, { agent = 'Claude Code', state = 'waiting' })
-- cc:approval_requested(17, { tool = 'edit', description = 'Edit ai.lua' })
-- cc:approval_requested(17, { tool = 'execute', description = 'Run tests' })
--
-- `AgentApprovalRequested`, `AgentQuestionAsked` and `AgentTurnFinished` carry the details in
-- `ev.data` along with the agent name and `chat_id`
-- pass that ID to `is_visible()` or `open()`

---@alias AgentChatState 'idle'|'working'|'waiting'

---@class AgentSessionPlugin
---@field name string
---@field is_visible fun(id: integer): boolean
---@field is_focused fun(id: integer): boolean
---@field open fun(id: integer)

-- e.g. the state in memory after the two approvals above
--
-- {
--     persistent_chats = {
--         ['codecompanion:12'] = { plugin = codecompanion, id = 12, agent = 'Codex', state = 'working' },
--         ['codecompanion:17'] = { plugin = codecompanion, id = 17, agent = 'Claude Code', state = 'waiting' },
--         ['agentic:3'] = { plugin = agentic, id = 3, agent = 'Codex', state = 'idle' },
--     },
--     one_shot_requests = {
--         ['codecompanion:42'] = true,
--     },
-- }
--
local M = {
    persistent_chats = {},
    one_shot_requests = {},
}

---@class AgentSessionHandle
---@field plugin AgentSessionPlugin
---@field prefix string
local Handle = {}
Handle.__index = Handle

-- helpers

-- emitted for the downstream consumers on each agent session update
local function emit(event, data)
    vim.api.nvim_exec_autocmds('User', { pattern = event, data = data })
end

-- register a state update and emit an event
local function chat_event(handle, id, event, details)
    local key = handle.prefix .. id
    local chat = M.persistent_chats[key]
    if chat then
        emit(event, vim.tbl_extend('force', details, { chat_id = key, agent = chat.agent }))
    end
end

local function set_request(handle, id, active)
    local key = handle.prefix .. id
    if M.one_shot_requests[key] ~= active then
        M.one_shot_requests[key] = active
        emit('AgentStatusChanged', { one_shot_request_id = key })
    end
end

-- shared interface

-- register a new agentic plugin to the agent session information state
---@param plugin AgentSessionPlugin
---@return AgentSessionHandle
function M.register(plugin)
    return setmetatable({ plugin = plugin, prefix = plugin.name .. ':' }, Handle)
end

-- whether the conversation is on screen in the current Neovim tab
---@param chat_id string
---@return boolean
function M.is_visible(chat_id)
    local chat = M.persistent_chats[chat_id]
    return chat ~= nil and chat.plugin.is_visible(chat.id)
end

-- open (focus) the conversation under question (upon clicking e.g. a notification button)
---@param chat_id string
function M.open(chat_id)
    local chat = M.persistent_chats[chat_id]
    -- the user may have closed the chat by the time they click a notification
    if chat then
        chat.plugin.open(chat.id)
    end
end

-- plugin interface

-- opening a conversation or switching focus
---@param id integer
---@param opts { agent?: string, state: AgentChatState }
function Handle:update_chat(id, opts)
    local key = self.prefix .. id
    local chat = M.persistent_chats[key]
    local agent = opts.agent or (chat and chat.agent)
    if chat and chat.agent == agent and chat.state == opts.state then
        return
    end

    M.persistent_chats[key] = { plugin = self.plugin, id = id, agent = agent, state = opts.state }
    emit('AgentStatusChanged', { persistent_chat_id = key, agent = agent, state = opts.state })
end

-- remove a chat from the tracked state
---@param id integer
function Handle:remove_chat(id)
    local key = self.prefix .. id
    if M.persistent_chats[key] then
        M.persistent_chats[key] = nil
        emit('AgentStatusChanged', { persistent_chat_id = key })
    end
end

-- track inline edits and commands by request ID since several can run in the same buffer
---@param id integer|string
function Handle:start_request(id)
    set_request(self, id, true)
end

---@param id integer|string
function Handle:finish_request(id)
    set_request(self, id, nil)
end

-- ACP's `session/request_permission`
---@param id integer
---@param opts { tool?: string, description?: string }
function Handle:approval_requested(id, opts)
    chat_event(self, id, 'AgentApprovalRequested', opts)
end

-- ACP's `elicitation/create`
---@param id integer
---@param opts { question: string }
function Handle:question_asked(id, opts)
    chat_event(self, id, 'AgentQuestionAsked', opts)
end

---@param id integer
---@param opts { status: 'success'|'error'|'cancelled', response?: string, error?: string }
function Handle:turn_finished(id, opts)
    chat_event(self, id, 'AgentTurnFinished', opts)
end

return M
