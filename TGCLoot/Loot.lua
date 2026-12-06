-- Master loot handoff. Forever may expose either the classic loot calls or C_PartyInfo.
local _, TGC = ...

TGC.Loot = TGC.Loot or {}
local Loot = TGC.Loot

Loot.open = false
Loot.slots = {}

local function MasterValue()
  local enum = Enum and Enum.LootMethod
  return enum and (enum.Masterlooter or enum.MasterLooter)
end

function Loot.Method()
  local method, partyID, raidID
  local saw = false
  if C_PartyInfo and C_PartyInfo.GetLootMethod then
    local ok, a, b, c = pcall(C_PartyInfo.GetLootMethod)
    if ok then method, partyID, raidID, saw = a, b, c, true end
  end
  if method == nil and GetLootMethod then
    local ok, a, b, c = pcall(GetLootMethod)
    if ok then method, partyID, raidID, saw = a, b, c, true end
  end
  if not saw or method == nil or TGC.Secret(method) then return nil end
  local master = MasterValue()
  return method == "master" or (master ~= nil and method == master), partyID, raidID
end

function Loot.IsMasterLooter()
  local isMaster, partyID, raidID = Loot.Method()
  if not isMaster then return false end
  if IsMasterLooter then
    local ok, mine = pcall(IsMasterLooter)
    if ok and not TGC.Secret(mine) and mine ~= nil then return mine == true end
  end
  if IsInRaid and IsInRaid() then
    if type(raidID) ~= "number" or TGC.Secret(raidID) then return false end
    local ok, same = pcall(UnitIsUnit, "raid" .. raidID, "player")
    return ok and not TGC.Secret(same) and same == true
  end
  return partyID == 0
end

function Loot.SetMasterLoot()
  local function try(name)
    if type(name) ~= "string" or name == "" then return end
    local master = MasterValue()
    if C_PartyInfo and C_PartyInfo.SetLootMethod and master then
      pcall(C_PartyInfo.SetLootMethod, master, name)
    end
    if SetLootMethod then pcall(SetLootMethod, "master", name) end
  end
  try(UnitName and UnitName("player"))
  local full = TGC.PlayerName()
  if C_Timer then
    C_Timer.After(1, function()
      if Loot.IsMasterLooter() then
        TGC.Print("Master loot is on, with you as the master looter.")
        if TGC.UI and TGC.UI.Refresh then TGC.UI.Refresh() end
        return
      end
      try(full)
    end)
  end
end

local function ItemKey(link)
  local body = type(link) == "string" and link:match("|Hitem:([^|]+)")
  if not body then return nil end
  local fields = {}
  for field in (body .. ":"):gmatch("([^:]*):") do fields[#fields + 1] = field end
  local id = tonumber(fields[1])
  if not id then return nil end
  return id .. ":" .. (tonumber(fields[7]) or 0)
end

function Loot.Scan()
  Loot.slots = {}
  if not Loot.open or not GetNumLootItems or not GetLootSlotLink then return end
  local ok, count = pcall(GetNumLootItems)
  if not ok or type(count) ~= "number" or TGC.Secret(count) then return end
  for slot = 1, count do
    local fine, link = pcall(GetLootSlotLink, slot)
    if fine and type(link) == "string" and not TGC.Secret(link) and link:find("|Hitem:", 1, true) then
      local quality = 0
      if GetLootSlotInfo then
        local infoOk, _, _, _, _, slotQuality = pcall(GetLootSlotInfo, slot)
        if infoOk and type(slotQuality) == "number" and not TGC.Secret(slotQuality) then quality = slotQuality end
      end
      Loot.slots[#Loot.slots + 1] = { slot = slot, link = link, quality = quality, name = TGC.ItemNameFromLink(link) }
    end
  end
end

function Loot.FindSlot(link)
  if not link then return nil end
  local wanted = ItemKey(link)
  local sameId
  for _, slot in ipairs(Loot.slots) do
    if slot.link == link then return slot.slot end
    if not sameId and wanted and ItemKey(slot.link) == wanted then sameId = slot.slot end
  end
  return sameId
end

function Loot.Candidate(slot, name)
  if not GetMasterLootCandidate then return nil, "master loot candidates are unavailable" end
  local wanted = TGC.Key(name)
  if not wanted then return nil, "not eligible for this item" end
  local first = wanted:match("^(%S+)")
  local loose = {}
  for index = 1, 40 do
    local ok, candidate = pcall(GetMasterLootCandidate, slot, index)
    if ok and type(candidate) == "string" and not TGC.Secret(candidate) then
      local key = TGC.Key(candidate)
      if key == wanted then return index end
      if key and first and key:match("^(%S+)") == first then
        loose[#loose + 1] = { index = index, key = key }
      end
    end
  end
  if #loose == 0 then return nil, "not eligible for this item" end
  if #loose == 1 then return loose[1].index end
  -- Candidate indexes are not raid indexes. Match the winner's raid unit by name.
  local member, unclear = TGC.ResolveMember(name)
  if unclear or not member then return nil, "more than one raider has that first name" end
  local unitKey = TGC.Key(member.name)
  local live = member.unit and TGC.FullUnitName(member.unit)
  local liveKey = live and TGC.Key(live)
  local hit
  for _, row in ipairs(loose) do
    if row.key == unitKey or (liveKey and row.key == liveKey) then
      if hit then return nil, "more than one raider has that first name" end
      hit = row.index
    end
  end
  if hit then return hit end
  return nil, "more than one raider has that first name"
end

function Loot.Give()
  local give = TGC.give
  if not give or give.given then
    TGC.Print("Award an item first.")
    return
  end
  if not GiveMasterLoot or not GetMasterLootCandidate then
    TGC.Print("This client can't hand off master loot. Trade " .. give.name .. " the item.")
    return
  end
  if not Loot.IsMasterLooter() then
    TGC.Print("You need to be the master looter. Trade " .. give.name .. " the item, or turn master loot on.")
    return
  end
  Loot.Scan()
  local slot = Loot.FindSlot(give.link) or give.slot
  if not slot then
    TGC.Print("Open the corpse that still has " .. (give.link or "the item") .. ", then click Give item.")
    return
  end
  local index, why = Loot.Candidate(slot, give.name)
  if not index then
    TGC.Print("Can't hand it to " .. give.name .. " (" .. (why or "not eligible") .. ").")
    return
  end
  local ok, err = pcall(GiveMasterLoot, slot, index)
  if not ok then
    TGC.Print("The game refused to give the item: " .. tostring(err))
    return
  end
  give.slot = slot
  give.pending = true
  if C_Timer then
    C_Timer.After(1.5, function()
      if give.pending and not give.given then
        give.pending = false
        TGC.Print("The item is still in the loot window. Check range and bag space, then try Give item again.")
        if TGC.UI and TGC.UI.Refresh then TGC.UI.Refresh() end
      end
    end)
  end
end

Loot.held = {}

function Loot.Route(itemId, quality)
  local roles = TGC.db and TGC.db.roles
  if type(roles) ~= "table" then return nil, nil end
  itemId = tonumber(itemId)
  quality = tonumber(quality) or 0
  if itemId and roles.bankItems and roles.bankItems[itemId] then
    return "bank", roles.banker or ""
  end
  if itemId then
    for _, mule in ipairs(roles.mules or {}) do
      if mule.items and mule.items[itemId] then return "mule", mule.name or "" end
    end
  end
  if quality > 0 then
    for _, mule in ipairs(roles.mules or {}) do
      if (tonumber(mule.quality) or 0) == quality then return "mule", mule.name or "" end
    end
  end
  if quality == 2 then return "de", roles.enchanter or "" end
  return nil, nil
end

function Loot.ParseSelfLoot(text)
  if TGC.Secret(text) or type(text) ~= "string" then return nil end
  local link = text:match("(|Hitem:[^|]+|h%[[^%]]+%]|h)")
  if not link then return nil end
  local function matches(fmt)
    if type(fmt) ~= "string" or fmt == "" then return false end
    local pattern = fmt:gsub("([%(%)%.%+%-%*%?%[%]%^%$])", "%%%1")
    pattern = pattern:gsub("%%s", ".+")
    return text:match("^" .. pattern .. "$") ~= nil
  end
  if matches(LOOT_ITEM_SELF) or matches(LOOT_ITEM_PUSHED_SELF) or matches(LOOT_ITEM_CREATED_SELF) then return link end
  if text:find("^You receive loot:") or text:find("^You receive item:") then return link end
  return nil
end

function Loot.QualityOf(link)
  if GetItemInfo then
    local ok, _, _, quality = pcall(GetItemInfo, link)
    if ok and type(quality) == "number" and not TGC.Secret(quality) then return quality end
  end
  if C_Item and C_Item.GetItemQualityByID then
    local ok, quality = pcall(C_Item.GetItemQualityByID, link)
    if ok and type(quality) == "number" and not TGC.Secret(quality) then return quality end
  end
end

function Loot.Remember(link, quality)
  if type(link) ~= "string" or not link:find("|Hitem:", 1, true) then return nil end
  local now = TGC.Now()
  for _, row in ipairs(Loot.held) do
    if row.link == link and not row.traded and math.abs((row.lootedAt or 0) - now) <= 1 then return row end
  end
  local itemId = TGC.ItemID(link)
  if quality == nil then quality = Loot.QualityOf(link) end
  local route, who = Loot.Route(itemId, quality or 0)
  local row = {
    link = link,
    itemId = itemId,
    name = TGC.ItemNameFromLink(link),
    quality = quality or 0,
    lootedAt = now,
    tradeUntil = now + (TGC.TRADE_SECONDS or 7200),
    route = route,
    who = who,
    traded = false,
    offered = false,
  }
  Loot.held[#Loot.held + 1] = row
  while #Loot.held > 24 do table.remove(Loot.held, 1) end
  local label = row.name ~= "" and row.name or link
  if route == "de" and (who or "") ~= "" then TGC.Print(label .. " is for the enchanter, " .. who .. ".")
  elseif route == "bank" and (who or "") ~= "" then TGC.Print(label .. " is for the guild bank, " .. who .. ".")
  elseif route == "mule" and (who or "") ~= "" then TGC.Print(label .. " goes to " .. who .. ".") end
  if TGC.UI and TGC.UI.Refresh then TGC.UI.Refresh() end
  return row
end

function Loot.OnLootMessage(text)
  local link = Loot.ParseSelfLoot(text)
  if link then Loot.Remember(link) end
end

function Loot.NoteItemInfo(itemId)
  itemId = tonumber(itemId)
  if not itemId then return end
  for _, row in ipairs(Loot.held) do
    if row.itemId == itemId and (row.quality or 0) == 0 and not row.traded then
      local quality = Loot.QualityOf(row.link)
      if quality and quality > 0 then
        row.quality = quality
        if not row.route then row.route, row.who = Loot.Route(itemId, quality) end
      end
    end
  end
end

function Loot.Assign(link, itemId, name, route)
  route = route or "awarded"
  local wanted = tonumber(itemId) or TGC.ItemID(link)
  local function take(row)
    row.route = route
    row.who = name or ""
    row.offered = false
    return row
  end
  for index = #Loot.held, 1, -1 do
    local row = Loot.held[index]
    if not row.traded and row.itemId == wanted and link and row.link == link then return take(row) end
  end
  for index = #Loot.held, 1, -1 do
    local row = Loot.held[index]
    if not row.traded and row.itemId == wanted and (not row.route or row.route == route) then return take(row) end
  end
end

function Loot.PartnerName()
  if TradeFrameRecipientName and TradeFrameRecipientName.GetText then
    local ok, text = pcall(TradeFrameRecipientName.GetText, TradeFrameRecipientName)
    if ok and type(text) == "string" and text ~= "" and not TGC.Secret(text) then return text end
  end
  if UnitName then
    local ok, name = pcall(UnitName, "NPC")
    if ok and type(name) == "string" and name ~= "" and not TGC.Secret(name) then return name end
  end
end

function Loot.PendingFor(name)
  if not name or name == "" then return {} end
  local rows = {}
  for _, row in ipairs(Loot.held) do
    if not row.traded and not row.offered and row.who and row.who ~= "" and TGC.SamePlayer(row.who, name) then
      if row.route == "awarded" or row.route == "de" or row.route == "bank" or row.route == "mule" then
        rows[#rows + 1] = row
      end
    end
  end
  local give = TGC.give
  if give and not give.given and not give.offered and give.name and TGC.SamePlayer(give.name, name) then
    local covered = false
    for _, row in ipairs(rows) do
      if row.link == give.link or (give.itemId and row.itemId == give.itemId) then covered = true end
    end
    if not covered then
      rows[#rows + 1] = { link = give.link, itemId = give.itemId, who = give.name, route = "awarded", fromGive = true }
    end
  end
  return rows
end

function Loot.CanScanBags()
  return (C_Container and C_Container.GetContainerNumSlots) or GetContainerNumSlots
end

function Loot.FindInBags(itemId, link)
  local bags = NUM_BAG_SLOTS or 4
  for bag = 0, bags do
    local slots
    if C_Container and C_Container.GetContainerNumSlots then
      local ok, count = pcall(C_Container.GetContainerNumSlots, bag)
      if ok and type(count) == "number" and not TGC.Secret(count) then slots = count end
    end
    if not slots and GetContainerNumSlots then
      local ok, count = pcall(GetContainerNumSlots, bag)
      if ok and type(count) == "number" and not TGC.Secret(count) then slots = count end
    end
    for slot = 1, slots or 0 do
      local itemLink
      if C_Container and C_Container.GetContainerItemLink then
        local ok, found = pcall(C_Container.GetContainerItemLink, bag, slot)
        if ok then itemLink = found end
      elseif GetContainerItemLink then
        local ok, found = pcall(GetContainerItemLink, bag, slot)
        if ok then itemLink = found end
      end
      if type(itemLink) == "string" and not TGC.Secret(itemLink) then
        if link and itemLink == link then return bag, slot end
        if itemId and TGC.ItemID(itemLink) == itemId then return bag, slot end
      end
    end
  end
end

function Loot.EmptyTradeSlot()
  if not GetTradePlayerItemLink and not GetTradePlayerItemInfo then
    local nextSlot = (Loot.blindSlot or 0) + 1
    if nextSlot > 6 then return nil end
    Loot.blindSlot = nextSlot
    return nextSlot
  end
  for index = 1, 6 do
    local occupied = false
    if GetTradePlayerItemLink then
      local ok, found = pcall(GetTradePlayerItemLink, index)
      if ok and type(found) == "string" and found ~= "" and not TGC.Secret(found) then occupied = true end
    elseif GetTradePlayerItemInfo then
      local ok, name = pcall(GetTradePlayerItemInfo, index)
      if ok and type(name) == "string" and name ~= "" and not TGC.Secret(name) then occupied = true end
    end
    if not occupied then return index end
  end
end

function Loot.PlaceInTrade(row)
  if not row then return false end
  local bag, slot = Loot.FindInBags(row.itemId, row.link)
  if not bag then return false end
  local tradeSlot = Loot.EmptyTradeSlot()
  if not tradeSlot or not ClickTradeButton then return false end
  local picked = false
  if C_Container and C_Container.PickupContainerItem then
    picked = pcall(C_Container.PickupContainerItem, bag, slot)
  elseif PickupContainerItem then
    picked = pcall(PickupContainerItem, bag, slot)
  end
  if not picked then return false end
  if not pcall(ClickTradeButton, tradeSlot) then
    if ClearCursor then pcall(ClearCursor) end
    return false
  end
  row.offered = true
  if row.fromGive and TGC.give then TGC.give.offered = true end
  return true
end

function Loot.OnTradeShow()
  Loot.blindSlot = 0
  local partner = Loot.PartnerName()
  if not partner then return end
  for _, row in ipairs(Loot.PendingFor(partner)) do
    if not Loot.PlaceInTrade(row) then break end
  end
  if TGC.UI and TGC.UI.Refresh then TGC.UI.Refresh() end
end

function Loot.OnTradeClosed()
  if not Loot.CanScanBags() then return end
  for _, row in ipairs(Loot.held) do
    if row.offered and not row.traded then
      if Loot.FindInBags(row.itemId, row.link) then row.offered = false else row.traded = true end
    end
  end
  local give = TGC.give
  if give and give.offered and not give.given then
    if Loot.FindInBags(give.itemId, give.link) then give.offered = false else give.given = true end
  end
  if TGC.UI and TGC.UI.Refresh then TGC.UI.Refresh() end
end

function Loot.SlotCleared(slot)
  local give = TGC.give
  if give and give.pending and give.slot == slot then
    give.given = true
    give.pending = false
    TGC.Print(give.link .. " went to " .. give.name .. ".")
    if TGC.UI and TGC.UI.Refresh then TGC.UI.Refresh() end
  end
end
