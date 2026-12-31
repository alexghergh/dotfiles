local glyphs = require('shared.glyphs').codecompanion

-- organization of the file is as follows: logic is extracted into separate methods up at the top,
-- while the actual configuration that lazy requires is at the very bottom and uses the extracted
-- logic

--- Agent session interface integration -------------------------------------

-- integration with the shared helpers (lua/shared/agent_{notifications,statusline}.lua) for
-- statusline, wezterm tab title and desktop notifications; CodeCompanion pushes agent state into
-- those interfaces, and then they take care of updating visual state, pushing notifications to the
-- desktop etc.

-- agent session handle, for the interface between the agent's session and the downstream consumers
local session_handle = require('shared.agent_sessions').register({
    name = 'codecompanion',
    is_visible = function(bufnr)
        return vim.fn.bufwinid(bufnr) ~= -1
    end,
    is_focused = function(bufnr)
        local chat = require('codecompanion').buf_get_chat(0)
        return chat ~= nil and chat.bufnr == bufnr
    end,
    open = function(bufnr)
        require('codecompanion').restore(bufnr)
    end,
})

-- capture the response as it streams for the desktop notification; this only captures the output,
-- whenever present (not reasoning and not tool calls); a hook such as `RequestFinished` cannot be
-- used, for HTTP adapters, because it files before the response is saved to the chat history
local function capture_response(chat)
    chat._output_chunks = {}
    if chat._original_add_buf_message then
        return
    end

    chat._original_add_buf_message = chat.add_buf_message
    chat.add_buf_message = function(self, data, opts)
        if opts and opts.type == self.MESSAGE_TYPES.LLM_MESSAGE and type(data.content) == 'string' then
            table.insert(self._output_chunks, data.content)
        end
        return self._original_add_buf_message(self, data, opts)
    end
end

-- a queued prompt can fire RequestStarted before the previous prompt fires RequestFinished
local active_chat_requests = {}

local function on_session_event(ev)
    local data = ev.data
    local bufnr = data.bufnr
    if not bufnr then
        return
    end

    if ev.match == 'CodeCompanionChatClosed' then
        active_chat_requests[bufnr] = nil
        session_handle:remove_chat(bufnr)
        return
    elseif ev.match == 'CodeCompanionRequestStarted' and data.interaction ~= 'chat' then
        session_handle:start_request(bufnr)
        return
    elseif ev.match == 'CodeCompanionRequestFinished' and data.interaction ~= 'chat' then
        session_handle:finish_request(bufnr)
        return
    end

    local chat = require('codecompanion').buf_get_chat(bufnr)
    if not chat then
        return
    end

    local agent = chat.adapter.formatted_name
    if ev.match == 'CodeCompanionChatCreated' then
        session_handle:update_chat(bufnr, { agent = agent, state = 'idle' })
    elseif ev.match == 'CodeCompanionRequestStarted' then
        active_chat_requests[bufnr] = data.id
        capture_response(chat)
        session_handle:update_chat(bufnr, { agent = agent, state = 'working' })
    elseif ev.match == 'CodeCompanionRequestFinished' and active_chat_requests[bufnr] == data.id then
        active_chat_requests[bufnr] = nil
        session_handle:update_chat(bufnr, { agent = agent, state = 'idle' })
        session_handle:turn_finished(bufnr, {
            status = data.status,
            response = table.concat(chat._output_chunks or {}),
        })
    elseif ev.match == 'CodeCompanionToolApprovalRequested' then
        session_handle:update_chat(bufnr, { agent = agent, state = 'waiting' })
        session_handle:approval_requested(bufnr, { tool = data.name, description = data.args })
    elseif ev.match == 'CodeCompanionToolApprovalFinished' then
        -- `View` only opens the diff, and cancellation can finish the request before the approval
        local session = require('shared.agent_sessions').persistent_chats[session_handle.prefix .. bufnr]
        if data.choice ~= 'View' and session and session.state == 'waiting' then
            session_handle:update_chat(bufnr, { agent = agent, state = 'working' })
        end
    end
end

-- listen to events and update the agent session state accordingly, through the handle above
local function setup_agent_session_interface(group)
    vim.api.nvim_create_autocmd('User', {
        group = group,
        pattern = {
            'CodeCompanionChatCreated',
            'CodeCompanionChatClosed',
            'CodeCompanionRequestStarted',
            'CodeCompanionRequestFinished',
            'CodeCompanionToolApprovalRequested',
            'CodeCompanionToolApprovalFinished',
        },
        callback = on_session_event,
    })
end

--- Chat display ------------------------------------------------------------

local display = {
    chat = {
        auto_scroll = true,
        fold_context = true,
        icons = { tool_success = glyphs.chat_ready .. ' ' }, -- same-width cells; the built-in  success and failure icons don't have the same widths
        -- show_header_separator = true,
        -- separator = ' ',
        title = { position = false },
        -- this disables showing token counts inside the chat buffer area; the input prompt's winbar (see below) does this
        show_token_count = false,
        window = {
            -- controls whether chat buffers appear in regular neovim buffer navigation
            buflisted = true,
            --  pertab makes each buffer have its own input prompt, rather than carrying
            --  a single input prompt around
            pertab = true,
        },
        fold_reasoning = false,
        input = {
            -- split chat buffer and input prompt
            layout = 'split',
            height = 8,
        },
    },
    diff = {
        -- controls whether small diffs appear directly in the chat buffer, rather than
        -- inside the code diff viewer in a floating window
        threshold_for_chat = 0,

        -- controls the code diff viewer
        window = {
            width = function() -- dynamic detection based on window size
                return vim.o.columns - 30
            end,
            height = function()
                return vim.o.lines - 12
            end,
            relative = 'editor',
            opts = {
                wrap = false,
                number = false,
                relativenumber = false,
                signcolumn = 'no',
            },
        },
    },
}

--- Chat headers ------------------------------------------------------------

local header_ns = vim.api.nvim_create_namespace('CodeCompanion-headers')
local user_message_ns = vim.api.nvim_create_namespace('CodeCompanion-user-messages')

-- how each chat header (for both user and LLM) look like
local function chat_header_chunks(width, is_user, name, time)
    local prefix = is_user and 'CodeCompanionChatUser' or 'CodeCompanionChatAgent'
    local icon = is_user and glyphs.user_header or glyphs.agent_header
    local label = icon .. ' ' .. name .. '  '
    local chunks = { { label, prefix .. 'Header' } }

    local remaining = width - vim.api.nvim_strwidth(label)
    local stamp = time and (' ' .. time .. ' ') or ''
    if remaining <= #stamp then
        stamp = ''
    end

    -- spread the 16 colors from define_codecompanion_chat_header_ramps() (see lua/modules/colorschemes.lua) over the available cells
    local filled = 0
    for step = 1, 16 do
        local edge = math.floor((remaining - #stamp) * step / 16)
        if edge > filled then
            table.insert(chunks, { glyphs.subhead_separator:rep(edge - filled), prefix .. 'Separator' .. step })
            filled = edge
        end
    end

    if stamp ~= '' then
        table.insert(chunks, { stamp, 'CodeCompanionChatHeaderTime' })
    end
    return chunks
end

-- decide chat header width after a resize event; exclude the sign, fold and line number columns when sizing the separator
local function chat_header_width(ui)
    if not ui:is_visible() then
        return vim.o.columns
    end
    local win = vim.fn.getwininfo(ui.winnr)[1]
    return win.width - win.textoff
end

-- reuse the header's extmark when adding the timestamp or resizing the window
local function draw_chat_header(bufnr, row, width, header, id)
    return vim.api.nvim_buf_set_extmark(bufnr, header_ns, row, 0, {
        id = id,
        end_row = row + 1,
        invalidate = true,
        undo_restore = false,
        virt_text = chat_header_chunks(width, header.is_user, header.name, header.time),
        virt_text_pos = 'overlay',
        priority = 4200, -- render-markdown draws the heading icon at 4096
    })
end

-- CodeCompanion removes trailing blank lines before appending the reply, so anchor the background to the last nonempty line of the prompt
local function highlight_user_message(ui, first)
    local last, col = ui:last()
    while last > first and col == 0 do
        last = last - 1
        col = #vim.api.nvim_buf_get_lines(ui.chat_bufnr, last, last + 1, false)[1]
    end
    if last < first or col == 0 then
        return
    end

    vim.api.nvim_buf_set_extmark(ui.chat_bufnr, user_message_ns, first, 0, {
        end_row = last,
        end_col = col,
        end_right_gravity = false,
        line_hl_group = 'CodeCompanionChatUserMessage',
        invalidate = true,
        undo_restore = false,
    })
end

-- override CodeCompanion's chat headers to distinguish user and agent messages
local function setup_chat_headers(chat)
    local ui = chat.ui
    local width = chat_header_width(ui)
    -- keep the speaker and time with the extmark, even if the user switches adapters
    local headers = {}
    -- extmark ID of the user header awaiting submission
    local draft

    -- keep CodeCompanion's full label, including the adapter glyph, and replace only the markdown prefix
    local function header_name(row)
        local line = vim.api.nvim_buf_get_lines(chat.bufnr, row, row + 1, false)[1]
        return line and line:match('^## (.+)$')
    end

    -- CodeCompanion's builder calls this for just the new header when the speaker changes
    function ui:render_header(row)
        local name = header_name(row)
        local is_user = name == self.roles.user
        local header = { is_user = is_user, name = name }
        if not is_user then
            -- ACP replay uses the same builder outside a turn, so only timestamp live replies
            header.time = chat._turn_in_progress and os.date('%H:%M')
        end

        local id = draw_chat_header(chat.bufnr, row, width, header)
        headers[id] = header
        draft = is_user and id or nil
    end

    -- CodeCompanion calls this when it rewrites the entire chat buffer; the single-buffer layout
    -- writes the first prompt before the builder takes over
    function ui:render_headers()
        vim.api.nvim_buf_clear_namespace(chat.bufnr, header_ns, 0, -1)
        vim.api.nvim_buf_clear_namespace(chat.bufnr, user_message_ns, 0, -1)
        headers = {}
        draft = nil
        if not self.input and header_name(chat.header_line - 1) == self.roles.user then
            self:render_header(chat.header_line - 1)
        end
    end
    -- the chat buffer already exists by the time CodeCompanion fires ChatCreated, so call this once at the start
    ui:render_headers()

    -- the draft's row can move when the split prompt removes the first two blank lines
    chat:add_callback('on_submitted', function()
        if draft then
            local row = vim.api.nvim_buf_get_extmark_by_id(chat.bufnr, header_ns, draft, {})[1]
            if row then
                -- update the same header with the time the user sent the message
                headers[draft].time = os.date('%H:%M')
                draw_chat_header(chat.bufnr, row, width, headers[draft], draft)
                highlight_user_message(ui, row + 2) -- skip the header and the blank line below it
            end
            draft = nil
        end
    end)

    -- the extmarks track the header rows, so resizing doesn't require scanning the transcript
    local function resize()
        if not ui:is_visible() then
            return
        end
        local new_width = chat_header_width(ui)
        if width == new_width then
            return
        end
        width = new_width
        for _, mark in ipairs(vim.api.nvim_buf_get_extmarks(chat.bufnr, header_ns, 0, -1, {})) do
            local id, row = mark[1], mark[2]
            draw_chat_header(chat.bufnr, row, width, headers[id], id)
        end
    end

    vim.api.nvim_create_autocmd('WinResized', { group = chat.aug, callback = resize })

    -- reopening a hidden chat can give it a new window without resizing it
    vim.api.nvim_create_autocmd('User', { group = chat.aug, pattern = 'CodeCompanionChatOpened', callback = resize })
end

--- Prompt winbar -----------------------------------------------------------

-- group the digits in threes, 123456789 -> 123.456.789
local function group_digits(tokens)
    local grouped = tostring(tokens):reverse():gsub('(%d%d%d)', '%1.'):reverse():gsub('^%.', '')
    return grouped
end

local function usage_segments(chat)
    local usage = chat.usage or {}
    local used, size, cost = usage.used or chat.tokens, usage.size, usage.cost
    if not used then
        return {}
    end

    local segments = {}
    local text = group_digits(used) .. ' tokens'
    if size and size > 0 then
        text = ('%s / %s tokens'):format(group_digits(used), group_digits(size))
    end
    table.insert(segments, { text = text, hl = 'CodeCompanionChatStatusTokens' })

    if size and size > 0 then
        local percentage = ('%.0f%%'):format(100 * used / size)
        table.insert(segments, { text = percentage, hl = 'CodeCompanionChatStatusModel' })
    end

    if cost then
        local amount = cost.currency == 'USD' and ('$%.2f'):format(cost.amount) or ('%.2f %s'):format(cost.amount, cost.currency)
        table.insert(segments, { text = amount, hl = 'CodeCompanionChatStatusAdapter' })
    end

    return segments
end

local function model_segments(chat)
    local meta = _G.codecompanion_chat_metadata[chat.bufnr]
    local segments = { { text = meta.adapter.name, hl = 'CodeCompanionChatStatusAdapter' } }

    -- model
    if meta.adapter.model and meta.adapter.model ~= '' then
        table.insert(segments, { text = meta.adapter.model, hl = 'CodeCompanionChatStatusModel' })
    end

    local session_id = chat.acp_connection and chat.acp_connection.session_id
    if not session_id or session_id == '' or not meta.config_options then
        return segments
    end

    local function add_option(label, option)
        local value = option and (option.name or option.current)
        if type(value) == 'string' and value ~= '' then
            table.insert(segments, { text = label .. ': ' .. value, hl = 'CodeCompanionChatStatusOption' })
        end
    end

    -- mode / reasoning
    add_option('mode', meta.config_options.mode)
    add_option('reasoning', meta.config_options.thought_level)
    return segments
end

local function render_segments(segments)
    local parts = {}
    for i, segment in ipairs(segments) do
        local text = segment.text:gsub('%%', '%%%%')
        parts[i] = ('%%#%s#%s'):format(segment.hl, text)
    end
    return table.concat(parts, '%#CodeCompanionChatStatusGap# | ')
end

-- show usage and model information in the input prompt's winbar (for the split mode) or in the chat
-- buffer's winbar (for single-buffer mode)
local function update_prompt_winbar(ev)
    local bufnr = (ev.data and ev.data.bufnr) or ev.buf
    local chat = require('codecompanion').buf_get_chat(bufnr)
    if not chat then
        return
    end

    -- spinner / active / working indicator, borrowed from the statusline implementation; the `..ChatStatusAdapter` color is
    -- a foreground override that always keeps the status non-faded
    local chat_id = session_handle.prefix .. chat.bufnr
    local indicator = ("%%#CodeCompanionChatStatusAdapter#%%{v:lua.require'shared.agent_statusline'.render_chat('%s')}%%*"):format(chat_id)

    -- assemble the final winbar
    local winbar = '   '
        .. indicator
        .. '  '
        .. render_segments(usage_segments(chat))
        .. '%=%<'
        .. render_segments(model_segments(chat))
        .. ' '
    local target = chat.ui.input and chat.ui.input.bufnr or chat.bufnr
    for _, win in ipairs(vim.fn.win_findbuf(target)) do
        vim.wo[win][0].winbar = winbar
    end
end

--- UI setup -------------------------------------------------------------------

-- the UI display of the chat buffer window (winbar, headers, etc.)
local function setup_chat_ui(group)
    -- chat headers (## Me / ## CodeCompanion)
    vim.api.nvim_create_autocmd('User', {
        group = group,
        pattern = 'CodeCompanionChatCreated',
        callback = function(ev)
            setup_chat_headers(require('codecompanion').buf_get_chat(ev.data.bufnr))
        end,
    })

    -- prompt winbar: show useful info in the input prompt's winbar (adapter / model / mode /
    -- reasoning on the right, usage on the left):
    --   - chat creation / open / clear / stop populate or reset the information
    --   - adapter / model / acp mode changes update the metadata shown there
    vim.api.nvim_create_autocmd('User', {
        pattern = {
            'CodeCompanionChatCreated',
            'CodeCompanionChatOpened',
            'CodeCompanionChatDone',
            'CodeCompanionChatAdapter',
            'CodeCompanionChatModel',
            'CodeCompanionChatACPConfigChanged',
            'CodeCompanionACPChatRestored',
            'CodeCompanionACPConnected',
            'CodeCompanionACPSessionPost', -- after an async session creation is finished
        },
        group = group,
        callback = update_prompt_winbar,
    })
end

--- Adapters ----------------------------------------------------------------

-- reasoning extraction for e.g. llama.cpp, vllm, sglang, which have weird locations for reasoning content
local function parse_reasoning(_, data)
    local reasoning = data.extra.reasoning or data.extra.reasoning_content
    if reasoning then
        data.output.reasoning = { content = reasoning }
        if data.output.content == '' then
            data.output.content = nil
        end
    end
    return data
end

local adapters = {
    acp = {
        opts = {
            show_presets = false, -- only show user-defined adapters
        },
        codex = function()
            return require('codecompanion.adapters').extend('codex', {
                formatted_name = glyphs.codex .. ' Codex',
                defaults = {
                    system_prompt = false,
                    auth_method = 'chat-gpt', -- 'api-key'|'chat-gpt'
                },
                env = { INITIAL_AGENT_MODE = 'read-only' }, -- workaround for broken codex-acp that doesn't properly read config.toml
            })
        end,
        claude_code = function()
            return require('codecompanion.adapters').extend('claude_code', {
                formatted_name = glyphs.claude_code .. ' Claude Code',
                defaults = {
                    system_prompt = false,
                },
                env = {
                    -- this requires kwallet on kde
                    CLAUDE_CODE_OAUTH_TOKEN = 'cmd:kwallet-query -r claude_code_oauth -f codecompanion kdewallet',
                    -- read by the notification hook in claude's settings.json; no desktop popups inside neovim
                    CLAUDE_NO_DESKTOP_NOTIFY = '1',
                },
            })
        end,
    },
    http = {
        opts = {
            show_presets = false, -- only show user-defined adapters
            show_model_choices = true, -- show model choices
        },
        fep = function()
            return require('codecompanion.adapters').extend('openai_compatible', {
                name = 'upb.fep',
                formatted_name = 'UPB fep remote',
                env = {
                    url = 'http://localhost:34561',
                    chat_url = '/v1/chat/completions',
                },
                handlers = { parse_message_meta = parse_reasoning }, -- correctly format reasoning content if there's any
            })
        end,
        llama_cpp = function()
            return require('codecompanion.adapters').extend('openai_compatible', {
                name = 'llama_cpp',
                formatted_name = 'llama.cpp local',
                env = {
                    url = 'http://localhost:11435',
                    chat_url = '/v1/chat/completions',
                },
                handlers = { parse_message_meta = parse_reasoning }, -- correctly format reasoning content if there's any
            })
        end,
    },
}

--- ACP session management --------------------------------------------------

---@param chat CodeCompanion.Chat
local function is_empty_acp_chat(chat)
    return chat.cycle == 1 and not chat.current_request and not chat.prompt:has_draft()
end

-- when resuming an ACP session, reuse the ACP chat in this tab if it's empty, otherwise open a new
-- chat buffer with the same adapter or the configured default
local function get_target_chat_for_resumed_acp_session()
    local cc = require('codecompanion')
    local chat = cc.last_chat()
    local acp = chat and chat.adapter.type == 'acp'

    if acp and not chat.ui:is_visible_non_curtab() and is_empty_acp_chat(chat) then
        if not chat.ui:is_visible() then
            -- restore re-opens a chat buffer if it was hidden
            cc.restore(chat.bufnr)
        end
        return chat, false
    end

    local adapter = acp and chat.adapter or require('codecompanion.adapters').resolve()
    if not adapter or adapter.type ~= 'acp' then
        vim.notify('No ACP adapter available for session resume', vim.log.levels.WARN)
        return nil, false
    end

    local new_chat = cc.chat({ params = { adapter = adapter.name } })
    if not new_chat then
        vim.notify('Failed to create a new CodeCompanion chat with ACP resumed session', vim.log.levels.ERROR)
    end

    return new_chat, new_chat ~= nil
end

-- ensure the chosen chat has an authenticated and established ACP connection
local function ensure_acp_connection(chat, close_on_failure)
    -- the connection is vim.schedule'd in the setup phase, so we need to vim.wait for it
    local timeout = tonumber(chat and chat.adapter and chat.adapter.defaults and chat.adapter.defaults.timeout) or 20000
    local ok = vim.wait(timeout, function()
        local conn = chat.acp_connection
        return conn and conn:is_connected()
    end)

    -- close new chat if connection failed
    local conn = chat.acp_connection
    if not ok or not conn or not conn:is_connected() then
        if close_on_failure and is_empty_acp_chat(chat) then
            chat:close()
        end
        vim.notify('ACP connection not ready in chat', vim.log.levels.ERROR)
        return false
    end

    return true
end

-- invoke CodeCompanion's built-in /resume workflow; uses a new chat if the current chat is not empty
local function load_acp_session_by_resume(resume_opts)
    local config = require('codecompanion.config')
    local resume = require('codecompanion.interactions.chat.slash_commands.builtin.resume')

    -- obtain the target chat into which to load the session; either this chat or new chat
    local chat, is_new_chat = get_target_chat_for_resumed_acp_session()
    if not chat then
        return false
    end

    if not ensure_acp_connection(chat, is_new_chat) then
        return false
    end

    -- if resume built-in is not enabled, abort
    local enabled, err = resume.enabled(chat)
    if enabled == false then
        if is_new_chat and is_empty_acp_chat(chat) then
            chat:close()
        end
        vim.notify(err, vim.log.levels.WARN)
        return false
    end

    local cmd_config = config.interactions.chat.slash_commands['resume']
    if resume_opts then
        cmd_config = vim.tbl_deep_extend('force', cmd_config, { opts = resume_opts })
    end

    -- execute the built-in resume command
    resume
        ---@diagnostic disable-next-line: missing-fields
        .new({
            Chat = chat,
            config = cmd_config,
        })
        :execute()

    return true
end

-- load an ACP session by id using CodeCompanion's built-in session/load functionality
local function load_acp_session_by_id(session_id)
    -- obtain the session id; if not passed on the command line, open a vim.ui.input text box
    session_id = type(session_id) == 'string' and vim.trim(session_id) or ''
    if session_id == '' then
        vim.ui.input({ prompt = 'ACP session id to restore: ' }, function(input)
            input = type(input) == 'string' and vim.trim(input) or ''
            if input ~= '' then
                load_acp_session_by_id(input)
            end
        end)
        return
    end

    -- obtain the target chat into which to load the session; either this chat or new chat
    local chat, is_new_chat = get_target_chat_for_resumed_acp_session()
    if not chat or not ensure_acp_connection(chat, is_new_chat) then
        return
    end

    local ok = chat:load_acp_session({ session_id = session_id })
    if not ok and is_new_chat and is_empty_acp_chat(chat) then
        chat:close()
    end
end

-- show the ACP session id for the current chat
local function show_and_yank_chat_session_id()
    -- get the current chat
    local chat = require('codecompanion').last_chat()
    if not chat or not chat.acp_connection then
        return vim.notify('No active ACP CodeCompanion chat', vim.log.levels.WARN)
    end

    local conn = chat.acp_connection
    if not conn or not conn:is_connected() then
        return vim.notify('No ACP session yet connected', vim.log.levels.WARN)
    end

    local session_id = conn.session_id
    vim.notify(string.format('ACP session id: %s (copied to clipboard)', session_id), vim.log.levels.INFO)
    vim.fn.setreg('+', session_id)
end

-- delete the current chat's ACP session on the agent, then close the chat buffer
local function delete_current_acp_session()
    -- get the current chat
    local cc = require('codecompanion')
    local chat = cc.buf_get_chat(0) or cc.last_chat()
    if not chat or not chat.acp_connection then
        return vim.notify('No active ACP CodeCompanion chat', vim.log.levels.WARN)
    end

    local conn = chat.acp_connection
    if not conn:is_connected() then
        return vim.notify('No ACP session yet connected', vim.log.levels.WARN)
    end

    if not conn:can_delete_session() then
        return vim.notify('Current ACP agent does not support session/delete', vim.log.levels.WARN)
    end

    local session_id = conn.session_id
    local prompt = string.format('Delete ACP session %s and close the chat? Any unsent text will be lost.', session_id)
    if vim.fn.confirm(prompt, '&Yes\n&No', 2) ~= 1 then
        return
    end

    if not conn:session_delete(session_id) then
        return vim.notify('Failed to delete ACP session: ' .. session_id, vim.log.levels.ERROR)
    end

    vim.notify('ACP session deleted: ' .. session_id, vim.log.levels.INFO)
    chat:close({ switch_to_next = true })
end

--- Chat actions ------------------------------------------------------------

-- goto file action using gf in codecompanion chat buffers; this looks at whether there exists a
-- window on the left of the chat, and if yes reuses that, otherwise opens new split on the left
local function goto_file_action(path)
    local current_win = vim.api.nvim_get_current_win()
    vim.cmd.wincmd('h')
    if vim.api.nvim_get_current_win() == current_win then
        vim.cmd('leftabove vertical split')
    end
    vim.cmd.edit(vim.fn.fnameescape(path))
end

-- file path parser for codecompanion chat buffers; prefer markdown links under cursor,
-- but otherwise fall back to regular <cfile> parsing
local function parse_markdown_file_path()
    local line = vim.api.nvim_get_current_line()
    local col = vim.api.nvim_win_get_cursor(0)[2] + 1

    -- match file paths on the line
    for s, target, e in line:gmatch('()%[[^%]]-%]%(([^)]+)%)()') do
        -- check if cursor on the pattern; cursor can also be on the [text] part
        if col >= s and col < e then
            -- parse markdown link targets like path, path#L32, and path#L32-L48
            local parts = vim.fn.matchlist(target, [[^\(.\{-}\)\%(\#L\(\d\+\)\%(-L\d\+\)\?\)\?$]])
            if parts[2] ~= '' then
                -- handle ~ paths
                return vim.fs.normalize(vim.fn.fnamemodify(vim.fn.expand(parts[2]), ':p')), tonumber(parts[3]) or nil
            end
            return nil
        end
    end

    -- this parses any file under cursor that's not a markdown link
    local cfile = vim.fn.expand('<cfile>')
    if type(cfile) == 'string' and cfile ~= '' then
        return vim.fs.normalize(vim.fn.fnamemodify(vim.fn.expand(cfile), ':p')), nil
    end
end

-- overwrite gf to accept markdown github-style file + line number paths
-- e.g. [file.lua](path/to/file.lua#L32)
local function goto_file_under_cursor()
    local path, lnum = parse_markdown_file_path()
    if not path then
        return
    end

    -- use the above overwritten goto_file_action callback
    require('codecompanion.config').interactions.chat.opts.goto_file_action(path)

    -- move to correct line in file, if any
    vim.api.nvim_win_set_cursor(0, { math.min(lnum or 1, vim.api.nvim_buf_line_count(0)), 0 })
end

-- adapter picker for ga in codecompanion chat buffers; switches the adapter only, without chaining into the model picker
local function change_adapter_override(chat)
    local adapter_ui = require('codecompanion.adapters.ui')
    local change_adapter = require('codecompanion.interactions.chat.keymaps.change_adapter')
    local config = require('codecompanion.config')
    local utils = require('codecompanion.utils')

    if config.display.chat.show_settings then
        return utils.notify("Adapter can't be changed when `display.chat.show_settings = true`", vim.log.levels.WARN)
    end

    local current_adapter = chat.adapter.name

    adapter_ui.select_adapter({
        current = current_adapter,
        on_choice = function(selected_adapter)
            if not selected_adapter then
                return
            end

            local function on_adapter_ready()
                if not chat.opts.ignore_system_prompt then
                    change_adapter.update_system_prompt(chat)
                end
            end

            if current_adapter ~= selected_adapter then
                chat:change_adapter({ adapter = selected_adapter, callback = on_adapter_ready })
            else
                return on_adapter_ready()
            end
        end,
    })
end

local function make_only_window(chat)
    local ui = chat.ui
    -- if not split mode, then regular <ctrl-w>+o behavior
    if not ui.input then
        return vim.cmd.only()
    end

    -- otherwise, close every other window except the input prompt and the transcript
    for _, win in ipairs(vim.api.nvim_tabpage_list_wins(0)) do
        if win ~= ui.winnr and win ~= ui.input.winnr and vim.api.nvim_win_is_valid(win) then
            if vim.api.nvim_win_get_config(win).relative == '' then
                vim.api.nvim_win_close(win, false)
            end
        end
    end
end

-- show a picker for model / mode / reasoning (last 2 only work for ACP paths)
local function change_chat_settings()
    local chat = require('codecompanion').last_chat()
    if not chat then
        return
    end

    local metadata = _G.codecompanion_chat_metadata[chat.bufnr] or {}
    local options = metadata.config_options or {}
    local model = metadata.adapter and metadata.adapter.model
    if type(model) == 'function' then
        model = model()
    end

    local function current(option)
        return option and (option.name or option.current)
    end

    vim.ui.select({
        { id = 'model', label = 'model', value = model },
        { id = 'mode', label = 'mode', value = current(options.mode) },
        { id = 'thought_level', label = 'reasoning', value = current(options.thought_level) },
    }, {
        prompt = 'CodeCompanion settings',
        format_item = function(item)
            return string.format('%-15s%s', item.label, item.value and ('  ' .. item.value) or '')
        end,
    }, function(item)
        if not item then
            return
        end

        local connection = chat.acp_connection

        -- model works for both ACP and http
        if item.id == 'model' then
            return require('codecompanion.adapters.ui').select_model({
                adapter = chat.adapter,
                acp_models = connection and connection:get_models(),
                on_choice = function(model_id)
                    if model_id then
                        chat:change_model({ model = model_id })
                    end
                end,
            })
        end

        -- mode and reasoning only work for ACP
        if chat.adapter.type ~= 'acp' or not connection then
            return vim.notify('Mode and reasoning are only available for ACP chats', vim.log.levels.WARN)
        end

        for _, option in ipairs(connection:get_config_options()) do
            if option.category == item.id then
                return require('codecompanion.interactions.chat.slash_commands.builtin.acp_session_options')
                    ---@diagnostic disable-next-line: missing-fields
                    .new({ Chat = chat })
                    :show_values(option)
            end
        end
        vim.notify('ACP option not available: ' .. item.label, vim.log.levels.WARN)
    end)
end

--- User commands -----------------------------------------------------------

local function setup_commands()
    -- expand cc to CodeCompanion in the command line, but only when typing precisely :cc
    vim.cmd.cnoreabbrev([[<expr> cc getcmdtype() == ':' && getcmdline() ==# 'cc' ? 'CodeCompanion' : 'cc']])

    -- load an ACP session
    vim.api.nvim_create_user_command('CodeCompanionSessionLoad', function(session)
        load_acp_session_by_id(session.args)
    end, { nargs = '?' })

    -- show and copy to clipboard an ACP session id for the current chat
    vim.api.nvim_create_user_command('CodeCompanionShowSessionId', function()
        show_and_yank_chat_session_id()
    end, { nargs = 0 })

    -- delete the current chat's ACP session on the agent
    vim.api.nvim_create_user_command('CodeCompanionSessionDelete', function()
        delete_current_acp_session()
    end, { nargs = 0 })
end

--- Keymaps -----------------------------------------------------------------

-- keymaps are split in two locations: the chat_keymaps table is what codecompanion internally binds
-- only to chat buffers, while the global keymaps can be used from any regular buffer; if a new
-- keymap makes sense globally, add to the second method; if it only makes sense in a codecompanion
-- chat buffer, add it to the first

local chat_keymaps = {
    copilot_stats = false, -- interferes with gS jump
    clear_approvals = false, -- interferes with gt tab movement
    yolo_mode = false, -- interferes with gt tab movement
    fold_code = false, -- interferes with gf goto file
    clear = false, -- interferes with gx open url
    scroll_chat_up = false, -- interferes with <M-k> movement
    scroll_chat_down = false, -- interferes with <M-j> movement

    split_left = {
        modes = { n = '<C-w>L' },
        description = 'Open a new window to the left of the chat and its input prompt',
        callback = function()
            vim.cmd('topleft vnew')
        end,
    },

    -- in split mode, a <C-w>o would incorrectly close either the input prompt or the transcript area
    focus_chat = {
        modes = { n = { '<C-w>o', '<C-w><C-o>' } },
        description = 'Keep only the chat and its input prompt',
        callback = make_only_window,
    },

    -- override the built-in adapter switch; the built-in always chains into the ACP model picker,
    -- which replaces the adapter's default model; keep ga for adapter selection only, and expose
    -- model / mode / reasoning on a separate keymap (<leader>cm; see below); this override copies
    -- almost word for word the internal functionality
    change_adapter = {
        modes = { n = 'ga' },
        description = '[Adapter] Change adapter',
        callback = change_adapter_override,
    },

    goto_file_under_cursor = {
        modes = { n = 'gf' }, -- neovim gf, overrides codecompanion's gR
        description = 'Open file under cursor, with markdown line awareness',
        callback = goto_file_under_cursor,
    },
}

local function setup_global_keymaps()
    --- ACP session management keymaps ------------------------------

    -- invoke CodeCompanion's built-in ACP session/list resume picker
    vim.keymap.set(
        'n',
        '<Leader>cl',
        load_acp_session_by_resume,
        { desc = 'List and resume Code companion ACP sessions for current adapter' }
    )

    -- same as above, but across all sessions (all directories)
    vim.keymap.set('n', '<Leader>cL', function()
        load_acp_session_by_resume({ cwd = false })
    end, { desc = 'List and resume Code companion ACP sessions from all directories' })

    vim.keymap.set('n', '<Leader>cs', '<Cmd>CodeCompanionSessionLoad<CR>', { desc = 'Restore Code companion ACP session by session id' })

    vim.keymap.set(
        'n',
        '<Leader>ci',
        '<Cmd>CodeCompanionShowSessionId<CR>',
        { desc = 'Show current ACP session id for Code companion chat' }
    )

    vim.keymap.set('n', '<Leader>cD', '<Cmd>CodeCompanionSessionDelete<CR>', { desc = 'Delete current Code companion ACP session' })

    --- Chat keymaps ------------------------------------------------

    -- add code from current visual selection to chat buffer
    vim.keymap.set('v', 'ga', '<Cmd>CodeCompanionChat Add<CR>', { desc = 'Add code from selection to Code companion chat window' })

    -- chat toggle
    local cc = require('codecompanion')
    vim.keymap.set({ 'n', 'v' }, '<Leader>cc', function()
        cc.toggle_chat({ window_opts = { default = true } })
    end, { desc = 'Toggle Code companion chat (half-size)' })

    vim.keymap.set({ 'n', 'v' }, '<Leader>cC', function()
        local chat = cc.last_chat()
        if vim.fn.winnr('$') > 1 and (not chat or not chat.ui:is_visible()) then
            vim.cmd.only()
        end
        cc.toggle_chat({ window_opts = { layout = 'buffer' } })
    end, { desc = 'Toggle Code companion chat (full screen)' })

    -- code actions (Companion Do)
    vim.keymap.set({ 'n', 'v' }, '<Leader>cd', '<Cmd>CodeCompanionActions<CR>', { desc = 'Open Code companion actions' })

    vim.keymap.set('n', '<Leader>cm', change_chat_settings, { desc = 'Open Code companion settings picker' })
end

--- CodeCompanion lazy.nvim setup -------------------------------------------

return {
    -- LLM code-assistant
    --
    -- also see lua/modules/statusline.lua for statusline component
    {
        'olimorris/codecompanion.nvim',
        -- fork with local patches; lazy never touches this; manually pull and rebase
        dir = '~/packages/codecompanion.nvim',
        dependencies = {
            'nvim-lua/plenary.nvim',
            'nvim-treesitter/nvim-treesitter',
        },
        opts = {
            adapters = adapters,
            interactions = {
                chat = {
                    adapter = 'claude_code', -- default adapter
                    opts = {
                        -- remove default system prompt for http and acp agents; prefer AGENTS.md instructions
                        system_prompt = '',

                        -- go to file action (mapped to gf); this is just the file path opener method
                        goto_file_action = goto_file_action,
                    },
                    tools = {
                        opts = {
                            -- never auto-allow commands from the codecompanion side; also see `run_command` below
                            approval_mode = 'ask',

                            -- remove extra instructions appended to the system prompt regarding tools; doesn't
                            -- interfere with the tools' descriptions sent alongside their JSON schemas
                            system_prompt = {
                                enabled = false,
                            },
                        },
                        -- never auto-allow commands to run
                        run_command = {
                            opts = {
                                permissions = { always_allow = {} },
                            },
                        },
                    },
                    keymaps = chat_keymaps,
                },
                inline = {
                    adapter = 'llama_cpp',
                },
                cmd = {
                    adapter = 'llama_cpp',
                },
                code_review = { enabled = false }, -- don't commit random "CodeCompanion review" commits
            },
            rules = {
                opts = {
                    chat = {
                        -- do not autoload stuff like CLAUDE.md or AGENTS.md, since acp agents read
                        -- those by themselves anyway
                        autoload = false,
                    },
                    inline = {
                        -- http adapters only; see above
                        autoload = false,
                    },
                },
            },
            display = display,
        },
        config = function(_, opts)
            require('codecompanion').setup(opts)

            local group = vim.api.nvim_create_augroup('CodeCompanion', {})
            setup_agent_session_interface(group)
            setup_chat_ui(group)
            setup_commands()
            setup_global_keymaps()
        end,
    },
}
