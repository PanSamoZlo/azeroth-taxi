-- Azeroth Taxi - ride requests and drivers on call (0.7.0)
-- The other way round from a taxi stop: the traveller names where he wants to go and what he pays; every
-- warlock (summons) or mage (portals) who is on call for that zone, and whose minimum is at or below that
-- price, gets a small card: Accept, Decline, or ask for more. The first one the traveller takes gets him;
-- from there it is an ordinary ride (invite, helpers, summon or portal, pay, rate).
-- Standing taxis work as before - this is one more way to find a ride, mostly for when nobody stands there.
-- Nothing here is automated but the hidden addon messages: every answer is a click of the player.
--
-- Hidden messages (all new kinds; older copies ignore them):
--   XQ;id;stop;kind;price;level;fromMap;faction;realm;rating;ratings   rider -> network + guild, every 30 s
--   XC;id;why                                                          rider -> network + guild: closed
--   XO;id;price;class;level;rating;ratings;version                     driver -> rider: I take it (price = his)
--                                                                      or I ask for more (price > his)
--   XN;id                                                              rider -> driver: no (taken, or not that price)
--   XA;class;zones;min;portals;faction;realm;level                     driver -> network + guild: I am on call
--   then the usual A (rider -> driver), I, D, P ... of a ride.

local ADDON, AT = ...
local C = AT.Config
local L = AT.L

AT.dp = {
    reqs = {},       -- driver: [key] = a request heard { id, name, stop, kind, price, level, fromMap, heard, ... }
    answered = {},   -- driver: [key] = { price, at } - I sent XO for it
    drivers = {},    -- rider: [norm name] = { name, class, zones = {map=true}, min, portals = {id=true}, seen }
    card = nil,      -- driver: the request on the card now (key)
    lastAlert = -999,
}
local dp = AT.dp

local function now() return GetTime() end
local function keyOf(id, name) return tostring(id) .. ";" .. (AT.norm(name) or tostring(name)) end
local function myClass() return select(2, UnitClass("player")) end
local function myLevel() return (UnitLevel and UnitLevel("player")) or 0 end
local function here() return AT.ZoneMap and AT.ZoneMap() end
local function inCombat() return (UnitAffectingCombat and UnitAffectingCombat("player")) or (InCombatLockdown and InCombatLockdown()) end
local function stopName(stop) return stop and stop.name or "?" end

-- "3g 50s", "350s", "3", "3.5" (gold) -> copper; nil if nothing usable
function AT.ParseMoney(text)
    text = string.lower(tostring(text or ""))
    local g, s, c = string.match(text, "(%d+)%s*g"), string.match(text, "(%d+)%s*s"), string.match(text, "(%d+)%s*c")
    if g or s or c then return (tonumber(g) or 0) * 10000 + (tonumber(s) or 0) * 100 + (tonumber(c) or 0) end
    local plain = tonumber((string.gsub(text, ",", ".")))
    if plain then return math.floor(plain * 10000 + 0.5) end
    return nil
end

-- ===========================================================================
-- driver settings: on call, minimum, zones

local function db() return AzerothTaxiDB end

function AT.ReqMin()
    local m = db() and db().reqMin
    if m == nil then m = C.REQ_MIN_DEFAULT end
    return math.max(0, math.floor(tonumber(m) or 0))
end

function AT.SetReqMin(copper)
    db().reqMin = math.max(0, math.floor(tonumber(copper) or 0))
    if db().reqOn then AT.ReqAnnounce() end
    AT.Refresh()
end

-- the zones I picked (map ids), besides the one I stand in
function AT.ReqZones()
    local d = db()
    d.reqZones = type(d.reqZones) == "table" and d.reqZones or {}
    return d.reqZones
end

function AT.ReqZonePicked(map)
    for _, m in ipairs(AT.ReqZones()) do if m == map then return true end end
    return false
end

-- pick or unpick a zone; false when the list is full
function AT.ToggleReqZone(map)
    local list = AT.ReqZones()
    for i, m in ipairs(list) do
        if m == map then table.remove(list, i); if db().reqOn then AT.ReqAnnounce() end; AT.Refresh(); return true end
    end
    if #list >= C.REQ_ZONES_MAX then
        AT.Say(AT.LF("At most %s zones - remove one first.", C.REQ_ZONES_MAX))
        return false
    end
    list[#list + 1] = map
    if db().reqOn then AT.ReqAnnounce() end
    AT.Refresh()
    return true
end

-- every zone with a stop of my faction: { map, name }, by name
function AT.ReqZoneChoices()
    local seen, out = {}, {}
    for _, s in ipairs(AT.MyStops()) do
        if s.map and s.kind ~= "bg" and not seen[s.map] then
            seen[s.map] = true
            out[#out + 1] = { map = s.map, name = AT.ZoneName(s) or s.zone or tostring(s.map) }
        end
    end
    table.sort(out, function(a, b) return a.name < b.name end)
    return out
end

-- the zones I serve now: where I stand + the ones I picked
function AT.ReqServes()
    local set = {}
    local h = here()
    if h then set[h] = true end
    for _, m in ipairs(AT.ReqZones()) do set[m] = true end
    return set
end

-- what kind of rides I can take: "summon" (a warlock with the ritual), "portal" (a mage with portals), or nil
function AT.ReqDriverKind()
    if AT.IsWarlock() and AT.KnowsRitual and AT.KnowsRitual() then return "summon" end
    if AT.IsMage() and #AT.KnownPortals() > 0 then return "portal" end
    return nil
end

function AT.ReqOn() return db() and db().reqOn and true or false end

local function csv(set)
    local t = {}
    for k in pairs(set) do t[#t + 1] = tostring(k) end
    table.sort(t)
    return #t > 0 and table.concat(t, ",") or "-"
end

local function portalsCsv()
    local t = {}
    if AT.IsMage() then for _, c in ipairs(AT.KnownPortals()) do t[#t + 1] = c.id end end
    return #t > 0 and table.concat(t, ",") or "-"
end

-- I am on call (or not any more): the network counts me for those zones
function AT.ReqAnnounce()
    local on = AT.ReqOn() and AT.ReqDriverKind() ~= nil
    local zones = on and csv(AT.ReqServes()) or "-"
    local args = { "XA", myClass(), zones, AT.ReqMin(), on and portalsCsv() or "-", AT.MyFaction(), AT.MyRealm(), myLevel() }
    AT.SendGuild(unpack(args))
    AT.SendNet(unpack(args))
    dp.announcedAt = now()
end

function AT.SetReqOn(on)
    local d = db()
    if on then
        local kind = AT.ReqDriverKind()
        if not kind then
            AT.Say(L["On call is for warlocks with Ritual of Summoning and mages with portals."])
            d.reqOn = false
            AT.Refresh()
            return false
        end
        d.reqOn = true
        local names = {}
        for _, z in ipairs(AT.ReqZoneChoices()) do if AT.ReqServes()[z.map] then names[#names + 1] = z.name end end
        local where = #names > 0 and table.concat(names, ", ") or L["the zone you are in"]
        if AT.ReqMin() > 0 then
            AT.Say(AT.LF("On call |cff66ff44on|r: you get ride requests of %s or more for %s. Keep playing - a card asks you when one comes.",
                AT.Money(AT.ReqMin()), where))
        else
            AT.Say(AT.LF("On call |cff66ff44on|r: you get every ride request for %s. Keep playing - a card asks you when one comes.", where))
        end
    else
        d.reqOn = false
        AT.Say(L["On call |cffff6666off|r: no more ride requests."])
        dp.card = nil
        if AT.ReqCardHide then AT.ReqCardHide() end
    end
    AT.ReqAnnounce()
    AT.Refresh()
    return true
end

-- /taxi calls [on|off|min 2g]
function AT.ReqCommand(rest)
    rest = string.lower(rest or "")
    if rest == "on" then AT.SetReqOn(true)
    elseif rest == "off" then AT.SetReqOn(false)
    elseif string.find(rest, "^min") then
        local copper = AT.ParseMoney(string.match(rest, "^min%s*(.-)$"))
        if copper then AT.SetReqMin(copper) end
        AT.Say(AT.LF("Your minimum for ride requests: %s.", AT.Money(AT.ReqMin(), L["free"])))
    else
        AT.SetReqOn(not AT.ReqOn())
    end
end

-- ===========================================================================
-- rider: who is on call where (heard from XA)

local function onPresence(sender, f)
    local class, zones, min, portals, fac, realm = f[3], f[4], tonumber(f[5]), f[6], f[7], f[8]
    local key = AT.norm(sender)
    if not key then return end
    if AT.OtherFactionCode(fac) or AT.OtherRealm(realm) then return end
    if not zones or zones == "-" or zones == "" then dp.drivers[key] = nil; AT.Refresh(); return end
    local zs, ps = {}, {}
    for m in string.gmatch(zones, "[^,]+") do if tonumber(m) then zs[tonumber(m)] = true end end
    for p in string.gmatch(portals or "", "[^,]+") do if p ~= "-" then ps[p] = true end end
    dp.drivers[key] = { name = sender, class = class, zones = zs, min = min or 0, portals = ps, seen = now(), level = tonumber(f[9]) }
    if AT.SeenOnline then AT.SeenOnline(sender, class == "MAGE" and "M" or (class == "WARLOCK" and "W" or nil)) end
end

-- how many drivers on call could take a ride to this stop: summons (warlocks on call for its zone)
-- or portals (mages on call where I stand who know that portal). With a price: only those it reaches.
function AT.ReqOnCallCount(stopId, kind, price)
    local stop = AT.GetStop and AT.GetStop(stopId) or AT.StopById[stopId]
    if not stop then return 0 end
    local h, n = here(), 0
    for key, d in pairs(dp.drivers) do
        if now() - d.seen > C.REQ_DRIVER_TTL then dp.drivers[key] = nil
        elseif not price or (d.min or 0) <= price then
            if kind == "portal" then
                if d.class == "MAGE" and h and d.zones[h] and d.portals[stopId] and stop.map ~= h then n = n + 1 end
            elseif d.class == "WARLOCK" and stop.map and d.zones[stop.map] then n = n + 1 end
        end
    end
    return n
end

-- ===========================================================================
-- rider: the request

local function reqKindCode(kind) return kind == "portal" and "P" or "S" end

local function broadcast(r)
    local q = r.req
    local avg, n = AT.MyPaxRating()
    local args = { "XQ", r.id, r.stop.id, reqKindCode(q.kind), q.price, myLevel(), r.fromMap or 0, AT.MyFaction(), AT.MyRealm(),
                   avg and math.floor(avg * 10 + 0.5) or 0, n or 0 }
    local g = AT.SendGuild(unpack(args))
    local net = AT.SendNet(unpack(args))
    q.sent = (q.sent or 0) + 1
    q.sentAt = now()
    return g or net
end

-- the suggested price for a request: what taxis there ask (the market), else the default
function AT.ReqSuggest(kind)
    local p = AT.SuggestPrice(kind == "portal" and "M" or "W")
    return p or 0
end

local function expire(r)
    if AT.ride ~= r or r.state ~= "request" then return end
    AT.ReqClosed(r, "expired")
    AT.RideEnd("failed", AT.LF("Nobody took your request to %s in 10 minutes. Try a higher price, or again later.", r.stop.name))
end

-- From the Send request click: open a request for this stop at this price
function AT.RequestRide(stopId, kind, price)
    local stop = AT.GetStop(stopId)
    if not stop or stop.kind == "bg" or stop.kind == "custom" then return false end
    price = math.max(0, math.floor(tonumber(price) or 0))
    kind = (kind == "portal" and stop.kind == "city") and "portal" or "summon"
    local h = here()
    if kind == "portal" and stop.map == h then AT.Say(AT.LF("You are already in %s.", stop.name)); return false end
    if AT.RideActive() then AT.CancelRide(true) end
    if AT.BarOpenForAction then AT.BarOpenForAction() end
    local r = { id = AT.NewId(), stop = stop, state = "request", at = now(), users = 0, offers = {}, tried = {}, outdated = 0,
                from = AT.str(GetRealZoneText and GetRealZoneText()) or "?", fromMap = h, how = kind == "portal" and "mage" or "warlock",
                burst = { queue = {}, asked = {}, sent = 0, found = 0, fields = {}, stopped = true },
                req = { kind = kind, price = price, counters = {}, answered = {}, expires = now() + C.REQ_TTL } }
    if IsInGroup() then r.mustLeave = true end
    AT.ride = r
    db().reqLast = { price = price, kind = kind }
    local sent = broadcast(r)
    if not sent then AT.Say(L["You are not in the taxi network yet - only your guild was asked. Try again in a minute."]) end
    AT.Log("req", "open", stop.id, kind .. " " .. price)
    AT.Stat("reqOpened")
    local function again()
        if AT.ride ~= r or r.state ~= "request" then return end
        if now() >= r.req.expires then expire(r); return end
        broadcast(r)
        C_Timer.After(C.REQ_RESEND, again)
    end
    C_Timer.After(C.REQ_RESEND, again)
    C_Timer.After(C.REQ_TTL, function() expire(r) end)
    AT.Refresh()
    return true
end

-- the request is over (taken, cancelled, expired): every driver closes its card
-- (winner: the driver who got it - his card waits for the A that follows)
function AT.ReqClosed(r, why, winner)
    if not (r and r.req) or r.req.closed then return end
    r.req.closed = why
    AT.SendGuild("XC", r.id, why, winner)
    AT.SendNet("XC", r.id, why, winner)
    for _, a in pairs(r.req.answered) do
        if not (winner and AT.Same(winner, a.name)) then AT.Send(a.name, "XN", r.id) end
    end
end

-- a deal: from here it is a normal ride with this driver (TakeBest sends him A, he invites)
local function deal(r, o)
    r.offers = { { name = o.name, price = o.price, helpers = C.HELPERS, queue = 0, shards = 1, kind = r.req.kind == "portal" and "portal" or "summon",
                   rating = o.rating, ratings = o.ratings, level = o.level, reqDeal = true } }
    r.req.counters = {}
    r.chosenByReq = o.name
    r.state = "offers"
    r.chosen = nil
    AT.ReqClosed(r, "taken", o.name)
    AT.Log("req", "deal", o.name, o.price)
    AT.Stat("reqDeals")
    AT.TakeBest()
end

-- the best counter offer waiting (the lowest price)
function AT.ReqCounter()
    local r = AT.ride
    if not (r and r.req and r.state == "request") then return nil end
    local best
    for _, o in pairs(r.req.counters) do
        if not best or o.price < best.price then best = o end
    end
    return best
end

-- From the Accept click on the bar: take the counter offer
function AT.ReqTakeCounter()
    local r, o = AT.ride, AT.ReqCounter()
    if not (r and o) then return end
    deal(r, o)
end

-- From the Decline click: not at that price
function AT.ReqDeclineCounter()
    local r, o = AT.ride, AT.ReqCounter()
    if not (r and o) then return end
    r.req.counters[AT.norm(o.name) or o.name] = nil
    AT.Send(o.name, "XN", r.id)
    AT.Refresh()
end

local function onDriverAnswer(sender, f)
    local r = AT.ride
    local id, price, class, lvl = f[3], tonumber(f[4]), f[5], tonumber(f[6])
    if AT.SeenVersion and f[9] then AT.SeenVersion(f[9], sender) end
    if not (r and r.req and r.id == id and r.state == "request" and price and price >= 0) then
        if r and r.req and r.id == id then AT.Send(sender, "XN", id) end   -- too late: taken already
        return
    end
    if (r.req.kind == "portal" and class ~= "MAGE") or (r.req.kind ~= "portal" and class ~= "WARLOCK") then return end
    local rating = tonumber(f[7]) and tonumber(f[7]) > 0 and tonumber(f[7]) / 10 or nil
    local o = { name = sender, price = price, class = class, level = lvl, rating = rating, ratings = tonumber(f[8]) or 0, at = now() }
    r.req.answered[AT.norm(sender) or sender] = o
    r.users = r.users + 1
    if price <= r.req.price then
        deal(r, o)   -- the first yes at my price gets me
    else
        r.req.counters[AT.norm(sender) or sender] = o
        AT.Alert(AT.LF("%s would take you for %s (you offered %s). Accept or Decline on the bar.", AT.Short(sender), AT.Money(price), AT.Money(r.req.price)),
            { r = 1, g = 0.82, b = 0 })
        AT.Refresh()
    end
end

-- ===========================================================================
-- driver: requests heard, the card

local function blocked(name)
    if AT.Reports(name) >= C.UNPAID_LIMIT then return true end
    local mine = db().myPaxRatings and db().myPaxRatings[AT.norm(name) or ""]
    return mine ~= nil and mine.stars <= 1
end

-- can I take this request now? true, or false and why
function AT.ReqFits(q)
    local d = db()
    if not d.reqOn then return false, "off" end
    local kind = AT.ReqDriverKind()
    if not kind or kind ~= q.kind then return false, "class" end
    local stop = q.stop
    local serves = AT.ReqServes()
    if q.kind == "portal" then
        if not AT.PortalSpell(stop.id) then return false, "noportal" end
        if not serves[q.fromMap or -1] then return false, "zone" end
    elseif not (stop.map and serves[stop.map]) then return false, "zone" end
    if q.price < AT.ReqMin() then return false, "price" end
    if blocked(q.name) then return false, "blocked" end
    if AT.RideActive() then return false, "busy" end
    if #AT.host.queue >= C.QUEUE_MAX then return false, "busy" end
    if IsInGroup() and not UnitIsGroupLeader("player") then return false, "notleader" end
    if AT.InInstance and AT.InInstance() then return false, "instance" end
    if q.kind == "summon" and AT.FreeShards() < 1 then return false, "noshards" end
    return true
end

-- the request for the card: the best paid one that fits, the oldest first on a tie
local function pickCard()
    local best
    for key, q in pairs(dp.reqs) do
        if now() - q.heard > C.REQ_STALE then
            dp.reqs[key] = nil
        elseif not q.declined and not q.closed and not dp.answered[key] and AT.ReqFits(q) then
            if not best or q.price > best.price or (q.price == best.price and q.first < best.first) then best = q end
        end
    end
    return best
end

function AT.ReqWaitingCount()
    local n = 0
    for key, q in pairs(dp.reqs) do
        if now() - q.heard <= C.REQ_STALE and not q.declined and not q.closed and not dp.answered[key] and AT.ReqFits(q) then n = n + 1 end
    end
    return n
end

-- show the best request on the card (never in a fight: it waits until the fight is over)
function AT.ReqUpdateCard()
    local cur = dp.card and dp.reqs[dp.card]
    if cur and (cur.closed or cur.declined or now() - cur.heard > C.REQ_STALE or (not dp.answered[dp.card] and not AT.ReqFits(cur))) then
        dp.card, cur = nil, nil
    end
    if cur and dp.answered[dp.card] then
        if AT.ReqCardShow then AT.ReqCardShow(cur) end
        return cur
    end
    if inCombat() then
        if dp.card and AT.ReqCardHide then AT.ReqCardHide() end
        dp.card = nil
        dp.waitCombat = pickCard() ~= nil
        return nil
    end
    local q = pickCard()
    if not q then
        dp.card = nil
        if AT.ReqCardHide then AT.ReqCardHide() end
        return nil
    end
    local fresh = dp.card ~= q.key
    dp.card = q.key
    if fresh and now() - dp.lastAlert > 15 then
        dp.lastAlert = now()
        AT.Alert(AT.LF("Ride request: %s pays %s for a %s to %s.", AT.Short(q.name), AT.Money(q.price, L["nothing"]),
            q.kind == "portal" and L["portal"] or L["summon"], stopName(q.stop)), { r = 0.7, g = 0.45, b = 1 })
    end
    if AT.ReqCardShow then AT.ReqCardShow(q) end
    return q
end

local function onRequest(sender, f)
    local id, stopId, kc, price, lvl, fromMap, fac, realm = f[3], f[4], f[5], tonumber(f[6]), tonumber(f[7]), tonumber(f[8]), f[9], f[10]
    local stop = stopId and AT.StopById[stopId]
    if not (id and stop and price and price >= 0) then return end
    if AT.SameLoose(sender, AT.FullName("player")) then return end
    if AT.OtherFactionCode(fac) or AT.OtherRealm(realm) then return end
    local key = keyOf(id, sender)
    local q = dp.reqs[key]
    if not q then
        q = { key = key, id = id, name = sender, first = now() }
        dp.reqs[key] = q
    end
    q.stop, q.kind, q.price, q.level, q.fromMap, q.heard = stop, kc == "P" and "portal" or "summon", price, lvl, fromMap, now()
    local rt = tonumber(f[11])
    q.rating, q.ratings = rt and rt > 0 and rt / 10 or nil, tonumber(f[12]) or 0
    if AT.SeenOnline then AT.SeenOnline(sender, "T") end
    AT.ReqUpdateCard()
end

local function onClosed(sender, f)
    local key = keyOf(f[3], sender)
    local q = dp.reqs[key]
    if q then q.closed = f[4] or "closed" end
    local winner = f[5] and f[5] ~= "-" and f[5] ~= "" and f[5]
    if winner and AT.SameLoose(winner, AT.FullName("player")) and dp.answered[key] then return end   -- mine: his A comes now
    if dp.card == key then
        dp.card = nil
        if not dp.answered[key] then
            AT.Say(AT.LF("%s's request is gone (%s).", AT.Short(sender), f[4] == "taken" and L["another driver took it"] or (f[4] == "expired" and L["it ran out"] or L["cancelled"])))
        end
    end
    dp.answered[key] = dp.answered[key] and dp.answered[key].dealt and dp.answered[key] or nil
    AT.ReqUpdateCard()
end

-- From the card's Accept click (price nil) or Ask click (a higher price)
function AT.ReqAnswer(price)
    local q = dp.card and dp.reqs[dp.card]
    if not q then return end
    price = math.floor(tonumber(price) or q.price)
    if price < q.price then price = q.price end
    local avg, n = AT.MyRating()
    AT.Send(q.name, "XO", q.id, price, myClass(), myLevel(), avg and math.floor(avg * 10 + 0.5) or 0, n or 0, AT.VERSION)
    dp.answered[q.key] = { price = price, at = now(), name = q.name }
    AT.Log("req", price > q.price and "counter" or "take", q.name, price)
    AT.Status(price > q.price and AT.LF("You asked %s for %s - waiting for the answer.", AT.Short(q.name), AT.Money(price))
        or AT.LF("You take %s's request (%s) - waiting for the answer.", AT.Short(q.name), AT.Money(price)))
    local key = q.key
    C_Timer.After(45, function()
        local a = dp.answered[key]
        if a and not a.dealt and now() - a.at >= 44 then
            dp.answered[key] = nil
            local x = dp.reqs[key]
            if x then x.declined = true end
            if dp.card == key then dp.card = nil end
            AT.ReqUpdateCard()
        end
    end)
    AT.ReqUpdateCard()
end

-- From the card's Decline click
function AT.ReqDecline()
    local q = dp.card and dp.reqs[dp.card]
    if not q then return end
    q.declined = true
    dp.answered[q.key] = nil
    dp.card = nil
    AT.ReqUpdateCard()
end

-- the rider said no (taken by another, or not my higher price)
local function onNo(sender, f)
    local key = keyOf(f[3], sender)
    local a = dp.answered[key]
    if not a or a.dealt then return end
    dp.answered[key] = nil
    local q = dp.reqs[key]
    if q then q.closed = "no" end
    AT.Say(AT.LF("%s went with another driver.", AT.Short(sender)))
    if dp.card == key then dp.card = nil end
    AT.ReqUpdateCard()
end

-- The rider took me (his A): he becomes a passenger of mine, as for any taxi. True when it was a request.
function AT.ReqOnAccept(sender, id, stopId, from)
    local key = keyOf(id, sender)
    local a = dp.answered[key]
    if not a then return false end
    if a.dealt then return true end
    local q = dp.reqs[key]
    a.dealt = true
    local mage = AT.ReqDriverKind() == "portal"
    local d = db()
    if not d.taxiOn then dp.restoreTaxi = true end   -- off again when this passenger is done
    d.taxiOn, d.helperOn = true, false   -- my taxi is on now: the ride runs as every other
    local e = { name = sender, id = id, stop = stopId, price = a.price, at = now(), from = from ~= "" and from ~= "-" and from or nil,
                kind = mage and "portal" or "summon", req = true }
    if q then e.rating, e.ratings = q.rating, q.ratings end
    AT.host.queue[#AT.host.queue + 1] = e
    if AT.UnitOf(sender) then e.inGroup = true elseif AT.InviteToTaxi then AT.InviteToTaxi(sender) end
    e.invitedAt = now()
    AT.Send(sender, "I", id)
    AT.Stat("passengers")
    AT.Stat("reqTaken")
    local stop = AT.StopById[stopId]
    local there = stop and here() == (mage and (q and q.fromMap) or stop.map)
    AT.Alert(AT.LF("%s is yours: %s to %s for %s. Invite sent.", AT.Short(sender), mage and L["portal"] or L["summon"], stopName(stop), AT.Money(a.price, L["free"])),
        { r = 0.4, g = 1, b = 0.4 })
    if not there then
        AT.Say(mage and AT.LF("Meet %s in his zone - he waits in your group.", AT.Short(sender))
            or AT.LF("Go to %s - %s waits in your group, then summon him as usual.", stopName(stop), AT.Short(sender)))
    end
    if not mage and AT.CallHelpers then AT.CallHelpers() end
    if dp.card == key then dp.card = nil end
    if q then q.closed = "dealt" end
    if AT.ReqCardHide then AT.ReqCardHide() end
    if AT.Announce then AT.Announce() end
    C_Timer.After(C.INVITE_WAIT + 30, function()
        if not e.inGroup and AT.QueueFind and AT.QueueFind(e.name, e.id) and AT.QueueRemove then AT.QueueRemove(e, "never joined the group (request)") end
    end)
    AT.Log("req", "dealt", sender, stopId)
    if dp.restoreTaxi then
        -- the taxi was on only for this ride: once no request passenger is left, it goes off again
        local function check()
            if not dp.restoreTaxi then return end
            for _, x in ipairs(AT.host.queue) do if x.req then C_Timer.After(10, check); return end end
            dp.restoreTaxi = nil
            if db().taxiOn then
                db().taxiOn = false
                AT.Say(L["Request ride done: your taxi is off again (on call stays on)."])
                if AT.Announce then AT.Announce() end
                AT.Refresh()
            end
        end
        C_Timer.After(10, check)
    end
    AT.Refresh()
    return true
end

-- ===========================================================================
-- messages, events, the presence ticker

function AT.OnReqMessage(kind, sender, f)
    if kind == "XQ" then onRequest(sender, f)
    elseif kind == "XC" then onClosed(sender, f)
    elseif kind == "XA" then onPresence(sender, f)
    elseif kind == "XO" then onDriverAnswer(sender, f)
    elseif kind == "XN" then onNo(sender, f) end
end

local frame = CreateFrame("Frame")
for _, ev in ipairs({ "PLAYER_LOGIN", "PLAYER_REGEN_ENABLED", "ZONE_CHANGED_NEW_AREA", "PLAYER_REGEN_DISABLED" }) do pcall(frame.RegisterEvent, frame, ev) end
frame:SetScript("OnEvent", function(_, ev)
    AT.Safe("req " .. ev, function()
        if ev == "PLAYER_LOGIN" then
            if AT.ReqOn() then C_Timer.After(15, function() AT.Safe("req", AT.ReqAnnounce) end) end
        elseif ev == "PLAYER_REGEN_ENABLED" then
            if dp.waitCombat then dp.waitCombat = false; AT.ReqUpdateCard() end
        elseif ev == "PLAYER_REGEN_DISABLED" then
            if dp.card and not dp.answered[dp.card] then AT.ReqUpdateCard() end
        elseif ev == "ZONE_CHANGED_NEW_AREA" then
            if AT.ReqOn() then
                C_Timer.After(3, function() AT.Safe("req", function() AT.ReqAnnounce(); AT.ReqUpdateCard() end) end)
            end
        end
    end)
end)

C_Timer.After(30, function()
    C_Timer.NewTicker(C.REQ_ANNOUNCE, function()
        AT.Safe("req tick", function()
            if AT.ReqOn() then AT.ReqAnnounce() end
            if dp.card then AT.ReqUpdateCard() end
        end)
    end)
end)

-- ===========================================================================
-- the windows: the driver's card and the rider's request window (only with the UI loaded)

local S = AT.Skin
if not S then return end

local GRAY, WHITE, GOLD = "|cff9a9a9a", "|cffffffff", "|cffffd100"

local card
local function buildCard()
    card = S.Panel(UIParent, S.BG, S.ROLE.warlock, "AzerothTaxiReqCard")
    card:SetSize(320, 176)
    card:SetPoint("TOP", 0, -170)
    card:SetFrameStrata("DIALOG")
    card:SetToplevel(true)
    card:SetMovable(true)
    card:EnableMouse(true)
    card:RegisterForDrag("LeftButton")
    card:SetClampedToScreen(true)
    card:SetScript("OnDragStart", card.StartMoving)
    card:SetScript("OnDragStop", card.StopMovingOrSizing)
    card:Hide()
    card.icon = S.Round(card, 34, "Interface\\AddOns\\AzerothTaxi\\Media\\host_warlock", { 0, 1, 0, 1 })
    card.icon:SetPoint("TOPLEFT", 10, -10)
    card.title = S.Text(card, "GameFontNormal", L["Ride request"], S.GOLD)
    card.title:SetPoint("TOPLEFT", card.icon, "TOPRIGHT", 8, -1)
    card.who = S.Text(card, "GameFontHighlightSmall", "", S.TEXT)
    card.who:SetPoint("TOPLEFT", card.title, "BOTTOMLEFT", 0, -3)
    card.who:SetWidth(250)
    card.who:SetJustifyH("LEFT")
    local close = CreateFrame("Button", nil, card, "UIPanelCloseButton")
    close:SetPoint("TOPRIGHT", -2, -2)
    close:SetScript("OnClick", function() card:Hide() end)
    card.where = S.Text(card, "GameFontHighlight", "", S.TEXT)
    card.where:SetPoint("TOPLEFT", 14, -54)
    card.where:SetWidth(292)
    card.where:SetJustifyH("LEFT")
    card.price = S.Text(card, "GameFontNormalLarge", "", S.GOLD)
    card.price:SetPoint("TOPLEFT", card.where, "BOTTOMLEFT", 0, -6)
    card.note = S.Text(card, "GameFontHighlightSmall", "", S.GRAY)
    card.note:SetPoint("TOPLEFT", card.price, "BOTTOMLEFT", 0, -4)
    card.note:SetWidth(292)
    card.note:SetJustifyH("LEFT")
    card.accept = S.Button(card, L["Accept"], 120, 24)
    card.accept:SetStyle("active")
    card.accept:SetPoint("BOTTOMLEFT", 12, 38)
    card.accept:SetScript("OnClick", function() AT.Safe("req accept", AT.ReqAnswer) end)
    card.decline = S.Button(card, L["Decline"], 80, 24)
    card.decline:SetPoint("LEFT", card.accept, "RIGHT", 6, 0)
    card.decline:SetScript("OnClick", function() AT.Safe("req decline", AT.ReqDecline) end)
    card.ask = CreateFrame("EditBox", nil, card, "InputBoxTemplate")
    card.ask:SetSize(60, 20)
    card.ask:SetPoint("BOTTOMLEFT", 18, 10)
    card.ask:SetAutoFocus(false)
    card.ask:SetScript("OnEscapePressed", function(self) self:ClearFocus() end)
    card.askBtn = S.Button(card, L["Ask for more"], 110, 22)
    card.askBtn:SetPoint("LEFT", card.ask, "RIGHT", 6, 0)
    card.askBtn:SetScript("OnClick", function()
        AT.Safe("req ask", function()
            local c = AT.ParseMoney(card.ask:GetText())
            local q = dp.card and dp.reqs[dp.card]
            if not (c and q and c > q.price) then AT.Say(L["Type a price higher than the offer, like 5g."]); return end
            AT.ReqAnswer(c)
        end)
    end)
    card.more = S.Text(card, "GameFontDisableSmall", "")
    card.more:SetPoint("BOTTOMRIGHT", -12, 14)
    tinsert(UISpecialFrames, "AzerothTaxiReqCard")
end

function AT.ReqCardHide() if card then card:Hide() end end

function AT.ReqCardShow(q)
    if not card then buildCard() end
    local portal = q.kind == "portal"
    card.icon.pic:SetTexture("Interface\\AddOns\\AzerothTaxi\\Media\\" .. (portal and "host_mage" or "host_warlock"))
    S.SetBorderColor(card, portal and S.ROLE.mage or S.ROLE.warlock)
    card.who:SetText(WHITE .. AT.Short(q.name) .. "|r" .. GRAY .. "  " .. AT.LF("level %s", q.level or "?") .. "|r  " .. AT.RatingText(q.rating, q.ratings))
    card.where:SetText((portal and L["Portal to"] or L["Summon to"]) .. " " .. GOLD .. stopName(q.stop) .. "|r"
        .. GRAY .. " (" .. (AT.ZoneName(q.stop) or q.stop.zone or "") .. ")|r")
    card.price:SetText(AT.LF("Offers %s", AT.Money(q.price, L["nothing"])))
    local a = dp.answered[q.key]
    local h = here()
    local away = portal and (q.fromMap and q.fromMap ~= h) or (not portal and q.stop.map ~= h)
    local notes = { AT.LF("Your minimum: %s", AT.Money(AT.ReqMin(), L["free"])) }
    if away then notes[#notes + 1] = "|cffff9a40" .. (portal and L["He is in another zone: you meet him there."] or AT.LF("You are not in %s: go there after you accept.", AT.ZoneName(q.stop) or q.stop.zone or "?")) .. "|r" end
    if a then notes = { "|cff73f24d" .. AT.LF("Sent: %s. Waiting for %s...", AT.Money(a.price, L["free"]), AT.Short(q.name)) .. "|r" } end
    card.note:SetText(table.concat(notes, "\n"))
    card.accept:SetText(AT.LF("Accept %s", AT.Money(q.price, L["free"])))
    card.accept:SetShown(not a); card.decline:SetShown(not a); card.ask:SetShown(not a); card.askBtn:SetShown(not a)
    if not a and not card.ask:HasFocus() then card.ask:SetText(AT.Money(math.floor(q.price * 1.5 / 100 + 0.5) * 100 + (q.price == 0 and 10000 or 0))) end
    local more = AT.ReqWaitingCount() - (a and 0 or 1)
    card.more:SetText(more > 0 and AT.LF("+%s more", more) or "")
    card:Show()
end

-- ---------------------------------------------------------------------------
-- the rider's window: where, summon or portal, the price

local pop
local function popKindAllowed(stop)
    return stop.kind == "city" and stop.map ~= here()
end

local function popRefresh()
    if not (pop and pop.stop) then return end
    local s = pop.stop
    local portalOk = popKindAllowed(s)
    if pop.kind == "portal" and not portalOk then pop.kind = "summon" end
    pop.where:SetText(GOLD .. s.name .. "|r" .. GRAY .. "  " .. (AT.ZoneName(s) or s.zone or "") .. "|r")
    pop.bSummon:SetShown(portalOk); pop.bPortal:SetShown(portalOk)
    pop.bSummon:SetStyle(pop.kind == "summon" and "on" or nil)
    pop.bPortal:SetStyle(pop.kind == "portal" and "on" or nil)
    local price = AT.ParseMoney(pop.price:GetText()) or 0
    local n = AT.ReqOnCallCount(s.id, pop.kind)
    local reach = AT.ReqOnCallCount(s.id, pop.kind, price)
    local who = pop.kind == "portal" and L["mages near you"] or AT.LF("warlocks for %s", AT.ZoneName(s) or s.zone or "?")
    pop.info:SetText(AT.LF("On call: %s %s - your price reaches %s of them.", WHITE .. n .. "|r", who, WHITE .. reach .. "|r") .. "\n"
        .. GRAY .. L["Drivers on call get your request and answer with a click. It stays open 10 minutes."] .. "|r")
    pop.usual:SetText(AT.LF("Usual price: %s", AT.Money(AT.ReqSuggest(pop.kind), L["free"])))
end

local function buildPop()
    pop = S.Panel(UIParent, S.BG, S.ROLE.passenger, "AzerothTaxiReqPopup")
    pop:SetSize(360, 214)
    pop:SetPoint("CENTER", 0, 80)
    pop:SetFrameStrata("DIALOG")
    pop:SetToplevel(true)
    pop:SetMovable(true)
    pop:EnableMouse(true)
    pop:RegisterForDrag("LeftButton")
    pop:SetClampedToScreen(true)
    pop:SetScript("OnDragStart", pop.StartMoving)
    pop:SetScript("OnDragStop", pop.StopMovingOrSizing)
    pop:Hide()
    tinsert(UISpecialFrames, "AzerothTaxiReqPopup")
    local t = S.Text(pop, "GameFontNormal", L["Request a ride"], S.GOLD)
    t:SetPoint("TOPLEFT", 14, -12)
    local close = CreateFrame("Button", nil, pop, "UIPanelCloseButton")
    close:SetPoint("TOPRIGHT", -2, -2)
    pop.where = S.Text(pop, "GameFontHighlight", "", S.TEXT)
    pop.where:SetPoint("TOPLEFT", 14, -34)
    pop.bSummon = S.Button(pop, L["Summon"], 90, 20)
    pop.bSummon:SetPoint("TOPLEFT", 14, -56)
    pop.bSummon:SetScript("OnClick", function() pop.kind = "summon"; popRefresh() end)
    pop.bPortal = S.Button(pop, L["Portal"], 90, 20)
    pop.bPortal:SetPoint("LEFT", pop.bSummon, "RIGHT", 6, 0)
    pop.bPortal:SetScript("OnClick", function() pop.kind = "portal"; popRefresh() end)
    local pl = S.Text(pop, "GameFontNormal", L["You pay"], S.HEAD)
    pl:SetPoint("TOPLEFT", 14, -88)
    local function plainMoney(c)
        c = math.max(0, math.floor(c or 0))
        local g, sv, cp = math.floor(c / 10000), math.floor(c / 100) % 100, c % 100
        local t = {}
        if g > 0 then t[#t + 1] = g .. "g" end
        if sv > 0 then t[#t + 1] = sv .. "s" end
        if cp > 0 then t[#t + 1] = cp .. "c" end
        return #t > 0 and table.concat(t, " ") or "0"
    end
    local function step(d)
        local c = AT.ParseMoney(pop.price:GetText()) or 0
        c = math.floor((c + d) / 1000 + 0.5) * 1000 -- snap to 10s
        if c < 0 then c = 0 end
        pop.price:SetText(plainMoney(c))
    end
    pop.minus = S.Button(pop, "-", 22, 20)
    pop.minus:SetPoint("LEFT", pl, "RIGHT", 10, 0)
    pop.minus:SetScript("OnClick", function() step(-1000) end)
    pop.price = CreateFrame("EditBox", nil, pop, "InputBoxTemplate")
    pop.price:SetSize(70, 20)
    pop.price:SetPoint("LEFT", pop.minus, "RIGHT", 8, 0)
    pop.plus = S.Button(pop, "+", 22, 20)
    pop.plus:SetPoint("LEFT", pop.price, "RIGHT", 2, 0)
    pop.plus:SetScript("OnClick", function() step(1000) end)
    pop.price:SetAutoFocus(false)
    pop.price:SetScript("OnTextChanged", function() popRefresh() end)
    pop.price:SetScript("OnEscapePressed", function(self) self:ClearFocus() end)
    pop.usual = S.Text(pop, "GameFontHighlightSmall", "", S.GRAY)
    pop.usual:SetPoint("LEFT", pop.plus, "RIGHT", 8, 0)
    local hint = S.Text(pop, "GameFontDisableSmall", L["like 3g or 3g 50s"])
    hint:SetPoint("TOPLEFT", pl, "BOTTOMLEFT", 0, -6)
    pop.info = S.Text(pop, "GameFontHighlightSmall", "", S.TEXT)
    pop.info:SetPoint("TOPLEFT", 14, -128)
    pop.info:SetWidth(332)
    pop.info:SetJustifyH("LEFT")
    pop.info:SetSpacing(2)
    local send = S.Button(pop, L["Send request"], 140, 24)
    send:SetStyle("active")
    send:SetPoint("BOTTOMRIGHT", -12, 12)
    send:SetScript("OnClick", function()
        AT.Safe("req send", function()
            local price = AT.ParseMoney(pop.price:GetText())
            if not price then AT.Say(L["Type your price, like 3g or 3g 50s."]); return end
            if AT.RequestRide(pop.stop.id, pop.kind, price) then pop:Hide() end
        end)
    end)
    local cancel = S.Button(pop, L["Cancel"], 80, 24)
    cancel:SetPoint("RIGHT", send, "LEFT", -6, 0)
    cancel:SetScript("OnClick", function() pop:Hide() end)
end

-- From the "Request a ride" clicks (stop panel, the bar after a search without a taxi, /taxi request <stop>)
function AT.ShowRequestPopup(stopId)
    local stop = stopId and AT.GetStop(stopId)
    if not stop or stop.kind == "bg" or stop.kind == "custom" then AT.Say(L["Pick a city or a dungeon first."]); return end
    if not pop then buildPop() end
    pop.stop = stop
    local last = db().reqLast
    pop.kind = (last and last.kind == "portal" and popKindAllowed(stop)) and "portal" or "summon"
    local r = AT.ride
    if r and r.how == "mage" and popKindAllowed(stop) then pop.kind = "portal" end
    local price = AT.ReqSuggest(pop.kind)
    pop.price:SetText(AT.Money(price, "0"))
    popRefresh()
    pop:Show()
end
