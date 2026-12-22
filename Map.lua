local W = 520
local S = W / 1002
local H = 668 * S
local ICONS = {
  d = "Interface\\TargetingFrame\\UI-RaidTargetingIcon_8", -- skull: drop
  v = "Interface\\MoneyFrame\\UI-GoldIcon",                -- coin: vendor
  c = "Interface\\Icons\\INV_Box_01",                      -- box: chest/object
  q = "Interface\\GossipFrame\\AvailableQuestIcon",        -- !: quest giver
  n = "Interface\\Icons\\Trade_Mining",                    -- ore vein
  h = "Interface\\Icons\\Trade_Herbalism",                 -- herb
  f = "Interface\\Icons\\Trade_Fishing",                   -- fishing school
  x = "Interface\\Icons\\INV_Misc_Key_03",                 -- key: dungeon entrance
}
local LEVEL = { d = 1, c = 2, n = 2, h = 2, f = 2, x = 3, q = 3, v = 4 }
local GROUP = { h = "n", f = "n" } -- herbs and fishing count as Node -- vendors drawn on top
local FILTERS = { { "all", "All" }, { "d", "Drop" }, { "v", "Vendor" }, { "c", "Chest" }, { "n", "Node" },
  { "x", "Dungeon" }, { "q", "Quest" } }

local function saved()
  DIDGMDB = DIDGMDB or {}
  return DIDGMDB
end

local m = CreateFrame("Frame", "DIDGMMapFrame", UIParent)
m:SetWidth(W + 24); m:SetHeight(H + 224)
m:SetPoint("CENTER", 0, -20)
m:SetFrameStrata("DIALOG")
m:SetClampedToScreen(true)
m:SetBackdrop({
  bgFile = "Interface\\DialogFrame\\UI-DialogBox-Background",
  edgeFile = "Interface\\Tooltips\\UI-Tooltip-Border",
  tile = true, tileSize = 32, edgeSize = 16,
  insets = { left = 4, right = 4, top = 4, bottom = 4 },
})
m:EnableMouse(true); m:SetMovable(true); m:RegisterForDrag("LeftButton")
m:SetScript("OnDragStart", m.StartMoving)
m:SetScript("OnDragStop", m.StopMovingOrSizing)
m:Hide()
tinsert(UISpecialFrames, "DIDGMMapFrame")
CreateFrame("Button", nil, m, "UIPanelCloseButton"):SetPoint("TOPRIGHT", 0, 0)

local title = m:CreateFontString(nil, "OVERLAY", "GameFontNormal")
title:SetPoint("TOP", 0, -12)

local canvas = CreateFrame("Frame", nil, m)
canvas:SetWidth(W); canvas:SetHeight(H)
canvas:SetPoint("TOP", 0, -32)

local tiles = {}
for i = 1, 12 do
  local col, row = (i - 1) % 4, math.floor((i - 1) / 4)
  local w, h = col == 3 and 234 or 256, row == 2 and 156 or 256
  local t = canvas:CreateTexture(nil, "BACKGROUND")
  t:SetWidth(w * S); t:SetHeight(h * S)
  t:SetPoint("TOPLEFT", col * 256 * S, -row * 256 * S)
  t:SetTexCoord(0, w / 256, 0, h / 256)
  tiles[i] = t
end

local pins = {}
local function getPin(n)
  if not pins[n] then
    local p = CreateFrame("Button", nil, canvas)
    p.tex = p:CreateTexture(nil, "OVERLAY")
    p.tex:SetAllPoints()
    p:SetScript("OnEnter", function(self)
      GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
      for i = 1, math.min(#self.entries, 8) do
        GameTooltip:AddLine(self.entries[i][1], 1, 1, 1)
        if self.entries[i][2] then GameTooltip:AddLine("   " .. self.entries[i][2], 0.6, 0.9, 0.6) end
      end
      if #self.entries > 8 then GameTooltip:AddLine("+" .. (#self.entries - 8) .. " more here", 0.6, 0.6, 0.6) end
      GameTooltip:Show()
    end)
    p:SetScript("OnLeave", function() GameTooltip:Hide() end)
    pins[n] = p
  end
  return pins[n]
end

local function placePin(n, icon, size, level, x, y)
  local p = getPin(n)
  p.entries, p.srcs = {}, {}
  p.tex:SetTexture(icon)
  p:SetWidth(size); p:SetHeight(size)
  p:SetFrameLevel(canvas:GetFrameLevel() + level)
  p:ClearAllPoints()
  p:SetPoint("CENTER", canvas, "TOPLEFT", x * W, -y * H)
  p:Show()
  return p
end

local listText = m:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
listText:SetPoint("TOPLEFT", canvas, "BOTTOMLEFT", 0, -6)
listText:SetWidth(W); listText:SetHeight(92)
listText:SetJustifyH("LEFT"); listText:SetJustifyV("TOP")

local footer = m:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
footer:SetPoint("BOTTOM", 0, 11)

-- State for the item on screen
local item, entries, zr, pages, page, filter, counts = nil, {}, {}, {}, 1, "all", {}
local buttons, defaults = {}, {}

local function draw()
  for _, p in ipairs(pins) do p:Hide() end
  for _, t in ipairs(tiles) do t:Hide() end
  local zone = pages[page]
  if not zone then
    title:SetText(item[2])
    footer:SetText(counts.all == 0 and "No outdoor map location for this item"
      or "Nothing in this category has a map location")
    listText:SetText("")
    return
  end
  local file = zone.name == "Dalaran" and "Dalaran1_" or zone.name
  for i, t in ipairs(tiles) do
    t:SetTexture("Interface\\WorldMap\\" .. zone.name .. "\\" .. file .. i)
    t:Show()
  end
  title:SetText(item[2] .. " - " .. DIDGM_ZoneName(zone.name))
  footer:SetText("Zone " .. page .. " of " .. #pages)

  local n, seen, lines = 0, {}, {}
  for _, e in ipairs(zone) do
    local s = DIDGM_Spawns[e.src]
    local label, sub = DIDGM_Line(item, e, zone.name)
    local p = DIDGM_Points(e.src, zone.name)
    for i = 1, #p, 2 do
      -- one icon per type in each small patch of map, so icons don't pile up
      local key = s[1] .. math.floor(p[i] * 50) .. ":" .. math.floor(p[i + 1] * 33)
      local pin = seen[key]
      if not pin then
        n = n + 1
        pin = placePin(n, ICONS[s[1]], 14, LEVEL[s[1]], p[i], p[i + 1])
        seen[key] = pin
      end
      if not pin.srcs[e.src] then
        pin.srcs[e.src] = true
        pin.entries[#pin.entries + 1] = { label, sub }
      end
    end
    if #lines < 6 then
      lines[#lines + 1] = "|T" .. ICONS[s[1]] .. ":12|t " .. label .. (sub and ("  |cff99e699" .. sub .. "|r") or "")
    end
  end
  if #zone > 6 then lines[7] = "+" .. (#zone - 6) .. " more (hover the map icons)" end
  listText:SetText(table.concat(lines, "\n"))

  local here, x, y = DIDGM_Player()
  if here == zone.name then
    local pin = placePin(n + 1, "Interface\\WorldMap\\WorldMapPartyIcon", 20, 6, x, y)
    pin.entries[1] = { "You are here" }
  end
end

local function buildPages()
  wipe(pages)
  local byName = {}
  for _, e in ipairs(entries) do
    local s = DIDGM_Spawns[e.src]
    if s and (filter == "all" or (GROUP[s[1]] or s[1]) == filter) then
      for i = 2, #s, 2 do
        local z = byName[s[i]]
        if not z then
          z = { name = s[i] }
          byName[s[i]] = z
          pages[#pages + 1] = z
        end
        z[#z + 1] = e
      end
    end
  end
  table.sort(pages, function(a, b)
    if zr[a.name] ~= zr[b.name] then return zr[a.name] < zr[b.name] end
    return a.name < b.name
  end)
  for _, z in ipairs(pages) do table.sort(z, DIDGM_Less) end
  page = 1
end

local function refreshButtons()
  for _, f in ipairs(FILTERS) do
    local b = buttons[f[1]]
    b:SetText(f[2] .. " " .. (counts[f[1]] or 0))
    if f[1] == filter then b:LockHighlight() else b:UnlockHighlight() end
  end
  local d = saved().def or "all"
  for k, cb in pairs(defaults) do cb:SetChecked(d == k) end
end

local function setFilter(key)
  filter = key
  buildPages(); refreshButtons(); draw()
end

for i, f in ipairs(FILTERS) do
  local x = 12 + (i - 1) * 76
  local b = CreateFrame("Button", nil, m, "UIPanelButtonTemplate")
  b:SetWidth(72); b:SetHeight(22)
  b:SetNormalFontObject(GameFontNormalSmall); b:SetHighlightFontObject(GameFontHighlightSmall)
  b:SetPoint("BOTTOMLEFT", x, 58)
  b:SetScript("OnClick", function() setFilter(f[1]) end)
  buttons[f[1]] = b

  local cb = CreateFrame("CheckButton", "DIDGMDefault" .. f[1], m, "UICheckButtonTemplate")
  cb:SetWidth(22); cb:SetHeight(22)
  cb:SetPoint("BOTTOMLEFT", x, 34)
  _G["DIDGMDefault" .. f[1] .. "Text"]:SetText("Default")
  cb:SetScript("OnClick", function()
    saved().def = f[1]
    refreshButtons()
  end)
  defaults[f[1]] = cb
end

local function arrow(text, point, x, step)
  local b = CreateFrame("Button", nil, m, "UIPanelButtonTemplate")
  b:SetWidth(28); b:SetHeight(20)
  b:SetPoint(point, x, 6)
  b:SetText(text)
  b:SetScript("OnClick", function()
    if #pages > 0 then page = (page - 1 + step) % #pages + 1; draw() end
  end)
end
arrow("<", "BOTTOMLEFT", 12, -1)
arrow(">", "BOTTOMRIGHT", -12, 1)

local loader = CreateFrame("Frame")
loader:RegisterEvent("ADDON_LOADED")
loader:SetScript("OnEvent", function(_, _, name)
  if name == "DarkIronDansGrandMap" then saved(); refreshButtons() end
end)

function DIDGM_ShowMap(it)
  item = it
  entries, zr = DIDGM_Sorted(it)
  counts = { all = 0, d = 0, v = 0, c = 0, n = 0, x = 0, q = 0 }
  for _, e in ipairs(entries) do
    local s = DIDGM_Spawns[e.src]
    if s then
      counts.all = counts.all + 1
      local g = GROUP[s[1]] or s[1]
      counts[g] = counts[g] + 1
    end
  end
  filter = saved().def or "all"
  if not counts[filter] or counts[filter] == 0 then filter = "all" end
  buildPages(); refreshButtons(); draw()
  m:Show()
end
