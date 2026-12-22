local ROWS, ROW_H, MAX_RESULTS = 14, 22, 300
local results, lower = {}, {}

local function colorName(item)
  local _, _, _, hex = GetItemQualityColor(item[3])
  -- 3.3.5 returns the colour code with its leading |c
  return hex .. item[2] .. "|r"
end

local f = CreateFrame("Frame", "DIDGMFrame", UIParent)
f:SetWidth(620); f:SetHeight(400)
f:SetPoint("CENTER")
f:SetFrameStrata("HIGH")
f:SetBackdrop({
  bgFile = "Interface\\DialogFrame\\UI-DialogBox-Background",
  edgeFile = "Interface\\DialogFrame\\UI-DialogBox-Border",
  tile = true, tileSize = 32, edgeSize = 32,
  insets = { left = 11, right = 12, top = 12, bottom = 11 },
})
f:EnableMouse(true); f:SetMovable(true); f:RegisterForDrag("LeftButton")
f:SetScript("OnDragStart", f.StartMoving)
f:SetScript("OnDragStop", f.StopMovingOrSizing)
f:Hide()
tinsert(UISpecialFrames, "DIDGMFrame")

local title = f:CreateFontString(nil, "OVERLAY", "GameFontNormalLarge")
title:SetPoint("TOP", 0, -16)
title:SetText("Dark Iron Dan's Grand Map")
CreateFrame("Button", nil, f, "UIPanelCloseButton"):SetPoint("TOPRIGHT", -6, -6)

local box = CreateFrame("EditBox", "DIDGMSearchBox", f, "InputBoxTemplate")
box:SetWidth(300); box:SetHeight(20)
box:SetPoint("TOPLEFT", 28, -44)
box:SetAutoFocus(false)

local status = f:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
status:SetPoint("LEFT", box, "RIGHT", 12, 0)
status:SetText("Type at least 3 letters")

local scroll = CreateFrame("ScrollFrame", "DIDGMScroll", f, "FauxScrollFrameTemplate")
scroll:SetPoint("TOPLEFT", 20, -72)
scroll:SetPoint("BOTTOMRIGHT", -36, 18)

local rows = {}
local function update()
  FauxScrollFrame_Update(scroll, #results, ROWS, ROW_H)
  local offset = FauxScrollFrame_GetOffset(scroll)
  for i = 1, ROWS do
    local row, item = rows[i], results[i + offset]
    if item then
      row.item = item
      row.icon:SetTexture(GetItemIcon(item[1]) or "Interface\\Icons\\INV_Misc_QuestionMark")
      row.name:SetText(colorName(item))
      local best = DIDGM_Sorted(item)[1]
      row.source:SetText(best and DIDGM_Label(best.src, best.pct, best.zone, best.qonly) or "No source in Azeroth")
      row:Show()
    else
      row:Hide()
    end
  end
end

for i = 1, ROWS do
  local row = CreateFrame("Button", nil, f)
  row:SetWidth(560); row:SetHeight(ROW_H)
  row:SetPoint("TOPLEFT", scroll, "TOPLEFT", 0, -(i - 1) * ROW_H)
  row:SetHighlightTexture("Interface\\QuestFrame\\UI-QuestTitleHighlight", "ADD")

  row.icon = row:CreateTexture(nil, "ARTWORK")
  row.icon:SetWidth(18); row.icon:SetHeight(18)
  row.icon:SetPoint("LEFT")

  row.name = row:CreateFontString(nil, "OVERLAY", "GameFontNormal")
  row.name:SetPoint("LEFT", 24, 0)
  row.name:SetWidth(230); row.name:SetHeight(14); row.name:SetJustifyH("LEFT")

  row.source = row:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
  row.source:SetPoint("LEFT", 260, 0)
  row.source:SetWidth(300); row.source:SetHeight(12); row.source:SetJustifyH("LEFT")

  row:SetScript("OnEnter", function(self)
    GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
    GameTooltip:SetHyperlink("item:" .. self.item[1])
    GameTooltip:AddLine(" ")
    GameTooltip:AddLine("Sources:", 1, 0.82, 0)
    local list = DIDGM_Sorted(self.item)
    for n = 1, math.min(#list, 12) do
      local label, sub = DIDGM_Line(self.item, list[n], list[n].zone)
      GameTooltip:AddLine(label, 1, 1, 1)
      if sub then GameTooltip:AddLine("   " .. sub, 0.6, 0.9, 0.6) end
    end
    if #list > 12 then GameTooltip:AddLine("+" .. (#list - 12) .. " more (click for map)", 0.6, 0.6, 0.6) end
    GameTooltip:Show()
  end)
  row:SetScript("OnLeave", function() GameTooltip:Hide() end)
  row:SetScript("OnClick", function(self)
    local _, link = GetItemInfo(self.item[1])
    if link and IsShiftKeyDown() then ChatEdit_InsertLink(link)
    elseif link and IsControlKeyDown() then DressUpItemLink(link)
    else DIDGM_ShowMap(self.item) end
  end)
  rows[i] = row
end

scroll:SetScript("OnVerticalScroll", function(self, offset)
  FauxScrollFrame_OnVerticalScroll(self, offset, ROW_H, update)
end)

local function search()
  local q = box:GetText():lower()
  wipe(results)
  FauxScrollFrame_SetOffset(scroll, 0)
  DIDGMScrollScrollBar:SetValue(0)
  if #DIDGM_Items == 0 then
    status:SetText("No data: run export_data.py")
  elseif #q < 3 then
    status:SetText("Type at least 3 letters")
  else
    for i, item in ipairs(DIDGM_Items) do
      lower[i] = lower[i] or item[2]:lower()
      if lower[i]:find(q, 1, true) then
        results[#results + 1] = item
        if #results >= MAX_RESULTS then break end
      end
    end
    status:SetText(#results .. (#results >= MAX_RESULTS and "+ results" or " results"))
  end
  update()
end

box:SetScript("OnTextChanged", search)
box:SetScript("OnEnterPressed", box.ClearFocus)
box:SetScript("OnEscapePressed", box.ClearFocus)

local oldName, _, _, _, _, oldReason = GetAddOnInfo("MoreUsefulThanAtlas")
local oldInstalled = oldName ~= nil and oldReason ~= "MISSING"
SLASH_DIDGM1 = "/grandmap"
SLASH_DIDGM2 = "/dg"
if not oldInstalled then SLASH_DIDGM3 = "/muta" end
local function say(text)
  DEFAULT_CHAT_FRAME:AddMessage("|cffffd100Dark Iron Dan's Grand Map|r " .. text)
end

SlashCmdList["DIDGM"] = function(msg)
  if msg == "status" then
    say("version " .. (GetAddOnMetadata("DarkIronDansGrandMap", "Version") or "?") .. ": "
      .. #DIDGM_Items .. " items, " .. #DIDGM_Sources .. " sources, " .. (DIDGM_Spawns and "map pins loaded" or "NO map pins"))
    if #DIDGM_Items == 0 then say("The data file is empty. Re-download the addon from the Releases page.") end
  elseif msg and msg ~= "" then
    f:Show(); box:SetText(msg)
  elseif f:IsShown() then
    f:Hide()
  else
    f:Show(); box:SetFocus()
  end
end

local hello = CreateFrame("Frame")
hello:RegisterEvent("PLAYER_LOGIN")
hello:SetScript("OnEvent", function()
  say("loaded. Type /grandmap to search (/grandmap status if something looks wrong).")
  if oldInstalled then
    say("The old MoreUsefulThanAtlas folder is still installed. Delete it from Interface/AddOns; it owns /muta.")
  end
end)
