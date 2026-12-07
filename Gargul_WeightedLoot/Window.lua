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

function UI.StatusLine()
  if not TGC.db then return "Loot record is still loading." end
  local lock = TGC.db.lockout
  local open = lock and lock.id ~= "" and (lock.label ~= "" and lock.label or lock.id) or "no lockout"
  local enabled = TGC.WeightedEnabled and TGC.WeightedEnabled() and "on" or "off"
  return string.format("Weighted loot %s. Group %s. Lockout %s. %s",
    enabled, TGC.ActiveGroup and TGC.ActiveGroup() or "default", open, TGC.RoleText and TGC.RoleText() or "")
end

function UI.ScoreLines()
  local lines = {}
  local rows = TGC.RosterRows and TGC.RosterRows() or {}
  if #rows == 0 then
    lines[1] = "No raiders in the record yet."
    return lines
  end
  lines[1] = "Name — status — tier / non-tier / off spec"
  for _, row in ipairs(rows) do
    lines[#lines + 1] = string.format("%s — %s — %s / %s / %s",
      row.name or "",
      TGC.StatusName(row.status),
      TGC.FormatScore(row.tierScore),
      TGC.FormatScore(row.otherScore),
      TGC.FormatScore(row.osScore))
  end
  return lines
end

function UI.EnsureScores()
  if UI.scores then return UI.scores end
  local frame = CreateFrame("Frame", "TGCWeightedScores", UIParent, "BackdropTemplate")
  frame:SetSize(520, 420)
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

  Title(frame, "Weighted loot")
  local close = Button(frame, "Close", 70)
  close:SetPoint("TOPRIGHT", -12, -12)
  close:SetScript("OnClick", function() frame:Hide() end)

  local status = frame:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
  status:SetPoint("TOPLEFT", 16, -40)
  status:SetPoint("RIGHT", frame, "RIGHT", -16, 0)
  status:SetJustifyH("LEFT")
  status:SetWordWrap(true)
  frame.status = status

  local attendance = Button(frame, "Attendance", 100)
  attendance:SetPoint("TOPLEFT", 16, -68)
  attendance:SetScript("OnClick", function()
    if TGC.RecordAttendance then TGC.RecordAttendance() end
  end)
  local lockout = Button(frame, "Start lockout", 110)
  lockout:SetPoint("LEFT", attendance, "RIGHT", 8, 0)
  lockout:SetScript("OnClick", function()
    if TGC.StartLockout then TGC.StartLockout("Raid") end
  end)
  local tier = Button(frame, "Tier token", 100)
  tier:SetPoint("LEFT", lockout, "RIGHT", 8, 0)
  tier:SetScript("OnClick", function()
    if TGC.ToggleTierItem then TGC.ToggleTierItem() end
  end)

  local log = CreateFrame("ScrollingMessageFrame", nil, frame)
  log:SetPoint("TOPLEFT", 16, -100)
  log:SetPoint("BOTTOMRIGHT", -28, 16)
  log:SetFontObject(GameFontHighlightSmall)
  log:SetJustifyH("LEFT")
  log:SetFading(false)
  log:SetMaxLines(200)
  log:EnableMouseWheel(true)
  log:SetScript("OnMouseWheel", function(self, delta)
    if delta > 0 then self:ScrollUp() else self:ScrollDown() end
  end)
  frame.log = log
  UI.scores = frame
  return frame
end

function UI.Refresh()
  local frame = UI.scores
  if not frame or not frame:IsShown() then return end
  frame.status:SetText(UI.StatusLine())
  frame.log:Clear()
  for _, line in ipairs(UI.ScoreLines()) do
    frame.log:AddMessage(line, 0.9, 0.85, 0.7)
  end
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
  hint:SetText("First and last name, as the character is named. Save records who is here for this lockout.")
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
