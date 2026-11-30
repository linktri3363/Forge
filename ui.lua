--------------------------------------------------------------------------------------------------
-- ui.lua - Forge's in-game window.
-- Part of Forge, by Linktri. MIT License.
--
-- Pick a job along the top. The grid shows your Artifact, Relic and Empyrean pieces for that job.
-- Click a piece to see its next upgrade: who does it, what it costs, and which materials you
-- already have (and where they are). Scroll the detail box with the mouse wheel.
--------------------------------------------------------------------------------------------------
local texts  = require('texts')
local images = require('images')
local P = require('planner')

local UI = {}

-- Layout (pixels, relative to the window's top-left corner)
local PAD, GAP, ROW_H = 8, 4, 22
local W = 760
local Y_TITLE, Y_JOBS, Y_HEAD = 0, 26, 52
local Y_GRID = Y_HEAD + ROW_H + GAP
local LABEL_W = 46
local CELL_H = 34
local COL_W = math.floor((W - 2 * PAD - LABEL_W - 2 * GAP) / 3)
local Y_DETAIL = Y_GRID + 5 * (CELL_H + GAP)
local LINE_H = 17
local DETAIL_LINES = 14
local DETAIL_H = DETAIL_LINES * LINE_H + 10
local Y_BTNS = Y_DETAIL + DETAIL_H + GAP
local Y_HELP = Y_BTNS + ROW_H + GAP
local HELP_H = 54
local WRAP = 92

local C = {
	window = {225, 16, 20, 28},
	bar    = {255, 34, 42, 60},
	button = {255, 46, 56, 78},
	active = {255, 74, 96, 140},
	empty  = {255, 28, 34, 46},
	owned  = {255, 44, 66, 104},
	ready  = {255, 36, 92, 52},
	maxed  = {255, 96, 78, 30},
	focus  = {255, 62, 82, 112},
	select = {255, 255, 215, 120},
	detail = {235, 22, 27, 38},
	help   = {230, 26, 32, 44},
}

local WHITE, DIM, GOLD = '\\cs(235,235,235)', '\\cs(150,160,180)', '\\cs(255,210,110)'
local GREEN, RED, BLUE = '\\cs(120,230,130)', '\\cs(255,120,110)', '\\cs(140,190,255)'

local ctx            -- {settings, msg, mine(), others(), others_chars(), rescan()}
local widgets, by_id = {}, {}
local built = false
local detail_text
local state = {open = false, job = 'WAR', fam = 'af', slot = 'head', mode = 'next', scroll = 0, hovered = nil, drag = nil, pressed = false}

--------------------------------------------------------------------------------------------------
-- Widgets
--------------------------------------------------------------------------------------------------
local function origin() return ctx.settings.ui.pos.x, ctx.settings.ui.pos.y end

local function text_settings(x, y, size)
	return {
		pos = {x = x, y = y},
		bg = {visible = false},
		flags = {draggable = false},
		text = {font = ctx.settings.ui.font, size = size or ctx.settings.ui.font_size, red = 235, green = 235, blue = 235,
			stroke = {width = 1, alpha = 160, red = 0, green = 0, blue = 0}},
	}
end

local function add(id, x, y, w, h, opts)
	opts = opts or {}
	local ox, oy = origin()
	local wdg = {id = id, x = x, y = y, w = w, h = h, color = opts.color or C.button, on_click = opts.on_click,
		text_dy = opts.text_dy, data = opts.data}
	wdg.box = images.new({pos = {x = ox + x, y = oy + y}, size = {width = w, height = h}, draggable = false,
		color = {alpha = wdg.color[1], red = wdg.color[2], green = wdg.color[3], blue = wdg.color[4]}, texture = {fit = false}})
	if opts.label ~= false then
		wdg.label = texts.new(opts.text or '', text_settings(ox + x + 4, oy + y + (opts.text_dy or 3), opts.size))
	end
	widgets[#widgets + 1] = wdg
	by_id[id] = wdg
	return wdg
end

local function set_color(wdg, c)
	wdg.box:color(c[2], c[3], c[4])
	wdg.box:alpha(c[1])
end

local function help_visible() return ctx.settings.ui.show_instructions end
local function window_h() return help_visible() and (Y_HELP + HELP_H + PAD) or (Y_HELP) end

local function place_widgets()
	local ox, oy = origin()
	for _, wdg in ipairs(widgets) do
		wdg.box:pos(ox + wdg.x, oy + wdg.y)
		if wdg.label then wdg.label:pos(ox + wdg.x + 4, oy + wdg.y + (wdg.text_dy or 3)) end
	end
	if detail_text then detail_text:pos(ox + PAD + 6, oy + Y_DETAIL + 5) end
end

--------------------------------------------------------------------------------------------------
-- Text helpers
--------------------------------------------------------------------------------------------------
local function short(s, n) s = s or ''; return #s <= n and s or (s:sub(1, n - 1) .. '~') end

-- Word-wrap one logical line (which may contain \cs() colour codes) into several.
local function wrap(line, width, indent)
	local plain_len = #line:gsub('\\cs%(%d+,%d+,%d+%)', ''):gsub('\\cr', '')
	if plain_len <= width then return {line} end
	local out, cur, cur_len = {}, '', 0
	for word in line:gmatch('%S+') do
		local wl = #word:gsub('\\cs%(%d+,%d+,%d+%)', ''):gsub('\\cr', '')
		if cur_len > 0 and cur_len + 1 + wl > width then
			out[#out + 1] = cur
			cur, cur_len = (indent or '') .. word, #(indent or '') + wl
		else
			cur = cur_len > 0 and (cur .. ' ' .. word) or (cur .. word)
			cur_len = cur_len + (cur_len > 0 and 1 or 0) + wl
		end
	end
	if cur ~= '' then out[#out + 1] = cur end
	return out
end

local function places(list, limit)
	local parts = {}
	for i, e in ipairs(list or {}) do
		if i > (limit or 3) then parts[#parts + 1] = '...'; break end
		parts[#parts + 1] = e.place .. (e.n > 1 and (' x' .. e.n) or '')
	end
	return table.concat(parts, ', ')
end

-- Other characters: "Craftingseller: Inventory x7, Satchel x9; Mule2: Safe"
local function places_by_char(list, limit)
	local order, by = {}, {}
	for _, e in ipairs(list or {}) do
		local who, bag = e.place:match('^(.-): (.+)$')
		who, bag = who or '?', bag or e.place
		if not by[who] then by[who] = {}; order[#order + 1] = who end
		by[who][#by[who] + 1] = bag .. (e.n > 1 and (' x' .. e.n) or '')
	end
	local parts = {}
	for i, who in ipairs(order) do
		if i > (limit or 2) then parts[#parts + 1] = '...'; break end
		parts[#parts + 1] = who .. ': ' .. table.concat(by[who], ', ')
	end
	return table.concat(parts, '; ')
end

local function fmt_qty(n)
	local s = tostring(n)
	while true do
		local k
		s, k = s:gsub('^(%d+)(%d%d%d)', '%1,%2')
		if k == 0 then break end
	end
	return s
end

local function mat_line(m, st)
	if m.currency or not m.id then
		return ('  %s%s x%s%s  (not tracked)'):format(BLUE, m.name, fmt_qty(m.qty), DIM)
	end
	local mark = st.ok and (GREEN .. '[OK]') or (RED .. '[--]')
	local line = ('  %s %s%s  %s%d/%d'):format(mark, WHITE, m.name, st.ok and GREEN or RED, math.min(st.have, 9999), m.qty)
	if st.have > 0 then line = line .. DIM .. '  (' .. places(st.where) .. ')' end
	if st.other > 0 then line = line .. BLUE .. '  Other chars: ' .. places_by_char(st.other_where, 2) end
	return line
end

local function tier_title(t) return t and (t.name .. DIM .. '  (' .. t.label .. ')') or '?' end

--------------------------------------------------------------------------------------------------
-- Detail box contents
--------------------------------------------------------------------------------------------------
local function lines_next(s)
	local L = {}
	local fname = P.FAMILY_NAMES[s.fam]
	if s.tier == 0 then
		L[#L + 1] = GOLD .. P.SLOT_NAMES[s.slot] .. ' - ' .. fname .. WHITE .. ': you don\'t have any version of this piece.'
		local first = s.tiers[1]
		if first then L[#L + 1] = WHITE .. 'Start with: ' .. GOLD .. tier_title(first) end
		if s.obtain then L[#L + 1] = WHITE .. 'How to get it: ' .. DIM .. s.obtain end
		if s.other_tier > 0 then
			local t = s.tiers[s.other_tier]
			local o = ctx.others()
			L[#L + 1] = BLUE .. 'On another character: ' .. t.name .. ' (' .. places_by_char(o.where[t.id], 2) .. ')'
		end
		L[#L + 1] = ''
		L[#L + 1] = DIM .. 'Full path for this slot (' .. #s.tiers .. ' versions):'
		for i, t in ipairs(s.tiers) do L[#L + 1] = DIM .. '  ' .. i .. '. ' .. t.name .. ' (' .. t.label .. ')' end
		return L
	end
	L[#L + 1] = GOLD .. tier_title(s.current) .. WHITE .. '   in ' .. places(s.where, 2)
	if s.maxed then
		L[#L + 1] = GREEN .. 'Fully upgraded. Nothing left to do on this piece.'
		return L
	end
	if not s.next then
		L[#L + 1] = DIM .. 'No upgrade data for this piece.'
		return L
	end
	L[#L + 1] = WHITE .. 'Next: ' .. GOLD .. tier_title(s.target)
	L[#L + 1] = WHITE .. 'Trade to: ' .. s.next.npc .. DIM .. ', ' .. (s.next.where or '')
	if s.next.prereq then L[#L + 1] = GOLD .. 'Prerequisite: ' .. WHITE .. s.next.prereq end
	if #s.next.mats == 0 then L[#L + 1] = DIM .. '  (no items needed)' end
	for _, e in ipairs(s.mats) do L[#L + 1] = mat_line(e.m, e.st) end
	if s.next.note then L[#L + 1] = DIM .. 'Note: ' .. s.next.note end
	if s.ready then L[#L + 1] = GREEN .. 'You have every item for this step.' .. DIM .. ' (Currency, Rem\'s Tales stored with Monisette and Beastcoins stored with Sagheera aren\'t checked.)' end
	if s.alts and #s.alts > 0 then
		L[#L + 1] = DIM .. 'Other routes:'
		for _, u in ipairs(s.alts) do
			local parts = {}
			for _, m in ipairs(u.mats) do parts[#parts + 1] = m.name .. ' x' .. fmt_qty(m.qty) end
			L[#L + 1] = DIM .. '  -> ' .. (s.tiers[u.to] and s.tiers[u.to].name or '?') .. ' at ' .. u.npc .. ': ' .. table.concat(parts, ', ')
		end
	end
	return L
end

local function lines_path(s)
	local L = {}
	local steps, totals = P.full_path(s.job, s.fam, s.slot, ctx.mine())
	L[#L + 1] = GOLD .. 'Path to max: ' .. P.SLOT_NAMES[s.slot] .. ' - ' .. P.FAMILY_NAMES[s.fam] .. WHITE .. '  (' .. #steps .. ' steps)'
	if #steps == 0 then L[#L + 1] = GREEN .. 'Nothing left to do.'; return L end
	if s.tier == 0 then L[#L + 1] = DIM .. 'You don\'t have this piece yet; the path starts from ' .. s.tiers[1].name .. '.' end
	for i, st in ipairs(steps) do
		local parts = {}
		for _, m in ipairs(st.up.mats) do parts[#parts + 1] = m.name .. ' x' .. fmt_qty(m.qty) end
		L[#L + 1] = WHITE .. i .. '. ' .. st.to.name .. DIM .. ' (' .. st.up.npc .. '): ' .. table.concat(parts, ', ')
	end
	L[#L + 1] = GOLD .. 'Total for the whole path:'
	local mine, others = ctx.mine(), ctx.others()
	for _, t in ipairs(totals) do L[#L + 1] = mat_line(t, P.mat_status(t, mine, others)) end
	return L
end

local function lines_shop()
	local L = {}
	local list = P.shopping(state.job, ctx.mine(), ctx.others())
	L[#L + 1] = GOLD .. 'Shopping list: ' .. state.job .. WHITE .. ' - items for the next step of every piece you own'
	if #list == 0 then L[#L + 1] = DIM .. 'Nothing to upgrade (no pieces found, or everything is maxed).'; return L end
	local missing, have, cur = {}, {}, {}
	for _, t in ipairs(list) do
		if t.currency or not t.id then cur[#cur + 1] = t elseif t.st.ok then have[#have + 1] = t else missing[#missing + 1] = t end
	end
	for _, group in ipairs({missing, have, cur}) do
		for _, t in ipairs(group) do L[#L + 1] = mat_line(t, t.st) end
	end
	return L
end

local function detail_lines()
	local s = P.piece(state.job, state.fam, state.slot, ctx.mine(), ctx.others())
	local raw
	if state.mode == 'path' then raw = lines_path(s)
	elseif state.mode == 'shop' then raw = lines_shop()
	else raw = lines_next(s) end
	local out = {}
	for _, l in ipairs(raw) do
		for _, w in ipairs(wrap(l, WRAP, '      ')) do out[#out + 1] = w end
	end
	return out
end

--------------------------------------------------------------------------------------------------
-- Build & render
--------------------------------------------------------------------------------------------------
local render

local function select_cell(fam, slot)
	state.fam, state.slot, state.mode, state.scroll = fam, slot, 'next', 0
	render()
end

local function build()
	if built then return end
	built = true
	add('bg', 0, 0, W, 10, {color = C.window, label = false})
	add('title', 0, Y_TITLE, W, ROW_H, {color = C.bar, text = 'Forge'})
	add('helpbtn', W - 52, Y_TITLE + 2, 22, ROW_H - 4, {text = '?', text_dy = 1, on_click = function()
		ctx.settings.ui.show_instructions = not ctx.settings.ui.show_instructions
		ctx.settings:save(); render() end})
	add('close', W - 26, Y_TITLE + 2, 22, ROW_H - 4, {text = 'X', text_dy = 1, on_click = function() UI.close() end})

	local jobs = P.jobs()
	local bw = math.floor((W - 2 * PAD - (#jobs - 1) * 2) / #jobs)
	for i, job in ipairs(jobs) do
		add('job' .. job, PAD + (i - 1) * (bw + 2), Y_JOBS, bw, ROW_H, {text = job, size = 9, text_dy = 4, data = job,
			on_click = function() state.job = job; state.scroll = 0; if state.mode ~= 'shop' then state.mode = 'next' end; render() end})
	end

	add('corner', PAD, Y_HEAD, LABEL_W - GAP, ROW_H, {color = C.window, text = ''})
	for c, fam in ipairs(P.FAMILIES) do
		add('head_' .. fam, PAD + LABEL_W + (c - 1) * (COL_W + GAP), Y_HEAD, COL_W, ROW_H, {color = C.bar, text = ''})
	end
	add('selframe', 0, 0, COL_W + 4, CELL_H + 4, {color = C.select, label = false})
	for r, slot in ipairs(P.SLOTS) do
		local y = Y_GRID + (r - 1) * (CELL_H + GAP)
		add('lbl_' .. slot, PAD, y, LABEL_W - GAP, CELL_H, {color = C.window, text = P.SLOT_NAMES[slot], text_dy = 9})
		for c, fam in ipairs(P.FAMILIES) do
			add('cell_' .. fam .. '_' .. slot, PAD + LABEL_W + (c - 1) * (COL_W + GAP), y, COL_W, CELL_H,
				{color = C.empty, text = '', text_dy = 2, size = ctx.settings.ui.font_size - 1,
				 on_click = function() select_cell(fam, slot) end})
		end
	end

	add('detail', PAD, Y_DETAIL, W - 2 * PAD, DETAIL_H, {color = C.detail, label = false})
	local ox, oy = origin()
	detail_text = texts.new('', text_settings(ox + PAD + 6, oy + Y_DETAIL + 5))

	local btns = {
		{'b_next', 'Next step', function() state.mode = 'next'; state.scroll = 0; render() end},
		{'b_path', 'Path to max', function() state.mode = 'path'; state.scroll = 0; render() end},
		{'b_shop', 'Shopping list', function() state.mode = 'shop'; state.scroll = 0; render() end},
		{'b_chat', 'Print to chat', function() UI.print_detail() end},
		{'b_scan', 'Rescan', function() ctx.rescan(true); render() end},
		{'b_fa', '', function()
			ctx.settings.use_findall = not ctx.settings.use_findall
			ctx.settings:save(); ctx.rescan(true); render() end},
	}
	local bw2 = math.floor((W - 2 * PAD - (#btns - 1) * GAP) / #btns)
	for i, b in ipairs(btns) do
		add(b[1], PAD + (i - 1) * (bw2 + GAP), Y_BTNS, bw2, ROW_H, {text = b[2], on_click = b[3]})
	end

	add('help', PAD, Y_HELP, W - 2 * PAD, HELP_H, {color = C.help, size = ctx.settings.ui.font_size - 1, text =
		DIM .. 'Click a job, then a piece. ' .. GREEN .. 'Green' .. DIM .. ' = all items in hand for the next step. ' ..
		GOLD .. 'Gold' .. DIM .. ' = maxed. Dark = not owned.\n' ..
		'Counts all your bags and Storage Slips. findAll adds your other characters.\n' ..
		'Mouse wheel scrolls the text box. Drag the title bar to move the window. ? hides this help.'})
end

local function cell_text(s)
	if s.tier == 0 then
		local first = s.tiers[1]
		return DIM .. short(first and first.name or '-', 30) .. '\n' .. DIM .. 'not owned' ..
			(s.other_tier > 0 and (BLUE .. '  (other char has ' .. s.tiers[s.other_tier].label .. ')') or '')
	end
	local status
	if s.maxed then status = GOLD .. 'MAX'
	elseif s.ready then status = GREEN .. 'ready -> ' .. s.target.label
	else status = DIM .. 'next: ' .. (s.target and s.target.label or '?') end
	return WHITE .. short(s.current.name, 30) .. '\n' .. GOLD .. s.current.label .. '  ' .. status
end

render = function()
	if not state.open then return end
	local mine, others = ctx.mine(), ctx.others()
	local bg = by_id.bg
	bg.box:size(W, window_h())

	local p = windower.ffxi.get_player()
	by_id.title.label:text(WHITE .. 'Forge  ' .. DIM .. '- AF / Relic / Empyrean upgrades' ..
		(p and (DIM .. '   ' .. p.name) or ''))

	for _, job in ipairs(P.jobs()) do
		local w = by_id['job' .. job]
		set_color(w, job == state.job and C.active or (state.hovered == w.id and C.focus or C.button))
	end

	for _, fam in ipairs(P.FAMILIES) do
		local f = P.family(state.job, fam)
		local owned = P.summary(state.job, fam, mine, others)
		local name = f and f.name:gsub(' %+%d$', ''):gsub(' Set$', ''):gsub(' Armor$', ''):gsub(' Attire$', ''):gsub(' Garb$', '') or ''
		by_id['head_' .. fam].label:text(GOLD .. P.FAMILY_NAMES[fam] .. WHITE .. '  ' .. short(name, 14) ..
			DIM .. ('  %d/5'):format(owned))
		for _, slot in ipairs(P.SLOTS) do
			local w = by_id['cell_' .. fam .. '_' .. slot]
			local s = P.piece(state.job, fam, slot, mine, others)
			local col = s.tier == 0 and C.empty or s.maxed and C.maxed or s.ready and C.ready or C.owned
			set_color(w, col)
			if state.fam == fam and state.slot == slot then
				local sf = by_id.selframe
				sf.x, sf.y = w.x - 2, w.y - 2
				local ox, oy = origin()
				sf.box:pos(ox + sf.x, oy + sf.y)
			end
			w.label:text(cell_text(s))
		end
	end

	for _, id in ipairs({'b_next', 'b_path', 'b_shop'}) do
		local mode = id:sub(3)
		set_color(by_id[id], state.mode == mode and C.active or C.button)
	end
	by_id.b_fa.label:text('findAll: ' .. (ctx.settings.use_findall and (GREEN .. 'on') or (DIM .. 'off')))

	local lines = detail_lines()
	-- When it doesn't all fit, the last line of the box becomes a scroll hint.
	local room = #lines > DETAIL_LINES and DETAIL_LINES - 1 or DETAIL_LINES
	local maxs = math.max(0, #lines - room)
	if state.scroll > maxs then state.scroll = maxs end
	local view = {}
	for i = state.scroll + 1, math.min(#lines, state.scroll + room) do view[#view + 1] = lines[i] end
	if maxs > 0 then
		view[#view + 1] = DIM .. ('[lines %d-%d of %d - scroll the mouse wheel for more]'):format(state.scroll + 1, state.scroll + room, #lines)
	end
	detail_text:text(table.concat(view, '\n'))

	for _, wdg in ipairs(widgets) do
		local shown = wdg.id ~= 'help' or help_visible()
		if shown then wdg.box:show() else wdg.box:hide() end
		if wdg.label then if shown then wdg.label:show() else wdg.label:hide() end end
	end
	detail_text:show()
end

--------------------------------------------------------------------------------------------------
-- Public
--------------------------------------------------------------------------------------------------
function UI.init(c) ctx = c end

function UI.open(job)
	build()
	state.open = true
	local p = windower.ffxi.get_player()
	state.job = job or (p and p.main_job) or state.job
	state.mode, state.scroll = 'next', 0
	place_widgets()
	render()
end

function UI.close()
	state.open, state.drag = false, nil
	for _, wdg in ipairs(widgets) do
		wdg.box:hide(); if wdg.label then wdg.label:hide() end
	end
	if detail_text then detail_text:hide() end
end

function UI.toggle() if state.open then UI.close() else UI.open() end end
function UI.is_open() return state.open end
function UI.state() return state end
function UI.render() render() end
function UI.widget(id) return by_id[id] end   -- for tests

function UI.set_job(job)
	state.job = job
	if state.open then render() end
end

function UI.show(fam, slot, mode)
	state.fam, state.slot = fam or state.fam, slot or state.slot
	state.mode, state.scroll = mode or 'next', 0
	if not state.open then UI.open(state.job) else render() end
end

-- Plain-text copy of the detail box, printed to the chat log.
function UI.detail_plain()
	local out = {}
	for _, l in ipairs(detail_lines()) do
		out[#out + 1] = (l:gsub('\\cs%(%d+,%d+,%d+%)', ''):gsub('\\cr', ''))
	end
	return out
end

function UI.print_detail()
	for _, l in ipairs(UI.detail_plain()) do
		if l ~= '' then windower.add_to_chat(207, l) end
	end
end

--------------------------------------------------------------------------------------------------
-- Input
--------------------------------------------------------------------------------------------------
local function inside_window(x, y)
	local ox, oy = origin()
	return x >= ox and x <= ox + W and y >= oy and y <= oy + window_h()
end

local function widget_at(x, y)
	local ox, oy = origin()
	for k = #widgets, 1, -1 do
		local wdg = widgets[k]
		if wdg.on_click and (wdg.id ~= 'help' or help_visible()) and x >= ox + wdg.x and x <= ox + wdg.x + wdg.w
			and y >= oy + wdg.y and y <= oy + wdg.y + wdg.h then
			return wdg
		end
	end
	return nil
end

function UI.mouse(kind, x, y, delta)
	if not state.open then return false end

	if kind == 0 then   -- move
		if state.drag then
			ctx.settings.ui.pos.x, ctx.settings.ui.pos.y = x - state.drag.dx, y - state.drag.dy
			place_widgets()
			return true
		end
		local w = inside_window(x, y) and widget_at(x, y)
		local id = w and w.id or nil
		if id ~= state.hovered then
			local old = state.hovered
			state.hovered = id
			if (old and old:match('^job')) or (id and id:match('^job')) then render() end
		end
		return false
	end

	if kind == 1 then   -- left down
		if not inside_window(x, y) then return false end
		state.pressed = true
		local ox, oy = origin()
		if y <= oy + ROW_H and not widget_at(x, y) then
			state.drag = {dx = x - ox, dy = y - oy}
		end
		return true
	end

	if kind == 2 then   -- left up
		if not state.pressed then return false end
		state.pressed = false
		if state.drag then
			state.drag = nil
			ctx.settings:save()
			return true
		end
		local w = widget_at(x, y)
		if w then w.on_click() end
		return true
	end

	if kind == 4 or kind == 5 then   -- right down / up: swallow inside the window
		return inside_window(x, y)
	end

	if kind == 10 then   -- wheel
		local ox, oy = origin()
		if inside_window(x, y) and y >= oy + Y_DETAIL and y < oy + Y_DETAIL + DETAIL_H then
			state.scroll = math.max(0, state.scroll + (delta > 0 and -3 or 3))
			render()
			return true
		end
	end
	return false
end

return UI
