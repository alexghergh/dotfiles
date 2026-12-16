-- desktop notifications and terminal tab titles for the chats in `lua/shared/agent_sessions.lua`
--
-- call `setup()` once at startup to track focus and listen for agent events a chat is read when
-- it's visible in the current tab and Neovim has focus approvals and questions take priority over
-- finished turns, then the spinner
--
-- each plugin updates the chat state before reporting the event, e.g. a parent turn can finish
-- while a subagent is still running

local sessions = require('shared.agent_sessions')
local glyphs = require('shared.glyphs').codecompanion
local M = {}

local focused = true
---@type table<string, { state: 'waiting'|'idle' }>
local unread = {}

-- terminal tab title (OSC 2)

local base_title
local timer
local frame = 0

local function set_title(prefix)
    local title = prefix and (prefix .. ' ' .. base_title) or base_title
    if vim.o.titlestring ~= title then
        vim.o.titlestring = title
    end
end

local function spin()
    frame = frame % #glyphs.spinner + 1
    set_title(glyphs.spinner[frame])
end

local function is_working()
    for _, chat in pairs(sessions.persistent_chats) do
        if chat.state == 'working' then
            return true
        end
    end
    return next(sessions.one_shot_requests) ~= nil
end

local function attention_marker()
    for _, pending in pairs(unread) do
        if pending.state == 'waiting' then
            return glyphs.tool_attention_marker
        end
    end
    return next(unread) and glyphs.finished_attention_marker
end

local function refresh_title()
    local marker = attention_marker()
    if not marker and is_working() then
        if not timer then
            spin()
            timer = vim.fn.timer_start(120, spin, { ['repeat'] = -1 })
        end
        return
    end

    if timer then
        vim.fn.timer_stop(timer)
        timer = nil
    end
    set_title(marker)
end

-- desktop notifications

local pane_id = vim.fn.executable('wezterm') == 1 and vim.env.WEZTERM_PANE

-- WezTerm lists panes in tab order, with a separate tab count for each window
---@param result? vim.SystemCompleted
local function app_name(result)
    local name = 'Neovim AI'
    if not result or result.code ~= 0 then
        return name
    end

    local ok, panes = pcall(vim.json.decode, result.stdout)
    if not ok or type(panes) ~= 'table' then
        return name
    end

    local window, tab, number
    for _, pane in ipairs(panes) do
        if pane.window_id ~= window then
            number = 1
        elseif pane.tab_id ~= tab then
            number = number + 1
        end
        if tostring(pane.pane_id) == pane_id then
            return string.format('%s (tab %d)', name, number)
        end
        window, tab = pane.window_id, pane.tab_id
    end
    return name
end

-- activating a pane on KDE Wayland still leaves the WezTerm window in the background
local function focus_window(result)
    local pid = (vim.env.WEZTERM_UNIX_SOCKET or ''):match('gui%-sock%-(%d+)$')
    if
        result.code == 0
        and pid
        and vim.env.XDG_SESSION_TYPE == 'wayland'
        and (vim.env.XDG_CURRENT_DESKTOP or ''):upper():find('KDE')
        and vim.fn.executable('kdotool') == 1
    then
        vim.system({ 'kdotool', 'search', '--all', '--pid', pid, '.*', 'windowactivate' })
    end
end

---@param id string
---@param result vim.SystemCompleted
local function open_chat(id, result)
    if result.code ~= 0 or vim.trim(result.stdout or '') ~= 'open' or not sessions.persistent_chats[id] then
        return
    end

    sessions.open(id)
    if pane_id then
        vim.system({ 'wezterm', 'cli', 'activate-pane', '--pane-id', pane_id }, {}, vim.schedule_wrap(focus_window))
    end
end

local function message(event, data)
    local agent = data.agent or 'Agent'
    if event == 'AgentApprovalRequested' then
        local body = data.tool or data.description or ''
        if data.tool and data.description then
            body = data.tool .. ': ' .. data.description
        end
        return '⚠️ ' .. agent .. ' requested tool use', body
    elseif event == 'AgentQuestionAsked' then
        return '⚠️ ' .. agent .. ' has a question', data.question
    end

    local icon = data.status == 'success' and '✅ ' or '⚠️ '
    return string.format('%s%s (%s)', icon, agent, data.status), data.error or data.response or ''
end

local function send(ev, pending, result)
    local id = ev.data.chat_id
    -- the user may have read or closed the chat while WezTerm was listing panes
    if unread[id] ~= pending then
        return
    end

    local title, body = message(ev.match, ev.data)
    body = vim.trim(body)
    local preview = vim.fn.strcharpart(body, 0, 200)
    if preview ~= body then
        preview = preview .. '..'
    end

    local cmd = {
        'notify-send',
        '--app-name',
        app_name(result),
        '--transient',
        '--expire-time',
        '6000',
        '--action',
        'open=Go to conversation',
        '--',
        title,
        preview,
    }
    vim.system(
        cmd,
        { text = true },
        vim.schedule_wrap(function(action)
            open_chat(id, action)
        end)
    )
end

local function notify(ev, pending)
    if vim.fn.executable('notify-send') ~= 1 then
        return
    end
    if not pane_id then
        return send(ev, pending)
    end

    local cmd = { 'wezterm', 'cli', 'list', '--format', 'json' }
    vim.system(
        cmd,
        { text = true, timeout = 1000 },
        vim.schedule_wrap(function(result)
            send(ev, pending, result)
        end)
    )
end

-- notification policy

local function on_view_changed(ev)
    if ev.event == 'FocusLost' then
        focused = false
        return
    elseif ev.event == 'FocusGained' then
        focused = true
    end
    if not focused or not next(unread) then
        return
    end

    for id in pairs(unread) do
        if sessions.is_visible(id) then
            unread[id] = nil
        end
    end
    refresh_title()
end

local function on_status_changed(ev)
    local id = ev.data.persistent_chat_id
    if unread[id] and unread[id].state ~= ev.data.state then
        unread[id] = nil
    end
    refresh_title()
end

local function on_chat_event(ev)
    local id = ev.data.chat_id
    local chat = sessions.persistent_chats[id]
    if focused and sessions.is_visible(id) then
        return
    end
    if ev.match == 'AgentTurnFinished' and chat.state ~= 'idle' then
        return
    end

    -- consecutive approvals share an entry until the user reads them or the chat changes state
    unread[id] = unread[id] or { state = chat.state }
    refresh_title()
    notify(ev, unread[id])
end

-- event handling

function M.setup()
    base_title = base_title or vim.o.titlestring
    local group = vim.api.nvim_create_augroup('AgentNotifications', { clear = true })
    vim.api.nvim_create_autocmd({ 'FocusGained', 'FocusLost', 'BufWinEnter', 'WinEnter', 'TabEnter' }, {
        group = group,
        callback = on_view_changed,
    })
    vim.api.nvim_create_autocmd('User', {
        group = group,
        pattern = 'AgentStatusChanged',
        callback = on_status_changed,
    })
    vim.api.nvim_create_autocmd('User', {
        group = group,
        pattern = { 'AgentApprovalRequested', 'AgentQuestionAsked', 'AgentTurnFinished' },
        callback = on_chat_event,
    })
    refresh_title()
end

return M
