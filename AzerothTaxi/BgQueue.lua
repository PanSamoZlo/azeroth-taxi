-- Azeroth Taxi - battleground queue rides
-- A player far from a battlemaster asks for a queue; a player standing at one (any class, the same level
-- bracket) invites him, presses the game's own "Join as Group" at the battlemaster and leaves the group.
-- The rider stays in the queue and pays by mail (the addon only fills the letter in; he presses Send).
-- Nothing here is automated: Invite, Join as Group, Leave group and Send are the players' own clicks.
--
-- Hidden messages (all new kinds; older copies ignore them):
--   BQ;id;bgId;level;bracket;faction;realm      rider -> network + guild: who queues me?
--   QO;id;price;class;rules;version;level;bgId;rating;ratings   driver -> rider (whisper): I can
--   A / I / X / N                                 the existing accept, invite, cancel, no (A carries the bg id)
--   QD;id;bgId                                    rider -> driver: the game says I am queued (ride done)
--   QP;id;amount                                  rider -> driver: I sent the fare by mail

local ADDON, AT = ...
local C = AT.Config
local L = AT.L

AT.qd = { job = nil, answered = {}, battlemasterAt = nil, mailOpen = false }

local function myLevel() return (UnitLevel and UnitLevel("player")) or 0 end
local function bgName(id) local b = AT.BgById[id]; return b and b.name or tostring(id) end

-- ---------------------------------------------------------------------------
-- driver settings

function AT.QueuePrice()
    local p = AzerothTaxiDB and AzerothTaxiDB.queuePrice or C.QUEUE_DEFAULT
    return math.max(0, math.floor(tonumber(p) or 0))
end

function AT.SetQueuePrice(copper)
    AzerothTaxiDB.queuePrice = math.max(0, math.floor(tonumber(copper) or 0))   -- no limits: the driver decides
    AT.Refresh()
end

function AT.SetQueueDriver(on)
    AzerothTaxiDB.queueOn = on and true or false
    if on then
        AT.Say(AT.LF("Queue driver |cff66ff44on|r - %s per queue. Stand at a battlemaster (any capital): riders in your level bracket are sent to you.",
            AT.Money(AT.QueuePrice())))
    else
        AT.Say(L["Queue driver |cffff6666off|r."])
    end
    AT.Refresh()
end

-- /taxi queue [on|off|price 20s]
function AT.QueueCommand(rest)
    rest = string.lower(rest or "")
    if rest == "on" then AT.SetQueueDriver(true)
    elseif rest == "off" then AT.SetQueueDriver(false)
    elseif string.find(rest, "^price") then
        local arg = string.match(rest, "^price%s*(.-)$") or ""
        local g, s = string.match(arg, "(%d+)g"), string.match(arg, "(%d+)s")
        local plain = tonumber(arg)
        AT.SetQueuePrice(plain and plain * 100 or ((tonumber(g) or 0) * 10000 + (tonumber(s) or 0) * 100))
        AT.Say(AT.LF("Your queue price: %s.", AT.Money(AT.QueuePrice())))
    else
        AT.SetQueueDriver(not AzerothTaxiDB.queueOn)
    end
end

-- At a battlemaster: in a capital of my faction (every capital has battlemasters), or the battlemaster
-- window was open in the last 3 minutes (the open-world queue NPCs).
function AT.AtBattlemaster()
    if AT.qd.battlemasterAt and GetTime() - AT.qd.battlemasterAt < 180 then return true end
    local here = AT.ZoneMap and AT.ZoneMap()
    local zone = AT.str and AT.str(GetRealZoneText and GetRealZoneText())
    for _, c in ipairs(AT.MyStops("city")) do
        if (here and c.map == here) or (zone and zone == AT.ZoneName(c)) then return true end
    end
    return false
end

-- The rider of my queue ride (he is never counted as a helper of my summons)
function AT.QueueRider() return AT.qd.job and AT.qd.job.name or nil end
function AT.QueueJob() return AT.qd.job end

local function canDrive(bgId, bracket, rider)
    local db = AzerothTaxiDB
    if not db.queueOn then return false, "off" end
    if not AT.BgById[bgId] then return false, "off" end
    local paused = AT.PausedWhy and AT.PausedWhy()
    if paused then return false, paused end
    if AT.InInstance and AT.InInstance() then return false, "instance" end
    if AT.qd.job then return false, "busy" end
    if AT.RideActive and AT.RideActive() then return false, "busy" end
    -- Join as Group queues the whole group: the driver must be alone, then only he and the rider go in
    if IsInGroup() then return false, "notleader" end
    if UnitAffectingCombat("player") then return false, "combat" end
    if not AT.AtBattlemaster() then return false, "elsewhere" end
    local mine = AT.BgBracket(bgId, myLevel())
    if not mine or mine ~= bracket then return false, "bracket" end
    if rider and AT.Reports(rider) >= C.UNPAID_LIMIT then return false, "blocked" end
    local rated = rider and db.myPaxRatings[AT.norm(rider) or ""]
    if rated and rated.stars <= 1 then return false, "blocked" end
    return true
end

-- ---------------------------------------------------------------------------
-- driver: a rider asks (broadcast) - only a driver who can take him answers, nobody says no

function AT.OnQueueQuery(sender, f)
    local id, bgId, lvl, bracket, fac, realm = f[3], f[4], tonumber(f[5]), f[6], f[7], f[8]
    if not (id and bgId and AT.BgById[bgId] and bracket) then return end
    if AT.SameLoose(sender, AT.FullName("player")) then return end
    if AT.OtherFactionCode(fac) or AT.OtherRealm(realm) then return end
    if AT.BgBracket(bgId, lvl) ~= bracket then return end
    local key = id .. ";" .. (AT.norm(sender) or "")
    if AT.qd.answered[key] then return end
    local ok, why = canDrive(bgId, bracket, sender)
    if not ok then AT.Log("queue", "not answered", sender, why); return end
    AT.qd.answered[key] = GetTime()
    local avg, n = AT.MyRating()
    AT.Send(sender, "QO", id, AT.QueuePrice(), select(2, UnitClass("player")), AT.RulesCode(), AT.VERSION, myLevel(), bgId,
        avg and math.floor(avg * 10 + 0.5) or 0, n or 0)
    AT.Log("queue", "offer", sender, bgId)
    AT.Stat("queueOffers")
end

local function journalJob(j, result, why)
    if j.journaled then return end
    j.journaled = true
    AT.Journal({ role = "host", how = "queue", stop = j.bg, other = j.name, price = j.price, result = result, why = why,
        wait = math.floor(GetTime() - (j.at or GetTime())) })
end

local function dropJob(j, why, tell)
    if AT.qd.job ~= j then return end
    if j.state ~= "queued" then journalJob(j, "removed", why) end
    if tell then AT.Send(j.name, "X", j.id) end
    AT.qd.job = nil
    AT.Log("queue", "job dropped", j.name, why)
    AT.Refresh()
end

-- The rider took my offer (his "A" carries the battleground). Returns true when it was a queue ride.
function AT.OnQueueAccept(sender, id, stopId, from)
    if not (stopId and AT.BgById[stopId]) then return false end
    local j = AT.qd.job
    if j and j.id == id and AT.Same(j.name, sender) then return true end
    local ok, why = canDrive(stopId, AT.BgBracket(stopId, myLevel()), sender)
    if not ok then
        AT.Send(sender, "N", id, why, select(2, UnitClass("player")), "-")
        return true
    end
    j = { name = sender, id = id, bg = stopId, price = AT.QueuePrice(), at = GetTime(), from = (from and from ~= "" and from ~= "-") and from or nil,
          state = "accepted" }
    AT.qd.job = j
    if AT.BarOpenForAction then AT.BarOpenForAction() end
    AT.Alert(AT.LF("Queue ride: |cffffffff%s|r wants %s (%s). Click Invite on the bar.", AT.Short(sender), bgName(stopId), AT.Money(j.price)),
        { r = 1, g = 0.82, b = 0 })
    AT.Stat("queueRiders")
    AT.Log("queue", "accepted", sender, stopId)
    C_Timer.After(C.QUEUE_INVITE_WAIT or 90, function()
        if AT.qd.job == j and j.state == "accepted" and not j.invitedAt then dropJob(j, "not invited in time", true) end
    end)
    AT.Refresh()
    return true
end

-- From the Invite click on the bar
function AT.QueueInvite()
    local j = AT.qd.job
    if not j or j.state ~= "accepted" then return end
    local inv = (C_PartyInfo and C_PartyInfo.InviteUnit) or InviteUnit
    if inv then pcall(inv, j.name) end
    j.invitedAt = GetTime()
    AT.Send(j.name, "I", j.id)
    AT.Status(AT.LF("Invited |cffffffff%s|r. When he is in your group: open the battlemaster and press Join as Group.", AT.Short(j.name)))
    C_Timer.After(60, function()
        if AT.qd.job == j and j.state == "accepted" then dropJob(j, "never joined the group", true) end
    end)
    AT.Refresh()
end

-- From the Drop click: the driver gives the ride up
function AT.QueueDrop()
    local j = AT.qd.job
    if not j then return end
    if j.state == "queued" then AT.qd.job = nil; AT.Refresh(); return end
    dropJob(j, "dropped by the driver", true)
    AT.Say(AT.LF("You dropped the queue ride of %s.", AT.Short(j.name)))
end

-- From the Leave group click, after the rider is queued
function AT.QueueLeaveGroup()
    local j = AT.qd.job
    local leave = (C_PartyInfo and C_PartyInfo.LeaveParty) or LeaveParty
    if leave then pcall(leave) end
    if j and j.state == "queued" then
        AT.qd.job = nil
        AT.Status(j.price > 0 and AT.LF("Queue ride done. %s pays you %s by mail.", AT.Short(j.name), AT.Money(j.price))
            or AT.LF("Queue ride done - a free one for %s.", AT.Short(j.name)))
    end
    AT.Refresh()
end

-- The rider says the game put him in the queue: the ride is done for both
local function onQueued(sender, f)
    local j = AT.qd.job
    if not (j and j.id == f[3] and AT.Same(j.name, sender)) or j.state == "queued" then return end
    j.state, j.queuedAt = "queued", GetTime()
    local db = AzerothTaxiDB
    -- the fare comes later, by mail (QP): it counts when he says he sent it
    db.rides[#db.rides + 1] = { t = time(), stop = j.bg, fare = 0, shard = 0, lock = 0, helper = 0, helpers = 0, passenger = j.name,
                                from = j.from, wait = math.floor(GetTime() - j.at), kind = "queue", id = j.id, due = j.price }
    while #db.rides > 3000 do table.remove(db.rides, 1) end
    journalJob(j, j.price > 0 and "queued" or "paid", j.price > 0 and "paid by mail later" or nil)
    AT.Stat("queuesGiven")
    AT.rateable[j.id] = j.name
    table.insert(AT.host.toRate, { name = j.name, id = j.id, t = GetTime() })
    while #AT.host.toRate > 5 do table.remove(AT.host.toRate, 1) end
    AT.ToRateAdd(j.id, j.name, "passenger")
    AT.Alert(AT.LF("%s is in the queue for %s. Click Leave group on the bar.", AT.Short(j.name), bgName(j.bg)), { r = 0.4, g = 1, b = 0.4 })
    AT.Status(L["You are in the queue too: leave it (the battleground icon at the minimap) if you do not want to play."])
    AT.Refresh()
end

local function onMailPaid(sender, f)
    local amount = tonumber(f[4]) or 0
    if amount <= 0 then return end
    for i = #AzerothTaxiDB.rides, math.max(1, #AzerothTaxiDB.rides - 50), -1 do
        local r = AzerothTaxiDB.rides[i]
        if r.kind == "queue" and r.id == f[3] and AT.Same(r.passenger, sender) and not r.mailPaid then
            r.mailPaid, r.fare, r.lock = true, amount, amount
            if AT.session then AT.session.gold = (AT.session.gold or 0) + amount end
            AT.Say(AT.LF("|cffffffff%s|r sent you %s by mail for the queue (mail with gold can take up to an hour).", AT.Short(sender), AT.Money(amount)))
            AT.Refresh()
            return
        end
    end
end

-- The rider cancelled (X)
function AT.OnQueueCancel(sender, id)
    local j = AT.qd.job
    if j and j.id == id and AT.Same(j.name, sender) and j.state ~= "queued" then
        dropJob(j, "cancelled", false)
        AT.Say(AT.LF("%s cancelled the queue ride.", AT.Short(sender)))
    end
end

-- ---------------------------------------------------------------------------
-- rider

-- The battlegrounds the game has me queued for: [client's name] = true
local function queuedNames()
    local t = {}
    if not GetBattlefieldStatus then return t end
    local n = (GetMaxBattlefieldID and GetMaxBattlefieldID()) or MAX_BATTLEFIELD_QUEUES or 3
    for i = 1, n do
        local ok, status, map = pcall(GetBattlefieldStatus, i)
        if ok and (status == "queued" or status == "confirm" or status == "active") and type(map) == "string" and not AT.isSecret(map) then
            t[map] = true
        end
    end
    return t
end

-- Queued for this battleground? The English name, or (other languages) a queue that was not there when
-- the ride started - the only queue the driver can have added.
function AT.QueuedFor(stop, before)
    for name in pairs(queuedNames()) do
        if name == stop.name then return name end
        if before and not before[name] then return name end
    end
    return nil
end

local function noDriver(r)
    r.burst.stopped = true
    local msg = AT.LF("No queue driver for %s in your bracket (%s) right now. Try again in a moment.", r.stop.name, r.bracket)
    if r.outdated > 0 then msg = msg .. " " .. AT.LF("%s taxi(s) run another version.", r.outdated) end
    AT.RideEnd("failed", msg)
    AT.Log("queue", "no driver", r.stop.id, r.bracket)
end

-- From a click on a battleground in the list
function AT.StartQueueRide(bgId)
    local stop = AT.BgById[bgId]
    if not stop then return end
    if AT.BarOpenForAction then AT.BarOpenForAction() end
    if AT.sim and AT.EndSimForReal then AT.EndSimForReal() end
    local lvl = myLevel()
    local bracket = AT.BgBracket(bgId, lvl)
    if not bracket then AT.Say(AT.LF("%s opens at level %s.", stop.name, stop.min)); return end
    if AT.QueuedFor(stop) then AT.Say(AT.LF("You are already in the queue for %s.", stop.name)); return end
    if AT.RideActive() then AT.CancelRide(true) end
    local r = { id = AT.NewId(), stop = stop, state = "search", at = GetTime(), users = 0, offers = {}, tried = {}, outdated = 0,
                from = AT.str(GetRealZoneText and GetRealZoneText()) or "?", how = "queue", bracket = bracket, fromBook = 0,
                burst = { queue = {}, asked = {}, sent = 0, found = 0, fields = {}, stopped = true }, before = queuedNames() }
    AT.ride = r
    local net = AT.SendNet("BQ", r.id, bgId, lvl, bracket, AT.MyFaction(), AT.MyRealm())
    AT.SendGuild("BQ", r.id, bgId, lvl, bracket, AT.MyFaction(), AT.MyRealm())
    r.burst.sent = 1
    if not net then AT.Say(L["You are not in the taxi network yet - only your guild was asked. Try again in a minute."]) end
    -- in a group: the driver has to invite me; once one is found the addon asks to leave it (as for summons)
    if IsInGroup() then r.mustLeave = true end
    AT.Stat("queueSearches")
    AT.Log("queue", "search", bgId, bracket)
    C_Timer.After(C.SEARCH_TIMEOUT, function() if AT.ride == r and r.state == "search" then noDriver(r) end end)
    AT.Refresh()
end

local function onOffer(sender, f)
    local r = AT.ride
    local id, price, rules, ver, lvl, bgId = f[3], tonumber(f[4]) or -1, f[6], f[7], tonumber(f[8]), f[9]
    if AT.SeenVersion then AT.SeenVersion(ver, sender) end
    if not (r and r.how == "queue" and r.id == id and (r.state == "search" or r.state == "offers")) then return end
    if rules ~= AT.RulesCode() or price < 0 then r.outdated = r.outdated + 1; return end
    if bgId ~= r.stop.id or AT.BgBracket(bgId, lvl) ~= r.bracket then return end   -- another bracket: the group queue would fail
    local rating = tonumber(f[10]) and tonumber(f[10]) > 0 and tonumber(f[10]) / 10 or nil
    r.users = r.users + 1
    r.offers[#r.offers + 1] = { name = sender, price = price, helpers = C.HELPERS, queue = 0, shards = 0, kind = "queue",
                                rating = rating, ratings = tonumber(f[11]) or 0, level = lvl }
    if r.state == "search" then
        r.state = "offers"
        C_Timer.After(C.OFFER_WINDOW, AT.TakeBest)
    end
    AT.Refresh()
end

-- The game put me in the queue (with the driver's group): the ride is done
local function queuedDone(r)
    local d = AzerothTaxiDB
    local price = r.chosen.price or 0
    r.queuedAt = GetTime()
    -- remember the game's name of this queue: when it pops ("confirm") the rider hears that the ride worked
    AT.qd.rode = AT.qd.rode or {}
    AT.qd.rode[r.id] = { name = AT.QueuedFor(r.stop, r.before) or r.stop.name, bg = r.stop.id, at = GetTime() }
    AT.Send(r.chosen.name, "QD", r.id, r.stop.id)
    AT.myRides[r.id] = r.chosen.name
    AT.ToRateAdd(r.id, r.chosen.name, "driver")
    AT.Stat("queuesTaken")
    r.journaled = true
    AT.Journal({ role = "passenger", how = "queue", stop = r.stop.id, other = r.chosen.name, price = price, result = price > 0 and "queued" or "paid",
        why = price > 0 and "pay by mail" or nil, wait = math.floor(GetTime() - r.at) })
    local msg
    if price > 0 then
        d.mailDue = d.mailDue or {}
        d.mailDue[r.id] = { to = r.chosen.name, amount = price, bg = r.stop.id, t = time() }
        msg = AT.LF("You are in the queue for %s. Send %s to %s by mail - at a mailbox the letter is filled in for you.",
            r.stop.name, AT.Money(price), AT.Short(r.chosen.name))
    else
        d.trips[#d.trips + 1] = { t = time(), stop = r.stop.id, fare = 0, driver = r.chosen.name, from = r.from,
                                  wait = math.floor(GetTime() - r.at), kind = "queue" }
        msg = AT.LF("You are in the queue for %s - a free ride with %s. Have fun!", r.stop.name, AT.Short(r.chosen.name))
    end
    AT.Alert(AT.LF("In the queue for %s!", r.stop.name), { r = 0.4, g = 1, b = 0.4 })
    AT.RideEnd("paid", msg)
    AT.ClearRideLater(r)
end

-- A queue I got by a queue ride is ready (the game's "Enter Battle"): say once that it worked.
-- Forgotten when the queue is gone (entered, left or expired).
local function rodeQueueCheck()
    local rode = AT.qd.rode
    if not (rode and next(rode) and GetBattlefieldStatus) then return end
    local status = {}
    local n = (GetMaxBattlefieldID and GetMaxBattlefieldID()) or MAX_BATTLEFIELD_QUEUES or 3
    for i = 1, n do
        local ok, st, map = pcall(GetBattlefieldStatus, i)
        if ok and type(map) == "string" and not AT.isSecret(map) then status[map] = st end
    end
    for id, e in pairs(rode) do
        local st = status[e.name]
        if st == "confirm" and not e.told then
            e.told = true
            AT.Alert(L["Your queue ride worked - the battleground is ready!"], { r = 0.4, g = 1, b = 0.4 })
        elseif st ~= "queued" and st ~= "confirm" and GetTime() - (e.at or 0) > 5 then
            rode[id] = nil
        end
    end
end
AT.QueueRodeCheck = rodeQueueCheck

local function riderCheck()
    local r = AT.ride
    if not (r and r.how == "queue" and r.chosen and (r.state == "group" or r.state == "accepted")) then return end
    if AT.QueuedFor(r.stop, r.before) then queuedDone(r) end
end
AT.QueueRiderCheck = riderCheck

-- ---------------------------------------------------------------------------
-- paying by mail: the addon fills the letter in, the player presses Send

function AT.MailDue(id)
    local due = AzerothTaxiDB and AzerothTaxiDB.mailDue
    if not due then return nil end
    if id then return due[id] end
    local best, bestId
    for k, e in pairs(due) do if not best or (e.t or 0) < (best.t or 0) then best, bestId = e, k end end
    return best, bestId
end

local function fillMail(e)
    if not e then return false end
    if MailFrameTab_OnClick then pcall(MailFrameTab_OnClick, MailFrameTab2, 2) end   -- the Send Mail tab
    if SendMailNameEditBox and SendMailNameEditBox.SetText then SendMailNameEditBox:SetText(e.to) end
    if SendMailSubjectEditBox and SendMailSubjectEditBox.SetText then SendMailSubjectEditBox:SetText("Azeroth Taxi") end
    if SendMailBodyEditBox and SendMailBodyEditBox.SetText then
        SendMailBodyEditBox:SetText("Battleground queue (" .. bgName(e.bg) .. ") - thank you!")   -- read by the driver: English
    end
    if SendMailRadioButton_OnClick then pcall(SendMailRadioButton_OnClick, 1) end   -- "Send money", not COD
    if MoneyInputFrame_SetCopper and SendMailMoney then pcall(MoneyInputFrame_SetCopper, SendMailMoney, e.amount) end
    AT.qd.filled = e
    AT.Say(AT.LF("Mail to %s filled in: %s. Check it and press Send.", e.to, AT.Money(e.amount)))
    return true
end
AT.FillQueueMail = fillMail

-- From the Pay by mail click
function AT.PayByMail(id)
    local e = AT.MailDue(id)
    if not e then return end
    if AT.qd.mailOpen then fillMail(e)
    else AT.Say(AT.LF("Go to a mailbox: the letter to %s (%s) is filled in for you there - you press Send.", e.to, AT.Money(e.amount))) end
end

local function mailPaid(id, e, money)
    local d = AzerothTaxiDB
    d.mailDue[id] = nil
    AT.Send(e.to, "QP", id, money)
    d.trips[#d.trips + 1] = { t = time(), stop = e.bg, fare = money, driver = e.to, kind = "queue" }
    AT.Stat("queueMailPaid")
    AT.Status(AT.LF("You paid %s to |cffffffff%s|r by mail.", AT.Money(money), AT.Short(e.to)))
    local r = AT.ride
    if r and r.id == id then r.mailPaid = true; r.msg = AT.LF("Paid %s by mail. Have fun!", AT.Money(money)) end
    AT.qd.filled = nil
    AT.Refresh()
end

-- the game's Send button: remember what goes out; the success event says it went
local function onSendMail(to, subject)
    local money = GetSendMailMoney and GetSendMailMoney() or 0
    AT.qd.sending = { to = to, money = tonumber(money) or 0 }
end
if hooksecurefunc and SendMail then pcall(hooksecurefunc, "SendMail", onSendMail) end

local function onMailSent()
    local s = AT.qd.sending
    AT.qd.sending = nil
    local due = AzerothTaxiDB.mailDue
    if not (s and due and type(s.to) == "string" and s.money > 0) then return end
    for id, e in pairs(due) do
        if AT.SameLoose(s.to, e.to) then mailPaid(id, e, s.money); return end
    end
end
AT.OnQueueMailSent = onMailSent

-- ---------------------------------------------------------------------------
-- messages and events

function AT.OnQueueMessage(kind, sender, f)
    if kind == "BQ" then AT.OnQueueQuery(sender, f)
    elseif kind == "QO" then onOffer(sender, f)
    elseif kind == "QD" then onQueued(sender, f)
    elseif kind == "QP" then onMailPaid(sender, f) end
end

local function onRoster()
    local j = AT.qd.job
    if not j then return end
    local unit = AT.UnitOf(j.name)
    if unit and j.state == "accepted" then
        j.state, j.groupAt = "group", GetTime()
        AT.Alert(AT.LF("%s is in your group: open the battlemaster and press Join as Group.", AT.Short(j.name)), { r = 1, g = 0.82, b = 0 })
        AT.Refresh()
    elseif not unit and j.state == "group" then
        dropJob(j, "left the group before the queue", false)
        AT.Say(AT.LF("%s left the group before the queue.", AT.Short(j.name)))
    elseif not unit and j.state == "queued" then
        AT.qd.job = nil   -- the group is gone (he or I left): done
        AT.Refresh()
    end
end

local frame = CreateFrame("Frame")
for _, ev in ipairs({ "PLAYER_LOGIN", "UPDATE_BATTLEFIELD_STATUS", "BATTLEFIELDS_SHOW", "MAIL_SHOW", "MAIL_CLOSED",
                      "MAIL_SEND_SUCCESS", "MAIL_FAILED", "GROUP_ROSTER_UPDATE", "GROUP_LEFT" }) do
    pcall(frame.RegisterEvent, frame, ev)
end
frame:SetScript("OnEvent", function(_, ev, ...)
    AT.Safe("queue " .. ev, function()
        if ev == "PLAYER_LOGIN" then
            local due = AzerothTaxiDB.mailDue
            if due then for id, e in pairs(due) do if time() - (e.t or 0) > 7 * 86400 then due[id] = nil end end end
        elseif ev == "UPDATE_BATTLEFIELD_STATUS" then
            riderCheck()
            rodeQueueCheck()
        elseif ev == "BATTLEFIELDS_SHOW" then
            AT.qd.battlemasterAt = GetTime()
            AT.Refresh()
        elseif ev == "MAIL_SHOW" then
            AT.qd.mailOpen = true
            local e = AT.MailDue()
            if e then C_Timer.After(0.3, function() if AT.qd.mailOpen then fillMail(e) end end) end
        elseif ev == "MAIL_CLOSED" then
            AT.qd.mailOpen = false
        elseif ev == "MAIL_SEND_SUCCESS" then
            onMailSent()
        elseif ev == "MAIL_FAILED" then
            AT.qd.sending = nil
        elseif ev == "GROUP_ROSTER_UPDATE" or ev == "GROUP_LEFT" then
            onRoster()
            riderCheck()
        end
    end)
end)
