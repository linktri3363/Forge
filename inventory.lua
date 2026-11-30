--------------------------------------------------------------------------------------------------
-- inventory.lua - counts items for Forge.
-- Part of Forge, by Linktri. MIT License.
--
-- Two sources:
--   * Live: every bag on the character you're playing (inventory, safes, storage, locker, satchel,
--     sack, case, wardrobes 1-8) plus everything stored on Storage Slips.
--   * findAll: the files findAll saves for your OTHER characters (addons/findAll/data/<Name>.lua).
--     Forge only reads those files. If findAll isn't installed, this part is simply skipped.
--------------------------------------------------------------------------------------------------
local res = require('resources')

local M = {}

-- Bags we never count (the temporary "loot" bag).
local SKIP = {temporary = true}

local function new_book()
	return {count = {}, where = {}}   -- count[id] = total; where[id] = {{place = 'Safe 2', n = 3}, ...}
end

local function add(book, id, n, place)
	id = tonumber(id)
	n = tonumber(n) or 0
	if not id or id == 0 or n <= 0 then return end
	book.count[id] = (book.count[id] or 0) + n
	local w = book.where[id]
	if not w then w = {}; book.where[id] = w end
	for _, e in ipairs(w) do
		if e.place == place then e.n = e.n + n; return end
	end
	w[#w + 1] = {place = place, n = n}
end

local function title(s)
	return (s:gsub('(%a)([%w]*)', function(a, b) return a:upper() .. b end))
end

-- Bag key used by windower.ffxi.get_items() ("safe2", "wardrobe3") -> display name ("Safe 2").
local function bag_list()
	local out = {}
	for _, bag in pairs(res.bags) do
		local key = bag.english:gsub(' ', ''):lower()
		if not SKIP[key] then out[#out + 1] = {key = key, name = bag.english, id = bag.id} end
	end
	table.sort(out, function(a, b) return a.id < b.id end)
	return out
end

--------------------------------------------------------------------------------------------------
-- Live scan of the current character.
--------------------------------------------------------------------------------------------------
function M.scan_local()
	local book = new_book()
	local items = windower.ffxi.get_items()
	if not items then return book, false end
	for _, bag in ipairs(bag_list()) do
		local contents = items[bag.key]
		if type(contents) == 'table' then
			for _, it in ipairs(contents) do
				if type(it) == 'table' and it.id and it.id ~= 0 then add(book, it.id, it.count or 1, bag.name) end
			end
		end
	end
	-- Storage Slips (Porter Moogle). Needs the slips library; skipped quietly if it errors.
	local ok, slips = pcall(require, 'slips')
	if ok and slips and slips.get_player_items then
		local ok2, stored = pcall(slips.get_player_items)
		if ok2 and type(stored) == 'table' then
			for slip_id, list in pairs(stored) do
				local n = slips.get_slip_number_by_id and slips.get_slip_number_by_id(slip_id) or slip_id
				for _, id in ipairs(list) do add(book, id, 1, ('Slip %02d'):format(tonumber(n) or 0)) end
			end
		end
	end
	return book, true
end

--------------------------------------------------------------------------------------------------
-- findAll files for other characters. Returns book, list of character names read.
--------------------------------------------------------------------------------------------------
function M.findall_dir(custom)
	if custom and custom ~= '' then
		local p = custom:gsub('\\', '/')
		return p:sub(-1) == '/' and p or p .. '/'
	end
	return (windower.addon_path:gsub('\\', '/'):gsub('/?$', '/')) .. '../findAll/data/'
end

function M.scan_findall(self_name, dir)
	local book, chars = new_book(), {}
	local ok, files = pcall(windower.get_dir, dir)
	if not ok or type(files) ~= 'table' then return book, chars end
	table.sort(files)
	for _, f in ipairs(files) do
		local who = f:match('^(.+)%.lua$')
		if who and who ~= self_name then
			-- findAll writes plain "return { ... }" tables. Load them with no access to anything else.
			local fh = io.open(dir .. f, 'r')
			local text = fh and fh:read('*a')
			if fh then fh:close() end
			local chunk = text and loadstring(text)
			if chunk then
				setfenv(chunk, {})
				local ok2, data = pcall(chunk)
				if ok2 and type(data) == 'table' then
					chars[#chars + 1] = who
					for bag, list in pairs(data) do
						if type(list) == 'table' and bag ~= 'key items' and bag ~= 'temporary' then
							for id, n in pairs(list) do add(book, id, n, who .. ': ' .. title(tostring(bag))) end
						end
					end
				end
			end
		end
	end
	return book, chars
end

M._add, M._new = add, new_book   -- for tests
return M
