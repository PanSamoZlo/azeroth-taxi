-- TaxiLink: a small open protocol that lets two taxi addons (Azeroth Taxi, Voidtaxi, any other) pass
-- overflow riders to each other on the same ruleset. Drop-in library: each addon ships its own copy;
-- the newest copy loaded wins (TaxiLink.MINOR).
--
-- What travels (hidden addon messages only, nothing is ever posted in chat):
--   S  stops a provider can serve right now     channel "TaxiLinkNet", every 60 s while it serves
--   O  a rider's request for one of those stops whisper to the provider's handler, only after the rider clicks
--   K  the provider's answer to O               whisper back to the rider
--   F  a price floor per kind of ride           channel, when a provider changes it
-- Every message carries the ruleset key (realm id + faction). Custom channels reach every ruleset of the
-- region, so anything from another ruleset is dropped on arrival.
--
-- Message shapes (fields joined by "~", 250 bytes at most):
--   TL1~S~<rk>~<handler>~<addon>~<stop>[,<stop>...]     stop = id:name:map:x:y:kind:price:state:wait
--        x, y in thousandths of the map; kind summon|portal; price in copper; state o|b|f (open, busy, full);
--        wait = seconds until the next free summon
--   TL1~O~<rk>~<rid>~<stopId>~<size>~<maxPrice>          (the sender is the rider; size = riders in his group)
--   TL1~K~<rk>~<rid>~<state>~<note>                      state ok|queued|invited|full|no
--   TL1~F~<rk>~<kind>~<copper>                           the lowest fare this provider agrees to show
--
-- Usage:
--   local L = TaxiLink:New("Azeroth Taxi", { onStops = fn(handler, addon, stops), onRequest = fn(rider, req),
--                                            onAnswer = fn(provider, rid, state, note), onFloor = fn(sender, kind, copper) })
--   L:Publish({ {id=, name=, map=, x=, y=, kind=, price=, state=, wait=}, ... })   -- as a provider
--   L:Request(handler, stopId, size, maxPrice) -> rid                                -- as a rider (from a click)
--   L:Answer(rider, rid, state, note)                                               -- as a provider
--   L:Floor(kind, copper)
--   L:Stops() -> { [handler] = { addon=, at=, stops={...} } } (fresh ones only)

local MINOR = 1
if TaxiLink and (TaxiLink.MINOR or 0) >= MINOR then return end

TaxiLink = TaxiLink or {}
local TL = TaxiLink
TL.MINOR = MINOR
TL.PREFIX = "TaxiLink"
TL.CHANNEL = "TaxiLinkNet"
TL.VER = "TL1"
TL.STALE = 150            -- a provider's stops count for this long after its last S
TL.links = TL.links or {}
TL.board = TL.board or {}  -- [handler] = { addon, at, stops }

local function secret(v)
    return issecretvalue and issecretvalue(v) or false
end
local function short(name)
    if type(name) ~= "string" then return nil end
    return (string.match(name, "^([^%-]+)") or name)
end
local function clean(s, n)
    s = tostring(s or ""):gsub("[~:,|\n]", " ")
    return string.sub(s, 1, n or 24)
end

-- realm id + faction: the only players a rider can actually be invited and summoned by
function TL.Ruleset()
    local ok, id = pcall(function() return GetRealmID and GetRealmID() end)
    local realm = (ok and type(id) == "number" and id > 0) and ("r" .. id)
        or tostring((GetNormalizedRealmName and GetNormalizedRealmName()) or "-"):gsub("[~:,%s]", "")
    local f = UnitFactionGroup and UnitFactionGroup("player") or "-"
    return realm .. "." .. (f == "Horde" and "H" or f == "Alliance" and "A" or "-")
end

local function chanId()
    if not GetChannelName then return nil end
    local id = GetChannelName(TL.CHANNEL)
    return (type(id) == "number" and id > 0) and id or nil
end

function TL.Join()
    if chanId() then return end
    local join = JoinTemporaryChannel or JoinChannelByName
    if join then pcall(join, TL.CHANNEL) end
    C_Timer.After(2, function()
        for i = 1, (NUM_CHAT_WINDOWS or 10) do
            local cf = _G["ChatFrame" .. i]
            if cf and ChatFrame_RemoveChannel then pcall(ChatFrame_RemoveChannel, cf, TL.CHANNEL) end
        end
    end)
end

local function send(chatType, target, ...)
    if not (C_ChatInfo and C_ChatInfo.SendAddonMessage) then return false end
    local parts = { TL.VER }
    for i = 1, select("#", ...) do parts[#parts + 1] = tostring((select(i, ...))) end
    local msg = table.concat(parts, "~")
    if #msg > 250 then return false end
    return pcall(C_ChatInfo.SendAddonMessage, TL.PREFIX, msg, chatType, target)
end
local function sendChannel(...)
    local id = chanId()
    if not id then TL.Join(); return false end
    return send("CHANNEL", tostring(id), ...)
end

-- ---------------------------------------------------------------------------
local Link = {}
Link.__index = Link

function TL:New(addon, callbacks)
    local l = setmetatable({ addon = clean(addon, 16), cb = callbacks or {}, seq = 0, mine = {} }, Link)
    TL.links[#TL.links + 1] = l
    TL.Start()
    return l
end

-- provider: the stops I serve now (empty list = I stop serving)
function Link:Publish(stops)
    self.mine = stops or {}
    local handler = short(UnitName and UnitName("player")) or "?"
    local chunk, rk = {}, TL.Ruleset()
    local function flush()
        if #chunk > 0 then sendChannel("S", rk, handler, self.addon, table.concat(chunk, ",")) end
        chunk = {}
    end
    if #self.mine == 0 then sendChannel("S", rk, handler, self.addon, "-") return end
    for _, s in ipairs(self.mine) do
        local item = table.concat({ clean(s.id, 20), clean(s.name, 22), tonumber(s.map) or 0,
            math.floor((s.x or 0) * 1000), math.floor((s.y or 0) * 1000), s.kind == "portal" and "p" or "s",
            math.floor(tonumber(s.price) or 0), s.state or "o", math.floor(tonumber(s.wait) or 0) }, ":")
        local size = 40 + #handler + #self.addon
        for _, c in ipairs(chunk) do size = size + #c + 1 end
        if size + #item > 240 then flush() end
        chunk[#chunk + 1] = item
    end
    flush()
end

-- rider: ask a provider's handler for a stop. Call this only from the rider's own click.
function Link:Request(handler, stopId, size, maxPrice)
    self.seq = self.seq + 1
    local rid = string.format("%d%02d", math.floor(GetTime()) % 100000, self.seq % 100)
    send("WHISPER", handler, "O", TL.Ruleset(), rid, clean(stopId, 20), tonumber(size) or 1, tonumber(maxPrice) or 0)
    return rid
end

function Link:Answer(rider, rid, state, note)
    local text = tostring(note or ""):gsub("[~|\n]", " ")
    send("WHISPER", rider, "K", TL.Ruleset(), clean(rid, 12), state or "ok", string.sub(text, 1, 160))
end

function Link:Floor(kind, copper)
    sendChannel("F", TL.Ruleset(), kind == "portal" and "portal" or "summon", math.floor(tonumber(copper) or 0))
end

-- fresh stops of every provider on my ruleset (my own addon's included)
function Link:Stops()
    local out = {}
    for handler, b in pairs(TL.board) do
        if GetTime() - b.at < TL.STALE and #b.stops > 0 then out[handler] = b end
    end
    return out
end

-- the nearest stop of another provider to a point (same map, within ~4% of the map)
function Link:Near(map, x, y, otherAddonOnly)
    local best, bestD, bestH
    for handler, b in pairs(self:Stops()) do
        if not (otherAddonOnly and b.addon == self.addon) then
            for _, s in ipairs(b.stops) do
                if s.map == map then
                    local d = math.sqrt((s.x - x) ^ 2 + (s.y - y) ^ 2)
                    if d < 0.04 and (not bestD or d < bestD) then best, bestD, bestH = s, d, handler end
                end
            end
        end
    end
    return best, bestH
end

-- ---------------------------------------------------------------------------
local function each(fn, ...)
    for _, l in ipairs(TL.links) do
        if l.cb[fn] then
            local ok, err = pcall(l.cb[fn], ...)
            if not ok and TL.onError then TL.onError(fn, err) end
        end
    end
end

function TL.OnMessage(prefix, text, chatType, sender)
    if secret(prefix) or secret(text) or secret(sender) or prefix ~= TL.PREFIX then return end
    local f = { strsplit("~", text) }
    if f[1] ~= TL.VER or f[3] ~= TL.Ruleset() then return end   -- another ruleset or version: not for us
    local from = short(sender)
    if f[2] == "S" and chatType == "CHANNEL" then
        local handler, addon = short(f[4]) or from, f[5] or "?"
        if handler ~= from then return end                       -- a provider speaks only for itself
        local stops = {}
        if f[6] and f[6] ~= "-" then
            for item in string.gmatch(f[6], "[^,]+") do
                local id, name, map, x, y, kind, price, state, wait = strsplit(":", item)
                stops[#stops + 1] = { id = id, name = name, map = tonumber(map) or 0, x = (tonumber(x) or 0) / 1000,
                    y = (tonumber(y) or 0) / 1000, kind = kind == "p" and "portal" or "summon",
                    price = tonumber(price) or 0, state = state or "o", wait = tonumber(wait) or 0 }
            end
        end
        TL.board[handler] = { addon = addon, at = GetTime(), stops = stops }
        each("onStops", handler, addon, stops)
    elseif f[2] == "O" and chatType == "WHISPER" then
        each("onRequest", from, { rid = f[4], stopId = f[5], size = tonumber(f[6]) or 1, maxPrice = tonumber(f[7]) or 0 })
    elseif f[2] == "K" and chatType == "WHISPER" then
        each("onAnswer", from, f[4], f[5], f[6])
    elseif f[2] == "F" and chatType == "CHANNEL" then
        each("onFloor", from, f[4], tonumber(f[5]) or 0)
    end
end

function TL.Start()
    if TL.frame then return end
    local fr = CreateFrame("Frame")
    TL.frame = fr
    if C_ChatInfo and C_ChatInfo.RegisterAddonMessagePrefix then pcall(C_ChatInfo.RegisterAddonMessagePrefix, TL.PREFIX) end
    fr:RegisterEvent("CHAT_MSG_ADDON")
    fr:RegisterEvent("PLAYER_ENTERING_WORLD")
    fr:SetScript("OnEvent", function(_, ev, ...)
        if ev == "CHAT_MSG_ADDON" then TL.OnMessage(...)
        elseif ev == "PLAYER_ENTERING_WORLD" then C_Timer.After(6, TL.Join) end
    end)
    -- providers repeat their stops; stale boards fade by themselves
    C_Timer.NewTicker(60, function()
        for _, l in ipairs(TL.links) do if #l.mine > 0 then l:Publish(l.mine) end end
    end)
end
