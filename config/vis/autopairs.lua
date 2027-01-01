-- Autopairs: typing an opening bracket or quote also adds the closing one.
-- Typing the closing one steps over it, and Backspace inside an empty pair deletes both.
local pairs_of = {
	['('] = ')', ['['] = ']', ['{'] = '}',
	['"'] = '"', ["'"] = "'", ['`'] = '`',
}
local closers = {}
for _, close in pairs(pairs_of) do closers[close] = true end

local files = {}   -- windows showing a file, so the : and / prompts are left alone
vis.events.subscribe(vis.events.WIN_OPEN, function(win) files[win] = true end)
vis.events.subscribe(vis.events.WIN_CLOSE, function(win) files[win] = nil end)

-- the characters before and after pos ('' at the start or end of the file)
local function around(file, pos)
	local before = pos > 0 and file:content(pos - 1, 1) or ''
	local after = pos < file.size and file:content(pos, 1) or ''
	return before, after
end

-- whether typing key between these characters should add the closing one too
local function should_pair(key, before, after)
	if before == '\\' then return false end
	if after ~= '' and not after:match('[%s%)%]},;:]') and after ~= pairs_of[key] then return false end
	-- a quote after a letter or another quote is an apostrophe (don't) or ends a string
	if pairs_of[key] == key and before:match('[%w_\128-\255"\'`]') then return false end
	return true
end

vis.events.subscribe(vis.events.INPUT, function(key)
	local win = vis.win
	if vis.mode ~= vis.modes.INSERT or not files[win] then return end
	if not pairs_of[key] and not closers[key] then return end

	for selection in win:selections_iterator() do
		local pos = selection.pos
		if pos then
			local before, after = around(win.file, pos)
			if not (closers[key] and after == key and before ~= '\\') then
				local close = pairs_of[key]
				local pair = close and should_pair(key, before, after)
				win.file:insert(pos, pair and key .. close or key)
			end
			selection.pos = pos + 1
		end
	end
	return true   -- handled, vis must not insert the key again
end)

vis:map(vis.modes.INSERT, '<Backspace>', function()
	local win = vis.win
	if files[win] then
		for selection in win:selections_iterator() do
			local pos = selection.pos
			if pos then
				local before, after = around(win.file, pos)
				if pairs_of[before] and pairs_of[before] == after then
					win.file:delete(pos, 1)   -- the closing one; the opening one goes below
					selection.pos = pos
				end
			end
		end
	end
	vis:feedkeys('<vis-delete-char-prev>')
end, 'Delete the previous character, or an empty pair')
