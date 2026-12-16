-- Azeroth Taxi - the status bar, the minimap button and the options panel

local ADDON, AT = ...
local L = AT.L
local C = AT.Config
local S = AT.Skin

local MEDIA = "Interface\\AddOns\\AzerothTaxi\\Media\\"
local GRAY, WHITE = "|cffa9a294", "|cffffffff"
local FEL = S.Hex(S.ROLE.fel)

-- ===========================================================================
-- the status bar

local bar, summonBtn
local secureDirty = false

function AT.PlaceBar()
    if not bar then return end
    bar:ClearAllPoints()
    local p = AzerothTaxiDB.barPos
    if p then bar:SetPoint(p[1], UIParent, p[2], p[3], p[4])
    else bar:SetPoint("TOP", UIParent, "TOP", 0, -140) end
end

local function buildBar()
    bar = S.Panel(UIParent, { 0.045, 0.042, 0.040, 1 }, nil, "AzerothTaxiBar")
    bar:SetSize(400, 56)
    -- above other addons' panels and quest trackers (some sit in HIGH or DIALOG): nothing shows through the bar
    bar:SetFrameStrata("DIALOG")
    bar:SetMovable(true)
    bar:EnableMouse(true)
    bar:RegisterForDrag("LeftButton")
    bar:SetClampedToScreen(true)
    bar:SetScript("OnDragStart", function(self)
        if not AzerothTaxiDB.barLocked and not InCombatLockdown() then self:StartMoving() end
    end)
    bar:SetScript("OnDragStop", function(self)
        self:StopMovingOrSizing()
        local p1, _, p2, x, y = self:GetPoint()
        AzerothTaxiDB.barPos = { p1, p2, x, y }
        if AT.PlaceSummonButton then AT.PlaceSummonButton() end
    end)
    bar:SetScript("OnMouseUp", function(_, btn) if btn == "RightButton" then AT.ToggleWindow() end end)
    AT.PlaceBar()

    bar.accent = bar:CreateTexture(nil, "ARTWORK")
    bar.accent:SetPoint("TOPLEFT", 1, -1)
    bar.accent:SetPoint("BOTTOMLEFT", 1, 1)
    bar.accent:SetWidth(3)

    bar.icon = S.Round(bar, 42, "Interface\\Icons\\INV_Misc_Map_01")
    bar.icon:SetPoint("TOPLEFT", 10, -7)   -- top-anchored: the bar grows downward with its step list

    bar.title = S.Text(bar, "GameFontNormal")
    bar.title:SetPoint("TOPLEFT", bar.icon, "TOPRIGHT", 8, -3)
    bar.title:SetPoint("RIGHT", bar, "RIGHT", -110, 0)
    bar.title:SetJustifyH("LEFT")
    bar.title:SetWordWrap(false)

    bar.sub = S.Text(bar, "GameFontHighlightSmall")
    bar.sub:SetPoint("TOPLEFT", bar.title, "BOTTOMLEFT", 0, -3)
    bar.sub:SetPoint("RIGHT", bar, "RIGHT", -110, 0)
    bar.sub:SetJustifyH("LEFT")
    bar.sub:SetWordWrap(false)

    bar.progress = CreateFrame("StatusBar", nil, bar)
    bar.progress:SetStatusBarTexture("Interface\\TargetingFrame\\UI-StatusBar")
    bar.progress:SetMinMaxValues(0, 1)
    bar.progress:SetHeight(4)
    bar.progress:SetPoint("TOPLEFT", bar.sub, "BOTTOMLEFT", 0, -5)
    bar.progress:SetPoint("RIGHT", bar, "RIGHT", -110, 0)
    local pbg = bar.progress:CreateTexture(nil, "BACKGROUND")
    pbg:SetAllPoints()
    pbg:SetColorTexture(0, 0, 0, 0.5)

    bar.action = S.Button(bar, "", 92, 24, "primary")
    bar.action:SetPoint("TOPRIGHT", bar, "TOPRIGHT", -10, -21)
    -- minimise: the bar hides until the minimap button is clicked (or something needs you)
    bar.min = CreateFrame("Button", nil, bar)
    bar.min:SetSize(18, 14)
    bar.min:SetPoint("TOPRIGHT", -4, -3)
    bar.min.t = S.Text(bar.min, "GameFontNormal", "-", S.GOLD)
    bar.min.t:SetPoint("CENTER", 0, 1)
    local mhl = bar.min:CreateTexture(nil, "HIGHLIGHT")
    mhl:SetAllPoints()
    mhl:SetColorTexture(1, 0.82, 0.2, 0.2)
    bar.min:SetScript("OnClick", function() AT.MinimizeBar(true) end)
    -- whose bar this is: the addon's name, small, next to the -
    bar.brand = S.Text(bar, "GameFontNormalSmall", L["Azeroth Taxi"], S.GOLD)
    bar.brand:SetPoint("RIGHT", bar.min, "LEFT", -4, 0)
    bar.brand:SetAlpha(0.8)
    bar.min:SetScript("OnEnter", function(self)
        S.TipOwner(self, "ANCHOR_TOP")
        S.TipTitle(L["Minimise"])
        GameTooltip:AddLine(L["Click the Azeroth Taxi minimap button to bring it back. It comes back by itself when something needs you."], 1, 1, 1, true)
        GameTooltip:Show()
    end)
    bar.min:SetScript("OnLeave", function() GameTooltip:Hide() end)

    -- the small form of the bar: the logo, the addon's name, the status in one line, and a +.
    -- It moves like the bar (drag it), glows when something needs you, and only the + opens it.
    local mini = S.Panel(UIParent, { 0.045, 0.042, 0.040, 1 }, S.BORDER, "AzerothTaxiMiniBar")
    mini:SetSize(230, 36)
    mini:SetFrameStrata("DIALOG")
    mini:SetClampedToScreen(true)
    mini:SetMovable(true)
    mini:EnableMouse(true)
    mini:RegisterForDrag("LeftButton")
    mini:SetScript("OnDragStart", function(self) if not AzerothTaxiDB.barLocked then self:StartMoving() end end)
    mini:SetScript("OnDragStop", function(self)
        self:StopMovingOrSizing()
        local point, _, rel, x, y = self:GetPoint()
        AzerothTaxiDB.miniPos = { point, rel, x, y }
    end)
    mini.logo = S.Round(mini, 28, MEDIA .. "logo", { 0, 1, 0, 1 })
    mini.logo:SetPoint("LEFT", 4, 0)
    mini.name = S.Text(mini, "GameFontNormalSmall", L["Azeroth Taxi"], S.GOLD)
    mini.name:SetPoint("TOPLEFT", mini.logo, "TOPRIGHT", 6, -2)
    mini.icon = mini:CreateTexture(nil, "ARTWORK")
    mini.icon:SetSize(12, 12)
    mini.icon:SetPoint("TOPLEFT", mini.name, "BOTTOMLEFT", 0, -2)
    mini.icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
    mini.text = S.Text(mini, "GameFontHighlightSmall", "")
    mini.text:SetPoint("LEFT", mini.icon, "RIGHT", 4, 0)
    mini.text:SetPoint("RIGHT", mini, "RIGHT", -26, 0)
    mini.text:SetJustifyH("LEFT")
    mini.text:SetWordWrap(false)
    mini.plus = CreateFrame("Button", nil, mini)
    mini.plus:SetSize(20, 20)
    mini.plus:SetPoint("RIGHT", -4, 0)
    local pbg = mini.plus:CreateTexture(nil, "BACKGROUND")
    pbg:SetAllPoints()
    pbg:SetColorTexture(0.12, 0.10, 0.07, 1)
    S.Border(mini.plus, S.BORDER)
    local pt = S.Text(mini.plus, "GameFontNormal", "+", S.GOLD)
    pt:SetPoint("CENTER", 0, 1)
    local phl = mini.plus:CreateTexture(nil, "HIGHLIGHT")
    phl:SetAllPoints()
    phl:SetColorTexture(1, 0.82, 0.2, 0.25)
    mini.plus:SetScript("OnClick", function() AT.MinimizeBar(false) end)
    mini.plus:SetScript("OnEnter", function(self)
        S.TipOwner(self, "ANCHOR_TOP")
        S.TipTitle(L["Open the bar"])
        GameTooltip:AddLine(L["Drag the strip to move it."], 1, 1, 1, true)
        GameTooltip:Show()
    end)
    mini.plus:SetScript("OnLeave", function() GameTooltip:Hide() end)
    -- helpers: stop helping straight from the strip (never leaves the group)
    mini.stop = CreateFrame("Button", nil, mini)
    mini.stop:SetSize(20, 20)
    mini.stop:SetPoint("RIGHT", mini.plus, "LEFT", -3, 0)
    local sbg = mini.stop:CreateTexture(nil, "BACKGROUND")
    sbg:SetAllPoints()
    sbg:SetColorTexture(0.25, 0.06, 0.05, 1)
    S.Border(mini.stop, S.BORDER)
    local st = S.Text(mini.stop, "GameFontNormal", "x", { 1, 0.45, 0.4 })
    st:SetPoint("CENTER", 0, 1)
    local shl = mini.stop:CreateTexture(nil, "HIGHLIGHT")
    shl:SetAllPoints()
    shl:SetColorTexture(1, 0.3, 0.2, 0.25)
    mini.stop:SetScript("OnClick", function() AT.StopHelping() end)
    mini.stop:SetScript("OnEnter", function(self)
        S.TipOwner(self, "ANCHOR_TOP")
        S.TipTitle(L["Stop helping"])
        GameTooltip:AddLine(L["Helper off. You stay in the group - this never leaves it."], 1, 1, 1, true)
        GameTooltip:Show()
    end)
    mini.stop:SetScript("OnLeave", function() GameTooltip:Hide() end)
    mini.stop:Hide()
    mini.glow = mini:CreateTexture(nil, "BACKGROUND", nil, -1)
    mini.glow:SetPoint("TOPLEFT", -5, 5)
    mini.glow:SetPoint("BOTTOMRIGHT", 5, -5)
    mini.glow:SetColorTexture(1, 0.8, 0.2, 0.35)
    mini.glowAnim = S.Pulse(mini.glow, 0.05, 0.45)
    mini.glow:Hide()
    mini:Hide()
    function mini.Place()
        mini:ClearAllPoints()
        local pos = AzerothTaxiDB.miniPos
        if pos then mini:SetPoint(pos[1], UIParent, pos[2] or pos[1], pos[3], pos[4])
        else mini:SetPoint("TOPLEFT", bar, "TOPLEFT", 0, 0) end
    end
    mini.Place()
    -- never both at once: the strip and the bar exclude each other
    mini:HookScript("OnShow", function(self) if not bar.minimized then self:Hide() else bar:Hide() end end)
    bar:HookScript("OnShow", function(self)
        if self.minimized then
            -- who shows the bar while it is minimised? (for the log)
            if debugstack then AT.Log("bar", "shown while minimised", string.sub(debugstack(2, 3, 0) or "", 1, 300)) end
            if AzerothTaxiDB.minMode ~= "hide" then mini:Show() end
        end
    end)
    bar.mini = mini
    -- five stars to rate the driver after the ride
    bar.stars = CreateFrame("Frame", nil, bar)
    bar.stars:SetSize(5 * 24, 22)
    bar.stars:SetPoint("TOPLEFT", bar.sub, "BOTTOMLEFT", 0, -2)
    bar.stars:SetFrameLevel(bar:GetFrameLevel() + 6)   -- above anything else on the bar, so a click lands on the stars
    bar.stars.btns = {}
    for i = 1, 5 do
        local b = CreateFrame("Button", nil, bar.stars)
        b:SetSize(22, 22)
        b:SetPoint("LEFT", (i - 1) * 24, 0)
        b.tex = b:CreateTexture(nil, "ARTWORK")
        b.tex:SetAllPoints()
        b.tex:SetTexture("Interface\\TargetingFrame\\UI-RaidTargetingIcon_1")
        b:SetScript("OnEnter", function()
            for j, o in ipairs(bar.stars.btns) do o.tex:SetDesaturated(j > i); o.tex:SetAlpha(j > i and 0.35 or 1) end
            S.TipOwner(b, "ANCHOR_TOP"); S.TipTitle(i .. " / 5")
            GameTooltip:AddLine(L["Click to give this rating."], 1, 1, 1)
            GameTooltip:Show()
        end)
        b:SetScript("OnLeave", function()
            GameTooltip:Hide()
            for _, o in ipairs(bar.stars.btns) do o.tex:SetDesaturated(false); o.tex:SetAlpha(1) end
            AT.Refresh()
        end)
        b:SetScript("OnClick", function()
            if bar.stars.mode == "pax" then AT.RatePassenger(i) else AT.Rate(i) end
        end)
        bar.stars.btns[i] = b
    end
    bar.stars:Hide()
    -- while a simulation runs: a pink strip on top of the bar says so, and ends it with a click
    bar.simTag = CreateFrame("Button", nil, bar)
    bar.simTag:SetHeight(18)
    bar.simTag:SetPoint("BOTTOMLEFT", bar, "TOPLEFT", 0, 2)
    bar.simTag:SetPoint("BOTTOMRIGHT", bar, "TOPRIGHT", 0, 2)
    local stbg = bar.simTag:CreateTexture(nil, "BACKGROUND")
    stbg:SetAllPoints()
    stbg:SetColorTexture(0.45, 0.10, 0.40, 0.9)
    bar.simTag.t = S.Text(bar.simTag, "GameFontHighlightSmall", L["SIMULATION - nothing here is real.  Click to end it."], { 1, 0.85, 1 })
    bar.simTag.t:SetPoint("CENTER")
    local sthl = bar.simTag:CreateTexture(nil, "HIGHLIGHT")
    sthl:SetAllPoints(); sthl:SetColorTexture(1, 1, 1, 0.12)
    bar.simTag:SetScript("OnClick", function() AT.BackToNormal() end)
    bar.simTag:Hide()

    -- the steps of what is going on (request, summon, help): done / in progress / next
    bar.steps = S.Text(bar, "GameFontHighlightSmall", "", S.TEXT)
    bar.steps:SetPoint("TOPLEFT", bar, "TOPLEFT", 16, -60)
    bar.steps:SetPoint("RIGHT", bar, "RIGHT", -12, 0)
    bar.steps:SetJustifyH("LEFT")
    bar.steps:SetJustifyV("TOP")
    bar.steps:SetSpacing(3)
    bar.steps:Hide()
    bar.stepLine = bar:CreateTexture(nil, "ARTWORK")
    bar.stepLine:SetColorTexture(1, 1, 1, 0.08)
    bar.stepLine:SetHeight(1)
    bar.stepLine:SetPoint("TOPLEFT", 10, -55)
    bar.stepLine:SetPoint("TOPRIGHT", -10, -55)
    bar.stepLine:Hide()
    bar.alt = S.Button(bar, "", 130, 20)
    bar.alt:SetPoint("TOPRIGHT", bar, "BOTTOMRIGHT", -10, -2)
    bar.alt:Hide()
    -- hosts: a random ad for the Services channel, put into the chat box - the player sends it, or not
    bar.ad = S.Button(bar, L["Advertise"], 100, 20)
    bar.ad:SetScript("OnClick", function() AT.Advertise() end)
    bar.ad:HookScript("OnEnter", function(self)
        S.TipOwner(self, "ANCHOR_BOTTOM")
        GameTooltip:AddLine(L["Advertise your rides"])
        GameTooltip:AddLine(AT.LF("Puts a random ad for your taxi and Azeroth Taxi into your chat box, for the %s channel.", AT.ServicesName()), 1, 1, 1, true)
        GameTooltip:AddLine(L["Nothing is sent until you press Enter. Esc drops it."], 0.6, 0.6, 0.6, true)
        local _, off = AT.ServicesChannel and AT.ServicesChannel()
        if off then GameTooltip:AddLine(AT.LF("%s is off here.", AT.ServicesName()), 1, 0.5, 0.25, true) end
        GameTooltip:Show()
    end)
    bar.ad:HookScript("OnLeave", function() GameTooltip:Hide() end)
    bar.ad:Hide()
    -- warlocks short of helpers: ask ONE player without the addon, one whisper per click (next to Find helpers)
    bar.ask = S.Button(bar, L["Ask a player nearby"], 140, 20)
    bar.ask:SetScript("OnClick", function() AT.AskNearby() end)
    bar.ask:HookScript("OnEnter", function(self)
        S.TipOwner(self, "ANCHOR_BOTTOM")
        GameTooltip:AddLine(L["Ask a player nearby"])
        GameTooltip:AddLine(L["For players without Azeroth Taxi. Each click whispers one friendly player near you (or in your zone) once, offering a share of the fare. Find helpers still asks everyone with the addon."], 1, 1, 1, true)
        GameTooltip:AddLine(L["When he answers yes, Invite shows on the bar. You pay his share by trade."], 0.6, 0.6, 0.6, true)
        GameTooltip:Show()
    end)
    bar.ask:HookScript("OnLeave", function() GameTooltip:Hide() end)
    bar.ask:Hide()

    -- a glow for "look here" moments (summon accepted, click the portal)
    bar.glow = bar:CreateTexture(nil, "BACKGROUND", nil, -1)
    bar.glow:SetPoint("TOPLEFT", -6, 6)
    bar.glow:SetPoint("BOTTOMRIGHT", 6, -6)
    bar.glow:SetColorTexture(1, 0.8, 0.2, 0.25)
    bar.glowAnim = S.Pulse(bar.glow, 0.05, 0.5)
    bar.glow:Hide()

    -- The secure Summon button: its own frame on UIParent, so the bar can hide in combat without touching it
    summonBtn = CreateFrame("Button", "AzerothTaxiSummonButton", UIParent, "SecureActionButtonTemplate")
    summonBtn:SetSize(110, 24)
    -- anchored to UIParent, never to the bar: a secure button anchored to the bar would make the bar
    -- itself protected in combat (its Show/Hide then fail with "Interface action failed")
    summonBtn:SetPoint("CENTER", UIParent, "CENTER", 0, -200)
    summonBtn:SetFrameStrata("DIALOG")
    summonBtn:SetFrameLevel(bar:GetFrameLevel() + 5)
    local sbg = summonBtn:CreateTexture(nil, "BACKGROUND")
    sbg:SetAllPoints()
    sbg:SetColorTexture(0.14, 0.04, 0.20, 0.97)
    S.Border(summonBtn, S.ROLE.fel)
    summonBtn:RegisterForClicks("AnyUp")
    summonBtn:SetAttribute("useOnKeyDown", false)
    summonBtn:SetAttribute("type1", "macro")
    summonBtn:SetAttribute("macrotext", "")
    local hl = summonBtn:CreateTexture(nil, "HIGHLIGHT")
    hl:SetAllPoints()
    hl:SetColorTexture(0.45, 0.95, 0.3, 0.2)
    summonBtn.label = S.Text(summonBtn, "GameFontNormal")
    summonBtn.label:SetPoint("CENTER")
    summonBtn:SetScript("OnEnter", function(self)
        S.TipOwner(self, "ANCHOR_RIGHT")
        S.TipTitle(L["Summon next"])
        GameTooltip:AddLine(L["Targets the next passenger and casts Ritual of Summoning. Your two helpers click the portal."], 1, 1, 1, true)
        GameTooltip:Show()
    end)
    summonBtn:SetScript("OnLeave", function() GameTooltip:Hide() end)
    summonBtn:Hide()
    bar:Hide()
end

local function setAction(text, fn, style)
    bar.action:SetText(text or "")
    bar.action:SetScript("OnClick", fn)
    bar.action:SetStyle(style)
    bar.action:SetShown(text ~= nil)
    if text then bar.action:SetWidth(math.max(92, bar.action.label:GetStringWidth() + 24)) end
end

-- out of combat: put the secure button just above the bar's right end (absolute position on UIParent)
local function placeSummon()
    if InCombatLockdown() then return end
    local r, t = bar:GetRight(), bar:GetTop()
    if type(r) ~= "number" or type(t) ~= "number" then return end
    local k = bar:GetEffectiveScale() / summonBtn:GetEffectiveScale()
    summonBtn:ClearAllPoints()
    summonBtn:SetPoint("BOTTOMRIGHT", UIParent, "BOTTOMLEFT", r * k, t * k + 3)
end
AT.PlaceSummonButton = placeSummon

local function updateSecure()
    if InCombatLockdown() then secureDirty = true; return end
    secureDirty = false
    placeSummon()
    local show, macro, label = false, "", L["Summon"]
    if AzerothTaxiDB.taxiOn and AT.IsWarlock() and bar:IsShown() then
        local e, unit = AT.NextPassenger()
        if e and unit then
            show = true
            macro = "/target " .. unit .. "\n/cast " .. AT.RitualName()
            label = AT.LF("Summon %s", AT.Short(e.name))
        end
    elseif AzerothTaxiDB.taxiOn and AT.IsMage() and bar:IsShown() then
        local stopId, n = AT.NextPortal()
        if stopId then
            show = true
            macro = "/cast " .. AT.PortalName(stopId)
            label = AT.PortalName(stopId) .. (n > 1 and (" (" .. n .. ")") or "")
        end
    end
    summonBtn:SetAttribute("macrotext", macro)
    summonBtn.label:SetText(FEL .. label .. "|r")
    summonBtn:SetWidth(math.max(110, summonBtn.label:GetStringWidth() + 24))
    summonBtn:SetShown(show)
end

local function setRole(role)
    local c = S.ROLE[role] or S.ROLE.passenger
    bar.accent:SetColorTexture(c[1], c[2], c[3], 1)
    S.SetBorderColor(bar, { c[1] * 0.6, c[2] * 0.6, c[3] * 0.6 })
    return S.Hex(c)
end

function AT.MinimizeBar(on)
    bar.minimized = on and true or false
    AzerothTaxiDB.barMinimized = bar.minimized   -- kept: after /reload or a new login the bar stays as the player left it
    bar.minAlert = bar.alert
    -- minimised: the big bar is see-through and lets clicks pass, even if something shows it again
    bar:SetAlpha(bar.minimized and 0 or 1)
    bar:EnableMouse(not bar.minimized)
    AT.Refresh()
    AT.Log("bar", on and "minimised" or "restored", "bar shown " .. tostring(bar:IsShown()), "strip shown " .. tostring(bar.mini and bar.mini:IsShown()))
end

function AT.BarMinimized() return bar and bar.minimized end
function AT.BarText()
    if not (bar and bar:IsShown()) then return nil end
    local function plain(t) return t and (t:gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|r", "")) or nil end
    return plain(bar.title:GetText()), plain(bar.sub:GetText()), bar.steps:IsShown() and plain(bar.steps:GetText()) or nil
end

-- The step list under the bar. Each step: done, now (in progress), wait (not yet), fail.
local MARK = {
    done = "|TInterface\\RaidFrame\\ReadyCheck-Ready:13:13|t ",
    now  = "|TInterface\\RaidFrame\\ReadyCheck-Waiting:13:13|t ",
    fail = "|TInterface\\RaidFrame\\ReadyCheck-NotReady:13:13|t ",
    wait = "|cff6a6660o|r ",
}
local ORDER_SUMMON = { search = 1, offers = 1, accepted = 3, group = 4, arrived = 5, paid = 6 }
local ORDER_PORTAL = { search = 1, offers = 1, accepted = 3, group = 4, arrived = 4, portal = 5, paid = 7 }

local function stepLines(list, at, failed)
    -- list: names; at: index in progress (#list + 1 = all done); failed: that index failed
    local out = {}
    for i, name in ipairs(list) do
        local m, col
        if failed and i == at then m, col = MARK.fail, "|cffff6060"
        elseif i < at then m, col = MARK.done, "|cff9a9a9a"
        elseif i == at then m, col = MARK.now, "|cffffffff"
        else m, col = MARK.wait, "|cff6a6660" end
        out[#out + 1] = m .. col .. name .. "|r"
    end
    return out
end

local ORDER_QUEUE = { search = 1, offers = 1, accepted = 3, group = 4, paid = 6 }

local function barSteps()
    local db = AzerothTaxiDB
    if db.barSteps == false then return nil end
    local r = AT.ride
    if r and r.stop and r.how == "queue" then
        local who = r.chosen and AT.Short(r.chosen.name) or nil
        local state = r.state == "failed" and (r.failedAt or "search") or r.state
        local due = r.chosen and AT.MailDue and AT.MailDue(r.id)
        local list = { AT.LF("Find a queue driver for %s (%s)", r.stop.name, r.bracket or "?"),
            L["Driver found"] .. (who and (": " .. who .. " - " .. AT.Money(r.chosen.price)) or ""),
            AT.LF("Join %s's group", who or L["the driver"]), L["He queues you at the battlemaster (Join as Group)"],
            L["In the queue - the driver leaves the group"],
            (r.chosen and (r.chosen.price or 0) > 0) and L["Pay by mail (the letter is filled in for you)"] or L["Rate the ride"] }
        local at = ORDER_QUEUE[state] or 1
        if r.state == "paid" then at = (due or (r.chosen and not r.rated and (r.chosen.price or 0) == 0)) and 6 or 7 end
        return stepLines(list, at, r.state == "failed")
    end
    local job = AT.QueueJob and AT.QueueJob()
    if job and not r then
        local who = AT.Short(job.name)
        local list = { AT.LF("Invite %s", who), AT.LF("%s in your group", who), L["Open the battlemaster and press Join as Group"],
            AT.LF("%s is in the queue", who), L["Leave the group (and your own queue if you do not want to play)"] }
        local at = job.state == "accepted" and (job.invitedAt and 2 or 1) or (job.state == "group" and 3 or 5)
        return stepLines(list, at)
    end
    if r and r.stop then
        local who = r.chosen and AT.Short(r.chosen.name) or nil
        local state = r.state == "failed" and (r.failedAt or "search") or r.state
        if (r.chosen and r.chosen.kind == "portal") or (not r.chosen and r.how == "mage") then
            local list = { L["Find a mage near you"], L["Mage found"] .. (who and (": " .. who .. " - " .. AT.Money(r.chosen.price)) or ""),
                AT.LF("Join %s's group", who or L["the mage"]), L["Walk to the mage and pay first"], L["Portal opens - click it"], AT.LF("Arrive in %s", r.stop.name), L["Rate the mage"] }
            local at = ORDER_PORTAL[state] or 1
            if r.state == "paid" then at = r.rated and 8 or 7 end
            return stepLines(list, at, r.state == "failed")
        end
        local list = { AT.LF("Find a taxi to %s", r.stop.name), L["Taxi found"] .. (who and (": " .. who .. " - " .. AT.Money(r.chosen.price)) or ""),
            AT.LF("Join %s's group", who or L["the warlock"]), L["Accept the summon"], L["Pay the driver"], L["Rate the ride"] }
        local at = ORDER_SUMMON[state] or 1
        if r.state == "paid" then at = r.rated and 7 or 6 end
        if state == "group" and not r.summonUp then list[4] = L["Accept the summon (the ritual starts soon)"] end
        return stepLines(list, at, r.state == "failed")
    end
    -- helper with a warlock
    local w = AT.help.warlock
    if w then
        local unit = AT.UnitOf and AT.UnitOf(w)
        local near = unit and AT.HelperNear(unit)
        local list = { AT.LF("Join %s's group", AT.Short(w)), L["Stand next to him (40 yards)"], L["Wait for a passenger"], L["Click the portal when it opens"] }
        local at = 2
        if near or not unit then at = 3 end
        if AT.help.readyAt and GetTime() - AT.help.readyAt < 120 then at = 4 end
        if AT.help.clickAt then at = 4 end
        local lines = stepLines(list, at)
        if (AT.helpSession.summons or 0) > 0 then lines[#lines + 1] = "|cff9a9a9a" .. AT.LF("Summons helped this session: %s", AT.helpSession.summons) .. "|r" end
        return lines
    end
    -- host: the next passenger
    if db.taxiOn and AT.HostKind() and AT.host.queue[1] then
        local e = AT.host.queue[1]
        local mage = e.kind == "portal"
        local list = mage and { AT.LF("Invite %s", AT.Short(e.name)), AT.LF("%s in your group", AT.Short(e.name)), L["He pays you first"], L["Open the portal"] }
            or { AT.LF("Invite %s", AT.Short(e.name)), AT.LF("%s in your group", AT.Short(e.name)), L["Two helpers near you"], L["Summon him (Summon button)"], L["He pays you"] }
        local at = 1
        if e.invitedAt then at = 2 end
        if e.inGroup then at = 3 end
        if mage then
            if e.paid then at = 4 end
        else
            local near = AT.ReadyHelpers()
            if e.inGroup and near >= 2 then at = 4 end
            if e.arrived then at = 5 end
        end
        local lines = stepLines(list, at)
        if #AT.host.queue > 1 then lines[#lines + 1] = "|cff9a9a9a" .. AT.LF("+%s more in the queue", #AT.host.queue - 1) .. "|r" end
        return lines
    end
    return nil
end

-- After a ride: a window in the middle of the screen asks to rate the driver, so nobody misses it
-- (the bar may be minimised or out of sight). One per ride; "Later" keeps it for the Ratings tab.
function AT.BuildRatePopup()
    local f = S.Panel(UIParent, { 0.07, 0.06, 0.05, 0.96 })
    f:SetSize(300, 112)
    f:SetPoint("TOP", 0, -170)
    f:SetFrameStrata("DIALOG")
    f:SetToplevel(true)
    f:EnableMouse(true)
    f:Hide()
    f.title = S.Text(f, "GameFontNormalLarge", "", S.GOLD)
    f.title:SetPoint("TOP", 0, -14)
    f.sub = S.Text(f, "GameFontHighlightSmall", L["How was the ride? Click the stars."], S.TEXT)
    f.sub:SetPoint("TOP", f.title, "BOTTOM", 0, -6)
    f.btns = {}
    local function paint(n)
        for j, o in ipairs(f.btns) do o.tex:SetDesaturated(j > n); o.tex:SetAlpha(j > n and 0.4 or 1) end
    end
    for i = 1, 5 do
        local b = CreateFrame("Button", nil, f)
        b:SetSize(28, 28)
        b:SetPoint("TOPLEFT", f, "TOP", -84 + (i - 1) * 34, -54)
        b.tex = b:CreateTexture(nil, "ARTWORK")
        b.tex:SetAllPoints()
        b.tex:SetTexture("Interface\\TargetingFrame\\UI-RaidTargetingIcon_1")
        b:SetScript("OnEnter", function() paint(i) end)
        b:SetScript("OnLeave", function() paint(0) end)
        b:SetScript("OnClick", function()
            f:Hide()
            AT.Rate(i)
        end)
        f.btns[i] = b
    end
    local later = S.Button(f, L["Later"], 80, 20)
    later:SetPoint("BOTTOMRIGHT", -8, 8)
    later:SetScript("OnClick", function()
        f:Hide()
        AT.Say(L["You can rate the ride later in the Ratings tab, for a week."])
    end)
    f.later = later
    function AT.ShowRatePopup(r)
        if not r or not r.chosen or r.rated or r.ratePopup == true then return end
        r.ratePopup = true
        f.ride = r
        f.title:SetText(AT.LF("Rate %s", AT.Short(r.chosen.name)))
        paint(0)
        f:Show()
        if PlaySound then pcall(PlaySound, 8959) end
    end
    f:SetScript("OnUpdate", function(self)
        -- the ride was rated on the bar, or is gone: close
        local r = AT.ride
        if not r or r ~= self.ride or r.rated then self:Hide() end
    end)
end

local function refreshBar()
    local db = AzerothTaxiDB
    local r = AT.ride
    local simHost = AT.sim and AT.sim.host
    local hostOn = (db.taxiOn and AT.HostKind() ~= nil) or simHost ~= nil
    bar.alt:Hide()
    bar.stars:Hide()
    -- Helper is on for everyone by default: the bar shows only for who chose it, or when a warlock calls / is helped
    local helperOn = (db.helperOn and db.helperChosen) or AT.help.warlock ~= nil or (db.helperOn and AT.help.called ~= nil)
    local request = AT.help.request and not hostOn and not AT.help.warlock
    local hostBar = db.hostBar ~= false and AT.HostKind() ~= nil and not helperOn and not (AT.InInstance and AT.InInstance())
    -- battleground queue driver: a ride going on comes first; only "on" shows when nothing else does
    local qjob = AT.QueueJob and AT.QueueJob()
    local qdOn = db.queueOn and not hostOn
    bar.glow:Hide(); bar.glowAnim:Stop()
    bar.ask:Hide()
    if not r and not hostOn and not helperOn and not request and not hostBar and not qjob and not qdOn then
        bar:Hide()
        bar.mini:Hide()
        updateSecure()
        return
    end
    if not bar.minimized then bar:Show() end
    bar.progress:Hide()
    local title, sub, icon
    if r then
        local tc = setRole("passenger")
        local stop = r.stop.name
        if r.state == "search" or r.state == "offers" then
            icon = "Interface\\Icons\\INV_Misc_Spyglass_03"
            title = tc .. "Azeroth Taxi|r " .. GRAY .. L["to"] .. "|r " .. stop
            local b = r.burst
            local total = math.max(b.sent, b.found + (r.fromBook or 0))
            if r.how == "queue" then
                title = tc .. L["Battleground queue"] .. "|r " .. GRAY .. "-|r " .. stop .. " " .. GRAY .. "(" .. (r.bracket or "?") .. ")|r"
                sub = r.state == "offers" and AT.LF("Offers: %s - picking the best driver...", WHITE .. #r.offers .. "|r")
                    or L["Asking queue drivers at the battlemasters in your bracket..."]
            elseif r.state == "offers" then
                sub = AT.LF("Offers: %s - picking the best taxi...", WHITE .. #r.offers .. "|r")
            else
                sub = AT.LF(r.how == "mage" and "Searching... asked %s of %s mages" or "Searching... asked %s of %s warlocks", WHITE .. b.sent .. "|r", total)
                    .. (r.users > 0 and (" - " .. AT.LF("%s taxi users found", WHITE .. r.users .. "|r")) or "")
                    .. (r.flight and r.users == 0 and (GRAY .. " - " .. AT.LF("by flight %s", AT.MinutesText(r.flight)) .. "|r") or "")
            end
            bar.progress:Show()
            bar.progress:SetStatusBarColor(unpack(S.ROLE.passenger))
            bar.progress:SetValue(math.min(1, (GetTime() - r.at) / C.SEARCH_TIMEOUT))
            setAction(L["Stop"], function() AT.CancelRide() end)
            if r.other then
                bar.alt:SetText(r.other == "mage" and L["Ask mages here too"] or L["Ask warlocks too"])
                bar.alt:SetScript("OnClick", function() AT.SearchMore(r.other) end)
                bar.alt:Show()
            end
        elseif r.state == "request" and r.req then
            -- a ride request: drivers on call answer; a higher price asked shows here to take or decline
            icon = "Interface\\Icons\\INV_Letter_15"
            local q = r.req
            local zone = q.kind == "portal" and (AT.str(GetRealZoneText and GetRealZoneText()) or "?") or (AT.ZoneName(r.stop) or r.stop.zone or "?")
            title = tc .. L["Ride request"] .. "|r " .. GRAY .. L["to"] .. "|r " .. stop .. " " .. GRAY .. "-|r " .. AT.Money(q.price)
            local co = AT.ReqCounter and AT.ReqCounter()
            if co then
                sub = AT.LF("%s would take you for %s - take it?", WHITE .. AT.Short(co.name) .. "|r", WHITE .. AT.Money(co.price) .. "|r")
                setAction(AT.LF("Accept %s", AT.Money(co.price)), function() AT.ReqTakeCounter() end, "active")
                bar.alt:SetText(L["Decline"])
                bar.alt:SetScript("OnClick", function() AT.ReqDeclineCounter() end)
                bar.alt:Show()
                bar.glow:Show(); bar.glowAnim:Play()
            else
                local n = AT.ReqOnCallCount and AT.ReqOnCallCount(r.stop.id, q.kind, q.price) or 0
                sub = AT.LF(q.kind == "portal" and "Waiting for a mage in %s... (%s on call)" or "Waiting for a warlock in %s... (%s on call)",
                    zone, WHITE .. n .. "|r")
                bar.progress:Show()
                bar.progress:SetStatusBarColor(unpack(S.ROLE.passenger))
                bar.progress:SetValue(math.min(1, (GetTime() - r.at) / (C.REQ_TTL or 600)))
                setAction(L["Cancel"], function() AT.CancelRide() end)
            end
        elseif r.state == "accepted" then
            icon = r.chosen.kind == "portal" and "Interface\\AddOns\\AzerothTaxi\\Media\\host_mage" or "Interface\\AddOns\\AzerothTaxi\\Media\\host_warlock"
            local rk, rkc = "", ""
            if r.chosen.rides then rk, rkc = AT.DriverRankFor(r.chosen.rides) end
            title = WHITE .. AT.Short(r.chosen.name) .. "|r " .. (rk ~= "" and (rkc .. rk .. "|r ") or "")
                .. AT.RatingText(r.chosen.rating, r.chosen.ratings) .. " " .. GRAY .. "-|r " .. AT.Money(r.chosen.price)
                .. GRAY .. (r.chosen.kind == "portal" and (" - " .. L["portal"]) or (r.chosen.kind == "queue" and (" - " .. L["battleground queue"])
                    or (" - " .. L["helpers"] .. " " .. math.min(r.chosen.helpers, C.HELPERS) .. "/" .. C.HELPERS))) .. "|r"
            sub = (r.chosen.join and (r.askLeader and AT.LF("Ask %s to invite %s - your whisper is open, press Enter", WHITE .. AT.Short(r.askLeader) .. "|r", AT.Short(r.chosen.name))
                    or AT.LF("Inviting %s into your group - your group stays together", AT.Short(r.chosen.name))))
                or (r.invited and L["Invite sent - joining the taxi..."]
                or (r.chosen.onCall and L["Mage on call - he is logging in, about 2-3 min. Stay in this zone."] or L["Waiting for the invite..."]))
                .. (r.chosen.speed and (GRAY .. " - " .. AT.LF("his rides take ~%s", (r.chosen.speed < 90 and AT.LF("%s s", r.chosen.speed) or AT.MinutesText(r.chosen.speed))) .. "|r") or "")
            setAction(L["Cancel"], function() AT.CancelRide() end)
        elseif r.state == "group" and r.chosen.kind == "queue" then
            icon = r.stop.icon or "Interface\\Icons\\INV_BannerPVP_02"
            title = tc .. L["Battleground queue"] .. "|r " .. GRAY .. "-|r " .. stop
            sub = AT.LF("In %s's group - he queues you at the battlemaster now. Stay in the group.", WHITE .. AT.Short(r.chosen.name) .. "|r")
            setAction(L["Cancel"], function() AT.CancelRide() end)
        elseif r.state == "group" and r.chosen.kind == "portal" then
            icon = "Interface\\AddOns\\AzerothTaxi\\Media\\host_mage"
            setRole("mage")
            title = S.Hex(S.ROLE.mage) .. L["Portal to"] .. "|r " .. stop
            sub = AT.LF("Walk to %s - in your group, see the map", WHITE .. r.chosen.name .. "|r")
            setAction(L["Cancel"], function() AT.CancelRide() end)
        elseif r.state == "arrived" and r.chosen.kind == "portal" then
            icon = "Interface\\Icons\\INV_Misc_Coin_01"
            setRole("mage")
            title = S.Hex(S.ROLE.mage) .. L["Portal to"] .. "|r " .. stop
            sub = AT.LF("Pay first, then the portal opens: %s to %s", WHITE .. AT.Money(r.chosen.price) .. "|r", r.chosen.name)
            setAction(r.chosen.price > 0 and AT.LF("Pay %s", AT.Money(r.chosen.price)) or L["Thanks!"], function() AT.Pay() end, "primary")
            bar.glow:Show(); bar.glowAnim:Play()
        elseif r.state == "portal" then
            icon = "Interface\\AddOns\\AzerothTaxi\\Media\\host_mage"
            setRole("mage")
            title = S.Hex(S.ROLE.mage) .. L["Portal to"] .. "|r " .. stop
            if r.portalUp then
                sub = FEL .. L["The portal is open - click it!"] .. "|r"
                bar.glow:Show(); bar.glowAnim:Play()
            else
                sub = AT.LF("Paid. %s opens the portal now...", r.chosen.name)
            end
            setAction(L["Close"], function() AT.ride = nil; AT.Refresh() end)
        elseif r.state == "group" then
            icon = "Interface\\AddOns\\AzerothTaxi\\Media\\host_warlock"
            title = tc .. L["Summon incoming"] .. "|r " .. GRAY .. L["to"] .. "|r " .. stop
            if r.summonUp then
                sub = FEL .. L["Accept the summon now"] .. "|r"
                bar.glow:Show(); bar.glowAnim:Play()
            else
                sub = AT.LF("In %s's group - the ritual starts soon", r.chosen.name)
            end
            setAction(L["Cancel"], function() AT.CancelRide() end)
        elseif r.state == "arrived" then
            icon = "Interface\\Icons\\INV_Misc_Coin_01"
            title = tc .. L["Arrived:"] .. "|r " .. stop
            sub = AT.LF("Fare: %s to %s", WHITE .. AT.Money(r.chosen.price) .. "|r", r.chosen.name)
            setAction(r.chosen.price > 0 and AT.LF("Pay %s", AT.Money(r.chosen.price)) or L["Thanks!"], function() AT.Pay() end, "primary")
            bar.glow:Show(); bar.glowAnim:Play()
        else   -- paid, failed
            icon = r.state == "paid" and "Interface\\Icons\\INV_Misc_Coin_01" or "Interface\\Icons\\INV_Misc_QuestionMark"
            title = tc .. "Azeroth Taxi|r"
            sub = r.msg or ""
            if r.state == "failed" then
                setAction(L["Retry"], function() AT.StartRide(r.stop.id) end)
                -- nobody there now: name a price, and warlocks or mages on call get it
                if r.how ~= "queue" and r.stop.kind ~= "custom" and r.stop.kind ~= "bg" and AT.ShowRequestPopup then
                    bar.alt:SetText(L["Request a ride"])
                    bar.alt:SetScript("OnClick", function() AT.ShowRequestPopup(r.stop.id) end)
                    bar.alt:Show()
                end
            else
                setAction(L["Close"], function() AT.ride = nil; AT.Refresh() end)
                if r.chosen and not r.rated and AT.ShowRatePopup and not r.ratePopup then
                    local ride = r
                    C_Timer.After(1.5, function() if AT.ride == ride then AT.ShowRatePopup(ride) end end)
                    r.ratePopup = "soon"
                end
                if r.chosen then
                    bar.stars.mode = "driver"
                    bar.stars:Show()
                    for j, o in ipairs(bar.stars.btns) do
                        -- not rated yet: five bright gold stars that ask for a click; rated: the chosen ones lit
                        local lit = (not r.rated) or j <= r.rated
                        o.tex:SetDesaturated(not lit); o.tex:SetAlpha(lit and 1 or 0.35)
                        o:SetEnabled(not r.rated)
                    end
                    title = tc .. (r.rated and L["Thanks for rating"] or L["Rate"]) .. "|r " .. AT.Short(r.chosen.name)
                    if not r.rated then
                        sub = "|cffffd100" .. L["Click a star to rate the ride: 1 = bad, 5 = great."] .. "|r"
                        bar.glow:Show(); bar.glowAnim:Play()
                    end
                end
                -- a queue ride: the fare goes by mail - the letter is filled in at a mailbox, the player presses Send
                local due = r.chosen and r.chosen.kind == "queue" and AT.MailDue and AT.MailDue(r.id)
                if due then
                    sub = AT.LF("Send %s to %s by mail", WHITE .. AT.Money(due.amount) .. "|r", WHITE .. AT.Short(due.to) .. "|r")
                        .. GRAY .. " - " .. L["at a mailbox the letter is filled in"] .. "|r"
                    setAction(L["Pay by mail"], function() AT.PayByMail(r.id) end, "primary")
                    bar.alt:SetText(L["Close"])
                    bar.alt:SetScript("OnClick", function() AT.ride = nil; AT.Refresh() end)
                    bar.alt:Show()
                end
            end
        end
    elseif request then
        -- a warlock asks this player to help: one click to say yes
        local tc = setRole("helper")
        local q = AT.help.request
        local _, _, share = AT.SplitSummon(AT.SummonDefault())
        icon = "Interface\\Icons\\INV_Misc_Coin_02"
        title = tc .. L["Helper wanted"] .. "|r " .. GRAY .. L["at"] .. "|r " .. q.stop
        sub = WHITE .. AT.Short(q.from) .. "|r " .. L["asks you to click his portal"] .. " - +" .. AT.Money(share) .. " " .. L["per summon"]
        setAction(L["Help"], function() AT.AcceptHelpRequest() end, "primary")
        bar.alt:SetText(L["No thanks"])
        bar.alt:SetScript("OnClick", AT.DeclineHelpRequest)
        bar.alt:Show()
        bar.glow:Show(); bar.glowAnim:Play()
    elseif qjob or (qdOn and not hostBar) then
        -- battleground queue driver (any class)
        local tc = setRole("passenger")
        local j = qjob
        icon = (j and AT.BgById[j.bg] and AT.BgById[j.bg].icon) or "Interface\\Icons\\INV_BannerPVP_02"
        if not j then
            title = tc .. L["Queue driver"] .. "|r " .. GRAY .. "-|r " .. AT.Money(AT.QueuePrice()) .. " " .. GRAY .. L["per queue"] .. "|r"
            sub = AT.AtBattlemaster() and (FEL .. L["At a battlemaster: riders in your bracket are sent to you."] .. "|r")
                or ("|cffffd100" .. L["Go to a capital (battlemaster) to take riders."] .. "|r")
            setAction(L["Queue driver off"], function() AT.SetQueueDriver(false) end)
        else
            title = tc .. L["Queue ride"] .. "|r " .. WHITE .. AT.Short(j.name) .. "|r " .. GRAY .. "-|r " .. (AT.BgById[j.bg] and AT.BgById[j.bg].name or "?")
                .. " " .. GRAY .. "-|r " .. AT.Money(j.price)
            if j.state == "accepted" then
                sub = j.invitedAt and AT.LF("Invite sent - waiting for %s to join.", AT.Short(j.name))
                    or L["Invite him, then queue you both at the battlemaster."]
                setAction(AT.LF("Invite %s", AT.Short(j.name)), function() AT.QueueInvite() end, "primary")
                if not j.invitedAt then bar.glow:Show(); bar.glowAnim:Play() end
            elseif j.state == "group" then
                sub = FEL .. L["Open the battlemaster and press Join as Group."] .. "|r"
                setAction(nil)
                bar.glow:Show(); bar.glowAnim:Play()
            else
                sub = FEL .. AT.LF("%s is in the queue.", AT.Short(j.name)) .. "|r " .. GRAY .. L["Leave the group - and your own queue if you do not want to play."] .. "|r"
                setAction(L["Leave group"], function() AT.QueueLeaveGroup() end, "primary")
                bar.glow:Show(); bar.glowAnim:Play()
            end
            if j.state ~= "queued" then
                bar.alt:SetText(L["Drop"])
                bar.alt:SetScript("OnClick", function() AT.QueueDrop() end)
                bar.alt:Show()
            end
        end
    elseif hostOn and (simHost or AT.HostKind()) == "mage" then
        local tc = setRole("mage")
        icon = "Interface\\AddOns\\AzerothTaxi\\Media\\host_mage"
        local zone = AT.str(GetRealZoneText and GetRealZoneText()) or "?"
        title = tc .. L["Portals"] .. "|r " .. zone .. " " .. GRAY .. "-|r " .. AT.Money(AT.MyPortalPrice())
        local stopId, n, waiting = AT.NextPortal()
        local runes = AT.NoReagent() and (FEL .. L["no runes needed"] .. "|r") or ((AT.Runes() < 3 and "|cffff6060" or FEL) .. AT.LF("runes %s", AT.Runes()) .. "|r")
        sub = runes .. GRAY .. " - " .. AT.LF("queue %s", #AT.host.queue) .. (waiting > 0 and (" - " .. AT.LF("%s to pay", waiting)) or "") .. "|r"
            .. (stopId and (" - " .. FEL .. AT.LF("open %s", AT.PortalName(stopId)) .. "|r") or "")
        setAction(L["Portals off"], function() AT.SetTaxi(false) end)
    elseif hostOn then
        local tc = setRole("warlock")
        icon = "Interface\\AddOns\\AzerothTaxi\\Media\\host_warlock"
        local station = AT.Station()
        title = tc .. L["Taxi"] .. "|r " .. (station and station.name or (GRAY .. L["no stop here"] .. "|r")) .. " " .. GRAY .. "-|r " .. AT.Money(AT.MyPrice())
        local shards, free = AT.Shards(), AT.FreeShards()
        local shardText = (free <= C.SHARD_WARN and "|cffff6060" or FEL) .. AT.LF("shards %s", shards) .. "|r"
        local helpers, far = AT.ReadyHelpers()
        local next = AT.NextPassenger()
        sub = shardText .. GRAY .. " - " .. L["helpers near"] .. " " .. (helpers >= C.HELPERS and FEL or "|cffffd100") .. helpers .. "/" .. C.HELPERS
            .. (#far > 0 and ("|cffff8020 (" .. AT.LF("%s too far", #far) .. ")|r") or "")
            .. (AT.FakeHelpers() and ("|cffff8040 (" .. L["simulated"] .. ")|r") or "")
            .. GRAY .. " - " .. AT.LF("queue %s", #AT.host.queue) .. "|r" .. (next and (" - " .. L["next"] .. " " .. WHITE .. AT.Short(next.name) .. "|r") or "")
        for id, w in pairs(AT.host.wanted) do
            local s = AT.GetStop(id)
            if s then sub = sub .. " - |cffff8020" .. AT.LF("wanted: %s (%s)", s.name, w.count) .. "|r"; break end
        end
        local yes = AT.AskYes and AT.HelperCount() < C.HELPERS and AT.AskYes()
        if db.testMode and next then
            setAction("Done (test)", function() AT.TestDone() end)
        elseif yes then
            -- a player without the addon said yes to "Ask a player nearby": one click invites him
            local _, _, share = AT.SplitSummon(AT.MyPrice())
            sub = AT.LF("%s said yes - Invite", WHITE .. AT.Short(yes.name) .. "|r") .. GRAY .. " - "
                .. AT.LF("his share %s per summon, by trade", AT.Money(share)) .. "|r"
            setAction(AT.LF("Invite %s", AT.Short(yes.name)), function() AT.AskInvite(yes.name) end, "primary")
            bar.glow:Show(); bar.glowAnim:Play()
            bar.alt:SetText(L["Find helpers"])
            bar.alt:SetScript("OnClick", function() AT.CallHelpers(true) end)
            bar.alt:Show()
        elseif AT.HelperCount() < C.HELPERS then
            setAction(L["Find helpers"], function() AT.CallHelpers(true) end)
            bar.alt:SetText(L["Taxi off"])
            bar.alt:SetScript("OnClick", function() AT.SetTaxi(false) end)
            bar.alt:Show()
        else
            setAction(L["Taxi off"], function() AT.SetTaxi(false) end)
        end
    elseif hostBar then
        -- the host bar: not hosting yet - how far the checklist is, and the way to start
        local mage = AT.HostKind() == "mage"
        local tc = setRole(mage and "mage" or "warlock")
        icon = mage and "Interface\\AddOns\\AzerothTaxi\\Media\\host_mage" or "Interface\\AddOns\\AzerothTaxi\\Media\\host_warlock"
        local checks = AT.HostChecks()
        local green, missing = 0, nil
        for _, c in ipairs(checks) do
            if c.ok == true then green = green + 1 elseif not missing then missing = c end
        end
        title = tc .. (mage and L["Portals"] or L["Taxi"]) .. "|r " .. "|cffff6060" .. L["not hosting"] .. "|r"
        sub = (green == #checks and FEL or "|cffffd100") .. green .. "/" .. #checks .. " " .. L["ready"] .. "|r"
            .. (missing and (GRAY .. " - " .. missing.title .. ": " .. "|r" .. (missing.detail or "")) or "")
        if AT.HostReady() then
            setAction(L["Start"], function() AT.SetTaxi(true) end, "primary")
        else
            setAction(L["Checklist"], function() AT.ShowTab("taxi") end)
        end
        if not mage and AT.HelperCount() < C.HELPERS then
            bar.alt:SetText(L["Find helpers"])
            bar.alt:SetScript("OnClick", function() AT.CallHelpers(true) end)
            bar.alt:Show()
        end
    else
        local tc = setRole("helper")
        icon = "Interface\\Icons\\INV_Misc_Coin_02"
        local station = AT.Station()
        local w = AT.help.warlock

        title = tc .. (db.helperOn and L["You are a helper"] or L["Helping"]) .. "|r " .. GRAY .. "- " .. ((GetRealZoneText and GetRealZoneText()) or "") .. "|r"
            .. (w and (" " .. GRAY .. L["with"] .. "|r " .. AT.Short(w)) or "")
        local called = AT.help.called
        if called and GetTime() - called.t > 120 then AT.help.called, called = nil, nil end
        if AT.help.clickAt then
            sub = FEL .. L["Click the summoning portal now and stand still!"] .. "|r"
            bar.glow:Show(); bar.glowAnim:Play()
        elseif called and not w then
            title = tc .. L["HELP WANTED"] .. "|r " .. GRAY .. "-|r " .. WHITE .. AT.Short(called.from) .. "|r " .. GRAY .. L["needs you"] .. "|r"
            sub = AT.LF("Accept his invite and walk to him at %s", WHITE .. called.stop .. "|r")
                .. ((called.share or 0) > 0 and (" - " .. FEL .. "+" .. AT.Money(called.share) .. " " .. L["per summon"] .. "|r") or "")
            bar.glow:Show(); bar.glowAnim:Play()
        elseif w and GetTime() - (AT.help.since or 0) < 120 and AT.helpSession.summons == 0 then
            -- just joined: who, where, what next
            sub = L["Walk to"] .. " " .. WHITE .. AT.Short(w) .. "|r " .. GRAY .. L["(on your map)"] .. "|r " .. L["and wait - the bar glows when to click."]
            bar.glow:Show(); bar.glowAnim:Play()
        elseif w then
            sub = AT.LF("Summons %s - earned %s this session", WHITE .. AT.helpSession.summons .. "|r", WHITE .. AT.Money(AT.helpSession.earned) .. "|r")
        elseif AT.HelperHidden and AT.HelperHidden() then
            sub = "|cffff9040" .. (IsInGroup() and L["Hidden: you are in a group. Leave it to be seen."] or AT.HelperHidden()) .. "|r"
        else
            sub = L["Warlocks near you see you and can call you. You join by yourself."]
        end
        -- one button: stop helping. It never leaves the group (people took "Leave" for closing the bar).
        setAction(L["Stop helping"], function() AT.StopHelping() end)
    end
    if not r and (hostOn or qjob or qdOn) and AT.host.toRate[1] then
        local x = AT.host.toRate[1]
        bar.stars.mode = "pax"
        bar.stars:Show()
        for _, o in ipairs(bar.stars.btns) do o.tex:SetDesaturated(false); o.tex:SetAlpha(1); o:SetEnabled(true) end
        sub = AT.LF("Rate passenger %s", WHITE .. AT.Short(x.name) .. "|r") .. GRAY .. "  - " .. L["or skip"] .. "|r"
        bar.alt:SetText(L["Skip rating"])
        bar.alt:SetScript("OnClick", AT.SkipPassengerRating)
        bar.alt:Show()
    end
    -- Advertise: while hosting (between and during rides), next to the small button under the bar
    if hostOn and not r then
        bar.ad:ClearAllPoints()
        if bar.alt:IsShown() then bar.ad:SetPoint("TOPRIGHT", bar.alt, "TOPLEFT", -4, 0)
        else bar.ad:SetPoint("TOPRIGHT", bar, "BOTTOMRIGHT", -10, -2) end
        local cd = AT.AdCooldown and AT.AdCooldown() or 0
        bar.ad:SetText(cd > 0 and AT.LF("Advertise %s", string.format("%d:%02d", math.floor(cd / 60), cd % 60)) or L["Advertise"])
        bar.ad:SetEnabled(cd == 0)
        -- dimmed where Services is off (outside cities); a click says why
        local _, off = AT.ServicesChannel and AT.ServicesChannel()
        bar.ad:SetAlpha((off and not simHost) and 0.5 or 1)
        bar.ad:Show()
    else
        bar.ad:Hide()
    end
    -- Ask a player nearby: an extra next to Find helpers, while a hosting warlock has fewer than two helpers
    if not r and not qjob and not simHost and AT.AskNearbyAvailable and AT.AskNearbyAvailable() then
        bar.ask:ClearAllPoints()
        if bar.ad:IsShown() then bar.ask:SetPoint("TOPRIGHT", bar.ad, "TOPLEFT", -4, 0)
        elseif bar.alt:IsShown() then bar.ask:SetPoint("TOPRIGHT", bar.alt, "TOPLEFT", -4, 0)
        else bar.ask:SetPoint("TOPRIGHT", bar, "BOTTOMRIGHT", -10, -2) end
        bar.ask:Show()
    end
    -- marks only while something is not real: a /taxi sim ride, or hosting in test mode
    if AT.sim then title = title .. " |cffff80ff[sim]|r"
    elseif db.testMode and db.devTab and db.taxiOn and not r then title = title .. " |cffff8040[test]|r" end
    -- moments that need the player: a minimised bar comes back for them
    local alert = nil
    if request then alert = "request"
    elseif r and (r.state == "arrived" or r.summonUp or r.portalUp) then alert = r.state .. tostring(r.summonUp) .. tostring(r.portalUp)
    elseif AT.help.clickAt then alert = "click" .. AT.help.clickAt
    elseif AT.help.called and not AT.help.warlock then alert = "called" .. AT.help.called.t
    elseif hostOn and AT.NextPassenger and AT.NextPassenger() then alert = "next" .. AT.NextPassenger().name
    elseif qjob then alert = "queue" .. qjob.id .. qjob.state
    elseif AT.AskYes and AT.ask and AT.ask.yes[1] then alert = "askyes" .. AT.ask.yes[1].name end
    bar.alert = alert
    if bar.minimized then
        local small = db.minMode ~= "hide"
        if alert and alert ~= bar.minAlert and not small then
            bar.minimized = false          -- hidden bar: it comes back for what needs you
            bar:SetAlpha(1); bar:EnableMouse(true); bar:Show()
        else
            bar:Hide()
            local m = bar.mini
            m:SetShown(small)
            if small then
                m.icon:SetTexture(icon)
                m.text:SetText(title)
                local helping = not r and not hostOn and not hostBar and (db.helperOn or AT.help.warlock ~= nil)
                m.stop:SetShown(helping and true or false)
                m.text:SetPoint("RIGHT", m, "RIGHT", helping and -50 or -26, 0)
                if not m.placed then m.Place(); m.placed = true end
                local new = alert and alert ~= bar.minAlert
                m.glow:SetShown(new and true or false)
                if new then m.glowAnim:Play() else m.glowAnim:Stop() end
            end
            updateSecure()
            bar:Hide()
            return
        end
    end
    bar.mini:Hide()
    bar.icon.pic:SetTexture(icon)
    bar.icon.pic:SetTexCoord(0.08, 0.92, 0.08, 0.92)
    -- hosting, but away or on a flight: say so, nobody sees the taxi meanwhile
    local paused = (hostOn and not r) and AT.PausedWhy and AT.PausedWhy()
    if paused then
        sub = "|cffff9040" .. AT.LF("Paused: %s - travellers do not see your taxi until you are back.", (paused == "afk" and L["you are away (AFK)"] or L["you are on a flight"])) .. "|r"
    end
    bar.title:SetText(title)
    bar.sub:SetText(sub)
    bar.simTag:SetShown(AT.sim ~= nil)
    -- grow downward for the steps (the small strip stays as it is)
    local lines = barSteps()
    -- the big rating stars need a little more room under the text
    local extra = bar.stars:IsShown() and 12 or 0
    bar.steps:SetPoint("TOPLEFT", bar, "TOPLEFT", 16, -60 - extra)
    bar.stepLine:SetPoint("TOPLEFT", 10, -55 - extra)
    bar.stepLine:SetPoint("TOPRIGHT", -10, -55 - extra)
    if lines and #lines > 0 then
        bar.steps:SetText(table.concat(lines, "\n"))
        bar.steps:Show(); bar.stepLine:Show()
        local h = bar.steps:GetStringHeight()
        if type(h) ~= "number" or h <= 0 then h = #lines * 16 end
        bar:SetHeight(56 + extra + 8 + h + 10)
    else
        bar.steps:Hide(); bar.stepLine:Hide()
        bar:SetHeight(56 + extra)
    end
    updateSecure()
end

-- ===========================================================================
-- minimap button

local mm

local function placeMinimap()
    local angle = math.rad(AzerothTaxiDB.minimapAngle or 215)
    local radius = ((Minimap:GetWidth() or 140) / 2) + 8
    mm:ClearAllPoints()
    mm:SetPoint("CENTER", Minimap, "CENTER", math.cos(angle) * radius, math.sin(angle) * radius)
end

local function buildMinimap()
    mm = CreateFrame("Button", "AzerothTaxiMinimapButton", Minimap)
    mm:SetSize(28, 28)
    mm:SetFrameStrata("MEDIUM")
    mm:SetFrameLevel(8)
    mm:RegisterForClicks("LeftButtonUp", "RightButtonUp")
    mm:RegisterForDrag("LeftButton")
    mm:SetHighlightTexture("Interface\\Minimap\\UI-Minimap-ZoomButton-Highlight")
    local bg = mm:CreateTexture(nil, "BACKGROUND")
    bg:SetPoint("TOPLEFT", 1.5, -1.5)
    bg:SetPoint("BOTTOMRIGHT", -1.5, 1.5)
    bg:SetColorTexture(0.04, 0.04, 0.05, 1)
    local icon = mm:CreateTexture(nil, "ARTWORK")
    icon:SetPoint("TOPLEFT", 3, -3)
    icon:SetPoint("BOTTOMRIGHT", -3, 3)
    icon:SetTexture(MEDIA .. "logo")
    if mm.CreateMaskTexture then
        pcall(function()
            local mask = mm:CreateMaskTexture()
            mask:SetTexture("Interface\\CharacterFrame\\TempPortraitAlphaMask", "CLAMPTOBLACKADDITIVE", "CLAMPTOBLACKADDITIVE")
            mask:SetAllPoints(mm)
            bg:AddMaskTexture(mask)
            icon:AddMaskTexture(mask)
        end)
    end
    local ring = mm:CreateTexture(nil, "OVERLAY")
    ring:SetAllPoints(mm)
    ring:SetTexture(MEDIA .. "minimap_ring")

    mm:SetScript("OnDragStart", function(self)
        self:SetScript("OnUpdate", function()
            local mx, my = Minimap:GetCenter()
            local px, py = GetCursorPosition()
            local scale = Minimap:GetEffectiveScale()
            px, py = px / scale, py / scale
            AzerothTaxiDB.minimapAngle = math.deg(math.atan2(py - my, px - mx))
            placeMinimap()
        end)
    end)
    mm:SetScript("OnDragStop", function(self) self:SetScript("OnUpdate", nil) end)
    mm:SetScript("OnClick", function(_, btn)
        if btn == "RightButton" then AT.OpenOptions()
        else AT.ToggleWindow() end   -- the bar stays as the player set it (big or small)
    end)
    mm:SetScript("OnEnter", function(self)
        S.TipOwner(self, "ANCHOR_LEFT")
        S.TipTitle(L["Azeroth Taxi"], L["Summons and portals between players"])
        GameTooltip:AddLine(" ")
        S.TipHint(L["Left-click: open Azeroth Taxi"])
        S.TipHint(L["Right-click: options"])
        S.TipHint(L["Drag: move"])
        GameTooltip:Show()
    end)
    mm:SetScript("OnLeave", function() GameTooltip:Hide() end)
    placeMinimap()
    mm:SetShown(not AzerothTaxiDB.minimapHide)
end

-- ===========================================================================
-- options (Esc > Options > AddOns)

local category, panel

local optionPages = {}

-- An options page: the main one, or a sub-page under the + in Esc > Options > AddOns
local function optionsPage(name, title, desc)
    -- the page Blizzard shows is "outer"; everything goes on "f", a scroll child, so a long page
    -- (or a long translation) scrolls instead of running past the frame
    local outer = CreateFrame("Frame")
    outer:Hide()
    outer.name = name
    local sf = CreateFrame("ScrollFrame", nil, outer, "UIPanelScrollFrameTemplate")
    sf:SetPoint("TOPLEFT", 0, -4)
    sf:SetPoint("BOTTOMRIGHT", -28, 4)
    local f = CreateFrame("Frame", nil, sf)
    f:SetSize(600, 400)
    sf:SetScrollChild(f)
    f.outer, f.scroll = outer, sf
    f.name = name
    f.checks = {}
    local function fit()
        local w = sf:GetWidth() or 0
        if w > 50 then f:SetWidth(w) end
        -- the height of everything on the page: the lowest child or text
        local top, low = f:GetTop(), nil
        if top then
            local function scan(...)
                for i = 1, select("#", ...) do
                    local o = select(i, ...)
                    if o and o:IsShown() and o.GetBottom then
                        local b = o:GetBottom()
                        if b and (not low or b < low) then low = b end
                    end
                end
            end
            scan(f:GetChildren())
            scan(f:GetRegions())
        end
        local h = math.max(-(f.y or 0) + 40, low and (top - low + 24) or 0, 100)
        f:SetHeight(h)
        local range = math.max(0, h - (sf:GetHeight() or 0))
        if sf.ScrollBar then sf.ScrollBar:SetShown(range > 1) end
        if range <= 1 then sf:SetVerticalScroll(0) end
    end
    f.Fit = fit
    outer:SetScript("OnShow", function() fit(); if C_Timer then C_Timer.After(0, fit); C_Timer.After(0.2, fit) end end)
    sf:SetScript("OnSizeChanged", fit)
    f:SetScript("OnShow", function(self) for _, sync in ipairs(self.checks) do sync() end end)
    local t = S.Text(f, "GameFontNormalLarge", L[title or name], S.GOLD)
    t:SetPoint("TOPLEFT", 16, -16)
    if desc then
        local d = S.Text(f, "GameFontHighlightSmall", L[desc], S.GRAY)
        d:SetPoint("TOPLEFT", t, "BOTTOMLEFT", 0, -6)
        d:SetWidth(560)
        d:SetJustifyH("LEFT")
    end
    f.y = -60
    function f:Check(label, key, tip, onChange, invert)
        local cb = CreateFrame("CheckButton", nil, self, "UICheckButtonTemplate")
        cb:SetPoint("TOPLEFT", 16, self.y)
        local fs = S.Text(cb, "GameFontHighlight", L[label])
        fs:SetPoint("LEFT", cb, "RIGHT", 4, 1)
        local tipH = 0
        if tip then
            local d = S.Text(cb, "GameFontHighlightSmall", L[tip], S.GRAY)
            d:SetPoint("TOPLEFT", fs, "BOTTOMLEFT", 0, -2)
            d:SetWidth(520)
            d:SetJustifyH("LEFT")
            tipH = d.GetStringHeight and d:GetStringHeight() or 0   -- translations run longer: the next line moves down
        end
        local function sync()
            local v = AzerothTaxiDB and AzerothTaxiDB[key] and true or false
            if invert then v = not v end
            cb:SetChecked(v)
        end
        cb:SetScript("OnShow", sync)
        self.checks[#self.checks + 1] = sync
        sync()
        cb:SetScript("OnClick", function(selfCb)
            local v = selfCb:GetChecked() and true or false
            if invert then v = not v end
            AzerothTaxiDB[key] = v
            if onChange then onChange(v) end
            AT.Refresh()
        end)
        self.y = self.y - (tip and math.max(44, 22 + (tipH or 0) + 6) or 30)
        return cb
    end
    optionPages[#optionPages + 1] = outer
    return f
end

local function buildOptions()
    -- main page
    panel = optionsPage("Azeroth Taxi", " ", nil)
    -- logo and title
    local logo = S.Round(panel, 84, MEDIA .. "logo", { 0, 1, 0, 1 })
    logo:SetPoint("TOPLEFT", 14, -12)
    local title = S.Text(panel, "GameFontNormalHuge", L["Azeroth Taxi"], S.GOLD)
    title:SetPoint("TOPLEFT", logo, "TOPRIGHT", 14, -14)
    local tag = S.Text(panel, "GameFontHighlight", L["Get anywhere in Azeroth in seconds - summons and portals from other players."], S.HEAD)
    tag:SetPoint("TOPLEFT", title, "BOTTOMLEFT", 0, -6)

    -- three short blocks, each under the one before
    local last
    local function block(head, body)
        local h = S.Text(panel, "GameFontNormalLarge", head, S.GOLD)
        if last then h:SetPoint("TOPLEFT", last, "BOTTOMLEFT", 0, -14) else h:SetPoint("TOPLEFT", 18, -112) end
        local t = S.Text(panel, "GameFontHighlight", body, S.TEXT)
        t:SetPoint("TOPLEFT", h, "BOTTOMLEFT", 0, -6)
        t:SetWidth(600)
        t:SetJustifyH("LEFT")
        t:SetSpacing(3)
        last = t
        return t
    end
    local W = S.Hex(S.ROLE.warlock)
    local M = S.Hex(S.ROLE.mage)
    local H = S.Hex(S.ROLE.helper)
    block(L["Travel"],
        AT.LF("Pick a city, a dungeon or a raid and click %sSummon me|r. The addon finds a warlock or a mage who gives rides there and puts you in their group. A few seconds later you are there - then you pay the driver.", S.Hex(S.GOLD)))
    block(L["Earn gold"],
        AT.LF("%sWarlocks|r and %smages|r: host a taxi. Set your price, and travellers come to you.\n%sEveryone else|r: become a helper. Click a warlock's summoning portal and share a third of every fare - any class, any level.", W, M, H))
    block(L["Fair prices"],
        AT.LF("Every driver sets his own price - any price, or free - and the addon suggests one from what other taxis ask, so it follows the market.\n%sFree rides grow the taxi.|r The more players have the addon, the more taxis there are. A few free summons for newcomers, low levels or your guild go a long way.", S.Hex(S.ROLE.fel)))

    local welcomeBtn = S.Button(panel, L["Roles"], 150, 24)
    welcomeBtn:SetPoint("TOPLEFT", last, "BOTTOMLEFT", 0, -22)
    welcomeBtn:SetScript("OnClick", function() if AT.ShowWelcome then AT.ShowWelcome() end end)
    local openBtn = S.Button(panel, L["Open Azeroth Taxi"], 150, 24)
    openBtn:SetPoint("LEFT", welcomeBtn, "RIGHT", 8, 0)
    openBtn:SetScript("OnClick", function() AT.ToggleWindow() end)
    local howBtn = S.Button(panel, L["How it works"], 150, 24)
    howBtn:SetPoint("LEFT", openBtn, "RIGHT", 8, 0)
    howBtn:SetScript("OnClick", function() if AT.ShowTutorial then AT.ShowTutorial() end end)
    local tourMain = S.Button(panel, L["Quick tour"], 150, 24)
    tourMain:SetPoint("LEFT", howBtn, "RIGHT", 8, 0)
    tourMain:SetScript("OnClick", function() if AT.ShowTour then AT.ShowTour() end end)
    local cmds = S.Text(panel, "GameFontHighlightSmall", GRAY .. L["All settings: click + next to Azeroth Taxi on the left. Commands lists everything you can type."] .. "|r", S.GRAY)
    cmds:SetPoint("TOPLEFT", welcomeBtn, "BOTTOMLEFT", 0, -10)
    -- a little joke from the author
    local ps = S.Text(panel, "GameFontHighlightSmall", "", S.TEXT)
    ps:SetText(AT.LF("%sP.S.|r Fair prices for everyone - except %sCleric Eastwood|r, the author of this addon. He always rides for free. House rules!", S.Hex(S.GOLD), S.Hex(S.ROLE.helper)))
    ps:SetPoint("TOPLEFT", cmds, "BOTTOMLEFT", 0, -18)
    ps:SetWidth(600)
    ps:SetJustifyH("LEFT")

    -- travel
    local travel = optionsPage("Travel", "Travel", "When you take a taxi.")
    travel:Check("Join the taxi's group by itself", "autoAccept", "On by default. The invite from the taxi you picked - or the warlock you help - is accepted for you.")
    travel:Check("Leave the group after paying", "autoLeave", "On by default. After the summon or the portal and the payment you leave the taxi's group.")
    travel:Check("Thank the driver with an emote", "thank", "On by default. A /thank at the driver when you pay.")

    -- helper
    local helperPage = optionsPage("Helper", "Helper",
        "A warlock needs two other players to summon. Helpers stand next to him, click his summoning portal and get a share of every fare. Any class, any level.")
    helperPage:Check("I am a helper", "helperOn",
        "On by default, for everyone. Warlocks in your zone see you and can ask you for help - they need two players next to them for every summon.\n"
        .. "What you do: you hear a sound and see HELP WANTED. Click Help (or No thanks if you are busy), accept his invite, walk to him and click his summoning portal when the bar glows. About a minute; you get a share of the fare.\n"
        .. "Never in a group, a fight or a dungeon. OFF: nobody asks you.",
        function(v) AT.SetHelper(v) end)
    helperPage:Check("Ask me also when I am not a helper", "helperAuto",
        "On by default. When you are free (not in a group, a fight or a dungeon) and a warlock in your zone needs a hand, you get a short question - Help or No thanks. Nothing happens without your click.")

    -- the light above the drivers
    local light = optionsPage("Light above drivers", "Light above taxi drivers", "A light and a name tag above warlocks and mages who host near you, so you find them in a crowd. Warlocks also see helpers. Needs friendly nameplates.")
    local preview = S.Panel(light, { 0.03, 0.03, 0.04, 1 })
    preview:SetPoint("TOPLEFT", 300, -64)
    preview:SetSize(180, 330)
    preview:SetClipsChildren(true)
    local floor = preview:CreateTexture(nil, "BACKGROUND", nil, 1)
    floor:SetAllPoints()
    floor:SetTexture(131824)
    floor:SetTexCoord(0.35, 0.65, 0.2, 0.8)
    floor:SetAlpha(0.15)
    local pname = S.Text(preview, "GameFontNormalSmall", L["Gromlok Darkfire"], S.TEXT)
    pname:SetPoint("BOTTOM", 0, 22)
    local ptex = S.Round(preview, 40, "Interface\\TargetingFrame\\UI-Classes-Circles",
        CLASS_ICON_TCOORDS and CLASS_ICON_TCOORDS.WARLOCK or { 0.75, 1, 0.25, 0.5 })
    ptex:SetPoint("BOTTOM", 0, 38)
    local holders = {}
    local function showPreview()
        for _, h in pairs(holders) do h:Hide() end
        local style = AzerothTaxiDB.beamStyle or "role"
        if style == "off" then return end
        if style == "role" then style = "fel" end
        local h = holders[style]
        if not h then
            h = CreateFrame("Frame", nil, preview)
            h:SetSize(80, 200)
            h:SetScale(1)
            h:SetPoint("BOTTOM", preview, "BOTTOM", 0, 82)
            AT.BuildBeam(h, style)
            holders[style] = h
        end
        h:Show()
        for _, g in ipairs(h.groups or {}) do g:Play() end
    end
    local radios = {}
    local ry = -66
    for _, b in ipairs(AT.BEAMS) do
        local rb = CreateFrame("CheckButton", nil, light, "UIRadioButtonTemplate")
        rb:SetPoint("TOPLEFT", 18, ry)
        local fs = S.Text(rb, "GameFontHighlight", L[b.name])
        fs:SetPoint("LEFT", rb, "RIGHT", 6, 0)
        local ds = S.Text(rb, "GameFontHighlightSmall", L[b.desc], S.GRAY)
        ds:SetPoint("TOPLEFT", fs, "BOTTOMLEFT", 0, -2)
        ds:SetWidth(240)
        ds:SetJustifyH("LEFT")
        rb:SetScript("OnClick", function()
            AzerothTaxiDB.beamStyle = b.key
            for _, other in ipairs(radios) do other:SetChecked(other.key == b.key) end
            showPreview()
            AT.Refresh()
        end)
        rb.key = b.key
        radios[#radios + 1] = rb
        ry = ry - 44
    end
    local plates = S.Text(light, "GameFontHighlightSmall", "", S.GRAY)
    plates:SetPoint("TOPLEFT", 18, ry - 8)
    plates:SetWidth(260)
    plates:SetJustifyH("LEFT")
    local platesBtn = S.Button(light, L["Turn them on"], 140, 24)
    platesBtn:SetPoint("TOPLEFT", 18, ry - 44)
    local function refreshLight()
        local style = AzerothTaxiDB.beamStyle or "role"
        for _, rb in ipairs(radios) do rb:SetChecked(rb.key == style) end
        showPreview()
        local on = AT.FriendlyPlatesOn and AT.FriendlyPlatesOn()
        plates:SetText(on and L["Friendly nameplates are on: the light shows above drivers near you."]
            or L["The light hangs on player nameplates, and friendly nameplates are off."])
        platesBtn:SetShown(not on)
    end
    platesBtn:SetScript("OnClick", function() AT.TurnOnFriendlyPlates(); refreshLight() end)
    light:SetScript("OnShow", refreshLight)

    -- battleground queue driver: any class, at a battlemaster
    local qPage = optionsPage("Queue driver", "Battleground queue driver",
        "Any class. Players far from a battlemaster ask for a queue; you stand at one (any capital), invite them, press Join as Group at the battlemaster and leave the group - they stay in the queue and pay you by mail.")
    qPage:Check("I drive battleground queues", "queueOn",
        "Off by default. While on and at a battlemaster (alone, not in a group), riders in your level bracket are sent to you. Every step is your click: Invite, Join as Group, Leave group. Leave your own queue afterwards if you do not want to play.",
        function(v) AT.SetQueueDriver(v) end)
    do
        local pl = S.Text(qPage, "GameFontNormal", L["Your price per queue"], S.HEAD)
        pl:SetPoint("TOPLEFT", 20, qPage.y - 4)
        local minus = S.Button(qPage, "-", 26, 24)
        minus:SetPoint("TOPLEFT", 20, qPage.y - 24)
        local price = S.Text(qPage, "GameFontHighlightLarge", "")
        price:SetPoint("LEFT", minus, "RIGHT", 10, 0)
        price:SetWidth(90)
        local plus = S.Button(qPage, "+", 26, 24)
        plus:SetPoint("LEFT", price, "RIGHT", 10, 0)
        local free = S.Button(qPage, L["Free"], 50, 22)
        free:SetPoint("LEFT", plus, "RIGHT", 10, 0)
        local sugg = S.Button(qPage, AT.LF("Suggested: %s", AT.Money(C.QUEUE_DEFAULT)), 140, 22)
        sugg:SetPoint("LEFT", free, "RIGHT", 6, 0)
        local function sync() price:SetText(AT.Money(AT.QueuePrice(), "0")) end
        local function step(sign) AT.SetQueuePrice(AT.QueuePrice() + sign * (IsShiftKeyDown() and 100 or C.PRICE_STEP)); sync() end
        minus:SetScript("OnClick", function() step(-1) end)
        plus:SetScript("OnClick", function() step(1) end)
        minus:Tip(L["Price"], L["Click: 5s. Shift-click: 1s."])
        plus:Tip(L["Price"], L["Click: 5s. Shift-click: 1s."])
        free:SetScript("OnClick", function() AT.SetQueuePrice(0); sync() end)
        sugg:SetScript("OnClick", function() AT.SetQueuePrice(C.QUEUE_DEFAULT); sync() end)
        qPage.checks[#qPage.checks + 1] = sync
        sync()
        local note = S.Text(qPage, "GameFontHighlightSmall", L["No limits: any price, or free. The rider pays by mail after the queue - the addon fills the letter in for him."], S.GRAY)
        note:SetPoint("TOPLEFT", minus, "BOTTOMLEFT", 0, -10)
        note:SetWidth(540)
        note:SetJustifyH("LEFT")
        qPage.y = qPage.y - 90
    end

    -- on call: ride requests (warlocks and mages)
    local ocPage = optionsPage("On call", "On call: ride requests",
        "Warlocks and mages. A traveller names where he wants to go and what he pays. When it is one of your zones and at least your minimum, a small card asks you: Accept, Decline or ask for more. You keep playing - no need to stand at a stop.")
    ocPage:Check("I take ride requests (on call)", "reqOn",
        "Off by default. Warlocks: summons to your zones (you go there, then summon as usual). Mages: portals for travellers in your zones. In a fight the card waits until it is over; never in a dungeon.",
        function(v) if AT.SetReqOn then AT.SetReqOn(v) end end)
    do
        local pl = S.Text(ocPage, "GameFontNormal", L["Your minimum"], S.HEAD)
        pl:SetPoint("TOPLEFT", 20, ocPage.y - 4)
        local minus = S.Button(ocPage, "-", 26, 24)
        minus:SetPoint("TOPLEFT", 20, ocPage.y - 24)
        local price = S.Text(ocPage, "GameFontHighlightLarge", "")
        price:SetPoint("LEFT", minus, "RIGHT", 10, 0)
        price:SetWidth(90)
        local plus = S.Button(ocPage, "+", 26, 24)
        plus:SetPoint("LEFT", price, "RIGHT", 10, 0)
        local any = S.Button(ocPage, L["Any price"], 90, 22)
        any:SetPoint("LEFT", plus, "RIGHT", 10, 0)
        local function sync() price:SetText(AT.ReqMin and AT.Money(AT.ReqMin(), "0") or "") end
        local function step(sign) if AT.SetReqMin then AT.SetReqMin(AT.ReqMin() + sign * (IsShiftKeyDown() and 100 or 5000)); sync() end end
        minus:SetScript("OnClick", function() step(-1) end)
        plus:SetScript("OnClick", function() step(1) end)
        minus:Tip(L["Your minimum"], L["Click: 50s. Shift-click: 1s."])
        plus:Tip(L["Your minimum"], L["Click: 50s. Shift-click: 1s."])
        any:SetScript("OnClick", function() if AT.SetReqMin then AT.SetReqMin(0); sync() end end)
        ocPage.checks[#ocPage.checks + 1] = sync
        sync()
        local note = S.Text(ocPage, "GameFontHighlightSmall", L["Requests below it never reach you. The traveller sets the price; you can still ask for more on the card."], S.GRAY)
        note:SetPoint("TOPLEFT", minus, "BOTTOMLEFT", 0, -10)
        note:SetWidth(540)
        note:SetJustifyH("LEFT")
        local zl = S.Text(ocPage, "GameFontNormal", L["Your zones"], S.HEAD)
        zl:SetPoint("TOPLEFT", note, "BOTTOMLEFT", 0, -16)
        local zn = S.Text(ocPage, "GameFontHighlightSmall", "", S.GRAY)
        zn:SetPoint("TOPLEFT", zl, "BOTTOMLEFT", 0, -4)
        zn:SetWidth(540)
        zn:SetJustifyH("LEFT")
        local boxes = {}
        local choices = AT.ReqZoneChoices and AT.ReqZoneChoices() or {}
        local COLS, ROW = 3, 24
        for i, z in ipairs(choices) do
            local cb = CreateFrame("CheckButton", nil, ocPage, "UICheckButtonTemplate")
            local col, row = (i - 1) % COLS, math.floor((i - 1) / COLS)
            cb:SetPoint("TOPLEFT", zn, "BOTTOMLEFT", col * 185, -6 - row * ROW)
            cb:SetSize(22, 22)
            local fs = S.Text(cb, "GameFontHighlightSmall", z.name)
            fs:SetPoint("LEFT", cb, "RIGHT", 2, 1)
            fs:SetWidth(155)
            fs:SetJustifyH("LEFT")
            cb.map = z.map
            cb:SetScript("OnClick", function(self)
                if AT.ToggleReqZone then AT.ToggleReqZone(self.map) end
                for _, b in ipairs(boxes) do b:SetChecked(AT.ReqZonePicked(b.map)) end
            end)
            boxes[#boxes + 1] = cb
        end
        local function syncZones()
            for _, b in ipairs(boxes) do b:SetChecked(AT.ReqZonePicked and AT.ReqZonePicked(b.map) or false) end
            zn:SetText(AT.LF("Up to %s, besides the zone you stand in (it always counts).", C.REQ_ZONES_MAX or 5))
        end
        ocPage.checks[#ocPage.checks + 1] = syncZones
        syncZones()
        ocPage.y = ocPage.y - 140 - math.ceil(#choices / COLS) * ROW
    end

    -- general
    local general = optionsPage("General", "General")
    -- the language: the game's by default; Polish players pick it here (WoW has no Polish client)
    do
        -- a drop-down list: click the button, pick a language from the list
        local langBtn = S.Button(general, "", 220, 24)
        langBtn:SetPoint("TOPLEFT", 20, general.y)
        local langNote = S.Text(general, "GameFontHighlightSmall", "", S.GOLD)
        langNote:SetPoint("TOPLEFT", langBtn, "BOTTOMLEFT", 2, -6)
        local reloadBtn = S.Button(general, L["Reload now"], 120, 22)
        reloadBtn:SetPoint("LEFT", langNote, "RIGHT", 10, 0)
        reloadBtn:SetScript("OnClick", function() ReloadUI() end)
        reloadBtn:Hide()
        local function langName(code)
            code = code or "auto"
            for _, x in ipairs(AT.LANGUAGES) do if x.code == code then return x.code == "auto" and L["Game language"] or x.name end end
            return code
        end
        local function sync() langBtn:SetText(L["Language"] .. ": " .. langName(AzerothTaxiDB and AzerothTaxiDB.lang)) end
        langBtn:SetScript("OnShow", sync)
        sync()
        local ruOk = true   -- the game fonts of EU and US clients show Cyrillic too
        local list = CreateFrame("Frame", nil, general, BackdropTemplateMixin and "BackdropTemplate" or nil)
        list:SetPoint("TOPLEFT", langBtn, "BOTTOMLEFT", 0, -2)
        list:SetFrameStrata("FULLSCREEN_DIALOG")
        list:SetToplevel(true)
        if list.SetBackdrop then
            list:SetBackdrop({ bgFile = "Interface\\Buttons\\WHITE8X8", edgeFile = "Interface\\Buttons\\WHITE8X8", edgeSize = 1 })
            list:SetBackdropColor(0.06, 0.05, 0.04, 0.97)
            list:SetBackdropBorderColor(0.6, 0.5, 0.25, 1)
        end
        list:EnableMouse(true)
        list:Hide()
        local rows = {}
        for i, x in ipairs(AT.LANGUAGES) do
            local r = CreateFrame("Button", nil, list)
            r:SetSize(218, 20)
            r:SetPoint("TOPLEFT", 1, -1 - (i - 1) * 20)
            r.hl = r:CreateTexture(nil, "HIGHLIGHT")
            r.hl:SetAllPoints()
            r.hl:SetColorTexture(1, 0.82, 0, 0.18)
            r.fs = S.Text(r, "GameFontHighlight", "", S.TEXT)
            r.fs:SetPoint("LEFT", 10, 0)
            r.code = x.code
            r:SetScript("OnClick", function()
                list:Hide()
                if x.code == "ruRU" and not ruOk then return end
                local was = AzerothTaxiDB.lang or "auto"
                AzerothTaxiDB.lang = x.code ~= "auto" and x.code or nil
                AT.SetLanguage(AzerothTaxiDB.lang)
                sync()
                if (AzerothTaxiDB.lang or "auto") ~= was then
                    langNote:SetText(L["Reload to see every window in the new language."])
                    reloadBtn:SetText(L["Reload now"])
                    reloadBtn:Show()
                end
            end)
            r:SetScript("OnEnter", function(self)
                if x.code == "ruRU" and not ruOk then
                    S.TipOwner(self, "ANCHOR_RIGHT")
                    S.TipTitle(x.name)
                    GameTooltip:AddLine(L["Russian needs the Russian game client (its font)."], 0.8, 0.8, 0.8, true)
                    GameTooltip:Show()
                end
            end)
            r:SetScript("OnLeave", function() GameTooltip:Hide() end)
            rows[i] = r
        end
        list:SetSize(220, #rows * 20 + 2)
        list:SetScript("OnShow", function()
            local cur = AzerothTaxiDB.lang or "auto"
            for _, r in ipairs(rows) do
                local mark = (r.code == cur) and "|cff59d959> |r" or "   "
                r.fs:SetText(mark .. langName(r.code))
                if r.code == "ruRU" and not ruOk then r.fs:SetTextColor(0.5, 0.5, 0.5) else r.fs:SetTextColor(1, 1, 1) end
            end
        end)
        general.outer:HookScript("OnHide", function() list:Hide() end)
        langBtn:SetScript("OnClick", function() list:SetShown(not list:IsShown()) end)
        langBtn:Tip(L["Language"], L["Pick a language from the list. Polish has no WoW client of its own: pick it here."])
        general.y = general.y - 62
    end
    general:Check("Show the welcome screen at login", "hideWelcome", "On by default. The four roles, each time you log in.", nil, true)
    general:Check("Thank-you note at login", "thanksOff", "On by default. A small note at the top of the screen for a few seconds: the taxi network grows with every player who installs it.", nil, true)
    general:Check("Tell me where travellers wait", "nudgeOff", "On by default. Warlocks and mages who do not host: a line in your chat (at most every 2 hours) when several travellers looked for a ride in the last hour.", nil, true)
    general:Check("Friendly nameplates during rides", "autoPlatesOff", "On by default. While a ride or a summon goes on, friendly nameplates come on (out of combat) so the light above the taxi shows; afterwards they go back to how you had them.", nil, true)
    general:Check("Show Sleeping Bag quest stops on the map", "bagStopsOff", "On by default. The five places of the Cozy Sleeping Bag quest chain (level 14+) as small amber dots. Also a click on the row in the map's legend.", nil, true)
    general:Check("Show battlegrounds on the map", "bgPinsOff", "On by default. The battleground entrances of your side, with the game's own icons. Also a click on the row in the map's legend.", nil, true)
    general:Check("Sounds", "sound", "On by default. A short sound when a taxi is found, a passenger comes, or a warlock calls you.")
    general:Check("Steps on the bar", "barSteps", "On by default. During a ride, a summon or a help the bar grows downward and lists every step: done, in progress, next.")
    general:Check("Host bar for warlocks and mages", "hostBar", "On by default. The bar stays on screen: the checklist, Start, Find helpers. The - on the bar hides it until you click the minimap button.")
    general:Check("Fade the window while you move or fight", "fadeOff", "On by default. The window turns see-through; the mouse on it brings it back.", function(v) AzerothTaxiDB.fade = not v end, true)
    general:Check("Minimise the bar to a small strip", "minHide", "On by default. The - on the bar leaves a small strip with the status, which glows when something needs you. Off: the bar hides completely and comes back by itself.",
        function(v) AzerothTaxiDB.minMode = v and "hide" or "mini" end, true)
    local tourBtn = S.Button(general, L["Quick tour"], 140, 24)
    tourBtn:SetPoint("TOPRIGHT", -24, -60)
    tourBtn:SetScript("OnClick", function() if AT.ShowTour then AT.ShowTour() end end)
    general:Check("Hide the minimap button", "minimapHide", "Off by default. Without it: /taxi.", function(v) if mm then mm:SetShown(not v) end end)
    general:Check("Lock the status bar", "barLocked", "Off by default. Locked, the bar cannot be dragged.")
    if AT.Config.DEV_BUILD and AzerothTaxiDB.devTab then
        general:Check("Test mode", "testMode", "Development build only. Any class can host or help, no shards or stop needed.")
    end
    local reset = S.Button(general, L["Reset bar position"], 160, 24)
    reset:SetPoint("TOPLEFT", 20, general.y - 8)
    reset:SetScript("OnClick", function() AzerothTaxiDB.barPos, AzerothTaxiDB.miniPos = nil, nil; AT.PlaceBar(); if bar.mini then bar.mini.Place() end end)

    -- report a bug or an idea: write, send - the version and the error log go with it
    local bug = optionsPage("Report a bug", "Report a bug or an idea",
        "Something went wrong, or you miss something? Tell the author in a few words. Your addon version and error log are added for you.")
    local function textBox(parent, y, h, readOnly)
        local bg = S.Panel(parent, { 0, 0, 0, 0.55 }, S.BORDER)
        bg:SetPoint("TOPLEFT", 18, y)
        bg:SetSize(560, h)
        local sf = CreateFrame("ScrollFrame", nil, bg, "UIPanelScrollFrameTemplate")
        sf:SetPoint("TOPLEFT", 8, -6)
        sf:SetPoint("BOTTOMRIGHT", -28, 6)
        local eb = CreateFrame("EditBox", nil, sf)
        eb:SetMultiLine(true)
        eb:SetAutoFocus(false)
        eb:SetFontObject(ChatFontNormal)
        eb:SetWidth(520)
        eb:SetMaxLetters(readOnly and 0 or 800)
        eb:SetScript("OnEscapePressed", eb.ClearFocus)
        sf:SetScrollChild(eb)
        bg:EnableMouse(true)
        bg:SetScript("OnMouseDown", function() eb:SetFocus() end)
        if readOnly then
            eb:SetScript("OnEditFocusGained", function(self) self:HighlightText() end)
            eb:SetScript("OnTextChanged", function(self, user) if user and self.fixed then self:SetText(self.fixed); self:HighlightText() end end)
        end
        return eb, bg
    end
    local hint1 = S.Text(bug, "GameFontNormal", L["1. What happened? What did you expect?"], S.HEAD)
    hint1:SetPoint("TOPLEFT", 18, -64)
    local input = textBox(bug, -84, 110)
    local withLog = CreateFrame("CheckButton", nil, bug, "UICheckButtonTemplate")
    withLog:SetPoint("TOPLEFT", 14, -200)
    withLog:SetChecked(true)
    local wl = S.Text(withLog, "GameFontHighlight", L["Add my error log (recommended - it helps to find the bug fast)"])
    wl:SetPoint("LEFT", withLog, "RIGHT", 4, 1)
    local sendBtn = S.Button(bug, L["Send report"], 140, 26, "primary")
    sendBtn:SetPoint("TOPLEFT", 20, -234)
    local status = S.Text(bug, "GameFontHighlightSmall", "", S.TEXT)
    status:SetPoint("LEFT", sendBtn, "RIGHT", 12, 0)
    status:SetWidth(400)
    status:SetJustifyH("LEFT")
    local hint2 = S.Text(bug, "GameFontNormal", L["2. Your report - copy it (click, Ctrl+C) and e-mail it or post it on CurseForge:"], S.HEAD)
    hint2:SetPoint("TOPLEFT", 18, -276)
    local out, outBg = textBox(bug, -296, 150, true)
    local url = S.Text(bug, "GameFontHighlightSmall", L["E-mail:"] .. " " .. string.char(98, 108, 97, 98, 117, 114) .. " [at] " .. string.reverse("pw") .. " [dot] " .. string.reverse("lp")
        .. "    " .. L["or"] .. "    curseforge.com/wow/addons/azeroth-taxi (" .. L["Comments"] .. ")", S.GOLD)
    url:SetPoint("TOPLEFT", outBg, "BOTTOMLEFT", 0, -6)
    hint2:Hide(); outBg:Hide(); url:Hide()
    -- e-mail: WoW cannot open a mail program, so the button gives the address ready to copy (Ctrl+C)
    local mailBtn = S.Button(bug, L["E-mail the author"], 170, 24)
    mailBtn:SetPoint("TOPLEFT", 20, -470)
    local mailBox = CreateFrame("EditBox", nil, bug, "InputBoxTemplate")
    mailBox:SetSize(190, 22)
    mailBox:SetPoint("LEFT", mailBtn, "RIGHT", 14, 0)
    mailBox:SetAutoFocus(false)
    local ADDR = string.char(98, 108, 97, 98, 117, 114) .. "@" .. string.reverse("pw") .. "." .. string.reverse("lp")
    mailBox:SetScript("OnTextChanged", function(self, user) if user then self:SetText(ADDR); self:HighlightText() end end)
    mailBox:SetScript("OnEditFocusGained", function(self) self:HighlightText() end)
    mailBox:SetScript("OnEscapePressed", mailBox.ClearFocus)
    mailBox:Hide()
    local mailHint = S.Text(bug, "GameFontHighlightSmall", L["Press Ctrl+C to copy the address, then paste it in your e-mail. Paste your report from above into the mail."], S.GOLD)
    mailHint:SetPoint("TOPLEFT", mailBtn, "BOTTOMLEFT", 0, -8)
    mailHint:SetWidth(540)
    mailHint:SetJustifyH("LEFT")
    mailHint:Hide()
    mailBtn:SetScript("OnClick", function()
        mailBox:Show(); mailHint:Show()
        mailBox:SetText(ADDR); mailBox:SetFocus(); mailBox:HighlightText()
        if bug.Fit then bug.Fit() end
    end)
    mailBtn:Tip(L["E-mail the author"], L["WoW cannot open your mail program. Click: the address is ready to copy with Ctrl+C."])
    sendBtn:SetScript("OnClick", function()
        local full, err = AT.SubmitReport(input:GetText(), withLog:GetChecked())
        if not full then status:SetText("|cffff8040" .. err .. "|r"); input:SetFocus(); return end
        input:SetText(""); input:ClearFocus()
        out.fixed = full
        out:SetText(full)
        hint2:Show(); outBg:Show(); url:Show()
        status:SetText(AT.IsAuthor() and ("|cff66ff44" .. L["Saved to your inbox."] .. "|r")
            or ("|cff66ff44" .. L["Sent."] .. "|r " .. L["If the author is offline, it goes again at your next logins until he gets it."]))
    end)
    bug:HookScript("OnShow", function()
        local wait = 0
        for _, r in ipairs(AzerothTaxiDB.reports or {}) do if not r.got then wait = wait + 1 end end
        if status:GetText() == "" or status:GetText() == nil then
            status:SetText(wait > 0 and (S.Hex(S.GRAY) .. AT.LF("%s report(s) wait for the author to come online.", wait) .. "|r") or "")
        end
    end)

    -- commands: everything a player can type (the developer ones are not listed here)
    local cmdPage = optionsPage("Commands", "Commands", "Type them in the chat. Everything here is also in the window and on the bar.")
    local list = {
        { "/taxi", "open or close Azeroth Taxi" },
        { "/taxi map", "the map of taxis" },
        { "/taxi stats", "your earnings and ride history" },
        { "/taxi on", "warlock or mage: start hosting (when the checklist is green)" },
        { "/taxi off", "stop hosting and stop helping" },
        { "/taxi helper", "become a helper, or stop helping" },
        { "/taxi price 60s", "warlock or mage: set your price (also 1g20s or 45)" },
        { "/taxi cancel", "cancel your ride" },
        { "/taxi queue", "any class at a battlemaster: queue players for battlegrounds (on / off / price 20s)" },
        { "/taxi calls", "warlock or mage: ride requests on call (on / off / min 2g)" },
        { "/taxi request", "name your price for a ride to the stop you picked" },
        { "/taxi tour", "the quick tour of the window" },
        { "/taxi tutorial", "How it works, step by step" },
        { "/taxi welcome", "the roles screen" },
        { "/taxi news", "what changed in this version" },
        { "/taxi options", "these options" },
        { "/taxi reset", "put the bar back in its place" },
        { "/taxi errors", "how many errors were logged (for bug reports)" },
        { "/taxi bug", "report a bug or an idea" },
        { "/taxi help", "this list in the chat" },
    }
    for i, c in ipairs(list) do
        local k = S.Text(cmdPage, "GameFontNormal", c[1], S.GOLD)
        k:SetPoint("TOPLEFT", 18, -70 - (i - 1) * 22)
        local d = S.Text(cmdPage, "GameFontHighlight", L[c[2]], S.TEXT)
        d:SetPoint("TOPLEFT", 170, -70 - (i - 1) * 22)
    end

    -- sub-pages in order of use: General first, then the roles, the light, and the help pages last
    local ORDER = { General = 1, Travel = 2, Helper = 3, ["Queue driver"] = 3.5, ["On call"] = 3.2, ["Light above drivers"] = 4, Commands = 5, ["Report a bug"] = 6 }
    local first = table.remove(optionPages, 1)
    table.sort(optionPages, function(a, b) return (ORDER[a.name] or 99) < (ORDER[b.name] or 99) end)
    table.insert(optionPages, 1, first)
    if Settings and Settings.RegisterCanvasLayoutCategory then
        category = Settings.RegisterCanvasLayoutCategory(panel.outer, L[panel.name])
        Settings.RegisterAddOnCategory(category)
        for i = 2, #optionPages do
            local pg = optionPages[i]
            if Settings.RegisterCanvasLayoutSubcategory then
                local ok, sub = pcall(Settings.RegisterCanvasLayoutSubcategory, category, pg, L[pg.name])
                if ok then pg.category = sub end
            end
        end
    elseif InterfaceOptions_AddCategory then
        InterfaceOptions_AddCategory(panel.outer)
        for i = 2, #optionPages do
            optionPages[i].parent = panel.name
            InterfaceOptions_AddCategory(optionPages[i])
        end
    end
end

function AT.OpenOptions(which)
    local target = category
    local PAGE = { light = "Light above drivers", bug = "Report a bug" }
    if which and PAGE[which] then
        for _, pg in ipairs(optionPages) do
            if pg.name == PAGE[which] and pg.category then target = pg.category end
        end
    end
    if Settings and Settings.OpenToCategory and target then
        local id = target.GetID and target:GetID() or target.ID
        Settings.OpenToCategory(id)
    elseif InterfaceOptionsFrame_OpenToCategory then
        InterfaceOptionsFrame_OpenToCategory(panel.outer)
        InterfaceOptionsFrame_OpenToCategory(panel.outer)
    end
end

-- ===========================================================================

local refreshers = {}
function AT.OnRefresh(fn) refreshers[#refreshers + 1] = fn end

-- A small thank-you at every login and /reload: the network is young, so every new player counts.
local THANKS = {
    "Every player who installs Azeroth Taxi brings more taxis to the map. Tell your friends and your guild - let's get Azeroth moving!",
    "Quiet on the map? We are just starting! The more players install it, the more warlocks and mages offer rides. Spread the word!",
    "You are one of the first riders! Help the taxi grow: tell a friend, a guildmate or a warlock you know about Azeroth Taxi.",
    "Warlocks and mages earn gold with every ride - and travellers stop walking. Tell them about Azeroth Taxi and watch the map light up!",
    "Each new driver means faster rides for everyone. Know a warlock or a mage? Send them our way!",
}
local toast
local function showThanks()
    if AzerothTaxiDB.thanksOff then return end
    if not toast then
        toast = S.Panel(UIParent, S.BG, S.GOLD, "AzerothTaxiThanks")
        toast:SetSize(460, 74)
        toast:SetPoint("TOP", UIParent, "TOP", 0, -130)
        toast:SetFrameStrata("DIALOG")
        toast:EnableMouse(true)
        toast.logo = S.Round(toast, 50, MEDIA .. "logo", { 0, 1, 0, 1 })
        toast.logo:SetPoint("LEFT", 12, 0)
        toast.title = S.Text(toast, "GameFontNormal", "", S.GOLD)
        toast.title:SetPoint("TOPLEFT", toast.logo, "TOPRIGHT", 12, -2)
        toast.text = S.Text(toast, "GameFontHighlightSmall", "", S.TEXT)
        toast.text:SetPoint("TOPLEFT", toast.title, "BOTTOMLEFT", 0, -4)
        toast.text:SetPoint("RIGHT", toast, "RIGHT", -14, 0)
        toast.text:SetJustifyH("LEFT")
        toast.text:SetSpacing(2)
        local x = S.Text(toast, "GameFontDisableSmall", L["click to close"], S.GRAY)
        x:SetPoint("BOTTOMRIGHT", -8, 5)
        toast:SetScript("OnMouseDown", function(self) self:Hide() end)
        toast:SetScript("OnUpdate", function(self)
            local age = GetTime() - (self.at or 0)
            if age > 14 then self:Hide() elseif age > 12 then self:SetAlpha((14 - age) / 2) end
        end)
    end
    toast.title:SetText(L["Thanks for riding with Azeroth Taxi!"])
    toast.text:SetText(L[THANKS[math.random(#THANKS)]])
    toast.at = GetTime()
    toast:SetAlpha(1)
    toast:Show()
end
AT.ShowThanks = showThanks

function AT.BuildUI()
    buildBar()
    buildMinimap()
    buildOptions()
    if AT.BuildMain then AT.Safe("BuildMain", AT.BuildMain) end
    if AT.BuildWelcome then AT.Safe("BuildWelcome", AT.BuildWelcome) end
    AT.Safe("buildRatePopup", AT.BuildRatePopup)
    local busy = false
    AT.Refresh = function()
        if busy then return end
        busy = true
        AT.Safe("refreshBar", refreshBar)
        for _, fn in ipairs(refreshers) do AT.Safe("refresh", fn) end
        busy = false
    end
    AT.frame:HookScript("OnEvent", function(_, ev)
        if ev == "PLAYER_REGEN_ENABLED" and secureDirty then updateSecure() end
    end)
    AT.OnRefresh(function() if AT.UpdateBeams then AT.UpdateBeams() end end)
    C_Timer.After(7, function() AT.Safe("thanks", showThanks) end)
    if not AzerothTaxiDB.hideWelcome and AT.ShowWelcome then
        C_Timer.After(4, function() AT.Safe("welcome", AT.ShowWelcome) end)
    end
end


-- ===========================================================================
-- Invite bar - for the author only, for the launch. One click opens a whisper about the addon for the
-- next warlock or mage without it; the author reads it and presses Enter himself. Nothing is sent by
-- the addon. "Find more" runs the usual search (/who inside the click). /taxi invitebar shows or hides it.
local ib
local function buildInviteBar()
    ib = S.Panel(UIParent, S.BG, S.BORDER, "AzerothTaxiInviteBar")
    ib:SetSize(300, 92)
    ib:SetPoint("CENTER", 0, 220)
    ib:SetFrameStrata("MEDIUM")
    ib:SetMovable(true); ib:EnableMouse(true); ib:RegisterForDrag("LeftButton")
    ib:SetClampedToScreen(true)
    ib:SetScript("OnDragStart", ib.StartMoving)
    ib:SetScript("OnDragStop", function(self)
        self:StopMovingOrSizing()
        local p, _, rp, x, y = self:GetPoint()
        AzerothTaxiDB.inviteBarPos = { p, rp, x, y }
    end)
    local pos = AzerothTaxiDB.inviteBarPos
    if pos then ib:ClearAllPoints(); ib:SetPoint(pos[1], UIParent, pos[2], pos[3], pos[4]) end
    local t = S.Text(ib, "GameFontNormal", L["Invite to Azeroth Taxi"], S.GOLD)
    t:SetPoint("TOPLEFT", 10, -8)
    local x = S.Button(ib, "x", 20, 18)
    x:SetPoint("TOPRIGHT", -6, -6)
    x:SetScript("OnClick", function() AzerothTaxiDB.inviteBar = false; ib:Hide() end)
    ib.info = S.Text(ib, "GameFontHighlightSmall", "", S.TEXT)
    ib.info:SetPoint("TOPLEFT", 10, -28)
    ib.info:SetWidth(280)
    ib.info:SetJustifyH("LEFT")
    ib.go = S.Button(ib, L["Open whisper"], 150, 24, "primary")
    ib.go:SetPoint("BOTTOMLEFT", 8, 8)
    ib.go:SetScript("OnClick", function()
        local e = AT.InviteNext(true)
        if e then ib.last = e end
    end)
    ib.more = S.Button(ib, L["Find more"], 120, 24)
    ib.more:SetPoint("BOTTOMRIGHT", -8, 8)
    ib.more:SetScript("OnClick", function()
        local ok, cls = AT.WhoHere()
        ib.searched = ok and ((cls == "WARLOCK" and "warlocks" or "mages") .. " in " .. (GetRealZoneText() or "this zone")) or nil
    end)
    local since = 1
    ib:SetScript("OnUpdate", function(_, el)
        since = since + el
        if since < 0.25 then return end
        since = 0
        local list = AT.InviteCandidates(true)
        local w = AT.InviteWait()
        local nxt = list[1]
        local c = nxt and (nxt.class == "WARLOCK" and S.ROLE.warlock or S.ROLE.mage)
        ib.info:SetText(#list .. " near you to invite" .. (nxt and (" - next: " .. S.Hex(c) .. AT.Short(nxt.name) .. "|r "
            .. (nxt.level and (nxt.level .. " ") or "") .. "|cff999999" .. (nxt.area or "") .. "|r") or (". Click Find more" .. (ib.searched and (" (last: " .. ib.searched .. ")") or "") .. "."))
            .. (ib.last and ("\n|cff999999last: " .. AT.Short(ib.last.name) .. " - press Enter in the chat to send|r") or ""))
        if w > 0 then
            ib.go:SetText("Next in " .. math.ceil(w) .. " s"); ib.go:SetEnabled(false)
        else
            ib.go:SetText(L["Open whisper"]); ib.go:SetEnabled(nxt ~= nil)
        end
    end)
end

function AT.ToggleInviteBar(on)
    if not (AT.IsDev and AT.IsDev()) then return end
    if not ib then buildInviteBar() end
    if on == nil then on = not ib:IsShown() end
    AzerothTaxiDB.inviteBar = on and true or false
    ib:SetShown(on)
end
