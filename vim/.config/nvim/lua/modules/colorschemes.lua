--
-- colorscheme related setup + custom stuff (adjustments to existing
-- colorschemes) goes in here; that includes setting up colors / highlights

-- most of the custom stuff here is set up to be consistent with wezterm /
-- fish, or because the colorscheme doesn't support all the highlighting
-- groups of some of the plugins

-- see :h highlight
-- see :h colorscheme

-- this env var gets set up by wezterm
local theme_style = vim.env.DOTFILES_THEME_STYLE == 'light' and 'light' or 'dark'

-- mix two '#rrggbb' colors, weight being the share of the first
local function blend(color, base, weight)
    local mixed = 0
    for shift = 0, 16, 8 do
        local channel = bit.band(bit.rshift(tonumber(color:sub(2), 16), shift), 0xff) * weight
            + bit.band(bit.rshift(tonumber(base:sub(2), 16), shift), 0xff) * (1 - weight)
        mixed = bit.bor(mixed, bit.lshift(math.floor(channel + 0.5), shift))
    end
    return string.format('#%06x', mixed)
end

-- codecompanion chat headers: fade the line from the role's color to a muted shade of the timestamp
local function define_codecompanion_chat_header_ramps(spec)
    local time = spec.CodeCompanionChatHeaderTime
    local fade = blend(time.fg, time.bg, 0.2)
    for _, role in ipairs({ 'User', 'Agent' }) do
        local prefix = 'CodeCompanionChat' .. role
        local header = spec[prefix .. 'Header']
        local start = blend(header.fg, header.bg, 0.75)
        for step = 1, 16 do
            local fg = blend(fade, start, (step - 1) / 15)
            vim.api.nvim_set_hl(0, prefix .. 'Separator' .. step, { fg = fg, bg = header.bg })
        end
    end
end

local function colorscheme_defaults()
    return {
        -- neovim window separators
        ['WinSeparator'] = { fg = '#000000', bg = 'None' },
        ['VertSplit'] = { link = 'WinSeparator' },

        -- keep treesitter's color for python docstrings
        ['@lsp.typemod.string.documentation.python'] = { link = '@string.documentation' },

        -- LuaSnip
        ['LuasnipInsertNodeActiveDot'] = { fg = '#86e1fc' },
        ['LuasnipChoiceNodeActiveDot'] = { fg = '#ff966c' },

        -- CodeCompanion
        ['CodeCompanionChatSeparator'] = { bg = '#b26a00' },

        -- lightbulb code actions
        ['LightBulbVirtualText'] = { fg = '#ffc777' },
    }
end

local function melange()
    local statusline_bg = '#282c34'
    local editor_bg = '#292522'
    local status1_fg = '#3d4451'
    local status1_bg = '#8ab977'
    local status2_bg = '#3e4452'
    local cursorline_bg = vim.api.nvim_get_hl(0, { name = 'CursorLine', link = false }).bg or editor_bg

    return {
        -- floating windows
        ['NormalFloat'] = { fg = 'None', bg = 'None' },
        ['FloatBorder'] = { fg = '#c5cdd9', bg = 'None' },

        -- diagnostics
        ['DiagnosticLineNrError'] = { fg = '#ff0000', bg = '#51202a' },
        ['DiagnosticLineNrWarn'] = { fg = '#ffa500', bg = '#51412a' },
        ['DiagnosticLineNrInfo'] = { fg = '#00ffff', bg = '#1e535d' },
        ['DiagnosticLineNrHint'] = { fg = '#0000ff', bg = '#1e205d' },

        -- statusline
        ['StatusLine'] = { bg = statusline_bg },

        ['StatusLineColor1'] = { fg = status1_fg, bg = status1_bg, bold = true },
        ['StatusLineColor2'] = { fg = '#a9a9af', bg = status2_bg },
        ['StatusLineColor3'] = { fg = '#c2c2c2', bg = statusline_bg },

        ['StatusLineSeparator12'] = { fg = status1_bg, bg = status1_fg },
        ['StatusLineSeparator23'] = { fg = status2_bg, bg = statusline_bg },

        -- statusline diff stats (added, removed, modified)
        ['StatusLineDiffAdd'] = { fg = '#78997a', bg = statusline_bg },
        ['StatusLineDiffDelete'] = { fg = '#bd8183', bg = statusline_bg },
        ['StatusLineDiffChange'] = { fg = '#b380b0', bg = statusline_bg },

        -- incline statuslines
        ['InclineStatus1'] = { fg = '#8c8d90', bg = statusline_bg },
        ['InclineStatus1NC'] = { link = 'InclineStatus1' },
        ['InclineStatus2'] = { link = 'StatusLineColor2' },
        ['InclineStatus2NC'] = { fg = status1_fg, bg = status1_bg },

        ['InclineSeparator01'] = { fg = statusline_bg, bg = editor_bg },
        ['InclineSeparator01NC'] = { link = 'InclineSeparator01' },
        ['InclineSeparator10'] = { fg = editor_bg, bg = statusline_bg },
        ['InclineSeparator10NC'] = { link = 'InclineSeparator10' },
        ['InclineSeparator02'] = { fg = status2_bg, bg = editor_bg },
        ['InclineSeparator02NC'] = { fg = status1_bg, bg = editor_bg },
        ['InclineSeparator20'] = { fg = editor_bg, bg = status2_bg },
        ['InclineSeparator20NC'] = { fg = editor_bg, bg = status1_bg },

        -- incline separators when the cursor is on the incline line; tinted to
        -- match CursorLine so the separator outer edge blends with the line bg
        ['InclineSeparator01CL'] = { fg = statusline_bg, bg = cursorline_bg },
        ['InclineSeparator10CL'] = { fg = cursorline_bg, bg = statusline_bg },
        ['InclineSeparator02CL'] = { fg = status2_bg, bg = cursorline_bg },
        ['InclineSeparator20CL'] = { fg = cursorline_bg, bg = status2_bg },
        ['InclineSeparator01NCCL'] = { link = 'InclineSeparator01CL' },
        ['InclineSeparator10NCCL'] = { link = 'InclineSeparator10CL' },
        ['InclineSeparator02NCCL'] = { fg = status1_bg, bg = cursorline_bg },
        ['InclineSeparator20NCCL'] = { fg = cursorline_bg, bg = status1_bg },

        -- autocompletion menu items (nvim-cmp)
        -- gray
        ['CmpItemAbbrDeprecated'] = { fg = '#808080', bg = 'None', strikethrough = true },
        -- blue
        ['CmpItemAbbrMatch'] = { fg = '#569CD6', bg = 'None' },
        ['CmpItemAbbrMatchFuzzy'] = { link = 'CmpItemAbbrMatch' },
        -- light blue
        ['CmpItemKindVariable'] = { fg = '#9CDCFE', bg = 'None' },
        ['CmpItemKindInterface'] = { link = 'CmpItemKindVariable' },
        ['CmpItemKindText'] = { link = 'CmpItemKindVariable' },
        -- pink
        ['CmpItemKindFunction'] = { fg = '#C586C0', bg = 'None' },
        ['CmpItemKindMethod'] = { link = 'CmpItemKindFunction' },
        -- front
        ['CmpItemKindKeyword'] = { fg = '#D4D4D4', bg = 'None' },
        ['CmpItemKindProperty'] = { link = 'CmpItemKindKeyword' },
        ['CmpItemKindUnit'] = { link = 'CmpItemKindKeyword' },

        -- lsp (highlight symbol under cursor)
        ['HighlightSymbol'] = { bg = '#4a4745' },
        ['LspReferenceRead'] = { link = 'HighlightSymbol' },
        ['LspReferenceText'] = { link = 'HighlightSymbol' },
        ['LspReferenceWrite'] = { link = 'HighlightSymbol' },

        -- indentation guides
        ['IblIndent'] = { fg = '#403c3b' },
        ['IblScope'] = { fg = '#d2691e' },

        -- codecompanion model / mode / reasoning / statusline elements
        ['CodeCompanionChatStatusAdapter'] = { fg = '#ece1d7', bg = 'None', bold = true },
        ['CodeCompanionChatStatusModel'] = { fg = '#a3a9ce', bg = 'None' },
        ['CodeCompanionChatStatusOption'] = { fg = '#c1a78e', bg = 'None' },
        ['CodeCompanionChatStatusTokens'] = { fg = blend('#ebc06d', statusline_bg, 0.8), bg = 'None', italic = true },
        ['CodeCompanionChatStatusGap'] = { fg = '#867462', bg = 'None' },
        ['CodeCompanionChatFocusedStatusLine'] = { fg = '#ece1d7', bg = '#3a3f4a', bold = true },
        ['CodeCompanionChatHeader'] = { fg = '#ebc06d', bg = '#3a332e' },
        ['CodeCompanionChatUserHeader'] = { fg = '#ebc06d', bg = editor_bg, bold = true },
        ['CodeCompanionChatUserMessage'] = { bg = '#3a332e' },
        ['CodeCompanionChatAgentHeader'] = { fg = '#a3a9ce', bg = editor_bg, bold = true },
        ['CodeCompanionChatHeaderTime'] = { fg = '#c1a78e', bg = editor_bg },
        ['CodeCompanionChatTokens'] = { fg = '#c1a78e', italic = true, bold = true },
        ['CodeCompanionChatReasoningHeader'] = { fg = '#c1a78e', bg = editor_bg, italic = true },
        ['CodeCompanionChatResponseHeader'] = { fg = '#c1a78e', bg = editor_bg, italic = true },
        ['CodeCompanionChatSubHeaderSeparator'] = { fg = '#867462', bg = editor_bg },
        ['CodeCompanionChatQueuedMessage'] = { fg = '#ece1d7', bg = status2_bg },
        ['CodeCompanionChatQueuedPending'] = { fg = '#c1a78e', bg = '#3a332e', italic = true },
    }
end

local function tokyonight()
    local colors = require('lualine.themes._tokyonight').get()
    local normal = colors.normal.a
    local statusline_bg = '#1a1c2a'
    local editor_bg = theme_style == 'light' and '#e1e2e7' or '#222436'
    local status2_fg = '#c8d3f5'
    local status2_bg = '#3e4452'
    local cursorline_bg = vim.api.nvim_get_hl(0, { name = 'CursorLine', link = false }).bg or editor_bg

    return {
        -- statusline
        ['StatusLine'] = { bg = statusline_bg },

        ['StatusLineColor1'] = { fg = normal.fg, bg = normal.bg, bold = true },
        ['StatusLineColor2'] = { fg = status2_fg, bg = status2_bg },
        ['StatusLineColor3'] = { fg = status2_fg, bg = statusline_bg },

        ['StatusLineSeparator12'] = { fg = normal.bg, bg = '#3d4451' },
        ['StatusLineSeparator23'] = { fg = status2_bg, bg = statusline_bg },

        -- statusline diff stats (added, removed, modified)
        ['StatusLineDiffAdd'] = { fg = normal.bg, bg = statusline_bg },
        ['StatusLineDiffDelete'] = { fg = '#7f2530', bg = statusline_bg },
        ['StatusLineDiffChange'] = { fg = '#6f4d99', bg = statusline_bg },

        -- incline statuslines
        ['InclineStatus1'] = { fg = '#8b92ad', bg = statusline_bg },
        ['InclineStatus1NC'] = { link = 'InclineStatus1' },
        ['InclineStatus2'] = { link = 'StatusLineColor2' },
        ['InclineStatus2NC'] = { fg = normal.fg, bg = normal.bg },

        ['InclineSeparator01'] = { fg = statusline_bg, bg = editor_bg },
        ['InclineSeparator01NC'] = { link = 'InclineSeparator01' },
        ['InclineSeparator10'] = { fg = editor_bg, bg = statusline_bg },
        ['InclineSeparator10NC'] = { link = 'InclineSeparator10' },
        ['InclineSeparator02'] = { fg = status2_bg, bg = editor_bg },
        ['InclineSeparator02NC'] = { fg = normal.bg, bg = editor_bg },
        ['InclineSeparator20'] = { fg = editor_bg, bg = status2_bg },
        ['InclineSeparator20NC'] = { fg = editor_bg, bg = normal.bg },

        -- incline separators when the cursor is on the incline line; tinted to
        -- match CursorLine so the separator outer edge blends with the line bg
        ['InclineSeparator01CL'] = { fg = statusline_bg, bg = cursorline_bg },
        ['InclineSeparator10CL'] = { fg = cursorline_bg, bg = statusline_bg },
        ['InclineSeparator02CL'] = { fg = status2_bg, bg = cursorline_bg },
        ['InclineSeparator20CL'] = { fg = cursorline_bg, bg = status2_bg },
        ['InclineSeparator01NCCL'] = { link = 'InclineSeparator01CL' },
        ['InclineSeparator10NCCL'] = { link = 'InclineSeparator10CL' },
        ['InclineSeparator02NCCL'] = { fg = normal.bg, bg = cursorline_bg },
        ['InclineSeparator20NCCL'] = { fg = cursorline_bg, bg = normal.bg },

        -- codecompanion model / mode / reasoning / statusline elements
        ['CodeCompanionChatStatusAdapter'] = { fg = status2_fg, bg = 'None', bold = true },
        ['CodeCompanionChatStatusModel'] = { fg = '#82aaff', bg = 'None' },
        ['CodeCompanionChatStatusOption'] = { fg = '#828bb8', bg = 'None' },
        ['CodeCompanionChatStatusTokens'] = { fg = blend('#ffc777', statusline_bg, 0.8), bg = 'None', italic = true },
        ['CodeCompanionChatStatusGap'] = { fg = '#3b4261', bg = 'None' },
        ['CodeCompanionChatFocusedStatusLine'] = { fg = '#ece1d7', bg = '#2a2d40', bold = true },
        ['CodeCompanionChatHeader'] = { fg = '#ffc777', bg = '#38343d' },
        ['CodeCompanionChatUserHeader'] = { fg = '#ffc777', bg = editor_bg, bold = true },
        ['CodeCompanionChatUserMessage'] = { bg = theme_style == 'light' and '#ebe3dd' or '#302c37' },
        ['CodeCompanionChatAgentHeader'] = { fg = '#82aaff', bg = editor_bg, bold = true },
        ['CodeCompanionChatHeaderTime'] = { fg = '#939dbb', bg = editor_bg },
        ['CodeCompanionChatTokens'] = { fg = '#c1a78e', italic = true, bold = true },
        ['CodeCompanionChatToolSummary'] = { fg = '#636da6', bg = editor_bg, italic = true },
        ['CodeCompanionChatReasoningHeader'] = { fg = '#a39bc5', bg = editor_bg, italic = true },
        ['CodeCompanionChatResponseHeader'] = { fg = '#93b3ee', bg = editor_bg, italic = true },
        ['CodeCompanionChatSubHeaderSeparator'] = { fg = '#3b4261', bg = editor_bg },
        ['CodeCompanionChatQueuedMessage'] = { fg = status2_fg, bg = status2_bg },
        ['CodeCompanionChatQueuedPending'] = { fg = '#828bb8', bg = '#2a2d40', italic = true },
    }
end

-- map colorscheme functions to strings; every function should be named the same
-- as the colorscheme it represents
local _colorscheme_functions_table = {
    ['melange'] = melange,
    ['tokyonight'] = tokyonight,
    ['tokyonight-moon'] = tokyonight,
    ['tokyonight-storm'] = tokyonight,
    ['tokyonight-night'] = tokyonight,
    ['tokyonight-day'] = tokyonight,
}

-- run on :colorscheme (re)load
vim.api.nvim_create_autocmd('ColorScheme', {
    callback = function()
        local match = vim.g.colors_name -- args.match doesn't exactly work

        -- get defaults shared among colorschemes
        local spec = colorscheme_defaults()

        -- apply colorscheme specific stuff
        local cs_func = _colorscheme_functions_table[match]
        if cs_func ~= nil then
            spec = vim.tbl_deep_extend('force', spec, cs_func())
            for hi, opts in pairs(spec) do
                vim.api.nvim_set_hl(0, hi, opts)
            end
            define_codecompanion_chat_header_ramps(spec)
        else
            vim.schedule(function()
                vim.notify("Colorscheme '" .. match .. "' is not correctly configured (see 'colorschemes.lua').", vim.log.levels.ERROR)
            end)
        end
    end,
    group = vim.api.nvim_create_augroup('_user_group', { clear = false }),
})

return {
    {
        'savq/melange-nvim',
        lazy = false, -- don't load plugin unless this colorscheme is used
        priority = 1000, -- make sure to load this before all the other start plugins
        config = function()
            -- vim.cmd.colorscheme('melange')
        end,
    },

    {
        'folke/tokyonight.nvim',
        lazy = false,
        priority = 1000,
        opts = {
            -- 'night', 'moon', 'storm', 'day' <- this requires light background
            style = theme_style == 'light' and 'day' or 'moon',
        },
        config = function(_, opts)
            vim.o.background = theme_style
            require('tokyonight').setup(opts)
            vim.cmd.colorscheme('tokyonight')
        end,
    },
}
