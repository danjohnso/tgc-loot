-- Saved-record codec for TGC Loot. No game API calls: the logic tests load this file directly.
local _, TGC = ...

TGC.CODEC = 1

function TGC.Split(text, sep)
  local out, start = {}, 1
  if type(text) ~= "string" or text == "" then
    if text == "" then out[1] = "" end
    return out
  end
  local seplen = #sep
  while true do
    local found = text:find(sep, start, true)
    if not found then
      out[#out + 1] = text:sub(start)
      return out
    end
    out[#out + 1] = text:sub(start, found - 1)
    start = found + seplen
  end
end

function TGC.Clean(text, max)
  text = tostring(text or "")
  text = text:gsub("[|%c]", " ")
  text = text:gsub("%s+", " ")
  text = text:match("^%s*(.-)%s*$") or ""
  if max and max > 0 and #text > max then text = text:sub(1, max) end
  return text
end

-- Packed fields use these characters as separators, so they cannot appear inside a field.
function TGC.CleanTight(text, max)
  text = TGC.Clean(text, max)
  text = text:gsub("[|^,;~]", "")
  return text
end

function TGC.Key(name)
  if type(name) ~= "string" then return nil end
  local trimmed = name:gsub("%-.*$", "")
  trimmed = trimmed:lower():gsub("%s+", " ")
  trimmed = trimmed:match("^%s*(.-)%s*$")
  if not trimmed or trimmed == "" then return nil end
  return trimmed
end

function TGC.Num(value, fallback)
  local number = tonumber(value)
  if not number then return fallback or 0 end
  return number
end

function TGC.Checksum(text)
  local sum = 0
  text = text or ""
  for i = 1, #text do
    sum = (sum * 33 + text:byte(i)) % 1000000007
  end
  return sum
end

function TGC.NewDB(guild)
  local lockout = { id = "", label = "", week = 0, started = 0 }
  return {
    rev = 0,
    updated = 0,
    writer = "",
    guild = guild or "",
    nextWin = 0,
    group = "default",
    settings = { seconds = 30, resetDay = 2, resetHour = 8, officerMax = 1, weeks = 6 },
    roles = { enchanter = "", banker = "", bankItems = {}, mules = {} },
    lockout = lockout,
    lockouts = { default = lockout },
    tierItems = {},
    players = {},
    reservations = {},
    log = {},
  }
end

local function Clamp(number, low, high, fallback)
  number = tonumber(number)
  if not number then return fallback end
  if number < low then return low end
  if number > high then return high end
  return number
end

local function SortedKeys(map)
  local keys = {}
  for key in pairs(map or {}) do keys[#keys + 1] = key end
  table.sort(keys, function(a, b) return tostring(a) < tostring(b) end)
  return keys
end

-- Empty and missing mean the default raid group. Anything else must be a short id such as alt or 2nd-raid.
local function GroupToken(name)
  name = TGC.CleanTight(name or "", 24):lower()
  if name == "" then return "default" end
  if not name:match("^[%a%d][%a%d%-]*$") then return nil end
  return name
end

local function EncodeWin(win)
  return table.concat({
    tostring(win.w or 0),
    win.tier and "1" or "0",
    tostring(win.item or 0),
    tostring(win.t or 0),
    TGC.CleanTight(win.lockout, 24),
    TGC.CleanTight(win.spec, 8),
    win.plus and "1" or "0",
    tostring(win.n or 0),
    TGC.CleanTight(win.reason, 80),
    TGC.CleanTight(win.itemName, 48),
  }, "^")
end

local function DecodeWin(text)
  local fields = TGC.Split(text, "^")
  if not fields[1] or fields[1] == "" then return nil end
  return {
    w = TGC.Num(fields[1]),
    tier = fields[2] == "1",
    item = TGC.Num(fields[3]),
    t = TGC.Num(fields[4]),
    lockout = fields[5] or "",
    spec = fields[6] or "",
    plus = fields[7] == "1",
    n = TGC.Num(fields[8]),
    reason = fields[9] or "",
    itemName = fields[10] or "",
  }
end

local function EncodeScore(sheet)
  local weeks, seen = {}, {}
  for _, week in ipairs(sheet and sheet.weeks or {}) do
    week = tonumber(week)
    if week and not seen[week] then
      seen[week] = true
      weeks[#weeks + 1] = tostring(week)
    end
  end
  table.sort(weeks, function(a, b) return tonumber(a) < tonumber(b) end)

  local raids = {}
  for _, raid in ipairs(sheet and sheet.raids or {}) do
    if raid.id and raid.id ~= "" then
      raids[#raids + 1] = tostring(raid.w or 0) .. "^" .. TGC.CleanTight(raid.id, 24) .. "^" .. tostring(tonumber(raid.t) or 0)
    end
  end
  table.sort(raids)

  local wins = {}
  for _, win in ipairs(sheet and sheet.wins or {}) do wins[#wins + 1] = win end
  table.sort(wins, function(a, b)
    if (a.t or 0) ~= (b.t or 0) then return (a.t or 0) < (b.t or 0) end
    return (a.n or 0) < (b.n or 0)
  end)
  local packedWins = {}
  for _, win in ipairs(wins) do packedWins[#packedWins + 1] = EncodeWin(win) end

  local current = sheet and sheet.current or {}
  local osCount = tonumber(current.os) or 0
  return table.concat(weeks, ","),
    table.concat(raids, ","),
    table.concat(packedWins, ","),
    TGC.CleanTight(current.lockout, 24),
    tostring(current.tier or 0),
    tostring(current.other or 0),
    osCount ~= 0 and tostring(osCount) or nil
end

local function SheetHasData(sheet)
  if type(sheet) ~= "table" then return false end
  if type(sheet.weeks) == "table" and #sheet.weeks > 0 then return true end
  if type(sheet.raids) == "table" and #sheet.raids > 0 then return true end
  if type(sheet.wins) == "table" and #sheet.wins > 0 then return true end
  local current = sheet.current
  if type(current) == "table" and ((current.lockout or "") ~= "" or (tonumber(current.tier) or 0) ~= 0 or (tonumber(current.other) or 0) ~= 0 or (tonumber(current.os) or 0) ~= 0) then
    return true
  end
  return false
end

local function EncodePlayer(player)
  local weeks, raids, wins, lockout, tier, other, os = EncodeScore(player)
  local fields = {
    TGC.Clean(player.name, 48),
    TGC.CleanTight(player.class, 16),
    TGC.CleanTight(player.spec, 24),
    player.guild == nil and "u" or (player.guild and "g" or "p"),
    tostring(player.joined or 0),
    weeks,
    raids,
    wins,
    lockout,
    tier,
    other,
  }
  if os then fields[#fields + 1] = os end
  return table.concat(fields, "|")
end

local function UniqueNumbers(text)
  local list, seen = {}, {}
  for _, part in ipairs(TGC.Split(text or "", ",")) do
    local number = tonumber(part)
    if number and not seen[number] then
      seen[number] = true
      list[#list + 1] = number
    end
  end
  table.sort(list)
  return list
end

local function DecodeScore(weeksText, raidsText, winsText, lockText, tierText, otherText, osText)
  local weeks = UniqueNumbers(weeksText)
  local raids = {}
  local raidSeen = {}
  for _, part in ipairs(TGC.Split(raidsText or "", ",")) do
    if part ~= "" then
      local raidFields = TGC.Split(part, "^")
      local id = TGC.CleanTight(raidFields[2], 24)
      if id ~= "" and not raidSeen[id] then
        raidSeen[id] = true
        raids[#raids + 1] = { w = TGC.Num(raidFields[1]), id = id, t = TGC.Num(raidFields[3]) }
      end
    end
  end

  local wins = {}
  for _, part in ipairs(TGC.Split(winsText or "", ",")) do
    local win = part ~= "" and DecodeWin(part) or nil
    if win then wins[#wins + 1] = win end
  end

  return {
    weeks = weeks,
    raids = raids,
    wins = wins,
    current = {
      lockout = TGC.CleanTight(lockText, 24),
      tier = TGC.Num(tierText),
      other = TGC.Num(otherText),
      os = TGC.Num(osText),
    },
  }
end

local function DecodePlayer(rest)
  local fields = TGC.Split(rest, "|")
  local name = TGC.Clean(fields[1], 48)
  if name == "" then return nil end
  local guildFlag = false
  if fields[4] == "g" then guildFlag = true
  elseif fields[4] == "u" then guildFlag = nil end
  local score = DecodeScore(fields[6], fields[7], fields[8], fields[9], fields[10], fields[11], fields[12])
  score.name = name
  score.class = TGC.CleanTight(fields[2], 16)
  score.spec = TGC.CleanTight(fields[3], 24)
  score.guild = guildFlag
  score.joined = TGC.Num(fields[5])
  return score
end

function TGC.Encode(db, forSum)
  db = db or TGC.NewDB()
  local settings = db.settings or {}
  local lockout = db.lockout or {}
  local lines = {
    "1",
    table.concat({
      tostring(db.rev or 0),
      forSum and "0" or tostring(db.updated or 0),
      forSum and "" or TGC.Clean(db.writer, 48),
      TGC.Clean(db.guild, 64),
      tostring(db.nextWin or 0),
      GroupToken(db.group) or "default",
    }, "|"),
    table.concat({
      tostring(settings.seconds or 30),
      tostring(settings.resetDay or 2),
      tostring(settings.resetHour or 8),
      tostring(settings.officerMax or 1),
      tostring(settings.weeks or 6),
    }, "|"),
    table.concat({
      TGC.CleanTight(lockout.id, 24),
      TGC.CleanTight(lockout.label, 40),
      tostring(lockout.week or 0),
      tostring(lockout.started or 0),
    }, "|"),
  }

  local activeGroup = GroupToken(db.group) or "default"
  for _, key in ipairs(SortedKeys(db.lockouts)) do
    if key ~= activeGroup then
      local other = db.lockouts[key]
      local otherId = type(other) == "table" and TGC.CleanTight(other.id or "", 24) or ""
      local token = GroupToken(key)
      if token and token ~= activeGroup and otherId ~= "" then
        lines[#lines + 1] = "B|" .. table.concat({
          token,
          otherId,
          TGC.CleanTight(other.label, 40),
          tostring(math.floor(tonumber(other.week) or 0)),
          tostring(tonumber(other.started) or 0),
        }, "|")
      end
    end
  end

  local tierIds = {}
  for id, on in pairs(db.tierItems or {}) do
    local number = tonumber(id)
    if on and number then tierIds[#tierIds + 1] = tostring(number) end
  end
  table.sort(tierIds, function(a, b) return tonumber(a) < tonumber(b) end)
  lines[#lines + 1] = "T|" .. table.concat(tierIds, ",")

  local roles = db.roles or {}
  if (roles.enchanter or "") ~= "" or (roles.banker or "") ~= "" then
    lines[#lines + 1] = "Y|" .. TGC.Clean(roles.enchanter, 48) .. "|" .. TGC.Clean(roles.banker, 48)
  end
  local bankIds = {}
  for id, on in pairs(roles.bankItems or {}) do
    if on and tonumber(id) then bankIds[#bankIds + 1] = tostring(tonumber(id)) end
  end
  table.sort(bankIds, function(a, b) return tonumber(a) < tonumber(b) end)
  if #bankIds > 0 then lines[#lines + 1] = "J|" .. table.concat(bankIds, ",") end
  local mules = {}
  for _, mule in ipairs(roles.mules or {}) do
    if type(mule) == "table" and mule.name and mule.name ~= "" then mules[#mules + 1] = mule end
  end
  table.sort(mules, function(a, b) return (a.name or "") < (b.name or "") end)
  for _, mule in ipairs(mules) do
    local itemIds = {}
    for id, on in pairs(mule.items or {}) do
      if on and tonumber(id) then itemIds[#itemIds + 1] = tostring(tonumber(id)) end
    end
    table.sort(itemIds, function(a, b) return tonumber(a) < tonumber(b) end)
    lines[#lines + 1] = "M|" .. table.concat({
      TGC.Clean(mule.name, 48),
      tostring(math.floor(tonumber(mule.quality) or 0)),
      table.concat(itemIds, ","),
    }, "|")
  end

  for _, key in ipairs(SortedKeys(db.players)) do
    local player = db.players[key]
    if type(player) == "table" and player.name and player.name ~= "" then
      lines[#lines + 1] = "P|" .. EncodePlayer(player)
      if type(player.tracks) == "table" then
        for _, trackName in ipairs(SortedKeys(player.tracks)) do
          local token = GroupToken(trackName)
          local track = player.tracks[trackName]
          if token and token ~= "default" and SheetHasData(track) then
            local weeks, raids, wins, trackLock, tier, other, os = EncodeScore(track)
            local fields = {
              token,
              TGC.Clean(player.name, 48),
              weeks,
              raids,
              wins,
              trackLock,
              tier,
              other,
            }
            if os then fields[#fields + 1] = os end
            lines[#lines + 1] = "K|" .. table.concat(fields, "|")
          end
        end
      end
    end
  end

  local reservations = {}
  for _, reservation in ipairs(db.reservations or {}) do reservations[#reservations + 1] = reservation end
  table.sort(reservations, function(a, b)
    if (a.item or 0) ~= (b.item or 0) then return (a.item or 0) < (b.item or 0) end
    return (a.player or "") < (b.player or "")
  end)
  for _, reservation in ipairs(reservations) do
    lines[#lines + 1] = "R|" .. table.concat({
      tostring(reservation.item or 0),
      TGC.Clean(reservation.player, 48),
      TGC.Clean(reservation.by, 48),
      tostring(reservation.t or 0),
      TGC.Clean(reservation.note, 80),
      TGC.Clean(reservation.itemName, 48),
    }, "|")
  end

  local log = {}
  for _, entry in ipairs(db.log or {}) do log[#log + 1] = entry end
  table.sort(log, function(a, b)
    if (a.t or 0) ~= (b.t or 0) then return (a.t or 0) < (b.t or 0) end
    return (a.text or "") < (b.text or "")
  end)
  for _, entry in ipairs(log) do
    lines[#lines + 1] = "N|" .. table.concat({
      tostring(entry.t or 0),
      TGC.Clean(entry.by, 48),
      TGC.Clean(entry.text, 160),
    }, "|")
  end
  return table.concat(lines, "\n")
end

function TGC.ContentSum(db)
  return TGC.Checksum(TGC.Encode(db, true))
end

function TGC.Decode(text)
  if type(text) ~= "string" or text == "" then return nil, "empty" end
  if #text > 200000 then return nil, "too large" end
  local lines = TGC.Split(text, "\n")
  if lines[1] ~= "1" or #lines < 5 then return nil, "version" end

  local db = TGC.NewDB()
  local header = TGC.Split(lines[2] or "", "|")
  db.rev = math.floor(TGC.Num(header[1]))
  db.updated = TGC.Num(header[2])
  db.writer = TGC.Clean(header[3], 48)
  db.guild = TGC.Clean(header[4], 64)
  db.nextWin = math.floor(TGC.Num(header[5]))
  db.group = GroupToken(header[6]) or "default"

  local settings = TGC.Split(lines[3] or "", "|")
  db.settings = {
    seconds = math.floor(Clamp(settings[1], 5, 180, 30)),
    resetDay = math.floor(Clamp(settings[2], 1, 7, 2)),
    resetHour = math.floor(Clamp(settings[3], 0, 23, 8)),
    officerMax = math.floor(Clamp(settings[4], 0, 10, 1)),
    weeks = math.floor(Clamp(settings[5], 1, 104, 6)),
  }

  local lockout = TGC.Split(lines[4] or "", "|")
  db.lockout = {
    id = TGC.CleanTight(lockout[1], 24),
    label = TGC.CleanTight(lockout[2], 40),
    week = math.floor(TGC.Num(lockout[3])),
    started = TGC.Num(lockout[4]),
  }
  db.lockouts = { [db.group] = db.lockout }

  local highest = db.nextWin
  for index = 5, #lines do
    local line = lines[index]
    if line and line ~= "" then
      local op, rest = line:match("^(%a)|(.*)$")
      if op == "T" then
        for _, id in ipairs(TGC.Split(rest or "", ",")) do
          local number = tonumber(id)
          if number then db.tierItems[number] = true end
        end
      elseif op == "P" then
        local player = DecodePlayer(rest or "")
        local key = player and TGC.Key(player.name)
        if key then
          db.players[key] = player
          for _, win in ipairs(player.wins) do
            if win.n > highest then highest = win.n end
          end
        end
      elseif op == "B" then
        local fields = TGC.Split(rest or "", "|")
        local group = GroupToken(fields[1])
        if group then
          local id = TGC.CleanTight(fields[2], 24)
          if fields[2] == nil or fields[2] == "" then
            db.group = group
            if type(db.lockouts[group]) ~= "table" then
              db.lockouts[group] = { id = "", label = "", week = 0, started = 0 }
            end
            db.lockout = db.lockouts[group]
          elseif id ~= "" then
            db.lockouts[group] = {
              id = id,
              label = TGC.CleanTight(fields[3], 40),
              week = math.floor(TGC.Num(fields[4])),
              started = TGC.Num(fields[5]),
            }
            if group == db.group then db.lockout = db.lockouts[group] end
          end
        end
      elseif op == "K" then
        local fields = TGC.Split(rest or "", "|")
        local group = GroupToken(fields[1])
        local key = TGC.Key(fields[2])
        local player = key and db.players[key]
        if group and group ~= "default" and player then
          local score = DecodeScore(fields[3], fields[4], fields[5], fields[6], fields[7], fields[8], fields[9])
          player.tracks = player.tracks or {}
          player.tracks[group] = score
          for _, win in ipairs(score.wins) do
            if win.n > highest then highest = win.n end
          end
        end
      elseif op == "R" then
        local fields = TGC.Split(rest or "", "|")
        local player = TGC.Clean(fields[2], 48)
        local item = tonumber(fields[1])
        if item and player ~= "" and #db.reservations < 80 then
          db.reservations[#db.reservations + 1] = {
            item = item,
            player = player,
            by = TGC.Clean(fields[3], 48),
            t = TGC.Num(fields[4]),
            note = TGC.Clean(fields[5], 80),
            itemName = TGC.Clean(fields[6], 48),
          }
        end
      elseif op == "Y" then
        local fields = TGC.Split(rest or "", "|")
        db.roles.enchanter = TGC.Clean(fields[1], 48)
        db.roles.banker = TGC.Clean(fields[2], 48)
      elseif op == "J" then
        for _, id in ipairs(TGC.ParseIds(rest or "")) do db.roles.bankItems[id] = true end
      elseif op == "M" then
        local fields = TGC.Split(rest or "", "|")
        local name = TGC.Clean(fields[1], 48)
        local key = TGC.Key(name)
        if key then
          local items = {}
          for _, id in ipairs(TGC.ParseIds(fields[3] or "")) do items[id] = true end
          local quality = math.floor(TGC.Num(fields[2]))
          if quality < 0 then quality = 0 end
          if quality > 5 then quality = 5 end
          local replaced = false
          for index, mule in ipairs(db.roles.mules) do
            if TGC.Key(mule.name) == key then
              db.roles.mules[index] = { name = name, quality = quality, items = items }
              replaced = true
            end
          end
          if not replaced then
            db.roles.mules[#db.roles.mules + 1] = { name = name, quality = quality, items = items }
          end
        end
      elseif op == "N" then
        local fields = TGC.Split(rest or "", "|")
        local entryText = TGC.Clean(fields[3], 160)
        if entryText ~= "" and #db.log < 60 then
          db.log[#db.log + 1] = {
            t = TGC.Num(fields[1]),
            by = TGC.Clean(fields[2], 48),
            text = entryText,
          }
        end
      end
    end
  end
  db.nextWin = highest
  if TGC.BindLockouts then TGC.BindLockouts(db) end
  return db
end

function TGC.CodecTest()
  local db = TGC.NewDB("Test Guild")
  db.rev = 4
  db.updated = 50
  db.writer = "Ada Wren"
  db.nextWin = 2
  db.group = "default"
  db.settings = { seconds = 25, resetDay = 3, resetHour = 11, officerMax = 2, weeks = 10 }
  db.lockout = { id = "abc", label = "MC", week = 100, started = 40 }
  db.lockouts = { default = db.lockout, alt = { id = "alt1", label = "BWL", week = 100, started = 41 } }
  db.tierItems = { [19019] = true, [123] = true }
  db.players[TGC.Key("Ada Wren")] = {
    name = "Ada Wren", class = "WARRIOR", spec = "Fury", guild = true, joined = 10,
    weeks = { 100, 99 }, raids = { { w = 100, id = "abc", t = 40 } },
    wins = {
      { w = 100, tier = true, item = 19019, t = 40, lockout = "abc", spec = "MS", plus = true, n = 2, reason = "", itemName = "Thunderfury" },
    },
    current = { lockout = "abc", tier = 1, other = 0, os = 2 },
    tracks = {
      alt = {
        weeks = { 100 },
        raids = { { w = 100, id = "alt1", t = 41 } },
        wins = {
          { w = 100, tier = false, item = 50, t = 41, lockout = "alt1", spec = "MS", plus = true, n = 1, reason = "", itemName = "Claw" },
        },
        current = { lockout = "alt1", tier = 0, other = 1, os = 3 },
      },
    },
  }
  db.players[TGC.Key("Bea Quinn")] = {
    name = "Bea Quinn", class = "PRIEST", spec = "", guild = nil, joined = 0,
    weeks = {}, raids = {}, wins = {}, current = { lockout = "", tier = 0, other = 0 },
  }
  db.roles = {
    enchanter = "Ivy Moss",
    banker = "Ned Bank",
    bankItems = { [12345] = true },
    mules = { { name = "Pat Mule", quality = 0, items = { [99] = true } } },
  }
  db.reservations[1] = { item = 19019, player = "Ada Wren", by = "Officer", t = 12, note = "discussed", itemName = "Thunderfury" }
  db.log[1] = { t = 12, by = "Officer", text = "Told the raid before pull." }

  local again = TGC.Decode(TGC.Encode(db))
  if not again then return false, "decode failed" end
  if again.rev ~= 4 or again.guild ~= "Test Guild" or again.nextWin ~= 2 or again.group ~= "default" then return false, "header" end
  if again.settings.seconds ~= 25 or again.settings.resetDay ~= 3 or again.settings.officerMax ~= 2 or again.settings.weeks ~= 10 then return false, "settings" end
  if again.lockout.id ~= "abc" or again.lockout.label ~= "MC" or again.lockout.week ~= 100 then return false, "lockout" end
  if not again.lockouts or not again.lockouts.alt or again.lockouts.alt.id ~= "alt1" or again.lockouts.alt.started ~= 41 then return false, "alt lockout" end
  if not again.tierItems[19019] or not again.tierItems[123] then return false, "tier items" end
  local player = again.players[TGC.Key("Ada Wren")]
  if not player or player.spec ~= "Fury" or not player.guild then return false, "player" end
  local bea = again.players[TGC.Key("Bea Quinn")]
  if not bea or bea.guild ~= nil then return false, "unknown guild flag" end
  if #player.weeks ~= 2 or #player.wins ~= 1 or not player.wins[1].plus or player.wins[1].item ~= 19019 then return false, "wins" end
  if not player.raids[1] or player.raids[1].t ~= 40 then return false, "raid time" end
  if player.current.tier ~= 1 or player.current.lockout ~= "abc" or player.current.os ~= 2 then return false, "current" end
  local track = player.tracks and player.tracks.alt
  if not track or #track.wins ~= 1 or track.wins[1].item ~= 50 or track.current.other ~= 1 or track.current.os ~= 3 or not track.raids[1] or track.raids[1].t ~= 41 then return false, "track" end
  if again.roles.enchanter ~= "Ivy Moss" or again.roles.banker ~= "Ned Bank" or not again.roles.bankItems[12345] then return false, "roles" end
  local mule = again.roles.mules and again.roles.mules[1]
  if not mule or mule.name ~= "Pat Mule" or mule.quality ~= 0 or not mule.items[99] then return false, "mule" end
  if #again.reservations ~= 1 or again.reservations[1].note ~= "discussed" then return false, "reservation" end
  if #again.log ~= 1 then return false, "log" end
  if TGC.ContentSum(db) ~= TGC.ContentSum(again) then return false, "checksum drifted" end
  if TGC.Encode(again, true) ~= TGC.Encode(db, true) then return false, "encode drifted" end
  local manyWeeks, manyRaids, manyWins = {}, {}, {}
  for n = 1, 45 do
    manyWeeks[n] = n
    manyRaids[n] = { w = n, id = "r" .. n, t = n }
  end
  for n = 1, 90 do
    manyWins[n] = { w = n, tier = false, item = n, t = n, lockout = "r1", spec = "MS", plus = true, n = n, reason = "", itemName = "Item" }
  end
  db.players[TGC.Key("Ada Wren")].weeks = manyWeeks
  db.players[TGC.Key("Ada Wren")].raids = manyRaids
  db.players[TGC.Key("Ada Wren")].wins = manyWins
  local kept = TGC.Decode(TGC.Encode(db))
  local keptAda = kept and kept.players[TGC.Key("Ada Wren")]
  if not keptAda or #keptAda.weeks ~= 45 or #keptAda.raids ~= 45 or #keptAda.wins ~= 90 then return false, "history kept" end
  return true
end
