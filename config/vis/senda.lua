-- SendaOS defaults for vis. Your changes go in ~/.config/vis/visrc.lua
package.path = os.getenv('HOME') .. '/.local/share/senda/vis/?.lua;' .. package.path   -- finds the theme and autopairs

require('autopairs')                        -- closes brackets and quotes: autopairs.lua

vis.events.subscribe(vis.events.INIT, function()
	vis:command('set theme senda')          -- colours: themes/senda.lua
	vis:command('set autoindent on')
	vis:command('set ignorecase on')        -- searches ignore upper/lower case
end)

vis.events.subscribe(vis.events.WIN_OPEN, function(win) -- luacheck: no unused args
	vis:command('set relativenumbers on')
	vis:command('set cursorline on')
	vis:command('set tabwidth 4')           -- width of a tab; Tab still inserts a real tab
end)
