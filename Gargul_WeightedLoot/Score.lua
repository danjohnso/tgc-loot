-- 6-week weighted score. No game API calls: the logic tests load this file directly.
--
-- Score = current lockout contested items + (2 x historical rate).
-- Rate = contested wins / raid weeks attended, over the configured window (6 by default).
-- Main-spec tier, main-spec pieces, and off spec each keep their own wins.
-- A guild member uses the guild average until their own rate is higher.
-- A non-guild roller drops the weekly rate for that contest.
-- Lowest score wins. A tie rolls 1-100.
local _, TGC = ...

TGC.WINDOW = 6
TGC.WINDOW_MAX = 104
TGC.MEMBER_WEEKS = 4
TGC.PUG_WEEKS = 2

function TGC.ClampWeeks(weeks)
  weeks = math.floor(tonumber(weeks) or TGC.WINDOW)
  if weeks < 1 then weeks = 1 end
  if weeks > TGC.WINDOW_MAX then weeks = TGC.WINDOW_MAX end
  return weeks
end

function TGC.WindowWeeks()
  local settings = TGC.db and TGC.db.settings
  return TGC.ClampWeeks(settings and settings.weeks)
end

-- The default raid group keeps weeks, raids, wins, and current counts on the player.
-- Any other group stores that same shape under player.tracks[group]. This read does not create a track.
function TGC.Sheet(player, group)
  if group == nil or group == "" or group == "default" then
    if type(player) ~= "table" then
      return { weeks = {}, raids = {}, wins = {}, current = { lockout = "", tier = 0, other = 0 } }
    end
    return player
  end
  local tracks = type(player) == "table" and player.tracks or nil
  local track = tracks and tracks[group]
  if type(track) == "table" then return track end
  return { weeks = {}, raids = {}, wins = {}, current = { lockout = "", tier = 0, other = 0 } }
end

function TGC.WeekId(serverTime, resetDay, resetHour)
  if type(serverTime) ~= "number" then return 0 end
  resetDay = tonumber(resetDay) or 2
  resetHour = tonumber(resetHour) or 8
  if resetDay < 1 or resetDay > 7 then resetDay = 2 end
  if resetHour < 0 or resetHour > 23 then resetHour = 8 end
  -- 1970-01-01 was a Thursday. resetDay uses 1 = Monday ... 7 = Sunday, so Thursday is 4.
  local offset = (resetDay - 4) * 86400 + resetHour * 3600
  return math.floor((serverTime - offset) / 604800)
end

-- Unix stamp of the Tuesday reset that opens this lockout week.
function TGC.WeekStart(week, resetDay, resetHour)
  week = math.floor(tonumber(week) or 0)
  resetDay = tonumber(resetDay) or 2
  resetHour = tonumber(resetHour) or 8
  if resetDay < 1 or resetDay > 7 then resetDay = 2 end
  if resetHour < 0 or resetHour > 23 then resetHour = 8 end
  local offset = (resetDay - 4) * 86400 + resetHour * 3600
  return week * 604800 + offset
end

function TGC.InWindow(week, now)
  return type(week) == "number" and type(now) == "number" and week > now - TGC.WindowWeeks() and week <= now
end

local function CountsFor(win, category)
  if not win or not win.plus then return false end
  if category == "OS" then return win.spec == "OS" end
  if win.spec == "OS" then return false end
  return (win.tier and true or false) == (category and true or false)
end

function TGC.TrackStats(player, weekNow, category)
  local seen, weeks = {}, 0
  for _, week in ipairs(player and player.weeks or {}) do
    if TGC.InWindow(week, weekNow) and not seen[week] then
      seen[week] = true
      weeks = weeks + 1
    end
  end
  local wins = 0
  for _, win in ipairs(player and player.wins or {}) do
    if CountsFor(win, category) and TGC.InWindow(win.w, weekNow) then
      wins = wins + 1
    end
  end
  local raidSeen, raids = {}, 0
  for _, raid in ipairs(player and player.raids or {}) do
    if raid.id and raid.id ~= "" and TGC.InWindow(raid.w, weekNow) and not raidSeen[raid.id] then
      raidSeen[raid.id] = true
      raids = raids + 1
    end
  end
  local personal = 0
  if weeks > 0 then personal = wins / weeks end
  return weeks, wins, personal, raids
end

function TGC.MemberStatus(inGuild, usingOwnRate, weeks, pugRole)
  if pugRole == nil then pugRole = not inGuild end
  -- A PUG rank, or someone outside the guild, keeps a zero rate until two raid weeks in this window.
  if pugRole and (tonumber(weeks) or 0) < (TGC.PUG_WEEKS or 2) then return "pug" end
  if usingOwnRate then return "established" end
  return "new"
end

function TGC.EffectiveRate(status, personal, guildAvg)
  if status == "pug" or status == "regular" then return 0 end
  if status == "established" then return personal or 0 end
  local average = guildAvg or 0
  if (personal or 0) > average then return personal or 0 end
  return average
end

function TGC.GuildAverage(players, weekNow, category, isGuild, group)
  local function collect(establishedOnly)
    local wins, weeks = 0, 0
    for key, player in pairs(players or {}) do
      if isGuild(key, player) and not (TGC.IsPugPlayer and TGC.IsPugPlayer(key, player)) then
        local attended, taken = TGC.TrackStats(TGC.Sheet(player, group), weekNow, category)
        -- Four weeks keeps a single raid from defining the guild average.
        local include = establishedOnly and attended >= TGC.MEMBER_WEEKS or (not establishedOnly and attended > 0)
        if include then
          wins = wins + taken
          weeks = weeks + attended
        end
      end
    end
    if weeks > 0 then return wins / weeks end
  end
  return collect(true) or collect(false) or 0
end

function TGC.PlayerCurrent(player, lockoutId, category)
  -- A week id such as w100 is the lockout. Count contested wins from that week.
  local week = type(lockoutId) == "string" and tonumber(lockoutId:match("^w(%d+)$"))
  if week and player then
    local count = 0
    for _, win in ipairs(player.wins or {}) do
      if win.w == week and CountsFor(win, category) then count = count + 1 end
    end
    return count
  end
  local current = player and player.current
  if not current or lockoutId == nil or lockoutId == "" or current.lockout ~= lockoutId then return 0 end
  if category == "OS" then return current.os or 0 end
  if category then return current.tier or 0 end
  return current.other or 0
end

function TGC.ScoreOf(current, rate, currentOnly)
  if currentOnly then return current or 0 end
  return (current or 0) + 2 * (rate or 0)
end

-- Main spec sorts ahead of off spec, and a lower score sorts ahead of a higher one.
-- The gap is large enough that a score cannot cross into the next roll type.
function TGC.WeightedSortPriority(choice, score)
  local rank = 3
  if choice == "MS" then rank = 1
  elseif choice == "OS" then rank = 2 end
  return rank * 100000 + (score or 0)
end

-- Contested wins count in their own category. An officer redirect of a free main-spec item counts too.
function TGC.AwardPlus(result, overridden)
  if not result or (result.priority ~= "MS" and result.priority ~= "OS") then return false end
  if result.contested then return true end
  if result.priority == "MS" and overridden then return true end
  return false
end

function TGC.StatusLetter(status)
  if status == "established" then return "E" end
  if status == "new" then return "N" end
  if status == "regular" then return "R" end
  return "P"
end

function TGC.StatusName(status)
  if status == "E" or status == "established" then return "Member" end
  if status == "N" or status == "new" then return "New member" end
  if status == "R" or status == "regular" then return "Regular guest" end
  return "Guest"
end

function TGC.FormatScore(number)
  return string.format("%.2f", number or 0)
end

function TGC.Score100(number)
  return math.floor((number or 0) * 100 + 0.5)
end

function TGC.Describe(result)
  if not result or result.empty then return "No main spec or off spec rolls yet." end
  local parts = {}
  if result.currentOnly then
    parts[#parts + 1] = "A guest is rolling, so scores are current lockout items only."
  end
  if not result.contested then
    if result.priority == "MS" then
      parts[#parts + 1] = "Uncontested main spec. Free, no +1."
    else
      parts[#parts + 1] = "Uncontested off spec. Free, no +1."
    end
  elseif result.priority == "OS" then
    parts[#parts + 1] = "Contested off spec. Lowest off-spec score wins and takes a +1."
  else
    parts[#parts + 1] = "Contested main spec. Lowest score wins and takes a +1."
  end
  if result.winner then
    parts[#parts + 1] = "Leading: " .. (result.winner.name or result.winner.key) .. " (" .. TGC.FormatScore(result.winner.score) .. ")."
  elseif result.tied and #result.tied > 1 then
    local names = {}
    for index, row in ipairs(result.tied) do
      if index <= 6 then names[#names + 1] = row.name or row.key end
    end
    parts[#parts + 1] = "Tie: " .. table.concat(names, ", ") .. ". Roll 100."
  end
  return table.concat(parts, " ")
end

local function SameRow(pool, row)
  for _, member in ipairs(pool) do
    if member == row then return true end
  end
  return false
end

function TGC.SortRows(rows)
  local copy = {}
  for index, row in ipairs(rows or {}) do copy[index] = row end
  local function rank(row)
    if row.competing then return 1 end
    if row.choice == "MS" or row.choice == "OS" then return 2 end
    if row.choice == "PASS" then return 3 end
    return 4
  end
  table.sort(copy, function(a, b)
    local left, right = rank(a), rank(b)
    if left ~= right then return left < right end
    if left == 1 and math.abs((a.score or 0) - (b.score or 0)) > 1e-9 then
      return (a.score or 0) < (b.score or 0)
    end
    if left == 1 and (a.roll or -1) ~= (b.roll or -1) then
      return (a.roll or -1) > (b.roll or -1)
    end
    return (a.name or "") < (b.name or "")
  end)
  return copy
end

-- responses: { key, name, class, spec, choice, roll, unclear }
-- players: map keyed by TGC.Key. isGuild(key, player) -> boolean.
function TGC.Evaluate(responses, players, weekNow, tier, lockoutId, isGuild, group)
  players = players or {}
  isGuild = isGuild or function() return false end
  local hasMS, hasOS = false, false
  for _, response in ipairs(responses or {}) do
    if response.choice == "MS" then hasMS = true
    elseif response.choice == "OS" then hasOS = true end
  end
  local priority = hasMS and "MS" or (hasOS and "OS" or nil)
  local contestCategory = priority == "OS" and "OS" or tier
  local averages = {}
  local function average(category)
    local key = category == "OS" and "OS" or (category and "T" or "O")
    if averages[key] == nil then
      averages[key] = TGC.GuildAverage(players, weekNow, category, isGuild, group)
    end
    return averages[key]
  end
  local guildAvg = average(contestCategory)
  local ms, os, rows = {}, {}, {}

  local function fill(response)
    local player = players[response.key] or {}
    local sheet = TGC.Sheet(player, group)
    local category = response.choice == "OS" and "OS" or contestCategory
    local weeks, wins, personal, raids = TGC.TrackStats(sheet, weekNow, category)
    local inGuild = isGuild(response.key, player) and true or false
    local pugRole = TGC.IsPugPlayer and TGC.IsPugPlayer(response.key, player) or not inGuild
    local rowAvg = average(category)
    local status = TGC.MemberStatus(inGuild, (personal or 0) > (rowAvg or 0), weeks, pugRole)
    local rate = TGC.EffectiveRate(status, personal, rowAvg)
    local current = TGC.PlayerCurrent(sheet, lockoutId, category)
    return {
      key = response.key,
      name = response.name or player.name or response.key,
      class = response.class or player.class,
      spec = response.spec or player.spec or "",
      choice = response.choice,
      roll = response.roll,
      unclear = response.unclear and true or false,
      weeks = weeks,
      wins = wins,
      personal = personal,
      raids = raids,
      rate = rate,
      current = current,
      status = status,
      statusLetter = TGC.StatusLetter(status),
      rank = TGC.DisplayRank and TGC.DisplayRank(response.key, player, weeks) or nil,
      guildAvg = rowAvg,
    }
  end

  for _, response in ipairs(responses or {}) do
    if response.choice == "MS" or response.choice == "OS" or response.choice == "PASS" then
      local row = fill(response)
      rows[#rows + 1] = row
      if response.choice == "MS" then ms[#ms + 1] = row
      elseif response.choice == "OS" then os[#os + 1] = row end
    end
  end

  local pool = #ms > 0 and ms or os
  local currentOnly = false
  for _, row in ipairs(rows) do
    if (row.choice == "MS" or row.choice == "OS") and row.status == "pug" then
      currentOnly = true
      break
    end
  end
  for _, row in ipairs(rows) do
    row.competing = pool and SameRow(pool, row) or false
    row.currentOnly = row.competing and currentOnly or false
    row.score = TGC.ScoreOf(row.current, row.rate, row.currentOnly)
  end

  local result
  if not pool or #pool == 0 then
    result = {
      empty = true, rows = TGC.SortRows(rows), guildAvg = guildAvg,
      currentOnly = false, contested = false, plus = false,
    }
  else
    local best
    for _, row in ipairs(pool) do
      if not best or row.score < best - 1e-9 then best = row.score end
    end
    local tied = {}
    for _, row in ipairs(pool) do
      if math.abs(row.score - best) <= 1e-9 then tied[#tied + 1] = row end
    end
    table.sort(tied, function(a, b) return (a.name or "") < (b.name or "") end)
    result = {
      empty = false,
      rows = TGC.SortRows(rows),
      pool = pool,
      priority = priority,
      tied = tied,
      winner = #tied == 1 and tied[1] or nil,
      best = best,
      contested = #pool >= 2,
      currentOnly = currentOnly,
      guildAvg = guildAvg,
    }
    result.plus = TGC.AwardPlus(result, false)
  end
  result.banner = TGC.Describe(result)
  return result
end

-- Highest roll wins. Missing rolls keep the tie open. A remaining tie is returned for another roll.
function TGC.PickRolls(tied, rollOf)
  local pending, best, winners = {}, nil, nil
  for _, row in ipairs(tied or {}) do
    local roll = rollOf(row)
    if not roll then
      pending[#pending + 1] = row
    elseif not best or roll > best then
      best = roll
      winners = { row }
    elseif roll == best then
      winners[#winners + 1] = row
    end
  end
  if #pending > 0 then return nil, tied, pending end
  if winners and #winners == 1 then return winners[1], nil, nil end
  return nil, winners, nil
end

function TGC.SelfTest()
  local fails = {}
  local function check(condition, message)
    if not condition then fails[#fails + 1] = message end
  end

  local boundary = -118800 -- Tuesday 15:00, kept so an explicit hour still lands on the boundary
  check(TGC.WeekId(boundary, 2, 15) == 0, "week starts on Tuesday 15:00 UTC")
  check(TGC.WeekId(boundary - 1, 2, 15) == -1, "week rolls back before the reset")
  check(TGC.WeekId(boundary + 604800, 2, 15) == 1, "week advances seven days later")
  local eight = -144000 -- Tuesday 08:00 on the server clock, the lockout boundary
  check(TGC.WeekId(eight, 2, 8) == 0, "week starts on Tuesday 08:00")
  check(TGC.WeekId(eight - 1, 2, 8) == -1, "week rolls back before 08:00")
  check(TGC.WeekStart(0, 2, 8) == eight, "week 0 opens at Tuesday 08:00")
  check(TGC.WeekId(TGC.WeekStart(100, 2, 8), 2, 8) == 100, "week start round trip")
  local weekPlayer = {
    wins = {
      { w = 100, tier = false, spec = "MS", plus = true, lockout = "manual" },
      { w = 99, tier = true, spec = "MS", plus = true, lockout = "manual" },
      { w = 100, tier = false, spec = "OS", plus = true, lockout = "other" },
      { w = 100, tier = false, spec = "MS", plus = false, lockout = "manual" },
    },
  }
  check(TGC.PlayerCurrent(weekPlayer, "w100", false) == 1, "week lockout counts this week's piece")
  check(TGC.PlayerCurrent(weekPlayer, "w100", true) == 0, "week lockout ignores another week's tier")
  check(TGC.PlayerCurrent(weekPlayer, "w100", "OS") == 1, "week lockout counts this week's off spec")
  check(TGC.InWindow(95, 100) and TGC.InWindow(100, 100) and not TGC.InWindow(94, 100), "window is six weeks")
  local savedWindowDb = TGC.db
  TGC.db = { settings = { weeks = 8 } }
  check(TGC.WindowWeeks() == 8, "window setting")
  check(TGC.InWindow(93, 100) and not TGC.InWindow(92, 100), "window follows the setting")
  TGC.db = { settings = { weeks = 0 } }
  check(TGC.WindowWeeks() == 1, "window stays at least one week")
  TGC.db = { settings = { weeks = 500 } }
  check(TGC.WindowWeeks() == TGC.WINDOW_MAX, "window stays within the cap")
  TGC.db = savedWindowDb

  local function guild(key, player) return player and player.guild end
  local function blank(name, isGuild)
    return {
      name = name, class = "WARRIOR", spec = "", guild = isGuild, joined = 1,
      weeks = {}, raids = {}, wins = {}, current = { lockout = "", tier = 0, other = 0 },
    }
  end
  local function attend(player, week, raidId)
    player.weeks[#player.weeks + 1] = week
    player.raids[#player.raids + 1] = { w = week, id = raidId }
  end
  local function win(player, week, tier, lockout, spec)
    spec = spec or "MS"
    player.wins[#player.wins + 1] = {
      w = week, tier = tier, item = 1, t = week, lockout = lockout, spec = spec, plus = true, n = #player.wins + 1,
    }
    if player.current.lockout ~= lockout then player.current = { lockout = lockout, tier = 0, other = 0, os = 0 } end
    player.current.os = player.current.os or 0
    if spec == "OS" then player.current.os = player.current.os + 1
    elseif tier then player.current.tier = player.current.tier + 1
    else player.current.other = player.current.other + 1 end
  end

  local savedWindowDb = TGC.db
  local old = blank("Old", true)
  attend(old, 93, "o93")
  attend(old, 100, "o100")
  win(old, 93, false, "o93")
  TGC.db = { settings = { weeks = 8 } }
  local wide = TGC.Evaluate({ { key = "old", name = "Old", choice = "MS" } }, { old = old }, 100, false, "none", guild)
  check(wide.rows[1] and wide.rows[1].weeks == 2 and math.abs(wide.rows[1].personal - 0.5) < 1e-9, "wider window counts the older win")
  TGC.db = { settings = { weeks = 6 } }
  local narrow = TGC.Evaluate({ { key = "old", name = "Old", choice = "MS" } }, { old = old }, 100, false, "none", guild)
  check(narrow.rows[1] and narrow.rows[1].weeks == 1 and (narrow.rows[1].personal or 0) == 0, "default window skips the older win")
  TGC.db = savedWindowDb

  local ada = blank("Ada", true)
  for week = 97, 100 do attend(ada, week, "r" .. week) end
  win(ada, 97, false, "r97")
  local bea = blank("Bea", true)
  attend(bea, 100, "r100")
  local players = { ada = ada, bea = bea }
  check(math.abs(TGC.GuildAverage(players, 100, false, guild) - 0.25) < 1e-9, "average uses established members")
  local newbie = TGC.Evaluate({ { key = "bea", name = "Bea", choice = "MS" } }, players, 100, false, "r100", guild)
  check(newbie.rows[1].status == "new", "under four weeks is new")
  check(math.abs(newbie.rows[1].rate - 0.25) < 1e-9, "new member uses the guild average")
  check(math.abs(newbie.rows[1].score - 0.5) < 1e-9, "score is current plus twice the rate")
  local slow = blank("Slow", true)
  for week = 95, 100 do attend(slow, week, "s" .. week) end
  local held = TGC.Evaluate({ { key = "slow", name = "Slow", choice = "MS" } }, { ada = ada, slow = slow }, 100, false, "none", guild)
  check(held.rows[1].status == "new", "a member below the average stays on it")
  check(math.abs(held.rows[1].rate - 0.1) < 1e-9, "six weeks below the average still uses the guild average")

  win(bea, 100, false, "r100")
  local lucky = TGC.Evaluate({ { key = "bea", name = "Bea", choice = "MS" } }, players, 100, false, "r100", guild)
  check(math.abs(lucky.rows[1].personal - 1) < 1e-9, "personal rate is wins over weeks")
  check(math.abs(lucky.rows[1].rate - 1) < 1e-9, "a higher personal rate replaces the average")
  bea.wins = {}
  bea.current = { lockout = "", tier = 0, other = 0 }

  local vet = blank("Vet", true)
  for week = 95, 100 do attend(vet, week, "v" .. week) end
  win(vet, 95, false, "v95")
  win(vet, 96, false, "v96")
  -- Both are 2 contested wins over 6 weeks, so the rates match.
  attend(ada, 95, "a95")
  attend(ada, 96, "a96")
  win(ada, 95, false, "a95")
  players.vet = vet
  local even = TGC.Evaluate({
    { key = "ada", name = "Ada", choice = "MS" },
    { key = "vet", name = "Vet", choice = "MS" },
  }, players, 100, false, "none", guild)
  check(even.winner == nil and #even.tied == 2, "equal rates tie")
  check(even.contested and even.plus, "two main spec rolls are a contested +1")

  local one = TGC.Evaluate({
    { key = "ada", name = "Ada", choice = "MS" },
    { key = "bea", name = "Bea", choice = "OS" },
    { key = "vet", name = "Vet", choice = "OS" },
  }, players, 100, false, "none", guild)
  check(one.winner and one.winner.key == "ada" and not one.plus, "one main spec beats off spec and is free")

  win(ada, 100, false, "os1", "OS")
  local offspec = TGC.Evaluate({
    { key = "ada", name = "Ada", choice = "OS" },
    { key = "vet", name = "Vet", choice = "OS" },
  }, players, 100, false, "os1", guild)
  check(offspec.contested and offspec.plus and offspec.priority == "OS", "contested off spec counts")
  check(offspec.winner and offspec.winner.key == "vet", "off spec is ordered by the off-spec score")

  local guest = blank("Gus", false)
  attend(guest, 100, "r100")
  guest.current = { lockout = "r100", tier = 0, other = 0 }
  ada.current = { lockout = "r100", tier = 1, other = 1 }
  players.gus = guest
  local mixed = TGC.Evaluate({
    { key = "ada", name = "Ada", choice = "MS" },
    { key = "gus", name = "Gus", choice = "MS" },
  }, players, 100, false, "r100", guild)
  check(mixed.currentOnly, "an occasional guest makes the whole contest current-only")
  check(mixed.winner and mixed.winner.key == "gus", "the guest with fewer current items wins that contest")
  check(mixed.plus, "that main spec contest still awards a +1")

  local side = TGC.Evaluate({
    { key = "ada", name = "Ada", choice = "MS" },
    { key = "gus", name = "Gus", choice = "OS" },
  }, players, 100, false, "r100", guild)
  check(side.currentOnly and side.winner.key == "ada", "a guest rolling off spec turns the weekly factor off")

  for i = 2, 4 do attend(guest, 100, "g" .. i) end
  local regular = TGC.Evaluate({
    { key = "gus", name = "Gus", choice = "MS" },
    { key = "bea", name = "Bea", choice = "MS" },
  }, players, 100, true, "r100", guild)
  local gusRow
  for _, row in ipairs(regular.rows) do
    if row.key == "gus" then gusRow = row end
  end
  check(gusRow and gusRow.status == "pug" and regular.currentOnly, "a guest stays a guest after four raids")
  check(TGC.MemberStatus(true, false, 1, true) == "pug", "pug rank with one week stays a pug")
  check(TGC.MemberStatus(true, false, 2, true) == "new", "pug rank with two weeks uses the member rate")
  local often = blank("Often", false)
  attend(often, 99, "o99")
  attend(often, 100, "o100")
  local promoted = TGC.Evaluate({
    { key = "often", name = "Often", choice = "MS" },
    { key = "bea", name = "Bea", choice = "MS" },
  }, { ada = ada, bea = bea, often = often }, 100, false, "r100", guild)
  local oftenRow
  for _, row in ipairs(promoted.rows) do
    if row.key == "often" then oftenRow = row end
  end
  check(oftenRow and oftenRow.status == "new" and not promoted.currentOnly, "two raid weeks lift a pug")
  check(oftenRow and oftenRow.rate > 0 and math.abs(oftenRow.rate - oftenRow.guildAvg) < 1e-9, "a frequent pug uses the guild average")
  local savedRoster, savedLoaded = TGC.roster, TGC.rosterLoaded
  TGC.rosterLoaded = true
  TGC.roster = {
    ada = { name = "Ada", rankIndex = 3, rankName = "Raider" },
    pip = { name = "Pip", rankIndex = 5, rankName = "PUG" },
    rio = { name = "Rio", rankIndex = 4, rankName = "Member" },
  }
  local rankOk = TGC.DisplayRank("ada", { name = "Ada", guild = true }, 1) == "Raider"
    and TGC.DisplayRank("pip", { name = "Pip", guild = true }, 1) == "PUG"
    and TGC.DisplayRank("pip", { name = "Pip", guild = true }, 2) == "Member"
  TGC.roster, TGC.rosterLoaded = savedRoster, savedLoaded
  check(rankOk, "guild rank replaces new member")

  local winner, still, pending = TGC.PickRolls(even.tied, function(row)
    if row.key == "ada" then return 40 end
    if row.key == "vet" then return 80 end
  end)
  check(winner and winner.key == "vet" and not still and not pending, "highest tie roll wins")
  local _, again, waiting = TGC.PickRolls(even.tied, function(row)
    if row.key == "ada" then return 10 end
  end)
  check(again and waiting and waiting[1].key == "vet", "a missing tie roll stays open")

  check(TGC.AwardPlus({ priority = "MS", contested = true }, false), "contested main spec counts")
  check(TGC.AwardPlus({ priority = "MS", contested = false }, true), "an officer redirect of a free main spec counts")
  check(TGC.AwardPlus({ priority = "OS", contested = true }, false), "contested off spec counts")
  check(not TGC.AwardPlus({ priority = "OS", contested = false }, true), "uncontested off spec stays free")

  local mia = blank("Mia", true)
  for week = 97, 100 do attend(mia, week, "m" .. week) end
  win(mia, 100, false, "m100")
  mia.tracks = { alt = { weeks = {}, raids = {}, wins = {}, current = { lockout = "", tier = 0, other = 0 } } }
  for week = 97, 100 do
    mia.tracks.alt.weeks[#mia.tracks.alt.weeks + 1] = week
    mia.tracks.alt.raids[#mia.tracks.alt.raids + 1] = { w = week, id = "alt" .. week }
  end
  mia.tracks.alt.wins[1] = { w = 99, tier = false, item = 1, t = 99, lockout = "alt99", spec = "MS", plus = true, n = 1 }
  mia.tracks.alt.wins[2] = { w = 100, tier = false, item = 1, t = 100, lockout = "alt100", spec = "MS", plus = true, n = 2 }
  local mainEval = TGC.Evaluate({ { key = "mia", name = "Mia", choice = "MS" } }, { mia = mia }, 100, false, "none", guild, "default")
  local altEval = TGC.Evaluate({ { key = "mia", name = "Mia", choice = "MS" } }, { mia = mia }, 100, false, "none", guild, "alt")
  check(mainEval.rows[1] and math.abs(mainEval.rows[1].rate - 0.25) < 1e-9, "default group rate stays on the player")
  check(altEval.rows[1] and math.abs(altEval.rows[1].rate - 0.5) < 1e-9, "alt group rate uses its own sheet")
  check(mainEval.rows[1] and altEval.rows[1] and mainEval.rows[1].status == "new" and altEval.rows[1].status == "new", "guild membership stays on the player")
  check(TGC.WeightedSortPriority("MS", 1.5) < TGC.WeightedSortPriority("MS", 2), "a lower main-spec score sorts first")
  check(TGC.WeightedSortPriority("MS", 50) < TGC.WeightedSortPriority("OS", 0), "main spec sorts ahead of off spec")
  check(TGC.WeightedSortPriority("OS", 0) < TGC.WeightedSortPriority(nil, 0), "off spec sorts ahead of other rolls")

  if TGC.CodecTest then
    local ok, err = TGC.CodecTest()
    check(ok, err or "codec")
  end
  if TGC.LogicTest then
    local ok, err = TGC.LogicTest()
    check(ok, err or "records")
  end

  if #fails == 0 then return true end
  return false, table.concat(fails, "\n")
end
