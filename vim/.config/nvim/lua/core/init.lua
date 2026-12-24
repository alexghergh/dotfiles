--
-- init built-in stuff
--

-- source settings
require('core.settings')

-- source autocommands
require('core.autocommands')

-- source keymaps
require('core.keymaps')

-- built-in diagnostics setup
require('core.diagnostics')

-- setup for agent notifications and terminal tab titles
require('shared.agent_notifications').setup()
