-- Player location, ranking, sorting and price text (shared by the list and the map)
local lastZone, lastX, lastY

function DIDGM_Player()
  if not WorldMapFrame:IsShown() then
    SetMapToCurrentZone()
    local zone = GetMapInfo()
    if zone and DIDGM_Zones[zone] then
      local x, y = GetPlayerMapPosition("player")
      if x == 0 and y == 0 then x, y = 0.5, 0.5 end
      lastZone, lastX, lastY = zone, x, y
    else
      lastZone = nil -- instance or unmapped area
    end
  end
  return lastZone, lastX, lastY
end

local cache = {}
function DIDGM_Points(src, zone)
  local key = src .. zone
  if not cache[key] then
    local out, s = {}, DIDGM_Spawns[src]
    for i = 2, #s, 2 do
      if s[i] == zone then
        for x, y in s[i + 1]:gmatch("(%d+),(%d+)") do
          out[#out + 1] = tonumber(x) / 1000
          out[#out + 1] = tonumber(y) / 1000
        end
      end
    end
    cache[key] = out
  end
  return cache[key]
end

local function world(z, x, y) -- map percentages to world coordinates
  return z[3] - x * (z[3] - z[4]), z[5] - y * (z[5] - z[6])
end

-- Lower is closer: current zone, same continent, other old-world continent, then the rest
function DIDGM_Rank(src, zone, here, x, y)
  if not here then return 0 end
  if zone == here then return -1 end
  local a, b = DIDGM_Zones[here], DIDGM_Zones[zone]
  if a[1] == b[1] and a[2] == b[2] then
    local px, py = world(a, x, y)
    local p, best = DIDGM_Points(src, zone), 1e12
    for i = 1, #p, 2 do
      local qx, qy = world(b, p[i], p[i + 1])
      best = math.min(best, math.sqrt((px - qx) ^ 2 + (py - qy) ^ 2))
    end
    return best
  end
  if b[1] == 0 or b[1] == 1 then return 1e13 end
  return 2e13
end

local function cat(e)
  if e.pct == -1 then return 0 elseif e.pct == -2 then return 2 end
  return 1
end

-- Order inside one zone: regular sources before event ones, vendors, then drops from the highest
-- chance to the lowest, then quests
function DIDGM_Less(a, b)
  if a.event ~= b.event then return b.event end
  local ca, cb = cat(a), cat(b)
  if ca ~= cb then return ca < cb end
  if a.pct ~= b.pct then return a.pct > b.pct end
  return a.src < b.src
end

-- The item's sources, nearest zone first: { src, pct, ext, max, incr, event, zone, rank }.
-- The second result maps each zone name to its rank, which the map uses to order its pages.
function DIDGM_Sorted(item)
  local here, x, y = DIDGM_Player()
  local list, zr = {}, {}
  for entry in item[4]:gmatch("[^;]+") do
    local f = {}
    for v in entry:gmatch("[^,]+") do f[#f + 1] = tonumber(v) end
    local e = { src = f[1], pct = f[2], ext = f[3], max = f[4], incr = f[5] }
    e.qonly = e.pct >= 0 and e.ext == 1 -- drops only while you are on the quest
    e.event = (DIDGM_Sources[e.src] or ""):find("%(event%)$") ~= nil
    list[#list + 1] = e
    local s = DIDGM_Spawns[e.src]
    if s then
      e.zones = {}
      for i = 2, #s, 2 do
        local r = DIDGM_Rank(e.src, s[i], here, x, y)
        if e.event then r = r + 1e6 end
        e.zones[s[i]] = r
        if not zr[s[i]] or r < zr[s[i]] then zr[s[i]] = r end
      end
    end
  end
  for _, e in ipairs(list) do
    e.rank = 3e13
    for z in pairs(e.zones or {}) do
      if e.rank == 3e13 or zr[z] < zr[e.zone] or (zr[z] == zr[e.zone] and z < e.zone) then
        e.zone, e.rank = z, zr[z]
      end
    end
  end
  table.sort(list, function(a, b)
    if a.rank ~= b.rank then return a.rank < b.rank end
    return DIDGM_Less(a, b)
  end)
  return list, zr
end

function DIDGM_ZoneName(zone)
  return (zone:gsub("(%l)(%u)", "%1 %2"))
end

function DIDGM_Pct(p)
  if p < 0.005 then return "<0.01%" end
  return string.format("%.2f%%", p)
end

function DIDGM_Label(src, pct, zone, qonly)
  local s = DIDGM_Sources[src] or "?"
  local sp = DIDGM_Spawns[src]
  if zone and not (sp and sp[1] == "x") then -- dungeon sources keep the dungeon's name
    local ev = s:match(" %(event%)$") or ""
    s = s:gsub(" %(event%)$", ""):gsub(" %- [^%-]+$", "") .. " - " .. DIDGM_ZoneName(zone) .. ev
  end
  if pct >= 0 then s = s .. "  (" .. DIDGM_Pct(pct) .. (qonly and ", quest item" or "") .. ")" end
  return s
end

local function money(c)
  if c <= 0 then return "price not set" end
  local t = {}
  local g, s, cc = math.floor(c / 10000), math.floor(c / 100) % 100, c % 100
  if g > 0 then t[#t + 1] = g .. "|TInterface\\MoneyFrame\\UI-GoldIcon:0:0:2:0|t" end
  if s > 0 then t[#t + 1] = s .. "|TInterface\\MoneyFrame\\UI-SilverIcon:0:0:2:0|t" end
  if cc > 0 then t[#t + 1] = cc .. "|TInterface\\MoneyFrame\\UI-CopperIcon:0:0:2:0|t" end
  return table.concat(t, " ")
end

local function duration(s)
  if s >= 3600 then
    local h = s / 3600
    return string.format("%.3g hour%s", h, h == 1 and "" or "s")
  end
  if s >= 60 then return string.format("%.3g min", s / 60) end
  return s .. " sec"
end

-- Sold as a stack of item[5] for item[6] copper, unless the vendor wants honor, tokens or items
function DIDGM_Stock(item, e)
  local cost
  if e.ext and e.ext > 0 then cost = DIDGM_Ext[e.ext] or "special cost" else cost = money(item[6] or 0) end
  local t = "x" .. (item[5] or 1) .. " for " .. cost
  if e.max and e.max > 0 then
    t = t .. "; limited to " .. e.max
    if e.incr and e.incr > 0 then t = t .. ", restocks every " .. duration(e.incr) end
  end
  return t
end

-- Text for one source: label, plus price and stock for vendors
function DIDGM_Line(item, e, zone)
  local label = DIDGM_Label(e.src, e.pct, zone, e.qonly)
  if e.pct == -1 then return label, DIDGM_Stock(item, e) end
  local sp = DIDGM_Spawns[e.src]
  if zone and sp and sp[1] == "x" then return label, "dungeon entrance in " .. DIDGM_ZoneName(zone) end
  return label
end
