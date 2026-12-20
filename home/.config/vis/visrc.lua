-- Your vis config. SendaOS never changes this file. Docs: man vis, and :help inside vis
require('vis')
dofile(os.getenv('HOME') .. '/.local/share/senda/vis/senda.lua')

-- Your changes go below and win over the defaults. Example:
-- vis.events.subscribe(vis.events.WIN_OPEN, function(win)
-- 	vis:command('set numbers on')
-- end)
