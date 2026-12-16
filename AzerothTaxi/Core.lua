-- Azeroth Taxi - core: search, offers, invites, the warlock's queue, helpers, payment, host status, stats
-- All traffic between players is hidden addon whispers: nothing shows in anyone's chat.

local ADDON, AT = ...
local C = AT.Config
local L = AT.L

AT.VERSION = (C_AddOns and C_AddOns.GetAddOnMetadata and C_AddOns.GetAddOnMetadata(ADDON, "Version"))
    or (GetAddOnMetadata and GetAddOnMetadata(ADDON, "Version")) or "0.2"

local PREFIX = "AzerothTaxi"   -- addon message prefix (16 characters at most)
local PROTO  = "AT1"           -- protocol version, first field of every message
local SHARD_ITEM, RITUAL_ID = 6265, 698
local RUNE_ITEM = 17032          -- Rune of Portals
local WARLOCK_CLASS_ID = 9

-- The mage's portal to each capital
local PORTALS = { org = 11417, uc = 11418, tb = 11420, sw = 10059, ["if"] = 11416, dar = 11419 }
AT.PORTALS = PORTALS

AT.Refresh = function() end    -- replaced by the UI

-- ---------------------------------------------------------------------------
-- helpers

local function isSecret(v)
    if type(issecretvalue) ~= "function" then return false end
    local ok, s = pcall(issecretvalue, v)
    return ok and s == true
end
AT.isSecret = isSecret

local function str(v)
    if isSecret(v) or type(v) ~= "string" or v == "" then return nil end
    return v
end
AT.str = str

-- One step of a ride, in chat, in the same green style for everyone in it
function AT.Status(msg)
    print("|cffb48cffAzeroth Taxi|r |cff66ff44>|r " .. msg)
end

function AT.Say(msg)
    print("|cffb48cffAzeroth Taxi|r: " .. msg)
    if AT.sim and AT.SimLog and not AT.sim.muteSay and not string.find(msg, "^|cffff80ff%[SIM") then AT.SimLog("chat", msg) end
end

function AT.Log(kind, a, b, c)
    local db = AzerothTaxiDB
    if not db then return end
    db.log = db.log or {}
    if #db.log >= 400 then table.remove(db.log, 1) end
    db.log[#db.log + 1] = { t = date("%H:%M:%S"), k = kind, a = a, b = b, c = c }
end

local function stat(key, n)
    local db = AzerothTaxiDB
    if not db or not db.stats then return end
    db.stats[key] = (db.stats[key] or 0) + (n or 1)
end
AT.Stat = stat

-- 13850 -> "1g 38s 50c"
function AT.Money(copper, zero)
    copper = math.max(0, math.floor(copper or 0))
    if copper == 0 then return zero or L["free"] end
    local g, s, c = math.floor(copper / 10000), math.floor(copper % 10000 / 100), copper % 100
    local parts = {}
    if g > 0 then parts[#parts + 1] = g .. "g" end
    if s > 0 then parts[#parts + 1] = s .. "s" end
    if c > 0 then parts[#parts + 1] = c .. "c" end
    return table.concat(parts, " ")
end

-- Forever names are "First Surname"; UnitName gives the player's own in one piece and every other
-- unit's in two. A /who name may carry "-Realm" behind it.
local function surnameSeparator()
    local c = Constants and Constants.CharacterNameSeparatorConsts
    local sep = c and c.CHARACTERNAME_SURNAME_SEPARATOR
    if type(sep) == "string" and sep ~= "" then return sep end
    return " "
end

function AT.FullName(unit)
    local ok, first, surname = pcall(UnitName, unit)
    first = ok and str(first)
    if not first then return nil end
    surname = str(surname)
    if surname and not string.find(first, surname, 1, true) then
        return first .. surnameSeparator() .. surname
    end
    return first
end

local function norm(name)
    if type(name) ~= "string" then return nil end
    return string.lower((string.gsub(name, "%-.*$", "")))
end
AT.norm = norm

function AT.Same(a, b)
    local x, y = norm(a), norm(b)
    return x ~= nil and x == y
end

-- Same, or one side carries only the first name (an event may give the name without the surname)
function AT.SameLoose(a, b)
    if AT.Same(a, b) then return true end
    local x, y = norm(a), norm(b)
    if not x or not y then return false end
    local fx, fy = string.match(x, "^(%S+)"), string.match(y, "^(%S+)")
    return (x == fx or y == fy) and fx == fy
end

function AT.Short(name)
    return name and (string.match(name, "^(%S+)") or name) or "?"
end

local function groupUnits()
    local list = {}
    if not IsInGroup() then return list end
    local prefix, n = "party", 4
    if IsInRaid() then prefix, n = "raid", 40 end
    for i = 1, n do
        local unit = prefix .. i
        if UnitExists(unit) and not UnitIsUnit(unit, "player") then list[#list + 1] = unit end
    end
    return list
end
AT.GroupUnits = groupUnits

-- The group unit of a player, or nil
function AT.UnitOf(name)
    if not name then return nil end
    for _, unit in ipairs(groupUnits()) do
        if AT.Same(AT.FullName(unit), name) then return unit end
    end
    return nil
end

local function near(unit)
    if not unit then return false end
    -- CheckInteractDistance is protected in combat: calling it then makes the game block the addon
    if InCombatLockdown and InCombatLockdown() then return false end
    local ok, v = pcall(CheckInteractDistance, unit, 2)   -- trade distance
    return ok and not isSecret(v) and v == true
end
AT.Near = near

local function myClass() return select(2, UnitClass("player")) end
function AT.IsWarlock() return myClass() == "WARLOCK" end

function AT.Shards()
    local f = (C_Item and C_Item.GetItemCount) or GetItemCount
    local ok, n = pcall(f, SHARD_ITEM)
    return (ok and type(n) == "number") and n or 0
end

function AT.IsMage() return myClass() == "MAGE" end

-- What this character hosts: "warlock", "mage", or nil. Test mode lets any class host (warlock by default,
-- /taxi test mage for portals).
function AT.HostKind()
    if AT.IsWarlock() then return "warlock" end
    if AT.IsMage() then return "mage" end
    local db = AzerothTaxiDB
    if db and db.testMode then return db.testHost or "warlock" end
    return nil
end

function AT.Runes()
    local f = (C_Item and C_Item.GetItemCount) or GetItemCount
    local ok, n = pcall(f, RUNE_ITEM)
    return (ok and type(n) == "number") and n or 0
end

local function spellKnown(id)
    if IsPlayerSpell then local ok, v = pcall(IsPlayerSpell, id); if ok and v then return true end end
    if IsSpellKnown then local ok, v = pcall(IsSpellKnown, id); if ok and v then return true end end
    return false
end

-- The portal spell to a stop, if the player knows it (test mode: every capital)
function AT.PortalSpell(stopId)
    local id = PORTALS[stopId]
    if not id then return nil end
    if spellKnown(id) or (AzerothTaxiDB and AzerothTaxiDB.testMode) then return id end
    return nil
end

function AT.PortalName(stopId)
    local id = PORTALS[stopId]
    local n = id and C_Spell and C_Spell.GetSpellName and C_Spell.GetSpellName(id)
    if not n and id and GetSpellInfo then n = GetSpellInfo(id) end
    local s = AT.StopById[stopId]
    return n or AT.LF("Portal: %s", (s and s.name or stopId))
end

-- The capitals this mage can open portals to
function AT.KnownPortals()
    local list = {}
    for _, s in ipairs(AT.MyStops("city")) do
        if AT.PortalSpell(s.id) then list[#list + 1] = s end
    end
    return list
end

-- Reagent Economy (Legacy talent): no runes needed. Ticked by hand, or seen when a portal is usable without runes.
function AT.NoReagent()
    local db = AzerothTaxiDB
    if db and db.noReagent then return true end
    if AT.Runes() > 0 then return false end
    for _, id in pairs(PORTALS) do
        if spellKnown(id) and C_Spell and C_Spell.IsSpellUsable then
            local ok, usable = pcall(C_Spell.IsSpellUsable, id)
            if ok and usable then return true end
        end
    end
    return false
end

-- No lowest portal price: every mage decides (free included). Kept for older callers.
function AT.PortalMin()
    return 0
end

function AT.MyPortalPrice()
    local nr = AT.NoReagent()
    local p = AzerothTaxiDB.portalPrice or AT.PortalDefault(nr)
    return math.max(0, math.floor(p))
end

function AT.SetPortalPrice(copper)
    local nr = AT.NoReagent()
    AzerothTaxiDB.portalPrice = math.max(0, math.floor(copper))   -- no upper or lower limit: the mage decides
    AT.Refresh()
end

function AT.RitualName()
    local n = C_Spell and C_Spell.GetSpellName and C_Spell.GetSpellName(RITUAL_ID)
    if not n and GetSpellInfo then n = GetSpellInfo(RITUAL_ID) end
    return n or "Ritual of Summoning"
end

local function isRitual(spellID)
    -- in instances the game hides spell ids from addons (secret values): never compare those
    if spellID == nil or isSecret(spellID) then return false end
    if spellID == RITUAL_ID then return true end
    local n = spellID and C_Spell and C_Spell.GetSpellName and C_Spell.GetSpellName(spellID)
    return n ~= nil and n == AT.RitualName()
end

local function play(kit)
    if AzerothTaxiDB and AzerothTaxiDB.sound and kit then pcall(PlaySound, kit, "Master") end
end
AT.Play = play
local SND_FOUND = SOUNDKIT and SOUNDKIT.READY_CHECK or 8960
local SND_SOFT  = SOUNDKIT and SOUNDKIT.IG_MAINMENU_OPTION_CHECKBOX_ON or 856
local SND_ALERT = SOUNDKIT and SOUNDKIT.RAID_WARNING or 8959
local SND_HELP  = SOUNDKIT and SOUNDKIT.TELL_MESSAGE or 3081   -- a soft chime: someone needs you

-- A message in the middle of the screen (like a raid warning, only on this screen) and in chat.
-- Only for things the player must do now: click the portal, come back.
function AT.Alert(text, color, sound)
    color = color or { r = 1, g = 0.82, b = 0 }
    if RaidNotice_AddMessage and RaidWarningFrame then
        pcall(RaidNotice_AddMessage, RaidWarningFrame, text, color)
    elseif UIErrorsFrame then
        pcall(UIErrorsFrame.AddMessage, UIErrorsFrame, text, color.r, color.g, color.b)
    end
    if AT.sim and AT.SimLog then AT.SimLog("center", text); AT.sim.muteSay = true end
    AT.Say(text)
    if AT.sim then AT.sim.muteSay = nil end
    if sound ~= false then play(sound or SND_ALERT) end
end

local function versionNewer(a, b)   -- is a newer than b ("0.12" > "0.2" handled per part)
    local function parts(v) local t = {} for n in tostring(v):gmatch("%d+") do t[#t + 1] = tonumber(n) end return t end
    local x, y = parts(a), parts(b)
    for i = 1, math.max(#x, #y) do
        local p, q = x[i] or 0, y[i] or 0
        if p ~= q then return p > q end
    end
    return false
end

-- A newer version seen on someone else is remembered, and said once per login (like other addons do):
-- "New version available (v0.5.9 -> v0.6.0)"
local function sayNewVersion()
    local v = AzerothTaxiDB.newestSeen
    if not v or not versionNewer(v, AT.VERSION) then return end
    if AT.newVersionSaid and not versionNewer(v, AT.newVersionSaid) then return end
    AT.newVersionSaid, AT.newVersion = v, v
    print("|cffb48cff[Azeroth Taxi]|r " .. AT.LF("|cffffd100New version available|r (v%s -> v%s)", AT.VERSION, v)
        .. " - |cffffffffcurseforge.com/wow/addons/azeroth-taxi|r")
end
AT.SayNewVersion = sayNewVersion

-- A newer version counts only when two different players run it: the author tries a new version in the
-- game before it is on CurseForge, and one player alone must not make everyone look for an update
-- that does not exist yet. Players who never tell their name (old calls) count as one.
local function seenVersion(v, sender)
    if not v or v == "" then return end
    local db = AzerothTaxiDB
    db.stats.versions = db.stats.versions or {}
    db.stats.versions[v] = (db.stats.versions[v] or 0) + 1
    if not versionNewer(v, AT.VERSION) then return end
    db.versionBy = db.versionBy or {}
    local by = db.versionBy[v] or {}
    db.versionBy[v] = by
    by[(sender and (norm(sender) or sender)) or "?"] = time()
    local n = 0
    for _ in pairs(by) do n = n + 1 end
    if n >= 2 and (not db.newestSeen or versionNewer(v, db.newestSeen)) then db.newestSeen = v end
    if db.newestSeen and versionNewer(db.newestSeen, AT.VERSION) then sayNewVersion() end
end
AT.SeenVersion = seenVersion
AT.VersionNewer = versionNewer

-- ---------------------------------------------------------------------------
-- saved settings

local DEFAULTS = {
    role = nil,              -- what the player picked on the welcome screen
    welcomed = false,
    barSteps = true,         -- the bar lists the steps of a ride / summon / help
    taxiOn = false,          -- warlock: offers summons
    helperOn = true,         -- helper: warlocks near me see me and can ask me for help (on for everyone by default)
    helperChosen = false,    -- the player switched Helper on himself: a warlock's call is answered yes and his invite accepted
    helperOptOut = false,    -- the player switched Helper off himself: it stays off
    helperAuto = true,       -- everyone with the addon: offer to help when idle at a stop (the invite is yours to accept)
    hideWelcome = false,     -- do not show the welcome screen at login
    beamStyle = "role",      -- the light above taxi drivers: by role (fel warlock, blue mage, arrow helper)
    customName = "",         -- warlock: own name for a custom stop ("" = the suggested one)
    hostBar = true,          -- warlocks and mages: keep the host bar on screen
    price = nil,             -- warlock's own price (copper); nil = the default from Config
    autoAccept = true,       -- take the invite of the taxi / the warlock you help by itself
    autoLeave = true,        -- passenger: leave the group after paying
    thank = true,            -- a /thank at the driver when paying
    sound = true,
    minimapHide = false,
    minimapAngle = 215,
    barLocked = false,
    testMode = false,
    devTab = false,          -- the Addon tab (all addon statistics)
    stationPick = {},        -- [map id] = index among the stops of that zone
    book = {},               -- known Azeroth Taxi users: [name] = { name, class, role, stop, seen }
    rides = {},              -- warlock: every summon given
    trips = {},              -- passenger: every ride taken
    helps = {},              -- helper: every payment from a warlock
    helperPaid = {},         -- warlock: what was paid to helpers
    owed = {},               -- warlock: what the helpers still get, [name] = copper
    reports = {},            -- unpaid summons: [passenger] = { [warlock] = time }
    ratings = {},            -- driver: the stars passengers gave, { sum, count, list }
    myRatings = {},          -- passenger: the stars I gave, [driver] = { stars, t }
    paxRatings = {},         -- passenger: the stars drivers gave me, { sum, count, list }
    myPaxRatings = {},       -- driver: the stars I gave passengers, [passenger] = { stars, t }
    rateable = {},           -- driver: rides whose passenger may still rate me, [ride id] = passenger
    myRides = {},            -- passenger: rides whose driver may still rate me, [ride id] = driver
    rateAt = {},             -- [ride id] = time, to forget the two above after a week
    rateOut = {},            -- late ratings sent once more when that player is seen online: { to, kind, id, stars, t }
    toRate = {},             -- rides I did not rate yet: { id, name, as = "driver"/"passenger", t } - rated later in the Ratings tab
    stats = {},              -- addon statistics
    errors = {},
}

local function applyDefaults(db, defaults)
    for k, v in pairs(defaults) do
        if db[k] == nil then
            if type(v) == "table" then db[k] = {} else db[k] = v end
        end
    end
end

local function trim(list, max)
    while #list > max do table.remove(list, 1) end
end

-- The ride journal: every ride this client took part in, as passenger or host, with how it ended.
-- For the developer's Rides view. Not for the sim or demo data.
-- { t, role = passenger|host, how = summon|portal, stop, other, price, result = paid|failed|cancelled|left|removed, why, wait, step }
function AT.Journal(j)
    local db = AzerothTaxiDB
    if not db or AT.sim or AT.demo then return end
    db.journal = db.journal or {}
    j.t = j.t or time()
    db.journal[#db.journal + 1] = j
    trim(db.journal, 300)
end

-- The warlock's price: no upper or lower limit, he decides (free included); the addon only suggests one
function AT.MyPrice()
    local p = AzerothTaxiDB.price or AT.SummonDefault()
    return math.max(0, math.floor(p))
end

function AT.SetPrice(copper)
    AzerothTaxiDB.price = math.max(0, math.floor(copper))
    AT.Refresh()
end

-- ---------------------------------------------------------------------------
-- The market: what taxis around ask, to suggest a price. Each host counts once (his latest price), 14 days.

local MARKET_TTL = 14 * 86400

function AT.MarketNote(name, role, price)
    local db = AzerothTaxiDB
    if not db or not name or not price then return end
    db.market = db.market or {}
    db.market[norm(name) or name] = { role = role, price = price, t = time() }
end

-- The suggested price: the median of what other taxis ask (W: summons, M: portals). It follows the market,
-- whatever gold is worth on the realm.
-- Returns price, how many taxis it is based on, how many of them are free.
function AT.SuggestPrice(role)
    local db = AzerothTaxiDB
    local list, free = {}, 0
    local me = norm(AT.FullName and AT.FullName("player") or "")
    for key, m in pairs(db.market or {}) do
        if time() - (m.t or 0) > MARKET_TTL then db.market[key] = nil
        elseif m.role == role and key ~= me then
            list[#list + 1] = m.price
            if m.price == 0 then free = free + 1 end
        end
    end
    local base = role == "M" and AT.PortalDefault(AT.NoReagent()) or AT.SummonDefault()
    if #list < 3 then return base, #list, free end
    table.sort(list)
    local mid = list[math.floor((#list + 1) / 2)]
    mid = math.max(0, mid)
    return math.floor(mid / 100 + 0.5) * 100, #list, free
end

-- For the error log: what the addon was doing
function AT.DebugState()
    local r, db = AT.ride, AzerothTaxiDB
    return string.format("ride=%s taxi=%s helper=%s test=%s queue=%d group=%s",
        r and (r.state .. "@" .. (r.stop and r.stop.id or "?")) or "-", tostring(db and db.taxiOn), tostring(db and db.helperOn),
        tostring(db and db.testMode), AT.host and #AT.host.queue or 0, IsInRaid() and "raid" or (IsInGroup() and "party" or "none"))
end

-- ---------------------------------------------------------------------------
-- custom stops: a warlock hosting away from the known stops (a quest spot, the middle of a desert)

AT.CustomStops = {}   -- [id] = a stop table; id is "@" .. the host's name

function AT.GetStop(id)
    if not id then return nil end
    return AT.StopById[id] or AT.CustomStops[id] or (AT.myCustom and AT.myCustom.id == id and AT.myCustom)
        or (AT.BgById and AT.BgById[id]) or nil
end

-- A name for a custom stop: "Near <dungeon or city>" when one is close, else the subzone and zone
function AT.SuggestStopName(map, x, y, zone, sub)
    local best, bestD
    for _, st in ipairs(AT.Stops) do
        if st.map == map and st.x then
            local d = math.sqrt((st.x - x) ^ 2 + (st.y - y) ^ 2)
            if d < 0.15 and (not bestD or d < bestD) then best, bestD = st, d end
        end
    end
    if best then return L["Near"] .. " " .. best.name end
    if sub and sub ~= "" and sub ~= zone then return sub .. " - " .. zone end
    return zone
end

function AT.SetCustomName(text)
    text = string.gsub(text or "", "[;/,|]", " ")
    text = string.gsub(text, "^%s+", "")
    text = string.gsub(text, "%s+$", "")
    AzerothTaxiDB.customName = string.sub(text, 1, 40)
    if AT.myCustom then AT.MyCustomStop() end
    AT.Announce()
    AT.Refresh()
end

-- The player's own custom stop: where he stands now
function AT.MyCustomStop()
    if not (C_Map and C_Map.GetBestMapForUnit and C_Map.GetPlayerMapPosition) then return nil end
    local okM, map = pcall(C_Map.GetBestMapForUnit, "player")
    if not okM or type(map) ~= "number" then return nil end
    local okP, pos = pcall(C_Map.GetPlayerMapPosition, map, "player")
    local x, y = 0.5, 0.5
    if okP and pos and pos.GetXY then
        local okX, px, py = pcall(pos.GetXY, pos)
        if okX and type(px) == "number" then x, y = px, py end
    end
    local zone = str(GetRealZoneText and GetRealZoneText()) or "?"
    local sub = str(GetSubZoneText and GetSubZoneText())
    local me = AT.FullName("player") or "?"
    local s = AT.myCustom or {}
    s.id, s.kind, s.map, s.x, s.y, s.zone, s.host = "@" .. me, "custom", map, x, y, zone, me
    s.suggest = AT.SuggestStopName(map, x, y, zone, sub)
    local own = AzerothTaxiDB and AzerothTaxiDB.customName
    s.name = (own and own ~= "") and own or s.suggest
    s.territory = "Contested"
    s.icon = "Interface\\AddOns\\AzerothTaxi\\Media\\" .. (AT.HostKind() == "mage" and "host_mage" or "host_warlock")
    AT.myCustom = s
    return s
end

-- ---------------------------------------------------------------------------
-- ratings: five stars from passengers to their driver

function AT.MyRating()
    local r = AzerothTaxiDB and AzerothTaxiDB.ratings
    if not r or not r.count or r.count == 0 then return nil, 0 end
    return r.sum / r.count, r.count
end

-- Ranks by rides given (driver) and taken (passenger)
AT.DRIVER_RANKS = { { 0, "New" }, { 1, "Rookie" }, { 10, "Driver" }, { 50, "Veteran" }, { 200, "Legend" } }
-- what each driver rank means for the player (shown on the Ratings tab)
AT.DRIVER_RANK_INFO = {
    New     = { color = "|cff9d9d9d", perk = "Host your first taxi to get on the ladder." },
    Rookie  = { color = "|cffffffff", perk = "Passengers see your rank next to your name in every offer." },
    Driver  = { color = "|cff1eff00", perk = "Your rank shows in green. Same price and queue as another taxi? The one with more rides gets the passenger." },
    Veteran = { color = "|cff0070dd", perk = "Your rank shows in blue: travellers know you are experienced." },
    Legend  = { color = "|cffff8000", perk = "Your rank shows in orange: the best taxis of the realm." },
}
AT.PAX_RANKS = { { 0, "Newcomer" }, { 5, "Traveller" }, { 25, "Frequent flyer" }, { 100, "Globetrotter" }, { 250, "World walker" } }
AT.PAX_RANK_INFO = {
    Newcomer          = { color = "|cff9d9d9d", perk = "Your first rides around Azeroth." },
    Traveller         = { color = "|cffffffff", perk = "You know the way: five rides and counting." },
    ["Frequent flyer"] = { color = "|cff1eff00", perk = "Zeppelins are for other people." },
    Globetrotter      = { color = "|cff0070dd", perk = "A hundred rides: you have seen it all." },
    ["World walker"]  = { color = "|cffff8000", perk = "Every taxi in Azeroth knows your name." },
}
-- helpers: summons they clicked the portal for (and were paid)
AT.HELPER_RANKS = { { 0, "New" }, { 1, "Helping hand" }, { 10, "Ritual partner" }, { 50, "Circle keeper" }, { 200, "Grand helper" } }
AT.HELPER_RANK_INFO = {
    New              = { color = "|cff9d9d9d", perk = "Click a warlock's portal once to start." },
    ["Helping hand"] = { color = "|cffffffff", perk = "You helped your first summon." },
    ["Ritual partner"] = { color = "|cff1eff00", perk = "Warlocks can count on you." },
    ["Circle keeper"] = { color = "|cff0070dd", perk = "Half the summons in town know your name." },
    ["Grand helper"] = { color = "|cffff8000", perk = "A legend of the ritual." },
}

local function rankOf(list, n)
    local name, nextAt = list[1][2], nil
    for i, r in ipairs(list) do
        if n >= r[1] then name = r[2]; nextAt = list[i + 1] and list[i + 1][1] end
    end
    return L[name], nextAt
end

-- the rank of any driver from his ride count, with its colour
function AT.DriverRankFor(n)
    local name = AT.DRIVER_RANKS[1][2]
    for _, r in ipairs(AT.DRIVER_RANKS) do if (n or 0) >= r[1] then name = r[2] end end
    local info = AT.DRIVER_RANK_INFO[name] or {}
    return L[name], info.color or "|cffffffff"
end

function AT.DriverRank()
    local n = AzerothTaxiDB and #AzerothTaxiDB.rides or 0
    local name, nextAt = rankOf(AT.DRIVER_RANKS, n)
    return name, n, nextAt
end

function AT.HelperRank()
    local n = AzerothTaxiDB and AzerothTaxiDB.helps and #AzerothTaxiDB.helps or 0
    local name, nextAt = rankOf(AT.HELPER_RANKS, n)
    return name, n, nextAt
end

function AT.PaxRank()
    local n = AzerothTaxiDB and #AzerothTaxiDB.trips or 0
    local name, nextAt = rankOf(AT.PAX_RANKS, n)
    return name, n, nextAt
end

local STAR = "|TInterface\\TargetingFrame\\UI-RaidTargetingIcon_1:0|t"
function AT.RatingText(avg, count)
    if not avg or not count or count == 0 then return "|cffa9a294" .. L["new"] .. "|r" end
    return STAR .. string.format(" %.1f", avg) .. " |cffa9a294(" .. count .. ")|r"
end

-- How long my rides usually take, from the call to the payment (median of the last 30), in seconds; 0 = too few yet
function AT.UsualWait()
    local rides, w = AzerothTaxiDB and AzerothTaxiDB.rides or {}, {}
    for i = #rides, math.max(1, #rides - 29), -1 do
        local x = rides[i].wait
        if x and x > 0 and x < 1800 then w[#w + 1] = x end
    end
    if #w < 3 then return 0 end
    table.sort(w)
    return w[math.ceil(#w / 2)]
end

local function ratingFields()
    local avg, n = AT.MyRating()
    return avg and math.floor(avg * 10 + 0.5) or 0, n or 0, (AzerothTaxiDB and #AzerothTaxiDB.rides or 0)
end

-- The player's rating as a passenger
function AT.MyPaxRating()
    local r = AzerothTaxiDB and AzerothTaxiDB.paxRatings
    if not r or not r.count or r.count == 0 then return nil, 0 end
    return r.sum / r.count, r.count
end

local function paxFields()
    local avg, n = AT.MyPaxRating()
    return avg and math.floor(avg * 10 + 0.5) or 0, n or 0
end

-- ---------------------------------------------------------------------------
-- the book of known taxi users (asked first, before anyone a search finds)

local BOOK_TTL, BOOK_MAX = 14 * 86400, 400

local function bookAdd(name, class, stop, role)
    local book = AzerothTaxiDB.book
    local key = norm(name)
    if not key or key == norm(AT.FullName("player")) then return end
    local e = book[key] or {}
    if AT.demo or (AT.FakeName and AT.FakeName(name)) then return end   -- invented players are never kept
    e.name, e.seen = name, time()
    if class and class ~= "" and class ~= "-" then e.class = class end
    if role and role ~= "" and role ~= "-" then e.role = role end
    if stop and stop ~= "" and stop ~= "-" then e.stop = stop end
    book[key] = e
end
AT.BookAdd = bookAdd

local function bookPrune()
    local book, now, n = AzerothTaxiDB.book, time(), 0
    local fake = AT.FakeName or function() return false end
    for k, e in pairs(book) do
        if type(e) ~= "table" or now - (e.seen or 0) > BOOK_TTL or fake(e.name or k) then book[k] = nil else n = n + 1 end
    end
    -- prices of invented players never count
    local market = AzerothTaxiDB.market
    if type(market) == "table" then for k in pairs(market) do if fake(k) then market[k] = nil end end end
    if n > BOOK_MAX then
        local list = {}
        for k, e in pairs(book) do list[#list + 1] = { k = k, seen = e.seen or 0 } end
        table.sort(list, function(a, b) return a.seen < b.seen end)
        for i = 1, n - BOOK_MAX do book[list[i].k] = nil end
    end
end

-- ---------------------------------------------------------------------------
-- sending

AT.sentTo = {}   -- [norm name] = GetTime() of our last whisper, for the game's "No player named" line

local function sendTo(kind, target, ...)
    if not (C_ChatInfo and C_ChatInfo.SendAddonMessage) then return false end
    if target and string.find(target, "%-Sim$") then return true end   -- invented players of /taxi sim
    local parts, n = { PROTO }, select("#", ...)
    for i = 1, n do local v = select(i, ...); parts[i + 1] = v == nil and "-" or tostring(v) end   -- a nil never breaks a message
    local msg = table.concat(parts, ";")
    if #msg > 250 then msg = string.sub(msg, 1, 250) end
    local ok, res = pcall(C_ChatInfo.SendAddonMessage, PREFIX, msg, kind, target)
    if target then AT.sentTo[norm(target)] = GetTime() end
    if not ok then AT.Log("send", "error", target, tostring(res)); return false end
    stat("sent")
    if isSecret(res) then return true end
    if res == 3 then stat("throttled"); return false, "throttled" end
    return res == nil or res == true or res == 0, res
end

local function send(target, ...)
    if not target then return false end
    if string.find(target, "%-Sim$") then return true end   -- /taxi sim's invented players get nothing, ever (even after the sim)
    return sendTo("WHISPER", target, ...)
end
AT.Send = send

local function sendGuild(...)
    if not IsInGuild() then return false end
    return sendTo("GUILD", nil, ...)
end
AT.SendGuild = sendGuild

-- The taxi network: a hidden chat channel every Azeroth Taxi player joins. Status and "who is out there?"
-- go through it, so players see taxis and helpers who are not in their guild. Only hidden addon messages
-- travel in it; the channel is taken off the chat windows.
local NET = "AzerothTaxiNet"
local function netId()
    if not GetChannelName then return nil end
    local id = GetChannelName(NET)
    return (type(id) == "number" and id > 0) and id or nil
end
AT.NetId = netId
local function sendNet(...)
    local id = netId()
    if not (id and C_ChatInfo and C_ChatInfo.SendAddonMessage) then return false end
    local parts, n = { PROTO }, select("#", ...)
    for i = 1, n do local v = select(i, ...); parts[i + 1] = v == nil and "-" or tostring(v) end
    local msg = table.concat(parts, ";")
    if #msg > 250 then msg = string.sub(msg, 1, 250) end
    local ok, res = pcall(C_ChatInfo.SendAddonMessage, PREFIX, msg, "CHANNEL", tostring(id))
    if not ok then AT.Log("net", "send error", tostring(res)); return false end
    stat("sentNet")
    return true
end
AT.SendNet = sendNet
-- both: the guild and the network (a guildmate in the network gets it twice - harmless)
local function sendAll(...)
    sendGuild(...)
    sendNet(...)
end
local function netHide()
    for i = 1, (NUM_CHAT_WINDOWS or 10) do
        local cf = _G["ChatFrame" .. i]
        if cf and ChatFrame_RemoveChannel then pcall(ChatFrame_RemoveChannel, cf, NET) end
    end
end
function AT.NetJoin()
    if netId() then netHide(); return end
    local join = JoinTemporaryChannel or JoinChannelByName
    if not join then return end
    local ok, err = pcall(join, NET)
    AT.Log("net", ok and "join" or ("join failed " .. tostring(err)))
    C_Timer.After(2, function()
        netHide()
        AT.Log("net", netId() and ("in, channel " .. netId()) or "not in yet")
        if netId() and AT.AskStatus then AT.netAskedAt = GetTime() end
    end)
end
-- the game's "Joined Channel" / "Left Channel" lines for the network: not shown
if ChatFrame_AddMessageEventFilter then
    ChatFrame_AddMessageEventFilter("CHAT_MSG_CHANNEL_NOTICE", function(_, _, _, _, _, _, _, _, _, _, name)
        if type(name) == "string" and string.find(name, NET, 1, true) then return true end
    end)
    ChatFrame_AddMessageEventFilter("CHAT_MSG_CHANNEL_NOTICE_USER", function(_, _, _, _, _, _, _, _, _, _, name)
        if type(name) == "string" and string.find(name, NET, 1, true) then return true end
    end)
end

-- A queue of hidden whispers sent as fast as the client's budget lets them out:
-- WHISPER_BURST at once, then a round a second.
local function newBurst(fields)
    return { queue = {}, asked = {}, sent = 0, found = 0, fields = fields }
end

local function burstAdd(b, name)
    local key = norm(name)
    if not key or b.asked[key] or key == norm(AT.FullName("player")) then return false end
    b.asked[key] = true
    b.queue[#b.queue + 1] = name
    return true
end

local function pump(b)
    if b.stopped or b.pumping then return end
    local n = 0
    while #b.queue > 0 and n < C.WHISPER_BURST and b.sent < C.WHISPER_MAX do
        local ok, why = send(b.queue[1], unpack(b.fields))
        if why == "throttled" then break end
        table.remove(b.queue, 1)
        if ok then b.sent, n = b.sent + 1, n + 1 end
    end
    AT.Refresh()
    if #b.queue > 0 and b.sent < C.WHISPER_MAX then
        b.pumping = true
        C_Timer.After(1, function() b.pumping = false; pump(b) end)
    end
end
AT.Pump = pump

-- ---------------------------------------------------------------------------
-- the player search (/who), from a click only

local Who = { LISTS = { "LFGWhoListFrame", "FriendsFrame" }, muted = {} }

local function whoHush()
    for _, name in ipairs(Who.LISTS) do
        local frame = _G[name]
        if type(frame) == "table" and not Who.muted[name] and frame.IsEventRegistered then
            local okR, reg = pcall(frame.IsEventRegistered, frame, "WHO_LIST_UPDATE")
            local okV, seen = pcall(frame.IsVisible, frame)
            if okR and reg == true and okV and seen ~= true and pcall(frame.UnregisterEvent, frame, "WHO_LIST_UPDATE") then
                Who.muted[name] = frame
            end
        end
    end
    if C_FriendList.SetWhoToUi then pcall(C_FriendList.SetWhoToUi, true) end
end

local function whoRelease()
    Who.target = nil
    for name, frame in pairs(Who.muted) do
        pcall(frame.RegisterEvent, frame, "WHO_LIST_UPDATE")
        Who.muted[name] = nil
    end
    local f = C_FriendList and C_FriendList.SetWhoToUi
    if type(f) ~= "function" then return end
    for _, name in ipairs({ "LFGWhoListFrame", "WhoFrame" }) do
        local frame = _G[name]
        if type(frame) == "table" and frame.IsVisible and select(2, pcall(frame.IsVisible, frame)) == true then return end
    end
    pcall(f, false)
end

-- stop: the zone to search (nil = the whole realm); class: a class id or nil for all; burst: where the names go
-- The Forever server ignores the filter table of SendWho (tested: 50 players of every class came back),
-- so the zone and the class go into the query text, as a player types them in the Who window.
-- /who is a protected action: allowed only inside a player's click. Clicks on our buttons stamp the time;
-- the same frame = the same click. Anything else (an addon message, a timer) skips /who and uses the
-- players the addon already knows - otherwise the game shows "Interface action failed".
function AT.MarkClick() AT.clickStamp = GetTime() end
local function inClick() return AT.clickStamp ~= nil and AT.clickStamp == GetTime() end
AT.InClick = inClick

local whoAsk
-- Refresh taxis: one /who over the whole realm per click. The game answers 50 names at most, so each
-- click asks another slice: warlocks from 20 (the summon) and mages from 40 (the portals), by level range.
local WHO_SLICES = {
    { "WARLOCK", WARLOCK_CLASS_ID, "51-60" }, { "MAGE", 8, "51-60" }, { "WARLOCK", WARLOCK_CLASS_ID, "36-50" },
    { "MAGE", 8, "40-50" }, { "WARLOCK", WARLOCK_CLASS_ID, "20-35" },
}
function AT.WhoRealm(burst)
    AT.whoSlice = (AT.whoSlice or 0) % #WHO_SLICES + 1
    local sl = WHO_SLICES[AT.whoSlice]
    return whoAsk(nil, sl[2], burst, sl[1], sl[3])
end

whoAsk = function(stop, classID, burst, classFile, levels)
    if not (C_FriendList and C_FriendList.SendWho) then return false end
    if not inClick() then AT.Log("who", "skipped: not in a click"); return false end
    -- the server allows one /who every 2 seconds, else it prints "You must wait 2 seconds..." in chat
    if AT.lastWho and GetTime() - AT.lastWho < 2.5 then AT.Log("who", "skipped: too soon"); return false end
    AT.lastWho = GetTime()
    local parts = {}
    local zone = stop and AT.ZoneName(stop)
    if zone then parts[#parts + 1] = (str(WHO_TAG_ZONE) or "z-") .. '"' .. zone .. '"' end
    if classFile then
        local className = (LOCALIZED_CLASS_NAMES_MALE and LOCALIZED_CLASS_NAMES_MALE[classFile]) or classFile
        parts[#parts + 1] = (str(WHO_TAG_CLASS) or "c-") .. '"' .. className .. '"'
    end
    if levels then parts[#parts + 1] = levels end   -- "20-35": the game gives 50 names at most, a range reaches others
    local text = table.concat(parts, " ")
    local origin = (Enum and Enum.SocialWhoOrigin and Enum.SocialWhoOrigin.Social) or 1
    whoHush()
    Who.target, Who.classFile = burst, classFile
    local ok, err = pcall(C_FriendList.SendWho, text, origin)
    if not ok then ok, err = pcall(C_FriendList.SendWho, text) end
    stat("who")
    AT.Log("who", ok and "asked" or ("refused " .. tostring(err)), text)
    if not ok then whoRelease(); return false end
    C_Timer.After(6, function() if Who.target == burst then whoRelease() end end)
    return true
end
AT.WhoAsk = whoAsk   -- for BgQueue.lua / AskNearby.lua: a /who of a zone, from a click only

-- Is this /who row of the class we search? The class token first, else the class's name in the client's language
local function whoClassMatches(info, classFile)
    if not classFile then return true end
    local token = str(info.filename) or str(info.classFilename) or str(info.classFile)
    if token then return string.upper(token) == classFile end
    local name = str(info.classStr) or str(info.class)
    if not name then return true end   -- nothing to tell by: ask them, the addon answers only if it is a taxi
    local male = LOCALIZED_CLASS_NAMES_MALE and LOCALIZED_CLASS_NAMES_MALE[classFile]
    local female = LOCALIZED_CLASS_NAMES_FEMALE and LOCALIZED_CLASS_NAMES_FEMALE[classFile]
    return name == male or name == female or string.upper(name) == classFile
end

local function whoResults()
    local b = Who.target
    if not b then return end
    local okN, n = pcall(C_FriendList.GetNumWhoResults)
    if not okN or isSecret(n) or type(n) ~= "number" then n = 0 end
    local found, noName, otherClass = 0, 0, 0
    for i = 1, math.min(n, 50) do
        local ok, info = pcall(C_FriendList.GetWhoInfo, i)
        if ok and type(info) == "table" then
            -- the first rows of every search go to the log, so the fields this client gives can be read
            if i <= 2 then
                local parts = {}
                for k, v in pairs(info) do
                    if not isSecret(v) and (type(v) == "string" or type(v) == "number" or type(v) == "boolean") then
                        parts[#parts + 1] = k .. "=" .. tostring(v)
                    elseif isSecret(v) then
                        parts[#parts + 1] = k .. "=<secret>"
                    end
                end
                table.sort(parts)
                AT.Log("whorow", i, table.concat(parts, " "))
            end
            local name = str(info.fullName) or str(info.name)
            if name and AT.NoteWho then AT.NoteWho(name, info) end
            if not name then noName = noName + 1
            elseif not whoClassMatches(info, Who.classFile) then otherClass = otherClass + 1
            elseif burstAdd(b, name) then found = found + 1 end
        end
    end
    b.found = b.found + found
    AT.Log("who", "results", n, found .. " taken, " .. otherClass .. " other class, " .. noName .. " no name")
    whoRelease()
    pump(b)
end

-- ---------------------------------------------------------------------------
-- host status: who runs a taxi where, for the map and the table

AT.hosts = {}    -- [norm] = { name, role, stop, state, price, helpers, queue, free, seen, gossip }
AT.demand = {}   -- [stop id] = { count, seen }: passengers who found no taxi there

-- state: R ready (helpers and shards), P waiting for helpers, X no shards, H a helper
local function inInstance()
    local ok, inside = pcall(IsInInstance)
    return ok and inside and true or false
end
AT.InInstance = inInstance

-- Hosting or helping, but not there right now: away (AFK) or on a flight. Nobody sees him until he is back.
function AT.PausedWhy()
    if UnitIsAFK and UnitIsAFK("player") then return "afk" end
    if UnitOnTaxi and UnitOnTaxi("player") then return "flying" end
    return nil
end

function AT.MyStatus()
    local db = AzerothTaxiDB
    if inInstance() then return "O" end   -- in a dungeon or raid: never shown as a taxi or a helper
    if AT.PausedWhy() and not AT.help.warlock then return "O" end   -- away or on a flight: paused
    local station = AT.Station()
    if db.taxiOn and AT.HostKind() == "mage" then
        local ok = AT.NoReagent() or AT.Runes() > 0 or db.testMode
        return "M", station or AT.NearestStopInZone(), ok and "R" or "X"
    elseif db.taxiOn and AT.HostKind() == "warlock" then
        local free = AT.FreeShards()
        local state = (free < 1 and not db.testMode) and "X" or (AT.ReadyHelpers() >= C.HELPERS and "R" or "P")
        return "W", station, state
    elseif AT.HostKind() == "warlock" and AT.host.gatherUntil and GetTime() < AT.host.gatherUntil then
        return "W", station, "G"
    elseif db.helperOn and not IsInGroup() and not AT.RideActive() then
        -- a helper is useful anywhere in a zone: shown at the stop nearest to him
        local spot = station or AT.NearestStopInZone()
        if spot then return "H", spot, "H" end
    end
    return "O", station, "-"
end

-- Why a helper is not shown to warlocks right now (nil = he is shown)
function AT.HelperHidden()
    local db = AzerothTaxiDB
    if not db.helperOn or AT.help.warlock then return nil end
    if inInstance() then return L["You are in a dungeon - warlocks do not see you until you are out."] end
    if AT.PausedWhy() == "afk" then return L["You are away (AFK) - warlocks see you again when you are back."] end
    if AT.PausedWhy() == "flying" then return L["You are on a flight - warlocks see you again when you land."] end
    if IsInGroup() then return L["You are in a group, so warlocks do not see you: a warlock has to invite his helpers into his own group. Leave the group to be seen."] end
    if AT.RideActive() then return L["You are on a ride - warlocks see you again when it is over."] end
    if not (AT.Station() or AT.NearestStopInZone()) then return L["No stop in this zone - warlocks see you in a zone with a city or a dungeon."] end
    return nil
end

-- Players we cannot reach: the game said "No player named X" (offline, or the other faction).
-- If X still talks on the network minutes later, X is of the other faction: never shown again (30 days).
AT.unreachable = {}   -- [norm] = GetTime()
function AT.MyFaction()
    local f = UnitFactionGroup and UnitFactionGroup("player")
    return f == "Alliance" and "A" or (f == "Horde" and "H" or "-")
end
-- the realm's name, as the game gives it (on WoW Forever it is empty)
function AT.MyRealmName()
    local r = (GetNormalizedRealmName and GetNormalizedRealmName()) or (GetRealmName and GetRealmName())
    r = type(r) == "string" and string.gsub(r, "[%s;/,%-]", "") or ""
    return r ~= "" and r or "-"
end
-- the realm sent to the network: its id ("r93") when the game has one - WoW Forever gives no realm
-- name, but every server type has its own id - else the name
function AT.MyRealm()
    local ok, id = pcall(function() return GetRealmID and GetRealmID() end)
    if ok and type(id) == "number" and id > 0 then return "r" .. id end
    return AT.MyRealmName()
end
-- true when the realm told by another player is surely not mine. An id and a name cannot be compared.
function AT.OtherRealm(r)
    local mine = AT.MyRealm()
    if not r or r == "" or r == "-" or mine == "-" then return false end
    local isId = function(x) return string.match(x, "^r%d+$") ~= nil end
    if isId(r) ~= isId(mine) then return false end
    return string.lower(r) ~= string.lower(mine)
end
-- true when the faction told by another player is not mine
function AT.OtherFactionCode(fc)
    return fc ~= nil and fc ~= "" and fc ~= "-" and AT.MyFaction() ~= "-" and fc ~= AT.MyFaction()
end
-- Where this player is: faction, realm (server type on WoW Forever) and region - the network is counted for this only
function AT.Scope()
    local fac = UnitFactionGroup and UnitFactionGroup("player")
    local realm = GetRealmName and GetRealmName() or nil
    if type(realm) ~= "string" or realm == "" then realm = L["this realm"] end   -- WoW Forever gives no realm name
    local regions = { [1] = "US", [2] = "KR", [3] = "EU", [4] = "TW", [5] = "CN" }
    local ok, rid = pcall(function() return GetCurrentRegion and GetCurrentRegion() end)
    local region = ok and regions[rid] or nil
    if not region and GetCurrentRegionName then
        local ok2, n = pcall(GetCurrentRegionName); region = ok2 and type(n) == "string" and n or nil
    end
    return fac, realm, region
end
local function otherFaction(key)
    local of = AzerothTaxiDB and AzerothTaxiDB.otherFaction
    local t = of and of[key]
    return t and time() - t < 30 * 86400
end
function AT.Unreachable(name)
    local key = norm(name)
    if not key then return end
    AT.unreachable[key] = GetTime()
    if AT.hosts[key] then
        AT.hosts[key] = nil
        AT.Log("net", "unreachable, taken off the map", name)
        AT.Refresh()
    end
end
local function markOtherFaction(name)
    local db = AzerothTaxiDB
    db.otherFaction = db.otherFaction or {}
    local key = norm(name)
    if not key or (db.otherFaction[key] and time() - db.otherFaction[key] < 30 * 86400) then return end
    db.otherFaction[key] = time()
    AT.hosts[key] = nil
    if db.book then db.book[key] = nil end
    AT.Log("net", "other faction", name)
end
AT.MarkOtherFaction = markOtherFaction

local function hostSet(name, role, stopId, state, extra, gossip, age)
    local key = norm(name)
    if not key or key == norm(AT.FullName("player")) then return end
    if otherFaction(key) then return end
    local un = AT.unreachable[key]
    if un then
        if gossip and GetTime() - un < 1800 then return end   -- others still relay him: not before we hear him again
        if not gossip then
            if GetTime() - un < 600 then markOtherFaction(name); return end   -- talks, but cannot be whispered
            AT.unreachable[key] = nil
        end
    end
    if role == "O" then AT.hosts[key] = nil; return end
    local seen = GetTime() - (age or 0)
    local old = AT.hosts[key]
    if gossip and old and old.seen >= seen then return end   -- what we heard ourselves wins
    local h = { name = name, role = role, stop = stopId, state = state, seen = seen, gossip = gossip }
    if extra then for k, v in pairs(extra) do h[k] = v end end
    AT.hosts[key] = h
    bookAdd(name, role == "W" and "WARLOCK" or nil, stopId, role)
end

local function hostFresh(h) return h and GetTime() - h.seen < C.HOST_STALE end

-- One word for a host's state, right for his class: a mage has runes, a warlock has shards
function AT.StateLabel(h, color)
    local st, role = h and h.state, h and h.role
    local txt, c
    if role == "M" then
        if st == "X" then txt, c = "no runes", "ff6060" else txt, c = "ready", "66ff44" end
    elseif role == "H" then txt, c = "waiting", "aaaaaa"
    elseif st == "R" then txt, c = "ready", "66ff44"
    elseif st == "X" then txt, c = "no shards", "ff6060"
    elseif st == "O" then txt, c = "off", "aaaaaa"
    else txt, c = "needs helpers", "ffd100" end
    txt = L[txt]
    if color then return "|cff" .. c .. txt .. "|r" end
    return txt
end

-- What the map and the table show for a stop
function AT.StopStatus(stopId)
    local s = { ready = 0, partial = 0, noshards = 0, helpers = 0, mages = 0, hosts = {}, best = nil, demand = 0 }
    for _, h in pairs(AT.hosts) do
        if h.stop == stopId and hostFresh(h) then
            s.hosts[#s.hosts + 1] = h
            if h.role == "H" then s.helpers = s.helpers + 1
            elseif h.role == "M" then
                if h.state == "X" then s.magesOut = (s.magesOut or 0) + 1 else s.mages = s.mages + 1 end
            elseif h.state == "R" then s.ready = s.ready + 1
            elseif h.state == "P" or h.state == "G" then s.partial = s.partial + 1
            else s.noshards = s.noshards + 1 end
            if h.role == "W" and h.price and (not s.best or h.price < s.best.price) then s.best = h end
            if h.role == "M" and h.state ~= "X" and h.price and (not s.bestPortal or h.price < s.bestPortal.price) then s.bestPortal = h end
        end
    end
    local d = AT.demand[stopId]
    if d and GetTime() - d.seen < C.WANTED_FOR then s.demand = d.count end
    local hw = AT.helpWanted and AT.helpWanted[stopId]
    if hw and GetTime() - hw.seen < C.WANTED_FOR then s.helpWanted = hw.name end
    -- our own stand counts too
    local role, station, state = AT.MyStatus()
    if station and station.id == stopId and role ~= "O" then
        if role == "H" then s.helpers = s.helpers + 1
        elseif role == "M" then
            if state == "X" then s.magesOut = (s.magesOut or 0) + 1 else s.mages = s.mages + 1 end
        elseif state == "R" then s.ready = s.ready + 1 else s.partial = s.partial + 1 end
        s.mine = true
    end
    -- warlocks on call for this stop's zone (ride requests): they come when a request names a price
    s.onCall = AT.ReqOnCallCount and AT.ReqOnCallCount(stopId, "summon") or 0
    s.level = (s.ready > 0 and "ready") or (s.partial > 0 and "partial") or (s.helpers > 0 and "helpers")
        or (s.noshards > 0 and "partial") or "none"
    return s
end

-- Mages hosting in the player's own zone: only they can portal him (a mage far away cannot)
function AT.MagesNearMe()
    local here = AT.ZoneMap and AT.ZoneMap()
    local zoneText = str(GetRealZoneText and GetRealZoneText())
    local n, best = 0, nil
    for _, h in pairs(AT.hosts) do
        if h.role == "M" and h.state ~= "X" and hostFresh(h) then
            local st = AT.GetStop(h.stop)
            if st and ((st.map and st.map == here) or (zoneText and AT.ZoneName(st) == zoneText)) then
                n = n + 1
                if h.price and (not best or h.price < best.price) then best = h end
            end
        end
    end
    return n, best
end

-- Is this mage near me (same zone)?
function AT.MageNearMe(h)
    local st = AT.GetStop(h.stop)
    local here = AT.ZoneMap and AT.ZoneMap()
    local zoneText = str(GetRealZoneText and GetRealZoneText())
    return st and ((st.map and st.map == here) or (zoneText and AT.ZoneName(st) == zoneText)) and true or false
end

local function gossipList(limit)
    local list = {}
    for _, h in pairs(AT.hosts) do
        -- custom stops ("@name") are long and mean nothing without their coordinates: not passed on
        if hostFresh(h) and h.stop and string.sub(h.stop, 1, 1) ~= "@" and not (h.role == "M" and h.state == "X") then list[#list + 1] = h end
    end
    table.sort(list, function(a, b) return a.seen > b.seen end)
    local parts = {}
    for i = 1, math.min(limit or C.GOSSIP, #list) do
        local h = list[i]
        parts[#parts + 1] = h.name .. "/" .. h.stop .. "/" .. ((h.role == "H" or h.role == "M") and h.role or h.state or "P") .. "/" .. math.floor(GetTime() - h.seen)
    end
    return table.concat(parts, ",")
end

local function demandList()
    local parts = {}
    for id, w in pairs(AT.host.wanted) do
        if GetTime() - (w.at or 0) < C.WANTED_FOR then parts[#parts + 1] = id .. ":" .. w.count end
    end
    return table.concat(parts, ",")
end

-- one status answer per asker in 30 s
local statusReplied = {}
function AT.StatusReplyOk(sender)
    local key = norm(sender) or tostring(sender)
    if statusReplied[key] and GetTime() - statusReplied[key] < 30 then return false end
    statusReplied[key] = GetTime()
    return true
end

local function statusFields()
    local role, station, state = AT.MyStatus()
    local rx, rn = ratingFields()
    local function build(gossip, demand)
        return { "S", role, station and station.id or "-", state, AT.HostKind() == "mage" and AT.MyPortalPrice() or AT.MyPrice(), (AT.ReadyHelpers()), #AT.host.queue,
            AT.FreeShards(), AT.VERSION, AT.RulesCode(), demand, gossip, rx, rn,
            station and station.kind == "custom" and station.map or "-",
            station and station.kind == "custom" and math.floor(station.x * 1000) or "-",
            station and station.kind == "custom" and math.floor(station.y * 1000) or "-",
            station and station.kind == "custom" and string.sub((string.gsub(station.name, "[;/,]", " ")), 1, 40) or "-",
            AT.MyFaction(), AT.MyRealm() }
    end
    -- a message is cut at 250 bytes, and faction and realm come last: the extras shrink until it fits
    local demand = demandList()
    for g = C.GOSSIP, 0, -1 do
        local f = build(g > 0 and gossipList(g) or "", demand)
        local len = #PROTO
        for _, v in ipairs(f) do len = len + 1 + #tostring(v == nil and "-" or v) end
        if len <= 248 then return unpack(f) end
        if g == 0 then
            f = build("", "")
            return unpack(f)
        end
    end
end

local function onStatus(sender, f)
    -- S;role;stop;state;price;helpers;queue;free;version;rules;demand;gossip
    local role, stopId, state = f[3], f[4], f[5]
    seenVersion(f[10], sender)
    -- 0.6.5+: his faction. The other faction cannot be summoned, ported or whispered.
    if f[20] and f[20] ~= "-" and f[20] ~= "" and AT.MyFaction() ~= "-" and f[20] ~= AT.MyFaction() then
        markOtherFaction(sender); AT.Refresh(); return
    end
    -- 0.6.6+: his realm. The network channel reaches other realms (Normal, PvP, Roleplay), rides do not.
    if AT.OtherRealm(f[21]) then
        markOtherFaction(sender); AT.Refresh(); return
    end
    local realm = string.match(sender, "%-(.+)$")
    if realm and AT.MyRealmName() ~= "-" and string.lower((string.gsub(realm, "[%s%-]", ""))) ~= string.lower(AT.MyRealmName()) then
        markOtherFaction(sender); AT.Refresh(); return
    end
    if f[11] ~= AT.RulesCode() then role = "O" end   -- another rule set: not shown
    -- a custom stop: where it is
    if stopId and string.sub(stopId, 1, 1) == "@" and tonumber(f[16]) then
        local cs = AT.CustomStops[stopId] or {}
        cs.id, cs.kind, cs.map, cs.x, cs.y = stopId, "custom", tonumber(f[16]), (tonumber(f[17]) or 500) / 1000, (tonumber(f[18]) or 500) / 1000
        cs.name = (f[19] and f[19] ~= "-") and f[19] or L["Custom stop"]
        cs.host, cs.seen, cs.territory = sender, GetTime(), "Contested"
        cs.icon = "Interface\\AddOns\\AzerothTaxi\\Media\\" .. (role == "M" and "host_mage" or "host_warlock")
        cs.role = role
        local okI, info = pcall(C_Map.GetMapInfo, cs.map)
        cs.zone = okI and type(info) == "table" and info.name or "?"
        AT.CustomStops[stopId] = cs
    end
    if (role == "W" or role == "M") and tonumber(f[6]) then AT.MarketNote(sender, role, tonumber(f[6])) end
    hostSet(sender, role, stopId ~= "-" and stopId or nil, state,
        { price = tonumber(f[6]), helpers = tonumber(f[7]), queue = tonumber(f[8]), free = tonumber(f[9]),
          rating = tonumber(f[14]) and tonumber(f[14]) > 0 and tonumber(f[14]) / 10 or nil, ratings = tonumber(f[15]) })
    -- stop ids may hold "_" (bag_wf...); clients older than 0.6.8 read only letters and digits and skip them
    for id, count in string.gmatch(f[12] or "", "([%w_]+):(%d+)") do
        if AT.StopById[id] then AT.demand[id] = { count = tonumber(count), seen = GetTime() } end
    end
    for name, stopId2, st, age in string.gmatch(f[13] or "", "([^/,]+)/([%w_]+)/(%u)/(%d+)") do
        if AT.GetStop(stopId2) then
            hostSet(name, (st == "H" or st == "M") and st or "W", stopId2, st == "M" and "R" or st, nil, true, tonumber(age))
        end
    end
    AT.Refresh()
end

-- Ask the known taxi users how they stand (the map's refresh). From a click.
function AT.AskStatus()
    -- one ask per 10 s, however often the map opens or Refresh is clicked: every taxi and helper answers it
    if AT.lastAskStatus and GetTime() - AT.lastAskStatus < 10 then return end
    AT.lastAskStatus = GetTime()
    local list = {}
    for _, e in pairs(AzerothTaxiDB.book) do
        if (e.class == "WARLOCK" or e.role == "W" or e.role == "H") and time() - (e.seen or 0) < 7 * 86400 then
            list[#list + 1] = e
        end
    end
    table.sort(list, function(a, b) return (a.seen or 0) > (b.seen or 0) end)
    local b = newBurst({ "S?" })
    for i = 1, math.min(#list, C.STATUS_ASK_MAX) do burstAdd(b, list[i].name) end
    sendAll("S?")
    if AT.PingOnline then AT.PingOnline() end
    -- strangers who never answered yet: the realm's warlocks (a /who needs the player's click)
    if AT.InClick and AT.InClick() and AT.WhoRealm then AT.WhoRealm(b) end
    AT.statusBurst = b
    stat("statusAsks")
    pump(b)
    return b.found + #b.queue
end

-- /who for warlocks or mages in my zone (each click the other class); addon users are asked how they
-- stand, the others become invitation candidates. Needs the player's click.
function AT.WhoHere()
    local zone = str(GetRealZoneText and GetRealZoneText())
    if not zone or not (AT.InClick and AT.InClick()) then return false end
    AT.whoHereClass = AT.whoHereClass == "WARLOCK" and "MAGE" or "WARLOCK"
    local b = newBurst({ "S?" })
    local ok = whoAsk({ zone = zone }, nil, b, AT.whoHereClass)
    pump(b)
    return ok, AT.whoHereClass
end

-- A warlock or a mage in sight that we know nothing about: ask him once how he stands (hidden whisper;
-- a player without the addon never sees it). At most 10 a minute, each player once in 10 minutes.
local probed, probeCount, probeMinute = {}, 0, 0
function AT.Probe(name)
    local key = norm(name)
    if not key or AT.hosts[key] or (probed[key] and GetTime() - probed[key] < 600) then return end
    local minute = math.floor(GetTime() / 60)
    if minute ~= probeMinute then probeMinute, probeCount = minute, 0 end
    if probeCount >= 10 then return end
    probeCount = probeCount + 1
    probed[key] = GetTime()
    local b = newBurst({ "S?" })
    burstAdd(b, name)
    pump(b)
end


-- ---------------------------------------------------------------------------
-- Demo mode (/taxi demo): invented taxis, ratings and history, so every window looks lived in - for
-- screenshots. Nothing of it is saved: the real data comes back when demo mode ends or at logout.

local DEMO_KEYS = { "rides", "trips", "helps", "ratings", "paxRatings", "myRatings", "myPaxRatings", "owed", "helperPaid", "market", "book" }
local DEMO_NAMES = { "Morgrax Shadowcall", "Elyndra Starweave", "Thokk Ironhide", "Vashira Nightbloom", "Kelzar Grimfang",
    "Lunara Frostveil", "Drogan Ashmantle", "Silwen Brightleaf", "Gorvak Bonecrusher", "Mirelle Dawnsong",
    "Zul'tarak Hexblade", "Brannoc Stoutale", "Ysolde Moonwhisper", "Kragg Thunderhoof", "Nerissa Duskwind" }

-- Invented players of the demo and the simulator: never saved, never asked for a ride
local DEMO_SET
function AT.FakeName(name)
    if type(name) ~= "string" then return false end
    if not DEMO_SET then
        DEMO_SET = {}
        for _, n in ipairs(DEMO_NAMES) do DEMO_SET[n:lower()] = true end
    end
    local l = name:lower()
    return DEMO_SET[l] or l:find("%-sim$") ~= nil
end

local function demoHosts()
    local now = GetTime()
    local function host(i, role, stop, state, price, helpers, rating, ratings)
        local name = DEMO_NAMES[i]
        AT.hosts[norm(name)] = { name = name, role = role, stop = stop, state = state, price = price, helpers = helpers or 0,
            queue = math.random(0, 2), free = 12, rating = rating, ratings = ratings, seen = now - math.random(5, 120), demo = true }
    end
    host(1, "W", "org", "R", 6000, 2, 4.9, 41)
    host(2, "M", "org", "R", 4500, 0, 4.8, 63)
    host(3, "W", "brm", "R", 9000, 2, 4.7, 18)
    host(4, "W", "sm", "P", 5000, 1, 5.0, 7)
    host(5, "W", "zf", "R", 0, 2, 4.9, 29)
    host(6, "M", "uc", "R", 5000, 0, 4.6, 22)
    host(7, "W", "mara", "G", 7000, 0, 4.8, 12)
    host(8, "H", "mara", "H", nil, 0)
    host(9, "W", "strat", "R", 12000, 2, 4.5, 33)
    host(10, "H", "ulda", "H", nil, 0)
    host(11, "W", "dm", "P", 8000, 1, 4.7, 9)
    host(12, "M", "tb", "R", 4000, 0, 4.9, 15)
    host(13, "W", "@Ysolde Moonwhisper", "R", 6500, 2, 4.8, 21)
    AT.CustomStops["@Ysolde Moonwhisper"] = { id = "@Ysolde Moonwhisper", kind = "custom", name = "Near Maraudon", map = 1443,
        x = 0.30, y = 0.55, zone = "Desolace", host = "Ysolde Moonwhisper", seen = now, territory = "Contested",
        icon = "Interface\\AddOns\\AzerothTaxi\\Media\\host_warlock", demo = true }
    AT.hosts[norm(DEMO_NAMES[13])].stop = "@Ysolde Moonwhisper"
    AT.demand.scho = { count = 3, seen = now }
    AT.demand.rfk = { count = 2, seen = now }
    AT.demand.st = { count = 1, seen = now }
    for i = 1, 12 do
        local h = AT.hosts[norm(DEMO_NAMES[i])]
        if h and (h.role == "W" or h.role == "M") then AT.MarketNote(h.name, h.role, h.price) end
    end
end

local function demoHistory(db)
    local stops = { "org", "uc", "brm", "sm", "zf", "mara", "strat", "dm", "scho", "rfc", "wc", "sfk", "ulda", "st" }
    local from = { "Orgrimmar", "The Barrens", "Tanaris", "Stranglethorn Vale", "Ashenvale", "Feralas", "Badlands", "Desolace" }
    local now = time()
    db.rides, db.trips, db.helps = {}, {}, {}
    for i = 1, 46 do
        local fare = ({ 0, 4500, 5500, 6000, 6000, 7000, 8000, 10000 })[math.random(1, 8)]
        local portal = math.random() < 0.2
        local shard, lock, helper
        if portal then shard, lock, helper = 2000, fare - 2000, 0 else shard, lock, helper = AT.SplitSummon(fare) end
        db.rides[#db.rides + 1] = { t = now - math.random(60, 7 * 86400), stop = stops[math.random(#stops)], fare = math.max(fare, portal and 2000 or 0),
            shard = shard, lock = math.max(0, lock), helper = helper, helpers = portal and 0 or 2,
            passenger = DEMO_NAMES[math.random(#DEMO_NAMES)], from = from[math.random(#from)], wait = math.random(20, 160),
            kind = portal and "portal" or nil }
    end
    for i = 1, 14 do
        db.trips[#db.trips + 1] = { t = now - math.random(60, 10 * 86400), stop = stops[math.random(#stops)],
            fare = ({ 0, 5000, 6000, 7000 })[math.random(1, 4)], driver = DEMO_NAMES[math.random(#DEMO_NAMES)],
            from = from[math.random(#from)], wait = math.random(15, 90), kind = math.random() < 0.3 and "portal" or "summon" }
    end
    for i = 1, 11 do
        db.helps[#db.helps + 1] = { t = now - math.random(60, 6 * 86400), warlock = DEMO_NAMES[math.random(1, 5)],
            amount = ({ 750, 916, 1000, 1166 })[math.random(1, 4)], stop = stops[math.random(#stops)] }
    end
    table.sort(db.rides, function(a, b) return a.t < b.t end)
    table.sort(db.trips, function(a, b) return a.t < b.t end)
    table.sort(db.helps, function(a, b) return a.t < b.t end)
    local function ratings(n, avgHigh)
        local r = { sum = 0, count = 0, list = {} }
        for i = 1, n do
            local st = math.random() < avgHigh and 5 or 4
            r.sum, r.count = r.sum + st, r.count + 1
            r.list[#r.list + 1] = { t = now - math.random(60, 9 * 86400), stars = st, from = DEMO_NAMES[math.random(#DEMO_NAMES)] }
        end
        table.sort(r.list, function(a, b) return a.t < b.t end)
        return r
    end
    db.ratings, db.paxRatings = ratings(31, 0.85), ratings(9, 0.9)
    db.myRatings, db.myPaxRatings = {}, {}
    for i = 1, 9 do
        local n = DEMO_NAMES[i]
        db.myRatings[norm(n)] = { stars = math.random() < 0.8 and 5 or 4, t = now - math.random(60, 9 * 86400), name = n }
        db.myPaxRatings[norm(DEMO_NAMES[16 - i])] = { stars = math.random() < 0.8 and 5 or 4, t = now - math.random(60, 9 * 86400), name = DEMO_NAMES[16 - i] }
    end
    db.owed = { [norm(DEMO_NAMES[4])] = { name = DEMO_NAMES[4], amount = 2748 }, [norm(DEMO_NAMES[8])] = { name = DEMO_NAMES[8], amount = 1832 } }
    db.helperPaid = {}
    db.market = {}
end

function AT.SetDemo(on)
    local db = AzerothTaxiDB
    if on and not AT.demo then
        AT.demo = { session = AT.session, queue = AT.host.queue, wanted = AT.host.wanted }
        for _, k in ipairs(DEMO_KEYS) do AT.demo[k] = db[k] end
        demoHistory(db)
        demoHosts()
        AT.session = { rides = 7, gold = 41500, shards = 3500, lock = 25000, helpers = 13000, helpersPaid = 6500, started = time() - 5400 }
        AT.host.queue = {
            { name = DEMO_NAMES[14], id = "d1", stop = "org", price = 6000, at = GetTime() - 40, from = "The Barrens", inGroup = true, rating = 5.0, ratings = 4, demo = true },
            { name = DEMO_NAMES[15], id = "d2", stop = "org", price = 6000, at = GetTime() - 15, from = "Durotar", rating = 4.5, ratings = 2, demo = true },
        }
        AT.host.wanted = { scho = { count = 3, at = GetTime() }, rfk = { count = 2, at = GetTime() } }
        AT.demo.ticker = C_Timer.NewTicker(20, function()
            for _, h in pairs(AT.hosts) do if h.demo then h.seen = GetTime() - math.random(5, 60) end end
            AT.Refresh()
        end)
        AT.Say(L["Demo mode |cff66ff44on|r: invented taxis, ratings and history for screenshots. Nothing is saved. /taxi demo again to end it."])
    elseif not on and AT.demo then
        for _, k in ipairs(DEMO_KEYS) do db[k] = AT.demo[k] end
        AT.session, AT.host.queue, AT.host.wanted = AT.demo.session, AT.demo.queue, AT.demo.wanted
        if AT.demo.ticker then AT.demo.ticker:Cancel() end
        for key, h in pairs(AT.hosts) do if h.demo then AT.hosts[key] = nil end end
        for id, cs in pairs(AT.CustomStops) do if cs.demo then AT.CustomStops[id] = nil end end
        AT.demand.scho, AT.demand.rfk, AT.demand.st = nil, nil, nil
        AT.demo = nil
        AT.Say(L["Demo mode |cffff6666off|r: your own data is back."])
    end
    AT.Refresh()
end

-- Tell the guild how we stand (taxi or helper switched, every few minutes while on)
local function announce()
    local role = AT.MyStatus()
    if role == "O" and not AT.wasAnnounced then return end
    AT.wasAnnounced = role ~= "O"
    -- helpers tell the whole network while it is small (under ~60 online); with thousands only their guild,
    -- and warlocks find them in their zone (Find helpers)
    if role == "H" and AT.OnlineSampled and AT.OnlineSampled() then sendGuild(statusFields()) else sendAll(statusFields()) end
end
AT.Announce = announce

-- ---------------------------------------------------------------------------
-- reputation: summons not paid for

local REPORT_TTL = 30 * 86400

function AT.Reports(name)
    local list = AzerothTaxiDB.reports[norm(name) or ""]
    local n = 0
    if list then
        for by, at in pairs(list) do
            if time() - at < REPORT_TTL then n = n + 1 else list[by] = nil end
        end
    end
    return n
end

local function addReport(passenger, by)
    local key = norm(passenger)
    if not key then return end
    local r = AzerothTaxiDB.reports
    r[key] = r[key] or {}
    r[key][norm(by) or by] = time()
end

-- A passenger who was summoned and left without paying: kept, and told to the warlocks we know
local function reportUnpaid(name)
    local me = AT.FullName("player")
    addReport(name, me)
    stat("unpaid")
    AT.Log("rep", "unpaid", name)
    local told = 0
    for _, e in pairs(AzerothTaxiDB.book) do
        if told >= 8 then break end
        if e.class == "WARLOCK" or e.role == "W" then
            if send(e.name, "R", name) then told = told + 1 end
        end
    end
    sendGuild("R", name)
    AT.Say(AT.LF("|cffffffff%s|r left without paying - reported to %s warlocks.", name, told))
end

-- ---------------------------------------------------------------------------
-- passenger: the ride
-- AT.ride.state: search -> offers -> accepted -> group -> arrived -> paid; or failed

AT.ride = nil

local function newId()
    return tostring(math.random(100000, 999999))
end
AT.NewId = newId

function AT.RideActive()
    local r = AT.ride
    return r and r.state ~= "failed" and r.state ~= "paid"
end

-- Put the fare into the trade window: through Blizzard's own gold box (so the player sees it), and
-- The fare and the trade: this client forbids addons to put money into a trade (C_TradeInfo.SetTradeMoney
-- is protected, and touching the gold box from an addon would call it and get blocked). So the addon only
-- tells the player, big and clear, how much to put in - he types it himself.
local function fillTrade(amount, why)
    if not amount or amount <= 0 then return end
    C_Timer.After(0.3, function()
        AT.Alert(AT.LF("Put %s in the trade window, then click Trade.", AT.Money(amount)), { r = 1, g = 0.82, b = 0 }, false)
    end)
    AT.Log("trade", "hint " .. tostring(why), amount)
end
AT.FillTrade = fillTrade

local function rideEnd(state, msg)
    local r = AT.ride
    if not r then return end
    if state == "failed" and r.state ~= "failed" then r.failedAt = r.state end
    r.state, r.msg, r.endedAt = state, msg, GetTime()
    if state == "failed" then stat("ridesFailed") end
    if not r.journaled and not r.sim then
        r.journaled = true
        AT.Journal({ role = "passenger", how = r.chosen and r.chosen.kind or (r.how == "mage" and "portal" or (r.how == "queue" and "queue" or "summon")), stop = r.stop and r.stop.id,
            other = r.chosen and r.chosen.name, price = r.chosen and r.chosen.price, result = state, why = msg,
            wait = math.floor(GetTime() - (r.at or GetTime())), step = r.failedAt })
    end
    AT.Refresh()
end
AT.RideEnd = rideEnd

-- "Your own helpers": members of my group who stand in the zone of the stop can click the warlock's portal.
-- With two of them a lone warlock joins MY group for the summon (and leaves it after) - nobody leaves the group.
-- Returns how many, and the leader of my group (who has to invite the warlock).
function AT.OwnHelpers(stop)
    if not (stop and stop.map and IsInGroup and IsInGroup()) then return 0 end
    if stop.kind == "custom" then return 0 end
    local members = GetNumGroupMembers and GetNumGroupMembers() or 0
    if not IsInRaid() and members >= 5 then return 0 end   -- a full party: no room for the warlock
    local n, leader = 0, nil
    local units = {}
    if IsInRaid() then for i = 1, 40 do units[#units + 1] = "raid" .. i end
    else for i = 1, 4 do units[#units + 1] = "party" .. i end end
    for _, u in ipairs(units) do
        if UnitExists(u) and not UnitIsUnit(u, "player") then
            if UnitIsGroupLeader(u) then leader = AT.FullName(u) end
            local map = C_Map and C_Map.GetBestMapForUnit and C_Map.GetBestMapForUnit(u)
            if map and map == stop.map and UnitIsConnected(u) and not UnitIsDeadOrGhost(u) then n = n + 1 end
        end
    end
    if UnitIsGroupLeader("player") then leader = AT.FullName("player") end
    return n, leader
end

-- Already in a group (friends, a dungeon group)? The taxi has to invite you, so leave it first - with the
-- player's yes. The popup's button is a click, so the search can still run from it.
local startRideNow
if StaticPopupDialogs then
    StaticPopupDialogs["AZEROTHTAXI_LEAVE"] = {
        text = "%s",
        button1 = YES or "Yes",
        button2 = NO or "No",
        OnAccept = function(_, data)
            local r = AT.ride
            if not (data and r and r.id == data.id) then return end
            local leave = (C_PartyInfo and C_PartyInfo.LeaveParty) or LeaveParty
            if leave then pcall(leave) end
            r.mustLeave, r.askingLeave = nil, nil
            AT.Safe("ride", AT.TakeBest)
        end,
        OnCancel = function(_, data, reason)
            local r = AT.ride
            if not (data and r and r.id == data.id) then return end
            r.askingLeave = nil
            if AT.CancelRide then AT.CancelRide(true) end
            AT.Say(L["You stay in your group. The ride is cancelled."])
        end,
        timeout = 45, whileDead = true, hideOnEscape = true, preferredIndex = 3,
    }
end

-- the small bar opens big while something happens (a ride), and goes back when it is over
function AT.BarOpenForAction()
    if AT.BarMinimized and AT.BarMinimized() and AT.MinimizeBar then
        AT.MinimizeBar(false)
        AT.barAutoOpened = true
    end
end
function AT.BarBackAfterAction()
    if AT.barAutoOpened and AT.MinimizeBar and not AT.ride then
        AT.barAutoOpened = nil
        AT.MinimizeBar(true)
    end
end

function AT.StartRide(stopId, how)
    -- a battleground: a queue ride (BgQueue.lua) - a player at a battlemaster queues you as a group
    if AT.BgById and AT.BgById[stopId] and AT.StartQueueRide then return AT.StartQueueRide(stopId) end
    AT.BarOpenForAction()
    if AT.sim and AT.EndSimForReal then AT.EndSimForReal() end   -- a real ride: the simulation ends first
    local r = AT.ride
    local inTaxi = r and r.chosen and AT.UnitOf(r.chosen.name)
    if not inTaxi then
        -- a warlock or a mage of my group who runs a taxi: stay, he takes me from here
        for _, h in pairs(AT.hosts) do
            if (h.role == "W" or h.role == "M") and hostFresh(h) and AT.UnitOf(h.name) then inTaxi = true; break end
        end
    end
    if IsInGroup() and not inTaxi then
        local stop = AT.GetStop(stopId)
        local own = (how ~= "mage") and AT.OwnHelpers(stop) or 0
        if own >= C.HELPERS then return startRideNow(stopId, "warlock", true) end   -- my group helps: stay in it
    end
    -- in a group: search first, stay in the group. Only when a taxi is found does the addon ask to leave it.
    startRideNow(stopId, how)
    if AT.ride and IsInGroup() and not inTaxi then AT.ride.mustLeave = true end
end

-- Start a ride to a stop. Must run from a click: the /who search needs one, and one click gets one search.
-- A dungeon: warlocks standing at it. A capital: mages where you stand (a portal) when you are in a city,
-- else warlocks in that capital; the bar then offers the other search with one more click.
startRideNow = function(stopId, how, join)
    local stop = AT.GetStop(stopId)
    if not stop then return end
    if AT.RideActive() then AT.CancelRide(true) end
    local test = AzerothTaxiDB.testMode
    local here = AT.ZoneMap and AT.ZoneMap()
    if stop.kind == "custom" then
        -- a custom stop: ask its warlock straight away, no search needed
        local r = { id = newId(), stop = stop, state = "search", at = GetTime(), users = 0, offers = {}, tried = {}, outdated = 0,
                    from = str(GetRealZoneText and GetRealZoneText()) or "?", fromMap = here, how = "warlock" }
        r.burst = newBurst({ "Q", r.id, stop.id, UnitLevel("player") or 0, here or 0, paxFields() })
        burstAdd(r.burst, stop.host)
        r.fromBook = 1
        r.flight = AT.FlightEstimate(stop)
        AT.ride = r
        stat("searches")
        pump(r.burst)
        C_Timer.After(C.SEARCH_TIMEOUT, function() if AT.ride == r and r.state == "search" then AT.NoTaxi(r) end end)
        AT.Refresh()
        return
    end
    local r = { id = newId(), stop = stop, state = "search", at = GetTime(), users = 0, offers = {}, tried = {}, outdated = 0,
                from = str(GetRealZoneText and GetRealZoneText()) or "?", fromMap = here }
    r.burst = newBurst({ "Q", r.id, stop.id, UnitLevel("player") or 0, here or 0, paxFields() })
    if join then
        -- my group stays together: two of us stand at the stop and click; a warlock joins us (0.6.5+)
        local own, leader = AT.OwnHelpers(stop)
        r.join, r.leader = own, leader
        table.insert(r.burst.fields, "J" .. own)
        AT.Say(AT.LF("Your group can help: %s of you are in %s. A warlock joins your group for the summon - nobody has to leave it.", own, (AT.ZoneName(stop) or stop.name)))
    end
    r.flight = AT.FlightEstimate(stop)   -- what the trip would take by flight path, to show what the taxi saves
    AT.ride = r
    if not how then
        local inCity = false
        for _, c in ipairs(AT.MyStops("city")) do if c.map == here then inCity = true end end
        how = (stop.kind == "city" and inCity and stop.map ~= here) and "mage" or "warlock"
    end
    r.how = how
    if stop.kind == "city" then r.other = how == "mage" and "warlock" or "mage" end
    -- first those we know: warlocks at the stop, mages
    for _, h in pairs(AT.hosts) do
        if hostFresh(h) and ((h.role == "W" and (test or h.stop == stop.id))
            or (stop.kind == "city" and h.role == "M" and h.state ~= "X")) then burstAdd(r.burst, h.name) end
    end
    if stop.kind == "city" and AT.OnCallVias then
        for _, via in ipairs(AT.OnCallVias(here)) do burstAdd(r.burst, via) end
    end
    r.fromBook = #r.burst.queue
    AT.SearchMore(how, true)
    stat("searches")
    AT.Log("ride", "start", stop.id, how .. ", " .. r.fromBook .. " known")
    pump(r.burst)
    C_Timer.After(C.SEARCH_TIMEOUT, function()
        if AT.ride == r and r.state == "search" and r.at + C.SEARCH_TIMEOUT - 1 <= GetTime() then AT.NoTaxi(r) end
    end)
    AT.Refresh()
end

-- One /who for the ride: warlocks at the stop, or mages where the player stands. From a click.
function AT.SearchMore(how, first)
    local r = AT.ride
    if not r or (r.state ~= "search" and r.state ~= "offers") then return end
    local test = AzerothTaxiDB.testMode
    if how == "mage" then
        local zone = str(GetRealZoneText and GetRealZoneText())
        whoAsk((not test and zone) and { zone = zone } or nil, 8, r.burst, "MAGE")
    else
        whoAsk((not test) and r.stop or nil, WARLOCK_CLASS_ID, r.burst, "WARLOCK")
    end
    if not first then
        r.other = nil
        r.at = GetTime()   -- a fresh wait for the new search
        r.burst.stopped = false
        C_Timer.After(C.SEARCH_TIMEOUT, function()
            if AT.ride == r and r.state == "search" then AT.NoTaxi(r) end
        end)
    end
    AT.Refresh()
end

-- Nobody offered: say so, and let known warlocks elsewhere know passengers wait at this stop
function AT.NoTaxi(r)
    r.burst.stopped = true
    local told = 0
    for _, e in pairs(AzerothTaxiDB.book) do
        if told >= 8 or r.how == "mage" then break end
        if (e.class == "WARLOCK" or e.role == "W") and e.stop ~= r.stop.id then
            if send(e.name, "W", r.stop.id) then told = told + 1 end
        end
    end
    if r.how ~= "mage" then AT.DemandNote(r.stop.id, AT.FullName("player")) end
    local d = AT.demand[r.stop.id] or { count = 0 }
    d.count, d.seen = d.count + 1, GetTime()
    AT.demand[r.stop.id] = d
    -- and the whole network: every warlock sees "a passenger waits here" on his map
    if r.how ~= "mage" and sendNet("W", r.stop.id) then told = math.max(told, 1); r.toldNet = true end
    local msg = told > 0 and (AT.LF("No taxi at %s now.", r.stop.name) .. " " .. (r.toldNet and L["Warlocks were told you wait."] or AT.LF("%s warlocks were told you wait.", told)))
        or AT.LF("No taxi at %s right now. Try again in a moment.", r.stop.name)
    if r.outdated > 0 then msg = msg .. " " .. AT.LF("%s taxi(s) run another version.", r.outdated) end
    -- taxis that answered "no": say why, so the player knows whom to wait for
    local WHY = { elsewhere = "is in another zone", busy = "has a full queue", off = "has the taxi off",
                  noportal = "has no portal there", already = "is already in that city", combat = "is in combat",
                  norunes = "has no Runes of Portals", noshards = "has no Soul Shards", notleader = "is in another group",
                  instance = "is in a dungeon", afk = "is away (AFK)", flying = "is on a flight" }
    local seen, parts = {}, {}
    for _, n in ipairs(r.noWhy or {}) do
        local k = norm(n.name) or n.name
        if WHY[n.why] and not seen[k] and #parts < 3 then
            seen[k] = true
            local where = n.at and AT.StopById[n.at] and AT.StopById[n.at].name
            parts[#parts + 1] = AT.Short(n.name) .. " " .. ((n.why == "elsewhere" and where) and AT.LF("is in %s - go there, or ask him to come", where) or L[WHY[n.why]])
        end
    end
    if #parts > 0 then msg = msg .. " (" .. table.concat(parts, ", ") .. ".)" end
    if r.join then msg = msg .. " " .. L["No lone warlock could join your group now - or leave the group, then a warlock with his own helpers can take you."] end
    -- a partner taxi (TaxiLink) serves this stop: offer it, one click away (/taxi link ride)
    local partner = AT.PartnerOffer and AT.PartnerOffer(r.stop)
    if partner then
        AT.lastPartnerOffer = partner
        msg = msg .. " " .. AT.LF("|cffc9a3ff%s|r has a warlock there: %s. Type /taxi link ride to ask them.", partner.addon, AT.Money(partner.price))
    end
    rideEnd("failed", msg)
    AT.Log("ride", "no taxi", r.stop.id, r.burst.sent .. " asked, " .. r.users .. " users")
end

function AT.CancelRide(quiet)
    local r = AT.ride
    if not r then return end
    AT.Log("ride", "cancel", r.state, quiet and "quiet" or "")
    if r.req and r.state == "request" and AT.ReqClosed then AT.ReqClosed(r, "cancel") end
    if not r.journaled and not r.sim then
        r.journaled = true
        AT.Journal({ role = "passenger", how = r.chosen and r.chosen.kind or (r.how == "mage" and "portal" or (r.how == "queue" and "queue" or "summon")), stop = r.stop and r.stop.id,
            other = r.chosen and r.chosen.name, price = r.chosen and r.chosen.price, result = "cancelled",
            wait = math.floor(GetTime() - (r.at or GetTime())), step = r.state })
    end
    if r.burst then r.burst.stopped = true end
    if r.chosen and (r.state == "accepted" or r.state == "group") then
        send(r.chosen.name, "X", r.id)
        if r.chosen.via then send(r.chosen.via, "X", r.id) end   -- a mage on call: tell the one who took it
    end
    if r.state == "group" and AT.UnitOf(r.chosen and r.chosen.name) and not quiet and not r.join then
        local leave = (C_PartyInfo and C_PartyInfo.LeaveParty) or LeaveParty
        if leave then pcall(leave) end
    end
    AT.ride = nil
    AT.Refresh()
end

-- The best offer: helpers ready, then the shortest queue, then the lowest price
local function disliked(name)
    local m = AzerothTaxiDB.myRatings[norm(name) or ""]
    return m ~= nil and m.stars <= 2
end

local function pickOffer(r)
    local best
    for _, o in ipairs(r.offers) do
        if not r.tried[norm(o.name)] and not (disliked(o.name) and #r.offers > 1) and not (r.join and not o.join) then
            if not best then best = o
            elseif best.onCall and not o.onCall then best = o   -- a taxi that is there beats one on call
            elseif o.onCall and not best.onCall then -- keep the one that is there
            else
                local h1, h2 = math.min(o.helpers, C.HELPERS), math.min(best.helpers, C.HELPERS)
                local sameQP = o.queue == best.queue and o.price == best.price
                if h1 > h2 or (h1 == h2 and (o.queue < best.queue or (o.queue == best.queue and o.price < best.price)
                    or (sameQP and (o.rides or 0) > (best.rides or 0)))) then
                    best = o
                end
            end
        end
    end
    return best
end

function AT.TakeBest()
    local r = AT.ride
    if not r or (r.state ~= "offers" and r.state ~= "accepted") then return end
    if r.askingLeave then return end
    local o = pickOffer(r)
    if not o then
        if r.state == "accepted" then rideEnd("failed", L["The taxi did not invite you. Try again."]) end
        return
    end
    -- in a group: the taxi has to invite me, so now that one is found, ask to leave the group
    if r.mustLeave and IsInGroup() and not o.join and StaticPopup_Show then
        r.askingLeave = true
        local what = AT.Short(o.name) .. " (" .. (o.kind == "portal" and L["portal"] or (o.kind == "queue" and L["battleground queue"] or L["summon"])) .. ", "
            .. ((o.price or 0) > 0 and AT.Money(o.price) or L["free"]) .. ")"
        StaticPopup_Show("AZEROTHTAXI_LEAVE", string.format(L["Taxi found: %s. Leave your group to join it?"], what), nil, { id = r.id })
        play(SND_SOFT)
        return
    end
    r.burst.stopped = true
    r.tried[norm(o.name)] = true
    r.chosen, r.state, r.acceptedAt = o, "accepted", GetTime()
    send(o.via or o.name, "A", r.id, r.stop.id, o.price, (string.gsub(r.from or "?", ";", ",")), o.join and r.leader or nil)
    AT.Log("ride", "accept", o.name, o.price)
    play(SND_SOFT)
    AT.Refresh()
    C_Timer.After(o.onCall and C.ONCALL_WAIT or (o.reqDeal and C.REQ_INVITE_WAIT) or (o.join and C.INVITE_WAIT + 40) or (o.kind == "queue" and (C.QUEUE_INVITE_WAIT or 90)) or C.INVITE_WAIT, function()
        if AT.ride == r and r.state == "accepted" and r.chosen == o then
            send(o.via or o.name, "X", r.id)
            AT.TakeBest()   -- the next best offer, if any
        end
    end)
end

-- Rate the driver of the ride just made (1 to 5 stars). From a click.
function AT.Rate(stars)
    if AT.SimRate and AT.SimRate(stars) then return end
    local r = AT.ride
    if not r or not r.chosen or r.rated then return end
    stars = math.max(1, math.min(5, math.floor(stars)))
    r.rated, r.ratedAt = stars, GetTime()
    AT.ToRateDone(r.id)
    AzerothTaxiDB.myRatings[norm(r.chosen.name)] = { stars = stars, t = time(), name = r.chosen.name }
    send(r.chosen.name, "RT", r.id, stars)
    stat("ratingsGiven")
    AT.Status(AT.LF("You rated |cffffffff%s|r %s/5. Ride finished - have a good trip!", AT.Short(r.chosen.name), stars))
    AT.Refresh()
end

-- Arrived: open the trade and show the fare to put in. From the Pay click.
function AT.Pay()
    if AT.SimPay and AT.SimPay() then return end
    local r = AT.ride
    if not r or not r.chosen then return end
    local unit = AT.UnitOf(r.chosen.name)
    if InCombatLockdown and InCombatLockdown() then AT.Say(AT.LF("Finish the fight first, then pay %s.", AT.Short(r.chosen.name))); return end
    if not unit or not near(unit) then AT.Say(AT.LF("Stand next to %s to pay.", r.chosen.name)); return end
    if AzerothTaxiDB.thank and not r.thanked and DoEmote then
        r.thanked = true
        pcall(DoEmote, "THANK", unit)
    end
    if r.chosen.price <= 0 then
        send(r.chosen.name, "P", r.id, 0)
        AT.TripDone(r, 0)
        return
    end
    AT.payTo = { name = r.chosen.name, amount = r.chosen.price, kind = "fare" }
    pcall(InitiateTrade, unit)
end

AT.myRides = {}   -- [ride id] = driver: rides whose driver may rate me

-- After the ride: keep the stars on the bar until the player rates, for up to 5 minutes, and never
-- take them away during a fight (a mob often waits at the landing spot).
local RATE_KEEP = 300
local function clearRideLater(r)
    local started = GetTime()
    local function check()
        if AT.ride ~= r then return end
        local fight = InCombatLockdown and InCombatLockdown()
        local done = r.rated and (GetTime() - (r.ratedAt or 0) > 15)
        if done or (not fight and GetTime() - started > RATE_KEEP) then
            if not r.rated and r.chosen then
                AT.Status(AT.LF("Ride with |cffffffff%s|r finished (not rated). You can still rate it in the Ratings tab for a week.", AT.Short(r.chosen.name)))
            end
            AT.ride = nil; AT.Refresh()
            return
        end
        C_Timer.After(5, check)
    end
    C_Timer.After(5, check)
end
AT.ClearRideLater = clearRideLater

function AT.TripDone(r, paid)
    local db = AzerothTaxiDB
    AT.myRides[r.id] = r.chosen.name
    AT.ToRateAdd(r.id, r.chosen.name, "driver")
    db.trips[#db.trips + 1] = { t = time(), stop = r.stop.id, fare = paid, driver = r.chosen.name, from = r.from,
                                wait = math.floor(GetTime() - r.at), kind = r.chosen.kind }
    trim(db.trips, 2000)
    stat("tripsDone")
    AT.Status((paid and paid > 0 and AT.LF("You paid %s to |cffffffff%s|r.", AT.Money(paid), AT.Short(r.chosen.name))
        or AT.LF("Free ride with |cffffffff%s|r.", AT.Short(r.chosen.name))) .. " " .. L["Rate the ride on the bar to finish."])
    if AT.NetRideDone then AT.NetRideDone(r.id, r.chosen.kind or "summon", r.stop.id, r.chosen.name) end
    if not r.journaled then
        r.journaled = true
        AT.Journal({ role = "passenger", how = r.chosen.kind, stop = r.stop.id, other = r.chosen.name, price = r.chosen.price,
            paid = paid, result = "paid", wait = math.floor(GetTime() - r.at) })
    end
    if r.flight and not r.savedSaid then
        r.savedSaid = true
        local saved = r.flight - math.floor(GetTime() - r.at)
        if saved > 60 then
            AT.Say(AT.LF("Nice ride! By flight path it would take about %s - you saved %s.", AT.MinutesText(r.flight), AT.MinutesText(saved)))
            AzerothTaxiDB.stats.savedSec = (AzerothTaxiDB.stats.savedSec or 0) + saved
        end
    end
    if r.chosen.kind == "portal" then
        -- paid before the portal: wait for it, then click it
        r.state, r.paidAt = "portal", GetTime()
        AT.Refresh()
        C_Timer.After(180, function()
            if AT.ride == r and r.state == "portal" then rideEnd("failed", AT.LF("No portal came. Ask %s or try again.", r.chosen.name)) end
        end)
        return
    end
    rideEnd("paid", paid > 0 and AT.LF("Paid %s. Have a good trip!", AT.Money(paid)) or L["Free ride - have a good trip!"])
    if db.autoLeave and not r.join then
        C_Timer.After(3, function()
            if AT.ride == r and IsInGroup() then
                local leave = (C_PartyInfo and C_PartyInfo.LeaveParty) or LeaveParty
                if leave then pcall(leave) end
            end
        end)
    end
    clearRideLater(r)
end

-- ---------------------------------------------------------------------------
-- warlock: the taxi stand

AT.host = { queue = {}, wanted = {}, helpers = {} }
AT.session = { rides = 0, gold = 0, shards = 0, lock = 0, helpers = 0, helpersPaid = 0, started = time() }

-- The stops of the zone the player stands in; the chosen one is the station
local function zoneMap()
    if not (C_Map and C_Map.GetBestMapForUnit) then return nil end
    local ok, map = pcall(C_Map.GetBestMapForUnit, "player")
    if not ok or isSecret(map) or type(map) ~= "number" then return nil end
    local zoneType = Enum and Enum.UIMapType and Enum.UIMapType.Zone or 3
    for _ = 1, 5 do
        local okI, info = pcall(C_Map.GetMapInfo, map)
        if not okI or type(info) ~= "table" then break end
        if (info.mapType or 0) <= zoneType or not info.parentMapID or info.parentMapID == 0 then return map end
        map = info.parentMapID
    end
    return map
end
AT.ZoneMap = zoneMap

-- The stop of this zone nearest to the player (helpers: where on the map they are shown)
function AT.NearestStopInZone()
    local map = zoneMap()
    local zoneText = str(GetRealZoneText and GetRealZoneText())
    local best, bestD
    for _, s in ipairs(AT.MyStops()) do
        if (s.map and s.map == map) or (zoneText and zoneText == AT.ZoneName(s)) then
            local d = (s.kind == "city") and 0 or (AT.DistanceTo(s) or 1e6)
            if not bestD or d < bestD then best, bestD = s, d end
        end
    end
    return best
end

-- How far (in yards) the player stands from a stop's spot on its map. nil when it cannot be told.
function AT.DistanceTo(stop)
    if not (stop.map and stop.x and C_Map and C_Map.GetPlayerMapPosition) then return nil end
    local okP, pos = pcall(C_Map.GetPlayerMapPosition, stop.map, "player")
    if not okP or not pos or not pos.GetXY then return nil end
    local okX, px, py = pcall(pos.GetXY, pos)
    if not okX or type(px) ~= "number" or (px == 0 and py == 0) then return nil end
    local w, h
    if C_Map.GetMapWorldSize then
        local okW, ww, hh = pcall(C_Map.GetMapWorldSize, stop.map)
        if okW and type(ww) == "number" and ww > 0 then w, h = ww, hh end
    end
    w, h = w or 3000, h or 2000   -- a typical zone, if the game cannot tell
    return math.sqrt(((px - stop.x) * w) ^ 2 + ((py - stop.y) * h) ^ 2)
end

-- How long the trip to a stop would take by flight path, roughly (seconds): the straight line on the
-- continent map, a bit longer for the route, plus getting to the flight master and from the landing.
-- Another continent: plus a boat or a zeppelin. nil when it is close or the game cannot tell.
local CONTINENT = 2   -- Enum.UIMapType.Continent
local function continentOf(map)
    local guard = 0
    while map and guard < 8 do
        local info = C_Map.GetMapInfo and C_Map.GetMapInfo(map)
        if not info then return nil end
        if info.mapType == CONTINENT then return map end
        map, guard = info.parentMapID, guard + 1
    end
end
local function onContinent(map, x, y, cont)
    if map == cont then return x, y end
    local ok, minX, maxX, minY, maxY = pcall(C_Map.GetMapRectOnMap, map, cont)
    if not ok or type(minX) ~= "number" then return nil end
    return minX + x * (maxX - minX), minY + y * (maxY - minY)
end
function AT.FlightEstimate(stop)
    if not (stop and stop.map and stop.x and C_Map and C_Map.GetMapRectOnMap and C_Map.GetBestMapForUnit) then return nil end
    local ok, est = pcall(function()
        local here = C_Map.GetBestMapForUnit("player")
        local myCont, stopCont = continentOf(here), continentOf(stop.map)
        if not (myCont and stopCont) then return nil end
        local pos = C_Map.GetPlayerMapPosition(myCont, "player")
        if not pos then return nil end
        local px, py = pos:GetXY()
        local w, h = C_Map.GetMapWorldSize(myCont)
        if myCont == stopCont then
            local sx, sy = onContinent(stop.map, stop.x, stop.y, stopCont)
            if not sx or not w or w == 0 then return nil end
            local yd = math.sqrt(((px - sx) * w) ^ 2 + ((py - sy) * h) ^ 2)
            if yd < 700 then return nil end
            return yd * 1.3 / 30 + 100
        end
        return 900   -- another continent: flights on both sides and a boat or a zeppelin in between
    end)
    if ok and type(est) == "number" then return math.floor(est) end
end
function AT.MinutesText(sec) return sec and AT.LF("~%s min", math.max(1, math.floor(sec / 60 + 0.5))) or "" end

-- Which stops the player stands at. A capital: anywhere inside it. A dungeon or a raid: only near its
-- entrance (C.STOP_RADIUS yards). Anywhere else a warlock hosts his own custom stop.
function AT.StationChoices()
    local map = zoneMap()
    local zoneText = str(GetRealZoneText and GetRealZoneText())
    local list = {}
    for _, s in ipairs(AT.MyStops()) do
        if (s.map and s.map == map) or (zoneText and zoneText == AT.ZoneName(s)) then
            if s.kind == "city" then
                list[#list + 1] = s
            else
                local d = AT.DistanceTo(s)
                if d == nil or d <= C.STOP_RADIUS then list[#list + 1] = s end
            end
        end
    end
    return list, map or zoneText or "?"
end

function AT.Station()
    local list, key = AT.StationChoices()
    if #list == 0 then
        local db = AzerothTaxiDB
        -- no city or dungeon here: a warlock or a mage hosts where he stands (a custom stop),
        -- so travellers see him on the map (a mage in a zone without a stop was "at unknown place")
        if db and (AT.HostKind() == "warlock" or AT.HostKind() == "mage") then return AT.MyCustomStop(), list end
        return nil, list
    end
    local i = AzerothTaxiDB.stationPick[key] or 1
    if i > #list then i = 1 end
    return list[i], list
end

function AT.NextStation()
    local list, key = AT.StationChoices()
    if #list < 2 then return end
    local i = (AzerothTaxiDB.stationPick[key] or 1) % #list + 1
    AzerothTaxiDB.stationPick[key] = i
    announce()
    AT.Refresh()
end

-- The checklist a host must meet before starting: ok = true (green), "wait" (yellow), false (red).
-- In test mode yellow is enough.
function AT.HostChecks()
    local db = AzerothTaxiDB
    local kind, test = AT.HostKind(), db.testMode
    local list = {}
    local function add(title, ok, detail) list[#list + 1] = { title = title, ok = ok, detail = detail } end
    local groupOk = not IsInGroup() or UnitIsGroupLeader("player")
    local groupLine = function()
        add(L["Group"], groupOk, groupOk and (IsInGroup() and L["You lead your group."] or L["Not in a group."])
            or L["Leave your group or become its leader."])
    end
    if kind == "mage" then
        local known = AT.KnownPortals()
        local names = {}
        for _, c in ipairs(known) do names[#names + 1] = c.name end
        local nr = AT.NoReagent()
        add(L["You are a mage"], AT.IsMage() or (test and "wait"), AT.IsMage() and L["Portals from level 40."] or L["Test mode."])
        add(L["Portals"], #known > 0 or (test and "wait"), #known > 0 and table.concat(names, ", ") or L["Learn them at the portal trainer."])
        add(L["Rune of Portals"], nr or AT.Runes() > 0 or (test and "wait"),
            nr and L["Reagent Economy: no runes needed."] or (AT.Runes() .. " " .. L["in your bags, one per portal."]))
        groupLine()
        add(L["Price"], true, AT.Money(AT.MyPortalPrice()))
    else
        local station = AT.Station()
        local free, helpers = AT.FreeShards(), AT.HelperCount()
        local near, far = AT.ReadyHelpers()
        -- a warlock can host only once he knows Ritual of Summoning (taught at level 20)
        local ritual = AT.IsWarlock() and spellKnown(RITUAL_ID)
        local lvl = UnitLevel("player") or 0
        add(L["You are a warlock"], ritual or (test and "wait"),
            ritual and L["Ritual of Summoning, level 20."]
            or (AT.IsWarlock() and (lvl < 20 and AT.LF("Ritual of Summoning comes at level 20 - you are %s.", lvl)
                or L["Learn Ritual of Summoning at your warlock trainer."]))
            or L["Test mode."])
        local custom = station and station.kind == "custom"
        add(L["Your stop"], true, station and (custom and (L["Custom stop"] .. ": " .. station.name) or station.name)
            or L["Anywhere: away from a dungeon or city it becomes a custom stop."])
        add(L["Soul Shards"], free >= 1 or (test and "wait"), AT.Shards() .. " " .. L["in your bags, one per passenger."])
        local hDetail
        if AT.FakeHelpers() then
            hDetail = "2/2 " .. L["simulated helpers (live test)"]
        elseif #far > 0 then
            hDetail = near .. "/" .. C.HELPERS .. " " .. L["near you"] .. ". " .. L["Too far"] .. ": " .. table.concat(far, ", ")
        elseif helpers >= C.HELPERS then
            hDetail = near .. "/" .. C.HELPERS .. " " .. L["near you"] .. "."
        else
            hDetail = helpers .. "/" .. C.HELPERS .. "  " .. L["Click Find helpers."]
        end
        add(L["Two helpers near you"], near >= C.HELPERS or ((test or helpers > 0) and "wait"), hDetail)
        groupLine()
        add(L["Price"], true, AT.Money(AT.MyPrice()))
    end
    return list
end

function AT.HostReady()
    local test = AzerothTaxiDB.testMode
    for _, c in ipairs(AT.HostChecks()) do
        if c.ok ~= true and not (test and c.ok == "wait") then return false end
    end
    return AT.HostKind() ~= nil
end

function AT.SetTaxi(on)
    local db = AzerothTaxiDB
    if AT.EndSimForReal then AT.EndSimForReal() end
    if on and not AT.HostKind() then
        AT.Say(L["Only warlocks and mages can host. You can help instead."])
        return
    end
    if on and inInstance() then
        AT.Say(L["You are in a dungeon or raid: taxis run outside only."])
        return
    end
    if on and not AT.HostReady() then
        AT.Say(L["Finish the checklist first: every line green."])
        AT.Refresh()
        return
    end
    db.taxiOn = on and true or false
    if on then
        db.helperOn = false
        local s = AT.Station()
        if AT.HostKind() == "mage" then
            local list = {}
            for _, c in ipairs(AT.KnownPortals()) do list[#list + 1] = c.name end
            AT.Say(AT.LF("Portals |cff66ff44on|r: %s. Travellers in your zone are sent to you.", (#list > 0 and table.concat(list, ", ") or L["no portals learnt yet"])))
        else
            AT.Say(s and AT.LF("Taxi |cff66ff44on|r at %s.", s.name) or L["Taxi |cff66ff44on|r - go to a city or a dungeon entrance to take passengers."])
            if s then AT.CallHelpers() end
        end
    else
        AT.Say(L["Taxi |cffff6666off|r."])
        if not db.helperOptOut then db.helperOn = true end   -- back to helping, as everyone
    end
    announce()
    AT.Refresh()
end

function AT.SetHelper(on)
    if AT.EndSimForReal then AT.EndSimForReal() end
    local db = AzerothTaxiDB
    db.helperOn = on and true or false
    db.helperChosen = on and true or false   -- his own click: he answers calls himself (yes)
    db.helperOptOut = not on
    if on then
        db.taxiOn = false
        local s = AT.Station()
        AT.Say(L["You are a helper now"] .. " (|cff66ff44ON|r). " .. L["Warlocks near you see you and can call you; you join their group by yourself."])
    else
        AT.Say(L["You are not a helper any more"] .. " (|cffff6666OFF|r). " .. L["Warlocks no longer see you."])
    end
    announce()
    AT.Refresh()
end

-- Stop helping: Helper off and no longer with a warlock. The group stays as it is (leaving it is the player's choice).
function AT.StopHelping(why)
    local db = AzerothTaxiDB
    local was = db.helperOn or AT.help.warlock
    db.helperOn = false
    db.helperChosen, db.helperOptOut = false, true
    AT.help.warlock, AT.help.invitedBy, AT.help.consent, AT.help.clickAt, AT.help.called = nil, nil, nil, nil, nil
    AT.help.request = nil
    if was then
        AT.Say((why or L["You are not a helper any more"]) .. " (|cffff6666OFF|r). "
            .. (IsInGroup() and L["You stay in the group."] or ""))
    end
    announce()
    AT.Refresh()
end

local function queueFind(name, id)
    for i, e in ipairs(AT.host.queue) do
        if AT.Same(e.name, name) and (not id or e.id == id) then return e, i end
    end
end

local function queueRemove(e, why)
    if e and not e.paid and not e.sim and not e.journaled then
        e.journaled = true
        AT.Journal({ role = "host", how = e.kind, stop = e.stop, other = e.name, price = e.price, result = "removed", why = why,
            wait = math.floor(GetTime() - (e.at or GetTime())) })
    end
    for i, x in ipairs(AT.host.queue) do
        if x == e then table.remove(AT.host.queue, i) break end
    end
    if e and e.join and not e.paid then   -- I joined his group for this summon and it did not happen: out again
        C_Timer.After(2, function()
            if IsInGroup() and not UnitIsGroupLeader("player") then
                local leave = (C_PartyInfo and C_PartyInfo.LeaveParty) or LeaveParty
                if leave then pcall(leave) end
            end
        end)
    end
    AT.Refresh()
end
AT.QueueRemove = queueRemove
AT.QueueFind = queueFind

-- Shards not yet promised to someone in the queue
function AT.FreeShards()
    local promised = 0
    for _, e in ipairs(AT.host.queue) do if not e.arrived then promised = promised + 1 end end
    return AT.Shards() - promised
end

-- The group members who are neither the warlock nor a passenger: the helpers (the first HELPERS of them)
function AT.HelperNames()
    local names = {}
    -- the one the warlock targets is the one he summons, never a helper (also when he came without the addon's queue)
    local target = UnitExists("target") and UnitIsPlayer("target") and AT.FullName("target") or nil
    for _, unit in ipairs(groupUnits()) do
        local name = AT.FullName(unit)
        if name and not queueFind(name) and not (target and AT.Same(name, target))
            and not (AT.QueueRider and AT.Same(name, AT.QueueRider())) then names[#names + 1] = name end
    end
    -- recruited helpers first
    table.sort(names, function(a, b)
        local x, y = AT.host.helpers[norm(a)] and 1 or 0, AT.host.helpers[norm(b)] and 1 or 0
        return x > y
    end)
    while #names > C.HELPERS do table.remove(names) end
    return names
end

-- Live test: two pretend helpers stand next to the warlock (test mode only, this session only)
function AT.FakeHelpers() return AT.fakeHelpers and AzerothTaxiDB.testMode and true or false end
function AT.SetFakeHelpers(on)
    if on and not C.DEV_BUILD then AT.Say(L["Test mode is only in development builds."]); return end
    AT.fakeHelpers = on and true or nil
    if on and not AzerothTaxiDB.testMode then AzerothTaxiDB.testMode, AzerothTaxiDB.testHost = true, AzerothTaxiDB.testHost or "warlock" end
    AT.Say(on and (L["Simulated helpers ON: two pretend helpers count as standing next to you."] .. " "
        .. L["Offers, invites, the queue and paying work for real; the ritual itself still needs two real players to click."])
        or L["Simulated helpers OFF."])
    announce()
    AT.Refresh()
end

function AT.HelperCount() if AT.demo or AT.FakeHelpers() then return C.HELPERS end return #AT.HelperNames() end

-- Is this group member close enough to click the summoning portal? Same zone, and near the warlock.
-- Returns true/false and, when far, a short reason ("in The Barrens" / "120 yd away").
function AT.HelperNear(unit)
    if not UnitIsConnected(unit) then return false, L["offline"] end
    if UnitIsDeadOrGhost(unit) then return false, L["dead"] end
    local myMap = C_Map and C_Map.GetBestMapForUnit and C_Map.GetBestMapForUnit("player")
    local hisMap = C_Map and C_Map.GetBestMapForUnit and C_Map.GetBestMapForUnit(unit)
    if myMap and hisMap and myMap ~= hisMap then
        local info = C_Map.GetMapInfo and C_Map.GetMapInfo(hisMap)
        return false, L["in"] .. " " .. (info and info.name or "?")
    end
    -- the same map: how far (map positions work in the open world)
    if myMap and C_Map.GetPlayerMapPosition then
        local a, b = C_Map.GetPlayerMapPosition(myMap, "player"), C_Map.GetPlayerMapPosition(myMap, unit)
        if a and b and a.GetXY and b.GetXY then
            local ax, ay = a:GetXY()
            local bx, by = b:GetXY()
            if ax and bx and not (ax == 0 and ay == 0) and not (bx == 0 and by == 0) then
                local w, h = 3000, 2000
                if C_Map.GetMapWorldSize then
                    local ok, ww, hh = pcall(C_Map.GetMapWorldSize, myMap)
                    if ok and type(ww) == "number" and ww > 0 then w, h = ww, hh end
                end
                local yd = math.sqrt(((ax - bx) * w) ^ 2 + ((ay - by) * h) ^ 2)
                if yd <= C.HELPER_RANGE then return true end
                return false, AT.LF("%s yd away", math.floor(yd))
            end
        end
    end
    -- no positions (inside an instance): the party range check, about 40 yards
    if UnitInRange then
        local ok, inRange, checked = pcall(UnitInRange, unit)
        if ok and not isSecret(checked) and not isSecret(inRange) and checked then return inRange and true or false, not inRange and L["too far"] or nil end
    end
    return myMap ~= nil and myMap == hisMap
end

-- Helpers who can click now: in the group AND near. Second value: the far ones, "Name (reason)".
function AT.ReadyHelpers()
    if AT.demo or AT.FakeHelpers() then return C.HELPERS, {} end
    local near, far = 0, {}
    for _, name in ipairs(AT.HelperNames()) do
        local unit = AT.UnitOf(name)
        local ok, why = true, nil
        if unit then ok, why = AT.HelperNear(unit) end
        if ok then near = near + 1 else far[#far + 1] = AT.Short(name) .. (why and (" (" .. why .. ")") or "") end
    end
    return near, far
end

local function pendingHelpers()
    local n = 0
    for _, h in pairs(AT.host.helpers) do
        if h.invitedAt and not h.inGroup and GetTime() - h.invitedAt < 30 then n = n + 1 end
    end
    return n
end

-- Ask helpers to come: the known ones at this stop (any time), and with a click everyone in the zone
-- Ask helpers to come: helpers known to be online here now, and with a click everyone in the zone.
-- (Never the address book: people in it may be offline, and every whisper to them costs a line in chat.)
function AT.CallHelpers(withSearch)
    if not AT.IsWarlock() and not (AzerothTaxiDB.testMode and AT.HostKind() == "warlock") then
        if withSearch then AT.Say(L["Only warlocks call helpers."]) end
        return 0
    end
    if withSearch and AT.host.lastCall and GetTime() - AT.host.lastCall < 30 then
        AT.Say(L["Helpers were asked a moment ago. Wait a little."])
        return 0
    end
    if withSearch then AT.host.lastCall = GetTime() end
    local station = AT.Station()
    if not station and not AzerothTaxiDB.testMode then return 0 end
    -- "a warlock looks for helpers here": a ring on everyone's map at this stop (5 minutes)
    if withSearch and station and AT.HelpWanted then
        AT.HelpWanted(station.id, AT.FullName("player"))
        sendNet("HW", station.id)
    end
    if AT.HelperCount() + pendingHelpers() >= C.HELPERS then
        if withSearch then AT.Say(L["You have your helpers."]) end
        return 0
    end
    local stopId = station and station.id or "-"
    local b = newBurst({ "HQ", newId(), stopId, station and station.map or 0, AT.MyPrice() })   -- price: helpers see their real share
    for _, h in pairs(AT.hosts) do
        if h.role == "H" and (h.stop == stopId or AzerothTaxiDB.testMode) and hostFresh(h) then burstAdd(b, h.name) end
    end
    local known = #b.queue
    if withSearch and station then
        whoAsk(station, nil, b, nil)
        AT.host.gatherUntil = GetTime() + 600
        announce()
        AT.Say(L["Asking for helpers in"] .. " " .. (station.zone or "") .. ". "
            .. L["Everyone here with Azeroth Taxi gets your request."])
    end
    AT.helperBurst = b
    stat("helperCalls")
    pump(b)
    return known
end

local function canServe(stopId, passenger)
    local db = AzerothTaxiDB
    if not db.taxiOn then return false, "off" end
    local paused = AT.PausedWhy and AT.PausedWhy()
    if paused then return false, paused end
    if AT.HostKind() ~= "warlock" then return false, "class" end
    local station = AT.Station()
    if not db.testMode and (not station or station.id ~= stopId) then return false, "elsewhere" end
    if #AT.host.queue >= C.QUEUE_MAX then return false, "busy" end
    if IsInGroup() and not UnitIsGroupLeader("player") then return false, "notleader" end
    if not db.testMode and AT.FreeShards() < 1 then return false, "noshards" end
    if UnitAffectingCombat("player") then return false, "combat" end
    if passenger and AT.Reports(passenger) >= C.UNPAID_LIMIT then return false, "blocked" end
    local mine = passenger and AzerothTaxiDB.myPaxRatings[norm(passenger) or ""]
    if mine and mine.stars <= 1 then return false, "blocked" end
    return true
end

local function canServePortal(stopId, fromMap, passenger)
    local db = AzerothTaxiDB
    if not db.taxiOn then return false, "off" end
    local paused = AT.PausedWhy and AT.PausedWhy()
    if paused then return false, paused end
    if AT.HostKind() ~= "mage" then return false, "class" end
    if not AT.PortalSpell(stopId) then return false, "noportal" end
    local here = zoneMap()
    if not db.testMode and (tonumber(fromMap) or 0) ~= (here or -1) then return false, "elsewhere" end
    if not db.testMode and here and AT.StopById[stopId] and AT.StopById[stopId].map == here then return false, "already" end
    if #AT.host.queue >= C.QUEUE_MAX then return false, "busy" end
    if IsInGroup() and not UnitIsGroupLeader("player") then return false, "notleader" end
    if not db.testMode and not AT.NoReagent() and AT.Runes() < 1 then return false, "norunes" end
    if UnitAffectingCombat("player") then return false, "combat" end
    if passenger and AT.Reports(passenger) >= C.UNPAID_LIMIT then return false, "blocked" end
    local mine = passenger and AzerothTaxiDB.myPaxRatings[norm(passenger) or ""]
    if mine and mine.stars <= 1 then return false, "blocked" end
    return true
end

AT.paxSeen = {}   -- [norm passenger] = { rating, ratings } from their last query

local function onQuery(sender, id, stopId, fromMap, prx, prn, joinField)
    if AT.OnCallQuery and AT.OnCallQuery(sender, id, stopId, fromMap) then return end   -- for my mage on call
    local pr = tonumber(prx)
    AT.paxSeen[norm(sender) or ""] = { rating = pr and pr > 0 and pr / 10 or nil, ratings = tonumber(prn) or 0 }
    if AT.HostKind() == "mage" then
        local ok, why = canServePortal(stopId, fromMap, sender)
        if ok then
            local ra, rc, rn = ratingFields()
            send(sender, "O", id, AT.MyPortalPrice(), C.HELPERS, #AT.host.queue, AT.NoReagent() and 99 or AT.Runes(),
                myClass(), AT.RulesCode(), AT.VERSION, "portal", ra, rc, rn, AT.UsualWait())
            AT.Log("host", "portal offer", sender, stopId)
            stat("offersMade")
        else
            local role, st, state = AT.MyStatus()
            send(sender, "N", id, why, myClass(), st and st.id or "-", role, state)
        end
        return
    end
    -- 0.6.5: "J2" = the passenger stays in his group, and 2 of it stand here and click for me
    local own = joinField and tonumber(string.match(joinField, "^J(%d+)$"))
    local join = own and own >= C.HELPERS and not IsInGroup() and #AT.host.queue == 0
    local ok, why = canServe(stopId, sender)
    local station = AT.Station()
    if ok then
        local ra, rc, rn = ratingFields()
        send(sender, "O", id, AT.MyPrice(), join and own or (AT.ReadyHelpers()), #AT.host.queue, AT.FreeShards(), myClass(), AT.RulesCode(), AT.VERSION,
            "summon", ra, rc, rn, AT.UsualWait(), "-", join and "J" or nil)
        AT.Log("host", "offer", sender, stopId)
        stat("offersMade")
    else
        -- a warlock with the taxi off, standing right where the traveller wants to go (often with his own
        -- group at the dungeon): ask him once - his group can click the portal
        if why == "off" and AT.AskOffWarlock and AT.AskOffWarlock(sender, id, stopId, fromMap, prx, prn, joinField) then return end
        local role, _, state = AT.MyStatus()
        send(sender, "N", id, why, myClass(), station and station.id or "-", role, state)
        AT.Log("host", "no", sender, why)
    end
end

-- "Take him?" for a warlock with the taxi off. The traveller's search waits ~25 s, so the answer has 18 s;
-- no answer = the usual "no". At most one such question a minute, never in combat or a dungeon.
local takeAskAt = -999
function AT.AskOffWarlock(sender, id, stopId, fromMap, prx, prn, joinField)
    local db = AzerothTaxiDB
    if db.nudgeOff or not AT.IsWarlock() or not spellKnown(RITUAL_ID) then return false end
    local station = AT.Station()
    if not station or station.id ~= stopId then return false end
    if InCombatLockdown() or inInstance() or AT.RideActive() or AT.FreeShards() < 1 then return false end
    if IsInGroup() and not UnitIsGroupLeader("player") then return false end
    if (AT.ReadyHelpers()) < C.HELPERS then return false end   -- only when two players stand by him (his group): ready to summon now
    if GetTime() - takeAskAt < 60 or not (StaticPopupDialogs and StaticPopup_Show) then return false end
    takeAskAt = GetTime()
    local decided = false
    local function no()
        if decided then return end
        decided = true
        local role, _, state = AT.MyStatus()
        send(sender, "N", id, "off", myClass(), station.id, role, state)
    end
    StaticPopupDialogs["AZEROTHTAXI_TAKE"] = {
        text = "%s",
        button1 = L["Take him"], button2 = L["Not now"],
        OnAccept = function()
            if decided then return end
            decided = true
            AT.SetTaxi(true)
            C_Timer.After(0.3, function() AT.Safe("take", function() onQuery(sender, id, stopId, fromMap, prx, prn, joinField) end) end)
        end,
        OnCancel = function() no() end,
        timeout = 18, whileDead = false, hideOnEscape = true, preferredIndex = 3,
    }
    StaticPopup_Show("AZEROTHTAXI_TAKE", AT.LF("%s wants a summon to %s, where you stand, for %s.\nThe players next to you can click the portal.\n\nTake him? (Your taxi turns on.)",
        AT.Short(sender), station.name, AT.Money(AT.MyPrice())))
    play(SND_HELP)
    C_Timer.After(18, no)
    AT.Log("host", "asked to take", sender, stopId)
    return true
end

local function invite(name)
    if string.find(name, "%-Sim$") then
        if AT.sim then AT.Say("|cffff80ff(sim)|r " .. AT.Short(name) .. " joins your group.") end
        return
    end
    local members = GetNumGroupMembers() or 0
    local pending = pendingHelpers()
    for _, x in ipairs(AT.host.queue) do if x.invitedAt and not x.inGroup and not AT.Same(x.name, name) then pending = pending + 1 end end
    if IsInGroup() and not IsInRaid() and members + pending + 1 > 5 then
        local convert = (C_PartyInfo and C_PartyInfo.ConvertToRaid) or ConvertToRaid
        if convert then pcall(convert) end
        AT.Log("host", "raid", members, pending)
    end
    local inv = (C_PartyInfo and C_PartyInfo.InviteUnit) or InviteUnit
    local ok, err = pcall(inv, name)
    AT.Log("host", "invite", name, ok and "ok" or tostring(err))
end
AT.InviteToTaxi = invite
function AT.KnowsRitual() return spellKnown(RITUAL_ID) and true or false end

local function onAccept(sender, id, stopId, from, leader)
    if AT.OnCallAccept and AT.OnCallAccept(sender, id, stopId, from) then return end   -- for my mage on call
    if AT.OnQueueAccept and AT.OnQueueAccept(sender, id, stopId, from) then return end   -- a battleground queue ride
    if queueFind(sender, id) then return end
    local mage = AT.HostKind() == "mage"
    local ok, why
    if mage then ok, why = canServePortal(stopId, AzerothTaxiDB.testMode and 0 or zoneMap(), sender) else ok, why = canServe(stopId, sender) end
    if not ok then send(sender, "N", id, why, myClass(), "-"); return end
    local e = { name = sender, id = id, stop = stopId, price = mage and AT.MyPortalPrice() or AT.MyPrice(), at = GetTime(),
                from = from ~= "" and from or nil, kind = mage and "portal" or "summon" }
    local seen = AT.paxSeen[norm(sender) or ""]
    if seen then e.rating, e.ratings = seen.rating, seen.ratings end
    if not mage and leader and leader ~= "" and leader ~= "-" and not IsInGroup() then
        -- he stays in his group: I join it (his leader invites me) and two of them click my portal
        e.join, e.leader = true, leader
        AT.host.joinFrom = { at = GetTime(), names = { sender, leader } }
        AT.host.queue[#AT.host.queue + 1] = e
        play(SND_FOUND)
        AT.Say(AT.LF("Passenger: |cffffffff%s|r (%s) - his group helps: %s invites you, accept it.", sender, AT.Money(e.price),
            (AT.Same(leader, sender) and AT.Short(sender) or AT.Short(leader))))
        e.invitedAt = GetTime()
        send(sender, "I", id)
        stat("passengers")
        AT.Refresh()
        C_Timer.After(C.INVITE_WAIT + 45, function()
            if not e.inGroup and queueFind(e.name, e.id) then queueRemove(e, "his group never invited me") end
        end)
        return
    end
    AT.host.queue[#AT.host.queue + 1] = e
    play(SND_FOUND)
    AT.Say(AT.LF("Passenger: |cffffffff%s|r (%s).", sender, AT.Money(e.price)))
    if AT.UnitOf(sender) then
        e.inGroup = true          -- already in my group: nothing to invite
        if not mage then for _, name in ipairs(AT.HelperNames()) do send(name, "HR", e.id) end end
    else
        invite(sender)
    end
    e.invitedAt = GetTime()
    send(sender, "I", id)
    stat("passengers")
    if not mage then AT.CallHelpers() end
    AT.Refresh()
    C_Timer.After(C.INVITE_WAIT + 15, function()
        if not e.inGroup and queueFind(e.name, e.id) then queueRemove(e, "never joined the group") end
    end)
end

-- The next passenger in the group still to be summoned (for the Summon button)
function AT.NextPassenger()
    for _, e in ipairs(AT.host.queue) do
        if e.kind ~= "portal" and e.inGroup and not e.arrived then return e, AT.UnitOf(e.name) end
    end
end

-- Mage: the next portal to open (paid passengers waiting), how many go through it, how many have not paid yet
function AT.NextPortal()
    local stopId, n, waiting = nil, 0, 0
    for _, e in ipairs(AT.host.queue) do
        if e.kind == "portal" then
            if e.paid and not e.ported then
                stopId = stopId or e.stop
                if e.stop == stopId then n = n + 1 end
            elseif not e.paid then waiting = waiting + 1 end
        end
    end
    return stopId, n, waiting
end

-- rides a passenger may still rate: [ride id] = passenger name (kept in the saved data, for a week)
AT.rateable = {}

-- ---------------------------------------------------------------------------
-- Rating later: a ride not rated on the bar (a fight at the landing, no time) stays in the Ratings tab
-- for a week; both sides keep the ride id, so the other player still accepts the stars.

local RATE_DAYS = 7
function AT.RatePrune()
    local db = AzerothTaxiDB
    AT.rateable, AT.myRides = db.rateable, db.myRides
    local old = time() - RATE_DAYS * 86400
    for id, t in pairs(db.rateAt) do
        if t < old then db.rateAt[id], db.rateable[id], db.myRides[id] = nil, nil, nil end
    end
    for id in pairs(db.rateable) do if not db.rateAt[id] then db.rateAt[id] = time() end end
    for id in pairs(db.myRides) do if not db.rateAt[id] then db.rateAt[id] = time() end end
    for i = #db.toRate, 1, -1 do
        local x = db.toRate[i]
        if (x.t or 0) < old or AT.FakeName(x.name or "") then table.remove(db.toRate, i) end
    end
    for i = #db.rateOut, 1, -1 do if (db.rateOut[i].t or 0) < old then table.remove(db.rateOut, i) end end
end

-- a late rating may go to a player who is offline (the whisper is lost): send it again the first
-- time he shows up on the network. The other side takes the stars of one ride only once.
function AT.RateFlush(sender)
    local out = AzerothTaxiDB and AzerothTaxiDB.rateOut
    if not out or #out == 0 then return end
    for i = #out, 1, -1 do
        local o = out[i]
        if AT.Same(o.to, sender) then
            table.remove(out, i)
            C_Timer.After(1 + i * 0.3, function() send(o.to, o.kind, o.id, o.stars) end)
        end
    end
end

function AT.ToRateAdd(id, name, as)
    local db = AzerothTaxiDB
    if not (id and name) or AT.FakeName(name) then return end
    db.rateAt[id] = time()
    for _, x in ipairs(db.toRate) do if x.id == id then return end end
    table.insert(db.toRate, { id = id, name = name, as = as, t = time() })
    while #db.toRate > 20 do table.remove(db.toRate, 1) end
end

local function toRateDone(id)
    local db = AzerothTaxiDB
    for i = #db.toRate, 1, -1 do if db.toRate[i].id == id then table.remove(db.toRate, i) end end
end
AT.ToRateDone = toRateDone

-- the rides still to rate, newest first
function AT.PendingRatings()
    local out = {}
    for _, x in ipairs(AzerothTaxiDB.toRate or {}) do out[#out + 1] = x end
    table.sort(out, function(a, b) return (a.t or 0) > (b.t or 0) end)
    return out
end

-- From a click in the Ratings tab: rate a ride from the last week.
function AT.RateLater(id, stars)
    local db = AzerothTaxiDB
    local x
    for _, e in ipairs(db.toRate) do if e.id == id then x = e end end
    if not x then return end
    stars = math.max(1, math.min(5, math.floor(stars)))
    toRateDone(id)
    if x.as == "driver" then
        db.myRatings[norm(x.name)] = { stars = stars, t = time(), name = x.name }
        send(x.name, "RT", id, stars)
        table.insert(db.rateOut, { to = x.name, kind = "RT", id = id, stars = stars, t = time() })
        stat("ratingsGiven")
        local r = AT.ride
        if r and r.id == id then r.rated, r.ratedAt = stars, GetTime() end
    else
        db.myPaxRatings[norm(x.name)] = { stars = stars, t = time(), name = x.name }
        send(x.name, "RP", id, stars)
        table.insert(db.rateOut, { to = x.name, kind = "RP", id = id, stars = stars, t = time() })
        stat("paxRatingsGiven")
        for i = #AT.host.toRate, 1, -1 do if AT.host.toRate[i].id == id then table.remove(AT.host.toRate, i) end end
    end
    AT.Status(AT.LF("You rated |cffffffff%s|r %s/5 (%s). If he is offline, he gets them when he is back online.", AT.Short(x.name), stars,
        (x.as == "driver" and L["driver"] or L["passenger"])))
    AT.Refresh()
end
AT.host.toRate = {}   -- passengers the driver can rate now: { name, id, t }

local function offerPaxRating(e)
    table.insert(AT.host.toRate, { name = e.name, id = e.id, t = GetTime() })
    while #AT.host.toRate > 5 do table.remove(AT.host.toRate, 1) end
    AT.ToRateAdd(e.id, e.name, "passenger")
end

-- Rate the passenger of a ride just given (1 to 5 stars). From a click.
function AT.RatePassenger(stars)
    if AT.SimRatePassenger and AT.SimRatePassenger(stars) then return end
    local x = table.remove(AT.host.toRate, 1)
    if not x then return end
    stars = math.max(1, math.min(5, math.floor(stars)))
    AzerothTaxiDB.myPaxRatings[norm(x.name)] = { stars = stars, t = time(), name = x.name }
    toRateDone(x.id)
    send(x.name, "RP", x.id, stars)
    stat("paxRatingsGiven")
    AT.Status(AT.LF("You rated |cffffffff%s|r %s/5. Ride finished.", AT.Short(x.name), stars))
    AT.Refresh()
end

function AT.SkipPassengerRating()
    if AT.SimRatePassenger and AT.SimRatePassenger(nil) then return end
    local x = table.remove(AT.host.toRate, 1)
    if x then AT.Status(AT.LF("Ride with |cffffffff%s|r finished (not rated). You can still rate it in the Ratings tab for a week.", AT.Short(x.name))) end
    AT.Refresh()
end

local function recordPortal(e, received)
    local db, s = AzerothTaxiDB, AT.session
    local rune = AT.NoReagent() and 0 or math.min(received, C.RUNE_COST)
    s.rides, s.gold, s.shards, s.lock = s.rides + 1, s.gold + received, s.shards + rune, s.lock + (received - rune)
    db.rides[#db.rides + 1] = { t = time(), stop = e.stop, fare = received, shard = rune, lock = received - rune, helper = 0,
                                helpers = 0, passenger = e.name, from = e.from, wait = math.floor(GetTime() - (e.at or GetTime())), kind = "portal" }
    trim(db.rides, 3000)
    stat("portalsSold")
    e.paid = true
    if AT.NetRideDone then AT.NetRideDone(e.id, "portal", e.stop, AT.FullName("player")) end
    AT.Journal({ role = "host", how = "portal", stop = e.stop, other = e.name, price = e.price, paid = received, result = "paid",
        wait = math.floor(GetTime() - (e.at or GetTime())) })
    AT.rateable[e.id] = e.name
    offerPaxRating(e)
    AT.Log("host", "portal paid", e.name, received)
    AT.Status(AT.LF("|cffffffff%s|r paid %s - open %s, then rate him on the bar.", e.name, AT.Money(received), AT.PortalName(e.stop)))
    play(SND_FOUND)
    AT.Refresh()
end

local function recordFare(e, received)
    if e.kind == "portal" then return recordPortal(e, received) end
    local db, s = AzerothTaxiDB, AT.session
    local shard, lock, helper = AT.SplitSummon(received)
    local helpers = AT.HelperNames()
    s.rides, s.gold, s.shards = s.rides + 1, s.gold + received, s.shards + shard
    s.lock, s.helpers = s.lock + lock, s.helpers + helper * #helpers
    for _, h in ipairs(helpers) do
        local key = norm(h)
        db.owed[key] = db.owed[key] or { name = h, amount = 0 }
        db.owed[key].amount = db.owed[key].amount + helper
    end
    db.rides[#db.rides + 1] = { t = time(), stop = e.stop, fare = received, shard = shard, lock = lock, helper = helper,
                                helpers = #helpers, passenger = e.name, from = e.from, wait = math.floor(GetTime() - (e.at or GetTime())) }
    trim(db.rides, 3000)
    stat("ridesGiven")
    e.paid = true
    if AT.NetRideDone then AT.NetRideDone(e.id, "summon", e.stop, AT.FullName("player")) end
    if e.join then   -- I joined the passenger's group for this summon: leave it again
        C_Timer.After(8, function()
            if IsInGroup() and not UnitIsGroupLeader("player") then
                local leave = (C_PartyInfo and C_PartyInfo.LeaveParty) or LeaveParty
                if leave then pcall(leave) end
                AT.Log("host", "left the passenger's group")
            end
        end)
    end
    AT.Journal({ role = "host", how = "summon", stop = e.stop, other = e.name, price = e.price, paid = received, result = "paid",
        wait = math.floor(GetTime() - (e.at or GetTime())) })
    AT.rateable[e.id] = e.name
    offerPaxRating(e)
    AT.Log("host", "paid", e.name, received)
    AT.Status(AT.LF("|cffffffff%s|r paid %s.", e.name, AT.Money(received))
        .. (e.price and received ~= e.price and (" |cffffd100(" .. L["you agreed on"] .. " " .. AT.Money(e.price) .. ")|r") or "")
        .. " " .. L["Rate him on the bar to finish the ride."])
end

-- Pay a helper what they are owed. From a click.
function AT.PayHelper(name)
    local unit = AT.UnitOf(name)
    local owed = AzerothTaxiDB.owed[norm(name)]
    if not owed or owed.amount <= 0 then return end
    if not unit or not near(unit) then AT.Say(AT.LF("Stand next to %s to pay.", name)); return end
    AT.payTo = { name = name, amount = owed.amount, kind = "helper" }
    pcall(InitiateTrade, unit)
end

-- ---------------------------------------------------------------------------
-- helper

AT.help = { warlock = nil, invitedBy = nil, clickAt = nil }
AT.helpSession = { earned = 0, summons = 0 }

-- Idle enough to be asked: not in a group, a fight, an instance, or running a taxi
local function idleHelper()
    local db = AzerothTaxiDB
    if IsInGroup() or UnitAffectingCombat("player") or db.taxiOn then return false end
    local ok, inInstance = pcall(IsInInstance)
    return not (ok and inInstance)
end

local hqFrom, hqTimes = {}, {}
local function onHelperQuery(sender, id, stopId, map, fare)
    local db = AzerothTaxiDB
    if not (db.helperOn or db.helperAuto) or not idleHelper() or AT.RideActive() then return end
    -- no spam: one request per warlock in 2 minutes, at most 6 requests in 10 minutes
    local key, now = norm(sender) or "", GetTime()
    if hqFrom[key] and now - hqFrom[key] < 120 then return end
    while hqTimes[1] and now - hqTimes[1] > 600 do table.remove(hqTimes, 1) end
    if #hqTimes >= 6 then return end
    hqFrom[key] = now
    hqTimes[#hqTimes + 1] = now
    local station = AT.Station()
    local custom = stopId and string.sub(stopId, 1, 1) == "@"
    -- the same zone is enough: the helper walks to the warlock
    if not db.testMode and zoneMap() ~= tonumber(map) and not (station and station.id == stopId) then return end
    if db.helperOn and db.helperChosen then
        AT.help.invitedBy, AT.help.consent = sender, true
        send(sender, "HO", id, station and station.id or "-", "on", myClass(), UnitLevel("player") or 0)
        local st = AT.GetStop(stopId)
        local _, _, helper = AT.SplitSummon(fare or AT.SummonDefault())
        AT.help.called = { from = sender, stop = st and st.name or L["a custom stop"], t = GetTime(), share = helper }
        AT.Alert(AT.LF("|cff59d9bfHELP WANTED|r - warlock %s needs you at %s", AT.Short(sender), (st and st.name or L["a custom stop"]))
            .. (helper and helper > 0 and (" " .. AT.LF("(+%s per summon)", AT.Money(helper))) or ""),
            { r = 0.35, g = 0.85, b = 0.75 }, SND_HELP)
        AT.Status(L["Accept his group invite, walk to him and wait: the bar glows when you click his portal."])
        if FlashClientIcon then pcall(FlashClientIcon) end
        return
    end
    -- Helper not switched on: ask the player first
    if AT.help.request and AT.Same(AT.help.request.from, sender) then return end
    local stop = AT.GetStop(stopId)
    AT.help.request = { from = sender, id = id, stop = stop and stop.name or (custom and L["a custom stop"] or "?"), t = GetTime() }
    local _, _, helper = AT.SplitSummon(fare or AT.SummonDefault())
    AT.Alert(AT.LF("|cff59d9bfHELP WANTED|r - warlock %s needs a helper at %s", AT.Short(sender), AT.help.request.stop)
        .. " " .. AT.LF("(+%s per summon)", AT.Money(helper)), { r = 0.35, g = 0.85, b = 0.75 }, SND_HELP)
    AT.Status(L["Click Help on your Azeroth Taxi bar."])
    if FlashClientIcon then pcall(FlashClientIcon) end
    stat("helpRequests")
    AT.Refresh()
end

-- The player said yes to a warlock's request (or volunteers from the Help list). From a click.
function AT.AcceptHelpRequest(name)
    local req = AT.help.request
    if AT.sim and req and AT.sim.fake[string.lower(req.from)] then
        AT.help.request = nil
        AT.Say("|cffff80ff(sim)|r " .. L["You offered to help"] .. " Gromlok. " .. L["He decides: when he invites you as a helper, the invite is accepted for you."])
        AT.SimEvent("help")
        AT.Refresh()
        return
    end
    local to = name or (req and req.from)
    if not to then return end
    if IsInGroup() then
        local leave = (C_PartyInfo and C_PartyInfo.LeaveParty) or LeaveParty
        if leave then pcall(leave) end
    end
    AT.help.invitedBy, AT.help.consent, AT.help.request = to, true, nil
    send(to, "HO", req and req.id or newId(), (AT.Station() or {}).id or "-", "yes", myClass(), UnitLevel("player") or 0)
    AT.Say(L["You offered to help"] .. " " .. AT.Short(to) .. ". " .. L["He decides: when he invites you as a helper, the invite is accepted for you."])
    AT.Refresh()
end

function AT.DeclineHelpRequest()
    AT.help.request = nil
    AT.Refresh()
end

-- Warlocks who need helpers now (for the Help list): known hosts gathering or short of helpers
function AT.WarlocksNeedingHelp()
    local list = {}
    local here = zoneMap()
    for _, h in pairs(AT.hosts) do
        if h.role == "W" and (h.state == "P" or h.state == "G") and hostFresh(h) then
            local st = AT.GetStop(h.stop)
            list[#list + 1] = { name = h.name, stop = st, helpers = h.helpers or 0, price = h.price,
                                near = st and st.map == here, seen = h.seen }
        end
    end
    -- me, when I host as a warlock and still need helpers (so I see what helpers see)
    local role, station, state = AT.MyStatus()
    if role == "W" and station and (state == "P" or state == "G") then
        list[#list + 1] = { name = AT.FullName("player"), stop = station, helpers = AT.ReadyHelpers(), price = AT.MyPrice(),
                            near = true, seen = GetTime(), me = true }
    end
    table.sort(list, function(a, b)
        if a.me ~= b.me then return b.me end
        if a.near ~= b.near then return a.near end
        return a.seen > b.seen
    end)
    return list
end

-- A player offers to help. The warlock decides: a popup says clearly it is a HELPER (not a passenger),
-- with class and level, and only his click invites.
-- A rider sent over from a partner taxi addon (TaxiLink, see Bridge.lua): he has no Azeroth Taxi, so he
-- gets the plain flow - my invite, my summon, the fare paid by trade - and sits in my queue like anyone.
-- Returns "invited", or the reason I can't take him.
function AT.AddPartnerPassenger(rider, stopId, rid, partner)
    if AT.HostKind() == "mage" then return "no" end
    local ok, why = canServe(stopId, rider)
    if not ok then return why == "busy" and "full" or "no" end
    if queueFind(rider) then return "queued" end
    local e = { name = rider, id = "L" .. tostring(rid), stop = stopId, price = AT.MyPrice(), at = GetTime(),
                kind = "summon", partner = partner or "partner" }
    AT.host.queue[#AT.host.queue + 1] = e
    play(SND_FOUND)
    AT.Say(AT.LF("Passenger from |cffc9a3ff%s|r: |cffffffff%s|r (%s).", tostring(e.partner), rider, AT.Money(e.price)))
    if AT.UnitOf(rider) then e.inGroup = true else invite(rider) end
    e.invitedAt = GetTime()
    stat("passengers")
    AT.Refresh()
    C_Timer.After(C.INVITE_WAIT + 15, function()
        if not e.inGroup and queueFind(e.name, e.id) then queueRemove(e, "never joined the group (partner rider)") end
    end)
    return "invited"
end

local function inviteHelper(sender, id)
    if AT.UnitOf(sender) or queueFind(sender) or AT.HelperCount() + pendingHelpers() >= C.HELPERS then return end
    local key = norm(sender)
    AT.host.helpers[key] = { name = sender, invitedAt = GetTime() }
    bookAdd(sender, nil, (AT.Station() or {}).id, "H")
    send(sender, "HI", id)
    invite(sender)
    AT.Say(L["Helper invited"] .. ": |cffffffff" .. sender .. "|r.")
    AT.Refresh()
end
AT.InviteHelper = inviteHelper

if StaticPopupDialogs then
    StaticPopupDialogs["AZEROTHTAXI_HELPER"] = {
        text = "%s",
        button1 = L["Invite helper"],
        button2 = NO or "No",
        OnAccept = function(_, data)
            if AT.sim and AT.SimLog then AT.SimLog("you", "Invite helper") end
            if data then AT.Safe("helper", inviteHelper, data.name, data.id) end
            if AT.SimEvent then AT.SimEvent("popup") end
        end,
        OnCancel = function(_, data, reason)
            -- No (any close but a timeout): the helper is told
            if data and reason ~= "timeout" and reason ~= "override" then
                send(data.name, "HD", data.id)
                if AT.sim then
                    if AT.SimLog then AT.SimLog("you", "No") end
                    AT.Say("|cffff80ff(sim)|r Helpy " .. L["is told you do not need a helper now."])
                end
                if AT.SimEvent then AT.SimEvent("popup") end
            end
        end,
        -- however the window closed, a waiting simulation step goes on
        OnHide = function()
            if AT.sim and AT.sim.waiting == "popup" then C_Timer.After(0.2, function() if AT.SimEvent then AT.SimEvent("popup") end end) end
        end,
        timeout = 60, whileDead = true, hideOnEscape = true, preferredIndex = 3,
    }
end

local function onHelperOffer(sender, id, class, level)
    if AT.HostKind() ~= "warlock" then return end
    if AT.UnitOf(sender) or queueFind(sender) then return end
    if AT.HelperCount() + pendingHelpers() >= C.HELPERS then send(sender, "HD", id, "full"); return end
    local who = "|cffffffff" .. AT.Short(sender) .. "|r"
    local cls = class and class ~= "" and (LOCALIZED_CLASS_NAMES_MALE and LOCALIZED_CLASS_NAMES_MALE[class] or class) or nil
    local lvl = tonumber(level)
    local desc = (cls or lvl) and (" (" .. (cls or "") .. ((cls and lvl and lvl > 0) and " " or "") .. ((lvl and lvl > 0) and lvl or "") .. ")") or ""
    play(SND_HELP)
    AT.Say(who .. desc .. " " .. L["offers to help with your summons."])
    if StaticPopup_Show then
        StaticPopup_Show("AZEROTHTAXI_HELPER",
            "Azeroth Taxi\n\n" .. who .. desc .. " " .. L["wants to be your HELPER"] .. "\n"
            .. "|cff999999(" .. L["clicks your summoning portal - not a passenger"] .. ")|r\n\n" .. L["Invite to your group?"],
            nil, { name = sender, id = id })
    else
        inviteHelper(sender, id)
    end
    AT.Log("host", "helper offer", sender, tostring(class), tostring(level))
end

-- ---------------------------------------------------------------------------
-- incoming hidden whispers

local function split(msg)
    local out, start = {}, 1
    while true do
        local i = string.find(msg, ";", start, true)
        if not i then out[#out + 1] = string.sub(msg, start); break end
        out[#out + 1] = string.sub(msg, start, i - 1)
        start = i + 1
    end
    return out
end

local function onMessage(msg, sender, channel)
    local f = split(msg)
    if f[1] ~= PROTO then return end
    local kind, id = f[2], f[3]
    local r = AT.ride
    if (channel == "GUILD" or channel == "CHANNEL") and AT.SameLoose(sender, AT.FullName("player")) then return end
    stat("recv")
    AT.Log("in", kind, sender, id)
    if AT.SeenOnline then AT.SeenOnline(sender) end   -- anyone who talks to us runs the addon now
    if AT.RateFlush then AT.RateFlush(sender) end

    if channel == "GUILD" or channel == "CHANNEL" then
        if kind == "S" then onStatus(sender, f)
        elseif kind == "S?" then
            local role = AT.MyStatus()
            -- the whole network asks: only taxis answer (helpers are too many; they answer whispers and the guild)
            if role ~= "O" and not (channel == "CHANNEL" and role == "H" and AT.OnlineSampled and AT.OnlineSampled()) and AT.StatusReplyOk(sender) then
                sendTo("WHISPER", sender, statusFields())
            end
        elseif kind == "V" then
            seenVersion(f[3], sender)
            if f[3] and versionNewer(AT.VERSION, f[3]) and (not AT.vAnswered or GetTime() - AT.vAnswered > 300) then
                AT.vAnswered = GetTime()
                send(sender, "V", AT.VERSION)   -- he runs an older one: tell him (whisper, once in 5 min)
            end
        elseif kind == "R" and id then addReport(id, sender)
        elseif kind == "OC" and AT.OnCallHeard then AT.OnCallHeard(sender, f)
        elseif kind == "HW" and id and AT.HelpWanted then AT.HelpWanted(id, sender)
        elseif kind == "RD" and AT.NetRideHeard then AT.NetRideHeard(sender, f)
        elseif kind == "RD?" and AT.NetRidesAsked then AT.NetRidesAsked(sender, f)
        elseif kind == "W" and id and AT.StopById[id] then
            -- a passenger found no taxi there: orange ring on the map; a warlock also gets it on his bar
            AT.AddWanted(id, sender)
        elseif kind == "P?" and AT.OnPing then AT.OnPing(sender, tonumber(f[3]))
        elseif kind == "BQ" and AT.OnQueueQuery then AT.OnQueueQuery(sender, f)
        elseif (kind == "XQ" or kind == "XC" or kind == "XA") and AT.OnReqMessage then AT.OnReqMessage(kind, sender, f) end
        if AT.SeenOnline then AT.SeenOnline(sender) end
        return
    end

    -- "P" is two messages: "I am here" (P;version;role) and a passenger's payment (P;rideId;amount).
    -- A version has dots, a ride id never does.
    if kind == "P" and string.find(tostring(id or ""), "%.") then if AT.OnPong then AT.OnPong(sender, f[4]) end return end

    -- bug reports to the author, and his "got it"
    if kind == "BR" then if AT.OnBugChunk then AT.OnBugChunk(sender, f) end return end
    if kind == "RL" then if AT.NetRidesList then AT.NetRidesList(sender, f) end return end
    if kind == "BA" then if AT.OnBugAck then AT.OnBugAck(sender, f[3]) end return end
    -- battleground queue rides (BgQueue.lua): query, offer, queued, paid by mail
    if kind == "BQ" or kind == "QO" or kind == "QD" or kind == "QP" then
        if AT.OnQueueMessage then AT.OnQueueMessage(kind, sender, f) end
        return
    end

    -- ride requests (Dispatch.lua): the rider names his price, drivers on call take it
    if kind == "XQ" or kind == "XC" or kind == "XA" or kind == "XO" or kind == "XN" then
        if AT.OnReqMessage then AT.OnReqMessage(kind, sender, f) end
        return
    end

    -- passenger side
    if kind == "O" then
        -- O;id;price;helpers;queue;free;class;rules;version
        local price, rules, kind = tonumber(f[4]) or -1, f[9], f[11] == "portal" and "portal" or "summon"
        seenVersion(f[10], sender)
        -- any price counts (no limits since 0.6.8): only the shared rules code must match
        if rules == AT.RulesCode() and price >= 0 then
            AT.MarketNote(sender, kind == "portal" and "M" or "W", price)
        end
        if rules ~= AT.RulesCode() or price < 0 then
            if r and r.id == id then r.outdated = r.outdated + 1 end
            AT.Log("in", "offer refused", sender, rules)
            stat("offersRefused")
            return
        end
        local helpers, queue, free = tonumber(f[5]) or 0, tonumber(f[6]) or 0, tonumber(f[7]) or 0
        local rating = tonumber(f[12]) and tonumber(f[12]) > 0 and tonumber(f[12]) / 10 or nil
        local ratings = tonumber(f[13]) or 0
        local rides = tonumber(f[14])   -- rides given (0.6.0+), for the rank and ties
        local speed = tonumber(f[15])   -- how long his rides usually take, seconds (0.6.1+); 0 = not known yet
        if speed == 0 then speed = nil end
        -- 0.6.2: an offer for a mage ON CALL - he is logged out, the sender plays another character of the
        -- same account and logs over when we take it. The driver is the mage; the sender only passes it on.
        local onCall = f[16] and f[16] ~= "" and f[16] ~= "-" and f[16] or nil
        local join = f[17] == "J"   -- 0.6.5: he joins my group (my own helpers click)
        if kind == "portal" then
            local here
            for _, c in ipairs(AT.MyStops("city")) do if r and c.map == r.fromMap then here = c.id end end
            hostSet(sender, "M", here, "R", { price = price, queue = queue, free = free, rating = rating, ratings = ratings, speed = speed })
        else
            hostSet(sender, "W", r and r.id == id and r.stop.id or nil, (helpers >= C.HELPERS and not join) and "R" or "P",
                { price = price, helpers = helpers, queue = queue, free = free, rating = rating, ratings = ratings, speed = speed })
        end
        if r and r.id == id and (r.state == "search" or r.state == "offers") then
            r.users = r.users + 1
            r.offers[#r.offers + 1] = { name = onCall or sender, via = onCall and sender or nil, onCall = onCall and true or nil,
                                        price = price, helpers = kind == "portal" and C.HELPERS or helpers,
                                        queue = queue, shards = free, kind = kind, rating = rating, ratings = ratings, rides = rides, speed = speed,
                                        join = join or nil }
            stat("offersGot")
            if r.state == "search" then
                r.state = "offers"
                C_Timer.After(C.OFFER_WINDOW, AT.TakeBest)
            end
            AT.Refresh()
        end
    elseif kind == "N" then
        -- N;id;why;class;station;role;state
        bookAdd(sender, f[5], f[6], f[7])
        if f[7] and f[7] ~= "" then hostSet(sender, f[7], f[6] ~= "-" and f[6] or nil, f[8]) end
        if r and r.id == id then
            r.users = r.users + 1
            r.noWhy = r.noWhy or {}
            r.noWhy[#r.noWhy + 1] = { name = sender, why = f[4], at = f[6] ~= "-" and f[6] or nil }
            AT.Log("ride", "no", sender, tostring(f[4]) .. " @" .. tostring(f[6]))
            if f[4] == "blocked" then rideEnd("failed", L["Taxis here do not take you: unpaid summons were reported."]) end
            if f[4] == "instance" and r.chosen and AT.Same(r.chosen.name, sender) and r.state == "group" then
                rideEnd("failed", AT.Short(sender) .. " " .. L["went into a dungeon and stopped his taxi. Try another one."])
            end
            if r.chosen and AT.Same(r.chosen.name, sender) and r.state == "accepted" then AT.TakeBest() end
            AT.Refresh()
        end
    elseif kind == "I" then
        if r and r.id == id and r.state == "accepted" and r.chosen and r.chosen.join and not AT.UnitOf(r.chosen.name) then
            -- he joins MY group: I invite him if I lead it, else my leader does (I open a whisper, I press Enter)
            r.invited = true
            if UnitIsGroupLeader("player") then
                local inv = (C_PartyInfo and C_PartyInfo.InviteUnit) or InviteUnit
                local ok = inv and pcall(inv, r.chosen.name)
                AT.Log("ride", "invite warlock", r.chosen.name, ok and "ok" or "failed")
            elseif r.leader then
                r.askLeader = r.leader
                -- a message from the network never opens a chat box by itself: the player asks his leader
                AT.Alert(AT.LF("Ask your group leader |cffffffff%s|r to invite |cffffffff%s|r - the warlock who summons you to %s.",
                    AT.Short(r.leader), r.chosen.name, r.stop.name), { r = 1, g = 0.82, b = 0 })
            end
            AT.Refresh()
        elseif r and r.id == id and r.state == "accepted" then
            r.invited = true
            -- already in the taxi's group (no invite will come): go on now
            if r.chosen and AT.UnitOf(r.chosen.name) then r.state = "group"; AT.Log("ride", "already in group", r.chosen.name) end
            AT.Refresh()
        end
    elseif kind == "RP" then
        -- a driver rates me as a passenger: only for a ride I took with him, once
        local driver = AT.myRides[id]
        local stars = tonumber(f[4])
        if driver and AT.Same(driver, sender) and stars and stars >= 1 and stars <= 5 then
            AT.myRides[id] = nil
            local pr = AzerothTaxiDB.paxRatings
            pr.sum, pr.count = (pr.sum or 0) + stars, (pr.count or 0) + 1
            pr.list = pr.list or {}
            pr.list[#pr.list + 1] = { t = time(), stars = stars, from = sender }
            trim(pr.list, 500)
            stat("paxRatingsGot")
            AT.Say(AT.LF("%s rated you as a passenger %s (%s/5).", sender, string.rep("*", stars), stars))
            AT.Refresh()
        end
    elseif kind == "RT" then
        -- a rating counts only from the passenger of a ride we really gave, once
        local who = AT.rateable[id]
        local stars = tonumber(f[4])
        if who and AT.Same(who, sender) and stars and stars >= 1 and stars <= 5 then
            AT.rateable[id] = nil
            local rt = AzerothTaxiDB.ratings
            rt.sum, rt.count = (rt.sum or 0) + stars, (rt.count or 0) + 1
            rt.list = rt.list or {}
            rt.list[#rt.list + 1] = { t = time(), stars = stars, from = sender }
            trim(rt.list, 500)
            stat("ratingsGot")
            AT.Say(AT.LF("%s rated you %s (%s/5).", sender, string.rep("*", stars), stars))
            AT.Refresh()
        end
    elseif kind == "OW" then
        -- the mage I took is on call: he logs in now
        if r and r.id == id and r.chosen and r.state == "accepted" then
            r.onCallAt = GetTime()
            AT.Say(AT.LF("|cffffffff%s|r is on call and logging in now - about 2-3 minutes. Stay in this zone, the invite comes by itself.", AT.Short(r.chosen.name)))
            AT.Refresh()
        end
    elseif kind == "PO" then
        if r and r.id == id and r.state == "portal" then
            r.portalUp = GetTime()
            AT.Alert(AT.LF("The portal to %s is open - click it now!", r.stop.name), { r = 0.4, g = 0.7, b = 1 }, SND_ALERT)
            -- WoW Forever layers: the group puts both on one layer, but it can take a few seconds.
            -- UnitPhaseReason tells when the mage is in another phase/layer than me.
            local function otherLayer()
                if not UnitPhaseReason then return false end
                for i = 1, 4 do
                    local u = "party" .. i
                    if UnitExists(u) and AT.SameLoose(AT.FullName(u), r.chosen.name) then
                        local ok, why = pcall(UnitPhaseReason, u)
                        return ok and why ~= nil
                    end
                end
                return false
            end
            if otherLayer() then
                AT.Say(L["You and the mage are on different layers for now - stay in the group, the game moves you to his in a few seconds."])
            end
            C_Timer.After(20, function()
                if AT.ride == r and r.state == "portal" then
                    AT.Say(L["No portal in sight? You may still be on another layer - stay in the group a few seconds, it moves you to the mage's."])
                end
            end)
            AT.Refresh()
        end
    elseif kind == "D" then
        if r and r.id == id and r.state == "group" then r.state = "arrived"; play(SND_FOUND); AT.Refresh() end
    elseif kind == "X" then
        if r and r.id == id and r.chosen and AT.Same(r.chosen.name, sender) then
            if r.state == "accepted" then AT.TakeBest() else rideEnd("failed", AT.LF("%s cancelled the ride.", sender)) end
        end
        local e = queueFind(sender, id)
        if e then queueRemove(e, "cancelled"); AT.Say(AT.LF("%s left the queue.", sender)) end
        if AT.OnCallCancel then AT.OnCallCancel(sender, id) end
        if AT.OnQueueCancel then AT.OnQueueCancel(sender, id) end

    -- warlock side
    elseif kind == "Q" then
        onQuery(sender, id, f[4], f[6], f[7], f[8], f[9])
    elseif kind == "A" then
        if AT.ReqOnAccept and AT.ReqOnAccept(sender, id, f[4], f[6]) then return end   -- a ride request I took (on call)
        onAccept(sender, id, f[4], f[6], f[7])
    elseif kind == "P" then
        local e = queueFind(sender, id)
        if e and (tonumber(f[4]) or -1) == 0 and e.price == 0 then
            recordFare(e, 0)
            if e.kind ~= "portal" then queueRemove(e) end
        end
    elseif kind == "W" then
        local stop = AT.StopById[id]   -- W carries the stop in the id field
        if stop then AT.AddWanted(stop.id, sender) end
    elseif kind == "HO" then
        onHelperOffer(sender, id, f[6], f[7])
    elseif kind == "R" then
        if id then addReport(id, sender) end

    -- helper side
    elseif kind == "HQ" then
        onHelperQuery(sender, id, f[4], f[5], tonumber(f[6]))
    elseif kind == "HC" then
        if AT.help.warlock and AT.Same(sender, AT.help.warlock) then AT.HelperClickNow(sender) end
    elseif kind == "HR" then
        -- a passenger joined the warlock: the summon comes soon
        if AT.help.warlock and AT.Same(sender, AT.help.warlock) then
            AT.help.readyAt = GetTime()
            AT.Alert(L["Get ready"] .. ": " .. L["a passenger is in the group, the summon comes soon. Stay next to"] .. " " .. AT.Short(sender) .. ".",
                { r = 0.4, g = 0.85, b = 1 }, SND_HELP)
        end
    elseif kind == "HI" then
        AT.help.invitedBy = sender
    elseif kind == "HD" then
        -- the warlock said no (or has his helpers)
        if AT.help.invitedBy and AT.Same(AT.help.invitedBy, sender) then AT.help.invitedBy, AT.help.consent = nil, nil end
        AT.Say("|cffffffff" .. AT.Short(sender) .. "|r " .. (f[4] == "full" and L["already has his helpers."] or L["does not need a helper now."]))
        AT.Refresh()

    -- everyone: status
    elseif kind == "S?" then
        if AT.MyStatus() ~= "O" and AT.StatusReplyOk(sender) then sendTo("WHISPER", sender, statusFields()) end
    elseif kind == "S" then
        onStatus(sender, f)
    elseif kind == "V" then
        seenVersion(f[3], sender)
    end
end

-- ---------------------------------------------------------------------------
-- events

local frame = CreateFrame("Frame")
AT.frame = frame
local tradeWith, moneyBefore

local EVENTS = { "ADDON_LOADED", "PLAYER_LOGIN", "CHAT_MSG_ADDON", "WHO_LIST_UPDATE", "PARTY_INVITE_REQUEST",
                 "GROUP_ROSTER_UPDATE", "GROUP_LEFT", "TRADE_SHOW", "TRADE_CLOSED", "UI_INFO_MESSAGE", "TRADE_MONEY_CHANGED",
                 "BAG_UPDATE_DELAYED", "ZONE_CHANGED_NEW_AREA", "PLAYER_REGEN_ENABLED", "CONFIRM_SUMMON",
                 "UNIT_SPELLCAST_CHANNEL_START", "UNIT_SPELLCAST_CHANNEL_STOP", "PLAYER_LOGOUT",
                 "ZONE_CHANGED", "ZONE_CHANGED_INDOORS",
                 "ADDON_ACTION_BLOCKED", "ADDON_ACTION_FORBIDDEN", "PLAYER_ENTERING_WORLD" }
for _, ev in ipairs(EVENTS) do pcall(frame.RegisterEvent, frame, ev) end
-- only my own casts matter here: not every cast of a 40-man raid
if frame.RegisterUnitEvent then pcall(frame.RegisterUnitEvent, frame, "UNIT_SPELLCAST_SUCCEEDED", "player")
else pcall(frame.RegisterEvent, frame, "UNIT_SPELLCAST_SUCCEEDED") end

-- Into a dungeon or raid: the taxi switches off (passengers waiting are told), a helper is paused.
-- Out again: a helper shows again by himself; a host turns the taxi on again when he wants.
function AT.CheckInstance()
    local db = AzerothTaxiDB
    local inside = inInstance()
    if inside and db.taxiOn then
        db.taxiOn = false
        for _, e in ipairs(AT.host.queue) do
            if not e.paid then send(e.name, "N", e.id, "instance", myClass(), "-", "O", "") end
        end
        AT.host.queue = {}
        AT.host.helpers = {}
        AT.Alert(L["You entered a dungeon: your taxi is OFF."] .. " " .. L["Turn it on again outside, in the Host tab."],
            { r = 1, g = 0.5, b = 0.2 }, SND_HELP)
        AT.Log("host", "off: instance")
    elseif inside and (db.helperOn or AT.help.warlock) and not AT.helperPaused then
        -- in a dungeon nobody sees you as a helper; outside it all comes back by itself
        local w = AT.help.warlock
        AT.help.warlock, AT.help.invitedBy, AT.help.consent, AT.help.clickAt, AT.help.called = nil, nil, nil, nil, nil
        AT.help.request = nil
        AT.helperPaused = true
        if w or db.helperChosen then
            AT.Say(w and AT.LF("You entered a dungeon: helping is paused - you no longer help %s. Warlocks see you again when you are out.", AT.Short(w))
                or L["You entered a dungeon: helping is paused. Warlocks see you again when you are out."])
        end
    elseif not inside and AT.helperPaused then
        AT.helperPaused = nil
        if db.helperOn and db.helperChosen then AT.Say(L["Out of the dungeon: warlocks see you as a helper again."]) end
    end
    announce()
end

-- Who joined my group, and as what: passenger, helper, warlock, mage (only while a taxi is going on)
local rosterPrev
local function announceJoins()
    local now = {}
    for _, u in ipairs(groupUnits and groupUnits() or {}) do
        local n = AT.FullName(u)
        if n then now[norm(n) or n] = n end
    end
    local db = AzerothTaxiDB
    local busy = db.taxiOn or db.helperOn or AT.help.warlock or AT.ride or #AT.host.queue > 0 or (AT.QueueJob and AT.QueueJob())
    if rosterPrev and busy then
        for key, n in pairs(now) do
            if not rosterPrev[key] then
                local role
                for _, e in ipairs(AT.host.queue) do if AT.Same(e.name, n) then
                    local st = AT.GetStop(e.stop)
                    role = "|cffff8c26" .. L["passenger"] .. "|r" .. (st and (" " .. AT.LF("to %s", st.name)) or "")
                end end
                if not role and AT.ride and AT.ride.chosen and AT.Same(AT.ride.chosen.name, n) then
                    role = AT.ride.chosen.kind == "portal" and ("|cff66b2ff" .. L["mage - your taxi"] .. "|r")
                        or (AT.ride.chosen.kind == "queue" and ("|cffffd100" .. L["queue driver - your ride"] .. "|r"))
                        or ("|cffb273ff" .. L["warlock - your taxi"] .. "|r")
                end
                if not role and AT.QueueRider and AT.Same(AT.QueueRider(), n) then role = "|cffff8c26" .. L["battleground queue rider"] .. "|r" end
                if not role and AT.help.warlock and AT.Same(AT.help.warlock, n) then role = "|cffb273ff" .. L["warlock you help"] .. "|r" end
                if not role then
                    for _, h in pairs(AT.host.helpers) do if AT.Same(h.name, n) then role = "|cff59d9bf" .. L["helper"] .. "|r" end end
                end
                if not role then
                    local h = AT.hosts[norm(n) or ""]
                    if h and h.role == "H" then role = "|cff59d9bf" .. L["helper"] .. "|r"
                    elseif h and h.role == "W" then role = "|cffb273ff" .. L["warlock"] .. "|r"
                    elseif h and h.role == "M" then role = "|cff66b2ff" .. L["mage"] .. "|r" end
                end
                if not role and AT.help.warlock then role = "|cffff8c26" .. L["passenger or helper"] .. "|r" end
                AT.Status(AT.LF("|cffffffff%s|r joined the party", AT.Short(n)) .. (role and (" - " .. role) or "") .. ".")
            end
        end
    end
    rosterPrev = now
end

local function onRoster()
    announceJoins()
    -- passenger: in the taxi's group?
    local r = AT.ride
    if r and r.chosen then
        local unit = AT.UnitOf(r.chosen.name)
        if unit and r.state == "accepted" then
            r.state = "group"
            AT.Log("ride", "in group", r.chosen.name)
        elseif not unit and (r.state == "group" or r.state == "arrived" or (r.state == "portal" and not r.portalUp)) and not IsInGroup() then
            rideEnd("failed", L["You left the taxi's group."])
        end
    end
    -- warlock: who of the queue is here, who left
    for i = #AT.host.queue, 1, -1 do
        local e = AT.host.queue[i]
        if AT.UnitOf(e.name) and not e.inGroup and e.kind ~= "portal" then
            for _, name in ipairs(AT.HelperNames()) do send(name, "HR", e.id) end
        end
        if AT.UnitOf(e.name) then e.inGroup = true
        elseif e.inGroup then
            AT.Log("host", e.arrived and "left unpaid" or "left", e.name)
            if not e.paid and not e.sim and not e.journaled then
                e.journaled = true
                AT.Journal({ role = "host", how = e.kind, stop = e.stop, other = e.name, price = e.price, result = "left",
                    why = e.arrived and "left the group without paying" or "left the group", wait = math.floor(GetTime() - (e.at or GetTime())) })
            end
            if e.kind ~= "portal" and e.arrived and not e.paid and (e.price or 0) > 0 then reportUnpaid(e.name) end
            table.remove(AT.host.queue, i)
        end
    end
    for key, h in pairs(AT.host.helpers) do
        if AT.UnitOf(h.name) then h.inGroup = true
        elseif h.inGroup or GetTime() - (h.invitedAt or 0) > 60 then AT.host.helpers[key] = nil end
    end
    -- helper: still with the warlock?
    if AT.help.warlock and not AT.UnitOf(AT.help.warlock) then
        AT.help.warlock, AT.help.invitedBy, AT.help.consent = nil, nil, nil
    end
    if not AT.help.warlock and AT.help.invitedBy and AT.UnitOf(AT.help.invitedBy) then
        AT.help.warlock = AT.help.invitedBy
        AT.help.since = GetTime()
        AT.Say(L["You help"] .. " " .. AT.help.warlock .. ". " .. L["Go to the warlock and wait: the bar tells you when to click the portal."])
    end
    AT.Refresh()
end

-- Helper: the warlock opened the ritual - click his portal now. Seen from his cast, or told by him (HC).
function AT.HelperClickNow(warlock)
    if AT.help.clickAt and GetTime() - AT.help.clickAt < 8 then return end   -- this ritual is already announced
    AT.help.clickAt = GetTime()
    AT.helpSession.summons = AT.helpSession.summons + 1
    AT.Alert(">> " .. L["CLICK THE SUMMONING PORTAL NOW"] .. " <<  (" .. AT.Short(warlock or AT.help.warlock or "?") .. ")",
        { r = 0.45, g = 1, b = 0.3 })
    local unit = AT.help.warlock and AT.UnitOf(AT.help.warlock)
    if unit then
        local ok, why = AT.HelperNear(unit)
        if not ok then AT.Alert(L["You are too far to click it"] .. (why and (" - " .. why) or "") .. ". " .. L["Run back to the warlock!"],
            { r = 1, g = 0.3, b = 0.2 }, false) end
    end
    AT.Refresh()
end

-- Distance watch, once a second: a helper too far from his warlock is told (every 30 s),
-- and the warlock is told which helper is too far (every 30 s per helper).
local farWarn = {}
local function watchHelpers()
    if inInstance() then return end   -- inside: nobody summons, no distance messages
    local now = GetTime()
    -- helper side
    local w = AT.help.warlock
    local wu = w and AT.UnitOf(w)
    if wu then
        local ok, why = AT.HelperNear(wu)
        if not ok and (not farWarn.me or now - farWarn.me > 30) then
            farWarn.me = now
            AT.Alert(L["Stay near"] .. " " .. AT.Short(w) .. ": " .. L["you are too far to click his portal"] .. (why and (" (" .. why .. ")") or "") .. ".",
                { r = 1, g = 0.5, b = 0.2 }, SND_HELP)
        elseif ok then farWarn.me = nil end
    end
    -- warlock side
    if AzerothTaxiDB.taxiOn and AT.HostKind() == "warlock" then
        for _, name in ipairs(AT.HelperNames()) do
            local unit = AT.UnitOf(name)
            if unit then
                local ok, why = AT.HelperNear(unit)
                local key = norm(name)
                if not ok and (not farWarn[key] or now - farWarn[key] > 30) then
                    farWarn[key] = now
                    AT.Say("|cffff8020" .. L["Helper"] .. " " .. AT.Short(name) .. " " .. L["is too far to click your portal"]
                        .. (why and (" (" .. why .. ")") or "") .. ".|r")
                elseif ok then farWarn[key] = nil end
            end
        end
    end
end
AT.WatchHelpers = watchHelpers

local function onEvent(ev, a1, a2, a3, a4, a5, a6)
    -- inside instances and in combat the game gives addons "secret" unit and spell values:
    -- any comparison with them is an error, so spell events with hidden values are skipped
    if (ev == "UNIT_SPELLCAST_SUCCEEDED" or ev == "UNIT_SPELLCAST_CHANNEL_START" or ev == "UNIT_SPELLCAST_CHANNEL_STOP")
        and (isSecret(a1) or isSecret(a3)) then return end
    if ev == "ADDON_ACTION_BLOCKED" or ev == "ADDON_ACTION_FORBIDDEN" then
        -- "Interface action failed because of an AddOn": which addon, which function
        AT.Log("blocked", ev, tostring(a1) .. " " .. tostring(a2))
        if a1 == ADDON then
            AT.RecordError(ev .. ": " .. tostring(a2), debugstack and debugstack(2, 12, 0) or "", "blocked")
        end
        return
    end
    if ev == "ADDON_LOADED" and a1 == ADDON then
        AT.freshInstall = AzerothTaxiDB == nil
        AzerothTaxiDB = AzerothTaxiDB or {}
        applyDefaults(AzerothTaxiDB, DEFAULTS)
        AT.FlushErrors()
        -- errors of older versions were fixed since: drop them, keep only this version's
        local kept = {}
        for _, e in ipairs(AzerothTaxiDB.errors or {}) do if e.version == AT.VERSION then kept[#kept + 1] = e end end
        if #kept ~= #(AzerothTaxiDB.errors or {}) then AzerothTaxiDB.errors, AzerothTaxiDB.errorsNew = kept, math.min(AzerothTaxiDB.errorsNew or 0, #kept) end
        bookPrune()
        if AT.SetLanguage then AT.SetLanguage(AzerothTaxiDB.lang) end   -- before any window is built
        AT.RatePrune()
        for k, t in pairs(AzerothTaxiDB.otherFaction or {}) do if time() - (t or 0) > 30 * 86400 then AzerothTaxiDB.otherFaction[k] = nil end end
        -- 0.6.7: Helper is on for everyone, once, unless he hosts a taxi. Off again in one click.
        local db = AzerothTaxiDB
        if not db.helperDefaultSet then
            db.helperDefaultSet = true
            if not db.taxiOn and not db.helperOptOut then
                local was = db.helperOn
                db.helperOn = true
                if not was then
                    C_Timer.After(12, function()
                        AT.Say(L["|cff59d9bfHelper is now ON for everyone.|r Warlocks need two players next to them for every summon. When one near you needs a hand you hear a sound and see HELP WANTED: click Help, walk to him, click his portal when the bar glows - about a minute, and you get a share of the fare. Busy? Click No thanks. Turn it off: Options > Helper."])
                    end)
                end
            end
        end
        stat("logins")
        if C_ChatInfo and C_ChatInfo.RegisterAddonMessagePrefix then pcall(C_ChatInfo.RegisterAddonMessagePrefix, PREFIX) end
    elseif ev == "PLAYER_LOGIN" then
        -- the author's character gets the developer tools in any build, also the one from CurseForge
        -- (the CurseForge app updates the folder with the public build)
        -- Battle.net can answer a few seconds late: a public build keeps the dev tab until then, then decides
        if AT.IsDev() then C.DEV_BUILD = true end
        if not C.DEV_BUILD then
            local hadTab = AzerothTaxiDB.devTab
            AzerothTaxiDB.testMode = false
            AzerothTaxiDB.devTab = false
            C_Timer.After(10, function()
                if AT.IsDev() then
                    C.DEV_BUILD = true
                    AzerothTaxiDB.devTab = hadTab
                    if AT.Refresh then AT.Refresh() end
                end
            end)
        elseif not AzerothTaxiDB.devTab then AzerothTaxiDB.testMode = false end
        -- 0.4.2: the light goes by role; the old default (legendary) moves to it once
        if not AzerothTaxiDB.beamRoleSet then
            if AzerothTaxiDB.beamStyle == "legendary" then AzerothTaxiDB.beamStyle = "role" end
            AzerothTaxiDB.beamRoleSet = true
        end
        if AT.BuildUI then AT.Safe("BuildUI", AT.BuildUI) end
        if AzerothTaxiDB.barMinimized and AT.MinimizeBar then AT.Safe("bar", function() AT.MinimizeBar(true) end) end
        AT.Refresh()
        C_Timer.After(4, function() if AT.OnCallResume then AT.Safe("oncall", AT.OnCallResume) end end)
        C_Timer.After(5, announce)
        if AT.WhatsNewOnLogin then AT.Safe("whatsnew", function() AT.WhatsNewOnLogin(AT.freshInstall) end) end
        -- the taxi network channel: joined a bit after login (the game's own channels come first),
        -- then checked every minute - a few tries if the game refuses (too many channels, loading)
        local netTries = 0
        C_Timer.After(15, function()
            AT.Safe("net", AT.NetJoin)
            C_Timer.After(5, function() if AT.NetId() then announce() end end)
            C_Timer.NewTicker(60, function()
                if not AT.NetId() and netTries < 10 then netTries = netTries + 1; AT.Safe("net", AT.NetJoin)
                    C_Timer.After(5, function() if AT.NetId() then announce() end end)
                end
            end)
        end)
        C_Timer.After(12, function()
            local db = AzerothTaxiDB
            if db.newestSeen and not versionNewer(db.newestSeen, AT.VERSION) then db.newestSeen = nil end   -- updated since
            for v in pairs(db.versionBy or {}) do if not versionNewer(v, AT.VERSION) then db.versionBy[v] = nil end end
            sayNewVersion()
            sendGuild("V", AT.VERSION)   -- tell the guild my version; a newer one answers with its own
        end)
        C_Timer.After(40, function() if AT.DeliverReports then AT.DeliverReports() end end)
        C_Timer.After(90, function() AT.Safe("invite", AT.HostInvite) end)
        -- the author's invite bar (launch time): shown until he closes it
        C_Timer.After(12, function()
            if AzerothTaxiDB.inviteBar ~= false and AT.IsDev() and AT.ToggleInviteBar then AT.Safe("invitebar", AT.ToggleInviteBar, true) end
        end)
        -- reports the author has not got yet: again every 15 minutes while you play (he may come online)
        C_Timer.NewTicker(900, function() AT.repSent = {}; if AT.DeliverReports then AT.DeliverReports() end end)
    elseif ev == "PLAYER_LOGOUT" then
        -- going away (logout, quit, reload): taxis and helpers tell the network, so maps drop them at once
        if AT.wasAnnounced then pcall(sendAll, "S", "O", "-", "O") end
        if AT.demo then AT.SetDemo(false) end   -- demo data is never saved
        AzerothTaxiDB.lastSession = AT.session
    elseif ev == "CHAT_MSG_ADDON" then
        if not isSecret(a1) and a1 == PREFIX and not isSecret(a3) and (a3 == "WHISPER" or a3 == "GUILD" or a3 == "CHANNEL") then
            local msg, sender = str(a2), str(a4)
            if msg and sender then onMessage(msg, sender, a3) end
        end
    elseif ev == "WHO_LIST_UPDATE" then
        whoResults()
    elseif ev == "PARTY_INVITE_REQUEST" then
        local r, inviter = AT.ride, str(a1)
        local fromTaxi = r and r.state == "accepted" and r.chosen and inviter and AT.SameLoose(inviter, r.chosen.name)
        local fromWarlock = ((AzerothTaxiDB.helperOn and AzerothTaxiDB.helperChosen) or AT.help.consent) and AT.help.invitedBy and inviter
            and AT.SameLoose(inviter, AT.help.invitedBy)
        local jf, fromJoin = AT.host.joinFrom, false
        if jf and inviter and GetTime() - jf.at < 120 and not IsInGroup() then
            for _, n in ipairs(jf.names) do if AT.SameLoose(inviter, n) then fromJoin = true end end
        end
        if fromTaxi then r.invited = true end
        if fromJoin then AT.host.joinFrom = nil end
        if (fromTaxi or fromWarlock or fromJoin) and AzerothTaxiDB.autoAccept then
            local accept = (C_PartyInfo and C_PartyInfo.AcceptInvite) or AcceptGroup
            if accept and pcall(accept) then
                C_Timer.After(0, function() pcall(StaticPopup_Hide, "PARTY_INVITE") end)
            end
        end
        AT.Refresh()
    elseif ev == "GROUP_ROSTER_UPDATE" or ev == "GROUP_LEFT" then
        onRoster()
    elseif ev == "TRADE_SHOW" then
        local who = AT.FullName("NPC")
        tradeWith, moneyBefore = nil, GetMoney()
        local r, pay = AT.ride, AT.payTo
        AT.Log("trade", "open", tostring(who), (r and r.state or "-") .. (pay and ", pay " .. pay.amount or ""))
        if pay and who and AT.Same(who, pay.name) then
            tradeWith = { side = pay.kind == "helper" and "payhelper" or "passenger", name = who, ride = r }
            fillTrade(pay.amount, "pay button")
        elseif r and r.chosen and who and AT.Same(who, r.chosen.name)
            and (r.state == "arrived" or r.state == "group" or r.state == "accepted") then
            tradeWith = { side = "passenger", name = who, ride = r }
            -- the driver opened the trade (or the player did, without the Pay button): fill in the fare
            -- a moment later, once the trade window is ready - the player only has to accept
            if r.state ~= "accepted" then fillTrade(r.chosen.price or 0, "driver opened") end
        elseif who and queueFind(who) then
            tradeWith = { side = "host", entry = queueFind(who) }
        elseif who and AT.help.warlock and AT.Same(who, AT.help.warlock) then
            tradeWith = { side = "helper", name = who }
        end
        AT.payTo = nil
    elseif ev == "TRADE_MONEY_CHANGED" then
        -- a passenger puts in far more than the fare: warn before the driver accepts. A big "tip" from a
        -- stranger can be bought gold - the one trade worth refusing.
        if tradeWith and tradeWith.side == "host" and tradeWith.entry and GetTargetTradeMoney then
            local got, fare = tonumber(GetTargetTradeMoney()) or 0, tradeWith.entry.price or 0
            if got > fare * 2 and got - fare >= 5000 and got > (tradeWith.warned or 0) then
                tradeWith.warned = got
                AT.Alert(AT.LF("Careful: %s put %s in the trade - the fare is %s.", AT.Short(tradeWith.entry.name), AT.Money(got),
                    AT.Money(fare)), { r = 1, g = 0.45, b = 0.2 }, SND_ALERT)
                AT.Say(AT.LF("|cffff7030Overpayment:|r %s offers %s for a %s ride. Large gifts from strangers can be bought gold - cancel the trade unless you know him.",
                    AT.Short(tradeWith.entry.name), AT.Money(got), AT.Money(fare)))
                AT.Log("trade", "overpaid", tradeWith.entry.name, got .. " for " .. fare)
            end
        end
    elseif ev == "UI_INFO_MESSAGE" then
        local text = str(a2) or str(a1)
        if tradeWith and text and ERR_TRADE_COMPLETE and text == ERR_TRADE_COMPLETE then
            local t, before = tradeWith, moneyBefore
            tradeWith = nil
            C_Timer.After(0.6, function()
                AT.Safe("trade", function()
                    local delta = GetMoney() - (before or GetMoney())
                    local db = AzerothTaxiDB
                    if t.side == "passenger" and delta < 0 and t.ride and t.ride.chosen then
                        if -delta ~= t.ride.chosen.price then
                            AT.Say(AT.LF("You paid %s - the agreed fare was %s.", AT.Money(-delta), AT.Money(t.ride.chosen.price)))
                        end
                        send(t.ride.chosen.name, "P", t.ride.id, -delta)
                        AT.TripDone(t.ride, -delta)
                    elseif t.side == "host" and delta > 0 then
                        recordFare(t.entry, delta)
                        if t.entry.kind ~= "portal" then queueRemove(t.entry) end
                    elseif t.side == "payhelper" and delta < 0 then
                        local o = db.owed[norm(t.name)]
                        if o then o.amount = math.max(0, o.amount + delta) end
                        db.helperPaid[#db.helperPaid + 1] = { t = time(), name = t.name, amount = -delta }
                        trim(db.helperPaid, 2000)
                        AT.session.helpersPaid = AT.session.helpersPaid + (-delta)
                    elseif t.side == "helper" and delta > 0 then
                        local st = AT.Station()
                        db.helps[#db.helps + 1] = { t = time(), warlock = t.name, amount = delta, stop = st and st.id or nil }
                        trim(db.helps, 2000)
                        AT.helpSession.earned = AT.helpSession.earned + delta
                        AT.Say(AT.LF("You earned %s helping %s.", AT.Money(delta), t.name))
                    end
                    AT.Refresh()
                end)
            end)
        end
    elseif ev == "TRADE_CLOSED" then
        C_Timer.After(1, function() tradeWith = nil end)
    elseif ev == "CONFIRM_SUMMON" then
        AT.Log("ride", "summon offered", AT.ride and AT.ride.chosen and AT.ride.chosen.name or "-")
        local r = AT.ride
        if r and r.state == "group" then r.summonUp = true; play(SND_FOUND); AT.Refresh() end
    elseif ev == "UNIT_SPELLCAST_CHANNEL_START" or ev == "UNIT_SPELLCAST_CHANNEL_STOP" then
        -- helper: the warlock opens the ritual, click the portal
        local unit, spellID = a1, a3
        if isSecret(unit) or isSecret(spellID) then return end   -- hidden by the game (instances, combat)
        if ev == "UNIT_SPELLCAST_CHANNEL_START" and unit == "player" and isRitual(spellID) and AT.HostKind() == "warlock" then
            -- my ritual: helpers click now
            for _, name in ipairs(AT.HelperNames()) do send(name, "HC", newId()) end
            local _, far = AT.ReadyHelpers()
            AT.Say(L["Ritual started: your helpers are told to click the portal."]
                .. (#far > 0 and (" |cffff8020" .. L["Too far"] .. ": " .. table.concat(far, ", ") .. "|r") or ""))
        end
        if AT.help.warlock and unit and unit ~= "player" and isRitual(spellID) and AT.Same(AT.FullName(unit), AT.help.warlock) then
            if ev == "UNIT_SPELLCAST_CHANNEL_START" then
                AT.HelperClickNow(AT.FullName(unit))
            else
                AT.help.clickAt = nil
            end
            AT.Refresh()
        end
    elseif ev == "UNIT_SPELLCAST_SUCCEEDED" and a1 == "player" and isRitual(a3) then
        AT.ritualShards = AT.Shards()
        AT.Log("ritual", "cast", "shards " .. AT.ritualShards, "helpers in group " .. AT.HelperCount())
        C_Timer.After(15, function()
            AT.Log("ritual", "after 15s", "shards " .. AT.Shards(), "used " .. ((AT.ritualShards or 0) - AT.Shards()))
        end)
    elseif ev == "UNIT_SPELLCAST_SUCCEEDED" then
        -- mage: a portal opened - the paid passengers to that capital go through it
        if a1 == "player" and AT.HostKind() == "mage" then
            for stopId, id in pairs(PORTALS) do
                if a3 == id then
                    for _, e in ipairs(AT.host.queue) do
                        if e.kind == "portal" and e.paid and not e.ported and e.stop == stopId then
                            e.ported = GetTime()
                            send(e.name, "PO", e.id)
                            local entry = e
                            C_Timer.After(75, function() if queueFind(entry.name, entry.id) then queueRemove(entry) end end)
                        end
                    end
                    stat("portalsOpened")
                    AT.Refresh()
                end
            end
        end
    elseif ev == "PLAYER_ENTERING_WORLD" or ev == "ZONE_CHANGED_NEW_AREA" and inInstance() then
        AT.CheckInstance()
        AT.Refresh()
    elseif ev == "ZONE_CHANGED_NEW_AREA" or ev == "ZONE_CHANGED" or ev == "ZONE_CHANGED_INDOORS" then
        -- passenger: through the portal into the capital
        local r = AT.ride
        if r and r.state == "portal" and zoneMap() == r.stop.map then
            rideEnd("paid", AT.LF("Welcome to %s!", r.stop.name))
            AT.Log("ride", "portal arrived", r.stop.id)
            if AzerothTaxiDB.autoLeave then
                C_Timer.After(2, function()
                    if IsInGroup() then local leave = (C_PartyInfo and C_PartyInfo.LeaveParty) or LeaveParty; if leave then pcall(leave) end end
                end)
            end
            AT.ClearRideLater(r)
        end
        if ev == "ZONE_CHANGED_NEW_AREA" then AT.CheckInstance() end
        AT.Refresh()
    else
        AT.Refresh()   -- bags (shards), out of combat (secure button)
    end
end

frame:SetScript("OnEvent", function(_, ev, ...)
    AT.Safe("event " .. ev, onEvent, ev, ...)
end)

-- once a second: arrivals, the bar's countdowns; every 5 minutes: our status to the guild
local tick = 0
C_Timer.NewTicker(1, function()
    AT.Safe("tick", function()
        tick = tick + 1
        local r = AT.ride
        if r and r.state == "group" and r.chosen and r.chosen.kind ~= "queue" then
            local unit = AT.UnitOf(r.chosen.name)
            if unit and near(unit) then
                r.state = "arrived"
                play(SND_FOUND)
                AT.Log("ride", "arrived", r.stop.id)
            end
        end
        for _, e in ipairs(AT.host.queue) do
            if e.inGroup and not e.arrived then
                local unit = AT.UnitOf(e.name)
                if unit and near(unit) then e.arrived = true end
            end
        end
        for id, w in pairs(AT.host.wanted) do
            if GetTime() - w.at > C.WANTED_FOR then AT.host.wanted[id] = nil end
        end
        if AT.help.clickAt and GetTime() - AT.help.clickAt > 12 then AT.help.clickAt = nil end
        if tick % 2 == 0 then watchHelpers() end
        if AT.sim and GetTime() - (AT.sim.lastAction or GetTime()) > 300 then
            AT.SimStop(true)
            AT.Say("|cffff80ff[SIM]|r " .. L["No step for 5 minutes: simulation ended."] .. " |cff66ff44" .. L["Back to normal use: everything is real again."] .. "|r")
        end
        while AT.host.toRate[1] and GetTime() - AT.host.toRate[1].t > 120 do table.remove(AT.host.toRate, 1) end
        if AT.help.request and GetTime() - AT.help.request.t > 120 then AT.help.request = nil end
        for id, cs in pairs(AT.CustomStops) do
            local h = AT.hosts[norm(cs.host) or ""]
            if cs.mine then AT.CustomStops[id] = nil
            elseif not h or h.stop ~= id or GetTime() - h.seen > C.HOST_STALE then AT.CustomStops[id] = nil end
        end
        -- my own custom stop while I host it: on my map and in my list too (others get it from my status)
        if AzerothTaxiDB.taxiOn and (AT.HostKind() == "warlock" or AT.HostKind() == "mage") then
            local st = AT.Station()
            if st and st.kind == "custom" then
                local c = {}
                for k, v in pairs(st) do c[k] = v end
                c.mine, c.seen = true, GetTime()
                AT.CustomStops[st.id] = c
            end
        end
        if r and r.state == "failed" and r.endedAt and GetTime() - r.endedAt > 20 then AT.ride = nil end
        if not AT.ride and AT.barAutoOpened then AT.BarBackAfterAction() end
        -- status heartbeat: taxis every 2 minutes (they vanish from maps soon after they go), helpers every 5
        if AzerothTaxiDB and (tick % 300 == 0 or (tick % 120 == 0 and (AT.MyStatus()) ~= "H" and (AT.MyStatus()) ~= "O")) then announce() end
        AT.Refresh()
    end)
end)

-- The game's "No player named ... is currently playing" for our own hidden whispers stays out of chat
do
    local pattern
    local function filter(_, _, text)
        if type(text) ~= "string" or isSecret(text) then return false end
        if not pattern and type(ERR_CHAT_PLAYER_NOT_FOUND_S) == "string" then
            local escaped = string.gsub(ERR_CHAT_PLAYER_NOT_FOUND_S, "([%(%)%.%+%-%*%?%[%]%^%$])", "%%%1")
            pattern = "^" .. (string.gsub(escaped, "%%s", "(.+)")) .. "$"
        end
        local name = pattern and string.match(text, pattern)
        if name and AT.Unreachable then AT.Unreachable(name) end   -- offline or the other faction: off the map
        local at = name and AT.sentTo[norm(name)]
        return at ~= nil and GetTime() - at < 15
    end
    if ChatFrame_AddMessageEventFilter then ChatFrame_AddMessageEventFilter("CHAT_MSG_SYSTEM", filter) end
end

-- ---------------------------------------------------------------------------
-- test helpers

-- Ask one player directly (test mode, or a friend you know runs a taxi)
function AT.AskDirect(name, stopId)
    local stop = AT.StopById[stopId or "org"] or AT.Stops[1]
    if AT.RideActive() then AT.CancelRide(true) end
    local r = { id = newId(), stop = stop, state = "search", at = GetTime(), users = 0, offers = {}, tried = {}, outdated = 0 }
    r.burst = newBurst({ "Q", r.id, stop.id, UnitLevel("player") or 0, 0, paxFields() })
    burstAdd(r.burst, name)
    r.fromBook = 1
    AT.ride = r
    pump(r.burst)
    C_Timer.After(C.SEARCH_TIMEOUT, function() if AT.ride == r and r.state == "search" then AT.NoTaxi(r) end end)
    AT.Refresh()
end

-- Warlock, test mode: mark the next passenger as summoned without a ritual
function AT.TestDone()
    local e = AT.NextPassenger()
    if not e then AT.Say(L["No passenger in the group yet."]); return end
    e.arrived = true
    send(e.name, "D", e.id)
    AT.Refresh()
end

-- ---------------------------------------------------------------------------
-- slash commands

-- ===========================================================================
-- /taxi sim: guided scenarios with invented players. The developer sees every screen of a role - the real bar,
-- popups, alerts in the middle of the screen, chat - one step at a time, and is told what to click.
-- Nothing is sent to anyone (send() and invite() skip the invented names), nothing is saved.
local SIMC = "|cffff80ff"
local FAKE = { "Gromlok-Sim", "Helpy-Sim", "Bran-Sim", "Cleric-Sim", "Arca-Sim" }

local function simLog(kind, text)
    local sm = AT.sim
    if not sm then return end
    sm.log[#sm.log + 1] = { kind = kind, text = text, step = sm.i }
    while #sm.log > 80 do table.remove(sm.log, 1) end
end
AT.SimLog = simLog

local function simRide(stopId, kind)
    return { id = newId(), sim = true, stop = AT.GetStop(stopId), state = "search", at = GetTime(), users = 0, offers = {},
             tried = {}, outdated = 0, from = "?", how = kind == "portal" and "mage" or "warlock", burst = newBurst({}) }
end

local function fakePopup(which, text, data)
    simLog("popup", (string.gsub(text, "\n+", " ")))
    if StaticPopup_Show then StaticPopup_Show(which, text, nil, data) end
end

if StaticPopupDialogs then
    -- stands in for the game's own summon window (CONFIRM_SUMMON), which an addon cannot open
    StaticPopupDialogs["AZEROTHTAXI_SIM_SUMMON"] = {
        text = "%s", button1 = ACCEPT or "Accept", button2 = DECLINE or "Decline",
        OnAccept = function() AT.SimEvent("summon") end,
        OnCancel = function() AT.SimEvent("summon") end,
        OnHide = function() if AT.sim and AT.sim.waiting == "summon" then C_Timer.After(0.2, function() AT.SimEvent("summon") end) end end,
        timeout = 0, whileDead = true, hideOnEscape = true, preferredIndex = 3,
    }
end

local function helperPopup()
    fakePopup("AZEROTHTAXI_HELPER", "Azeroth Taxi\n\n|cffffffffHelpy|r (Rogue 32) " .. L["wants to be your HELPER"] .. "\n"
        .. "|cff999999(" .. L["clicks your summoning portal - not a passenger"] .. ")|r\n\n" .. L["Invite to your group?"],
        { name = "Helpy-Sim", id = newId() })
end

-- Each scenario: steps of { title, happens, todo?, see = {...}, fn?, wait? }.
-- wait = "pay" | "rate" | "ratepax" | "help" | "popup" | "summon": the step ends when the player does it.
local SCEN = {}
local ORDER = {}
local function scenario(key, role, title, desc, steps)
    SCEN[key] = { key = key, role = role, title = title, desc = desc, steps = steps }
    ORDER[#ORDER + 1] = key
end

scenario("passenger", "passenger", "Passenger: summon to a dungeon",
    "Search, the best offer, the group, the summon window, paying and rating.", {
    { title = L["Pick a place"], happens = "You opened /taxi, picked Wailing Caverns and clicked Summon me. The addon asks every taxi it knows.",
      see = { "Bar: 'Azeroth Taxi to Wailing Caverns'", "'Searching... asked 0 of 0 warlocks' and a filling progress bar", "Button: Stop" },
      fn = function(sm) sm.r = simRide("wc"); AT.ride = sm.r end },
    { title = L["Offers come in"], happens = "Two warlocks answered with their price.",
      see = { "Bar: 'Offers: 2 - picking the best taxi...'" },
      fn = function(sm) local r = sm.r; r.burst.sent, r.users, r.state = 6, 2, "offers"
        r.offers = { { name = "Gromlok-Sim", price = 6000 }, { name = "Bran-Sim", price = 8000 } } end },
    { title = L["The best taxi is chosen"], happens = "The cheapest taxi with both helpers wins. Its warlock invites you; the addon accepts the invite for you.",
      see = { "Bar: 'Gromlok * 4.8 (21) - 60s - helpers 2/2'", "'Invite sent - joining the taxi...'", "Button: Cancel" },
      fn = function(sm) local r = sm.r; r.state, r.invited = "accepted", true
        r.chosen = { name = "Gromlok-Sim", price = 6000, kind = "summon", helpers = 2, rating = 4.8, ratings = 21 } end },
    { title = L["In the warlock's group"], happens = "You are in Gromlok's group. He casts Ritual of Summoning, his helpers click the portal.",
      see = { "Bar: 'Summon incoming to Wailing Caverns'", "'In Gromlok's group - the ritual starts soon'" },
      fn = function(sm) sm.r.state = "group" end },
    { title = L["The summon window"], happens = "The game asks whether you accept the summon. (In the game this is Blizzard's own window; here a stand-in.)",
      todo = "Click Accept in the window.", wait = "summon",
      see = { "A window: 'Gromlok-Sim wants to summon you to Wailing Caverns'", "The bar glows: 'Accept the summon now'", "A sound" },
      fn = function(sm) sm.r.summonUp = true; play(SND_FOUND)
        fakePopup("AZEROTHTAXI_SIM_SUMMON", "|cffff80ff(sim)|r Gromlok-Sim " .. L["wants to summon you to"] .. " Wailing Caverns.") end },
    { title = L["You arrived - pay"], happens = "You stand next to the warlock. In the game a click on Pay opens the trade and shows the fare: you put in 60s.",
      todo = "Click Pay 60s on the bar.", wait = "pay",
      see = { "The bar glows: 'Arrived: Wailing Caverns'", "'Fare: 60s to Gromlok-Sim'", "Button: Pay 60s" },
      fn = function(sm) sm.r.summonUp = nil; sm.r.state = "arrived"; play(SND_FOUND) end },
    { title = L["Rate the driver"], happens = "Paid. Both sides can rate each other once per ride.",
      todo = "Click the stars on the bar (1 to 5).", wait = "rate",
      see = { "Bar: 'Paid 60s. Rate the ride:' with 5 stars", "Button: Close" } },
})

scenario("portal", "mage", "Traveller: mage portal",
    "A mage near you, pay first, then the portal opens.", {
    { title = L["Pick a capital"], happens = "You stand in Orgrimmar and picked Undercity: the addon asks the mages near you (only they count).",
      see = { "Bar: 'Azeroth Taxi to Undercity'", "'Searching... mages'" },
      fn = function(sm) sm.r = simRide("uc", "portal"); AT.ride = sm.r end },
    { title = L["A mage offers a portal"], happens = "Arca answered and invites you to her group.",
      see = { "Bar: 'Arca * 4.9 (12) - 50s - portal'", "'Invite sent - joining the taxi...'" },
      fn = function(sm) local r = sm.r; r.state, r.invited = "accepted", true
        r.chosen = { name = "Arca-Sim", price = 5000, kind = "portal", helpers = 0, rating = 4.9, ratings = 12 } end },
    { title = L["Walk to the mage"], happens = "You are in her group; she is marked on your map.",
      see = { "Bar (blue): 'Portal to Undercity'", "'Walk to Arca-Sim - in your group, see the map'" },
      fn = function(sm) sm.r.state = "group" end },
    { title = L["Pay first"], happens = "Next to the mage you pay first; then she opens the portal.",
      todo = "Click Pay 50s on the bar.", wait = "pay",
      see = { "The bar glows: 'Pay first, then the portal opens: 50s to Arca-Sim'", "Button: Pay 50s" },
      fn = function(sm) sm.r.state = "arrived"; play(SND_FOUND) end },
    { title = L["The portal is open"], happens = "Arca cast Portal: Undercity. You click the portal and land in Undercity.",
      see = { "The bar glows: 'The portal is open - click it!'", "A sound" },
      fn = function(sm) sm.r.state, sm.r.portalUp = "portal", true; play(SND_ALERT) end },
    { title = L["Rate the mage"], happens = "You are in Undercity.", todo = "Click the stars on the bar.", wait = "rate",
      see = { "Bar: 'Welcome to Undercity!' with 5 stars" },
      fn = function(sm) sm.r.state, sm.r.msg = "paid", L["Welcome to"] .. " Undercity! " .. L["Rate the mage:"] end },
})

scenario("notaxi", "passenger", "Passenger: no taxi there",
    "Nobody hosts at the stop: warlocks are told someone waits.", {
    { title = L["Pick a place"], happens = "You picked Scholomance. Nobody hosts there now.",
      see = { "Bar: 'Azeroth Taxi to Scholomance', searching" },
      fn = function(sm) sm.r = simRide("scho"); if not sm.r.stop then sm.r = simRide("wc") end; AT.ride = sm.r end },
    { title = L["No taxi found"], happens = "After the search time: no offer. Warlocks you met before get a quiet 'someone waits at Scholomance'.",
      see = { "Bar: 'No taxi at Scholomance now. 3 warlocks were told you wait.'", "Button: Retry", "On the map the stop shows passengers waiting (orange)" },
      fn = function(sm) sm.r.state = "failed"
        sm.r.msg = "No taxi at " .. sm.r.stop.name .. " now. 3 warlocks were told you wait." end },
})

scenario("warlock", "warlock", "Warlock: host a summon",
    "Checklist, helpers in a popup, a passenger, the ritual, the pay and rating.", {
    { title = L["The checklist"], happens = "Before you host, the Host tab (green portal icon on the right) shows a checklist. Every line must be green before Start. Without two helpers near you Start stays locked.",
      todo = nil,
      see = { "Host tab: 'Two helpers near you' yellow or red", "Start greyed out", "(Look, then come back here with the gear icon)" } },
    { title = L["Find helpers"], happens = "You clicked Find helpers: everyone in the zone with the addon gets your request.",
      see = { "Chat: 'Asking for helpers in Orgrimmar...'" },
      fn = function() AT.Say(L["Asking for helpers in"] .. " Orgrimmar. " .. L["Everyone here with Azeroth Taxi gets your request."]) end },
    { title = L["A helper offers - you decide"], happens = "Helpy answered. You see clearly it is a HELPER, with class and level, not a passenger.",
      todo = "Click Invite helper (or No) in the window.", wait = "popup",
      see = { "Window: 'Helpy (Rogue 32) wants to be your HELPER'", "Chat: 'Helpy (Rogue 32) offers to help with your summons.'", "A soft sound" },
      fn = function() AT.Say("|cffffffffHelpy|r (Rogue 32) " .. L["offers to help with your summons."]); play(SND_HELP); helperPopup() end },
    { title = L["Two helpers next to you"], happens = "Helpy and Bran stand next to you: the helpers line turns green and you click Start.",
      see = { "Chat: 'Taxi on at Orgrimmar.'", "Bar: 'Taxi Orgrimmar - 60s', 'helpers near 2/2'" },
      fn = function() AT.Say(L["Taxi |cff66ff44on|r at Orgrimmar."]) end },
    { title = L["A passenger"], happens = "Cleric accepted your offer; the addon invited him. Your helpers get 'Get ready'.",
      see = { "Chat: 'Passenger: Cleric-Sim (60s).'", "Host tab: Cleric in the queue", "In the game: a button 'Summon Cleric' above the bar" },
      fn = function() AT.host.queue[#AT.host.queue + 1] = { sim = true, name = "Cleric-Sim", id = newId(), stop = "org", price = 6000,
          at = GetTime(), kind = "summon", inGroup = true, invitedAt = GetTime() }
        play(SND_FOUND); AT.Say("Passenger: |cffffffffCleric-Sim|r (" .. AT.Money(6000) .. ").") end },
    { title = L["The ritual"], happens = "You clicked Summon Cleric (Ritual of Summoning). Your helpers get CLICK NOW in the middle of their screen.",
      see = { "Chat: 'Ritual started: your helpers are told to click the portal.'" },
      fn = function() AT.Say(L["Ritual started: your helpers are told to click the portal."]) end },
    { title = L["Paid - rate the passenger"], happens = "Cleric arrived and paid by trade. Rate him.",
      todo = "Click the stars on the bar (or Skip rating).", wait = "ratepax",
      see = { "Chat: 'Cleric-Sim paid 60s.'", "Bar: 'Rate passenger Cleric - or skip'" },
      fn = function()
        for i = #AT.host.queue, 1, -1 do if AT.host.queue[i].sim then table.remove(AT.host.queue, i) end end
        table.insert(AT.host.toRate, { name = "Cleric-Sim", id = newId(), t = GetTime(), sim = true })
        play(SND_FOUND); AT.Say("|cffffffffCleric-Sim|r paid " .. AT.Money(6000) .. ".") end },
    { title = L["Advertise (optional)"], happens = "While hosting you can post an ad in the Services channel: one of 50 random texts, some with the city of your last ride. The addon never posts it - you do.",
      todo = "Click Advertise under the bar.", wait = "ad",
      see = { "Button 'Advertise' under the bar", "Chat: the ad that goes into your chat box (in the game: Enter posts it in Services, Esc drops it)", "In the game the button then counts down 2:00" },
      fn = function(sm) sm.host, sm.adDest = "warlock", "Orgrimmar" end },
})

scenario("warlockbad", "warlock", "Warlock: when things go wrong",
    "A helper walks away, you say No to a helper, you enter a dungeon.", {
    { title = L["A helper walks away"], happens = "Bran went 120 yards off. He cannot click your portal from there.",
      see = { "Chat (orange): 'Helper Bran is too far to click your portal (120 yd away).'", "Bar: 'helpers near 1/2 (1 too far)'", "On the maps you show as needs helpers (yellow)" },
      fn = function() AT.Say("|cffff8020" .. L["Helper"] .. " Bran " .. L["is too far to click your portal"] .. " (120 yd " .. L["away"] .. ").|r") end },
    { title = L["A helper you do not want"], happens = "Someone offers to help.", todo = "Click No this time.", wait = "popup",
      see = { "Window: 'Helpy (Rogue 32) wants to be your HELPER'", "After No - chat: '(sim) Helpy is told you do not need a helper now.'", "Then the next step starts by itself" },
      fn = function() AT.Say("|cffffffffHelpy|r (Rogue 32) " .. L["offers to help with your summons."]); play(SND_HELP); helperPopup() end },
    { title = L["Into a dungeon"], happens = "You walked into a dungeon with the taxi on. It switches off by itself; waiting passengers are told.",
      see = { "Middle of the screen (orange): 'You entered a dungeon: your taxi is OFF. Turn it on again outside, in the Host tab.'" },
      fn = function() AT.Alert(L["You entered a dungeon: your taxi is OFF."] .. " " .. L["Turn it on again outside, in the Host tab."],
          { r = 1, g = 0.5, b = 0.2 }, SND_HELP) end },
})

scenario("helper", "helper", "Helper: help a warlock",
    "A request on the bar, Get ready, CLICK NOW, stay close.", {
    { title = L["A warlock asks for help"], happens = "Gromlok near you needs a helper. Your Helper is off, so you are asked.",
      todo = "Click Help on the bar.", wait = "help",
      see = { "Chat: 'Gromlok needs a helper at Orgrimmar (+...s per summon). Click Help...'", "Bar with buttons Help and No", "A soft sound" },
      fn = function()
        AT.help.request = { from = "Gromlok-Sim", id = newId(), stop = "Orgrimmar", t = GetTime() }
        local _, _, helper = AT.SplitSummon(AT.SummonDefault())
        AT.Say("|cffffffffGromlok|r " .. L["needs a helper at"] .. " Orgrimmar (+" .. AT.Money(helper) .. " " .. L["per summon"] .. "). "
            .. L["Click Help on your Azeroth Taxi bar."])
        play(SND_HELP) end },
    { title = L["The warlock invited you"], happens = "Gromlok clicked Invite helper; the invite was accepted for you.",
      see = { "Chat: 'You help Gromlok-Sim. Go to the warlock and wait...'", "Bar: helping Gromlok" },
      fn = function() AT.help.warlock, AT.help.since = "Gromlok-Sim", GetTime()
        AT.Say(L["You help"] .. " Gromlok-Sim. " .. L["Go to the warlock and wait: the bar tells you when to click the portal."]) end },
    { title = L["Get ready"], happens = "A passenger joined the group. The summon comes soon.",
      see = { "Middle of the screen (blue): 'Get ready: a passenger is in the group...'", "The same line in chat" },
      fn = function() AT.help.readyAt = GetTime()
        AT.Alert(L["Get ready"] .. ": " .. L["a passenger is in the group, the summon comes soon. Stay next to"] .. " Gromlok.",
          { r = 0.4, g = 0.85, b = 1 }, SND_HELP) end },
    { title = L["CLICK THE PORTAL"], happens = "Gromlok started the ritual. In the game you right-click the summoning portal now.",
      see = { "Middle of the screen (green): '>> CLICK THE SUMMONING PORTAL NOW <<'", "The bar glows", "Raid warning sound" },
      fn = function() AT.help.clickAt = nil; AT.HelperClickNow("Gromlok-Sim") end },
    { title = L["Too far"], happens = "You walked off between two summons.",
      see = { "Middle of the screen (orange): 'Stay near Gromlok: you are too far to click his portal (120 yd away).'" },
      fn = function() AT.Alert(L["Stay near"] .. " Gromlok: " .. L["you are too far to click his portal"] .. " (120 yd " .. L["away"] .. ").",
          { r = 1, g = 0.5, b = 0.2 }, SND_HELP) end },
})

scenario("mage", "mage", "Mage: host portals",
    "A traveller near you, paid first, you open the portal.", {
    { title = L["A traveller"], happens = "Cleric near you accepted your portal offer; the addon invited him.",
      see = { "Chat: 'Passenger: Cleric-Sim (50s).'", "Host tab: Cleric in the queue" },
      fn = function() AT.host.queue[#AT.host.queue + 1] = { sim = true, name = "Cleric-Sim", id = newId(), stop = "uc", price = 5000,
          at = GetTime(), kind = "portal", inGroup = true, invitedAt = GetTime() }
        play(SND_FOUND); AT.Say("Passenger: |cffffffffCleric-Sim|r (" .. AT.Money(5000) .. ").") end },
    { title = L["He paid"], happens = "He walked to you and paid by trade - before the portal.",
      see = { "Chat: 'Cleric-Sim paid 50s - open Portal: Undercity.'", "In the game: a button 'Portal: Undercity' above the bar" },
      fn = function() for _, e in ipairs(AT.host.queue) do if e.sim then e.paid = true end end
        play(SND_FOUND); AT.Say("|cffffffffCleric-Sim|r paid " .. AT.Money(5000) .. " - open Portal: Undercity.") end },
    { title = L["The portal"], happens = "You cast the portal; he is told it is open, goes through and leaves your group.",
      see = { "The queue is empty again" },
      fn = function() for i = #AT.host.queue, 1, -1 do if AT.host.queue[i].sim then table.remove(AT.host.queue, i) end end end },
    { title = L["Advertise (optional)"], happens = "While hosting you can post an ad in the Services channel: one of 50 random texts, some with the city of your last ride. The addon never posts it - you do.",
      todo = "Click Advertise under the bar.", wait = "ad",
      see = { "Button 'Advertise' under the bar", "Chat: the ad that goes into your chat box (in the game: Enter posts it in Services, Esc drops it)", "In the game the button then counts down 2:00" },
      fn = function(sm) sm.host, sm.adDest = "mage", "Undercity" end },
})

AT.SimScenarios = function()
    local list = {}
    for _, k in ipairs(ORDER) do list[#list + 1] = SCEN[k] end
    return list
end

function AT.SimStop(quiet)
    local sm = AT.sim
    if not sm then return end
    AT.sim = nil
    if AT.ride and AT.ride.sim then AT.ride = nil end
    for i = #AT.host.queue, 1, -1 do if AT.host.queue[i].sim then table.remove(AT.host.queue, i) end end
    for i = #AT.host.toRate, 1, -1 do if AT.host.toRate[i].sim then table.remove(AT.host.toRate, i) end end
    for k, h in pairs(AT.host.helpers) do if sm.fake[string.lower(h.name or "")] then AT.host.helpers[k] = nil end end
    if AT.help.warlock and sm.fake[string.lower(AT.help.warlock)] then AT.help.warlock, AT.help.invitedBy, AT.help.consent, AT.help.clickAt, AT.help.readyAt = nil, nil, nil, nil, nil end
    if AT.help.request and sm.fake[string.lower(AT.help.request.from)] then AT.help.request = nil end
    if StaticPopup_Hide then pcall(StaticPopup_Hide, "AZEROTHTAXI_HELPER"); pcall(StaticPopup_Hide, "AZEROTHTAXI_SIM_SUMMON") end
    AT.lastSim = { key = sm.key, done = sm.done }
    if not quiet then AT.Say(SIMC .. "[SIM]|r " .. L["Simulation ended."] .. " |cff66ff44" .. L["Back to normal use: everything is real again."] .. "|r") end
    AT.Refresh()
end

-- enter step i: run it, log what the bar shows
local function simEnter(i)
    local sm = AT.sim
    if not sm then return end
    local sc = SCEN[sm.key]
    local st = sc.steps[i]
    if not st then sm.done = true; AT.SimStop(); return end
    sm.i, sm.waiting, sm.lastAction = i, st.wait, GetTime()
    AT.Say(SIMC .. "[SIM " .. i .. "/" .. #sc.steps .. "]|r " .. st.title)
    if st.fn then AT.Safe("sim", st.fn, sm) end
    AT.Refresh()
    if AT.BarText then
        local t, s = AT.BarText()
        if t then simLog("bar", t .. (s and s ~= "" and ("  |  " .. s) or "")) end
    end
    AT.Refresh()
end

function AT.SimStart(key)
    if not SCEN[key] then return end
    if AT.RideActive() and not (AT.ride and AT.ride.sim) then AT.Say(L["Finish your real ride first."]); return end
    AT.SimStop(true)
    local fake = {}
    for _, n in ipairs(FAKE) do fake[string.lower(n)] = true end
    AT.sim = { key = key, fake = fake, log = {}, i = 0 }
    AT.Say(SIMC .. "[SIM]|r " .. SCEN[key].title .. " - " .. L["invented players, nothing is sent or saved."])
    simEnter(1)
end

-- Next: only when the step does not wait for the player (Skip passes over a wait)
function AT.SimNext(skip)
    local sm = AT.sim
    if not sm then return end
    if sm.waiting and not skip then return end
    if StaticPopup_Hide then pcall(StaticPopup_Hide, "AZEROTHTAXI_HELPER"); pcall(StaticPopup_Hide, "AZEROTHTAXI_SIM_SUMMON") end
    simEnter(sm.i + 1)
end

-- the player did what the step waits for: done, and on to the next step a moment later
function AT.SimEvent(what)
    local sm = AT.sim
    if not (sm and sm.waiting == what) then return false end
    sm.waiting = nil
    simLog("you", L["You did it"] .. ": " .. what)
    local i = sm.i
    C_Timer.After(1.2, function() if AT.sim == sm and sm.i == i then simEnter(i + 1) end end)
    AT.Refresh()
    return true
end

-- the sim's own Pay, ratings and Help: no trade, no whisper, no history
function AT.SimPay()
    local r = AT.ride
    if not (r and r.sim and AT.sim) then return false end
    AT.Say(SIMC .. "(sim)|r " .. L["The trade opens - put in"] .. " " .. AT.Money(r.chosen.price) .. " " .. L["and click Trade."])
    if r.chosen.kind ~= "portal" then r.state, r.msg = "paid", L["Paid"] .. " " .. AT.Money(r.chosen.price) .. ". " .. L["Rate the ride:"] end
    AT.SimEvent("pay")
    return true
end
function AT.SimRate(stars)
    local r = AT.ride
    if not (r and r.sim and AT.sim) then return false end
    AT.Say(SIMC .. "(sim)|r " .. L["You rated"] .. " " .. AT.Short(r.chosen.name) .. " " .. string.rep("*", stars) .. ".")
    AT.SimEvent("rate")
    return true
end
function AT.SimRatePassenger(stars)
    local x = AT.host.toRate[1]
    if not (x and x.sim and AT.sim) then return false end
    table.remove(AT.host.toRate, 1)
    AT.Say(SIMC .. "(sim)|r " .. (stars and (L["You rated"] .. " Cleric " .. string.rep("*", stars) .. ".") or L["Rating skipped."]))
    AT.SimEvent("ratepax")
    return true
end

-- One way back from every kind of pretend: the simulation, test mode, demo data
function AT.BackToNormal()
    local db = AzerothTaxiDB
    local was = AT.sim or db.testMode or AT.demo or AT.fakeHelpers
    if AT.sim then AT.SimStop(true) end
    db.testMode = false
    AT.fakeHelpers = nil
    if AT.demo then AT.SetDemo(false) end
    AT.Say("|cff66ff44" .. L["Back to normal use"] .. "|r: " .. (was and L["simulation, test mode and demo data are off. Everything is real again."]
        or L["nothing to switch off, everything is real."]))
    AT.Refresh()
end

-- a real action while a simulation runs: the simulation ends first, and the player is told
function AT.EndSimForReal()
    if not AT.sim then return end
    AT.SimStop(true)
    AT.Say("|cffff80ff[SIM]|r " .. L["Simulation ended."] .. " |cff66ff44" .. L["Back to normal use: everything is real again."] .. "|r")
end

function AT.Sim(what)
    if what == "stop" then AT.SimStop(); return end
    if what == "next" then AT.SimNext(); return end
    if not what and AT.ShowSimulator then AT.ShowSimulator(); return end
    if what and SCEN[what] then
        AT.SimStart(what)
        if AT.ShowSimulator then AT.ShowSimulator() end
        return
    end
    AT.Say("/taxi sim " .. table.concat(ORDER, " | ") .. " | next | stop")
end

SLASH_AZEROTHTAXI1, SLASH_AZEROTHTAXI2 = "/taxi", "/azerothtaxi"
SlashCmdList.AZEROTHTAXI = function(input)
    AT.Safe("slash", function()
        local cmd, rest = string.match(input or "", "^%s*(%S*)%s*(.-)%s*$")
        cmd = string.lower(cmd or "")
        local db = AzerothTaxiDB
        if cmd == "" then
            if AT.ToggleWindow then AT.ToggleWindow() end
        elseif cmd == "on" then AT.SetTaxi(true)
        elseif cmd == "off" then AT.SetTaxi(false); AT.SetHelper(false)
        elseif cmd == "helper" then AT.SetHelper(not db.helperOn)
        elseif cmd == "price" then
            local g, s = string.match(rest, "(%d+)g"), string.match(rest, "(%d+)s")
            local plain = tonumber(rest)
            local copper = plain and plain * 100 or ((tonumber(g) or 0) * 10000 + (tonumber(s) or 0) * 100)
            if AT.HostKind() == "mage" then
                AT.SetPortalPrice(copper)
                AT.Say(AT.LF("Your portal price: %s.", AT.Money(AT.MyPortalPrice(), L["free"])))
            else
                AT.SetPrice(copper)
                AT.Say(AT.LF("Your price: %s.", AT.Money(AT.MyPrice(), L["free"])))
            end
        elseif cmd == "cancel" then AT.CancelRide()
        elseif (cmd == "test" or cmd == "demo" or cmd == "done" or cmd == "ask" or cmd == "sim") and not db.devTab then
            AT.Say(L["Unknown command. /taxi help for the list."])
        elseif cmd == "test" and not C.DEV_BUILD then
            AT.Say(L["Test mode is only in development builds."])
        elseif cmd == "test" and (rest == "mage" or rest == "warlock") then
            db.testMode, db.testHost = true, rest
            AT.Say("Test mode on, hosting as a " .. rest .. ".")
            AT.Refresh()
        elseif cmd == "test" and rest == "helpers" then
            AT.SetFakeHelpers(not AT.fakeHelpers)
        elseif cmd == "test" then
            db.testMode = not db.testMode
            AT.Say("Test mode " .. (db.testMode and "|cff66ff44on|r: any class can run a taxi or help, no shards or stop needed, searches ask every warlock of the realm." or "|cffff6666off|r."))
            AT.Refresh()
        elseif cmd == "ask" and rest ~= "" then
            local name, stop = string.match(rest, "^(.-)%s+(%S+)$")
            if not (stop and AT.StopById[stop]) then name, stop = rest, nil end
            AT.AskDirect(name, stop)
        elseif cmd == "done" then AT.TestDone()
        elseif cmd == "demo" then AT.SetDemo(not AT.demo)
        elseif cmd == "sim" then AT.Sim(rest ~= "" and rest or nil)
        elseif cmd == "normal" then AT.BackToNormal()
        elseif cmd == "tour" then if AT.ShowTour then AT.ShowTour() end
        elseif cmd == "news" or cmd == "new" then if AT.ShowWhatsNew then AT.ShowWhatsNew(nil) end
        elseif cmd == "welcome" then if AT.ShowWelcome then AT.ShowWelcome() end
        elseif cmd == "tutorial" then if AT.ShowTutorial then AT.ShowTutorial() end
        elseif cmd == "map" then if AT.ShowTab then AT.ShowTab("map") end
        elseif cmd == "stats" then if AT.ShowTab then AT.ShowTab("earnings") end
        elseif cmd == "adchannel" then
            db.adChannel = rest ~= "" and rest or nil
            AT.Say(AT.LF("Channel for your ads: |cffffd100%s|r", AT.ServicesName()) .. (db.adChannel and "" or (" " .. L["(the game's own)"])) .. ".")
        elseif cmd == "link" then if AT.LinkCommand then AT.LinkCommand(rest) else AT.Say(L["TaxiLink is not in this build."]) end
        elseif cmd == "devpanel" and db.devTab then if AT.ShowDevPanel then AT.ShowDevPanel() end
        elseif cmd == "dev" and not C.DEV_BUILD and not AT.IsDev() and not db.devTab then
            AT.Say(L["Unknown command. /taxi help for the list."])
        elseif cmd == "dev" then
            -- developer mode: the Addon tab, test mode, demo data, the [test] marks - only for the author
            -- (or a development build); everyone else gets "unknown command"
            db.devTab = not db.devTab
            if not db.devTab then
                db.testMode = false
                AT.fakeHelpers = nil
                if AT.demo then AT.SetDemo(false) end
                if AT.sim then AT.SimStop(true) end
            end
            AT.Say("Developer mode " .. (db.devTab and "|cff66ff44on|r: the developer tab (gear) is open. /taxi dev again turns it off." or "|cffff6666off|r."))
            AT.Refresh()
            if AT.ShowDevPanel then AT.ShowDevPanel(db.devTab and true or false) end
        elseif cmd == "errors" then
            local n = #(db.errors or {})
            if rest == "clear" then db.errors, db.errorsNew = {}, 0; AT.Say(L["Error log cleared."])
            else
                AT.Say(AT.LF("%s error(s) logged. They are saved at /reload or logout. /taxi errors clear empties the log.", n))
                for i = math.max(1, n - 4), n do
                    local e = db.errors[i]
                    print("  " .. e.first .. " x" .. (e.count or 1) .. ": " .. string.sub(e.msg, 1, 120))
                end
            end
        elseif cmd == "options" then if AT.OpenOptions then AT.OpenOptions() end
        elseif cmd == "bug" or cmd == "report" or cmd == "feedback" then if AT.OpenOptions then AT.OpenOptions("bug") end
        elseif cmd == "pitch" then AT.Pitch(rest)
        elseif cmd == "invitebar" and AT.IsDev() then if AT.ToggleInviteBar then AT.ToggleInviteBar() end
        elseif cmd == "oncall" then AT.GoOnCall()
        elseif cmd == "queue" and AT.QueueCommand then AT.QueueCommand(rest)
        elseif cmd == "calls" and AT.ReqCommand then AT.ReqCommand(rest)
        elseif cmd == "request" and AT.ShowRequestPopup then AT.ShowRequestPopup(rest ~= "" and rest or (AT.ride and AT.ride.stop and AT.ride.stop.id))
        elseif cmd == "reset" then
            db.barPos, db.miniPos = nil, nil
            if AT.PlaceBar then AT.PlaceBar() end
            AT.Say(L["Bar position reset."])
        else
            AT.Say(L["commands:"])
            print("  |cffffd100/taxi|r - " .. L["open Azeroth Taxi"])
            print("  |cffffd100/taxi map|r, |cffffd100/taxi stats|r - " .. L["the map, your statistics"])
            print("  |cffffd100/taxi on|r, |cffffd100/taxi off|r - " .. L["warlock or mage: start / stop hosting"])
            print("  |cffffd100/taxi helper|r - " .. L["become a helper, or stop helping"])
            print("  |cffffd100/taxi price 60s|r - " .. L["warlock or mage: your price"])
            print("  |cffffd100/taxi cancel|r - " .. L["cancel your ride"])
            print("  |cffffd100/taxi tour|r, |cffffd100/taxi tutorial|r, |cffffd100/taxi welcome|r - " .. L["quick tour, how it works, the roles"])
            if db.devTab then
                print("  |cffffd100/taxi test|r - test mode on/off; |cffffd100/taxi test mage|r - test portals with any class")
                print("  |cffffd100/taxi demo|r - invented data for screenshots")
                print("  |cffffd100/taxi sim passenger|portal|warlock|helper|mage|r - a scripted ride with invented players; /taxi sim stop")
                print("  |cffffd100/taxi ask Name Surname org|r - ask one player directly (stop id optional)")
                print("  |cffffd100/taxi done|r - test mode, warlock: mark the next passenger as summoned")
            end
            print("  |cffffd100/taxi news|r - " .. L["what changed in this version"])
            print("  |cffffd100/taxi errors|r - " .. L["the error log"])
            print("  |cffffd100/taxi bug|r - " .. L["report a bug or an idea"])
            print("  |cffffd100/taxi queue on|off|price 20s|r - " .. L["any class at a battlemaster: queue players for battlegrounds"])
            print("  |cffffd100/taxi calls on|off|min 2g|r - " .. L["warlocks and mages: get ride requests in your zones, travellers name the price"])
            print("  |cffffd100/taxi oncall|r - " .. L["mages: go on call here, log out, play another character - it calls you when a traveller comes"])
            print("  |cffffd100/taxi pitch|r - " .. L["tell your target about Azeroth Taxi (s: General, y: yell) - you press Enter"])
            print("  |cffffd100/taxi adchannel <name>|r - " .. L["the channel for your ads (default: General, /1); /taxi adchannel alone resets it"])
            print("  |cffffd100/taxi options|r, |cffffd100/taxi reset|r - " .. L["options, reset the bar's position"])
        end
    end)
end

-- ===================================================================================================
-- Advertise: a mage or warlock who hosts can put a random ad for his rides (and the addon) into his own
-- chat box, aimed at the Services channel. Nothing is ever sent by the addon - the player reads it
-- and presses Enter, or not. One ad every AD_COOLDOWN seconds at most.
-- {dest} the city of the current / last ride; {svc} portal|summon, {did} ported|summoned, {me} mage|warlock
-- ===================================================================================================
local AD_COOLDOWN = 120
AT.ADS_DEST = {
    "Just sent a traveler to {dest} with Azeroth Taxi - found in one click, no chat spam. Need a portal or summon? Get Azeroth Taxi on CurseForge!",
    "Another {svc} to {dest} done! Travelers find me with Azeroth Taxi in one click. Want a ride too? Free addon on CurseForge.",
    "{Svc} to {dest} delivered via Azeroth Taxi. No waiting in chat, no haggling - just pick where you want to go. Free on CurseForge.",
    "Someone just got to {dest} without walking a single step. Azeroth Taxi - portals and summons in one click. Free on CurseForge!",
    "Off to {dest} goes another happy traveler! Get Azeroth Taxi on CurseForge and find a mage or warlock anytime.",
    "Fresh {svc} to {dest}! I host with Azeroth Taxi - you click your destination, I get you there. Free addon on CurseForge.",
    "{dest} reached in under a minute thanks to Azeroth Taxi. No more spamming for a summon - grab the addon on CurseForge.",
    "Done: {svc} to {dest}. With Azeroth Taxi you see who offers rides and the price before you go. Free on CurseForge.",
    "Just {did} someone to {dest}. Hate the long run? Azeroth Taxi finds a mage or warlock for you. Free on CurseForge!",
    "Another trip to {dest} - fair price, no spam, rated ride. That's Azeroth Taxi. Free addon on CurseForge.",
    "Taxi to {dest} complete! Mages & warlocks: with Azeroth Taxi customers come to you. Travelers: rides in one click. CurseForge!",
    "{dest}, anyone? I just {did} someone there with Azeroth Taxi. Install it from CurseForge and call a ride when you need one.",
    "Next stop: {dest}! Azeroth Taxi matched me with a traveler in seconds. Free on CurseForge - for travelers, mages and warlocks.",
    "Hosting {svc}s with Azeroth Taxi - the last one went to {dest}. Customers find me, I don't spam. Try it, free on CurseForge.",
    "One more passenger safely in {dest}. Meeting stones won't summon you? Azeroth Taxi finds someone who can. CurseForge!",
    "{Svc} to {dest}: done, paid, rated. Azeroth Taxi makes travel easy - free addon on CurseForge.",
    "Just helped someone skip the run to {dest}. Want the same? Azeroth Taxi on CurseForge - pick a place, get a ride.",
    "Traveler delivered to {dest}! No /who searching, no begging in chat - Azeroth Taxi does the finding. Free on CurseForge.",
    "{dest} trip done via Azeroth Taxi. You see the price up front and rate the ride after. Free on CurseForge!",
    "Another {svc} to {dest} with Azeroth Taxi. Mages and warlocks: set your price, the addon brings the customers. CurseForge.",
    "Poof - another traveler in {dest}! Azeroth Taxi: the taxi app of Azeroth. Free on CurseForge.",
    "Got someone to {dest} in no time with Azeroth Taxi. Hearthstone on cooldown? We've got you. Free on CurseForge.",
    "Ride to {dest} complete! I'm on Azeroth Taxi right now - install it from CurseForge and I'll show up on your map.",
    "{Svc} to {dest} done. Azeroth Taxi shows mages and warlocks on the map, with prices and ratings. Free on CurseForge.",
    "Just {did} a traveler to {dest}. Azeroth Taxi - no spam, fair prices, one click. Get it free on CurseForge!",
}
AT.ADS = {
    "Need a portal or summon? Azeroth Taxi finds a mage or warlock for you in one click. Free on CurseForge!",
    "Mages & warlocks: stop spamming portal and summon ads. With Azeroth Taxi customers come to you. Free addon on CurseForge.",
    "Meeting stones won't summon you? Azeroth Taxi finds someone who will. Free on CurseForge!",
    "Hosting {svc}s right now with Azeroth Taxi - pick your destination and I'll get you there. Get the addon on CurseForge.",
    "Tired of running across the world? Azeroth Taxi: portals and summons in one click. Free on CurseForge.",
    "The addon everyone waited for: Azeroth Taxi. Find a mage or warlock, see the price, ride. Free on CurseForge.",
    "Want to earn gold as a {me}? Azeroth Taxi brings customers to you - no chat spam needed. Free on CurseForge.",
    "Azeroth Taxi: pick a city or dungeon on the map, a mage or warlock gets you there. Free addon on CurseForge.",
    "{Svc}s available via Azeroth Taxi - fair prices, ratings, no haggling. Free on CurseForge!",
    "Far away from your group? Azeroth Taxi finds a warlock to summon you. Free on CurseForge.",
    "Need to get to a capital fast? Azeroth Taxi finds a mage with a portal. Free on CurseForge.",
    "I'm hosting {svc}s with Azeroth Taxi. Install it from CurseForge and you'll see me on the map.",
    "No more 'WTB summon' spam: Azeroth Taxi matches travelers with warlocks and mages. Free on CurseForge.",
    "Azeroth Taxi - like a taxi app, but for Azeroth. Portals, summons, prices and ratings. Free on CurseForge!",
    "{Me}s: turn spare time into gold. Azeroth Taxi sends paying travelers to you. Free on CurseForge.",
    "Traveling? Azeroth Taxi shows who offers rides near you and for how much. Free addon on CurseForge.",
    "One click, one ride. Azeroth Taxi finds you a portal or a summon - free on CurseForge.",
    "Your group is waiting at the dungeon? Azeroth Taxi gets you there with a summon. Free on CurseForge.",
    "Fair prices, rated hosts, zero spam - that's Azeroth Taxi. Get it free on CurseForge.",
    "Taxi is open! I take {svc} requests through Azeroth Taxi - get the addon on CurseForge and call me.",
    "Everyone in Azeroth can find a ride now: Azeroth Taxi on CurseForge. Mages & warlocks earn, travelers save time.",
    "Hearthstone on cooldown? Azeroth Taxi finds a mage or warlock to get you home. Free on CurseForge.",
    "Warlocks & mages: set your price once, Azeroth Taxi does the rest. Customers come to you. Free on CurseForge.",
    "Skip the long run. Azeroth Taxi - portals and summons in one click. Free on CurseForge!",
    "Looking for a {svc}? I'm on Azeroth Taxi right now. Install it free from CurseForge and pick your destination.",
}

-- Ads go to General (/1), like every mage selling portals - WoW Forever has no Services channel. General
-- has a name per game language; the player can pick another channel himself: /taxi adchannel <name>.
local GENERAL_NAMES = {
    enUS = "General", enGB = "General", deDE = "Allgemein", frFR = "Général", esES = "General",
    esMX = "General", itIT = "Generale", ptBR = "Geral", ruRU = "Общий", koKR = "공개", zhCN = "综合", zhTW = "綜合",
}
function AT.ServicesName()
    local own = AzerothTaxiDB and AzerothTaxiDB.adChannel
    if type(own) == "string" and own ~= "" then return own end
    local loc = GetLocale and GetLocale() or "enUS"
    return GENERAL_NAMES[loc] or "General"
end

-- the ad channel's number, if the player is in it (second value: true when it is off here)
function AT.ServicesChannel()
    local own = AzerothTaxiDB and AzerothTaxiDB.adChannel
    local names = { string.lower(AT.ServicesName()) }
    if not own then for _, n in pairs(GENERAL_NAMES) do names[#names + 1] = string.lower(n) end end
    -- GetChannelList: id, name[, disabled] for each channel the player is in
    local list = GetChannelList and { GetChannelList() } or {}
    for i = 1, #list - 1 do
        if type(list[i]) == "number" and type(list[i + 1]) == "string" then
            local lname = string.lower(list[i + 1])
            for _, n in ipairs(names) do
                -- the exact name, or the name followed by " - Zone" as the game shows some channels
                if lname == n or string.sub(lname, 1, #n + 3) == n .. " - " then
                    return list[i], list[i + 2] == true
                end
            end
        end
    end
    if GetChannelName then
        local id, name = GetChannelName(AT.ServicesName())
        if type(id) == "number" and id > 0 and name then return id end
        -- no name matched: General is channel 1 unless the player moved it
        if not own then
            local id1, name1 = GetChannelName(1)
            if type(id1) == "number" and id1 > 0 and name1 then return id1 end
        end
    end
end

-- the city of the ride going on now, or of one in the last 15 minutes
function AT.AdDestination()
    local id
    local first = AT.host.queue[1]
    if first and first.stop then id = first.stop end
    if not id then
        local rides = AzerothTaxiDB.rides or {}
        local last = rides[#rides]
        if last and last.stop and time() - (last.t or 0) < 900 then id = last.stop end
    end
    local s = id and AT.GetStop(id)
    return s and s.name or nil
end

function AT.AdCooldown()
    local left = AD_COOLDOWN - (GetTime() - (AT.adAt or -999))
    return left > 0 and math.ceil(left) or 0
end

function AT.MakeAd(dest, mage)
    local pool = {}
    if dest then for _, t in ipairs(AT.ADS_DEST) do pool[#pool + 1] = t end end
    for _, t in ipairs(AT.ADS) do pool[#pool + 1] = t end
    local text, guard = nil, 0
    repeat
        text = pool[math.random(#pool)]
        guard = guard + 1
    until text ~= AT.adLast or guard > 10
    AT.adLast = text
    local svc, did, me = mage and "portal" or "summon", mage and "ported" or "summoned", mage and "mage" or "warlock"
    local function cap(x) return string.upper(string.sub(x, 1, 1)) .. string.sub(x, 2) end
    text = text:gsub("{dest}", dest or "?"):gsub("{svc}", svc):gsub("{Svc}", cap(svc)):gsub("{did}", did)
        :gsub("{me}", me):gsub("{Me}", cap(me))
    return "[Azeroth Taxi] " .. text   -- the tag: players who know it spot taxi ads at a glance
end

function AT.Advertise()
    local sm = AT.sim
    if sm and sm.host then
        -- the sim: show the ad, never put it into the real chat box
        local text = AT.MakeAd(sm.adDest, sm.host == "mage")
        AT.Say("|cffff80ff[SIM]|r Your chat box gets: |cffffffff/5 " .. text .. "|r")
        AT.Say(L["|cffff80ff[SIM]|r In the game: |cffffd100Enter|r posts it in General, |cffffd100Esc|r drops it. Nothing is sent now."])
        if AT.SimLog then AT.SimLog("chat", "/5 " .. text) end
        if AT.SimEvent then AT.SimEvent("ad") end
        return
    end
    local kind = AT.HostKind()
    if not kind then return end
    if AT.AdCooldown() > 0 then
        AT.Say(AT.LF("One ad every %s minutes - next in %s s.", math.floor(AD_COOLDOWN / 60), AT.AdCooldown()))
        return
    end
    if not ChatFrame_OpenChat then return end
    -- not in the ad channel: put /join <it> into the chat box first - the player sends it
    local function needJoin(why)
        local svc = AT.ServicesName()
        ChatFrame_OpenChat("/join " .. svc)
        AT.Say(AT.LF("First join the %s channel: |cffffd100/join %s|r is in your chat box - press |cffffd100Enter|r, then click Advertise again. (Another channel? |cffffd100/taxi adchannel <name>|r)", svc, svc))
        AT.Log("ad", "not in services", why)
    end
    local ch, off = AT.ServicesChannel()
    if not ch then needJoin("not joined"); return end
    if off then
        AT.Say(AT.LF("The %s channel is off here. Try again in another zone, or pick a channel: /taxi adchannel <name>.", AT.ServicesName()))
        AT.Log("ad", "services off here")
        return
    end
    local text = AT.MakeAd(AT.AdDestination(), kind == "mage")
    ChatFrame_OpenChat("/" .. ch .. " " .. text)
    -- the chat box takes the text a frame later; then check it really switched to the channel
    -- (a channel you are not in, or one that is off here, leaves it on Say)
    C_Timer.After(0.2, function()
        local eb = ChatEdit_GetActiveWindow and ChatEdit_GetActiveWindow()
        local kindNow = eb and eb.GetAttribute and eb:GetAttribute("chatType")
        if eb and kindNow ~= "CHANNEL" then
            eb:SetText("")
            if ChatEdit_OnEscape then pcall(ChatEdit_OnEscape, eb) end
            AT.Say(AT.LF("%s is not active here. Try again in another zone, or pick a channel: /taxi adchannel <name>.", AT.ServicesName()))
            AT.Log("ad", "box is " .. tostring(kindNow))
            return
        end
        AT.adAt = GetTime()
        AT.Say(AT.LF("The ad is in your chat box - press |cffffd100Enter|r to post it in %s, or |cffffd100Esc|r to drop it.", AT.ServicesName()))
        AT.Log("ad", "opened", ch)
        if AT.Refresh then AT.Refresh() end
        C_Timer.After(AD_COOLDOWN + 0.5, function() if AT.Refresh then AT.Refresh() end end)
    end)
end

-- ===================================================================================================
-- Report a bug / feedback. The player writes what went wrong; the version, the last errors and the
-- recent log go with it. It is sent to the author in hidden addon whispers when he is online (and
-- kept and sent again at the next logins until he says he got it), and the player also gets the
-- whole report to copy, for a CurseForge comment.
-- ===================================================================================================
local AUTHOR = "Cleric Eastwood"
local BR_CHUNK = 180

function AT.IsAuthor() return AT.SameLoose(AT.FullName("player"), AUTHOR) end
-- The author's Battle.net account: the developer tools on every character he plays (not only Cleric Eastwood)
local DEV_TAG = table.concat({ "PanSamo", "Zlo", "#", "2529" })
function AT.IsDev()
    if AT.IsAuthor() then return true end
    if BNGetInfo then
        local ok, _, tag = pcall(BNGetInfo)
        if ok and type(tag) == "string" and string.lower(tag) == string.lower(DEV_TAG) then return true end
    end
    return false
end

local function clean(x) return (tostring(x or ""):gsub("[;|\r]", ","):gsub("\n", " / ")) end

function AT.BuildReport(text, withLog)
    local db = AzerothTaxiDB
    local lines = {}
    local _, class = UnitClass("player")
    lines[#lines + 1] = "Azeroth Taxi v" .. tostring(AT.VERSION) .. " - " .. tostring(class) .. " " .. tostring(UnitLevel("player"))
        .. " - " .. tostring(GetRealZoneText and GetRealZoneText() or "?") .. " - " .. date("%Y-%m-%d %H:%M")
    lines[#lines + 1] = "Problem: " .. text
    if withLog then
        local errs = db.errors or {}
        if #errs > 0 then
            lines[#lines + 1] = "Errors (" .. #errs .. "):"
            for i = #errs, math.max(1, #errs - 4), -1 do
                local e = errs[i]
                lines[#lines + 1] = "- x" .. (e.count or 1) .. " " .. string.sub(tostring(e.msg), 1, 220)
            end
        else
            lines[#lines + 1] = "Errors: none"
        end
        local log = db.log or {}
        lines[#lines + 1] = "Recent log:"
        for i = math.max(1, #log - 14), #log do
            local e = log[i]
            if e then
                lines[#lines + 1] = "- " .. tostring(e.t) .. " " .. tostring(e.k) .. " " .. tostring(e.a or "")
                    .. " " .. tostring(e.b or "") .. " " .. tostring(e.c or "")
            end
        end
    end
    local full = table.concat(lines, "\n")
    if #full > 3500 then full = string.sub(full, 1, 3500) .. "..." end
    return full
end

-- send one report: chunks of BR;id;i;n;text, a few a second
local function sendReport(rep)
    local body = clean(rep.text)
    local n = math.max(1, math.ceil(#body / BR_CHUNK))
    rep.tries = (rep.tries or 0) + 1
    for i = 1, n do
        local part = string.sub(body, (i - 1) * BR_CHUNK + 1, i * BR_CHUNK)
        C_Timer.After((i - 1) * 1.1, function() send(AUTHOR, "BR", rep.id, i, n, part) end)   -- ~1 a second: the client drops faster bursts
    end
    AT.Log("report", "sent", rep.id, n .. " parts, try " .. rep.tries)
end

AT.repSent = {}   -- report ids sent this session (each unsent report goes once per login)
function AT.DeliverReports()
    local db = AzerothTaxiDB
    if not db or AT.IsAuthor() then return end
    for _, rep in ipairs(db.reports or {}) do
        if not rep.got and (rep.tries or 0) < 200 and not AT.repSent[rep.id] then
            AT.repSent[rep.id] = true
            sendReport(rep)
        end
    end
end

-- the player's Send
function AT.SubmitReport(text, withLog)
    text = tostring(text or ""):gsub("^%s+", ""):gsub("%s+$", "")
    if text == "" then return nil, L["Write a few words about what happened first."] end
    local db = AzerothTaxiDB
    db.reports = db.reports or {}
    local full = AT.BuildReport(text, withLog)
    local rep = { id = tostring(time()) .. tostring(math.random(100, 999)), t = time(), text = full }
    AT.repSent[rep.id] = true
    db.reports[#db.reports + 1] = rep
    trim(db.reports, 20)
    if AT.IsAuthor() then
        db.inbox = db.inbox or {}
        db.inbox[#db.inbox + 1] = { id = rep.id, from = AT.FullName("player"), t = time(), text = full }
        rep.got = true
    else
        sendReport(rep)
    end
    return full
end

-- the author's side: put the parts together, keep the report, say "got it"
AT.brParts = {}
function AT.OnBugChunk(sender, f)
    if not AT.IsAuthor() then return end
    local id, i, n, part = f[3], tonumber(f[4]), tonumber(f[5]), f[6] or ""
    if not (id and i and n) or n > 40 then return end
    local key = (sender or "?") .. ":" .. id
    local b = AT.brParts[key] or { parts = {}, got = 0, n = n }
    AT.brParts[key] = b
    if not b.parts[i] then b.parts[i] = part; b.got = b.got + 1 end
    if b.got < b.n then return end
    AT.brParts[key] = nil
    local db = AzerothTaxiDB
    db.inbox = db.inbox or {}
    for _, x in ipairs(db.inbox) do if x.id == id and AT.SameLoose(x.from, sender) then send(sender, "BA", id); return end end
    db.inbox[#db.inbox + 1] = { id = id, from = sender, t = time(), text = table.concat(b.parts):gsub(" / ", "\n") }
    trim(db.inbox, 100)
    db.inboxNew = (db.inboxNew or 0) + 1
    send(sender, "BA", id)
    AT.Say("|cffffd100Bug report|r from |cffffffff" .. sender .. "|r - see /taxi dev, Reports.")
    if AT.Refresh then AT.Refresh() end
end

function AT.OnBugAck(sender, id)
    if not AT.SameLoose(sender, AUTHOR) then return end
    for _, rep in ipairs(AzerothTaxiDB.reports or {}) do
        if rep.id == id and not rep.got then
            rep.got = true
            AT.Say(L["Your report reached the author. Thank you!"])
            if AT.Refresh then AT.Refresh() end
        end
    end
end


-- ===================================================================================================
-- /taxi pitch: a random line about the addon put into YOUR chat box - you read it and press Enter.
--   /taxi pitch     a whisper to your target (mage, warlock or anyone else - the text fits the class)
--   /taxi pitch s   for the Services channel      /taxi pitch y   a yell
-- The addon never sends it itself. Good in a macro: one button, a different text every time.
-- ===================================================================================================
local PITCH = {
    MAGE = {
        "Hey! Saw you selling portals. Try Azeroth Taxi (free on CurseForge) - travellers find you on their map and come to you. No more spamming chat, you set your price!",
        "Hi! You do portals - check out Azeroth Taxi on CurseForge. Players pay before the portal opens, so you never waste a rune. More gold, less chat spam!",
        "Hey, I made an addon for mages like you: Azeroth Taxi (CurseForge). Customers find you in one click, you just open portals and get paid. Would love your feedback!",
        "Hi! With Azeroth Taxi players near you see you on their map as a portal taxi and ask you directly. Free on CurseForge - give it a try!",
        "Hey! Portal sellers are on the map now: Azeroth Taxi (CurseForge). Travellers come to you, pay first, and rate the ride. Your rank grows with every portal!",
    },
    WARLOCK = {
        "Hi! Saw you offering summons. Azeroth Taxi (free on CurseForge) sends customers to you and finds helpers for the ritual. You set your price - no chat spam!",
        "Hey! I made an addon for warlocks: Azeroth Taxi (CurseForge). Players pick a place on the map and you get them there - paid after the summon. Would love your feedback!",
        "Hi! With Azeroth Taxi you can host summons anywhere - at a dungeon or your own stop. Customers come to you, helpers too. Free on CurseForge!",
        "Hey! Summoning for gold? Azeroth Taxi shows you on every traveller's map. 2/3 of each fare is yours, helpers get the rest. Free on CurseForge!",
        "Hi! Warlocks are the heart of Azeroth Taxi (CurseForge): players call you in one click, you summon and earn. Give it a try!",
    },
    OTHER = {
        "Hey! Tired of running? Azeroth Taxi (free on CurseForge) finds a warlock or a mage to take you anywhere - one click, fair prices.",
        "Hi! Meeting stones won't summon you? Try Azeroth Taxi on CurseForge - pick a place on the map and a warlock or mage gets you there.",
        "Hey! You can earn gold helping warlocks summon with Azeroth Taxi (CurseForge) - any class, any level. Travelling gets easy too!",
        "Hi! I made an addon: Azeroth Taxi (CurseForge). Summons and portals between players in one click. Would love your feedback!",
        "Hey! Your group waits at the dungeon? Azeroth Taxi finds a summon for you. Free on CurseForge - tell your friends!",
    },
}
local YELL = {
    "Tired of running? Get Azeroth Taxi on CurseForge! Pick a place on the map and a warlock or mage takes you there.",
    "Azeroth Taxi is here! Travellers ride, warlocks & mages earn gold. Free on CurseForge!",
    "Meeting stones won't summon you? Azeroth Taxi will - free addon on CurseForge!",
    "Warlocks & mages: customers come to YOU with Azeroth Taxi. Free on CurseForge!",
    "Stop walking, start playing: Azeroth Taxi on CurseForge - summons and portals in one click!",
    "Need a summon or a portal? Azeroth Taxi finds one for you. Free on CurseForge!",
}
AT.pitchLast, AT.pitchTold = {}, {}
local function pick(list, key)
    local text, guard = nil, 0
    repeat text = list[math.random(#list)]; guard = guard + 1 until text ~= AT.pitchLast[key] or guard > 10
    AT.pitchLast[key] = text
    return text
end

function AT.Pitch(mode)
    mode = string.lower(tostring(mode or ""))
    if not ChatFrame_OpenChat then return end
    if mode == "y" or mode == "yell" then
        ChatFrame_OpenChat("/y [Azeroth Taxi] " .. pick(YELL, "y"))
    elseif mode == "s" or mode == "services" then
        local ch, off = AT.ServicesChannel()
        if not ch then AT.Say(AT.LF("You are not in the %s channel: /join %s (another name in your language? /taxi adchannel <name>)", AT.ServicesName(), AT.ServicesName())); return end
        if off then AT.Say(AT.LF("The %s channel is off here.", AT.ServicesName())); return end
        ChatFrame_OpenChat("/" .. ch .. " " .. AT.MakeAd(nil, AT.HostKind() == "mage"))
    else
        if not (UnitExists("target") and UnitIsPlayer("target")) or UnitIsUnit("target", "player") then
            AT.Say(L["Target a player first - then /taxi pitch puts a whisper for him in your chat box."])
            return
        end
        if UnitIsEnemy and UnitIsEnemy("player", "target") then AT.Say(L["You cannot whisper the other faction."]); return end
        local name = AT.FullName("target")
        local _, class = UnitClass("target")
        local key = norm(name) or name
        if AT.pitchTold[key] then AT.Say(AT.LF("You already told %s this session - once is enough.", AT.Short(name))) end
        AT.pitchTold[key] = true
        local list = PITCH[class] or PITCH.OTHER
        local text = pick(list, class or "OTHER")
        if ChatFrame_SendTell then
            -- Blizzard's own "whisper to": works with any name, spaces too; then the text goes in
            ChatFrame_SendTell(name)
            C_Timer.After(0.1, function()
                local eb = ChatEdit_GetActiveWindow and ChatEdit_GetActiveWindow()
                if eb then eb:SetText(text) end
            end)
        else
            ChatFrame_OpenChat("/w " .. name .. " " .. text)
        end
    end
    AT.Log("pitch", mode ~= "" and mode or "whisper")
end


-- Tell one warlock or mage without the addon about it: a whisper is put in the chat box, the player
-- reads it and presses Enter himself. One at a time, never the same person twice in 30 days,
-- at least 20 seconds apart - an invitation, not spam.
local INVITE = {
    MAGE = {
        "Hi! Do you ever sell portals? Azeroth Taxi (free on CurseForge) puts mages on a map for travellers - they come to you and pay before the portal. No chat spam needed.",
        "Hey! Quick tip for mages: the addon Azeroth Taxi (CurseForge) shows your portals on other players' maps. You keep playing and earn gold when someone needs a portal.",
        "Hi! Travellers in WoW Forever look for portals with the addon Azeroth Taxi. If you install it (free, CurseForge), they find you instead of you spamming trade.",
        "Hey! Azeroth Taxi is a free addon that connects mages with players who need a portal. Set your price, switch it on, and customers come to you.",
    },
    WARLOCK = {
        "Hi! Do you ever sell summons? Azeroth Taxi (free on CurseForge) puts warlocks on a map for travellers and finds you the two helpers. Summon right to dungeons, no chat spam.",
        "Hey! Quick tip for warlocks: the addon Azeroth Taxi (CurseForge) shows you to players who need a summon. You keep playing and earn gold when someone needs one.",
        "Hi! With meeting stones off in Forever, players look for summons with the addon Azeroth Taxi. Install it (free, CurseForge) and they find you, helpers included.",
        "Hey! Azeroth Taxi is a free addon that connects warlocks with players who need a summon. Set your price, switch it on, and customers come to you.",
    },
}

function AT.InviteCandidates(cityName)
    local db = AzerothTaxiDB
    db.pitched = db.pitched or {}
    local list = {}
    for _, e in ipairs(AT.NoAddonCasters and AT.NoAddonCasters() or {}) do
        local key = norm(e.name) or e.name
        local placeOk
        if cityName == true then   -- near me: my zone or the subzone I stand in
            placeOk = e.area == str(GetRealZoneText and GetRealZoneText()) or e.area == str(GetZoneText and GetZoneText())
                or e.area == str(GetSubZoneText and GetSubZoneText())
        else
            placeOk = not cityName or e.area == cityName
        end
        if placeOk and GetTime() - e.seen >= 5   -- addon users answer within seconds
            and not (db.pitched[key] and time() - db.pitched[key] < 30 * 86400) then
            list[#list + 1] = e
        end
    end
    table.sort(list, function(a, b) return (a.level or 0) > (b.level or 0) end)
    return list
end

-- seconds until the next invitation may go (0: now)
function AT.InviteWait()
    return math.max(0, 20 - (GetTime() - (AT.inviteAt or -100)))
end

function AT.InviteNext(cityName)
    if not ChatFrame_SendTell then return end
    if AT.InviteWait() > 0 then return end   -- the button counts down; nothing in the chat
    local e = AT.InviteCandidates(cityName)[1]
    if not e then AT.Say(L["Nobody left to tell here."]); return end
    AT.inviteAt = GetTime()
    AzerothTaxiDB.pitched[norm(e.name) or e.name] = time()
    local text = pick(INVITE[e.class] or INVITE.WARLOCK, "inv" .. e.class)
    ChatFrame_SendTell(e.name)
    C_Timer.After(0.1, function()
        local eb = ChatEdit_GetActiveWindow and ChatEdit_GetActiveWindow()
        if eb then eb:SetText(text) end
    end)
    AT.Log("pitch", "invite", e.name)
    AT.Refresh()
    return e
end

-- ===================================================================================================
-- On call (mages, 0.6.2). A mage parks where he stands, goes on call and logs out. While the player plays
-- another character of the same account (the saved data is shared by the account), that character answers
-- travellers in the mage's zone for him: "a mage on call, 2-3 minutes". Someone takes it: a big alert says
-- "log over"; the mage logs in, and the addon invites the waiting travellers by itself. Nothing is automatic
-- but the hidden messages - the player logs over and opens the portal himself.
-- ===================================================================================================
AT.loginAt = time()   -- this login; on call set before it means the mage just came back
local function onCallDB()
    local db = AzerothTaxiDB
    db.onCall = db.onCall or {}
    db.onCallPending = db.onCallPending or {}
    return db
end

function AT.GoOnCall()
    local db = onCallDB()
    local me = AT.FullName("player")
    local key = norm(me)
    if db.onCall[key] then
        db.onCall[key] = nil
        AT.Say(L["On call |cffff6666off|r."])
        AT.Refresh()
        return
    end
    if AT.HostKind() ~= "mage" then AT.Say(L["On call is for mages (warlocks follow later): log in your mage and use it there."]); return end
    if inInstance() then AT.Say(L["Not in a dungeon - go on call where travellers can stand next to you."]); return end
    db.onCall[key] = { name = me, kind = "mage", map = zoneMap(), zone = str(GetRealZoneText and GetRealZoneText()) or "?",
                       price = AT.MyPortalPrice(), t = time() }
    db.taxiOn = false
    AT.Say(AT.LF("On call |cff66ff44on|r in %s. Log out here and play another character of this account: travellers in this zone who want a portal can take you, and that character tells you to log over. /taxi oncall again: off.", db.onCall[key].zone))
    AT.Refresh()
end

function AT.OnCallMine()
    local db = onCallDB()
    return db.onCall[norm(AT.FullName("player")) or ""]
end

-- a mage on call (not me) who can serve a traveller in fromMap going to stopId
local function onCallFor(stopId, fromMap)
    local db = onCallDB()
    local me = norm(AT.FullName("player"))
    local stop = AT.StopById[stopId]
    if not stop or stop.kind ~= "city" then return nil end
    for key, oc in pairs(db.onCall) do
        if time() - (oc.t or 0) > C.ONCALL_TTL then db.onCall[key] = nil
        elseif key ~= me and oc.kind == "mage" and oc.map and (tonumber(fromMap) or -1) == oc.map and stop.map ~= oc.map then
            return oc, key
        end
    end
end

function AT.OnCallQuery(sender, id, stopId, fromMap)
    local db = onCallDB()
    if db.taxiOn and AT.HostKind() then return false end   -- I host myself: I answer as me
    local oc, key = onCallFor(stopId, fromMap)
    if not oc then return false end
    local ra, rc, rn = ratingFields()
    send(sender, "O", id, oc.price, C.HELPERS, #(db.onCallPending[key] or {}), 99, "MAGE", AT.RulesCode(), AT.VERSION,
        "portal", ra, rc, rn, 150, oc.name)
    AT.Log("oncall", "offer", sender, stopId .. " for " .. oc.name)
    return true
end

local nagging = false
local function nag()
    local db = onCallDB()
    nagging = false
    for key, list in pairs(db.onCallPending) do
        local fresh = {}
        for _, p in ipairs(list) do if time() - p.t < C.ONCALL_WAIT then fresh[#fresh + 1] = p end end
        db.onCallPending[key] = #fresh > 0 and fresh or nil
        if #fresh > 0 then
            local oc = db.onCall[key]
            local p = fresh[1]
            local stop = AT.StopById[p.stop]
            AT.Alert(AT.LF("A traveller waits for your mage: %s wants a portal to %s. Log over to %s now!", AT.Short(p.name), (stop and stop.name or "?"),
                AT.Short(oc and oc.name or key)), { r = 0.4, g = 0.7, b = 1 }, SND_ALERT)
            nagging = true
            C_Timer.After(30, nag)
            return
        end
    end
end

function AT.OnCallAccept(sender, id, stopId, from)
    local db = onCallDB()
    if db.taxiOn and AT.HostKind() then return false end
    local oc, key
    for k, x in pairs(db.onCall) do
        local stop = AT.StopById[stopId]
        if k ~= norm(AT.FullName("player")) and x.kind == "mage" and stop and stop.kind == "city" and stop.map ~= x.map then oc, key = x, k; break end
    end
    if not oc then return false end
    local list = db.onCallPending[key] or {}
    for _, p in ipairs(list) do if p.id == id then return true end end
    list[#list + 1] = { name = sender, id = id, stop = stopId, from = from ~= "" and from or nil, price = oc.price, t = time() }
    db.onCallPending[key] = list
    send(sender, "OW", id, oc.name)
    AT.Log("oncall", "taken", sender, stopId .. " for " .. oc.name)
    if not nagging then nag() end   -- one reminder every 30 s, however many travellers wait
    return true
end

function AT.OnCallCancel(sender, id)
    local db = onCallDB()
    for key, list in pairs(db.onCallPending) do
        for i = #list, 1, -1 do
            if list[i].id == id and AT.SameLoose(list[i].name, sender) then
                table.remove(list, i)
                AT.Say(AT.LF("%s does not wait for your mage any more.", AT.Short(sender)))
            end
        end
        if #list == 0 then db.onCallPending[key] = nil end
    end
end

-- the mage logs in: on call ends; travellers who wait get their invite
function AT.OnCallResume()
    local db = onCallDB()
    local key = norm(AT.FullName("player"))
    local oc = key and db.onCall[key]
    if not oc or (oc.t or 0) >= (AT.loginAt or 0) then return end   -- set in this session: not a return yet
    db.onCall[key] = nil
    local fresh = {}
    for _, p in ipairs(db.onCallPending[key] or {}) do
        if time() - p.t < C.ONCALL_WAIT + 60 then fresh[#fresh + 1] = p end
    end
    db.onCallPending[key] = nil
    if #fresh == 0 then
        AT.Say(L["Welcome back! You were on call - nobody is waiting now. On call ended."])
        AT.Refresh()
        return
    end
    db.taxiOn, db.helperOn = true, false
    for _, p in ipairs(fresh) do
        local e = { name = p.name, id = p.id, stop = p.stop, price = p.price, at = GetTime(), from = p.from, kind = "portal" }
        AT.host.queue[#AT.host.queue + 1] = e
        if AT.UnitOf(p.name) then e.inGroup = true else invite(p.name) end
        e.invitedAt = GetTime()
        send(p.name, "I", p.id)
        C_Timer.After(C.INVITE_WAIT + 15, function()
            if not e.inGroup and queueFind(e.name, e.id) then queueRemove(e, "never joined the group (on call)") end
        end)
    end
    AT.Alert(AT.LF("On call: %s traveller(s) waiting - invites sent. Portals are on; open them as usual.", #fresh),
        { r = 0.4, g = 0.7, b = 1 }, SND_ALERT)
    AT.Log("oncall", "resumed", #fresh)
    announce()
    AT.Refresh()
end

-- On call in the guild: the character that keeps a mage on call tells the guild every 2 minutes, so
-- guildmates who look for a portal in that zone ask him too.
AT.onCallBook = {}
function AT.OnCallHeard(sender, f)
    -- OC;alt;map;price
    local alt, map = f[3], tonumber(f[4])
    if not alt or not map then return end
    AT.onCallBook[norm(alt) or alt] = { name = alt, via = sender, map = map, price = tonumber(f[5]), seen = GetTime() }
end
function AT.OnCallVias(here)
    local list = {}
    for key, x in pairs(AT.onCallBook) do
        if GetTime() - x.seen > 300 then AT.onCallBook[key] = nil
        elseif x.map == here then list[#list + 1] = x.via end
    end
    return list
end
local function onCallTell()
    local db = onCallDB()
    if db.taxiOn and AT.HostKind() then return end
    local me = norm(AT.FullName("player"))
    for key, oc in pairs(db.onCall) do
        if key ~= me and time() - (oc.t or 0) <= C.ONCALL_TTL then sendAll("OC", oc.name, oc.map, oc.price) end
    end
end
C_Timer.After(20, function() onCallTell(); C_Timer.NewTicker(120, onCallTell) end)


-- ===================================================================================================
-- Players online, by role. Opening the map asks the network "who is there?" (P?) with the last count.
-- With few players everyone answers; with many only a random share does (about 60 answers in all) and
-- each answer counts for as many as it stands for - so it stays light with ten thousand players too.
-- Anyone heard in the network counts as well.
-- ===================================================================================================
AT.online = {}   -- [norm] = { t, role (W/M/H/T or nil), w = how many players this answer stands for }
local ONLINE_TTL = 600
local PING_TARGET = 60
function AT.SeenOnline(name, role, weight)
    local key = name and norm(name)
    if not key or key == norm(AT.FullName("player")) then return end
    local of = AzerothTaxiDB and AzerothTaxiDB.otherFaction
    if of and of[key] then return end   -- another realm or faction: not counted
    local e = AT.online[key] or {}
    e.t, e.role, e.w = GetTime(), role or e.role, weight or e.w or 1
    AT.online[key] = e
end
-- total (me included) and by role: W, M, H, T (travellers)
function AT.OnlineCount()
    local total, by = 1, { W = 0, M = 0, H = 0, T = 0 }
    for key, e in pairs(AT.online) do
        if GetTime() - e.t < ONLINE_TTL then
            total = total + (e.w or 1)
            if e.role and by[e.role] then by[e.role] = by[e.role] + (e.w or 1) end
        else AT.online[key] = nil end
    end
    -- me too, in my role (also when hidden for a moment: in a group, AFK, no stop here)
    local db = AzerothTaxiDB
    local mine = (db and db.taxiOn and AT.HostKind() == "warlock" and "W") or (db and db.taxiOn and AT.HostKind() == "mage" and "M")
        or (db and db.helperOn and "H") or "T"
    by[mine] = by[mine] + 1
    for k, v in pairs(by) do by[k] = math.floor(v + 0.5) end
    return math.floor(total + 0.5), by
end
-- true when only a share of the players answered the last check (over 60 online): numbers are estimates
function AT.OnlineSampled() return (AT.pingShare or 1) < 1 end
function AT.PingOnline()
    if AT.pingedAt and GetTime() - AT.pingedAt < 60 then return end
    AT.pingedAt = GetTime()
    local est = AT.OnlineCount()
    AT.pingShare = est > PING_TARGET and PING_TARGET / est or 1
    sendAll("P?", est)
end
function AT.OnPong(sender, role)
    AT.SeenOnline(sender, role ~= "" and role ~= "-" and role or nil, 1 / (AT.pingShare or 1))
end
local pongTo, pongMinute, pongCount = {}, 0, 0
function AT.OnPing(sender, est)
    local key = norm(sender)
    if not key or (pongTo[key] and GetTime() - pongTo[key] < 60) then return end
    -- many players: only a random share answers
    if est and est > PING_TARGET and math.random() > PING_TARGET / est then return end
    local minute = math.floor(GetTime() / 60)
    if minute ~= pongMinute then pongMinute, pongCount = minute, 0 end
    if pongCount >= 30 then return end
    pongCount = pongCount + 1
    pongTo[key] = GetTime()
    local role = AT.MyStatus()
    C_Timer.After(math.random() * 4, function() send(sender, "P", AT.VERSION, role == "O" and "T" or role) end)
end

-- A passenger waits for a taxi at a stop. Each passenger counts once (he may reach us twice: whisper and network).
function AT.AddWanted(stopId, sender)
    AT.DemandNote(stopId, sender)
    local w = AT.host.wanted[stopId] or { count = 0 }
    w.who = w.who or {}
    local key = norm(sender) or sender
    local now = GetTime()
    if w.who[key] and now - w.who[key] < C.WANTED_FOR then return end
    w.who[key] = now
    local n = 0
    for k, t in pairs(w.who) do if now - t < C.WANTED_FOR then n = n + 1 else w.who[k] = nil end end
    w.count, w.at = n, now
    AT.host.wanted[stopId] = w
    AT.demand[stopId] = { count = n, seen = now }
    AT.Refresh()
end

-- Demand of the last day: who looked for a ride where. Kept over reloads, so a warlock or a mage
-- sees where travellers wait even when nobody hosts right now. Each traveller once an hour per stop.
function AT.DemandNote(stopId, who)
    local db = AzerothTaxiDB
    if not (db and stopId) then return end
    db.demandLog = db.demandLog or {}
    local log, now = db.demandLog, time()
    local key = tostring(norm(who) or who or "?") .. "@" .. tostring(stopId)
    for i = #log, 1, -1 do
        local e = log[i]
        if type(e) ~= "table" or now - (e.t or 0) > 86400 then table.remove(log, i)
        elseif e.k == key and now - e.t < 3600 then return end
    end
    while #log >= 400 do table.remove(log, 1) end
    log[#log + 1] = { t = now, s = stopId, k = key }
    AT.demandDayCache = nil
end

-- travellers who looked for a ride recently (the last hour; the log itself keeps a day): at one stop, or (no stop) the total and the count by stop
AT.DEMAND_WINDOW = 3600
function AT.DemandDay(stopId)
    local c = AT.demandDayCache
    if not c or GetTime() - c.at > 10 then
        c = { at = GetTime(), by = {}, total = 0 }
        local now = time()
        for _, e in ipairs((AzerothTaxiDB and AzerothTaxiDB.demandLog) or {}) do
            if type(e) == "table" and e.s and now - (e.t or 0) <= AT.DEMAND_WINDOW then
                c.by[e.s] = (c.by[e.s] or 0) + 1
                c.total = c.total + 1
            end
        end
        AT.demandDayCache = c
    end
    if stopId then return c.by[stopId] or 0 end
    return c.total, c.by
end

-- How hot the demand at a stop is, compared with the rest of the network right now:
-- 0 none, 1 waiting, 2 more than usual (2x the median), 3 most wanted (4x the median and at least 5).
-- "Unmet" demand: travellers of the last hour minus what the warlocks there can take at once
-- (a ready warlock about 4, one still gathering helpers about 2). The median of all stops with unmet
-- demand is "usual", so the scale grows with the number of players by itself.
AT.HEAT_COLORS = { { 1.00, 0.55, 0.15 }, { 0.85, 0.28, 0.04 }, { 0.92, 0.10, 0.08 } }   -- traveller orange, darker, red
function AT.DemandHeat(stopId)
    local c = AT.heatCache
    if not c or GetTime() - c.at > 5 then
        c = { at = GetTime(), lvl = {}, unmet = {}, ratio = {}, median = 1 }
        local _, by = AT.DemandDay()
        local vals = {}
        for id, n in pairs(by or {}) do
            local st = AT.StopStatus(id)
            local cap = (st.ready or 0) * 4 + (st.partial or 0) * 2
            local u = math.max(n, st.demand or 0) - cap
            if u > 0 then c.unmet[id] = u; vals[#vals + 1] = u end
        end
        table.sort(vals)
        c.median = math.max(1, vals[math.ceil(#vals / 2)] or 1)
        for id, u in pairs(c.unmet) do
            local r = u / c.median
            c.ratio[id] = r
            c.lvl[id] = (r >= 4 and u >= 5) and 3 or (r >= 2 and 2) or 1
        end
        AT.heatCache = c
    end
    return c.lvl[stopId] or 0, c.unmet[stopId] or 0, c.ratio[stopId] or 0
end

-- Warlocks and mages a /who found, with the zone they are in. Those without the addon are shown
-- on the map in grey: the map is not empty, and a traveller can still whisper one himself.
AT.whoSeen = {}
function AT.NoteWho(name, info)
    local cls = str(info.filename) or str(info.classFilename) or str(info.classFile)
    cls = cls and string.upper(cls)
    if cls ~= "WARLOCK" and cls ~= "MAGE" then return end
    local area = str(info.area) or str(info.zone)
    local key = norm(name)
    if not (area and key) or key == norm(AT.FullName("player")) then return end
    local lvl = info.level
    AT.whoSeen[key] = { name = name, class = cls, level = (not isSecret(lvl) and tonumber(lvl)) or nil, area = area, seen = GetTime() }
end

-- the ones seen in the last 20 minutes who do not run Azeroth Taxi (as far as we know)
function AT.NoAddonCasters()
    local list, book = {}, AzerothTaxiDB and AzerothTaxiDB.book or {}
    for key, e in pairs(AT.whoSeen) do
        if GetTime() - e.seen > 1200 then AT.whoSeen[key] = nil
        elseif not (AT.hosts[key] or AT.online[key] or book[key]) then list[#list + 1] = e end
    end
    return list
end

-- A warlock or a mage who never switched the taxi on is asked, now and then, if he wants to earn.
-- At most 3 times, 3 days apart; never in a fight, a dungeon or during a ride.
function AT.HostInvite()
    local db = AzerothTaxiDB
    if not db then return end
    if db.taxiOn then db.hostedOnce = true end
    if db.hostedOnce then return end
    local kind = AT.IsWarlock() and "warlock" or (AT.IsMage() and "mage") or nil
    if not kind then return end
    if kind == "warlock" and not spellKnown(RITUAL_ID) then return end
    if kind == "mage" and #AT.KnownPortals() == 0 then return end
    if InCombatLockdown() or inInstance() or AT.ride or (AT.WelcomeVisible and AT.WelcomeVisible()) then
        C_Timer.After(120, function() AT.Safe("invite", AT.HostInvite) end)
        return
    end
    local me = AT.FullName("player") or "?"
    db.hostAsk = db.hostAsk or {}
    local a = db.hostAsk[me] or { n = 0, next = 0 }
    if a.n >= 3 or time() < (a.next or 0) or not (StaticPopupDialogs and StaticPopup_Show) then return end
    a.n, a.next = a.n + 1, time() + 3 * 86400
    db.hostAsk[me] = a
    local total = AT.DemandDay()
    local text = (kind == "warlock"
        and L["You are a warlock: players pay gold for a summon.\n\nSwitch on your taxi and travellers find you on the map. You keep playing - the addon calls you when someone needs a summon."]
        or L["You are a mage: players pay gold for a portal.\n\nSwitch on your taxi and travellers near you find you on the map. You keep playing - the addon calls you when someone needs a portal."])
    if total > 0 then
        local top = AT.DemandTopText and AT.DemandTopText(3600, 3)
        text = text .. "\n\n" .. (total == 1 and AT.LF("%s traveller looked for a ride in the last hour", total) or AT.LF("%s travellers looked for a ride in the last hour", total))
            .. (top and (":\n|cffff8c26" .. top .. "|r") or ".")
    end
    local done = AT.NetRides and #AT.NetRides(24) or 0
    if done > 0 then text = text .. "\n" .. (done == 1 and AT.LF("%s ride was done in the network today.", done) or AT.LF("%s rides were done in the network today.", done)) end
    StaticPopupDialogs["AZEROTHTAXI_HOST_INVITE"] = {
        text = "|cffffd100Azeroth Taxi|r\n\n" .. text,
        button1 = L["Show me"], button2 = L["Not now"],
        OnAccept = function() if AT.ShowTab then AT.ShowTab("taxi") end end,
        timeout = 0, whileDead = false, hideOnEscape = true, preferredIndex = 3,
    }
    StaticPopup_Show("AZEROTHTAXI_HOST_INVITE")
    AT.Log("invite", kind, "asked " .. a.n .. " of 3")
end

-- A warlock looks for helpers at a stop (his Find helpers): shown on the map for 5 minutes
AT.helpWanted = {}
function AT.HelpWanted(stopId, name)
    if not (AT.GetStop(stopId) or AT.CustomStops[stopId]) then return end
    AT.helpWanted[stopId] = { name = name, seen = GetTime() }
    AT.Refresh()
end


-- ---------------------------------------------------------------------------
-- Rides done in the whole network (0.6.5+). When a ride ends paid, the passenger and the driver each tell
-- the network channel: ride id, summon or portal, the stop and the driver. No passenger name.
-- Everyone online keeps them for 2 days; who logs in later asks once, and a few players answer with their list.

local NETRIDE_KEEP, NETRIDE_MAX = 2 * 86400, 300

local function netRidesPrune()
    local db = AzerothTaxiDB
    db.netRides = db.netRides or {}
    local list, now = db.netRides, time()
    for i = #list, 1, -1 do
        local e = list[i]
        if type(e) ~= "table" or now - (e.t or 0) > NETRIDE_KEEP then table.remove(list, i) end
    end
    while #list > NETRIDE_MAX do table.remove(list, 1) end
    return list
end

local function netRideAdd(id, kind, stopId, driver, t, heardFrom)
    if not (id and id ~= "" and id ~= "-" and stopId and driver and driver ~= "-") then return false end
    if AT.FakeName(driver) or string.find(driver, "%-Sim$") then return false end
    if otherFaction(norm(driver)) or (heardFrom and heardFrom ~= "me" and otherFaction(norm(heardFrom))) then return false end
    local list = netRidesPrune()
    for _, e in ipairs(list) do if e.id == id then return false end end
    list[#list + 1] = { id = id, kind = kind == "portal" and "portal" or "summon", stop = stopId, driver = driver,
                        t = math.min(time(), t or time()), from = heardFrom }
    table.sort(list, function(a, b) return (a.t or 0) < (b.t or 0) end)
    AT.netRidesCache = nil
    return true
end

-- my ride ended paid (as passenger or driver): keep it and tell everyone
function AT.NetRideDone(id, kind, stopId, driver)
    if AT.sim or AT.demo then return end
    if not netRideAdd(id, kind, stopId, driver, time(), "me") then return end
    sendNet("RD", id, kind, stopId, driver, AT.MyFaction(), AT.MyRealm())
    AT.Log("net", "ride done told", kind, stopId)
end

function AT.NetRideHeard(sender, f)
    -- RD;id;kind;stop;driver;faction;realm - rides of the other faction or another realm are not ours
    if AT.OtherFactionCode(f[7]) or AT.OtherRealm(f[8]) then
        markOtherFaction(sender)
        return
    end
    if netRideAdd(f[3], f[4], f[5], f[6], time(), sender) then
        AT.Log("net", "ride done heard", tostring(f[4]) .. " " .. tostring(f[5]) .. " by " .. tostring(f[6]))
        AT.Refresh()
    end
end

-- someone just logged in asks for the rides of the last 2 days: only a few answer (about 3 of everyone online)
function AT.NetRidesAsked(sender, f)
    -- RD?;faction;realm: only my side of the network gets my list
    if f and (AT.OtherFactionCode(f[3]) or AT.OtherRealm(f[4])) then markOtherFaction(sender); return end
    local list = netRidesPrune()
    if #list == 0 then return end
    local online = AT.OnlineCount and AT.OnlineCount() or 10
    if math.random() > 3 / math.max(3, online) then return end
    C_Timer.After(1 + math.random() * 6, function()
        local now, parts = time(), {}
        for i = #list, math.max(1, #list - 15), -1 do
            local e = list[i]
            parts[#parts + 1] = table.concat({ e.id, e.kind == "portal" and "p" or "s", e.stop, (string.gsub(e.driver, "[,;/]", "")), now - e.t }, "/")
        end
        -- several whispers of up to 4 rides each (a whisper is cut at 250 characters)
        for i = 1, #parts, 4 do
            send(sender, "RL", table.concat(parts, ",", i, math.min(#parts, i + 3)))
        end
    end)
end

function AT.NetRidesList(sender, f)
    -- RL;rides  with rides "id/s|p/stop/driver/age,..."
    local n = 0
    for item in string.gmatch(f[3] or "", "[^,]+") do
        local id, k, stop, driver, age = string.match(item, "^([^/]+)/([sp])/([^/]+)/([^/]+)/(%d+)$")
        if id and netRideAdd(id, k == "p" and "portal" or "summon", stop, driver, time() - tonumber(age), sender) then n = n + 1 end
    end
    if n > 0 then AT.Log("net", "rides list", sender, n .. " new"); AT.Refresh() end
end

-- the rides of the last hours, newest first
function AT.NetRides(hours)
    local list, out, now = netRidesPrune(), {}, time()
    for i = #list, 1, -1 do
        local e = list[i]
        if now - e.t <= (hours or 24) * 3600 then out[#out + 1] = e end
    end
    return out
end

-- once after joining the network: what happened while I was away?
function AT.NetRidesAsk()
    if AT.netRidesAsked or not netId() then return end
    AT.netRidesAsked = true
    sendNet("RD?", AT.MyFaction(), AT.MyRealm())
end

-- ---------------------------------------------------------------------------
-- Demand nudge: a warlock (or a mage, for capitals) who does not host is told in his own chat when several
-- travellers looked for a ride in the last hour. Never more than once in 2 hours; off in the options.

function AT.DemandTop(window)
    window = window or 3600
    local by, now = {}, time()
    for _, e in ipairs((AzerothTaxiDB and AzerothTaxiDB.demandLog) or {}) do
        if type(e) == "table" and e.s and now - (e.t or 0) <= window then by[e.s] = (by[e.s] or 0) + 1 end
    end
    local list = {}
    for id, n in pairs(by) do list[#list + 1] = { id = id, n = n } end
    table.sort(list, function(a, b) return a.n > b.n end)
    return list
end

local function stopLabel(id)
    local st = AT.GetStop and AT.GetStop(id)
    return st and st.name or tostring(id)
end

-- a short line: "Blackrock Mountain (3), Zul'Farrak (2)"
function AT.DemandTopText(window, max, kindFilter)
    local parts = {}
    for _, x in ipairs(AT.DemandTop(window)) do
        local st = AT.GetStop and AT.GetStop(x.id)
        if st and (not kindFilter or kindFilter(st)) then
            parts[#parts + 1] = st.name .. " (" .. x.n .. ")"
            if #parts >= (max or 3) then break end
        end
    end
    return #parts > 0 and table.concat(parts, ", ") or nil
end

function AT.DemandNudge()
    local db = AzerothTaxiDB
    if not db or db.nudgeOff or db.taxiOn then return end
    local kind = AT.IsWarlock() and "warlock" or (AT.IsMage() and "mage") or nil
    if not kind then return end
    if kind == "warlock" and not spellKnown(RITUAL_ID) then return end
    if kind == "mage" and #AT.KnownPortals() == 0 then return end
    if InCombatLockdown() or inInstance() or AT.RideActive() then return end
    if time() - (db.nudgeAt or 0) < 1800 then return end
    local filter = kind == "mage" and function(st) return st.kind == "city" end or nil
    local total = 0
    for _, x in ipairs(AT.DemandTop(3600)) do
        local st = AT.GetStop and AT.GetStop(x.id)
        if st and (not filter or filter(st)) then total = total + x.n end
    end
    if total < 2 then return end
    db.nudgeAt = time()
    local top = AT.DemandTop(3600)
    local best
    for _, x in ipairs(top) do
        local st = AT.GetStop and AT.GetStop(x.id)
        if st and (not filter or filter(st)) then best = { st = st, n = x.n }; break end
    end
    local price = kind == "mage" and AT.MyPortalPrice() or AT.MyPrice()
    local share = kind == "mage" and price or select(2, AT.SplitSummon(price))
    local here = AT.Station()
    local atBest = best and here and here.id == best.st.id
    AT.Say((kind == "mage" and AT.LF("%s travellers looked for a ride to a capital in the last hour: %s.", total, (AT.DemandTopText(3600, 3, filter) or ""))
        or AT.LF("%s travellers looked for a summon in the last hour: %s.", total, (AT.DemandTopText(3600, 3, filter) or ""))) .. " "
        .. L["Switch your taxi on and they find you: |cffffd100/taxi|r, Host tab. (Options: turn these notes off.)"])
    -- and a question on screen: where most wait, about what it pays, one click to act
    if best and StaticPopupDialogs and StaticPopup_Show then
        StaticPopupDialogs["AZEROTHTAXI_NUDGE"] = {
            text = "%s",
            button1 = atBest and L["Taxi on here"] or L["Show on map"], button2 = L["Not now"], button3 = L["Don't ask again"],
            OnAccept = function()
                if atBest then AT.SetTaxi(true)
                elseif AT.ShowStopOnMap then AT.ShowStopOnMap(best.st.id) end
            end,
            OnAlt = function() db.nudgeOff = true; AT.Say(L["Taxi notes off. Options: turn them on again."]) end,
            timeout = 60, whileDead = false, hideOnEscape = true, preferredIndex = 3,
        }
        StaticPopup_Show("AZEROTHTAXI_NUDGE", AT.LF("%s travellers wanted %s in the last hour.", best.n, best.st.name) .. "\n"
            .. (kind == "mage" and AT.LF("A portal there pays you about %s each.", AT.Money(share)) or AT.LF("A summon there pays you about %s each.", AT.Money(share)))
            .. "\n\n" .. (atBest and L["You stand there now: switch your taxi on?"] or L["Host a taxi there and they find you."]))
    end
    AT.Log("nudge", kind, total)
end

if C_Timer and C_Timer.NewTicker then
    C_Timer.After(60, function()
        if AT.NetRidesAsk then AT.Safe("netrides", AT.NetRidesAsk) end
    end)
    C_Timer.NewTicker(300, function()
        if AT.Safe then AT.Safe("nudge", AT.DemandNudge) end
        if not AT.netRidesAsked and AT.NetRidesAsk then AT.Safe("netrides", AT.NetRidesAsk) end
    end)
end
