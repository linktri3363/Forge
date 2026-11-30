dofile('tests/harness.lua')
dofile('Forge.lua')
events['load']()
local P = require('planner')
local ui = require('ui')
local function id(name) -- find an id by name in the data
  for _, j in ipairs(P.jobs()) do for _, f in ipairs(P.FAMILIES) do for _, s in ipairs(P.SLOTS) do
    for _, t in ipairs(P.tiers(j, f, s)) do
      if t.name == name then return t.id end
      for _, u in ipairs(t.ups) do for _, m in ipairs(u.mats) do if m.name == name then return m.id end end end
    end end end end
  error('no id for ' .. name)
end
local fails = 0
local function check(cond, what) if not cond then fails = fails + 1; print('FAIL: ' .. what) else print('ok   ' .. what) end end

-- WAR: AF head +1 in wardrobe 2; cards in inventory (4), Faulpie on slip? (no, slips are equipment) satchel
ITEMS.wardrobe2 = {{id = id("Pummeler's Mask +1"), count = 1}}
ITEMS.inventory = {{id = id('P. WAR Card'), count = 3}, {id = 0, count = 0}}
ITEMS.satchel = {{id = id('P. WAR Card'), count = 1}, {id = id('S. Faulpie Leather'), count = 1}}
ITEMS.safe = {{id = id("Emperor Arthro's Shell"), count = 1}}
-- Relic body maxed on a slip
SLIPS = {[29312 + 10] = {id('Agoge Lorica +4')}}
-- Empy hands on the mule via findAll
FILES['Judgespedd.lua'] = 'return {\n ["safe 2"] = {\n  ["' .. id('Boii Mufflers +2') .. '"] = 1,\n },\n gil = 5,\n ["key items"] = {["1"]=1},\n}\n'
FILES['Linktri.lua'] = 'return { inventory = { ["' .. id('Boii Mask +3') .. '"] = 1 } }'  -- self file must be ignored

events['addon command']()     -- open
local st = ui.state()
check(ui.is_open(), 'window opens')
check(st.job == 'WAR', 'defaults to current job')
local cell = ui.widget('cell_af_head').label:text()
check(cell:find("Pummeler's Mask %+1") and cell:find('ready'), 'AF head shows +1 and ready: ' .. cell:gsub('\\cs%b()', ''))
local relic = ui.widget('cell_relic_body').label:text()
check(relic:find('MAX'), 'relic body on a slip counts as maxed')
local emp = ui.widget('cell_empy_hands').label:text()
check(emp:find('not owned') and emp:find('other char'), 'empy hands: not owned here, other char has it')
local emp2 = ui.widget('cell_empy_head').label:text()
check(emp2:find('not owned') and not emp2:find('other char'), 'own findAll file is ignored')

-- click AF head
local w = ui.widget('cell_af_head')
ui.mouse(1, 220 + w.x + 5, 140 + w.y + 5, 0); ui.mouse(2, 220 + w.x + 5, 140 + w.y + 5, 0)
local plain = table.concat(ui.detail_plain(), '\n')
print(plain)
check(plain:find('Coelestrox') and plain:find('%[OK%] P. WAR Card  4/4') and plain:find('Wardrobe 2'), 'detail shows NPC, card count and location')

-- path mode
st.mode = 'path'; ui.render()
plain = table.concat(ui.detail_plain(), '\n'); print(plain)
check(plain:find('Apollyon Units x20,000') and plain:find('3 steps'), 'path to max sums the remaining steps')

-- shop list via command
CLEARCHAT(); events['addon command']('need', 'war')
local c = table.concat(CHAT(), '\n'); print(c)
check(c:find('Shopping list') and c:find('P. WAR Card  4/4'), 'need prints shopping list')
check(st.mode == 'path', 'need restores the previous mode')

CLEARCHAT(); events['addon command']('list')
print(table.concat(CHAT(), '\n'))
check(table.concat(CHAT(), '\n'):find('Relic .*Body %+4%*'), 'list shows maxed relic body')

-- jump command
events['addon command']('rdm', 'relic', 'feet')
check(st.job == 'RDM' and st.fam == 'relic' and st.slot == 'feet', 'jump to RDM relic feet')
plain = table.concat(ui.detail_plain(), '\n'); print(plain)
check(plain:find('Dynamis'), 'unowned piece shows how to get it')

-- GEO has no Lv75 tiers
events['addon command']('geo', 'empy', 'body')
plain = table.concat(ui.detail_plain(), '\n'); print(plain)
check(plain:find('Bagua') == nil and plain:find('Azimuth'), 'GEO empy starts at Azimuth')

-- wheel scroll & drag
st.mode = 'path'; ui.render()
ui.mouse(10, 220 + 20, 140 + 300, -1)
check(st.scroll >= 0, 'wheel scroll ok')
ui.mouse(1, 230, 145, 0); ui.mouse(0, 330, 245, 0); ui.mouse(2, 330, 245, 0)
local s = ui.widget('bg'); 
check(require('ui').state().drag == nil, 'drag finished')

-- every job/family/slot renders without errors
for _, j in ipairs(P.jobs()) do
  ui.set_job(j)
  for _, f in ipairs(P.FAMILIES) do for _, sl in ipairs(P.SLOTS) do
    for _, m in ipairs({'next', 'path', 'shop'}) do ui.show(f, sl, m); ui.detail_plain() end
  end end
end
check(true, 'all 22 jobs x 15 pieces x 3 modes render')

events['addon command']('close')
check(not ui.is_open(), 'closes')
print(fails == 0 and 'ALL PASSED' or (fails .. ' FAILED'))
