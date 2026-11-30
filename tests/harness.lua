-- Minimal Windower mock so Forge can be loaded and clicked through outside the game.
-- Run from the repo root:  python3 tests/run.py tests/test_forge.lua
local chat = {}
local objects = {}
local function obj(kind, t)
  local o = {kind = kind, _text = t or '', _shown = false, _pos = {0, 0}}
  function o:text(s) if s then self._text = s end return self._text end
  function o:pos(x, y) if x then self._pos = {x, y} end return self._pos[1], self._pos[2] end
  function o:show() self._shown = true end
  function o:hide() self._shown = false end
  function o:size(w, h) self._size = {w, h} end
  function o:color(r, g, b) self._color = {r, g, b} end
  function o:alpha(a) self._alpha = a end
  objects[#objects + 1] = o
  return o
end
package.preload['texts'] = function() return {new = function(t) return obj('text', t) end} end
package.preload['images'] = function() return {new = function() return obj('image') end} end
package.preload['luau'] = function() return true end
package.preload['config'] = function() return {load = function(d) d.save = function() end; return d end} end
package.preload['resources'] = function() return {bags = {
  [0] = {id = 0, english = 'Inventory'}, [1] = {id = 1, english = 'Safe'}, [2] = {id = 2, english = 'Storage'},
  [3] = {id = 3, english = 'Temporary'}, [5] = {id = 5, english = 'Satchel'}, [8] = {id = 8, english = 'Wardrobe'},
  [10] = {id = 10, english = 'Wardrobe 2'}}} end
SLIPS = {}
package.preload['slips'] = function() return {
  get_player_items = function() return SLIPS end,
  get_slip_number_by_id = function(id) return id - 29311 end} end

ITEMS = {inventory = {}, safe = {}, storage = {}, satchel = {}, wardrobe = {}, wardrobe2 = {}}
PLAYER = {name = 'Linktri', main_job = 'WAR'}
FILES = {}
events = {}
_addon = {}
windower = {
  addon_path = './',
  ffxi = {
    get_items = function() return ITEMS end,
    get_player = function() return PLAYER end,
    get_info = function() return {logged_in = true} end,
  },
  get_dir = function(dir) local t = {}; for k in pairs(FILES) do t[#t + 1] = k end; return t end,
  add_to_chat = function(_, s) chat[#chat + 1] = s end,
  register_event = function(name, fn) events[name] = fn end,
}
coroutine.schedule = function(fn) fn() end
loadstring = loadstring or load
-- findAll files are read with io.open; serve them from FILES
local real_open = io.open
io.open = function(path, mode)
  local name = path:match('([^/]+%.lua)$')
  if FILES[name] and path:match('findAll') then
    local s = FILES[name]
    return {read = function() return s end, close = function() end}
  end
  return real_open(path, mode)
end
function CHAT() return chat end
function CLEARCHAT() for k in pairs(chat) do chat[k] = nil end end
