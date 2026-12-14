-- Azeroth Taxi side of TaxiLink (TaxiLink.lua): overflow between taxi addons on the same ruleset.
-- Off until the player types /taxi link on (a proposal for the Voidtaxi team, not a release feature yet).
--
--   As a warlock host: my stop is shown to partner addons; their riders can ask me, and get my invite,
--   my summon and pay me by trade like anyone in my queue.
--   As a traveller: when no Azeroth Taxi warlock serves a stop, the "No taxi" line names a partner that
--   does; /taxi link ride asks them (from my own command, never by itself).

local _, AT = ...
if not (AT and TaxiLink) then return end

local function db() return AzerothTaxiDB or {} end
local function on() return db().linkOn == true end

local link
local function money(c) return AT.Money and AT.Money(c) or (tostring(c) .. "c") end

-- the stop I serve now, as a TaxiLink stop
local function myStops()
    if not (AT.MyStatus and AT.HostKind) then return {} end
    local role, st, state = AT.MyStatus()
    if role ~= "W" or not st or not st.map then return {} end
    local q = AT.host and #AT.host.queue or 0
    local s = {
        id = st.id, name = st.name, map = st.map, x = st.x or 0.5, y = st.y or 0.5, kind = "summon",
        price = AT.MyPrice and AT.MyPrice() or 0,
        state = (state == "X" and "f") or (q >= 3 and "b") or "o",
        wait = (AT.UsualWait and AT.UsualWait() or 60) * math.max(1, q),
    }
    if s.state == "f" then return {} end
    return { s }
end

local lastSig
local function publish(force)
    if not (link and on()) then return end
    local stops = myStops()
    local sig = #stops > 0 and (stops[1].id .. stops[1].price .. stops[1].state) or "-"
    if force or sig ~= lastSig then
        lastSig = sig
        link:Publish(stops)
    end
end

-- a partner stop near one of my stops (same map, within a few % of it), from another addon only
function AT.PartnerOffer(stop)
    if not (link and on() and stop and stop.map) then return nil end
    local s, handler = link:Near(stop.map, stop.x or 0.5, stop.y or 0.5, true)
    if not s or s.kind ~= "summon" or s.state == "f" then return nil end
    local b = link:Stops()[handler]
    return { handler = handler, addon = b and b.addon or "partner", stopId = s.id, name = s.name, price = s.price,
             wait = s.wait, ourStop = stop.id }
end

local function start()
    if link then return end
    link = TaxiLink:New("Azeroth Taxi", {
        onRequest = function(rider, req)
            if not on() then return end
            local state = AT.AddPartnerPassenger and AT.AddPartnerPassenger(rider, req.stopId, req.rid, "TaxiLink") or "no"
            local note = state == "invited" and ("Azeroth Taxi warlock " .. (UnitName("player") or "") .. " invites you. Fare "
                .. money(AT.MyPrice and AT.MyPrice() or 0) .. " by trade after the summon.")
                or state == "full" and "Queue full, try again in a few minutes." or "Can't take you right now."
            link:Answer(rider, req.rid, state, note)
            publish(true)
        end,
        onAnswer = function(provider, rid, state, note)
            if not on() then return end
            local p = AT.partnerAsk
            if not (p and p.rid == rid) then return end
            local color = (state == "ok" or state == "invited" or state == "queued") and "|cff59d9bf" or "|cffff8080"
            AT.Say(color .. provider .. "|r (" .. (p.addon or "partner") .. "): " .. tostring(note ~= "" and note or state))
            if state == "invited" or state == "ok" or state == "queued" then
                AT.partnerAsk.accepted = true   -- his invite is a normal invite: accept it in the game's popup
            end
        end,
        onFloor = function(sender, kind, copper)
            local d = db()
            d.linkFloor = d.linkFloor or {}
            d.linkFloor[kind] = { copper = copper, from = sender, at = time() }
        end,
    })
    C_Timer.NewTicker(15, function() publish(false) end)
end

function AT.LinkCommand(rest)
    local d = db()
    local cmd = string.lower(string.match(rest or "", "^(%S*)") or "")
    if cmd == "on" then
        d.linkOn = true; start(); TaxiLink.Join(); publish(true)
        AT.Say("TaxiLink |cff59d9bfon|r: partner taxi addons on your ruleset see your stop, and you see theirs.")
    elseif cmd == "off" then
        if link then link:Publish({}) end
        d.linkOn = false
        AT.Say("TaxiLink |cffff6666off|r.")
    elseif cmd == "ride" then
        local p = AT.lastPartnerOffer
        if not (on() and link and p) then AT.Say("No partner taxi to ask. Search a stop first.") return end
        local size = IsInGroup() and GetNumGroupMembers() or 1
        local rid = link:Request(p.handler, p.stopId, size, p.price)
        AT.partnerAsk = { rid = rid, handler = p.handler, addon = p.addon, at = GetTime() }
        AT.Say("Asked |cffc9a3ff" .. p.addon .. "|r (" .. p.handler .. ") for " .. (p.name or p.stopId) .. ", "
            .. money(p.price) .. ". Accept their invite when it comes; pay on arrival.")
    else
        local n = 0
        if link and on() then
            for handler, b in pairs(link:Stops()) do
                for _, s in ipairs(b.stops) do
                    if b.addon ~= "Azeroth Taxi" then
                        n = n + 1
                        AT.Say(string.format("  %s - %s, %s (%s, %s)", b.addon, s.name, money(s.price), handler,
                            s.state == "o" and "free" or s.state == "b" and "busy" or "full"))
                    end
                end
            end
        end
        AT.Say("TaxiLink is " .. (on() and "|cff59d9bfon|r" or "|cffff6666off|r") .. " - " .. n .. " partner stop(s) on your ruleset ("
            .. TaxiLink.Ruleset() .. "). /taxi link on | off | ride")
    end
end

-- after login: back on if it was on
local f = CreateFrame("Frame")
f:RegisterEvent("PLAYER_LOGIN")
f:SetScript("OnEvent", function() C_Timer.After(8, function() if on() then start(); publish(true) end end) end)
