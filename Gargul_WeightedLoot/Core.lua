-- Names, saved record, and the mutations the raid leader is allowed to make.
local _, TGC = ...

TGC.VERSION = "1.0.0"
TGC.PREFIX = "TGCLoot"
TGC.roster = {}
TGC.rosterLoaded = false
TGC.sessionDirty = false

function TGC.Secret(value)
  return issecretvalue ~= nil and issecretvalue(value) == true
end

function TGC.Print(message)
  print("|cffe0b060TGC Loot:|r " .. tostring(message))
end

function TGC.Debug(message)
  if TGC.saved and TGC.saved.ui and TGC.saved.ui.debug then
    print("|cff8a8478TGC:|r " .. tostring(message))
  end
end

function TGC.Now()
  if TGC._now then return TGC._now end
  if GetServerTime then
    local ok, stamp = pcall(GetServerTime)
    if ok and type(stamp) == "number" and not TGC.Secret(stamp) then return stamp end
  end
  return time()
end

function TGC.CurrentWeek()
  local settings = TGC.db and TGC.db.settings or {}
  return TGC.WeekId(TGC.Now(), settings.resetDay, settings.resetHour)
end

-- The lockout is the week. It opens Tuesday at 08:00 on the server clock.
function TGC.WeekLockId(week)
  return "w" .. tostring(math.floor(tonumber(week) or 0))
end

function TGC.CurrentLockout()
  local week = TGC.CurrentWeek()
  return { id = TGC.WeekLockId(week), label = "Week", week = week, started = 0 }
end

function TGC.ChatLocked()
  return C_ChatInfo and C_ChatInfo.InChatMessagingLockdown and C_ChatInfo.InChatMessagingLockdown() == true
end

function TGC.InGroup()
  if TGC._group ~= nil then return TGC._group end
  return IsInGroup and IsInGroup() and true or false
end

function TGC.GuildName()
  if not GetGuildInfo then return nil end
  local ok, name = pcall(GetGuildInfo, "player")
  if ok and type(name) == "string" and name ~= "" and not TGC.Secret(name) then return name end
end

function TGC.ShortName(name)
  if type(name) ~= "string" then return "" end
  return (name:gsub("%-.*$", ""))
end

-- Raid group ids are short tokens: default, alt, 2nd-raid. Empty and junk are rejected.
function TGC.GroupId(name)
  if type(name) ~= "string" then return nil end
  name = TGC.CleanTight(name, 24):lower()
  if name == "" then return nil end
  if not name:match("^[%a%d][%a%d%-]*$") then return nil end
  return name
end

function TGC.ActiveGroup()
  if not TGC.db then return "default" end
  return TGC.GroupId(TGC.db.group) or "default"
end

-- Attendance and new players need a first and a last name. "Dan Johnson-Realm" is "Dan Johnson".
function TGC.ValidFullName(name)
  name = TGC.ShortName(name or "")
  name = TGC.Clean(name, 48)
  if not name:match("^(%S+)%s+(%S.+)$") then return nil end
  return name
end

function TGC.FormatWhen(stamp)
  stamp = tonumber(stamp) or 0
  if stamp <= 0 then return "" end
  local formatDate = date
  if type(formatDate) ~= "function" and os and type(os.date) == "function" then formatDate = os.date end
  if type(formatDate) ~= "function" then return "" end
  return formatDate("!%Y-%m-%d %H:%M UTC", stamp)
end

function TGC.BindLockouts(db)
  db = db or TGC.db
  if type(db) ~= "table" then return end
  local group = TGC.GroupId(db.group) or "default"
  db.group = group
  local hadMap = type(db.lockouts) == "table"
  if not hadMap then db.lockouts = {} end
  local cleaned = {}
  for key, lock in pairs(db.lockouts) do
    local id = TGC.GroupId(tostring(key))
    if id and type(lock) == "table" then
      lock.id = TGC.CleanTight(lock.id or "", 24)
      lock.label = TGC.CleanTight(lock.label or "", 40)
      lock.week = math.floor(tonumber(lock.week) or 0)
      lock.started = tonumber(lock.started) or 0
      cleaned[id] = lock
    end
  end
  db.lockouts = cleaned
  if not db.lockouts[group] then
    if not hadMap and type(db.lockout) == "table" then
      db.lockouts[group] = db.lockout
    else
      db.lockouts[group] = { id = "", label = "", week = 0, started = 0 }
    end
  end
  db.lockout = db.lockouts[group]
end

function TGC.ItemID(link)
  if type(link) == "number" then return link end
  if type(link) ~= "string" then return nil end
  return tonumber(link:match("|Hitem:(%d+)")) or tonumber(link:match("item:(%d+)")) or tonumber(link)
end

-- Item links and bare ids both count. A pasted link wins over unrelated numbers in the text.
function TGC.ParseIds(text)
  local ids, seen = {}, {}
  local function add(number)
    number = tonumber(number)
    if number and number > 0 and not seen[number] then
      seen[number] = true
      ids[#ids + 1] = number
    end
  end
  text = type(text) == "string" and text or ""
  if text:find("item:", 1, true) then
    for id in text:gmatch("item:(%d+)") do add(id) end
  else
    for id in text:gmatch("%d+") do add(id) end
  end
  table.sort(ids)
  return ids
end

function TGC.ItemNameFromLink(link)
  if type(link) ~= "string" then return "" end
  return link:match("%[(.-)%]") or ""
end

function TGC.FullUnitName(unit, listed)
  local best
  local function consider(name)
    if type(name) ~= "string" or TGC.Secret(name) or name == "" then return end
    if UNKNOWNOBJECT and name == UNKNOWNOBJECT then return end
    name = name:gsub("%-.*$", "")
    if name == "" then return end
    local function spaced(value) return value:find(" ", 1, true) ~= nil end
    if not best or (spaced(name) and not spaced(best)) then best = name end
  end
  if unit and GetUnitName then
    local ok, name = pcall(GetUnitName, unit, true)
    if ok then consider(name) end
  end
  if unit and UnitName then
    local ok, name = pcall(UnitName, unit)
    if ok then consider(name) end
  end
  consider(listed)
  return best
end

function TGC.PlayerName()
  return TGC.FullUnitName("player") or (UnitName and UnitName("player")) or nil
end

function TGC.GroupRoster()
  local list = {}
  local function add(unit, listed, rank)
    local name = TGC.FullUnitName(unit, listed)
    if not name then return end
    local classFile
    if UnitClass then
      local ok, _, file = pcall(UnitClass, unit)
      if ok and type(file) == "string" and not TGC.Secret(file) then classFile = file end
    end
    list[#list + 1] = { name = name, key = TGC.Key(name), class = classFile, unit = unit, rank = rank or 0 }
  end
  if IsInRaid and IsInRaid() then
    for index = 1, GetNumGroupMembers() do
      local ok, name, rank = pcall(GetRaidRosterInfo, index)
      if not ok or TGC.Secret(name) then name, rank = nil, 0 end
      add("raid" .. index, type(name) == "string" and name or nil, tonumber(rank) or 0)
    end
  elseif TGC.InGroup() then
    add("player", nil, UnitIsGroupLeader and UnitIsGroupLeader("player") and 2 or 0)
    for index = 1, GetNumSubgroupMembers() do
      local unit = "party" .. index
      add(unit, nil, UnitIsGroupLeader and UnitIsGroupLeader(unit) and 2 or 0)
    end
  else
    add("player", nil, 0)
  end
  return list
end

-- member, unclear, candidates. Unclear means a shared first name and no surname to separate them.
function TGC.ResolveMember(name, roster)
  roster = roster or (TGC.GroupRoster and TGC.GroupRoster() or {})
  local key = TGC.Key(name)
  if not key then return nil, false end
  for _, member in ipairs(roster) do
    if member.key == key then return member, false end
  end
  local first = key:match("^(%S+)")
  local hits = {}
  for _, member in ipairs(roster) do
    if member.key and member.key:match("^(%S+)") == first then hits[#hits + 1] = member end
  end
  if #hits == 1 and not key:find(" ", 1, true) then return hits[1], false end
  if #hits > 1 and not key:find(" ", 1, true) then return nil, true, hits end
  return nil, false
end

function TGC.SamePlayer(a, b)
  local left, right = TGC.Key(a), TGC.Key(b)
  if not left or not right then return false end
  if left == right then return true end
  local roster = TGC.GroupRoster()
  local memberA = TGC.ResolveMember(a, roster)
  local memberB = TGC.ResolveMember(b, roster)
  return memberA ~= nil and memberB ~= nil and memberA.key == memberB.key
end

function TGC.LeaderName()
  for _, member in ipairs(TGC.GroupRoster()) do
    if member.rank == 2 then return member.name end
    if member.unit and UnitIsGroupLeader and UnitIsGroupLeader(member.unit) then return member.name end
  end
end

function TGC.IsRaidLeader()
  if TGC._leader ~= nil then return TGC._leader end
  if not TGC.InGroup() then return false end
  return UnitIsGroupLeader and UnitIsGroupLeader("player") and true or false
end

function TGC.IsOfficerRank(name)
  return type(name) == "string" and name:lower():match("^%s*officers?%s*$") ~= nil
end

-- Guild rank 0 is the guild master. A smaller index is a higher rank.
-- The Officer rank, and every rank above it, can change the record.
function TGC.OfficerCutoff()
  local found = nil
  local function note(name, rankIndex)
    rankIndex = tonumber(rankIndex)
    if rankIndex and TGC.IsOfficerRank(name) and (not found or rankIndex > found) then
      found = rankIndex
    end
  end
  if GuildControlGetNumRanks and GuildControlGetRankName then
    local ok, count = pcall(GuildControlGetNumRanks)
    if ok and type(count) == "number" then
      for index = 1, count do
        local fine, name = pcall(GuildControlGetRankName, index)
        if fine then note(name, index - 1) end
      end
    end
  end
  if not found then
    for _, info in pairs(TGC.roster or {}) do
      note(info.rankName, info.rankIndex)
    end
  end
  if found then return found end
  local maxRank = TGC.db and TGC.db.settings and tonumber(TGC.db.settings.officerMax)
  if not maxRank then maxRank = 1 end
  return math.floor(maxRank)
end

function TGC.RankIsOfficer(rankIndex)
  rankIndex = tonumber(rankIndex)
  if not rankIndex then return false end
  return rankIndex <= TGC.OfficerCutoff()
end

function TGC.IsOfficer()
  if TGC._officer ~= nil then return TGC._officer end
  if IsGuildLeader and IsGuildLeader() then return true end
  if not GetGuildInfo then return false end
  local ok, _, _, rankIndex = pcall(GetGuildInfo, "player")
  if not ok or type(rankIndex) ~= "number" or TGC.Secret(rankIndex) then return false end
  return TGC.RankIsOfficer(rankIndex)
end

function TGC.IsGuildMaster()
  if TGC._guildMaster ~= nil then return TGC._guildMaster end
  if IsGuildLeader and IsGuildLeader() then return true end
  if not GetGuildInfo then return false end
  local ok, _, _, rankIndex = pcall(GetGuildInfo, "player")
  if not ok or type(rankIndex) ~= "number" or TGC.Secret(rankIndex) then return false end
  return rankIndex == 0
end

function TGC.CanMutate()
  if not TGC.db then return false, "Loot data is still loading." end
  if TGC.InGroup() then
    if not TGC.IsRaidLeader() then
      return false, "Only the raid leader can change loot during a raid."
    end
    if TGC.GuildName() and not TGC.IsOfficer() then
      return false, "The raid leader has to be an officer or a higher rank."
    end
    return true
  end
  if TGC.GuildName() and not TGC.IsOfficer() then
    return false, "Only an officer or a higher rank can change the loot record. Everyone else can view it."
  end
  return true
end

function TGC.RoleText()
  local ok, why = TGC.CanMutate()
  if ok and TGC.InGroup() then
    return "Raid leader. Awards you confirm are the guild record."
  end
  if ok and TGC.GuildName() then
    return "Officer or higher. During a raid, only the raid leader can change loot."
  end
  if ok then return "Not in a guild. This copy stays on this account until you join one." end
  return why or "View only."
end

function TGC.RefreshRoster()
  if not IsInGuild or not IsInGuild() then
    TGC.roster = {}
    TGC.rosterLoaded = true
    return
  end
  if C_GuildInfo and C_GuildInfo.GuildRoster then pcall(C_GuildInfo.GuildRoster)
  elseif GuildRoster then pcall(GuildRoster) end
end

function TGC.ReadRoster()
  if not IsInGuild or not IsInGuild() then
    TGC.roster = {}
    TGC.rosterLoaded = true
    return
  end
  if not GetNumGuildMembers or not GetGuildRosterInfo then return end
  local ok, count = pcall(GetNumGuildMembers)
  if not ok or type(count) ~= "number" or TGC.Secret(count) or count < 1 then return end
  local nextRoster = {}
  for index = 1, count do
    local fine, name, rankName, rankIndex, _, _, _, _, _, _, _, classFile = pcall(GetGuildRosterInfo, index)
    if fine and type(name) == "string" and not TGC.Secret(name) then
      local key = TGC.Key(name)
      if key then
        if type(rankName) ~= "string" or TGC.Secret(rankName) then rankName = "" end
        nextRoster[key] = {
          name = (name:gsub("%-.*$", "")),
          rankName = rankName,
          rankIndex = tonumber(rankIndex) or 99,
          class = type(classFile) == "string" and not TGC.Secret(classFile) and classFile or nil,
        }
      end
    end
  end
  if next(nextRoster) == nil then return end
  TGC.roster = nextRoster
  TGC.rosterLoaded = true
  if TGC.deferred then
    local waiting = TGC.deferred
    TGC.deferred = nil
    for _, callback in ipairs(waiting) do callback() end
  end
end

function TGC.DeferUntilRoster(callback)
  if TGC.rosterLoaded then
    callback()
    return
  end
  TGC.deferred = TGC.deferred or {}
  if #TGC.deferred < 30 then TGC.deferred[#TGC.deferred + 1] = callback end
  TGC.RefreshRoster()
end

function TGC.LookupRoster(nameOrKey)
  if not nameOrKey or not TGC.roster then return nil end
  if TGC.roster[nameOrKey] then return TGC.roster[nameOrKey], nameOrKey end
  local key = TGC.Key(nameOrKey)
  if key and TGC.roster[key] then return TGC.roster[key], key end
  if not key then return nil end
  local first = key:match("^(%S+)")
  local found, foundKey, hits = nil, nil, 0
  for rosterKey, info in pairs(TGC.roster) do
    if rosterKey:match("^(%S+)") == first then
      hits = hits + 1
      found, foundKey = info, rosterKey
    end
  end
  if hits == 1 then return found, foundKey end
end

function TGC.SenderIsOfficer(sender)
  if TGC.SamePlayer(sender, TGC.PlayerName()) then return TGC.IsOfficer() end
  local info = TGC.LookupRoster(sender)
  if not info then return false end
  return TGC.RankIsOfficer(info.rankIndex)
end

function TGC.SenderIsGuildMaster(sender)
  if TGC.SamePlayer(sender, TGC.PlayerName()) then return TGC.IsGuildMaster() end
  local info = TGC.LookupRoster(sender)
  return info ~= nil and info.rankIndex == 0
end

function TGC.PlayerIsGuild(key, player)
  -- A loaded roster hit wins. An empty roster query used to store guest, and that flag must not outlive the real roster.
  if TGC.rosterLoaded and TGC.LookupRoster(key or (player and player.name)) then return true end
  if player and player.guild ~= nil then return player.guild and true or false end
  return false
end

function TGC.IsPugRank(name)
  return type(name) == "string" and name:lower():match("^%s*pug%s*$") ~= nil
end

function TGC.IsPugPlayer(key, player)
  if TGC.rosterLoaded then
    local info = TGC.LookupRoster(key or (player and player.name))
    if info then return TGC.IsPugRank(info.rankName) end
  end
  return not TGC.PlayerIsGuild(key, player)
end

-- GuildControlGetRankName is 1-based and rank 1 is the guild master. Roster rankIndex 0 is that same rank.
function TGC.RankAbove(rankIndex)
  rankIndex = tonumber(rankIndex)
  if not rankIndex or rankIndex <= 0 then return nil end
  if GuildControlGetRankName then
    local ok, name = pcall(GuildControlGetRankName, rankIndex)
    if ok and type(name) == "string" and name ~= "" and not TGC.IsPugRank(name) then return name end
  end
  for _, info in pairs(TGC.roster or {}) do
    if tonumber(info.rankIndex) == rankIndex - 1 and type(info.rankName) == "string" and info.rankName ~= "" then
      return info.rankName
    end
  end
end

function TGC.PugRankIndex()
  if GuildControlGetNumRanks and GuildControlGetRankName then
    local ok, count = pcall(GuildControlGetNumRanks)
    if ok and type(count) == "number" then
      for index = 1, count do
        local fine, name = pcall(GuildControlGetRankName, index)
        if fine and TGC.IsPugRank(name) then return index - 1 end
      end
    end
  end
  for _, info in pairs(TGC.roster or {}) do
    if TGC.IsPugRank(info.rankName) then return tonumber(info.rankIndex) end
  end
end

function TGC.DisplayRank(key, player, weeks)
  local frequent = (tonumber(weeks) or 0) >= (TGC.PUG_WEEKS or 2)
  local info = TGC.rosterLoaded and TGC.LookupRoster(key or (player and player.name))
  if info then
    if TGC.IsPugRank(info.rankName) then
      if frequent then return TGC.RankAbove(info.rankIndex) or info.rankName or "PUG" end
      return (info.rankName ~= "" and info.rankName) or "PUG"
    end
    if type(info.rankName) == "string" and info.rankName ~= "" then return info.rankName end
  end
  if TGC.IsPugPlayer(key, player) then
    if frequent then
      local above = TGC.RankAbove(TGC.PugRankIndex())
      if above then return above end
    end
    return "PUG"
  end
  return ""
end

function TGC.CleanRoles(roles)
  roles = type(roles) == "table" and roles or {}
  local bank = {}
  if type(roles.bankItems) == "table" then
    for id, on in pairs(roles.bankItems) do
      local number = tonumber(id)
      if on and number then bank[number] = true end
    end
  end
  local mules, seen = {}, {}
  for _, mule in ipairs(type(roles.mules) == "table" and roles.mules or {}) do
    if type(mule) == "table" then
      local name = TGC.Clean(mule.name or "", 48)
      local key = TGC.Key(name)
      if key and not seen[key] then
        seen[key] = true
        local items = {}
        if type(mule.items) == "table" then
          for id, on in pairs(mule.items) do
            local number = tonumber(id)
            if on and number then items[number] = true end
          end
        end
        local quality = math.floor(tonumber(mule.quality) or 0)
        if quality < 0 then quality = 0 end
        if quality > 5 then quality = 5 end
        mules[#mules + 1] = { name = name, quality = quality, items = items }
      end
    end
  end
  table.sort(mules, function(a, b) return a.name < b.name end)
  return {
    enchanter = TGC.Clean(roles.enchanter or "", 48),
    banker = TGC.Clean(roles.banker or "", 48),
    bankItems = bank,
    mules = mules,
  }
end

local function SameIdMap(left, right)
  left, right = left or {}, right or {}
  for id in pairs(left) do if not right[id] then return false end end
  for id in pairs(right) do if not left[id] then return false end end
  return true
end

function TGC.Sanitize(db, guild)
  if type(db) ~= "table" then db = TGC.NewDB(guild) end
  db.guild = guild or db.guild or ""
  db.rev = tonumber(db.rev) or 0
  db.updated = tonumber(db.updated) or 0
  db.writer = type(db.writer) == "string" and db.writer or ""
  db.nextWin = tonumber(db.nextWin) or 0
  db.settings = type(db.settings) == "table" and db.settings or {}
  db.settings.seconds = tonumber(db.settings.seconds) or 30
  db.settings.resetDay = tonumber(db.settings.resetDay) or 2
  local resetHour = tonumber(db.settings.resetHour)
  if not resetHour or resetHour == 15 then resetHour = 8 end
  db.settings.resetHour = resetHour
  db.settings.officerMax = tonumber(db.settings.officerMax) or 1
  db.settings.weeks = TGC.ClampWeeks(db.settings.weeks)
  db.roles = TGC.CleanRoles(db.roles)
  db.lockout = type(db.lockout) == "table" and db.lockout or { id = "", label = "", week = 0, started = 0 }
  db.tierItems = type(db.tierItems) == "table" and db.tierItems or {}
  db.players = type(db.players) == "table" and db.players or {}
  db.reservations = type(db.reservations) == "table" and db.reservations or {}
  db.log = type(db.log) == "table" and db.log or {}
  local highest = db.nextWin
  for _, player in pairs(db.players) do
    if type(player) == "table" then
      player.weeks = type(player.weeks) == "table" and player.weeks or {}
      player.raids = type(player.raids) == "table" and player.raids or {}
      player.wins = type(player.wins) == "table" and player.wins or {}
      player.current = type(player.current) == "table" and player.current or { lockout = "", tier = 0, other = 0 }
      for _, win in ipairs(player.wins) do
        if type(win) == "table" and (win.n or 0) > highest then highest = win.n end
      end
      if type(player.tracks) == "table" then
        local tracks = {}
        for name, track in pairs(player.tracks) do
          local id = TGC.GroupId(tostring(name))
          if id and id ~= "default" and type(track) == "table" then
            track.weeks = type(track.weeks) == "table" and track.weeks or {}
            track.raids = type(track.raids) == "table" and track.raids or {}
            track.wins = type(track.wins) == "table" and track.wins or {}
            track.current = type(track.current) == "table" and track.current or { lockout = "", tier = 0, other = 0 }
            tracks[id] = track
            for _, win in ipairs(track.wins) do
              if type(win) == "table" and (win.n or 0) > highest then highest = win.n end
            end
          end
        end
        player.tracks = tracks
      end
    end
  end
  db.nextWin = highest
  TGC.BindLockouts(db)
  return db
end

function TGC.InitDB()
  if type(TGCLootDB) ~= "table" then TGCLootDB = {} end
  TGC.saved = TGCLootDB
  TGC.saved.ui = TGC.saved.ui or { minimap = 220, popup = true }
  if TGC.saved.ui.popup == nil then TGC.saved.ui.popup = true end
  TGC.saved.guilds = TGC.saved.guilds or {}
  TGC.saved.specs = TGC.saved.specs or {}
  TGC.BindGuild()
end

function TGC.BindGuild()
  if not TGC.saved then return false end
  local guild = TGC.GuildName()
  if not guild then
    if IsInGuild and IsInGuild() then return false end
    guild = "*"
  end
  TGC.saved.guilds[guild] = TGC.Sanitize(TGC.saved.guilds[guild], guild == "*" and "" or guild)
  TGC.db = TGC.saved.guilds[guild]
  return true
end

function TGC.InstallDB(db)
  db = TGC.Sanitize(db, db.guild)
  local guild = TGC.db and TGC.db.guild or ""
  if guild == "" then guild = db.guild end
  if guild == "" then guild = "*" end
  db.guild = guild == "*" and db.guild or guild
  if TGC.saved then
    local storeKey = guild == "" and "*" or guild
    if storeKey == "" then storeKey = "*" end
    TGC.saved.guilds[storeKey] = db
  end
  TGC.db = db
  if TGC.UI and TGC.UI.Refresh then TGC.UI.Refresh() end
end

function TGC.Ensure(name, class)
  local key = TGC.Key(name)
  if not key or not TGC.db then return nil end
  local display = TGC.ShortName(TGC.Clean(name, 48))
  local player = TGC.db.players[key]
  if not player then
    player = {
      name = display, class = TGC.CleanTight(class, 16), spec = "", guild = nil, joined = 0,
      weeks = {}, raids = {}, wins = {}, current = { lockout = "", tier = 0, other = 0 },
    }
    TGC.db.players[key] = player
  else
    if class and class ~= "" then player.class = TGC.CleanTight(class, 16) end
    if display:find(" ", 1, true) and not tostring(player.name):find(" ", 1, true) then player.name = display end
  end
  return player, key
end

function TGC.AddLog(stamp, by, text)
  text = TGC.Clean(text, 160)
  if text == "" or not TGC.db then return end
  TGC.db.log[#TGC.db.log + 1] = { t = stamp or TGC.Now(), by = TGC.Clean(by, 48), text = text }
  while #TGC.db.log > 60 do table.remove(TGC.db.log, 1) end
end

function TGC.OpenSheet(player, group)
  if type(player) ~= "table" then return nil end
  group = TGC.GroupId(group) or "default"
  if group == "default" then
    player.weeks = type(player.weeks) == "table" and player.weeks or {}
    player.raids = type(player.raids) == "table" and player.raids or {}
    player.wins = type(player.wins) == "table" and player.wins or {}
    player.current = type(player.current) == "table" and player.current or { lockout = "", tier = 0, other = 0 }
    return player
  end
  if type(player.tracks) ~= "table" then player.tracks = {} end
  local track = player.tracks[group]
  if type(track) ~= "table" then
    track = { weeks = {}, raids = {}, wins = {}, current = { lockout = "", tier = 0, other = 0 } }
    player.tracks[group] = track
  else
    track.weeks = type(track.weeks) == "table" and track.weeks or {}
    track.raids = type(track.raids) == "table" and track.raids or {}
    track.wins = type(track.wins) == "table" and track.wins or {}
    track.current = type(track.current) == "table" and track.current or { lockout = "", tier = 0, other = 0 }
  end
  return track
end

function TGC.RecomputeCurrent(player, lockoutId)
  local tier, other, os = 0, 0, 0
  if lockoutId and lockoutId ~= "" then
    for _, win in ipairs(player.wins) do
      if win.plus and win.lockout == lockoutId then
        if win.spec == "OS" then os = os + 1
        elseif win.tier then tier = tier + 1
        else other = other + 1 end
      end
    end
  end
  player.current = { lockout = lockoutId or "", tier = tier, other = other, os = os }
end

function TGC.Prune(db)
  if not db then return end
  while #(db.log or {}) > 60 do table.remove(db.log, 1) end
end

-- The score window does not delete attendance or awarded items. Only the short log is trimmed.
function TGC.PruneIfStale()
  local db = TGC.db
  if not db then return false end
  local before = TGC.ContentSum(db)
  TGC.Prune(db)
  if TGC.ContentSum(db) == before then return false end
  if not TGC.CanMutate() then return true end
  db.rev = (db.rev or 0) + 1
  db.updated = TGC.Now()
  db.writer = TGC.PlayerName() or db.writer or ""
  if TGC.Comm and TGC.Comm.SendSnapshot then TGC.Comm.SendSnapshot() end
  if TGC.UI and TGC.UI.Refresh then TGC.UI.Refresh() end
  return true
end

local function PushWeek(player, week)
  for _, have in ipairs(player.weeks) do
    if have == week then return false end
  end
  player.weeks[#player.weeks + 1] = week
  table.sort(player.weeks)
  return true
end

local function PushRaid(sheet, week, raidId, stamp)
  if raidId == "" then return false end
  for _, raid in ipairs(sheet.raids) do
    if raid.id == raidId then return false end
  end
  sheet.raids[#sheet.raids + 1] = { w = week, id = raidId, t = tonumber(stamp) or 0 }
  return true
end

local function EachSheet(player, visitor)
  if visitor(player) then return true end
  if type(player.tracks) == "table" then
    for name, track in pairs(player.tracks) do
      if name ~= "default" and type(track) == "table" then
        if visitor(track) then return true end
      end
    end
  end
  return false
end

function TGC.ApplyLine(line)
  local db = TGC.db
  if not db or type(line) ~= "string" then return false end
  local op, rest = line:match("^(%a)|(.*)$")
  if not op or not rest then return false end

  if op == "L" then
    local fields = TGC.Split(rest, "|")
    local id = TGC.CleanTight(fields[1], 24)
    if id == "" then return false end
    local group = TGC.GroupId(fields[5]) or TGC.ActiveGroup()
    if type(db.lockouts) ~= "table" then db.lockouts = {} end
    local lock = {
      id = id,
      label = TGC.CleanTight(fields[2], 40),
      week = math.floor(TGC.Num(fields[3])),
      started = TGC.Num(fields[4]),
    }
    db.lockouts[group] = lock
    if group == TGC.ActiveGroup() then db.lockout = lock end
    TGC.Prune(db)
    return true
  end

  if op == "A" then
    local fields = TGC.Split(rest, "|")
    local week = math.floor(TGC.Num(fields[1]))
    local lockout = TGC.CleanTight(fields[2], 24)
    local stamp = TGC.Num(fields[3])
    local group = TGC.GroupId(fields[5]) or "default"
    local changed = false
    for _, packed in ipairs(TGC.Split(fields[4] or "", ";")) do
      if packed ~= "" then
        local bits = TGC.Split(packed, "^")
        local player = TGC.Ensure(bits[2], bits[3])
        if player then
          local flag = bits[1]
          local onRoster = TGC.rosterLoaded and TGC.LookupRoster(bits[2])
          if flag == "g" or (flag == "p" and onRoster) then
            if player.guild ~= true then
              player.guild = true
              changed = true
            end
          elseif flag == "p" and TGC.rosterLoaded then
            if player.guild ~= false then
              player.guild = false
              changed = true
            end
          end
          if (player.joined or 0) == 0 then
            player.joined = stamp
            changed = true
          end
          local sheet = TGC.OpenSheet(player, group)
          if PushWeek(sheet, week) then changed = true end
          if PushRaid(sheet, week, lockout, stamp) then changed = true end
        end
      end
    end
    return changed
  end

  if op == "W" then
    local fields = TGC.Split(rest, "|")
    local player = TGC.Ensure(fields[1], fields[2])
    if not player then return false end
    local n = math.floor(TGC.Num(fields[10]))
    if n <= 0 then n = (db.nextWin or 0) + 1 end
    if n > (db.nextWin or 0) then db.nextWin = n end
    local item = math.floor(TGC.Num(fields[3]))
    local tier = fields[4] == "1"
    local lockId = TGC.CleanTight(fields[9], 24)
    local group = TGC.GroupId(fields[13]) or "default"
    local sheet = TGC.OpenSheet(player, group)
    sheet.wins[#sheet.wins + 1] = {
      w = math.floor(TGC.Num(fields[7])),
      tier = tier,
      item = item,
      t = TGC.Num(fields[8]),
      lockout = lockId,
      spec = TGC.CleanTight(fields[5], 8),
      plus = fields[6] == "1",
      n = n,
      reason = TGC.Clean(fields[11], 80),
      itemName = TGC.Clean(fields[12], 48),
    }
    TGC.RecomputeCurrent(sheet, lockId)
    if item > 0 then db.tierItems[item] = tier or nil end
    if fields[11] and TGC.Clean(fields[11], 80) ~= "" then
      TGC.AddLog(TGC.Num(fields[8]), db.writer, TGC.Clean(fields[11], 80))
    end
    return true
  end

  if op == "V" then
    local fields = TGC.Split(rest, "|")
    local key = TGC.Key(fields[1])
    local player = key and db.players[key]
    if not player then return false end
    local n = math.floor(TGC.Num(fields[2]))
    local foundSheet, foundIndex, removed
    if n > 0 then
      EachSheet(player, function(sheet)
        for index, win in ipairs(sheet.wins or {}) do
          if win.n == n then
            foundSheet, foundIndex, removed = sheet, index, win
            return true
          end
        end
      end)
    else
      local best = -1
      EachSheet(player, function(sheet)
        for index, win in ipairs(sheet.wins or {}) do
          if win.plus and (win.n or 0) >= best then
            best = win.n or 0
            foundSheet, foundIndex, removed = sheet, index, win
          end
        end
      end)
    end
    if not removed or not foundSheet then return false end
    table.remove(foundSheet.wins, foundIndex)
    TGC.RecomputeCurrent(foundSheet, removed.lockout)
    TGC.AddLog(TGC.Now(), db.writer, "Voided " .. player.name .. " item " .. tostring(removed.item) .. ". " .. TGC.Clean(fields[3], 120))
    return true
  end

  if op == "B" then
    local fields = TGC.Split(rest, "|")
    local group = TGC.GroupId(fields[1])
    if not group then return false end
    if type(db.lockouts) ~= "table" then db.lockouts = {} end
    if fields[2] and fields[2] ~= "" then
      local id = TGC.CleanTight(fields[2], 24)
      if id == "" then return false end
      local lock = {
        id = id,
        label = TGC.CleanTight(fields[3], 40),
        week = math.floor(TGC.Num(fields[4])),
        started = TGC.Num(fields[5]),
      }
      local previous = db.lockouts[group]
      if type(previous) == "table" and previous.id == lock.id and previous.label == lock.label and previous.week == lock.week and previous.started == lock.started then
        return false
      end
      db.lockouts[group] = lock
      if group == TGC.ActiveGroup() then db.lockout = lock end
      return true
    end
    if group == TGC.ActiveGroup() then return false end
    db.group = group
    if type(db.lockouts[group]) ~= "table" then
      db.lockouts[group] = { id = "", label = "", week = 0, started = 0 }
    end
    db.lockout = db.lockouts[group]
    return true
  end

  if op == "E" then
    local fields = TGC.Split(rest, "|")
    local name = TGC.ValidFullName(fields[1])
    if not name then return false end
    local class = TGC.CleanTight(fields[2], 16)
    local key = TGC.Key(name)
    local existed = key and db.players[key]
    if not existed then
      local player = TGC.Ensure(name, class)
      if not player then return false end
      player.name = name
      if fields[3] == "1" or fields[3] == "g" then player.guild = true
      elseif fields[3] == "0" or fields[3] == "p" then player.guild = false end
      return true
    end
    local changed = false
    if class ~= "" and existed.class ~= class then
      existed.class = class
      changed = true
    end
    if existed.name ~= name then
      existed.name = name
      changed = true
    end
    if fields[3] == "1" or fields[3] == "g" then
      if existed.guild ~= true then
        existed.guild = true
        changed = true
      end
    elseif fields[3] == "0" or fields[3] == "p" then
      if existed.guild ~= false then
        existed.guild = false
        changed = true
      end
    end
    return changed
  end

  if op == "C" then
    local fields = TGC.Split(rest, "|")
    local key = TGC.Key(fields[1])
    local player = key and db.players[key]
    if not player then return false end
    local raidId = fields[2] or ""
    local group = TGC.GroupId(fields[3]) or "default"
    local sheet = TGC.OpenSheet(player, group)
    if raidId == "*" then
      if #(sheet.weeks or {}) == 0 and #(sheet.raids or {}) == 0 then return false end
      sheet.weeks = {}
      sheet.raids = {}
      return true
    end
    raidId = TGC.CleanTight(raidId, 24)
    if raidId == "" then return false end
    local kept, removedWeek, changed = {}, nil, false
    for _, raid in ipairs(sheet.raids or {}) do
      if raid.id == raidId then
        changed = true
        removedWeek = raid.w
      else
        kept[#kept + 1] = raid
      end
    end
    if not changed then return false end
    sheet.raids = kept
    local still = false
    for _, raid in ipairs(sheet.raids) do
      if raid.w == removedWeek then still = true break end
    end
    if not still and removedWeek then
      local weeks = {}
      for _, week in ipairs(sheet.weeks or {}) do
        if week ~= removedWeek then weeks[#weeks + 1] = week end
      end
      sheet.weeks = weeks
    end
    return true
  end

  if op == "S" then
    local fields = TGC.Split(rest, "|")
    local player = TGC.Ensure(fields[1], nil)
    if not player then return false end
    local spec = TGC.CleanTight(fields[2], 24)
    if player.spec == spec then return false end
    player.spec = spec
    return true
  end

  if op == "F" then
    local fields = TGC.Split(rest, "|")
    local player = TGC.Ensure(fields[1], nil)
    if not player then return false end
    local guilded = fields[2] == "1"
    if player.guild == guilded then return false end
    player.guild = guilded
    return true
  end

  if op == "R" then
    local fields = TGC.Split(rest, "|")
    local item = tonumber(fields[1])
    local player = TGC.Clean(fields[2], 48)
    if not item or player == "" then return false end
    local note = TGC.Clean(fields[5], 80)
    local itemName = TGC.Clean(fields[6], 48)
    for _, reservation in ipairs(db.reservations) do
      if reservation.item == item and TGC.Key(reservation.player) == TGC.Key(player) then
        reservation.note, reservation.itemName, reservation.by, reservation.t = note, itemName, TGC.Clean(fields[3], 48), TGC.Num(fields[4])
        return true
      end
    end
    if #db.reservations >= 80 then table.remove(db.reservations, 1) end
    db.reservations[#db.reservations + 1] = {
      item = item, player = player, by = TGC.Clean(fields[3], 48), t = TGC.Num(fields[4]), note = note, itemName = itemName,
    }
    return true
  end

  if op == "X" then
    local fields = TGC.Split(rest, "|")
    local item = tonumber(fields[1])
    local key = TGC.Key(fields[2])
    for index, reservation in ipairs(db.reservations) do
      if reservation.item == item and TGC.Key(reservation.player) == key then
        table.remove(db.reservations, index)
        return true
      end
    end
    return false
  end

  if op == "G" then
    local fields = TGC.Split(rest, "|")
    db.settings.seconds = math.floor(math.max(5, math.min(180, TGC.Num(fields[1], 30))))
    db.settings.resetDay = math.floor(math.max(1, math.min(7, TGC.Num(fields[2], 2))))
    db.settings.resetHour = math.floor(math.max(0, math.min(23, TGC.Num(fields[3], 8))))
    db.settings.officerMax = math.floor(math.max(0, math.min(10, TGC.Num(fields[4], 1))))
    if fields[5] and fields[5] ~= "" then
      db.settings.weeks = TGC.ClampWeeks(fields[5])
    end
    return true
  end

  if op == "T" then
    local fields = TGC.Split(rest, "|")
    local item = tonumber(fields[1])
    if not item then return false end
    local tier = fields[2] == "1"
    local have = db.tierItems[item] and true or false
    if have == tier then return false end
    db.tierItems[item] = tier or nil
    return true
  end

  if op == "Y" or op == "J" or op == "M" then
    db.roles = TGC.CleanRoles(db.roles)
  end

  if op == "Y" then
    local fields = TGC.Split(rest, "|")
    local enchanter = TGC.Clean(fields[1], 48)
    local banker = TGC.Clean(fields[2], 48)
    if db.roles.enchanter == enchanter and db.roles.banker == banker then return false end
    db.roles.enchanter = enchanter
    db.roles.banker = banker
    return true
  end

  if op == "J" then
    local items = {}
    for _, id in ipairs(TGC.ParseIds(rest)) do items[id] = true end
    if SameIdMap(db.roles.bankItems, items) then return false end
    db.roles.bankItems = items
    return true
  end

  if op == "M" then
    local fields = TGC.Split(rest, "|")
    local name = TGC.Clean(fields[1], 48)
    local key = TGC.Key(name)
    if not key then return false end
    local index
    for muleIndex, mule in ipairs(db.roles.mules) do
      if TGC.Key(mule.name) == key then index = muleIndex break end
    end
    if (fields[2] == nil or fields[2] == "") and (fields[3] == nil or fields[3] == "") then
      if not index then return false end
      table.remove(db.roles.mules, index)
      return true
    end
    local quality = math.floor(TGC.Num(fields[2]))
    if quality < 0 then quality = 0 end
    if quality > 5 then quality = 5 end
    local items = {}
    for _, id in ipairs(TGC.ParseIds(fields[3] or "")) do items[id] = true end
    local current = index and db.roles.mules[index]
    if current and current.name == name and current.quality == quality and SameIdMap(current.items, items) then return false end
    local mule = { name = name, quality = quality, items = items }
    if index then db.roles.mules[index] = mule else db.roles.mules[#db.roles.mules + 1] = mule end
    table.sort(db.roles.mules, function(a, b) return a.name < b.name end)
    return true
  end

  if op == "N" then
    local fields = TGC.Split(rest, "|")
    local text = TGC.Clean(fields[3], 160)
    if text == "" then return false end
    TGC.AddLog(TGC.Num(fields[1]), fields[2], text)
    return true
  end

  return false
end

function TGC.Mutate(line)
  local ok, why = TGC.CanMutate()
  if not ok then
    TGC.Print(why)
    return false, why
  end
  TGC.db.writer = TGC.PlayerName() or TGC.db.writer or ""
  if not TGC.ApplyLine(line) then return false, "Nothing changed." end
  TGC.db.rev = (TGC.db.rev or 0) + 1
  TGC.db.updated = TGC.Now()
  if TGC.InGroup() then TGC.sessionDirty = true end
  if TGC.Comm and TGC.Comm.SendDelta then TGC.Comm.SendDelta(TGC.db.rev, line) end
  if TGC.UI and TGC.UI.Refresh then TGC.UI.Refresh() end
  return true
end

local function ReadSheet(player, group)
  if not player then return nil end
  if TGC.Sheet then return TGC.Sheet(player, group) end
  if not group or group == "" or group == "default" then return player end
  local tracks = player.tracks
  return tracks and tracks[group] or nil
end

local function OnThisRun(player, lockId, group)
  local sheet = ReadSheet(player, group)
  if not sheet then return false end
  for _, raid in ipairs(sheet.raids or {}) do
    if raid.id == lockId then return true end
  end
  return false
end

local function GuildBit(name, player)
  local key = TGC.Key(name)
  if TGC.rosterLoaded and key and TGC.LookupRoster(key) then return "g" end
  if player and player.guild ~= nil then return player.guild and "g" or "p" end
  if not TGC.rosterLoaded then return "u" end
  return "p"
end

local function PackAttendance(pending, week, lockId, stamp, group)
  local lines, batch = {}, nil
  local function flush()
    if batch then
      lines[#lines + 1] = string.format("A|%d|%s|%d|%s|%s", week, lockId, stamp, batch, group)
      batch = nil
    end
  end
  for _, person in ipairs(pending) do
    local combined = batch and (batch .. ";" .. person) or person
    local probe = string.format("A|%d|%s|%d|%s|%s", week, lockId, stamp, combined, group)
    if #probe > 230 and batch then
      flush()
      batch = person
    else
      batch = combined
    end
  end
  flush()
  return lines
end

function TGC.BuildAttendanceLines()
  local lock = TGC.CurrentLockout()
  local group = TGC.ActiveGroup()
  local week = lock.week
  local stamp = TGC.Now()
  local pending, skipped = {}, 0
  for _, member in ipairs(TGC.GroupRoster()) do
    local name = TGC.ValidFullName(member.name)
    if not name then
      skipped = skipped + 1
    else
      local key = TGC.Key(name)
      local player = key and TGC.db.players[key]
      if not OnThisRun(player, lock.id, group) then
        pending[#pending + 1] = GuildBit(name, player) .. "^" .. TGC.CleanTight(name, 40) .. "^" .. TGC.CleanTight(member.class, 16)
      end
    end
  end
  return PackAttendance(pending, week, lock.id, stamp, group), skipped
end

function TGC.AttendanceDraft()
  local rows = {}
  for _, member in ipairs(TGC.GroupRoster()) do
    local full = TGC.ValidFullName(member.name)
    local key = full and TGC.Key(full) or nil
    local player = key and TGC.db and TGC.db.players[key]
    local guild = nil
    if TGC.rosterLoaded and key and TGC.LookupRoster(key) then guild = true
    elseif player and player.guild ~= nil then guild = player.guild and true or false
    elseif TGC.rosterLoaded then guild = false end
    rows[#rows + 1] = {
      unit = member.name,
      name = full or "",
      class = member.class,
      guild = guild,
      key = member.key,
    }
  end
  return rows
end

function TGC.SaveAttendance(entries)
  local ok, why = TGC.CanMutate()
  if not ok then
    TGC.Print(why)
    return false, why
  end
  local lock = TGC.CurrentLockout()
  local group = TGC.ActiveGroup()
  local week = lock.week
  local stamp = TGC.Now()
  local seen, pending, skipped = {}, {}, 0
  for _, entry in ipairs(entries or {}) do
    local raw = type(entry) == "string" and entry or (entry and entry.name)
    local name = TGC.ValidFullName(raw)
    if not name then
      if raw and TGC.Clean(raw, 48) ~= "" then skipped = skipped + 1 end
    else
      local key = TGC.Key(name)
      if seen[key] then
        TGC.Print("Two rows use the name \"" .. name .. "\". Attendance was not saved.")
        return false
      end
      seen[key] = true
      local player = TGC.db.players[key]
      if not OnThisRun(player, lock.id, group) then
        local class = type(entry) == "table" and entry.class or (player and player.class) or ""
        local guilded
        if type(entry) == "table" and entry.guild ~= nil then
          guilded = entry.guild and "g" or "p"
        else
          guilded = GuildBit(name, player)
        end
        pending[#pending + 1] = guilded .. "^" .. TGC.CleanTight(name, 40) .. "^" .. TGC.CleanTight(class, 16)
      end
    end
  end
  if #pending == 0 then
    if skipped > 0 then
      TGC.Print(skipped .. (skipped == 1 and " name needs" or " names need") .. " a first and last name. Nothing else was new.")
    else
      TGC.Print("Attendance is already recorded for this week.")
    end
    return skipped == 0
  end
  local lines = PackAttendance(pending, week, lock.id, stamp, group)
  for _, line in ipairs(lines) do TGC.Mutate(line) end
  local extra = ""
  if skipped > 0 then extra = " " .. skipped .. (skipped == 1 and " name still needs" or " names still need") .. " a first and last name." end
  TGC.Print("Attendance saved for " .. #pending .. "." .. extra)
  return true
end

function TGC.Say(lines, warning)
  local index = 1
  local function step()
    local line = lines[index]
    if not line then return end
    index = index + 1
    TGC.Announce(line, warning)
    if C_Timer and lines[index] then C_Timer.After(0.35, step) end
  end
  step()
end

function TGC.Announce(message, warning)
  message = tostring(message or "")
  if #message > 250 then message = message:sub(1, 250) end
  local channel
  local home = LE_PARTY_CATEGORY_HOME or 1
  local instance = LE_PARTY_CATEGORY_INSTANCE or 2
  if IsInGroup and IsInGroup(instance) and not IsInGroup(home) then channel = "INSTANCE_CHAT"
  elseif IsInRaid and IsInRaid() then
    if warning and (UnitIsGroupLeader("player") or UnitIsGroupAssistant("player")) then channel = "RAID_WARNING"
    else channel = "RAID" end
  elseif TGC.InGroup() then channel = "PARTY" end
  if not channel then
    TGC.Print(message)
    return
  end
  if TGC.ChatLocked() then
    TGC.Print("Chat is locked until the fight ends. Not sent: " .. message)
    return
  end
  local send = (C_ChatInfo and C_ChatInfo.SendChatMessage) or SendChatMessage
  if not send or not pcall(send, message, channel) then
    TGC.Print("Couldn't send: " .. message)
  end
end

function TGC.AnnounceReservations()
  local lines = {}
  for _, reservation in ipairs(TGC.db.reservations or {}) do
    local name = reservation.itemName ~= "" and reservation.itemName or ("item " .. tostring(reservation.item))
    local note = reservation.note ~= "" and (" (" .. reservation.note .. ")") or ""
    lines[#lines + 1] = "Reserved: " .. name .. " — " .. reservation.player .. note
  end
  if #lines == 0 then return end
  TGC.Say(lines, false)
end

function TGC.StartLockout(label)
  local ok, why = TGC.CanMutate()
  if not ok then
    TGC.Print(why)
    return false, why
  end
  label = TGC.CleanTight(label, 40)
  if label == "" then label = "Raid" end
  local stamp = TGC.Now()
  local group = TGC.ActiveGroup()
  local id = string.format("%x%04x", stamp % 1048576, math.random(0, 65535))
  local worked, err = TGC.Mutate(string.format("L|%s|%s|%d|%d|%s", id, label, TGC.CurrentWeek(), stamp, group))
  if not worked then return false, err end
  local lines, skipped = TGC.BuildAttendanceLines()
  for _, line in ipairs(lines) do TGC.Mutate(line) end
  TGC.AnnounceReservations()
  local when = TGC.FormatWhen(stamp)
  local where = group == "default" and "" or (" Group " .. group .. ".")
  TGC.Print("Lockout \"" .. label .. "\" started" .. (when ~= "" and (" at " .. when) or "") .. ". Current raid items reset." .. where)
  if skipped > 0 then
    TGC.Print(skipped .. (skipped == 1 and " raider needs" or " raiders need") .. " a first and last name before attendance is saved.")
  end
  local announced = when ~= "" and when or "now"
  local groupNote = group == "default" and "" or (" (" .. group .. ")")
  TGC.Announce("TGC Loot is tracking " .. label .. groupNote .. ". Started " .. announced .. ".", false)
  if TGC.UI and TGC.UI.ShowAttendance then TGC.UI.ShowAttendance() end
  return true
end

function TGC.BeginTracking(label)
  local ok, why = TGC.CanMutate()
  if not ok then
    TGC.Print(why)
    return false, why
  end
  local lock = TGC.db and TGC.db.lockout
  if lock and lock.id ~= "" then
    local when = TGC.FormatWhen(lock.started)
    TGC.Print("This run is already open" .. (when ~= "" and (" (" .. when .. ").") or "."))
  else
    label = TGC.CleanTight(label, 40)
    if label == "" then label = "Raid" end
    if not TGC.StartLockout(label) then return false end
  end
  if TGC.UI and TGC.UI.ShowAttendance then TGC.UI.ShowAttendance() end
  return true
end

function TGC.RecordAttendance()
  local ok, why = TGC.CanMutate()
  if not ok then
    TGC.Print(why)
    return false, why
  end
  if TGC.UI and TGC.UI.ShowAttendance then
    TGC.UI.ShowAttendance()
    return true
  end
  local lines, skipped = TGC.BuildAttendanceLines()
  for _, line in ipairs(lines) do TGC.Mutate(line) end
  if skipped > 0 then
    TGC.Print(skipped .. (skipped == 1 and " raider needs" or " raiders need") .. " a first and last name before attendance is saved.")
  elseif #lines == 0 then
    TGC.Print("Attendance is already recorded for this week.")
  end
  return true
end

function TGC.ShouldOfferTrack()
  if not TGC.InGroup() then return false end
  if not TGC.IsRaidLeader() then return false end
  if not TGC.IsOfficer() then return false end
  -- A missing loot-method API still prompts. A known non-master method does not.
  if TGC.Loot and TGC.Loot.Method then
    if TGC.Loot.Method() == false then return false end
  end
  return true
end

function TGC.UseGroup(name)
  local group = TGC.GroupId(name)
  if not group then
    TGC.Print("A raid group id uses letters, numbers, and dashes, such as default or alt.")
    return false
  end
  if group == TGC.ActiveGroup() then
    TGC.Print("Already on raid group " .. group .. ".")
    return true
  end
  local worked, err = TGC.Mutate("B|" .. group)
  if worked then TGC.Print("Raid group is now " .. group .. ". Scores and attendance for other groups stay separate.") end
  return worked, err
end

function TGC.AddPlayer(name, class, isGuild)
  local full = TGC.ValidFullName(name)
  if not full then
    TGC.Print("Add a player with a first and last name.")
    return false
  end
  local flag = ""
  if isGuild == true then flag = "1"
  elseif isGuild == false then flag = "0" end
  return TGC.Mutate("E|" .. full .. "|" .. TGC.CleanTight(class, 16) .. "|" .. flag)
end

function TGC.SetSpec(name, spec)
  name = TGC.Clean(name, 48)
  if name == "" then return false end
  return TGC.Mutate("S|" .. name .. "|" .. TGC.CleanTight(spec, 24))
end

function TGC.AttendOne(name, class, isGuild)
  local full = TGC.ValidFullName(name)
  if not full then
    TGC.Print("Attendance needs a first and last name.")
    return false
  end
  return TGC.SaveAttendance({ { name = full, class = class, guild = isGuild } })
end

function TGC.RemoveAttendance(name, raidId)
  name = TGC.Clean(name, 48)
  raidId = TGC.CleanTight(raidId, 24)
  if name == "" or raidId == "" then return false end
  return TGC.Mutate("C|" .. name .. "|" .. raidId .. "|" .. TGC.ActiveGroup())
end

function TGC.ClearAttendance(name)
  name = TGC.Clean(name, 48)
  if name == "" then return false end
  return TGC.Mutate("C|" .. name .. "|*|" .. TGC.ActiveGroup())
end

local function NoteWeek(found, week, stamp, key)
  week = math.floor(tonumber(week) or 0)
  if week <= 0 then return end
  local row = found[week]
  if not row then
    row = { week = week, id = TGC.WeekLockId(week), t = 0, count = 0, who = {} }
    found[week] = row
  end
  stamp = tonumber(stamp) or 0
  if stamp > 0 and (row.t == 0 or stamp < row.t) then row.t = stamp end
  if key and not row.who[key] then
    row.who[key] = true
    row.count = row.count + 1
  end
end

local function CollectWeeks(sheet, found, key)
  local seen = {}
  for _, raid in ipairs(sheet.raids or {}) do
    local week = math.floor(tonumber(raid.w) or 0)
    NoteWeek(found, week, raid.t, key)
    if week > 0 then seen[week] = true end
  end
  for _, week in ipairs(sheet.weeks or {}) do
    week = math.floor(tonumber(week) or 0)
    if week > 0 and not seen[week] then NoteWeek(found, week, 0, key) end
  end
end

-- Lockouts for one raid group, newest week first. A player counts once per week.
function TGC.AttendanceWeeks(group)
  if not TGC.db or type(TGC.db.players) ~= "table" then return {} end
  group = TGC.GroupId(group) or TGC.ActiveGroup()
  local found = {}
  for key, player in pairs(TGC.db.players) do
    if type(player) == "table" then
      CollectWeeks(TGC.Sheet(player, group), found, key)
    end
  end
  local settings = TGC.db.settings or {}
  local list = {}
  for _, row in pairs(found) do
    row.who = nil
    row.when = TGC.FormatWhen(TGC.WeekStart(row.week, settings.resetDay, settings.resetHour))
    list[#list + 1] = row
  end
  table.sort(list, function(a, b) return a.week > b.week end)
  return list
end

-- Who was recorded present in one lockout week, sorted by name.
function TGC.WeekAttendees(week, group)
  if not TGC.db or type(TGC.db.players) ~= "table" then return {} end
  week = math.floor(tonumber(week) or 0)
  if week <= 0 then return {} end
  group = TGC.GroupId(group) or TGC.ActiveGroup()
  local weekNow = TGC.CurrentWeek()
  local rows = {}
  for key, player in pairs(TGC.db.players) do
    if type(player) == "table" then
      local sheet = TGC.Sheet(player, group)
      local stamp, present = nil, false
      for _, raid in ipairs(sheet.raids or {}) do
        if math.floor(tonumber(raid.w) or 0) == week then
          present = true
          local t = tonumber(raid.t) or 0
          if not stamp or (t > 0 and (stamp == 0 or t < stamp)) then stamp = t end
        end
      end
      if not present then
        for _, have in ipairs(sheet.weeks or {}) do
          if math.floor(tonumber(have) or 0) == week then
            present = true
            break
          end
        end
      end
      if present then
        local attended = select(1, TGC.TrackStats(sheet, weekNow, false))
        rows[#rows + 1] = {
          key = key,
          name = player.name or key,
          class = player.class or "",
          t = stamp or 0,
          when = TGC.FormatWhen(stamp),
          rank = TGC.DisplayRank(key, player, attended),
        }
      end
    end
  end
  table.sort(rows, function(a, b) return (a.name or "") < (b.name or "") end)
  return rows
end

function TGC.AttendanceRows(name, group)
  local key = TGC.Key(name)
  local player = key and TGC.db and TGC.db.players[key]
  if not player then return {} end
  group = TGC.GroupId(group) or TGC.ActiveGroup()
  local sheet = ReadSheet(player, group) or {}
  local rows = {}
  for _, raid in ipairs(sheet.raids or {}) do
    rows[#rows + 1] = { id = raid.id, week = raid.w, t = raid.t or 0, when = TGC.FormatWhen(raid.t) }
  end
  table.sort(rows, function(a, b)
    if (a.t or 0) ~= (b.t or 0) then return (a.t or 0) > (b.t or 0) end
    return (a.id or "") < (b.id or "")
  end)
  return rows
end

function TGC.DeclareSpec(text)
  text = TGC.CleanTight(text, 24)
  local name = TGC.PlayerName()
  if not name then return false, "Your character name isn't available yet." end
  if TGC.saved then TGC.saved.specs[TGC.Key(name)] = text end
  if TGC.CanMutate() then return TGC.Mutate("S|" .. TGC.Clean(name, 48) .. "|" .. text) end
  if TGC.Comm and TGC.Comm.Queue then
    TGC.Comm.Queue("P~" .. text, "roll")
    TGC.Comm.Queue("P~" .. text, "data")
  end
  TGC.Print("Main spec saved on this character. The raid leader's addon records it for the guild.")
  return true
end

function TGC.SaveSettings(seconds, day, hour, officerMax, weeks)
  local current = TGC.db and TGC.db.settings or {}
  return TGC.Mutate(string.format("G|%d|%d|%d|%d|%d",
    math.floor(tonumber(seconds) or 30),
    math.floor(tonumber(day) or 2),
    math.floor(tonumber(hour) or 15),
    math.floor(tonumber(officerMax) or 1),
    TGC.ClampWeeks(weeks or current.weeks)))
end

function TGC.SaveWindow(weeks)
  weeks = TGC.ClampWeeks(weeks)
  if not TGC.db then return false, "Loot record is still loading." end
  if weeks == TGC.WindowWeeks() then
    TGC.Print("The score already uses the last " .. weeks .. (weeks == 1 and " week." or " weeks."))
    return true
  end
  local settings = TGC.db.settings or {}
  local worked, err = TGC.SaveSettings(settings.seconds, settings.resetDay, settings.resetHour, settings.officerMax, weeks)
  if worked then
    TGC.Print("The score now uses the last " .. weeks .. (weeks == 1 and " week." or " weeks.") .. " Older attendance and items stay in the record.")
  end
  return worked, err
end

function TGC.SaveRoles(enchanter, banker)
  return TGC.Mutate("Y|" .. TGC.Clean(enchanter, 48) .. "|" .. TGC.Clean(banker, 48))
end

function TGC.SaveBankItems(text)
  local ids = TGC.ParseIds(text)
  local packed = {}
  for _, id in ipairs(ids) do packed[#packed + 1] = tostring(id) end
  return TGC.Mutate("J|" .. table.concat(packed, ","))
end

function TGC.SaveMule(name, quality, text)
  name = TGC.Clean(name, 48)
  if name == "" then
    TGC.Print("Name the pack mule.")
    return false
  end
  quality = math.floor(tonumber(quality) or 0)
  if quality < 0 then quality = 0 end
  if quality > 5 then quality = 5 end
  local packed = {}
  for _, id in ipairs(TGC.ParseIds(text)) do packed[#packed + 1] = tostring(id) end
  return TGC.Mutate(string.format("M|%s|%d|%s", name, quality, table.concat(packed, ",")))
end

function TGC.RemoveMule(name)
  name = TGC.Clean(name, 48)
  if name == "" then return false end
  return TGC.Mutate("M|" .. name)
end

function TGC.RoleSummary()
  local roles = TGC.db and TGC.db.roles or {}
  local parts = {}
  if (roles.enchanter or "") ~= "" then parts[#parts + 1] = "Enchanter " .. roles.enchanter end
  if (roles.banker or "") ~= "" then parts[#parts + 1] = "Banker " .. roles.banker end
  for _, mule in ipairs(roles.mules or {}) do
    local bits = mule.name or ""
    if (mule.quality or 0) > 0 then bits = bits .. " quality " .. mule.quality end
    local ids = {}
    for id in pairs(mule.items or {}) do ids[#ids + 1] = tostring(id) end
    table.sort(ids, function(a, b) return tonumber(a) < tonumber(b) end)
    if #ids > 0 then bits = bits .. " items " .. table.concat(ids, ",") end
    parts[#parts + 1] = bits
  end
  if #parts == 0 then return "No enchanter, banker, or pack mule set." end
  return table.concat(parts, ". ") .. "."
end

function TGC.SetGuildFlag(name, isGuild)
  return TGC.Mutate("F|" .. TGC.Clean(name, 48) .. "|" .. (isGuild and "1" or "0"))
end

function TGC.AddReservation(link, player, note)
  local item = TGC.ItemID(link)
  if not item then return false, TGC.Print("Paste an item link or item id.") end
  player = TGC.Clean(player, 48)
  if player == "" then return false, TGC.Print("Name the player the item is reserved for.") end
  local itemName = TGC.ItemNameFromLink(link)
  return TGC.Mutate(table.concat({
    "R", tostring(item), player, TGC.Clean(TGC.PlayerName(), 48), tostring(TGC.Now()),
    TGC.Clean(note, 80), TGC.Clean(itemName, 48),
  }, "|"))
end

function TGC.RemoveReservation(item, player)
  return TGC.Mutate("X|" .. tostring(item) .. "|" .. TGC.Clean(player, 48))
end

function TGC.VoidWin(name, n, reason)
  reason = TGC.Clean(reason, 120)
  if reason == "" then
    TGC.Print("A void needs a reason. It is recorded and is not a normal undo.")
    return false
  end
  return TGC.Mutate("V|" .. TGC.Clean(name, 48) .. "|" .. tostring(n or 0) .. "|" .. reason)
end

function TGC.AddPlayerItem(name, class, itemText, kind)
  local ok, why = TGC.CanMutate()
  if not ok then
    TGC.Print(why)
    return false, why
  end
  itemText = type(itemText) == "string" and itemText or ""
  local itemID = TGC.ItemID(itemText) or 0
  local itemName = TGC.ItemNameFromLink(itemText)
  if itemName == "" and itemID > 0 then
    local resolved
    if C_Item and C_Item.GetItemInfo then
      local ok, info = pcall(C_Item.GetItemInfo, itemID)
      if ok and type(info) == "string" then resolved = info end
    end
    if not resolved and GetItemInfo then
      local ok, info = pcall(GetItemInfo, itemID)
      if ok and type(info) == "string" then resolved = info end
    end
    if type(resolved) == "string" and resolved ~= "" then itemName = resolved end
  end
  if itemName == "" then itemName = TGC.Clean(itemText, 48) end
  if itemName == "" then
    TGC.Print("Enter an item name or Ctrl-click an item.")
    return false
  end
  if kind ~= "tier" and kind ~= "os" then kind = "piece" end
  local line = TGC.AwardLine(name, class or "", itemID, kind == "tier", kind == "os" and "OS" or "MS", true, TGC.CurrentLockout().id, "Added from the player window", itemName)
  if not TGC.Mutate(line) then return false end
  TGC.Print("Added " .. itemName .. " for " .. tostring(name) .. ". Scores updated.")
  return true
end

function TGC.AwardLine(name, class, item, tier, spec, plus, lockout, reason, itemName)
  local n = (TGC.db.nextWin or 0) + 1
  return "W|" .. table.concat({
    TGC.Clean(name, 40),
    TGC.CleanTight(class, 16),
    tostring(item or 0),
    tier and "1" or "0",
    TGC.CleanTight(spec, 8),
    plus and "1" or "0",
    tostring(TGC.CurrentWeek()),
    tostring(TGC.Now()),
    TGC.CleanTight(lockout, 24),
    tostring(n),
    TGC.Clean(reason, 60),
    TGC.Clean(itemName, 32),
    TGC.ActiveGroup(),
  }, "|")
end

function TGC.History()
  local list = {}
  local group = TGC.ActiveGroup()
  for _, player in pairs(TGC.db and TGC.db.players or {}) do
    local sheet = ReadSheet(player, group) or player
    for _, win in ipairs(sheet.wins or {}) do
      list[#list + 1] = {
        name = player.name, key = TGC.Key(player.name), class = player.class,
        item = win.item, itemName = win.itemName, tier = win.tier, plus = win.plus,
        spec = win.spec, t = win.t, n = win.n, reason = win.reason, week = win.w,
      }
    end
  end
  table.sort(list, function(a, b)
    if (a.t or 0) ~= (b.t or 0) then return (a.t or 0) > (b.t or 0) end
    return (a.n or 0) > (b.n or 0)
  end)
  return list
end

function TGC.Detail(row)
  if not row then return "" end
  local status = row.rank
  if not status or status == "" then status = TGC.StatusName(row.status or row.statusLetter) end
  local how = ""
  if row.currentOnly then
    how = " History is off because a PUG is rolling."
  elseif row.status == "new" or row.statusLetter == "N" then
    how = string.format(" Uses average %s or personal %s, whichever is higher.",
      TGC.FormatScore(row.guildAvg), TGC.FormatScore(row.personal))
  end
  return string.format("%s. Current %d. Rate %s (%d contested wins / %d weeks). Score %s.%s",
    status, row.current or 0, TGC.FormatScore(row.rate), row.wins or 0, row.weeks or 0,
    TGC.FormatScore(row.score), how)
end

function TGC.RosterRows()
  if not TGC.db then return {} end
  local weekNow = TGC.CurrentWeek()
  local group = TGC.ActiveGroup()
  local lock = TGC.CurrentLockout().id
  local isGuild = function(key, player) return TGC.PlayerIsGuild(key, player) end
  local tierAvg = TGC.GuildAverage(TGC.db.players, weekNow, true, isGuild, group)
  local otherAvg = TGC.GuildAverage(TGC.db.players, weekNow, false, isGuild, group)
  local osAvg = TGC.GuildAverage(TGC.db.players, weekNow, "OS", isGuild, group)
  local rows, seen = {}, {}
  local function add(key, player, name, class)
    if not key or seen[key] then return end
    seen[key] = true
    player = player or { name = name, class = class, spec = "", weeks = {}, wins = {}, raids = {}, current = {} }
    local sheet = ReadSheet(player, group) or player
    local inGuild = isGuild(key, player) and true or false
    local weeks, tierWins, tierPersonal, raids = TGC.TrackStats(sheet, weekNow, true)
    local _, otherWins, otherPersonal = TGC.TrackStats(sheet, weekNow, false)
    local _, osWins, osPersonal = TGC.TrackStats(sheet, weekNow, "OS")
    local pugRole = TGC.IsPugPlayer(key, player)
    local function rateStatus(personal, average)
      return TGC.MemberStatus(inGuild, (personal or 0) > (average or 0), weeks, pugRole)
    end
    local tierRate = TGC.EffectiveRate(rateStatus(tierPersonal, tierAvg), tierPersonal, tierAvg)
    local otherRate = TGC.EffectiveRate(rateStatus(otherPersonal, otherAvg), otherPersonal, otherAvg)
    local osRate = TGC.EffectiveRate(rateStatus(osPersonal, osAvg), osPersonal, osAvg)
    local own = rateStatus(tierPersonal, tierAvg) == "established"
      or rateStatus(otherPersonal, otherAvg) == "established"
      or rateStatus(osPersonal, osAvg) == "established"
    local status = TGC.MemberStatus(inGuild, own)
    rows[#rows + 1] = {
      key = key, name = player.name or name, class = player.class or class, spec = player.spec or "",
      status = status, rank = TGC.DisplayRank(key, player, weeks), weeks = weeks, raids = raids, guild = inGuild,
      tierWins = tierWins, otherWins = otherWins, osWins = osWins,
      tierRate = tierRate, otherRate = otherRate, osRate = osRate,
      tierCurrent = TGC.PlayerCurrent(sheet, lock, true),
      otherCurrent = TGC.PlayerCurrent(sheet, lock, false),
      osCurrent = TGC.PlayerCurrent(sheet, lock, "OS"),
      tierScore = TGC.ScoreOf(TGC.PlayerCurrent(sheet, lock, true), tierRate, false),
      otherScore = TGC.ScoreOf(TGC.PlayerCurrent(sheet, lock, false), otherRate, false),
      osScore = TGC.ScoreOf(TGC.PlayerCurrent(sheet, lock, "OS"), osRate, false),
      guildAvg = otherAvg, personal = otherPersonal, wins = otherWins,
    }
  end
  for key, player in pairs(TGC.db.players) do add(key, player) end
  for _, member in ipairs(TGC.GroupRoster()) do
    add(member.key, TGC.db.players[member.key], member.name, member.class)
  end
  table.sort(rows, function(a, b) return (a.name or "") < (b.name or "") end)
  return rows
end

-- Contested wins inside the scoring window. Those are the items in the score. Older wins stay stored.
function TGC.ScoreHistory(key)
  if not TGC.db or not key then return {} end
  local player = TGC.db.players[key]
  if type(player) ~= "table" then return {} end
  local sheet = ReadSheet(player, TGC.ActiveGroup()) or player
  local weekNow = TGC.CurrentWeek()
  local list = {}
  for _, win in ipairs(sheet.wins or {}) do
    if win.plus and TGC.InWindow(win.w, weekNow) then
      local kind = "MS piece"
      if win.spec == "OS" then kind = "OS"
      elseif win.tier then kind = "MS tier" end
      local name = type(win.itemName) == "string" and win.itemName or ""
      if name == "" then name = "item " .. tostring(win.item or "") end
      list[#list + 1] = {
        itemName = name,
        kind = kind,
        week = win.w,
        thisWeek = win.w == weekNow,
        t = win.t or 0,
        when = TGC.FormatWhen(win.t),
        n = win.n or 0,
      }
    end
  end
  table.sort(list, function(a, b)
    if a.t ~= b.t then return a.t > b.t end
    return a.n > b.n
  end)
  return list
end

function TGC.ClearRecord()
  local ok, why = TGC.CanMutate()
  if not ok then
    TGC.Print(why)
    return false, why
  end
  local previous = TGC.db
  local fresh = TGC.NewDB(previous.guild)
  local settings = type(previous.settings) == "table" and previous.settings or {}
  fresh.settings.seconds = tonumber(settings.seconds) or fresh.settings.seconds
  fresh.settings.resetDay = tonumber(settings.resetDay) or fresh.settings.resetDay
  fresh.settings.resetHour = tonumber(settings.resetHour) or fresh.settings.resetHour
  fresh.settings.officerMax = tonumber(settings.officerMax) or fresh.settings.officerMax
  fresh.settings.weeks = TGC.ClampWeeks(settings.weeks)
  if type(previous.roles) == "table" then fresh.roles = previous.roles end
  fresh.group = TGC.ActiveGroup()
  fresh.rev = (previous.rev or 0) + 1
  fresh.updated = TGC.Now()
  fresh.writer = TGC.PlayerName() or ""
  if TGC.saved then TGC.saved.awardLinks = {} end
  TGC.sessionDirty = false
  TGC.pendingSnapshot = nil
  TGC.InstallDB(fresh)
  if TGC.Comm and TGC.Comm.SendSnapshot then TGC.Comm.SendSnapshot() end
  if TGC.UI and TGC.UI.HideHistory then TGC.UI.HideHistory() end
  if TGC.UI and TGC.UI.HideAttendanceHistory then TGC.UI.HideAttendanceHistory() end
  TGC.Print("Cleared the loot record. Players, attendance, and awarded items are gone. Revision " .. fresh.rev .. " was sent.")
  return true
end

function TGC.ExportRecord()
  if not TGC.IsOfficer() then
    return nil, "Only an officer or a higher rank can export the loot record."
  end
  if not TGC.db then return nil, "Loot record is still loading." end
  return TGC.Encode(TGC.db)
end

local IMPORT_WHY = {
  empty = "Paste a loot record first.",
  ["too large"] = "That record is too large to import.",
  version = "That text is not a TGC Loot record.",
}

function TGC.ImportRecord(text)
  if not TGC.IsOfficer() then
    TGC.Print("Only an officer or a higher rank can import a loot record.")
    return false
  end
  local ok, why = TGC.CanMutate()
  if not ok then
    TGC.Print(why)
    return false, why
  end
  if type(text) ~= "string" then text = "" end
  text = text:gsub("\r", ""):gsub("^%s+", ""):gsub("%s+$", "")
  local db, err = TGC.Decode(text)
  if not db then
    TGC.Print(IMPORT_WHY[err] or "That text is not a TGC Loot record.")
    return false
  end
  return TGC.ReplaceDB(db)
end

function TGC.ReplaceDB(incoming)
  local ok, why = TGC.CanMutate()
  if not ok then
    TGC.Print(why)
    return false, why
  end
  if type(incoming) ~= "table" or type(incoming.players) ~= "table" then
    TGC.Print("That text is not a TGC Loot record.")
    return false
  end
  incoming.rev = math.max((TGC.db.rev or 0) + 1, incoming.rev or 0)
  incoming.updated = TGC.Now()
  incoming.writer = TGC.PlayerName() or ""
  if TGC.db.guild and TGC.db.guild ~= "" then incoming.guild = TGC.db.guild end
  if TGC.InGroup() then TGC.sessionDirty = true end
  TGC.InstallDB(incoming)
  if TGC.Comm and TGC.Comm.SendSnapshot then TGC.Comm.SendSnapshot() end
  TGC.Print("Replaced the loot record and sent revision " .. incoming.rev .. ".")
  return true
end

function TGC.AcceptSnapshot(db, sender)
  if not db or not TGC.db then return end
  if TGC.db.guild ~= "" and db.guild ~= "" and db.guild ~= TGC.db.guild then
    TGC.Debug("Rejected a snapshot for " .. tostring(db.guild))
    return
  end
  if not TGC.SenderIsOfficer(sender) then
    TGC.Debug("Rejected a snapshot from " .. tostring(sender))
    return
  end
  if db.rev < (TGC.db.rev or 0) then return end
  if db.rev == (TGC.db.rev or 0) then
    if TGC.ContentSum(db) ~= TGC.ContentSum(TGC.db) then
      -- Guild master beats an officer when both copies claim the same revision.
      if TGC.SenderIsGuildMaster(sender) and not TGC.IsGuildMaster() then
        if TGC.db.guild ~= "" then db.guild = TGC.db.guild end
        TGC.sessionDirty = false
        TGC.pendingSnapshot = nil
        TGC.InstallDB(db)
        TGC.Print("Loot record replaced with the guild master's copy (revision " .. db.rev .. ").")
        return
      end
      TGC.Print(TGC.ShortName(sender) .. " also has revision " .. db.rev .. ", but the contents differ.")
    end
    return
  end
  if TGC.sessionDirty and TGC.IsRaidLeader() then
    TGC.pendingSnapshot = db
    TGC.Print(TGC.ShortName(sender) .. " has a newer loot record (revision " .. db.rev .. "). /tgcloot pull takes it. Your changes this session were left in place.")
    return
  end
  if TGC.db.guild ~= "" then db.guild = TGC.db.guild end
  TGC.InstallDB(db)
  TGC.Print("Loot record updated from " .. TGC.ShortName(sender) .. " (revision " .. db.rev .. ").")
end

function TGC.PullSnapshot()
  if not TGC.pendingSnapshot then
    TGC.Print("There is no newer record waiting.")
    return
  end
  local ok, why = TGC.CanMutate()
  if not ok then
    TGC.Print(why)
    return
  end
  local db = TGC.pendingSnapshot
  TGC.pendingSnapshot = nil
  TGC.sessionDirty = false
  if TGC.db.guild ~= "" then db.guild = TGC.db.guild end
  TGC.InstallDB(db)
  TGC.Print("Took the newer loot record, revision " .. db.rev .. ".")
end

function TGC.LogicTest()
  local savedDb, savedNow = TGC.db, TGC._now
  local function run()
  TGC.db = TGC.NewDB("Test Guild")
  TGC._now = 1700000000
  TGC.db.writer = "Officer"
  local function apply(text) return TGC.ApplyLine(text) end
  if not apply("L|lock1|MC|100|1700000000") then return false, "lockout" end
  if TGC.db.lockout.id ~= "lock1" or TGC.db.lockout.week ~= 100 then return false, "lockout fields" end
  if not apply("A|97|old1|10|g^Ada^WARRIOR") then return false, "attend 97" end
  if not apply("A|98|old2|10|g^Ada^WARRIOR") then return false, "attend 98" end
  if not apply("A|99|old3|10|g^Ada^WARRIOR") then return false, "attend 99" end
  if not apply("A|100|lock1|10|g^Ada^WARRIOR;g^Bea^PRIEST;p^Gus^MAGE") then return false, "attend raid" end
  local ada = TGC.db.players[TGC.Key("Ada")]
  local bea = TGC.db.players[TGC.Key("Bea")]
  local gus = TGC.db.players[TGC.Key("Gus")]
  if not ada or not ada.guild or #ada.weeks ~= 4 then return false, "ada weeks " .. tostring(ada and #ada.weeks) end
  if not bea or not bea.guild or not gus or gus.guild ~= nil then return false, "guild flags" end
  if not apply("W|Ada|WARRIOR|123|0|MS|1|97|11|old1|1||Bone") then return false, "win" end
  if not apply("W|Ada|WARRIOR|456|1|MS|1|100|12|lock1|2||Tier") then return false, "tier win" end
  if ada.current.tier ~= 1 or ada.current.other ~= 0 or ada.current.lockout ~= "lock1" then
    return false, "current counts"
  end
  if not apply("W|Bea|PRIEST|789|0|MS|0|100|13|lock1|3||Free") then return false, "free" end
  if bea.current.other ~= 0 or bea.current.tier ~= 0 then return false, "free counted" end
  if not TGC.db.tierItems[456] or TGC.db.tierItems[123] then return false, "tier memory" end
  if not apply("V|Ada|2|misclick") then return false, "void" end
  if ada.current.tier ~= 0 then return false, "void cleared current" end
  for _, win in ipairs(ada.wins) do
    if win.n == 2 then return false, "void removed win" end
  end
  local again = TGC.Decode(TGC.Encode(TGC.db))
  if not again or TGC.ContentSum(again) ~= TGC.ContentSum(TGC.db) then return false, "applied record did not round-trip" end
  if not apply("R|19019|Ada|Officer|14|held|Thunderfury") then return false, "reserve" end
  if not apply("S|Bea|Holy") then return false, "spec" end
  if bea.spec ~= "Holy" then return false, "spec saved" end
  if apply("S|Bea|Holy") then return false, "spec no-op should not count as a change" end
  if not apply("G|40|2|15|1") then return false, "settings" end
  if TGC.db.settings.seconds ~= 40 then return false, "seconds" end
  if TGC.db.settings.weeks ~= 6 then return false, "default weeks" end
  if not apply("G|40|2|15|1|8") then return false, "weeks" end
  if TGC.db.settings.weeks ~= 8 or TGC.WindowWeeks() ~= 8 then return false, "weeks saved" end
  if not apply("G|40|2|15|1|6") then return false, "weeks restored" end
  if TGC.WindowWeeks() ~= 6 then return false, "weeks back to six" end
  local priorOfficer, priorGroup, priorDb = TGC._officer, TGC._group, TGC.db
  local priorPrint = TGC.Print
  local priorSend = TGC.Comm and TGC.Comm.SendSnapshot
  TGC.db = TGC.Decode(TGC.Encode(priorDb))
  TGC.Print = function() end
  TGC._group = false
  TGC._officer = false
  if TGC.ExportRecord() then
    TGC.db, TGC._officer, TGC._group, TGC.Print = priorDb, priorOfficer, priorGroup, priorPrint
    if TGC.Comm and priorSend then TGC.Comm.SendSnapshot = priorSend end
    return false, "export locked"
  end
  TGC._officer = true
  local exported = TGC.ExportRecord()
  if type(exported) ~= "string" or not exported:find("Ada", 1, true) then
    TGC.db, TGC._officer, TGC._group, TGC.Print = priorDb, priorOfficer, priorGroup, priorPrint
    if TGC.Comm and priorSend then TGC.Comm.SendSnapshot = priorSend end
    return false, "export text"
  end
  local decoded = TGC.Decode(exported)
  if not decoded or TGC.ContentSum(decoded) ~= TGC.ContentSum(TGC.db) then
    TGC.db, TGC._officer, TGC._group, TGC.Print = priorDb, priorOfficer, priorGroup, priorPrint
    if TGC.Comm and priorSend then TGC.Comm.SendSnapshot = priorSend end
    return false, "export round trip"
  end
  local revBefore = TGC.db.rev or 0
  TGC.db.players.tempgone = { name = "Temp Gone", weeks = {}, raids = {}, wins = {}, current = {} }
  if TGC.Comm then TGC.Comm.SendSnapshot = function() end end
  local pasted = exported:gsub("\n", "\r\n")
  if not TGC.ImportRecord(pasted) or TGC.db.players.tempgone or not TGC.db.players[TGC.Key("Ada")] then
    TGC.db, TGC._officer, TGC._group, TGC.Print = priorDb, priorOfficer, priorGroup, priorPrint
    if TGC.Comm and priorSend then TGC.Comm.SendSnapshot = priorSend end
    return false, "import"
  end
  if (TGC.db.rev or 0) <= revBefore then
    TGC.db, TGC._officer, TGC._group, TGC.Print = priorDb, priorOfficer, priorGroup, priorPrint
    if TGC.Comm and priorSend then TGC.Comm.SendSnapshot = priorSend end
    return false, "import rev"
  end
  if TGC.ImportRecord("not a record") or not TGC.db.players[TGC.Key("Ada")] then
    TGC.db, TGC._officer, TGC._group, TGC.Print = priorDb, priorOfficer, priorGroup, priorPrint
    if TGC.Comm and priorSend then TGC.Comm.SendSnapshot = priorSend end
    return false, "import rejected junk"
  end
  TGC._officer = false
  if TGC.ImportRecord(exported) then
    TGC.db, TGC._officer, TGC._group, TGC.Print = priorDb, priorOfficer, priorGroup, priorPrint
    if TGC.Comm and priorSend then TGC.Comm.SendSnapshot = priorSend end
    return false, "import locked"
  end
  TGC.db, TGC._officer, TGC._group, TGC.Print = priorDb, priorOfficer, priorGroup, priorPrint
  if TGC.Comm and priorSend then TGC.Comm.SendSnapshot = priorSend end
  local savedRoster, savedLoaded = TGC.roster, TGC.rosterLoaded
  TGC.rosterLoaded = true
  TGC.roster = {
    [TGC.Key("Guild Master")] = { name = "Guild Master", rankName = "Guild Master", rankIndex = 0 },
    [TGC.Key("Class Lead")] = { name = "Class Lead", rankName = "Class Lead", rankIndex = 1 },
    [TGC.Key("Off Icer")] = { name = "Off Icer", rankName = "Officer", rankIndex = 2 },
    [TGC.Key("Raid Er")] = { name = "Raid Er", rankName = "Raider", rankIndex = 3 },
  }
  if TGC.OfficerCutoff() ~= 2 or not TGC.SenderIsOfficer("Guild Master") or not TGC.SenderIsOfficer("Class Lead") or not TGC.SenderIsOfficer("Off Icer") or TGC.SenderIsOfficer("Raid Er") then
    TGC.roster, TGC.rosterLoaded = savedRoster, savedLoaded
    return false, "officer or higher"
  end
  TGC.roster, TGC.rosterLoaded = savedRoster, savedLoaded
  local line = TGC.AwardLine("Ada", "WARRIOR", 99, false, "MS", true, "lock1", "", "Claw")
  if #("D~1~" .. line) > 255 then return false, "award line is too long" end
  if not apply(line) then return false, "award helper" end
  if ada.current.other ~= 1 then return false, "helper did not count" end
  local claw
  for _, win in ipairs(ada.wins) do
    if win.itemName == "Claw" then claw = win end
  end
  if not claw or claw.t ~= TGC._now or TGC.FormatWhen(claw.t) == "" then return false, "award date" end
  local wasLoaded = TGC.rosterLoaded
  TGC.rosterLoaded = false
  local unknown = { guild = nil }
  if TGC.PlayerIsGuild("x", unknown) then
    TGC.rosterLoaded = wasLoaded
    return false, "unknown guild flag"
  end
  unknown.guild = true
  if not TGC.PlayerIsGuild("x", unknown) then
    TGC.rosterLoaded = wasLoaded
    return false, "member flag"
  end
  unknown.guild = false
  if TGC.PlayerIsGuild("x", unknown) then
    TGC.rosterLoaded = wasLoaded
    return false, "guest flag"
  end
  TGC.rosterLoaded = wasLoaded
  local stamped
  for _, raid in ipairs(ada.raids) do
    if raid.id == "lock1" then stamped = raid end
  end
  if not stamped or stamped.t ~= 10 then return false, "raid stamp" end
  if TGC.FormatWhen(1700000000) ~= "2023-11-14 22:13 UTC" then return false, "timestamp " .. tostring(TGC.FormatWhen(1700000000)) end
  if TGC.ValidFullName("Ada") then return false, "short name" end
  if TGC.ValidFullName("Ada Wren-Realm") ~= "Ada Wren" then return false, "full name" end
  if apply("B|default") then return false, "same group" end
  if apply("B|bad name") then return false, "bad group" end
  if not apply("B|alt") then return false, "switch alt" end
  if TGC.ActiveGroup() ~= "alt" then return false, "active alt" end
  if TGC.db.lockout.id ~= "" then return false, "alt lockout should start empty" end
  if not TGC.db.lockouts.default or TGC.db.lockouts.default.id ~= "lock1" then return false, "default lockout kept" end
  if not apply("L|alt1|BWL|100|1700001000|alt") then return false, "alt lockout" end
  if TGC.db.lockout.id ~= "alt1" or TGC.db.lockouts.default.id ~= "lock1" then return false, "groups keep separate lockouts" end
  if not apply("A|100|alt1|1700001000|g^Ada^WARRIOR|alt") then return false, "alt attend" end
  local altSheet = TGC.Sheet(ada, "alt")
  if #ada.weeks ~= 4 or #altSheet.weeks ~= 1 or #altSheet.raids ~= 1 or altSheet.raids[1].t ~= 1700001000 then return false, "alt attendance isolated" end
  if not apply("A|100|extra|30|g^Ada^WARRIOR|default") then return false, "same week second raid" end
  local weeks = TGC.AttendanceWeeks("default")
  if #weeks ~= 4 or weeks[1].week ~= 100 or weeks[1].count ~= 3 or weeks[1].id ~= "w100" or weeks[1].t ~= 10 then return false, "attendance weeks" end
  if weeks[2].week ~= 99 or weeks[2].count ~= 1 or weeks[4].week ~= 97 then return false, "older lockouts" end
  local settings = TGC.db.settings
  if weeks[1].when ~= TGC.FormatWhen(TGC.WeekStart(100, settings.resetDay, settings.resetHour)) then return false, "week label" end
  local people = TGC.WeekAttendees(100, "default")
  if #people ~= 3 or people[1].name ~= "Ada" or people[1].class ~= "WARRIOR" then return false, "week attendees" end
  if people[2].name ~= "Bea" or people[2].class ~= "PRIEST" or people[3].name ~= "Gus" then return false, "attendee order" end
  if people[1].t ~= 10 then return false, "earliest stamp" end
  if #TGC.WeekAttendees(99, "default") ~= 1 or TGC.WeekAttendees(99, "default")[1].name ~= "Ada" then return false, "older week attendees" end
  local altWeeks = TGC.AttendanceWeeks("alt")
  if #altWeeks ~= 1 or altWeeks[1].week ~= 100 or altWeeks[1].count ~= 1 or altWeeks[1].t ~= 1700001000 then return false, "alt attendance weeks" end
  if #TGC.WeekAttendees(100) ~= 1 or TGC.WeekAttendees(100)[1].name ~= "Ada" then return false, "active group attendees" end
  if #TGC.WeekAttendees(99) ~= 0 then return false, "alt has no older week" end
  if not apply("W|Ada|WARRIOR|999|0|MS|1|100|20|alt1|5||AltItem|alt") then return false, "alt win" end
  altSheet = TGC.Sheet(ada, "alt")
  if ada.current.other ~= 1 or ada.current.lockout ~= "lock1" then return false, "default current leaked" end
  if #ada.wins ~= 2 or #altSheet.wins ~= 1 or altSheet.current.other ~= 1 or altSheet.current.lockout ~= "alt1" then return false, "alt win isolated" end
  local sawDefault, sawAlt = false, false
  for _, row in ipairs(TGC.History()) do
    if row.item == 123 then sawDefault = true end
    if row.item == 999 then sawAlt = true end
  end
  if sawDefault or not sawAlt then return false, "history mixed groups" end
  if not apply("C|Ada|alt1|alt") then return false, "remove one raid" end
  altSheet = TGC.Sheet(ada, "alt")
  if #altSheet.raids ~= 0 or #altSheet.wins ~= 1 then return false, "raid removed and win kept" end
  local stillWeek = false
  for _, week in ipairs(altSheet.weeks) do
    if week == 100 then stillWeek = true end
  end
  if stillWeek then return false, "week removed with its raid" end
  if not apply("A|99|alt0|15|g^Ada^WARRIOR|alt") then return false, "second alt raid" end
  if not apply("C|Ada|*|alt") then return false, "clear attendance" end
  altSheet = TGC.Sheet(ada, "alt")
  if #altSheet.weeks ~= 0 or #altSheet.raids ~= 0 or #altSheet.wins ~= 1 then return false, "clear kept the win" end
  if not apply("B|default") then return false, "switch back" end
  if TGC.db.lockout.id ~= "lock1" or ada.current.other ~= 1 or #ada.wins ~= 2 then return false, "default restored" end
  sawDefault, sawAlt = false, false
  for _, row in ipairs(TGC.History()) do
    if row.item == 123 then sawDefault = true end
    if row.item == 999 then sawAlt = true end
  end
  if not sawDefault or sawAlt then return false, "default history" end
  if not apply("V|Ada|5|wrong group") then return false, "void alt" end
  if #TGC.Sheet(ada, "alt").wins ~= 0 or #ada.wins ~= 2 then return false, "void hit the alt sheet" end
  if not apply("W|Gus|MAGE|321|1|OS|1|100|14|lock1|9||Off") then return false, "os win" end
  if gus.current.os ~= 1 or (gus.current.tier or 0) ~= 0 or (gus.current.other or 0) ~= 0 then return false, "os current" end
  local copied = TGC.Decode(TGC.Encode(TGC.db))
  if not copied or copied.group ~= "default" or not copied.lockouts.alt or copied.lockouts.alt.id ~= "alt1" then return false, "group round-trip" end
  local copiedAda = copied.players[TGC.Key("Ada")]
  if not copiedAda or #copiedAda.wins ~= 2 or #TGC.Sheet(copiedAda, "alt").wins ~= 0 then return false, "sheet round-trip" end
  local copiedGus = copied.players[TGC.Key("Gus")]
  if not copiedGus or not copiedGus.current or copiedGus.current.os ~= 1 then return false, "os round-trip" end
  if apply("E|Dan|WARRIOR|1") then return false, "short add rejected" end
  if not apply("E|Dan Johnson|WARRIOR|1") then return false, "add player" end
  local dan = TGC.db.players[TGC.Key("Dan Johnson")]
  if not dan or dan.guild ~= true or dan.name ~= "Dan Johnson" then return false, "added guild" end
  if apply("E|Dan Johnson|WARRIOR|1") then return false, "repeat add" end
  TGC.rosterLoaded = true
  TGC.roster = { [TGC.Key("Zed Quinn")] = { name = "Zed Quinn", rankIndex = 2 } }
  if not TGC.PlayerIsGuild(TGC.Key("Zed Quinn"), { guild = false, name = "Zed Quinn" }) then return false, "roster repairs guest flag" end
  if not apply("A|100|lock1|16|p^Zed Quinn^WARRIOR") then return false, "p on roster" end
  local zed = TGC.db.players[TGC.Key("Zed Quinn")]
  if not zed or zed.guild ~= true then return false, "p yielded to roster" end
  if not apply("A|100|lock1|17|p^Nia Quinn^MAGE") then return false, "p off roster" end
  local nia = TGC.db.players[TGC.Key("Nia Quinn")]
  if not nia or nia.guild ~= false then return false, "searched roster stores a guest" end
  TGC.rosterLoaded = false
  if not apply("A|100|lock1|18|u^Uma Quinn^WARRIOR") then return false, "unknown attend" end
  local uma = TGC.db.players[TGC.Key("Uma Quinn")]
  if not uma or uma.guild ~= nil or #uma.weeks < 1 then return false, "unknown attend left guild open" end
  local kept = { keep = { name = "Keep" } }
  TGC.roster = kept
  TGC.rosterLoaded = false
  local prevGuild, prevNum, prevInfo = IsInGuild, GetNumGuildMembers, GetGuildRosterInfo
  IsInGuild = function() return true end
  GetNumGuildMembers = function() return 0 end
  GetGuildRosterInfo = function() end
  TGC.ReadRoster()
  if TGC.rosterLoaded or TGC.roster.keep == nil then
    IsInGuild, GetNumGuildMembers, GetGuildRosterInfo = prevGuild, prevNum, prevInfo
    return false, "empty roster marked loaded"
  end
  GetNumGuildMembers = function() return 1 end
  GetGuildRosterInfo = function()
    return "Zed Quinn", "", 2, 60, "Warrior", "", "", "", 1, "", "WARRIOR"
  end
  TGC.ReadRoster()
  IsInGuild, GetNumGuildMembers, GetGuildRosterInfo = prevGuild, prevNum, prevInfo
  if not TGC.rosterLoaded or not TGC.roster[TGC.Key("Zed Quinn")] then return false, "roster loaded" end
  local wasOfficer = TGC._officer
  TGC._officer = true
  local comm = TGC.Comm
  local oldRev, oldAt = comm.lastServeRev, comm.lastServeAt
  comm.lastServeRev = nil
  comm.lastServeAt = nil
  comm.sawSnapshotRev = TGC.db.rev
  if not comm.ShouldServe() then
    TGC._officer = wasOfficer
    comm.lastServeRev, comm.lastServeAt = oldRev, oldAt
    return false, "serve behind"
  end
  comm.lastServeRev = TGC.db.rev
  comm.lastServeAt = GetTime and GetTime() or 0
  local throttled = comm.ShouldServe()
  comm.lastServeRev, comm.lastServeAt, comm.sawSnapshotRev = oldRev, oldAt, nil
  TGC._officer = wasOfficer
  if throttled then return false, "serve throttle" end
  if not apply("Y|Ivy Moss|Ned Bank") then return false, "roles" end
  if TGC.db.roles.enchanter ~= "Ivy Moss" or TGC.db.roles.banker ~= "Ned Bank" then return false, "role names" end
  if apply("Y|Ivy Moss|Ned Bank") then return false, "role no-op" end
  if not apply("J|12345,67") then return false, "bank items" end
  if not TGC.db.roles.bankItems[12345] or not TGC.db.roles.bankItems[67] then return false, "bank ids" end
  if not apply("M|Pat Mule|0|99") then return false, "mule" end
  if not apply("M|Quin Mule|3|") then return false, "quality mule" end
  if not apply("M|Pat Mule") then return false, "remove mule" end
  if #(TGC.db.roles.mules or {}) ~= 1 or TGC.db.roles.mules[1].name ~= "Quin Mule" then return false, "mule removed" end
  local quiet = TGC.Print
  TGC.Print = function() end
  local sorted = TGC.SortRows({
    { name = "Bea", competing = true, score = 1, roll = 10, choice = "MS" },
    { name = "Ada", competing = true, score = 1, roll = 90, choice = "MS" },
  })
  if sorted[1].name ~= "Ada" then return false, "roll sort" end
  local scratch = TGC.Decode(TGC.Encode(TGC.db))
  local scratchAda = scratch.players[TGC.Key("Ada")]
  scratchAda.weeks[#scratchAda.weeks + 1] = 94
  scratchAda.weeks[#scratchAda.weeks + 1] = 95
  scratchAda.wins[#scratchAda.wins + 1] = { w = 94, tier = false, item = 1, t = 1, lockout = "old", spec = "MS", plus = true, n = 50, reason = "", itemName = "Old" }
  scratchAda.wins[#scratchAda.wins + 1] = { w = 95, tier = false, item = 2, t = 2, lockout = "old", spec = "MS", plus = true, n = 51, reason = "", itemName = "Keep" }
  TGC.Prune(scratch)
  local has94, has95, win94, win95 = false, false, false, false
  for _, week in ipairs(scratchAda.weeks) do
    if week == 94 then has94 = true elseif week == 95 then has95 = true end
  end
  for _, win in ipairs(scratchAda.wins) do
    if win.w == 94 then win94 = true elseif win.w == 95 then win95 = true end
  end
  if not has94 or not win94 or not has95 or not win95 then return false, "history kept" end
  local weekNow = TGC.WeekId(TGC._now, 2, 15)
  local fresh = TGC.NewDB("Test Guild")
  fresh.rev = 2
  fresh.players[TGC.Key("Ada Wren")] = {
    name = "Ada Wren", class = "WARRIOR", spec = "", guild = true, joined = 1,
    weeks = { weekNow - 6, weekNow - 5 }, raids = {}, wins = {},
    current = { lockout = "", tier = 0, other = 0 },
  }
  local savedForPrune = TGC.db
  TGC.db = fresh
  local wasGroup, wasLeader, wasGM = TGC._group, TGC._leader, TGC._guildMaster
  TGC._group = false
  TGC._officer = true
  TGC._guildMaster = false
  local sent = 0
  local oldSend = TGC.Comm.SendSnapshot
  TGC.Comm.SendSnapshot = function() sent = sent + 1 end
  local pruned = TGC.PruneIfStale()
  local prunedRev = TGC.db.rev
  local sawOld, sawNew = false, false
  for _, week in ipairs(TGC.db.players[TGC.Key("Ada Wren")].weeks) do
    if week == weekNow - 6 then sawOld = true end
    if week == weekNow - 5 then sawNew = true end
  end
  TGC.Comm.SendSnapshot = oldSend
  TGC.db = savedForPrune
  TGC._group, TGC._leader, TGC._guildMaster = wasGroup, wasLeader, wasGM
  if pruned or prunedRev ~= 2 or sent ~= 0 or not sawOld or not sawNew then
    TGC.Print = quiet
    return false, "login keeps history"
  end
  TGC.rosterLoaded = true
  TGC.roster[TGC.Key("Guild Master")] = { name = "Guild Master", rankIndex = 0 }
  TGC.roster[TGC.Key("Off Icer")] = { name = "Off Icer", rankIndex = 1 }
  local foreign = TGC.Decode(TGC.Encode(TGC.db))
  foreign.settings.seconds = 77
  TGC._guildMaster = false
  TGC._officer = true
  TGC.AcceptSnapshot(foreign, "Guild Master")
  if TGC.db.settings.seconds ~= 77 then
    TGC.Print = quiet
    return false, "gm snapshot"
  end
  local officerCopy = TGC.Decode(TGC.Encode(TGC.db))
  officerCopy.settings.seconds = 11
  TGC.AcceptSnapshot(officerCopy, "Off Icer")
  if TGC.db.settings.seconds ~= 77 then
    TGC.Print = quiet
    return false, "officer mismatch"
  end
  local savedGroupRoster = TGC.GroupRoster
  TGC.GroupRoster = function() return {} end
  TGC._group = true
  TGC._leader = false
  local nextRev = (TGC.db.rev or 0) + 1
  TGC.Comm.OnDelta("D~" .. nextRev .. "~G|45|2|15|1", "Guild Master")
  if TGC.db.settings.seconds ~= 45 or TGC.db.rev ~= nextRev then
    TGC.Print = quiet
    return false, "gm delta"
  end
  TGC.Comm.OnDelta("D~" .. (nextRev + 1) .. "~G|50|2|15|1", "Off Icer")
  if TGC.db.settings.seconds ~= 45 then
    TGC.Print = quiet
    return false, "officer delta"
  end
  local queued = {}
  local oldQueue = TGC.Comm.Queue
  TGC.Comm.Queue = function(message) queued[#queued + 1] = message end
  TGC.Comm.asked = nil
  TGC._guildMaster = false
  TGC.Comm.OnHello(string.format("H~%d~1~0", TGC.db.rev), "Guild Master")
  local asked = false
  for _, message in ipairs(queued) do
    if message:match("^N~") then asked = true end
  end
  if not asked then
    TGC.Comm.Queue = oldQueue
    TGC.Print = quiet
    return false, "gm hello"
  end
  queued = {}
  TGC.Comm.asked = nil
  TGC.Comm.OnHello(string.format("H~%d~1~1", TGC.db.rev), "Off Icer")
  for _, message in ipairs(queued) do
    if message:match("^N~") or message:match("^K~") then
      TGC.Comm.Queue = oldQueue
      TGC.Print = quiet
      return false, "officer hello"
    end
  end
  queued = {}
  TGC._guildMaster = true
  TGC.Comm.serveTimer = nil
  TGC.Comm.lastServeRev = nil
  TGC.Comm.lastServeAt = nil
  TGC.Comm.OnNeed("N~" .. tostring(TGC.db.rev), "Off Icer")
  local served = false
  for _, message in ipairs(queued) do
    if message:match("^K~") then served = true end
  end
  TGC.Comm.Queue = oldQueue
  TGC.Print = quiet
  TGC._group, TGC._leader, TGC._guildMaster, TGC._officer = wasGroup, wasLeader, wasGM, nil
  if not served then return false, "gm need" end
  TGC.GroupRoster = savedGroupRoster
  TGC.rosterLoaded = false
  TGC.roster = {}
  local weekNow = TGC.CurrentWeek()
  local histKey = TGC.Key("Hist Wren")
  TGC.db.players[histKey] = {
    name = "Hist Wren", class = "MAGE", spec = "", guild = true, joined = 1,
    weeks = { weekNow }, raids = {},
    wins = {
      { w = weekNow, tier = false, spec = "MS", plus = true, item = 1, itemName = "Bryntroll", t = 20, n = 2, lockout = "manual" },
      { w = weekNow, tier = true, spec = "MS", plus = true, item = 2, itemName = "Vanquisher", t = 30, n = 3, lockout = "manual" },
      { w = weekNow - 7, tier = false, spec = "MS", plus = true, item = 3, itemName = "Ancient", t = 1, n = 1, lockout = "old" },
      { w = weekNow, tier = false, spec = "MS", plus = false, item = 4, itemName = "Freeblade", t = 40, n = 4, lockout = "manual" },
      { w = weekNow, tier = false, spec = "OS", plus = true, item = 5, itemName = "Oathbinder", t = 10, n = 1, lockout = "manual" },
    },
    current = { lockout = "", tier = 0, other = 0 },
  }
  local history = TGC.ScoreHistory(histKey)
  if #history ~= 3 or history[1].itemName ~= "Vanquisher" or history[1].kind ~= "MS tier" or not history[1].thisWeek or history[1].when == "" then
    return false, "history newest"
  end
  if history[2].itemName ~= "Bryntroll" or history[2].kind ~= "MS piece" then return false, "history piece" end
  if history[3].itemName ~= "Oathbinder" or history[3].kind ~= "OS" then return false, "history os" end
  if TGC.CurrentLockout().id ~= TGC.WeekLockId(weekNow) then return false, "week lockout id" end
  if TGC.PlayerCurrent(TGC.db.players[histKey], TGC.CurrentLockout().id, false) ~= 1 then return false, "week piece current" end
  if TGC.PlayerCurrent(TGC.db.players[histKey], TGC.CurrentLockout().id, true) ~= 1 then return false, "week tier current" end
  TGC._group = false
  local function pieceScore()
    for _, scored in ipairs(TGC.RosterRows()) do
      if scored.key == histKey then return scored.otherScore or 0 end
    end
    return 0
  end
  local scoreBefore = pieceScore()
  local pieceBefore = TGC.PlayerCurrent(TGC.db.players[histKey], TGC.CurrentLockout().id, false)
  local quietEdit = TGC.Print
  TGC.Print = function() end
  local added = TGC.AddPlayerItem("Hist Wren", "MAGE", "Bryntroll, the Bone Arbiter", "piece")
  local scoreAfter = pieceScore()
  local pieceAfter = TGC.PlayerCurrent(TGC.db.players[histKey], TGC.CurrentLockout().id, false)
  local addedWin
  for _, win in ipairs(TGC.db.players[histKey].wins) do
    if win.itemName == "Bryntroll, the Bone Arbiter" and win.plus and win.spec == "MS" and not win.tier then addedWin = win end
  end
  local removed = addedWin and TGC.VoidWin("Hist Wren", addedWin.n, "Removed from the player window")
  local scoreRestored = pieceScore()
  local pieceRestored = TGC.PlayerCurrent(TGC.db.players[histKey], TGC.CurrentLockout().id, false)
  TGC.Print = quietEdit
  if TGC.ItemID("item:19019:0:0") ~= 19019 or TGC.ItemID("|cffa335ee|Hitem:19019:0:0:0|h[Thunderfury]|h|r") ~= 19019 then
    TGC.Print = quietEdit
    return false, "item id"
  end
  if not added or not addedWin or addedWin.t ~= TGC._now or pieceAfter ~= pieceBefore + 1 or scoreAfter <= scoreBefore then
    return false, "add item"
  end
  if not removed or pieceRestored ~= pieceBefore or math.abs(scoreRestored - scoreBefore) > 0.0001 then
    return false, "remove item"
  end
  local migrated = TGC.NewDB("Hour")
  migrated.settings.resetHour = 15
  TGC.Sanitize(migrated, "Hour")
  if migrated.settings.resetHour ~= 8 or migrated.settings.weeks ~= 6 then return false, "default hour" end
  migrated.settings.resetHour = 11
  TGC.Sanitize(migrated, "Hour")
  if migrated.settings.resetHour ~= 11 then return false, "custom hour" end
  TGC.db.settings.resetHour = 11
  TGC.db.settings.seconds = 45
  TGC.db.settings.weeks = 9
  TGC.saved = { guilds = {}, awardLinks = { abc = { name = "Ada", n = 1 } } }
  local revBeforeClear = TGC.db.rev or 0
  TGC._group = false
  local quietClear = TGC.Print
  TGC.Print = function() end
  local cleared = TGC.ClearRecord()
  TGC.Print = quietClear
  if not cleared or next(TGC.db.players) then return false, "clear players" end
  if TGC.db.settings.seconds ~= 45 or TGC.db.settings.resetHour ~= 11 or TGC.db.settings.weeks ~= 9 then return false, "clear kept settings" end
  if (TGC.db.rev or 0) ~= revBeforeClear + 1 then return false, "clear rev" end
  if TGC.saved.awardLinks.abc then return false, "clear links" end
  return true
  end
  local ok, a, b = pcall(run)
  TGC.db = savedDb
  TGC._now = savedNow
  if not ok then return false, tostring(a) end
  return a, b
end
