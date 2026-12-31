-- stylua: ignore
local modes_map = {
    n         = 'NORMAL',
    no        = 'O-PENDING',
    nov       = 'O-PENDING',
    noV       = 'O-PENDING',
    ['no\22'] = 'O-PENDING',
    niI       = 'NORMAL',
    niR       = 'NORMAL',
    niV       = 'NORMAL',
    nt        = 'NORMAL',
    ntT       = 'NORMAL',
    v         = 'VISUAL',
    vs        = 'VISUAL',
    V         = 'V-LINE',
    Vs        = 'V-LINE',
    ['\22']   = 'V-BLOCK',
    ['\22s']  = 'V-BLOCK',
    s         = 'SELECT',
    S         = 'S-LINE',
    ['\19']   = 'S-BLOCK',
    i         = 'INSERT',
    ic        = 'INSERT',
    ix        = 'INSERT',
    R         = 'REPLACE',
    Rc        = 'REPLACE',
    Rx        = 'REPLACE',
    Rv        = 'V-REPLACE',
    Rvc       = 'V-REPLACE',
    Rvx       = 'V-REPLACE',
    c         = 'COMMAND',
    cv        = 'EX',
    ce        = 'EX',
    r         = 'REPLACE',
    rm        = 'MORE',
    ['r?']    = 'CONFIRM',
    ['!']     = 'SHELL',
    t         = 'TERMINAL',
}

-- choose statusline separators based on 'style'
local separator_style = 'arrow'

-- statusline element separator style
local function sep(style)
    if style == 'arrow' then
        return { L_FULL = '', L_EMPTY = '', R_FULL = '', R_EMPTY = '' }
    elseif style == 'gaps' then
        return { L_FULL = '', L_EMPTY = '\\', R_FULL = '', R_EMPTY = '/' }
    else
        return { L_FULL = '', L_EMPTY = '|', R_FULL = '', R_EMPTY = '|' }
    end
end

-- inter-element padding
local function padding()
    return ' '
end

local function args_list()
    if vim.fn.argc() > 1 then
        return '(' .. vim.fn.argidx() + 1 .. '/' .. vim.fn.argc() .. ')'
    end
end

return {
    {
        'nvimdev/galaxyline.nvim',
        config = function(_, opts)
            require('shared.agent_statusline').setup()

            local gls = require('galaxyline').section
            local condition = require('galaxyline.condition')
            local separators = sep(separator_style)

            --
            -- left section
            --
            local left_statusline_section = {
                {
                    EmptySpace1 = {
                        provider = padding,
                        highlight = 'StatusLineColor1',
                    },
                },
                {
                    CurrentMode = {
                        provider = function()
                            return modes_map[vim.fn.mode()] or 'None'
                        end,
                        highlight = 'StatusLineColor1',
                    },
                },
                {
                    EmptySpace2 = {
                        provider = padding,
                        highlight = 'StatusLineColor1',
                        separator = separators.L_FULL,
                        separator_highlight = 'StatusLineSeparator12',
                    },
                },
                {
                    GitBranch = {
                        provider = 'GitBranch',
                        condition = condition.check_git_workspace,
                        icon = '  ',
                        highlight = 'StatusLineColor2',
                    },
                },
                {
                    EmptySpace3 = {
                        provider = padding,
                        highlight = 'StatusLineColor2',
                        separator = separators.L_FULL,
                        separator_highlight = 'StatusLineSeparator23',
                    },
                },
                {
                    DiffAdd = {
                        provider = 'DiffAdd',
                        condition = condition.check_git_workspace,
                        icon = ' +',
                        highlight = 'StatusLineDiffAdd',
                    },
                },
                {
                    DiffRemove = {
                        provider = 'DiffRemove',
                        condition = condition.check_git_workspace,
                        icon = ' -',
                        highlight = 'StatusLineDiffDelete',
                    },
                },
                {
                    DiffModified = {
                        provider = 'DiffModified',
                        condition = condition.check_git_workspace,
                        icon = ' ~',
                        highlight = 'StatusLineDiffChange',
                    },
                },
            }

            --
            -- middle section
            --
            local middle_statusline_section = {
                {
                    FilePath = {
                        provider = 'FilePath',
                        highlight = 'StatusLineColor3',
                    },
                },
                {
                    BufferNumber = {
                        provider = vim.api.nvim_get_current_buf,
                        highlight = 'StatusLineColor3',
                    },
                },
                {
                    ArgsList = {
                        provider = args_list,
                        icon = ' ',
                        highlight = 'StatusLineColor3',
                    },
                },
            }

            --
            -- right section
            --
            local right_statusline_section = {
                {
                    -- galaxyline escapes highlight switches in provider output, but inserts the
                    -- right section's separator verbatim before the padding
                    AgentStatus = {
                        provider = padding,
                        highlight = 'StatusLineColor3',
                        separator = [[%{%v:lua.require'shared.agent_statusline'.render()%}]],
                        separator_highlight = 'StatusLineColor3',
                    },
                },
                {
                    FileEncoding = {
                        provider = 'FileEncode',
                        highlight = 'StatusLineColor3',
                        separator = separators.R_EMPTY,
                        separator_highlight = 'StatusLineSeparator23',
                    },
                },
                {
                    EmptySpace5 = {
                        provider = padding,
                        highlight = 'StatusLineColor3',
                    },
                },
                {
                    FileType = {
                        provider = 'FileTypeName',
                        highlight = 'StatusLineColor3',
                        icon = ' ',
                        separator = separators.R_EMPTY,
                        separator_highlight = 'StatusLineSeparator23',
                    },
                },
                {
                    EmptySpace6 = {
                        provider = padding,
                        highlight = 'StatusLineColor3',
                    },
                },
                {
                    RowAndColumn = {
                        provider = 'LineColumn',
                        highlight = 'StatusLineColor2',
                        icon = ' ',
                        separator = separators.R_FULL,
                        separator_highlight = 'StatusLineSeparator23',
                    },
                },
                {
                    LinePercent = {
                        provider = 'LinePercent',
                        highlight = 'StatusLineColor2',
                        separator = separators.R_EMPTY,
                        separator_highlight = 'StatusLineColor2',
                    },
                },
            }

            gls.left = left_statusline_section
            gls.mid = middle_statusline_section
            gls.right = right_statusline_section
        end,
    },

    -- local per-window statusline
    -- this allows the user to keep a global statusline (i.e. laststatus=3) while still displaying e.g. file paths per window
    {
        'b0o/incline.nvim',
        dependencies = {
            'SmiteshP/nvim-navic',
        },
        event = 'VeryLazy',
        opts = {
            window = {
                padding = 0,
                margin = {
                    horizontal = 3,
                },
            },
            hide = {
                -- hide the status line when the cursor is on the same line with it
                cursorline = true,
            },
            -- this is the main function that renders statusline on each window; display path and breadcrumbs information
            render = function(props)
                local bufnr = props.buf
                local bo = vim.bo[bufnr]
                local path = vim.api.nvim_buf_get_name(bufnr)
                local label = '[No Name]' -- empty buffers

                local focused = props.focused -- neovim window focus
                local on_first_line = vim.api.nvim_win_get_cursor(props.win)[1] == 1

                local separator = sep(separator_style).R_FULL
                local hl_suffix = focused and '' or 'NC' -- current or non-current window hl
                local sep_suffix = hl_suffix .. (on_first_line and 'CL' or '') -- swap separator bg on the incline line

                -- incline highlight groups
                local status1_group = 'InclineStatus1' .. hl_suffix
                local status2_group = 'InclineStatus2' .. hl_suffix
                local separator01_group = 'InclineSeparator01' .. sep_suffix
                local separator10_group = 'InclineSeparator10' .. sep_suffix
                local separator02_group = 'InclineSeparator02' .. sep_suffix
                local separator20_group = 'InclineSeparator20' .. sep_suffix

                -- path is trimmed; compact version on active window; relative path on inactive windows
                if path ~= '' then
                    label = vim.fn.fnamemodify(path, focused and ':t' or ':.')
                    local max_chars = 70
                    local label_len = vim.fn.strchars(label)
                    if label_len > max_chars then
                        label = '..' .. vim.fn.strcharpart(label, label_len - (max_chars - 1), max_chars - 1)
                    end
                end

                -- add buffer state
                if bo.modified then
                    label = label .. ' [+]'
                end
                if bo.readonly or not bo.modifiable then
                    label = label .. ' [ro]'
                end

                -- reserve breadcrumbs for the active window and cap width by trimming older context
                if focused then
                    local navic = require('nvim-navic')
                    if navic.is_available(bufnr) then
                        local location = navic.get_location({
                            depth_limit = 4,
                            depth_limit_indicator = '..',
                        }, bufnr)

                        -- build location hl
                        if location ~= '' then
                            return {
                                { separator, group = separator01_group },
                                { ' ' .. location .. ' ', group = status1_group },
                                { separator, group = separator10_group },
                                { separator, group = separator02_group },
                                { ' ' .. label .. ' ', group = status2_group },
                                { separator, group = separator20_group },
                            }
                        end
                    end
                end

                -- regular no-breadcrumbs exit
                return {
                    { separator, group = separator02_group },
                    { ' ' .. label .. ' ', group = status2_group },
                    { separator, group = separator20_group },
                }
            end,
        },
        config = function(_, opts)
            require('incline').setup(opts)
        end,
    },
}
