-- Gargul module. Gargul runs rolls, awards, and trades. This file orders those rolls
-- by the 6-week weighted score and writes contested wins into the guild record.
local _, TGC = ...

TGC.scoreText = {}

function TGC.WeightedEnabled()
  local ui = TGC.saved and TGC.saved.ui
  if not ui or ui.enabled == nil then return true end
  return ui.enabled and true or false
end

function TGC.RefreshGargulRolls()
  local GL = TGC.Gargul()
  if not GL or not GL.RollOff or type(GL.RollOff.refreshRollsTable) ~= "function" then return end
  local widget = GL.Interface and GL.Interface.get and GL.Interface:get(GL.MasterLooterUI, "Table.Players")
  if widget and widget.SetDisplayCols and GL.MasterLooterUI.tableColumns then
    pcall(function() widget:SetDisplayCols(GL.MasterLooterUI:tableColumns()) end)
  end
  pcall(function() GL.RollOff:refreshRollsTable() end)
end

function TGC.SetWeightedEnabled(on)
  if not TGC.saved then return end
  TGC.saved.ui = TGC.saved.ui or {}
  TGC.saved.ui.enabled = on and true or false
  TGC.Print("Weighted loot is " .. (on and "on." or "off."))
  if TGC.UI and TGC.UI.Refresh then TGC.UI.Refresh() end
  TGC.RefreshGargulRolls()
end

function TGC.Gargul()
  local GL = _G.Gargul
  if type(GL) ~= "table" or type(GL.RollOff) ~= "table" then return nil end
  return GL
end

function TGC.GargulName(name)
  local GL = TGC.Gargul()
  if GL and type(GL.stripRealm) == "function" then
    local stripped = GL:stripRealm(name)
    if type(stripped) == "string" and stripped ~= "" then return stripped end
  end
  return TGC.ShortName(tostring(name or ""))
end

function TGC.GargulRollChoice(classification)
  local GL = TGC.Gargul()
  if not GL or type(classification) ~= "string" or classification == "" then return nil end
  for _, bracket in pairs(GL.Settings:get("RollTracking.Brackets") or {}) do
    if type(bracket) == "table" and GL:iEquals(tostring(bracket[1] or ""), classification) then
      if bracket[5] then return "OS" end
      return "MS"
    end
  end
end

function TGC.ItemIsTier(itemID)
  itemID = tonumber(itemID)
  if not itemID or not TGC.db or type(TGC.db.tierItems) ~= "table" then return false end
  return TGC.db.tierItems[itemID] and true or false
end

function TGC.CurrentRollItemID()
  local GL = TGC.Gargul()
  if not GL then return nil end
  local edit = GL.Interface:get(GL.MasterLooterUI, "EditBox.Item")
  local text = edit and edit.GetText and edit:GetText() or ""
  local id = TGC.ItemID(text)
  if id then return id end
  local roll = GL.RollOff and GL.RollOff.CurrentRollOff
  return roll and tonumber(roll.itemID) or nil
end

function TGC.ToggleTierItem(force)
  local id = TGC.CurrentRollItemID()
  if not id then
    TGC.Print("Link an item in Gargul's roll window first.")
    return false
  end
  local have = TGC.ItemIsTier(id)
  local on = force
  if on == nil then on = not have end
  on = on and true or false
  if have == on then
    TGC.SyncTierBox()
    return true
  end
  local worked = TGC.Mutate(string.format("T|%d|%s", id, on and "1" or "0"))
  TGC.SyncTierBox()
  if worked then
    local GL = TGC.Gargul()
    local link = GL and GL.Interface:get(GL.MasterLooterUI, "EditBox.Item")
    local name = link and link.GetText and TGC.ItemNameFromLink(link:GetText()) or tostring(id)
    if name == "" then name = tostring(id) end
    TGC.Print(name .. (on and " counts as a tier token." or " counts as a normal main-spec piece."))
  end
  return worked
end

function TGC.PrepareWeighted(entries)
  if type(entries) ~= "table" or not TGC.db then return nil end
  local GL = TGC.Gargul()
  if not GL or not GL.RollOff or type(GL.RollOff.CurrentRollOff) ~= "table" then return nil end
  local best = {}
  for _, roll in ipairs(GL.RollOff.CurrentRollOff.Rolls or {}) do
    local choice = TGC.GargulRollChoice(roll.classification)
    local name = TGC.GargulName(roll.player)
    local key = TGC.Key(name)
    if choice and key then
      local amount = tonumber(roll.amount) or 0
      -- The first roll stands. A later roll from the same player is ignored.
      if not best[key] then
        best[key] = { key = key, name = name, class = roll.class, choice = choice, roll = amount }
      end
    end
  end
  local responses = {}
  for _, response in pairs(best) do responses[#responses + 1] = response end
  local tier = TGC.ItemIsTier(GL.RollOff.CurrentRollOff.itemID)
  local lockId = TGC.CurrentLockout().id
  local result = TGC.Evaluate(responses, TGC.db.players, TGC.CurrentWeek(), tier, lockId, function(key, player)
    return TGC.PlayerIsGuild(key, player)
  end, TGC.ActiveGroup())
  local byId = {}
  for _, row in ipairs(result.rows or {}) do
    if row.key and row.choice then byId[row.key .. "\0" .. row.choice] = row end
  end
  local prepared = {}
  for _, entry in ipairs(entries) do
    local choice = TGC.GargulRollChoice(entry.classification)
    local key = TGC.Key(TGC.GargulName(entry.player))
    local row = key and choice and byId[key .. "\0" .. choice]
    local item = { entry = entry, priority = TGC.WeightedSortPriority(choice, row and row.score or 0) }
    if row and row.score ~= nil and choice then
      item.score = row.score
      item.text = TGC.FormatScore(row.score)
      item.note = "|cffe0b060" .. (row.statusLetter or "") .. "|r"
    end
    prepared[#prepared + 1] = item
  end
  return prepared
end

function TGC.ApplyWeightedOrder(entries)
  local prepared = TGC.PrepareWeighted(entries)
  if not prepared then return end
  TGC.scoreText = {}
  for _, item in ipairs(prepared) do
    item.entry.sortPriority = item.priority
    item.entry.plusOnesRaw = 0
    item.entry.tgcText = item.text
    item.entry.tgcScore = item.score
    if item.note then
      item.entry.rollNotes = item.entry.rollNotes or {}
      table.insert(item.entry.rollNotes, 1, item.note)
    end
    if item.text and item.entry.displayName then
      TGC.scoreText[item.entry.displayName] = item.text
    end
  end
  table.sort(entries, function(a, b)
    if (a.sortPriority or 0) ~= (b.sortPriority or 0) then
      return (a.sortPriority or 0) < (b.sortPriority or 0)
    end
    if (a.amount or 0) ~= (b.amount or 0) then
      return (a.amount or 0) > (b.amount or 0)
    end
    return (a.displayName or "") < (b.displayName or "")
  end)
end

function TGC.PaintScoreColumn()
  local GL = TGC.Gargul()
  if not GL then return end
  local widget = GL.Interface:get(GL.MasterLooterUI, "Table.Players")
  local st = widget and (widget.st or widget)
  if not st or type(st.data) ~= "table" then return end
  local changed = false
  for _, row in ipairs(st.data) do
    local name = row.cols and row.cols[1] and row.cols[1].value
    local text = name and TGC.scoreText[name]
    if text and row.cols[3] then
      row.cols[3].value = text
      changed = true
    end
  end
  if changed and st.Refresh then st:Refresh() end
end

function TGC.PaintRollerRow(row, entry)
  if row and row.PlusOneText and entry and entry.tgcText then
    row.PlusOneText:SetText(entry.tgcText)
  end
end

local function Listed(rows, key)
  for _, row in ipairs(rows or {}) do
    if row.key == key then return true end
  end
  return false
end

function TGC.AwardedByMe(entry)
  local GL = TGC.Gargul()
  if not GL or not GL.User then return false end
  local by = entry and entry.awardedBy
  if type(by) ~= "string" or by == "" then return true end
  if GL:playerNamesMatch(by, GL.User.fqn) then return true end
  if GL.User.name and GL:playerNamesMatch(by, GL.User.name) then return true end
  return false
end

function TGC.OnGargulAward(entry)
  if not TGC.WeightedEnabled() or type(entry) ~= "table" or not TGC.db then return end
  if entry.isBonusLoot then return end
  if type(entry.GDKPCost) == "number" and entry.GDKPCost > 0 then return end
  if type(entry.Rolls) ~= "table" or #entry.Rolls < 1 then return end
  if not TGC.AwardedByMe(entry) then return end
  local GL = TGC.Gargul()
  if not GL then return end
  local winner = entry.awardedTo
  local de = GL.Exporter and GL.Exporter.disenchantedItemIdentifier
  if type(winner) ~= "string" or winner == "" or winner == de or winner == "||de||" then return end
  if entry.checksum and TGC.saved and TGC.saved.awardLinks and TGC.saved.awardLinks[entry.checksum] then return end

  local name = TGC.GargulName(winner)
  local key = TGC.Key(name)
  if not key then return end
  local lockId = TGC.CurrentLockout().id
  local itemID = tonumber(entry.itemID) or TGC.ItemID(entry.itemLink)
  local best = {}
  local className = ""
  for _, roll in ipairs(entry.Rolls) do
    local choice = TGC.GargulRollChoice(roll.classification)
    local rollName = TGC.GargulName(roll.player)
    local rollKey = TGC.Key(rollName)
    if choice and rollKey then
      local amount = tonumber(roll.amount) or 0
      if not best[rollKey] then
        best[rollKey] = { key = rollKey, name = rollName, class = roll.class, choice = choice, roll = amount }
        if rollKey == key and type(roll.class) == "string" and roll.class ~= "" then
          className = roll.class:upper()
        end
      end
    end
  end
  local responses = {}
  for _, response in pairs(best) do responses[#responses + 1] = response end
  local tierItem = TGC.ItemIsTier(itemID)
  local result = TGC.Evaluate(responses, TGC.db.players, TGC.CurrentWeek(), tierItem, lockId, function(who, player)
    return TGC.PlayerIsGuild(who, player)
  end, TGC.ActiveGroup())
  if result.empty then return end
  local overridden = false
  if result.winner then
    overridden = result.winner.key ~= key
  elseif result.tied then
    overridden = not Listed(result.tied, key)
  end
  local plus = TGC.AwardPlus(result, overridden)
  local spec = "MS"
  if result.priority == "OS" or (entry.OS and result.priority ~= "MS") then spec = "OS" end
  local tier = spec == "MS" and tierItem or false
  local reason = plus and (overridden and "Redirected" or "Contested") or "Free"
  local itemName = TGC.ItemNameFromLink(entry.itemLink or "")
  local line = TGC.AwardLine(name, className, itemID or 0, tier, spec, plus, lockId, reason, itemName)
  if not TGC.Mutate(line) then return end
  local fields = TGC.Split(line, "|")
  local n = tonumber(fields[11]) or 0
  if entry.checksum and n > 0 then
    TGC.saved.awardLinks = TGC.saved.awardLinks or {}
    TGC.saved.awardLinks[entry.checksum] = { name = name, n = n }
  end
  TGC.Print(string.format("%s to %s. %s", itemName ~= "" and itemName or "Item", name, result.banner or reason))
end

function TGC.OnGargulUnaward(entry)
  if not TGC.WeightedEnabled() or type(entry) ~= "table" then return end
  if not TGC.AwardedByMe(entry) then return end
  local link = TGC.saved and TGC.saved.awardLinks and entry.checksum and TGC.saved.awardLinks[entry.checksum]
  if not link then return end
  TGC.saved.awardLinks[entry.checksum] = nil
  TGC.VoidWin(link.name, link.n, "Removed in Gargul")
end

function TGC.SyncTierBox()
  local box = TGC.tierBox
  if not box then return end
  box:SetChecked(TGC.ItemIsTier(TGC.CurrentRollItemID()))
end

function TGC.EnsureTierBox()
  if TGC.tierBox then
    TGC.SyncTierBox()
    return
  end
  local GL = TGC.Gargul()
  if not GL then return end
  local Window = GL.Interface:get(GL.MasterLooterUI, "Window")
  local parent = Window and Window.frame
  if not parent then return end
  local box = CreateFrame("CheckButton", "TGCWeightedTierBox", parent, "UICheckButtonTemplate")
  box:SetSize(24, 24)
  local close = GL.fetchCloseButtonFromAceGUIWidget and GL:fetchCloseButtonFromAceGUIWidget(Window)
  if close then
    box:SetPoint("RIGHT", close, "LEFT", -2, 0)
  else
    box:SetPoint("TOPRIGHT", parent, "TOPRIGHT", -28, -6)
  end
  local label = box:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
  label:SetPoint("RIGHT", box, "LEFT", 2, 0)
  label:SetText("Tier")
  box:SetScript("OnClick", function(self)
    local want = self:GetChecked() and true or false
    if not TGC.ToggleTierItem(want) then self:SetChecked(TGC.ItemIsTier(TGC.CurrentRollItemID())) end
  end)
  box:SetScript("OnEnter", function(self)
    GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
    GameTooltip:SetText("Main-spec tier token. Off spec keeps its own score.", nil, nil, nil, nil, true)
    GameTooltip:Show()
  end)
  box:SetScript("OnLeave", function() GameTooltip:Hide() end)
  TGC.tierBox = box
  TGC.SyncTierBox()
end

function TGC.InjectMasterLooterDialog(dialog)
  local GL = TGC.Gargul()
  local Window = GL and GL.Interface and GL.Interface:get(dialog, "Window")
  local AceGUI = GL and (GL.AceGUI or (LibStub and LibStub("AceGUI-3.0")))
  if not Window or not Window.AddChild or not AceGUI then return end

  Window:SetHeight(230)

  local spacer = AceGUI:Create("SimpleGroup")
  spacer:SetLayout("FILL")
  spacer:SetFullWidth(true)
  spacer:SetHeight(8)
  Window:AddChild(spacer)

  local label = AceGUI:Create("Label")
  label:SetFontObject(GameFontNormal)
  label:SetFullWidth(true)
  label:SetJustifyH("CENTER")
  label:SetText("Weighted loot is on. Lowest score wins.")
  Window:AddChild(label)

  local scores = AceGUI:Create("Button")
  scores:SetText("Scores")
  scores:SetHeight(20)
  scores:SetWidth(90)
  scores:SetCallback("OnClick", function()
    if TGC.UI and TGC.UI.Show then TGC.UI.Show() end
  end)
  Window:AddChild(scores)

  local gap = AceGUI:Create("SimpleGroup")
  gap:SetLayout("FILL")
  gap:SetWidth(12)
  gap:SetHeight(10)
  Window:AddChild(gap)

  local action = AceGUI:Create("Button")
  action:SetText("Take Attendance")
  action:SetHeight(20)
  action:SetWidth(110)
  action:SetCallback("OnClick", function()
    if TGC.RecordAttendance then TGC.RecordAttendance() end
  end)
  Window:AddChild(action)
  TGC.prompted = true
end

function TGC.MaybePromptLockout()
  -- The week is the lockout. It opens on its own Tuesday at 8:00 server.
end

local function PaintAfter(row, entry)
  if TGC.WeightedEnabled() then TGC.PaintRollerRow(row, entry) end
end

function TGC.HookGargul()
  local GL = TGC.Gargul()
  if not GL or TGC.hooked then return TGC.hooked end

  local build = GL.RollOff.buildSortedRollData
  GL.RollOff.buildSortedRollData = function(self)
    local rows = build(self)
    if TGC.WeightedEnabled() then
      local ok, err = pcall(TGC.ApplyWeightedOrder, rows)
      if not ok then TGC.Debug(err) end
    end
    return rows
  end

  local refresh = GL.RollOff.refreshRollsTable
  GL.RollOff.refreshRollsTable = function(self)
    refresh(self)
    if TGC.WeightedEnabled() then
      local ok, err = pcall(TGC.PaintScoreColumn)
      if not ok then TGC.Debug(err) end
    end
  end

  local columns = GL.MasterLooterUI.tableColumns
  GL.MasterLooterUI.tableColumns = function(self)
    local cols = columns(self)
    if TGC.WeightedEnabled() and cols and cols[3] then
      cols[3].name = "Score"
      cols[3].width = 42
      local ascending = GL.Data and GL.Data.Constants and GL.Data.Constants.ScrollingTable and GL.Data.Constants.ScrollingTable.ascending
      if cols[7] and ascending then cols[7].sort = ascending end
      if cols[9] then cols[9].sort = nil end
    end
    return cols
  end

  local fill = GL.RollerUI.fillRollRow
  GL.RollerUI.fillRollRow = function(self, row, entry)
    fill(self, row, entry)
    PaintAfter(row, entry)
  end

  local tracker = GL.RollerUI.refreshRollTracker
  GL.RollerUI.refreshRollTracker = function(self)
    tracker(self)
    if TGC.WeightedEnabled() and self.rollTrackerSortedData and self.RollTrackerTopRow then
      PaintAfter(self.RollTrackerTopRow, self.rollTrackerSortedData[1])
    end
  end

  local draw = GL.MasterLooterUI.draw
  GL.MasterLooterUI.draw = function(self, ...)
    draw(self, ...)
    TGC.EnsureTierBox()
  end

  local pass = GL.MasterLooterUI.passItemLink
  GL.MasterLooterUI.passItemLink = function(self, ...)
    pass(self, ...)
    TGC.SyncTierBox()
  end

  local post = GL.RollOff.postStartMessage
  GL.RollOff.postStartMessage = function(self, itemLink, time, note)
    post(self, itemLink, time, note)
    if not TGC.WeightedEnabled() then return end
    pcall(function()
      local tier = TGC.ItemIsTier(GL:getItemIDFromLink(itemLink))
      GL:sendChatMessage("TGC: lowest score wins. /roll is main spec, /roll 99 is off spec." .. (tier and " Tier token." or ""), "GROUP")
    end)
  end

  GL.Events:register("TGCWeightedAward", "GL.ITEM_AWARDED", function(_, entry)
    local ok, err = pcall(TGC.OnGargulAward, entry)
    if not ok then TGC.Debug(err) end
  end)
  GL.Events:register("TGCWeightedUnaward", "GL.ITEM_UNAWARDED", function(_, entry)
    local ok, err = pcall(TGC.OnGargulUnaward, entry)
    if not ok then TGC.Debug(err) end
  end)
  GL.Events:register("TGCWeightedRollStarted", "GL.ROLLOFF_STARTED", function()
    TGC.SyncTierBox()
  end)

  local Overview = GL.Interface.Settings and GL.Interface.Settings.Overview
  if Overview and type(Overview.Sections) == "table" then
    local exists = false
    local at = #Overview.Sections
    for index, entry in ipairs(Overview.Sections) do
      if type(entry) == "table" and entry[2] == "WeightedLoot" then exists = true end
      if type(entry) == "table" and entry[2] == "PlusOnes" then at = index end
    end
    if not exists then
      table.insert(Overview.Sections, at + 1, { "Weighted loot", "WeightedLoot" })
    end
    Overview.SectionIndexes = nil
  end
  GL.Interface.Settings.WeightedLoot = {
    description = "Contested main-spec items use a weighted score over the last several weeks. Lowest score wins, and /roll breaks a tie. A new member uses the guild average until their own rate is higher. A guest in the roll drops the weekly rate for that item. The score decides the row order while this is on. Attendance and awarded items are kept when the window changes.",
  }
  function GL.Interface.Settings.WeightedLoot:draw(Parent)
    local check = GL.AceGUI:Create("CheckBox")
    check:SetLabel("Order Gargul rolls by weighted score")
    check:SetValue(TGC.WeightedEnabled())
    check:SetFullWidth(true)
    check:SetCallback("OnValueChanged", function(_, _, value)
      TGC.SetWeightedEnabled(value and true or false)
    end)
    Parent:AddChild(check)

    local weeks = GL.AceGUI:Create("EditBox")
    weeks:SetLabel("Weeks in the score (1-104). Press enter to save.")
    weeks:SetText(tostring(TGC.WindowWeeks and TGC.WindowWeeks() or 6))
    weeks:SetMaxLetters(3)
    weeks:SetFullWidth(true)
    weeks:SetCallback("OnEnterPressed", function(widget, _, text)
      widget:ClearFocus()
      if TGC.SaveWindow then TGC.SaveWindow(text) end
      if TGC.WindowWeeks then widget:SetText(tostring(TGC.WindowWeeks())) end
    end)
    Parent:AddChild(weeks)

    if not TGC.IsOfficer() then
      local locked = GL.AceGUI:Create("Label")
      locked:SetFullWidth(true)
      locked:SetText("\nImport and export are for an officer or a higher rank.")
      Parent:AddChild(locked)
    else
      local note = GL.AceGUI:Create("Label")
      note:SetFullWidth(true)
      note:SetText("\nExport fills the box with this loot record. Paste a record and import to replace players, attendance, and awarded items. The guild copy is updated.")
      Parent:AddChild(note)

      local box = GL.AceGUI:Create("MultiLineEditBox")
      if box then
        box:SetLabel("Loot record")
        box:SetFullWidth(true)
        box:SetNumLines(12)
        box:SetMaxLetters(0)
        box:DisableButton(true)
        Parent:AddChild(box)

        local export = GL.AceGUI:Create("Button")
        export:SetText("Export")
        export:SetWidth(120)
        export:SetCallback("OnClick", function()
          local text, why = TGC.ExportRecord()
          if not text then
            if why then TGC.Print(why) end
            return
          end
          box:SetText(text)
          if box.SetFocus then box:SetFocus() end
          if box.HighlightText then box:HighlightText() end
          TGC.Print("The loot record is in the box. Select it and copy.")
        end)
        Parent:AddChild(export)

        local import = GL.AceGUI:Create("Button")
        import:SetText("Import")
        import:SetWidth(120)
        import:SetCallback("OnClick", function()
          local text = box.GetText and box:GetText() or ""
          if text:gsub("%s", "") == "" then
            TGC.Print("Paste a loot record first.")
            return
          end
          local question = "Replace the loot record with this import? Players, attendance, and awarded items are overwritten, then sent to the guild."
          local function yes()
            if TGC.ImportRecord then TGC.ImportRecord(text) end
          end
          local popup = GL.Interface and GL.Interface.Dialogs and GL.Interface.Dialogs.PopupDialog
          if popup and popup.open then
            popup:open({ question = question, OnYes = yes })
            return
          end
          if StaticPopupDialogs and StaticPopup_Show then
            StaticPopupDialogs.TGC_WEIGHTED_IMPORT = {
              text = question, button1 = "Import", button2 = "Cancel", OnAccept = yes,
              timeout = 0, whileDead = true, hideOnEscape = true, preferredIndex = 3,
            }
            StaticPopup_Show("TGC_WEIGHTED_IMPORT")
            return
          end
          TGC.Print("Couldn't ask for confirmation, so nothing was imported.")
        end)
        Parent:AddChild(import)
      end
    end

    local open = GL.AceGUI:Create("Button")
    open:SetText("Open scores")
    open:SetWidth(140)
    open:SetCallback("OnClick", function()
      GL.Settings:close()
      if TGC.UI and TGC.UI.Show then TGC.UI.Show() end
    end)
    Parent:AddChild(open)

    local help = GL.AceGUI:Create("Label")
    help:SetFullWidth(true)
    help:SetText("\n/gl tgc opens scores. /gl tgc weeks 8 sets how far the score looks back. Attendance and items are kept either way. An officer or a higher rank imports and exports the record from this page. /gl tgc attendance reviews names. /gl tgc history lists past lockouts. The lockout is the week from Tuesday at 8:00 server. /gl tgc clear confirm erases the test record. Check Tier on the roll window for a tier token. /roll is main spec and /roll 99 is off spec.")
    Parent:AddChild(help)
  end

  local dialog = GL.Interface and GL.Interface.MasterLooterDialog
  if dialog and type(dialog.draw) == "function" and not dialog.tgcWeighted then
    local drawDialog = dialog.draw
    dialog.draw = function(self, ...)
      local shown = self.isVisible
      drawDialog(self, ...)
      if shown or not self.isVisible or not TGC.WeightedEnabled() then return end
      local ok, err = pcall(TGC.InjectMasterLooterDialog, self)
      if not ok then TGC.Debug(err) end
    end
    dialog.tgcWeighted = true
  end

  if GL.Commands and GL.Commands.Dictionary then
    GL.Commands.Dictionary.tgc = function(...)
      local parts = {}
      for index = 1, select("#", ...) do
        local part = select(index, ...)
        if type(part) == "string" and part ~= "" then parts[#parts + 1] = part end
      end
      TGC.Slash(table.concat(parts, " "))
    end
    if GL.Commands.CommandDescriptions then
      GL.Commands.CommandDescriptions.tgc = "Open TGC weighted loot scores, or run /gl tgc help"
    end
  end

  TGC.hooked = true
  return true
end

function TGC.Slash(text)
  text = (text or ""):gsub("^%s+", ""):gsub("%s+$", "")
  local cmd, rest = text:match("^(%S*)%s*(.*)$")
  cmd = (cmd or ""):lower()
  if cmd == "" or cmd == "show" or cmd == "toggle" then
    if TGC.UI and TGC.UI.Toggle then TGC.UI.Toggle() end
  elseif cmd == "on" then
    TGC.SetWeightedEnabled(true)
  elseif cmd == "off" then
    TGC.SetWeightedEnabled(false)
  elseif cmd == "spec" then
    TGC.DeclareSpec(rest)
  elseif cmd == "lockout" then
    local lock = TGC.CurrentLockout()
    TGC.Print("The lockout is the week, from Tuesday at 8:00 server. This week is " .. lock.id .. ".")
  elseif cmd == "attendance" then
    TGC.RecordAttendance()
  elseif cmd == "history" then
    if TGC.UI and TGC.UI.ShowAttendanceHistory then TGC.UI.ShowAttendanceHistory() end
  elseif cmd == "weeks" then
    local n = tonumber(rest)
    if not n then
      local weeks = TGC.WindowWeeks and TGC.WindowWeeks() or 6
      TGC.Print("The score uses the last " .. weeks .. (weeks == 1 and " week." or " weeks.") .. " /gl tgc weeks 6")
      return
    end
    if TGC.SaveWindow then TGC.SaveWindow(n) end
  elseif cmd == "group" then
    TGC.UseGroup(rest)
  elseif cmd == "push" then
    local ok, why = TGC.CanMutate()
    if not ok then
      TGC.Print(why)
    elseif TGC.Comm and TGC.Comm.SendSnapshot then
      TGC.Comm.SendSnapshot()
      TGC.Print("Sent the loot record.")
    end
  elseif cmd == "pull" then
    TGC.PullSnapshot()
  elseif cmd == "scores" then
    if TGC.UI and TGC.UI.Show then TGC.UI.Show() end
  elseif cmd == "clear" then
    if (rest or ""):lower() ~= "confirm" then
      TGC.Print("This erases players, attendance, and awarded items, then sends the empty record. Settings stay. /gl tgc clear confirm")
      return
    end
    TGC.ClearRecord()
  elseif cmd == "void" then
    local name, n, reason = (rest or ""):match("^(.-)%s+(%d+)%s+(.+)$")
    if not name or name == "" or not reason then
      TGC.Print("Usage: /gl tgc void Name 12 reason")
      return
    end
    TGC.VoidWin(name, tonumber(n), reason)
  elseif cmd == "help" then
    TGC.Print("Lowest score wins. /roll is main spec, /roll 99 is off spec. Gargul awards the item.")
    TGC.Print("/gl tgc — scores. The lockout is the week from Tuesday at 8:00 server. /gl tgc weeks 8 — how far the score looks back. /gl tgc attendance — names. /gl tgc history — past lockouts.")
    TGC.Print("An officer or a higher rank imports and exports the record from Gargul settings, Weighted loot.")
    TGC.Print("/gl tgc group alt — separate sheet. Mark a tier token with the Tier box on the roll window.")
    TGC.Print("/gl tgc void Name 12 reason — exceptional correction. /gl tgc push or pull — sync.")
    TGC.Print("/gl tgc clear confirm — erase players, attendance, and awarded items.")
    TGC.Print("/gl tgc on or off. /gl tgc spec Fury — declare a main spec.")
  else
    TGC.Print("Unknown command. /gl tgc help")
  end
end

local function HelloLoop()
  if TGC.db and TGC.rosterLoaded and TGC.Comm and TGC.Comm.Hello then TGC.Comm.Hello() end
  if C_Timer then C_Timer.After(20, HelloLoop) end
end

local function OnEvent(_, event, ...)
  if event == "ADDON_LOADED" then
    if ... ~= "Gargul_WeightedLoot" then return end
    TGC.InitDB()
    TGC.saved.ui = TGC.saved.ui or {}
    TGC.saved.awardLinks = TGC.saved.awardLinks or {}
    if C_ChatInfo and C_ChatInfo.RegisterAddonMessagePrefix then
      pcall(C_ChatInfo.RegisterAddonMessagePrefix, TGC.PREFIX)
    end
    TGC.HookGargul()
  elseif event == "PLAYER_LOGIN" or event == "PLAYER_ENTERING_WORLD" then
    if not TGC.saved then TGC.InitDB() end
    TGC.BindGuild()
    TGC.RefreshRoster()
    TGC.HookGargul()
    if event == "PLAYER_LOGIN" then
      if TGC.PruneIfStale then TGC.PruneIfStale() end
      if C_Timer then C_Timer.After(3, HelloLoop) end
      if C_Timer then C_Timer.After(4, TGC.MaybePromptLockout) end
      if TGC.saved and TGC.saved.ui and not TGC.saved.ui.welcomed then
        TGC.saved.ui.welcomed = true
        TGC.Print("Weighted loot is running inside Gargul. /gl tgc opens scores.")
      end
    end
  elseif event == "PLAYER_GUILD_UPDATE" then
    TGC.BindGuild()
    TGC.RefreshRoster()
  elseif event == "GUILD_ROSTER_UPDATE" then
    TGC.ReadRoster()
    TGC.BindGuild()
  elseif event == "GROUP_ROSTER_UPDATE" or event == "PARTY_LOOT_METHOD_CHANGED" then
    TGC.MaybePromptLockout()
  elseif event == "CHAT_MSG_ADDON" then
    if TGC.Comm and TGC.Comm.OnMessage then TGC.Comm.OnMessage(...) end
  end
end

if SlashCmdList then
  SLASH_TGCWEIGHTED1 = "/tgcloot"
  SLASH_TGCWEIGHTED2 = "/tgc"
  SlashCmdList.TGCWEIGHTED = function(text) TGC.Slash(text) end
end

if CreateFrame then
  local frame = CreateFrame("Frame")
  frame:RegisterEvent("ADDON_LOADED")
  frame:RegisterEvent("PLAYER_LOGIN")
  frame:RegisterEvent("PLAYER_ENTERING_WORLD")
  frame:RegisterEvent("PLAYER_GUILD_UPDATE")
  frame:RegisterEvent("GUILD_ROSTER_UPDATE")
  frame:RegisterEvent("GROUP_ROSTER_UPDATE")
  frame:RegisterEvent("PARTY_LOOT_METHOD_CHANGED")
  frame:RegisterEvent("CHAT_MSG_ADDON")
  frame:SetScript("OnEvent", OnEvent)
end
