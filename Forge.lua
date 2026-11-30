--[[
Forge - track your Artifact, Relic and Empyrean armor and plan each upgrade.
Copyright (c) 2026 Linktri. MIT License (see LICENSE).
Upgrade data comes from BG Wiki (https://www.bg-wiki.com); see README.

Forge only READS: your bags, your Storage Slips, and (optionally) findAll's saved files for your
other characters. The only file it writes is its own data/settings.xml.
]]

_addon.name     = 'Forge'
_addon.author   = 'Linktri'
_addon.version  = '0.1.0'
_addon.commands = {'forge', 'fg'}

require('luau')
local config = require('config')
local P = require('planner')
local inv = require('inventory')
local ui = require('ui')

local defaults = {
	use_findall = true,     -- also count items findAll has seen on your other characters
	findall_path = '',      -- blank = <Windower>/addons/findAll/data/
	ui = {
		show_instructions = true,
		pos = {x = 220, y = 140},
		font = 'Consolas',
		font_size = 10,
	},
}

local settings
local mine, others, other_chars = {count = {}, where = {}}, {count = {}, where = {}}, {}

local function msg(text, color) windower.add_to_chat(color or 207, '[Forge] ' .. text) end
local function err(text) msg(text, 167) end

local data_ok, data = pcall(dofile, windower.addon_path .. 'data/upgrades.lua')
if not data_ok then
	err('Could not load data/upgrades.lua: ' .. tostring(data))
	data = {jobs = {}, sets = {}}
end
P.init(data)

--------------------------------------------------------------------------------------------------
-- Scanning
--------------------------------------------------------------------------------------------------
local function rescan(loud)
	local ok
	mine, ok = inv.scan_local()
	if not ok and loud then err('Your inventory is not loaded yet. Try again in a moment.') end
	others, other_chars = {count = {}, where = {}}, {}
	if settings and settings.use_findall then
		local p = windower.ffxi.get_player()
		others, other_chars = inv.scan_findall(p and p.name or '', inv.findall_dir(settings.findall_path))
	end
	if loud then
		local n = 0
		for _ in pairs(mine.count) do n = n + 1 end
		msg(('Scanned %d different items on this character%s.'):format(n,
			#other_chars > 0 and (', plus findAll data for ' .. table.concat(other_chars, ', ')) or ''))
	end
end

local pending = false
local function rescan_soon()
	if pending then return end
	pending = true
	coroutine.schedule(function()
		pending = false
		if settings then rescan(false); if ui.is_open() then ui.render() end end
	end, 2)
end

--------------------------------------------------------------------------------------------------
-- Commands
--------------------------------------------------------------------------------------------------
local JOBS = {}
for _, j in ipairs(data.jobs) do JOBS[j] = true end
local FAMS = {af = 'af', artifact = 'af', relic = 'relic', empy = 'empy', empyrean = 'empy', emp = 'empy'}
local SLOTS = {head = 'head', body = 'body', hands = 'hands', legs = 'legs', feet = 'feet', hand = 'hands', leg = 'legs', foot = 'feet'}

local function cmd_list(job)
	job = (job and job:upper()) or (windower.ffxi.get_player() or {}).main_job
	if not JOBS[job] then err('Unknown job: ' .. tostring(job)); return end
	rescan(false)
	msg(job .. ':')
	for _, fam in ipairs(P.FAMILIES) do
		local parts = {}
		for _, slot in ipairs(P.SLOTS) do
			local s = P.piece(job, fam, slot, mine, others)
			local t = s.tier == 0 and '-' or s.current.label:gsub('^iL', '')
			parts[#parts + 1] = P.SLOT_NAMES[slot] .. ' ' .. t .. (s.maxed and '*' or (s.ready and '!' or ''))
		end
		windower.add_to_chat(207, ('  %-9s %s'):format(P.FAMILY_NAMES[fam], table.concat(parts, ' | ')))
	end
	windower.add_to_chat(207, '  (* = maxed, ! = you hold every item for the next step)')
end

local function cmd_help()
	msg('Commands (//forge or //fg):')
	for _, l in ipairs({
		'//forge                 open/close the window (shows your current job)',
		'//forge <job>           open on a job, e.g. //forge RDM',
		'//forge <job> <set> <slot>  jump to a piece, e.g. //forge RDM relic body',
		'//forge list [job]      one-line summary per set in the chat log',
		'//forge need [job]      shopping list for the next step of every piece',
		'//forge scan            re-read your bags (and findAll files)',
		'//forge findall on|off  count items on your other characters (via findAll)',
	}) do windower.add_to_chat(207, '  ' .. l) end
end

windower.register_event('addon command', function(cmd, ...)
	if not settings then err('Log in to a character first.') return end
	local args = {...}
	cmd = cmd and cmd:lower()
	if not cmd or cmd == 'ui' or cmd == 'open' then
		if not ui.is_open() then rescan(false) end
		ui.toggle()
	elseif cmd == 'close' then ui.close()
	elseif cmd == 'help' then cmd_help()
	elseif cmd == 'scan' or cmd == 'rescan' then rescan(true); if ui.is_open() then ui.render() end
	elseif cmd == 'list' then cmd_list(args[1])
	elseif cmd == 'need' or cmd == 'shop' then
		local job = (args[1] and args[1]:upper()) or (windower.ffxi.get_player() or {}).main_job
		if not JOBS[job] then err('Unknown job: ' .. tostring(job)); return end
		rescan(false)
		local st = ui.state()
		local old_job, old_mode = st.job, st.mode
		st.job, st.mode = job, 'shop'
		ui.print_detail()
		st.job, st.mode = old_job, old_mode
	elseif cmd == 'findall' then
		local v = args[1] and args[1]:lower()
		if v == 'on' then settings.use_findall = true elseif v == 'off' then settings.use_findall = false
		else settings.use_findall = not settings.use_findall end
		settings:save(); rescan(true)
		msg('findAll is ' .. (settings.use_findall and 'on' or 'off') .. '.')
		if ui.is_open() then ui.render() end
	elseif JOBS[cmd:upper()] then
		rescan(false)
		ui.set_job(cmd:upper())
		local fam, slot = args[1] and FAMS[args[1]:lower()], args[2] and SLOTS[args[2]:lower()]
		if fam or slot then ui.show(fam, slot, 'next') elseif not ui.is_open() then ui.open(cmd:upper()) end
	else
		cmd_help()
	end
end)

--------------------------------------------------------------------------------------------------
-- Events
--------------------------------------------------------------------------------------------------
local function on_ready()
	settings = config.load(defaults)
	ui.init({
		settings = settings,
		msg = msg,
		mine = function() return mine end,
		others = function() return others end,
		others_chars = function() return other_chars end,
		rescan = rescan,
	})
	rescan(false)
end

windower.register_event('mouse', function(kind, x, y, delta, blocked)
	if blocked or not settings then return end
	return ui.mouse(kind, x, y, delta)
end)

windower.register_event('add item', function() if settings and ui.is_open() then rescan_soon() end end)
windower.register_event('remove item', function() if settings and ui.is_open() then rescan_soon() end end)

windower.register_event('job change', function()
	if not settings then return end
	coroutine.schedule(function()
		local p = windower.ffxi.get_player()
		if p and ui.is_open() then ui.set_job(p.main_job) end
	end, 2)
end)

windower.register_event('logout', function()
	if settings then ui.close() end
	settings = nil
end)

windower.register_event('load', function()
	if windower.ffxi.get_info().logged_in then on_ready() end
end)
windower.register_event('login', function() coroutine.schedule(on_ready, 3) end)
