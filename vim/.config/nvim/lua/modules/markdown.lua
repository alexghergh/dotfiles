local glyphs = require('shared.glyphs').codecompanion

local reasoning_pattern = '^### Reasoning%s*$'
local response_pattern = '^### Response%s*$'

-- codecompanion reasoning and response header override; changes how those look in the chat buffer
local function subheader_separator(ctx)
    local row, col = ctx.root:start()
    if col ~= #'### ' or vim.bo[ctx.buf].filetype ~= 'codecompanion' then
        return {}
    end

    local line = vim.api.nvim_buf_get_lines(ctx.buf, row, row + 1, false)[1]
    if not (line:match(reasoning_pattern) or line:match(response_pattern)) then
        return {}
    end

    -- neovim clips end-of-line virtual text to each window
    return {
        {
            conceal = false,
            start_row = row,
            start_col = #line,
            opts = {
                virt_text = { { glyphs.subhead_separator:rep(vim.o.columns), 'CodeCompanionChatSubHeaderSeparator' } },
            },
        },
    }
end

return {

    -- better markdown rendering
    {
        'MeanderingProgrammer/render-markdown.nvim',
        ft = { 'markdown', 'codecompanion' },
        dependencies = {
            'nvim-treesitter/nvim-treesitter',
        },
        opts = {
            render_modes = true,
            -- the chat buffer keeps the cursor on the line being streamed to, so
            -- un-rendering the cursor line redraws it on every chunk
            anti_conceal = { enabled = false },
            custom_handlers = {
                markdown_inline = { extends = true, parse = subheader_separator },
            },
            overrides = {
                filetype = {
                    codecompanion = {
                        -- disable latex formulas in chat buffers; interacts negatively with command-line $VAR in the output
                        latex = { enabled = false },

                        -- custom reasoning / response headers (## headers) for codecompanion
                        heading = {
                            custom = {
                                reasoning = {
                                    pattern = reasoning_pattern,
                                    icon = glyphs.reasoning .. ' ',
                                    foreground = 'CodeCompanionChatReasoningHeader',
                                    background = 'CodeCompanionChatReasoningHeader',
                                },
                                response = {
                                    pattern = response_pattern,
                                    icon = glyphs.response .. ' ',
                                    foreground = 'CodeCompanionChatResponseHeader',
                                    background = 'CodeCompanionChatResponseHeader',
                                },
                            },
                        },
                    },
                },
            },
        },
    },
}
