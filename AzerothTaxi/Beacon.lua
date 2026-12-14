-- Azeroth Taxi - a light above the taxi drivers in the crowd
-- Like Lueur, the light hangs on the player's nameplate (the only place an addon can draw above a head).
-- Friendly player nameplates must be on for it to show; the options offer to turn them on.

local ADDON, AT = ...
local S = AT.Skin
local L = AT.L

local MEDIA = "Interface\\AddOns\\AzerothTaxi\\Media\\"

-- Each style: a list of layers (texture, size, offset, colour, blend) and an animation
AT.BEAMS = {
    { key = "role", name = "By role (default)", desc = "Warlock: fel pillar. Mage: arcane beam. Helper: arrow. Your own taxi: the legendary beam." },
    { key = "legendary", name = "Legendary beam", desc = "A dark orange and gold beam, like legendary loot." },
    { key = "fel", name = "Fel pillar", desc = "A green pillar of fel fire." },
    { key = "arcane", name = "Arcane beam", desc = "A blue and violet column of arcane light." },
    { key = "halo", name = "Golden halo", desc = "A spinning golden ring above the head." },
    { key = "arrow", name = "Beacon arrow", desc = "A bobbing arrow pointing down at the driver." },
    { key = "off", name = "Off", desc = "No light above anyone." },
}

local COLORS = {
    legendary = { core = { 1.00, 0.78, 0.25 }, glow = { 1.00, 0.42, 0.05 } },
    fel       = { core = { 0.70, 1.00, 0.40 }, glow = { 0.20, 0.85, 0.10 } },
    arcane    = { core = { 0.65, 0.80, 1.00 }, glow = { 0.55, 0.25, 1.00 } },
    halo      = { core = { 1.00, 0.85, 0.35 }, glow = { 1.00, 0.60, 0.10 } },
    arrow     = { core = { 1.00, 0.82, 0.20 }, glow = { 1.00, 0.45, 0.05 } },
}

local function layer(f, tex, w, h, x, y, color, alpha, level)
    local t = f:CreateTexture(nil, "ARTWORK", nil, level or 0)
    t:SetTexture(MEDIA .. tex)
    t:SetBlendMode("ADD")
    t:SetSize(w, h)
    t:SetPoint("BOTTOM", f, "BOTTOM", x or 0, y or 0)
    t:SetVertexColor(color[1], color[2], color[3], alpha or 1)
    return t
end

local function loopAlpha(region, a1, a2, dur)
    local g = region:CreateAnimationGroup()
    local x = g:CreateAnimation("Alpha"); x:SetFromAlpha(a1); x:SetToAlpha(a2); x:SetDuration(dur); x:SetOrder(1); x:SetSmoothing("IN_OUT")
    local y = g:CreateAnimation("Alpha"); y:SetFromAlpha(a2); y:SetToAlpha(a1); y:SetDuration(dur); y:SetOrder(2); y:SetSmoothing("IN_OUT")
    g:SetLooping("REPEAT")
    return g
end

-- Build the light of a style into frame f (sized 80 x 200, anchored at its bottom)
function AT.BuildBeam(f, style)
    f.groups = f.groups or {}
    local c = COLORS[style]
    if not c then return end
    if style == "halo" then
        local glow = layer(f, "glow", 70, 70, 0, 6, c.glow, 0.55)
        local ring = layer(f, "ring", 56, 56, 0, 14, c.core, 1, 1)
        local g = ring:CreateAnimationGroup()
        local r = g:CreateAnimation("Rotation"); r:SetDegrees(-360); r:SetDuration(3)
        g:SetLooping("REPEAT")
        f.groups[#f.groups + 1] = g
        f.groups[#f.groups + 1] = loopAlpha(glow, 0.35, 0.75, 0.9)
    elseif style == "arrow" then
        local glow = layer(f, "glow", 60, 60, 0, 10, c.glow, 0.5)
        local arrow = layer(f, "arrow", 46, 46, 0, 18, c.core, 1, 1)
        local g = arrow:CreateAnimationGroup()
        local up = g:CreateAnimation("Translation"); up:SetOffset(0, 12); up:SetDuration(0.55); up:SetOrder(1); up:SetSmoothing("IN_OUT")
        local down = g:CreateAnimation("Translation"); down:SetOffset(0, -12); down:SetDuration(0.55); down:SetOrder(2); down:SetSmoothing("IN_OUT")
        g:SetLooping("REPEAT")
        f.groups[#f.groups + 1] = g
        f.groups[#f.groups + 1] = loopAlpha(glow, 0.3, 0.7, 0.55)
    else
        -- a beam in the spirit of loot beams: a thin bright core, a soft shaft, a ring and a pool of
        -- light on the ground, and sparks drifting up
        local shaft = layer(f, "beam", 30, 220, 0, 0, c.glow, 0.7)
        local core = layer(f, "beam", 9, 240, 0, 0, c.core, 1, 1)
        local pool = layer(f, "glow", 70, 26, 0, -12, c.core, 0.9, 2)
        local ring = layer(f, "ring", 110, 34, 0, -16, c.glow, 0.6, 2)
        f.groups[#f.groups + 1] = loopAlpha(shaft, 0.45, 0.85, 1.2)
        f.groups[#f.groups + 1] = loopAlpha(core, 0.75, 1, 0.5)
        f.groups[#f.groups + 1] = loopAlpha(pool, 0.6, 1, 1.2)
        f.groups[#f.groups + 1] = loopAlpha(ring, 0.25, 0.65, 1.6)
        for i = 1, 6 do
            local spark = layer(f, "glow", 7, 7, (i % 2 == 0 and 1 or -1) * (3 + (i * 7) % 12), 10 + i * 6, c.core, 0, 3)
            local g = spark:CreateAnimationGroup()
            local wait = g:CreateAnimation("Alpha"); wait:SetFromAlpha(0); wait:SetToAlpha(0); wait:SetDuration(0.35 * i); wait:SetOrder(1)
            local rise = g:CreateAnimation("Translation"); rise:SetOffset((i % 3 - 1) * 6, 120); rise:SetDuration(2.4); rise:SetOrder(2)
            local fadeIn = g:CreateAnimation("Alpha"); fadeIn:SetFromAlpha(0); fadeIn:SetToAlpha(1); fadeIn:SetDuration(0.5); fadeIn:SetOrder(2)
            local fadeOut = g:CreateAnimation("Alpha"); fadeOut:SetFromAlpha(1); fadeOut:SetToAlpha(0); fadeOut:SetDuration(1.4); fadeOut:SetStartDelay(1.0); fadeOut:SetOrder(2)
            g:SetLooping("REPEAT")
            f.groups[#f.groups + 1] = g
        end
    end
end

local function playBeam(f) for _, g in ipairs(f.groups or {}) do g:Play() end end
local function stopBeam(f) for _, g in ipairs(f.groups or {}) do g:Stop() end end

-- ---------------------------------------------------------------------------
-- on the nameplates

local frames = {}   -- [plate] = beam frame
local built = {}    -- [style] = list of spare frames

local TALL = { legendary = true, fel = true, arcane = true }

local function getFrame(style)
    built[style] = built[style] or {}
    local f = table.remove(built[style])
    if f then return f end
    f = CreateFrame("Frame")
    f:SetSize(80, 200)
    f.style = style
    AT.BuildBeam(f, style)
    -- who this is, in words, above the light
    f.label = f:CreateFontString(nil, "OVERLAY", "GameFontNormalOutline")
    f.label:SetPoint("BOTTOM", f, "BOTTOM", 0, TALL[style] and 246 or 76)
    return f
end

-- what a player is to us: "mine" (the taxi I ride), "W", "M" (hosts), "H" (a helper - shown to warlocks)
local KIND_TEXT = { mine = "Your taxi", W = "Taxi: summons", M = "Taxi: portals", H = "Helper" }
local KIND_COLOR = { mine = { 1, 0.6, 0.15 }, W = { 0.7, 0.45, 1 }, M = { 0.4, 0.7, 1 }, H = { 0.35, 0.85, 0.75 } }
local ROLE_STYLE = { mine = "legendary", W = "fel", M = "arcane", H = "arrow" }

local function release(plate)
    local f = frames[plate]
    if not f then return end
    stopBeam(f)
    f:Hide()
    f:SetParent(nil)
    f:ClearAllPoints()
    table.insert(built[f.style], f)
    frames[plate] = nil
end

-- Is this unit a taxi driver the player should see? (a known host, or the driver of the ride)
local function driverKind(unit)
    if not UnitIsPlayer(unit) or UnitIsUnit(unit, "player") then return nil end
    local name = AT.FullName(unit)
    if not name then return nil end
    local r = AT.ride
    if r and r.chosen and AT.Same(r.chosen.name, name) then return "mine" end
    local h = AT.hosts[AT.norm(name)]
    if not h or GetTime() - h.seen >= AT.Config.HOST_STALE then return nil end
    if h.role == "W" or h.role == "M" then return h.role end
    if h.role == "H" and AT.HostKind() == "warlock" then return "H" end
    return nil
end

function AT.UpdateBeams()
    local style = AzerothTaxiDB and AzerothTaxiDB.beamStyle or "legendary"
    if not (C_NamePlate and C_NamePlate.GetNamePlateForUnit) then return end
    -- no beams in dungeons and raids: nobody summons there, and unit data can be hidden (secret values)
    if AT.InInstance and AT.InInstance() then style = "off" end
    local seen = {}
    if style ~= "off" then
        -- every nameplate by its unit token: nameplate1..40
        for i = 1, 40 do
            local unit = "nameplate" .. i
            if UnitExists(unit) and UnitIsPlayer(unit) and not UnitIsUnit(unit, "player") then
                local okP, plate = pcall(C_NamePlate.GetNamePlateForUnit, unit)
                if okP and plate then
                    local kind
                    AT.Safe("beam", function() kind = driverKind(unit) end)
                    if kind then
                        seen[plate] = true
                        local want = (style == "role" or kind == "H") and ROLE_STYLE[kind] or style
                        local f = frames[plate]
                        if f and f.style ~= want then release(plate); f = nil end
                        if f then
                            f.label:SetText(AT.L[KIND_TEXT[kind]])
                            local c = KIND_COLOR[kind]; f.label:SetTextColor(c[1], c[2], c[3])
                        end
                        if not f then
                            f = getFrame(want)
                            f.label:SetText(AT.L[KIND_TEXT[kind]])
                            local c = KIND_COLOR[kind]; f.label:SetTextColor(c[1], c[2], c[3])
                            f:SetParent(plate)
                            if f.SetIgnoreParentAlpha then f:SetIgnoreParentAlpha(true) end
                            f:ClearAllPoints()
                            f:SetPoint("BOTTOM", plate, "CENTER", 0, 14)
                            f:Show()
                            playBeam(f)
                            frames[plate] = f
                        end
                    else
                        -- a warlock or mage we don't know yet: ask him if he runs a taxi
                        local _, class = UnitClass(unit)
                        if (class == "WARLOCK" or class == "MAGE") and UnitIsFriend("player", unit) and AT.Probe then
                            local name = AT.FullName(unit)
                            if name then AT.Probe(name) end
                        end
                    end
                end
            end
        end
    end
    for plate in pairs(frames) do if not seen[plate] then release(plate) end end
end

-- Friendly player nameplates: the light needs them
local function friendlyCVar()
    for _, name in ipairs({ "nameplateShowFriendlyPlayers", "nameplateShowFriends" }) do
        local ok, v = pcall(GetCVar, name)
        if ok and v ~= nil then return name, v == "1" end
    end
end

function AT.FriendlyPlatesOn()
    local _, on = friendlyCVar()
    return on
end

function AT.TurnOnFriendlyPlates()
    if InCombatLockdown() then AT.Say(L["Not in combat."]); return end
    local name = friendlyCVar()
    if name then pcall(SetCVar, name, "1") end
    AT.Say(L["Friendly nameplates on: taxi drivers now show their light."])
    AT.Refresh()
end

-- While a ride or a summon is going on, friendly nameplates come on by themselves (out of combat), so the
-- light above the taxi and the helpers shows; when it is over, they go back to how the player had them.
local function platesWanted()
    local db = AzerothTaxiDB
    if not db or db.autoPlatesOff then return false end
    if AT.InInstance and AT.InInstance() then return false end
    local r = AT.ride
    if r and (r.state == "accepted" or r.state == "group" or r.state == "arrived") then return true end
    if AT.help.warlock or AT.help.called then return true end
    if db.taxiOn and (#AT.host.queue > 0 or next(AT.host.helpers) ~= nil) then return true end
    return false
end

function AT.AutoPlates()
    if InCombatLockdown() then return end
    local db = AzerothTaxiDB
    local name, on = friendlyCVar()
    if not name then return end
    if platesWanted() then
        if not on then
            pcall(SetCVar, name, "1")
            db.platesAuto = name
            AT.Say(L["Friendly nameplates on for this ride, so the light above the taxi shows. They go off again after it."])
        end
    elseif db.platesAuto then
        pcall(SetCVar, db.platesAuto, "0")
        db.platesAuto = nil
    end
end

local ev = CreateFrame("Frame")
for _, e in ipairs({ "NAME_PLATE_UNIT_ADDED", "NAME_PLATE_UNIT_REMOVED" }) do pcall(ev.RegisterEvent, ev, e) end
ev:SetScript("OnEvent", function() AT.Safe("beams", AT.UpdateBeams) end)
-- a driver can become known after his plate showed: look again every few seconds
C_Timer.NewTicker(3, function() AT.Safe("beams", AT.UpdateBeams); AT.Safe("plates", AT.AutoPlates) end)
