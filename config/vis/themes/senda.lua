-- SendaOS theme, with the colours from ~/.config/senda/settings
require('themes/default')                   -- start from the standard theme, then recolour it
local lexers = vis.lexers

-- vis shows pure black as a random other colour (a bug), so use the closest one
local function colour(hex) return hex == '000000' and '#010101' or '#' .. hex end
local on_accent, text, grey = colour('@on_accent@'), colour('@text@'), colour('@grey50@')
local dim, faint = colour('@grey37@'), colour('@grey10@')
local accent, light, cream = colour('@accent@'), colour('@accent_light@'), colour('@cream@')
local red, green, blue = colour('@soft_red@'), colour('@soft_green@'), colour('@soft_blue@')

local function set(style, names)
	for name in names:gmatch('%S+') do lexers['STYLE_' .. name] = style end
end

-- Code
set('back:default,fore:' .. text, 'DEFAULT')
set('fore:' .. text, 'NOTHING IDENTIFIER VARIABLE EMBEDDED CODE CODE_BLOCK TARGET')
set('fore:' .. accent .. ',bold', 'KEYWORD TAG COMMAND LIST DIRECTIVE HEADING')
set('fore:' .. light, 'FUNCTION DEFINITION ATTRIBUTE PROPERTY LABEL')
set('fore:' .. cream, 'TYPE CLASS')
set('fore:' .. green, 'STRING REGEX ADDITION')
set('fore:' .. blue, 'NUMBER CONSTANT LINK REFERENCE')
set('fore:' .. grey, 'COMMENT OPERATOR PREPROCESSOR')
set('fore:' .. red, 'ERROR DELETION')
set('fore:' .. accent, 'CHANGE')
for i = 1, 6 do lexers['STYLE_HEADING_H' .. i] = lexers.STYLE_HEADING end

-- Editor
set('fore:' .. dim, 'LINENUMBER EOF WHITESPACE SEPARATOR')
set('fore:' .. accent .. ',bold', 'LINENUMBER_CURSOR INFO')
set('back:' .. faint, 'CURSOR_LINE COLOR_COLUMN')
set('back:' .. accent .. ',fore:' .. on_accent, 'CURSOR_PRIMARY SELECTION')
set('back:' .. light .. ',fore:' .. on_accent, 'CURSOR')
set('back:' .. faint .. ',fore:' .. grey, 'STATUS')
set('back:' .. accent .. ',fore:' .. on_accent, 'STATUS_FOCUSED')
