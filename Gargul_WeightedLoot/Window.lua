-- Scores and attendance windows. Gargul still runs the roll, award, and trade UI.
local _, TGC = ...

TGC.UI = TGC.UI or {}
local UI = TGC.UI

local function Backdrop(frame)
  if not frame.SetBackdrop then return end
  frame:SetBackdrop({
    bgFile = "Interface\\DialogFrame\\UI-DialogBox-Background",
    edgeFile = "Interface\\DialogFrame\\UI-DialogBox-Border",
    tile = true, tileSize = 32, edgeSize = 32,
    insets = { left = 11, right = 12, top = 12, bottom = 11 },
  })
end

local function Title(parent, text)
  local title = parent:CreateFontString(nil, "OVERLAY", "GameFontNormalLarge")
  title:SetPoint("TOPLEFT", 16, -14)
  title:SetText(text)
  return title
end

local function Button(parent, text, width)
  local button = CreateFrame("Button", nil, parent, "UIPanelButtonTemplate")
  button:SetSize(width or 90, 22)
  button:SetText(text)
  return button
end

local CLASS_COLOR = {
  WARRIOR = { 0.78, 0.61, 0.43 },
  PALADIN = { 0.96, 0.55, 0.73 },
  HUNTER = { 0.67, 0.83, 0.45 },
  ROGUE = { 1, 0.96, 0.41 },
  PRIEST = { 1, 1, 1 },
  DEATHKNIGHT = { 0.77, 0.12, 0.23 },
  SHAMAN = { 0, 0.44, 0.87 },
  MAGE = { 0.41, 0.8, 0.94 },
  WARLOCK = { 0.58, 0.51, 0.79 },
  DRUID = { 1, 0.49, 0.04 },
}

local COL = {
  { key = "name", text = "Name", x = 8, width = 188, justify = "LEFT" },
  { key = "status", text = "Rank", x = 200, width = 108, justify = "LEFT" },
  { key = "tier", text = "Tier", x = 312, width = 52, justify = "RIGHT" },
  { key = "piece", text = "Piece", x = 368, width = 52, justify = "RIGHT" },
  { key = "os", text = "OS", x = 424, width = 46, justify = "RIGHT" },
}

local HIST = {
  { key = "item", text = "Item", x = 8, width = 176, justify = "LEFT" },
  { key = "kind", text = "Kind", x = 188, width = 72, justify = "LEFT" },
  { key = "when", text = "Awarded", x = 264, width = 148, justify = "LEFT" },
}
local HISTORY_ROW = 24

function UI.ClassColor(class)
  local key = type(class) == "string" and class:upper():gsub("%s+", "") or ""
  local live = RAID_CLASS_COLORS and RAID_CLASS_COLORS[key]
  if live then return live.r or live[1] or 0.9, live.g or live[2] or 0.86, live.b or live[3] or 0.72 end
  local fallback = CLASS_COLOR[key]
  if fallback then return fallback[1], fallback[2], fallback[3] end
  return 0.9, 0.86, 0.72
end

function UI.StatusColor(status)
  if status == "established" or status == "E" then return 0.72, 0.84, 0.68 end
  if status == "new" or status == "N" then return 0.95, 0.78, 0.38 end
  return 0.62, 0.58, 0.52
end

function UI.StatusLine()
  if not TGC.db then return "Loot record is still loading." end
  local enabled = TGC.WeightedEnabled and TGC.WeightedEnabled() and "on" or "off"
  local group = TGC.ActiveGroup and TGC.ActiveGroup() or "default"
  local weeks = TGC.WindowWeeks and TGC.WindowWeeks() or 6
  local span = weeks == 1 and "last week" or ("last " .. weeks .. " weeks")
  return string.format("Weighted loot %s. Group %s. Score uses the %s. This week starts Tuesday at 8:00 server. %s",
    enabled, group, span, TGC.RoleText and TGC.RoleText() or "")
end

local function HistoryEmpty()
  local weeks = TGC.WindowWeeks and TGC.WindowWeeks() or 6
  if weeks == 1 then return "No contested items this week." end
  return "No contested items in the last " .. weeks .. " weeks."
end

local function WhenText(item, weekNow)
  if item.thisWeek or item.week == weekNow then return "this week" end
  local ago = (tonumber(weekNow) or 0) - (tonumber(item.week) or 0)
  if ago == 1 then return "last week" end
  if ago > 1 then return ago .. " weeks ago" end
  return "earlier"
end

function UI.PaintScoreRow(row, data, index, selected)
  if selected then
    row.bg:SetColorTexture(0.45, 0.32, 0.08, 0.92)
  elseif index % 2 == 0 then
    row.bg:SetColorTexture(0.16, 0.13, 0.1, 0.88)
  else
    row.bg:SetColorTexture(0.07, 0.06, 0.05, 0.72)
  end
  local r, g, b = UI.ClassColor(data.class)
  row.name:SetText(data.name or "")
  row.name:SetTextColor(r, g, b)
  local rank = data.rank
  if not rank or rank == "" then rank = TGC.StatusName(data.status) end
  row.status:SetText(rank)
  local sr, sg, sb = UI.StatusColor(rank == "PUG" and "pug" or data.status)
  row.status:SetTextColor(sr, sg, sb)
  row.tier:SetText(TGC.FormatScore(data.tierScore))
  row.piece:SetText(TGC.FormatScore(data.otherScore))
  row.os:SetText(TGC.FormatScore(data.osScore))
end

local function AwardedText(item, weekNow)
  local when = item and item.when
  if type(when) ~= "string" or when == "" then
    when = TGC.FormatWhen and TGC.FormatWhen(item and item.t) or ""
  end
  if when ~= "" then return when end
  return WhenText(item or {}, weekNow)
end

function UI.EnsureScoreRow(frame, index)
  local row = frame.rows[index]
  if row then return row end
  row = CreateFrame("Button", nil, frame.list)
  row:SetHeight(22)
  row:SetPoint("TOPLEFT", frame.list, "TOPLEFT", 0, -((index - 1) * 22))
  row:SetPoint("TOPRIGHT", frame.list, "TOPRIGHT", 0, -((index - 1) * 22))
  local bg = row:CreateTexture(nil, "BACKGROUND")
  bg:SetAllPoints()
  row.bg = bg
  local highlight = row:CreateTexture(nil, "HIGHLIGHT")
  highlight:SetAllPoints()
  highlight:SetColorTexture(1, 0.9, 0.6, 0.08)
  for _, col in ipairs(COL) do
    local text = row:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    text:SetPoint("LEFT", col.x, 0)
    text:SetWidth(col.width)
    text:SetJustifyH(col.justify)
    text:SetWordWrap(false)
    row[col.key] = text
  end
  row.tier:SetTextColor(0.95, 0.9, 0.75)
  row.piece:SetTextColor(0.95, 0.9, 0.75)
  row.os:SetTextColor(0.95, 0.9, 0.75)
  row:SetScript("OnClick", function(self)
    frame.selectedKey = self.playerKey
    UI.ShowHistory(self.playerKey)
    UI.Refresh()
  end)
  frame.rows[index] = row
  return row
end

function UI.EnsureScores()
  if UI.scores then return UI.scores end
  local frame = CreateFrame("Frame", "TGCWeightedScores", UIParent, "BackdropTemplate")
  frame:SetSize(560, 480)
  frame:SetPoint("CENTER")
  frame:SetFrameStrata("HIGH")
  frame:SetMovable(true)
  frame:EnableMouse(true)
  frame:SetClampedToScreen(true)
  frame:RegisterForDrag("LeftButton")
  frame:SetScript("OnDragStart", frame.StartMoving)
  frame:SetScript("OnDragStop", frame.StopMovingOrSizing)
  Backdrop(frame)
  frame:Hide()
  tinsert(UISpecialFrames, "TGCWeightedScores")
  frame.rows = {}

  Title(frame, "Weighted loot")
  local close = Button(frame, "Close", 70)
  close:SetPoint("TOPRIGHT", -12, -12)
  close:SetScript("OnClick", function() frame:Hide() end)

  local status = frame:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
  status:SetPoint("TOPLEFT", 16, -40)
  status:SetPoint("RIGHT", frame, "RIGHT", -16, 0)
  status:SetJustifyH("LEFT")
  status:SetWordWrap(true)
  status:SetHeight(32)
  frame.status = status

  local attendance = Button(frame, "Attendance", 110)
  attendance:SetPoint("TOPLEFT", 16, -76)
  attendance:SetScript("OnClick", function()
    if TGC.RecordAttendance then TGC.RecordAttendance() end
  end)
  local history = Button(frame, "History", 90)
  history:SetPoint("LEFT", attendance, "RIGHT", 8, 0)
  history:SetScript("OnClick", function() UI.ShowAttendanceHistory() end)
  history:SetScript("OnEnter", function(self)
    GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
    GameTooltip:SetText("Lockouts for this raid group, and who attended each week.", nil, nil, nil, nil, true)
    GameTooltip:Show()
  end)
  history:SetScript("OnLeave", function() GameTooltip:Hide() end)

  local header = CreateFrame("Frame", nil, frame)
  header:SetPoint("TOPLEFT", 12, -108)
  header:SetSize(490, 18)
  for _, col in ipairs(COL) do
    local label = header:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
    label:SetPoint("LEFT", col.x, 0)
    label:SetWidth(col.width)
    label:SetJustifyH(col.justify)
    label:SetText(col.text)
    label:SetTextColor(0.9, 0.76, 0.42)
  end
  local rule = header:CreateTexture(nil, "ARTWORK")
  rule:SetPoint("BOTTOMLEFT", 4, -2)
  rule:SetPoint("BOTTOMRIGHT", -4, -2)
  rule:SetHeight(1)
  rule:SetColorTexture(0.7, 0.55, 0.28, 0.45)

  local scroll = CreateFrame("ScrollFrame", "TGCWeightedScoreScroll", frame, "UIPanelScrollFrameTemplate")
  scroll:SetPoint("TOPLEFT", 12, -128)
  scroll:SetPoint("BOTTOMRIGHT", -30, 16)
  local list = CreateFrame("Frame", nil, scroll)
  list:SetWidth(490)
  list:SetHeight(22)
  scroll:SetScrollChild(list)
  frame.list = list

  local empty = list:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
  empty:SetPoint("TOPLEFT", 8, -6)
  empty:SetText("No raiders in the record yet.")
  empty:SetTextColor(0.72, 0.66, 0.54)
  empty:Hide()
  frame.empty = empty

  UI.scores = frame
  return frame
end

function UI.Refresh()
  local frame = UI.scores
  if frame and frame:IsShown() then
    frame.status:SetText(UI.StatusLine())
    local rows = TGC.RosterRows and TGC.RosterRows() or {}
    local stillThere = false
    for index, data in ipairs(rows) do
      local row = UI.EnsureScoreRow(frame, index)
      row.playerKey = data.key
      row:Show()
      if data.key == frame.selectedKey then stillThere = true end
      UI.PaintScoreRow(row, data, index, data.key == frame.selectedKey)
    end
    for index = #rows + 1, #frame.rows do
      frame.rows[index]:Hide()
    end
    frame.list:SetHeight(math.max(22, #rows * 22))
    if #rows == 0 then frame.empty:Show() else frame.empty:Hide() end
    if frame.selectedKey and not stillThere then frame.selectedKey = nil end
  end
  if UI.RefreshHistory then UI.RefreshHistory() end
  if UI.RefreshAttendanceHistory then UI.RefreshAttendanceHistory() end
end

function UI.Toggle()
  local frame = UI.EnsureScores()
  if frame:IsShown() then
    frame:Hide()
    return
  end
  frame:Show()
  UI.Refresh()
end

function UI.Show()
  local frame = UI.EnsureScores()
  frame:Show()
  UI.Refresh()
end

function UI.PaintAddKind(frame)
  local kind = frame.addKind or "piece"
  if frame.kindPiece then frame.kindPiece:SetChecked(kind == "piece") end
  if frame.kindTier then frame.kindTier:SetChecked(kind == "tier") end
  if frame.kindOS then frame.kindOS:SetChecked(kind == "os") end
end

local function KindRadio(parent, name, text, kind)
  local button = CreateFrame("CheckButton", name, parent, "UIRadioButtonTemplate")
  local label = button.Text or _G[name .. "Text"]
  if label then label:SetText(text) end
  button:SetHitRectInsets(0, -(#text * 7 + 4), 0, 0)
  button:SetScript("OnClick", function()
    parent.addKind = kind
    UI.PaintAddKind(parent)
  end)
  return button
end

function UI.UseItemLink(link)
  local frame = UI.history
  if not frame or not frame:IsShown() or not frame.itemBox then return end
  if type(link) ~= "string" or link == "" or not TGC.ItemID(link) then return end
  local name = TGC.ItemNameFromLink(link)
  local id = TGC.ItemID(link)
  if name == "" and id then
    local resolved
    if C_Item and C_Item.GetItemInfo then
      local ok, info = pcall(C_Item.GetItemInfo, id)
      if ok and type(info) == "string" then resolved = info end
    end
    if not resolved and GetItemInfo then
      local ok, info = pcall(GetItemInfo, id)
      if ok and type(info) == "string" then resolved = info end
    end
    if type(resolved) == "string" then name = resolved end
  end
  if name == "" then name = "item " .. tostring(id) end
  frame.itemID = id
  frame.itemLink = link
  frame.itemName = name
  frame.itemBox:SetText(name)
  frame.itemBox:ClearFocus()
end

function UI.SubmitHistoryItem(frame)
  frame = frame or UI.history
  if not frame or not frame.playerName then return end
  local text = frame.itemBox and frame.itemBox:GetText() or ""
  local payload = text
  if frame.itemLink and text == frame.itemName then payload = frame.itemLink end
  if TGC.AddPlayerItem and TGC.AddPlayerItem(frame.playerName, frame.playerClass, payload, frame.addKind) then
    frame.itemLink = nil
    frame.itemID = nil
    frame.itemName = nil
    frame.itemBox:SetText("")
    frame.itemBox:ClearFocus()
  end
end

function UI.ConfirmRemove(name, n, itemName)
  if not name or not n then return end
  local item = type(itemName) == "string" and itemName ~= "" and itemName or "this item"
  local question = string.format("Remove %s from %s?", item, name)
  local function yes()
    if TGC.VoidWin and TGC.VoidWin(name, n, "Removed from the player window") then
      TGC.Print("Removed the item. Scores updated.")
    end
  end
  local GL = TGC.Gargul and TGC.Gargul()
  local popup = GL and GL.Interface and GL.Interface.Dialogs and GL.Interface.Dialogs.PopupDialog
  if popup and popup.open then
    popup:open({ question = question, OnYes = yes })
    return
  end
  if StaticPopupDialogs and StaticPopup_Show then
    StaticPopupDialogs.TGC_WEIGHTED_REMOVE = {
      text = question,
      button1 = "Remove",
      button2 = "Cancel",
      OnAccept = yes,
      timeout = 0,
      whileDead = true,
      hideOnEscape = true,
      preferredIndex = 3,
    }
    StaticPopup_Show("TGC_WEIGHTED_REMOVE")
  end
end

function UI.EnsureHistoryRow(frame, index)
  local row = frame.rows[index]
  if row then return row end
  row = CreateFrame("Frame", nil, frame.list)
  row:SetHeight(HISTORY_ROW)
  row:SetPoint("TOPLEFT", frame.list, "TOPLEFT", 0, -((index - 1) * HISTORY_ROW))
  row:SetPoint("TOPRIGHT", frame.list, "TOPRIGHT", 0, -((index - 1) * HISTORY_ROW))
  local bg = row:CreateTexture(nil, "BACKGROUND")
  bg:SetAllPoints()
  row.bg = bg
  for _, col in ipairs(HIST) do
    local text = row:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    text:SetPoint("LEFT", col.x, 0)
    text:SetWidth(col.width)
    text:SetJustifyH(col.justify)
    text:SetWordWrap(false)
    row[col.key] = text
  end
  row.kind:SetTextColor(0.9, 0.78, 0.45)
  row.when:SetTextColor(0.78, 0.74, 0.64)
  local remove = Button(row, "Remove", 64)
  remove:SetPoint("RIGHT", -2, 0)
  remove:SetScript("OnClick", function(self)
    local parent = self:GetParent()
    local itemName = parent.item and parent.item:GetText() or ""
    UI.ConfirmRemove(parent.playerName, parent.winN, itemName)
  end)
  row.remove = remove
  frame.rows[index] = row
  return row
end

function UI.EnsureHistory()
  if UI.history then return UI.history end
  local frame = CreateFrame("Frame", "TGCWeightedHistory", UIParent, "BackdropTemplate")
  frame:SetSize(560, 460)
  frame.addKind = "piece"
  frame:SetPoint("CENTER", 280, 0)
  frame:SetFrameStrata("DIALOG")
  frame:SetMovable(true)
  frame:EnableMouse(true)
  frame:SetClampedToScreen(true)
  frame:RegisterForDrag("LeftButton")
  frame:SetScript("OnDragStart", frame.StartMoving)
  frame:SetScript("OnDragStop", frame.StopMovingOrSizing)
  Backdrop(frame)
  frame:Hide()
  tinsert(UISpecialFrames, "TGCWeightedHistory")
  frame.rows = {}

  local title = frame:CreateFontString(nil, "OVERLAY", "GameFontNormalLarge")
  title:SetPoint("TOPLEFT", 16, -14)
  title:SetPoint("RIGHT", frame, "RIGHT", -90, 0)
  title:SetJustifyH("LEFT")
  title:SetWordWrap(false)
  title:SetText("Score history")
  frame.title = title

  local close = Button(frame, "Close", 70)
  close:SetPoint("TOPRIGHT", -12, -12)
  close:SetScript("OnClick", function() frame:Hide() end)

  local summary = frame:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
  summary:SetPoint("TOPLEFT", 16, -40)
  summary:SetPoint("RIGHT", frame, "RIGHT", -16, 0)
  summary:SetJustifyH("LEFT")
  summary:SetWordWrap(true)
  summary:SetHeight(32)
  frame.summary = summary

  local header = CreateFrame("Frame", nil, frame)
  header:SetPoint("TOPLEFT", 12, -78)
  header:SetSize(510, 18)
  for _, col in ipairs(HIST) do
    local label = header:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
    label:SetPoint("LEFT", col.x, 0)
    label:SetWidth(col.width)
    label:SetJustifyH(col.justify)
    label:SetText(col.text)
    label:SetTextColor(0.9, 0.76, 0.42)
  end
  local rule = header:CreateTexture(nil, "ARTWORK")
  rule:SetPoint("BOTTOMLEFT", 4, -2)
  rule:SetPoint("BOTTOMRIGHT", -4, -2)
  rule:SetHeight(1)
  rule:SetColorTexture(0.7, 0.55, 0.28, 0.45)

  local scroll = CreateFrame("ScrollFrame", "TGCWeightedHistoryScroll", frame, "UIPanelScrollFrameTemplate")
  scroll:SetPoint("TOPLEFT", 12, -98)
  scroll:SetPoint("BOTTOMRIGHT", -30, 46)
  local list = CreateFrame("Frame", nil, scroll)
  list:SetWidth(510)
  list:SetHeight(HISTORY_ROW)
  scroll:SetScrollChild(list)
  frame.list = list

  local empty = list:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
  empty:SetPoint("TOPLEFT", 8, -6)
  empty:SetWidth(440)
  empty:SetJustifyH("LEFT")
  empty:SetText(HistoryEmpty())
  empty:SetTextColor(0.72, 0.66, 0.54)
  empty:Hide()
  frame.empty = empty

  local box = CreateFrame("EditBox", nil, frame, "InputBoxTemplate")
  box:SetSize(200, 20)
  box:SetPoint("BOTTOMLEFT", 22, 14)
  box:SetAutoFocus(false)
  box:SetMaxLetters(80)
  box:SetScript("OnEnterPressed", function(self)
    UI.SubmitHistoryItem(self:GetParent())
  end)
  box:SetScript("OnEscapePressed", function(self) self:ClearFocus() end)
  box:SetScript("OnTextChanged", function(self)
    local parent = self:GetParent()
    if parent.itemName and self:GetText() ~= parent.itemName then
      parent.itemLink = nil
      parent.itemID = nil
      parent.itemName = nil
    end
  end)
  box:SetScript("OnEnter", function(self)
    GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
    GameTooltip:SetText("Ctrl-click an item to put it here.", nil, nil, nil, nil, true)
    GameTooltip:Show()
  end)
  box:SetScript("OnLeave", function() GameTooltip:Hide() end)
  frame.itemBox = box
  if hooksecurefunc and type(HandleModifiedItemClick) == "function" and not UI.itemClickHooked then
    UI.itemClickHooked = true
    hooksecurefunc("HandleModifiedItemClick", function(link)
      if IsControlKeyDown and IsControlKeyDown() then UI.UseItemLink(link) end
    end)
  end

  local function radioLabel(button, name)
    return button.Text or _G[name .. "Text"] or button
  end
  frame.kindPiece = KindRadio(frame, "TGCWeightedHistoryKindPiece", "Piece", "piece")
  frame.kindPiece:SetPoint("LEFT", box, "RIGHT", 12, 0)
  frame.kindTier = KindRadio(frame, "TGCWeightedHistoryKindTier", "Tier", "tier")
  frame.kindTier:SetPoint("LEFT", radioLabel(frame.kindPiece, "TGCWeightedHistoryKindPiece"), "RIGHT", 10, 0)
  frame.kindOS = KindRadio(frame, "TGCWeightedHistoryKindOS", "OS", "os")
  frame.kindOS:SetPoint("LEFT", radioLabel(frame.kindTier, "TGCWeightedHistoryKindTier"), "RIGHT", 10, 0)
  local add = Button(frame, "Add", 58)
  add:SetPoint("LEFT", radioLabel(frame.kindOS, "TGCWeightedHistoryKindOS"), "RIGHT", 12, 0)
  add:SetScript("OnClick", function() UI.SubmitHistoryItem(frame) end)
  add:SetScript("OnEnter", function(self)
    GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
    GameTooltip:SetText("Adds a contested win for this week. The score updates immediately.", nil, nil, nil, nil, true)
    GameTooltip:Show()
  end)
  add:SetScript("OnLeave", function() GameTooltip:Hide() end)
  frame.add = add
  UI.PaintAddKind(frame)

  UI.history = frame
  return frame
end

function UI.HideHistory()
  if UI.history then UI.history:Hide() end
end

function UI.ShowHistory(key)
  local frame = UI.EnsureHistory()
  frame.playerKey = key
  local row = nil
  for _, data in ipairs(TGC.RosterRows and TGC.RosterRows() or {}) do
    if data.key == key then
      row = data
      break
    end
  end
  local history = row and TGC.ScoreHistory and TGC.ScoreHistory(row.key) or {}
  local weekNow = TGC.CurrentWeek and TGC.CurrentWeek() or 0
  if not row then
    frame.title:SetText("Score history")
    frame.title:SetTextColor(0.9, 0.78, 0.45)
    frame.summary:SetText("That player is not in the record.")
  else
    local r, g, b = UI.ClassColor(row.class)
    frame.title:SetText(row.name or "Score history")
    frame.title:SetTextColor(r, g, b)
    frame.summary:SetText(string.format("Tier %s    Piece %s    OS %s\nThis week: %d tier, %d piece, %d off spec",
      TGC.FormatScore(row.tierScore), TGC.FormatScore(row.otherScore), TGC.FormatScore(row.osScore),
      row.tierCurrent or 0, row.otherCurrent or 0, row.osCurrent or 0))
  end
  frame.playerName = row and row.name or nil
  frame.playerClass = row and row.class or ""
  if frame.add then frame.add:SetEnabled(row and true or false) end
  for index, item in ipairs(history) do
    local line = UI.EnsureHistoryRow(frame, index)
    line.winN = item.n
    line.playerName = row and row.name or nil
    line:Show()
    if index % 2 == 0 then
      line.bg:SetColorTexture(0.16, 0.13, 0.1, 0.88)
    else
      line.bg:SetColorTexture(0.07, 0.06, 0.05, 0.72)
    end
    line.item:SetText(item.itemName or "")
    line.kind:SetText(item.kind or "")
    line.when:SetText(AwardedText(item, weekNow))
  end
  for index = #history + 1, #frame.rows do
    frame.rows[index]:Hide()
  end
  frame.list:SetHeight(math.max(HISTORY_ROW, #history * HISTORY_ROW))
  if #history == 0 then
    frame.empty:SetText(row and HistoryEmpty() or "That player is not in the record.")
    frame.empty:Show()
  else
    frame.empty:Hide()
  end
  frame:Show()
end

function UI.RefreshHistory()
  local frame = UI.history
  if not frame or not frame:IsShown() or not frame.playerKey then return end
  UI.ShowHistory(frame.playerKey)
end

function UI.EnsureAttendance()
  if UI.attendance then return UI.attendance end
  local frame = CreateFrame("Frame", "TGCWeightedAttendance", UIParent, "BackdropTemplate")
  frame:SetSize(440, 460)
  frame:SetPoint("CENTER", 40, 0)
  frame:SetFrameStrata("DIALOG")
  frame:SetMovable(true)
  frame:EnableMouse(true)
  frame:SetClampedToScreen(true)
  frame:RegisterForDrag("LeftButton")
  frame:SetScript("OnDragStart", frame.StartMoving)
  frame:SetScript("OnDragStop", frame.StopMovingOrSizing)
  Backdrop(frame)
  frame:Hide()
  tinsert(UISpecialFrames, "TGCWeightedAttendance")
  Title(frame, "Attendance")

  local hint = frame:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
  hint:SetPoint("TOPLEFT", 16, -40)
  hint:SetPoint("RIGHT", -16, 0)
  hint:SetJustifyH("LEFT")
  hint:SetWordWrap(true)
  hint:SetText("First and last name, as the character is named. Save records who is here this week.")
  frame.hint = hint

  local scroll = CreateFrame("ScrollFrame", nil, frame, "UIPanelScrollFrameTemplate")
  scroll:SetPoint("TOPLEFT", 12, -72)
  scroll:SetPoint("BOTTOMRIGHT", -32, 46)
  local child = CreateFrame("Frame", nil, scroll)
  child:SetSize(380, 40)
  scroll:SetScrollChild(child)
  frame.child = child
  frame.rows = {}

  local save = Button(frame, "Save", 80)
  save:SetPoint("BOTTOMLEFT", 16, 14)
  save:SetScript("OnClick", function() UI.SaveAttendance() end)
  local close = Button(frame, "Close", 70)
  close:SetPoint("LEFT", save, "RIGHT", 8, 0)
  close:SetScript("OnClick", function() frame:Hide() end)
  UI.attendance = frame
  return frame
end

function UI.ShowAttendance()
  local frame = UI.EnsureAttendance()
  local child = frame.child
  for _, row in ipairs(frame.rows) do
    if row.edit then row.edit:Hide() end
  end
  frame.rows = {}
  local draft = TGC.AttendanceDraft and TGC.AttendanceDraft() or {}
  local y = -4
  for index, person in ipairs(draft) do
    local edit = CreateFrame("EditBox", nil, child, "InputBoxTemplate")
    edit:SetSize(250, 20)
    edit:SetPoint("TOPLEFT", 8, y)
    edit:SetAutoFocus(false)
    edit:SetText(person.name ~= "" and person.name or (person.unit or ""))
    local mark = child:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    mark:SetPoint("LEFT", edit, "RIGHT", 8, 0)
    local here = ""
    if person.guild == true then here = "guild"
    elseif person.guild == false then here = "guest" end
    mark:SetText(here)
    frame.rows[index] = { edit = edit, class = person.class, guild = person.guild, mark = mark }
    y = y - 24
  end
  if #draft == 0 then
    local empty = child:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    empty:SetPoint("TOPLEFT", 8, -4)
    empty:SetText("No one is in the group.")
    frame.rows[1] = { mark = empty }
  end
  child:SetHeight(math.max(40, #draft * 24 + 8))
  frame:Show()
end

function UI.SaveAttendance()
  local frame = UI.attendance
  if not frame then return end
  local entries = {}
  for _, row in ipairs(frame.rows) do
    if row.edit then
      entries[#entries + 1] = { name = row.edit:GetText() or "", class = row.class, guild = row.guild }
    end
  end
  if TGC.SaveAttendance then TGC.SaveAttendance(entries) end
  UI.Refresh()
end

local WEEK_ROW = 22
local WHO_ROW = 22
local WEEK_COLS = {
  { key = "when", text = "Lockout", x = 8, width = 220, justify = "LEFT" },
  { key = "ago", text = "", x = 236, width = 140, justify = "LEFT" },
  { key = "count", text = "Here", x = 390, width = 50, justify = "RIGHT" },
}
local WHO_COLS = {
  { key = "name", text = "Name", x = 8, width = 250, justify = "LEFT" },
  { key = "rank", text = "Rank", x = 268, width = 160, justify = "LEFT" },
}

local function WeekAgo(week, weekNow)
  local ago = (tonumber(weekNow) or 0) - (tonumber(week) or 0)
  if ago == 0 then return "this week" end
  if ago == 1 then return "last week" end
  if ago > 1 then return ago .. " weeks ago" end
  return ""
end

function UI.EnsureWeekRow(frame, index)
  local row = frame.weekRows[index]
  if row then return row end
  row = CreateFrame("Button", nil, frame.weekList)
  row:SetHeight(WEEK_ROW)
  row:SetPoint("TOPLEFT", frame.weekList, "TOPLEFT", 0, -((index - 1) * WEEK_ROW))
  row:SetPoint("TOPRIGHT", frame.weekList, "TOPRIGHT", 0, -((index - 1) * WEEK_ROW))
  local bg = row:CreateTexture(nil, "BACKGROUND")
  bg:SetAllPoints()
  row.bg = bg
  local highlight = row:CreateTexture(nil, "HIGHLIGHT")
  highlight:SetAllPoints()
  highlight:SetColorTexture(1, 0.9, 0.6, 0.08)
  for _, col in ipairs(WEEK_COLS) do
    local text = row:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    text:SetPoint("LEFT", col.x, 0)
    text:SetWidth(col.width)
    text:SetJustifyH(col.justify)
    text:SetWordWrap(false)
    row[col.key] = text
  end
  row.ago:SetTextColor(0.78, 0.74, 0.64)
  row.count:SetTextColor(0.95, 0.9, 0.75)
  row:SetScript("OnClick", function(self)
    UI.ShowAttendanceHistory(self.week)
  end)
  frame.weekRows[index] = row
  return row
end

function UI.EnsureWhoRow(frame, index)
  local row = frame.whoRows[index]
  if row then return row end
  row = CreateFrame("Frame", nil, frame.whoList)
  row:SetHeight(WHO_ROW)
  row:SetPoint("TOPLEFT", frame.whoList, "TOPLEFT", 0, -((index - 1) * WHO_ROW))
  row:SetPoint("TOPRIGHT", frame.whoList, "TOPRIGHT", 0, -((index - 1) * WHO_ROW))
  local bg = row:CreateTexture(nil, "BACKGROUND")
  bg:SetAllPoints()
  row.bg = bg
  for _, col in ipairs(WHO_COLS) do
    local text = row:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    text:SetPoint("LEFT", col.x, 0)
    text:SetWidth(col.width)
    text:SetJustifyH(col.justify)
    text:SetWordWrap(false)
    row[col.key] = text
  end
  frame.whoRows[index] = row
  return row
end

function UI.EnsureAttendanceHistory()
  if UI.lockouts then return UI.lockouts end
  local frame = CreateFrame("Frame", "TGCWeightedLockouts", UIParent, "BackdropTemplate")
  frame:SetSize(520, 520)
  frame:SetPoint("CENTER", -40, 20)
  frame:SetFrameStrata("DIALOG")
  frame:SetMovable(true)
  frame:EnableMouse(true)
  frame:SetClampedToScreen(true)
  frame:RegisterForDrag("LeftButton")
  frame:SetScript("OnDragStart", frame.StartMoving)
  frame:SetScript("OnDragStop", frame.StopMovingOrSizing)
  Backdrop(frame)
  frame:Hide()
  tinsert(UISpecialFrames, "TGCWeightedLockouts")
  frame.weekRows = {}
  frame.whoRows = {}

  local title = frame:CreateFontString(nil, "OVERLAY", "GameFontNormalLarge")
  title:SetPoint("TOPLEFT", 16, -14)
  title:SetText("Attendance history")
  frame.title = title

  local close = Button(frame, "Close", 70)
  close:SetPoint("TOPRIGHT", -12, -12)
  close:SetScript("OnClick", function() frame:Hide() end)

  local summary = frame:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
  summary:SetPoint("TOPLEFT", 16, -40)
  summary:SetPoint("RIGHT", frame, "RIGHT", -16, 0)
  summary:SetJustifyH("LEFT")
  summary:SetWordWrap(false)
  frame.summary = summary

  local header = CreateFrame("Frame", nil, frame)
  header:SetPoint("TOPLEFT", 12, -64)
  header:SetSize(470, 18)
  for _, col in ipairs(WEEK_COLS) do
    local label = header:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
    label:SetPoint("LEFT", col.x, 0)
    label:SetWidth(col.width)
    label:SetJustifyH(col.justify)
    label:SetText(col.text)
    label:SetTextColor(0.9, 0.76, 0.42)
  end
  local rule = header:CreateTexture(nil, "ARTWORK")
  rule:SetPoint("BOTTOMLEFT", 4, -2)
  rule:SetPoint("BOTTOMRIGHT", -4, -2)
  rule:SetHeight(1)
  rule:SetColorTexture(0.7, 0.55, 0.28, 0.45)

  local weekScroll = CreateFrame("ScrollFrame", "TGCWeightedLockoutScroll", frame, "UIPanelScrollFrameTemplate")
  weekScroll:SetPoint("TOPLEFT", 12, -84)
  weekScroll:SetPoint("TOPRIGHT", -30, -84)
  weekScroll:SetHeight(148)
  local weekList = CreateFrame("Frame", nil, weekScroll)
  weekList:SetWidth(460)
  weekList:SetHeight(WEEK_ROW)
  weekScroll:SetScrollChild(weekList)
  frame.weekList = weekList

  local empty = weekList:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
  empty:SetPoint("TOPLEFT", 8, -6)
  empty:SetWidth(420)
  empty:SetJustifyH("LEFT")
  empty:SetText("No attendance is recorded for this group.")
  empty:SetTextColor(0.72, 0.66, 0.54)
  empty:Hide()
  frame.empty = empty

  local whoTitle = frame:CreateFontString(nil, "OVERLAY", "GameFontNormal")
  whoTitle:SetPoint("TOPLEFT", 16, -242)
  whoTitle:SetPoint("RIGHT", frame, "RIGHT", -16, 0)
  whoTitle:SetJustifyH("LEFT")
  whoTitle:SetText("Select a week")
  frame.whoTitle = whoTitle

  local whoHeader = CreateFrame("Frame", nil, frame)
  whoHeader:SetPoint("TOPLEFT", 12, -262)
  whoHeader:SetSize(470, 18)
  for _, col in ipairs(WHO_COLS) do
    local label = whoHeader:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
    label:SetPoint("LEFT", col.x, 0)
    label:SetWidth(col.width)
    label:SetJustifyH(col.justify)
    label:SetText(col.text)
    label:SetTextColor(0.9, 0.76, 0.42)
  end
  frame.whoHeader = whoHeader

  local whoScroll = CreateFrame("ScrollFrame", "TGCWeightedLockoutWhoScroll", frame, "UIPanelScrollFrameTemplate")
  whoScroll:SetPoint("TOPLEFT", 12, -282)
  whoScroll:SetPoint("BOTTOMRIGHT", -30, 16)
  local whoList = CreateFrame("Frame", nil, whoScroll)
  whoList:SetWidth(460)
  whoList:SetHeight(WHO_ROW)
  whoScroll:SetScrollChild(whoList)
  frame.whoList = whoList

  local nobody = whoList:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
  nobody:SetPoint("TOPLEFT", 8, -6)
  nobody:SetText("Nobody was recorded this week.")
  nobody:SetTextColor(0.72, 0.66, 0.54)
  nobody:Hide()
  frame.nobody = nobody

  UI.lockouts = frame
  return frame
end

function UI.HideAttendanceHistory()
  if UI.lockouts then UI.lockouts:Hide() end
end

function UI.ShowAttendanceHistory(week)
  local frame = UI.EnsureAttendanceHistory()
  local group = TGC.ActiveGroup and TGC.ActiveGroup() or "default"
  local weeks = TGC.AttendanceWeeks and TGC.AttendanceWeeks() or {}
  local weekNow = TGC.CurrentWeek and TGC.CurrentWeek() or 0
  local chosen = tonumber(week) or frame.week
  local picked = nil
  for _, row in ipairs(weeks) do
    if row.week == chosen then
      picked = row
      break
    end
  end
  if not picked then picked = weeks[1] end
  frame.week = picked and picked.week or nil
  local where = group == "default" and "Group default." or ("Group " .. group .. ".")
  frame.summary:SetText(where .. " Click a week to see who attended.")

  for index, item in ipairs(weeks) do
    local line = UI.EnsureWeekRow(frame, index)
    line.week = item.week
    line:Show()
    local selected = picked and item.week == picked.week
    if selected then
      line.bg:SetColorTexture(0.45, 0.32, 0.08, 0.92)
    elseif index % 2 == 0 then
      line.bg:SetColorTexture(0.16, 0.13, 0.1, 0.88)
    else
      line.bg:SetColorTexture(0.07, 0.06, 0.05, 0.72)
    end
    local when = item.when
    if not when or when == "" then when = item.id or "" end
    line.when:SetText(when)
    line.when:SetTextColor(selected and 1 or 0.95, selected and 0.92 or 0.9, 0.75)
    line.ago:SetText(WeekAgo(item.week, weekNow))
    line.count:SetText(tostring(item.count or 0))
  end
  for index = #weeks + 1, #frame.weekRows do
    frame.weekRows[index]:Hide()
  end
  frame.weekList:SetHeight(math.max(WEEK_ROW, #weeks * WEEK_ROW))
  if #weeks == 0 then frame.empty:Show() else frame.empty:Hide() end

  local people = picked and TGC.WeekAttendees and TGC.WeekAttendees(picked.week) or {}
  if not picked then
    frame.whoTitle:SetText("No lockouts yet")
  else
    local label = picked.when
    if not label or label == "" then label = picked.id or "This week" end
    local noun = #people == 1 and "person" or "people"
    frame.whoTitle:SetText(string.format("%s  ·  %d %s", label, #people, noun))
  end
  for index, person in ipairs(people) do
    local line = UI.EnsureWhoRow(frame, index)
    line:Show()
    if index % 2 == 0 then
      line.bg:SetColorTexture(0.16, 0.13, 0.1, 0.88)
    else
      line.bg:SetColorTexture(0.07, 0.06, 0.05, 0.72)
    end
    local r, g, b = UI.ClassColor(person.class)
    line.name:SetText(person.name or "")
    line.name:SetTextColor(r, g, b)
    local rank = person.rank or ""
    line.rank:SetText(rank)
    local sr, sg, sb = UI.StatusColor(rank == "PUG" and "pug" or "established")
    if rank == "" then sr, sg, sb = 0.72, 0.66, 0.54 end
    line.rank:SetTextColor(sr, sg, sb)
  end
  for index = #people + 1, #frame.whoRows do
    frame.whoRows[index]:Hide()
  end
  frame.whoList:SetHeight(math.max(WHO_ROW, #people * WHO_ROW))
  if picked and #people == 0 then frame.nobody:Show() else frame.nobody:Hide() end
  frame:Show()
end

function UI.RefreshAttendanceHistory()
  local frame = UI.lockouts
  if not frame or not frame:IsShown() then return end
  UI.ShowAttendanceHistory(frame.week)
end
