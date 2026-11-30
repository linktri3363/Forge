--------------------------------------------------------------------------------------------------
-- planner.lua - works out where each piece is and what its next upgrade needs.
-- Part of Forge, by Linktri. MIT License.
--
-- data.sets[job][family].slots[slot] = list of tiers, lowest first. Each tier:
--   {name, id, label, obtain?, ups = {{to, npc, where, note?, mats = {{name, id?, qty, currency?}}}}}
-- `mine` = items on the character you're playing; `others` = items findAll saw on your other characters.
--------------------------------------------------------------------------------------------------
local P = {}

P.FAMILIES = {'af', 'relic', 'empy'}
P.FAMILY_NAMES = {af = 'Artifact', relic = 'Relic', empy = 'Empyrean'}
P.SLOTS = {'head', 'body', 'hands', 'legs', 'feet'}
P.SLOT_NAMES = {head = 'Head', body = 'Body', hands = 'Hands', legs = 'Legs', feet = 'Feet'}

local data

function P.init(d) data = d end
function P.data() return data end
function P.jobs() return data.jobs end
function P.family(job, fam) return data.sets[job] and data.sets[job][fam] end
function P.tiers(job, fam, slot)
	local f = P.family(job, fam)
	return f and f.slots[slot] or {}
end

-- The suggested next step from a tier: the first one that isn't marked optional.
function P.recommended(t)
	if not t or not t.ups or #t.ups == 0 then return nil end
	for _, u in ipairs(t.ups) do
		if not (u.note and u.note:match('^Optional')) then return u end
	end
	return t.ups[1]
end

local function highest_owned(tiers, book)
	for i = #tiers, 1, -1 do
		local id = tiers[i].id
		if id and book and (book.count[id] or 0) > 0 then return i end
	end
	return 0
end

-- How many of a material you have here and on other characters.
function P.mat_status(m, mine, others)
	if m.currency or not m.id then
		return {have = nil, other = 0, ok = nil}
	end
	local have = mine and mine.count[m.id] or 0
	local other = others and others.count[m.id] or 0
	return {have = have, other = other, ok = have >= m.qty,
		where = mine and mine.where[m.id] or {}, other_where = others and others.where[m.id] or {}}
end

-- Everything the UI needs about one piece.
function P.piece(job, fam, slot, mine, others)
	local tiers = P.tiers(job, fam, slot)
	local s = {job = job, fam = fam, slot = slot, tiers = tiers, max = #tiers}
	s.tier = highest_owned(tiers, mine)
	s.other_tier = highest_owned(tiers, others)
	s.maxed = s.tier == #tiers and #tiers > 0
	local cur = tiers[s.tier]
	s.current = cur
	if cur then
		s.where = mine.where[cur.id] or {}
	end
	if s.tier == 0 then
		s.obtain = tiers[1] and (tiers[1].obtain or 'See BG Wiki') or nil
		s.next = nil
		s.target = tiers[1]
	else
		s.next = P.recommended(cur)
		s.target = s.next and tiers[s.next.to] or nil
		s.alts = {}
		for _, u in ipairs(cur.ups or {}) do
			if u ~= s.next then s.alts[#s.alts + 1] = u end
		end
	end
	if s.next then
		s.mats = {}
		s.ready = true
		for _, m in ipairs(s.next.mats) do
			local ms = P.mat_status(m, mine, others)
			s.mats[#s.mats + 1] = {m = m, st = ms}
			if ms.ok == false then s.ready = false end
		end
	end
	return s
end

-- Totals for every remaining recommended step from the current tier up to the top tier.
function P.full_path(job, fam, slot, mine)
	local tiers = P.tiers(job, fam, slot)
	local i = highest_owned(tiers, mine)
	if i == 0 then i = 1 end
	local steps, totals, order = {}, {}, {}
	local guard = 0
	while tiers[i] and guard < 20 do
		guard = guard + 1
		local u = P.recommended(tiers[i])
		if not u then break end
		steps[#steps + 1] = {from = tiers[i], to = tiers[u.to], up = u}
		for _, m in ipairs(u.mats) do
			local key = m.name
			if not totals[key] then totals[key] = {name = m.name, id = m.id, qty = 0, currency = m.currency}; order[#order + 1] = key end
			totals[key].qty = totals[key].qty + m.qty
		end
		i = u.to
	end
	local list = {}
	for _, k in ipairs(order) do list[#list + 1] = totals[k] end
	return steps, list
end

-- Shopping list: materials for the NEXT step of every piece of a job (optionally one family).
function P.shopping(job, mine, others, fam_only)
	local totals, order = {}, {}
	for _, fam in ipairs(P.FAMILIES) do
		if not fam_only or fam_only == fam then
			for _, slot in ipairs(P.SLOTS) do
				local s = P.piece(job, fam, slot, mine, others)
				if s.next then
					for _, m in ipairs(s.next.mats) do
						if not totals[m.name] then
							totals[m.name] = {name = m.name, id = m.id, qty = 0, currency = m.currency}
							order[#order + 1] = m.name
						end
						totals[m.name].qty = totals[m.name].qty + m.qty
					end
				end
			end
		end
	end
	local list = {}
	for _, k in ipairs(order) do
		local t = totals[k]
		t.st = P.mat_status(t, mine, others)
		list[#list + 1] = t
	end
	return list
end

-- Summary counts for one family of a job: owned pieces, maxed pieces, pieces ready to upgrade.
function P.summary(job, fam, mine, others)
	local owned, maxed, ready = 0, 0, 0
	for _, slot in ipairs(P.SLOTS) do
		local s = P.piece(job, fam, slot, mine, others)
		if s.tier > 0 then owned = owned + 1 end
		if s.maxed then maxed = maxed + 1 end
		if s.ready and not s.maxed and s.tier > 0 then ready = ready + 1 end
	end
	return owned, maxed, ready
end

return P
