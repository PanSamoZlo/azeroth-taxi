-- Azeroth Taxi - "Ask a player nearby": a warlock short of helpers asks ONE player without the addon,
-- with ONE whisper, per click. This is an extra, next to the addon's own helper system (Find helpers,
-- helper requests, Helper on by default) - that one stays exactly as it is and is always tried first.
-- Rules: one whisper per click, to one named player, never in a batch or on a timer; each player once an
-- hour at most; a "yes" reply is invited at once (or by the Invite button when he cannot invite); the helper's share is paid by trade, by the warlock.

local ADDON, AT = ...
local C = AT.Config
local L = AT.L

AT.ask = { asked = {}, yes = {}, whoBurst = nil, whoAt = nil }

local ASK_TTL = 3600      -- a player asked is not asked again for an hour (much longer than one ride)
local YES_TTL = 180       -- a "yes" waits this long for the warlock's Invite
local YES = { yes = true, y = true, ye = true, yea = true, yeah = true, yep = true, ya = true, ok = true, okay = true, k = true, kk = true,
              sure = true, inv = true, invite = true, np = true, ["+"] = true }
local NO = { no = true, n = true, nope = true, nah = true, busy = true }

local function key(name) return AT.norm(name) end

-- Shown when a warlock hosts and has fewer than two helpers (the addon's Find helpers stays next to it)
function AT.AskNearbyAvailable()
    local db = AzerothTaxiDB
    return db and db.taxiOn and AT.HostKind() == "warlock" and AT.HelperCount() < C.HELPERS or false
end

local function askedEntry(name)
    local k = key(name)
    if not k then return nil end
    local e = AT.ask.asked[k]
    if e and time() - e.t < ASK_TTL then return e end
    -- the whisper's sender may come without the surname or with a realm: match loosely
    for _, x in pairs(AT.ask.asked) do
        if time() - x.t < ASK_TTL and AT.SameLoose(x.name, name) then return x end
    end
    return nil
end

-- known to run Azeroth Taxi: they get the addon's own helper request instead
local function hasAddon(k)
    return (AT.hosts and AT.hosts[k]) or (AT.online and AT.online[k]) or (AzerothTaxiDB.book and AzerothTaxiDB.book[k]) or false
end

local function nameOk(name)
    local k = key(name)
    if not k or AT.SameLoose(name, AT.FullName("player")) then return false end
    if askedEntry(name) then return false end                 -- once per ride (an hour)
    if AT.UnitOf(name) then return false end                  -- in my group already (helper or passenger)
    if AT.host.helpers[k] then return false end               -- already a helper
    if hasAddon(k) then return false end
    return true
end

local function unitOk(unit)
    local function v(fn, ...) if not fn then return nil end local ok, r = pcall(fn, ...); if ok and not AT.isSecret(r) then return r end return nil end
    if not v(UnitExists, unit) or not v(UnitIsPlayer, unit) then return false end
    if v(UnitIsUnit, unit, "player") then return false end
    if UnitIsFriend and not v(UnitIsFriend, "player", unit) then return false end
    if v(UnitIsDeadOrGhost, unit) or v(UnitAffectingCombat, unit) then return false end
    if UnitIsAFK and v(UnitIsAFK, unit) then return false end
    if UnitIsConnected and v(UnitIsConnected, unit) == false then return false end
    if UnitInParty and v(UnitInParty, unit) then return false end
    return true
end

-- One player to ask: the target, then friendly players on screen (nameplates), then the /who list of
-- this zone the warlock asked for with an earlier click. Returns name, "screen"/"who".
function AT.AskPick()
    local units = { "target" }
    if C_NamePlate and C_NamePlate.GetNamePlates then
        local ok, plates = pcall(C_NamePlate.GetNamePlates)
        if ok and type(plates) == "table" then
            for _, p in ipairs(plates) do
                local u = p.namePlateUnitToken or (p.UnitFrame and p.UnitFrame.unit)
                if type(u) == "string" then units[#units + 1] = u end
            end
        end
    end
    for _, u in ipairs(units) do
        if unitOk(u) then
            local name = AT.FullName(u)
            if name and nameOk(name) then return name, "screen" end
        end
    end
    local b = AT.ask.whoBurst
    if b and GetTime() - (AT.ask.whoAt or 0) < 600 then
        for _, name in ipairs(b.queue) do
            if nameOk(name) then return name, "who" end
        end
    end
    return nil
end

-- The whisper (English: realms mix languages). share = the helper's part of one summon.
function AT.AskText(share)
    if share and share > 0 then
        return "Hi! Could you click my summoning portal for a minute? You get " .. AT.Money(share) .. " of the fare. Reply 'yes' and I'll invite you."
    end
    return "Hi! Could you click my summoning portal for a minute? Reply 'yes' and I'll invite you."
end

-- From the "Ask a player nearby" click: at most one whisper, to one player.
function AT.AskNearby()
    if AT.InClick and not AT.InClick() then return end            -- never from a timer or a message
    if AT.ask.clickAt and AT.ask.clickAt == GetTime() then return end   -- one click, one whisper
    AT.ask.clickAt = GetTime()
    if not AT.AskNearbyAvailable() then
        AT.Say(L["Ask a player nearby works while you host summons and need helpers."])
        return
    end
    local name = AT.AskPick()
    if not name then
        -- nobody on screen: a /who of this zone (this click), the next click asks one of them
        local zone = AT.str(GetRealZoneText and GetRealZoneText())
        if zone and AT.WhoAsk and (not AT.ask.whoAt or GetTime() - AT.ask.whoAt > 30) then
            local b = { queue = {}, asked = {}, sent = 0, found = 0, fields = {}, stopped = true }   -- stopped: names only, nothing is sent
            if AT.WhoAsk({ zone = zone }, nil, b, nil) then
                AT.ask.whoBurst, AT.ask.whoAt = b, GetTime()
                AT.Say(L["Nobody to ask on your screen - searching your zone (/who). Click again in a moment."])
                return
            end
        end
        AT.Say(L["Nobody new to ask near you right now. Try again in a while."])
        return
    end
    local _, _, share = AT.SplitSummon(AT.MyPrice())
    local ok = SendChatMessage and pcall(SendChatMessage, AT.AskText(share), "WHISPER", nil, name)
    AT.ask.asked[key(name)] = { name = name, t = time() }
    AT.Stat("askNearby")
    AT.Log("ask", ok and "whispered" or "whisper failed", name)
    AT.Say(AT.LF("Asked |cffffffff%s|r (one whisper). If he answers yes, Invite shows on your bar.", name))
    AT.Refresh()
end

-- The first "yes" still waiting for the warlock's Invite (or nil)
function AT.AskYes()
    for i = #AT.ask.yes, 1, -1 do
        local y = AT.ask.yes[i]
        if time() - y.t > YES_TTL or AT.UnitOf(y.name) then table.remove(AT.ask.yes, i) end
    end
    return AT.ask.yes[1]
end

-- From the "Invite" click after a yes
function AT.AskInvite(name)
    local y = AT.AskYes()
    name = name or (y and y.name)
    if not name then return end
    for i = #AT.ask.yes, 1, -1 do if AT.SameLoose(AT.ask.yes[i].name, name) then table.remove(AT.ask.yes, i) end end
    local inv = (C_PartyInfo and C_PartyInfo.InviteUnit) or InviteUnit
    if inv then pcall(inv, name) end
    AT.host.helpers[key(name)] = { name = name, invitedAt = GetTime(), noAddon = true }
    local _, _, share = AT.SplitSummon(AT.MyPrice())
    AT.Say(AT.LF("Invited |cffffffff%s|r as a helper. He has no Azeroth Taxi: tell him when to click your portal, and pay his share by trade (%s per summon).",
        name, AT.Money(share)))
    AT.Refresh()
end

local function onWhisper(text, sender)
    if type(text) ~= "string" or type(sender) ~= "string" or AT.isSecret(text) or AT.isSecret(sender) then return end
    local e = askedEntry(sender)
    if not e or e.answered then return end
    local word = string.lower(string.match(text, "^%s*([%w%+]+)") or "")
    if YES[word] then
        e.answered = "yes"
        table.insert(AT.ask.yes, { name = e.name, t = time() })
        AT.Log("ask", "yes", e.name)
        -- he asked to be invited: invite him right away (an invite is not a protected action), as players expect
        if not (IsInGroup() and not UnitIsGroupLeader("player")) and AzerothTaxiDB and AzerothTaxiDB.taxiOn then
            AT.Alert(AT.LF("%s said yes - invited to your group.", AT.Short(e.name)), { r = 0.35, g = 0.85, b = 0.75 })
            AT.AskInvite(e.name)
        else
            if AT.BarOpenForAction then AT.BarOpenForAction() end
            AT.Alert(AT.LF("%s said yes - click Invite on your bar.", AT.Short(e.name)), { r = 0.35, g = 0.85, b = 0.75 })
            AT.Refresh()
        end
    elseif NO[word] then
        e.answered = "no"
        AT.Say(AT.LF("%s cannot help now.", AT.Short(e.name)))
    end
end
AT.OnAskWhisper = onWhisper

local frame = CreateFrame("Frame")
pcall(frame.RegisterEvent, frame, "CHAT_MSG_WHISPER")
frame:SetScript("OnEvent", function(_, ev, text, sender)
    AT.Safe("ask " .. ev, onWhisper, text, sender)
end)
