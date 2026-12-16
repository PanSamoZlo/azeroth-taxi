-- Azeroth Taxi - the main window: Where to? (map or list), Host a taxi, Help & earn, Ratings, Earnings & Stats, Addon

local ADDON, AT = ...
local C = AT.Config
local S = AT.Skin
local L = AT.L

local W, H = 1000, 600
local MIN_W, MIN_H, MAX_W, MAX_H = 1000, 600, 1600, 1100
local GRAY, WHITE = "|cffa9a294", "|cffffffff"
local GOLD = S.Hex(S.GOLD)
local FEL = S.Hex(S.ROLE.fel)

local win, content
local tabs, pages, current = {}, {}, nil

local HOST_LOCK = "Interface\\AddOns\\AzerothTaxi\\Media\\host_warlock"
local HOST_MAGE = "Interface\\AddOns\\AzerothTaxi\\Media\\host_mage"

local function shown(key) return win and win:IsShown() and current == key end

-- ===========================================================================
-- frame, header, tabs

local function buildFrame()
    win = S.Panel(UIParent, S.BG, S.BORDER, "AzerothTaxiFrame")
    win:SetSize(W, H)
    -- the game's classic dialog frame around everything (the stone-and-gold edge of its windows)
    local okD, deco = pcall(CreateFrame, "Frame", nil, win, BackdropTemplateMixin and "BackdropTemplate" or nil)
    if okD and deco and deco.SetBackdrop then
        deco:SetPoint("TOPLEFT", -6, 6)
        deco:SetPoint("BOTTOMRIGHT", 6, -6)
        deco:SetFrameLevel(win:GetFrameLevel() + 30)
        deco:EnableMouse(false)
        deco:SetBackdrop({ edgeFile = "Interface\\DialogFrame\\UI-DialogBox-Border", edgeSize = 32,
            insets = { left = 11, right = 12, top = 12, bottom = 11 } })
        win.deco = deco
        if win.edge then win.edge:Hide() end
    end
    -- stone under everything (if the game has no such texture, the plain dark colour stays)
    win.rock = win:CreateTexture(nil, "BACKGROUND", nil, 1)
    win.rock:SetPoint("TOPLEFT", 1, -1); win.rock:SetPoint("BOTTOMRIGHT", -1, 1)
    win.rock:SetTexture(S.ROCK, "REPEAT", "REPEAT")
    if win.rock.SetHorizTile then win.rock:SetHorizTile(true); win.rock:SetVertTile(true) end
    win.rock:SetVertexColor(0.45, 0.42, 0.40)
    win.rock:SetAlpha(0.55)
    win:SetPoint("CENTER", 0, 30)
    win:SetFrameStrata("HIGH")
    win:SetToplevel(true)
    win:SetMovable(true)
    win:EnableMouse(true)
    win:RegisterForDrag("LeftButton")
    win:SetClampedToScreen(true)
    win:SetScript("OnDragStart", win.StartMoving)
    win:SetScript("OnDragStop", win.StopMovingOrSizing)
    win:Hide()
    tinsert(UISpecialFrames, "AzerothTaxiFrame")

    -- drag the bottom-right corner to resize
    local db = AzerothTaxiDB
    win:SetResizable(true)
    if win.SetResizeBounds then win:SetResizeBounds(MIN_W, MIN_H, MAX_W, MAX_H)
    elseif win.SetMinResize then win:SetMinResize(MIN_W, MIN_H); win:SetMaxResize(MAX_W, MAX_H) end
    if db.winW and db.winH then
        win:SetSize(math.max(MIN_W, math.min(MAX_W, db.winW)), math.max(MIN_H, math.min(MAX_H, db.winH)))
    end
    local grip = CreateFrame("Button", nil, win)
    grip:SetSize(16, 16)
    grip:SetPoint("BOTTOMRIGHT", -9, 9)
    grip:SetFrameLevel(win:GetFrameLevel() + 40)
    grip:SetNormalTexture("Interface\\ChatFrame\\UI-ChatIM-SizeGrabber-Up")
    grip:SetHighlightTexture("Interface\\ChatFrame\\UI-ChatIM-SizeGrabber-Highlight")
    grip:SetPushedTexture("Interface\\ChatFrame\\UI-ChatIM-SizeGrabber-Down")
    grip:SetScript("OnMouseDown", function() win:StartSizing("BOTTOMRIGHT") end)
    grip:SetScript("OnMouseUp", function()
        win:StopMovingOrSizing()
        AzerothTaxiDB.winW, AzerothTaxiDB.winH = math.floor(win:GetWidth()), math.floor(win:GetHeight())
        AT.Refresh()
    end)

    -- the window fades while you move or fight, and at once when you click outside it (into the world);
    -- the mouse on it brings it back
    local function mouseOnUs()
        if win:IsMouseOver() then return true end
        for _, t in pairs(tabs) do if t:IsShown() and t:IsMouseOver() then return true end end
        return false
    end
    local tick = 0
    win:SetScript("OnUpdate", function(self, el)
        tick = tick + el
        if tick < 0.05 then return end
        tick = 0
        local over = mouseOnUs()
        if over then self.outside = false end
        local busy = AzerothTaxiDB.fade ~= false and (self.outside or (IsPlayerMoving and IsPlayerMoving()) or UnitAffectingCombat("player"))
        local target = (busy and not over) and 0.35 or 1
        local a = self:GetAlpha()
        if math.abs(a - target) > 0.01 then self:SetAlpha(a + (target - a) * 0.45) else self:SetAlpha(target) end
    end)
    pcall(win.RegisterEvent, win, "GLOBAL_MOUSE_DOWN")
    win:SetScript("OnEvent", function(self, ev)
        if ev == "GLOBAL_MOUSE_DOWN" and self:IsShown() and not mouseOnUs() then self.outside = true end
    end)
    win:SetScript("OnHide", function(self) self:SetAlpha(1); self.outside = false end)

    -- header band: dusk over the mountains, warm light behind the logo
    local head = CreateFrame("Frame", nil, win)
    head:SetPoint("TOPLEFT", 1, -1)
    head:SetPoint("TOPRIGHT", -1, -1)
    head:SetHeight(78)
    local art = head:CreateTexture(nil, "BACKGROUND")
    art:SetAllPoints()
    art:SetTexture("Interface\\AddOns\\AzerothTaxi\\Media\\header")
    art:SetTexCoord(0, 1, 0, 1)
    art:SetAlpha(1)
    local shade = head:CreateTexture(nil, "BORDER")
    shade:SetAllPoints()
    shade:SetColorTexture(0.05, 0.035, 0.02, 0.12)
    local line = head:CreateTexture(nil, "ARTWORK")
    line:SetPoint("BOTTOMLEFT"); line:SetPoint("BOTTOMRIGHT")
    line:SetHeight(1)
    line:SetColorTexture(S.BORDER[1], S.BORDER[2], S.BORDER[3], 1)

    local logo = S.Round(head, 62, "Interface\\AddOns\\AzerothTaxi\\Media\\logo", { 0, 1, 0, 1 })
    logo:SetPoint("LEFT", 14, 0)
    local title = S.Text(head, "GameFontNormalHuge", L["Azeroth Taxi"], S.GOLD)
    title:SetPoint("TOPLEFT", logo, "TOPRIGHT", 12, -8)
    local sub = S.Text(head, "GameFontHighlightSmall", L["SUMMONS AND PORTALS BETWEEN PLAYERS"], S.HEAD)
    sub:SetPoint("TOPLEFT", title, "BOTTOMLEFT", 1, -4)
    win.version = S.Text(head, "GameFontDisableSmall", "v" .. tostring(AT.VERSION))
    win.version:SetPoint("LEFT", sub, "RIGHT", 10, 0)

    -- header buttons: just the close button; the rest lives in the left column
    local close = CreateFrame("Button", nil, head, "UIPanelCloseButton")
    close:SetPoint("TOPRIGHT", -8, -8)
    close:SetFrameLevel(win:GetFrameLevel() + 40)
    close:SetScript("OnClick", function() win:Hide() end)
    -- one Refresh for the whole window: asks the taxis how they stand and redraws what is open
    local hrefresh = S.Button(head, L["Refresh"], 96, 22)
    hrefresh:SetPoint("RIGHT", close, "LEFT", -6, 0)
    hrefresh:SetFrameLevel(win:GetFrameLevel() + 40)
    hrefresh:Tip(L["Refresh"], L["Asks the taxis, helpers and warlocks you know how they stand (they pass on the ones they know) and updates what you look at."])
    hrefresh:SetScript("OnClick", function()
        AT.AskStatus()
        AT.askedAt = GetTime()
        AT.Refresh()
    end)
    win.hrefresh = hrefresh
    local score = CreateFrame("Button", nil, head)
    score:SetSize(380, 34)
    score:SetPoint("BOTTOMRIGHT", -14, 3)
    win.score = score
    win.scoreD = S.Text(score, "GameFontHighlight", "", S.TEXT)
    win.scoreD:SetPoint("TOPRIGHT", 0, 0)
    win.scoreP = S.Text(score, "GameFontHighlightSmall", "", S.TEXT)
    win.scoreP:SetPoint("TOPRIGHT", win.scoreD, "BOTTOMRIGHT", 0, -3)
    score:SetScript("OnClick", function() AT.ShowTab("ratings") end)
    score:SetScript("OnEnter", function(self)
        -- under the text, on the right, where the mouse is
        S.TipOwner(self, "ANCHOR_NONE")
        GameTooltip:ClearAllPoints()
        GameTooltip:SetPoint("TOPRIGHT", self, "BOTTOMRIGHT", 0, -4)
        local avg, n = AT.MyPaxRating()
        local davg, dn0 = AT.MyRating()
        local dr, dn, dnext = AT.DriverRank()
        local pr, pn, pnext = AT.PaxRank()
        local hr, hn, hnext = AT.HelperRank()
        local function prog(n, at) return at and (n .. " / " .. at) or (n .. "  " .. L["top"]) end
        S.TipTitle(L["Your rating"])
        S.TipText(L["Stars come from the players you rode with, after each ride."], S.GRAY)
        S.TipHead(L["Stars"])
        if dn > 0 or (dn0 or 0) > 0 then S.TipRow(L["As a driver"], (davg and string.format("%.1f", davg) or "-") .. "  " .. AT.LF("(%s ratings)", dn0 or 0), S.TEXT, S.ROLE.warlock) end
        S.TipRow(L["As a passenger"], (avg and string.format("%.1f", avg) or "-") .. "  " .. AT.LF("(%s ratings)", n or 0), S.TEXT, S.ROLE.passenger)
        S.TipHead(L["Ranks - they grow with every ride"])
        if AT.IsWarlock() or AT.IsMage() or dn > 0 then S.TipRow(AT.LF("Driver: %s", dr), prog(dn, dnext), S.TEXT, S.ROLE.warlock) end
        S.TipRow(AT.LF("Passenger: %s", pr), prog(pn, pnext), S.TEXT, S.ROLE.passenger)
        S.TipRow(AT.LF("Helper: %s", hr), prog(hn, hnext), S.TEXT, S.ROLE.helper)
        GameTooltip:AddLine(" ")
        S.TipHint(L["Click: all ratings and ranks"])
        GameTooltip:Show()
    end)
    score:SetScript("OnLeave", function() GameTooltip:Hide() end)

    -- the sections: square icons on the right edge, outside the frame (like the Legacy window)
    local defs = {
        { key = "map", text = L["Where to?"], tip = L["Find a summon or a portal: the map and the list of stops."], icon = "Interface\\Icons\\INV_Misc_Map02" },
        { key = "taxi", text = L["Host a taxi"], tip = L["Warlocks and mages: your checklist, price and queue."], icon = "Interface\\AddOns\\AzerothTaxi\\Media\\host_warlock" },
        { key = "help", text = L["Help & earn"], tip = L["Click warlocks' portals and earn a share. Any class."], icon = "Interface\\AddOns\\AzerothTaxi\\Media\\tab_help", own = true },
        { key = "ratings", text = L["Ratings"], tip = L["Your stars and ranks, as a driver and as a passenger."], icon = "Interface\\AddOns\\AzerothTaxi\\Media\\tab_ratings", own = true },
        { key = "earnings", text = L["Earnings & Stats"], tip = L["What you earned and paid, and every ride."], icon = "Interface\\AddOns\\AzerothTaxi\\Media\\tab_stats", own = true },
        { key = "addon", text = L["Addon"], tip = "Development statistics.", icon = "Interface\\Icons\\INV_Misc_Gear_01" },
    }
    for _, d in ipairs(defs) do
        local t = CreateFrame("Button", nil, win)
        t:SetSize(46, 46)
        t.bg = t:CreateTexture(nil, "BACKGROUND")
        t.bg:SetAllPoints()
        t.bg:SetColorTexture(0, 0, 0, 0.9)
        t.icon = t:CreateTexture(nil, "ARTWORK")
        t.icon:SetPoint("TOPLEFT", 2, -2); t.icon:SetPoint("BOTTOMRIGHT", -2, 2)
        S.IconFrame(t, 46)
        t.icon:SetTexture(d.icon)
        if d.own then
            t.icon:SetTexCoord(0.03, 0.97, 0.03, 0.97)
        elseif d.full then
            -- a star, not an icon: smaller on a dark ground
            t.icon:SetTexCoord(0, 1, 0, 1)
            t.icon:ClearAllPoints()
            t.icon:SetPoint("TOPLEFT", 8, -8); t.icon:SetPoint("BOTTOMRIGHT", -8, 8)
        else
            t.icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
        end
        t:SetHighlightTexture("Interface\\Buttons\\ButtonHilight-Square", "ADD")
        t:SetPushedTexture("Interface\\Buttons\\UI-Quickslot-Depress")
        t.glow = t:CreateTexture(nil, "OVERLAY")
        t.glow:SetPoint("TOPLEFT", -3, 3); t.glow:SetPoint("BOTTOMRIGHT", 3, -3)
        t.glow:SetTexture("Interface\\Buttons\\CheckButtonHilight")
        t.glow:SetBlendMode("ADD")
        t:SetScript("OnClick", function() AT.ShowTab(d.key) end)
        t:SetScript("OnEnter", function(self)
            S.TipOwner(self, "ANCHOR_RIGHT")
            S.TipTitle(d.text)
            GameTooltip:AddLine(d.tip, 1, 1, 1, true)
            GameTooltip:Show()
        end)
        t:SetScript("OnLeave", function() GameTooltip:Hide() end)
        tabs[d.key] = t
    end
    win.tabDefs = defs

    -- the left column: round icons for what the open section does
    local side = S.Panel(win, { 0.03, 0.028, 0.025, 0.9 })
    side:SetPoint("TOPLEFT", 8, -86)
    side:SetPoint("BOTTOMLEFT", 8, 8)
    side:SetWidth(70)
    win.side = side
    win.sideBtns = {}
    local MEDIA = "Interface\\AddOns\\AzerothTaxi\\Media\\"
    for i = 1, 8 do
        -- like the Legacy window: a dark slot, a round picture in a gold frame; the open one glows and points right
        local b = CreateFrame("Button", nil, side)
        b:SetSize(58, 58)
        b.slot = b:CreateTexture(nil, "BACKGROUND")
        b.slot:SetPoint("TOPLEFT", -2, 2); b.slot:SetPoint("BOTTOMRIGHT", 2, -2)
        b.slot:SetColorTexture(0.07, 0.06, 0.05, 0.9)
        b.glow = b:CreateTexture(nil, "BACKGROUND", nil, 2)
        b.glow:SetPoint("TOPLEFT", -9, 9); b.glow:SetPoint("BOTTOMRIGHT", 9, -9)
        b.glow:SetTexture(MEDIA .. "round_glow")
        b.glow:SetBlendMode("ADD")
        b.glowAnim = S.Pulse(b.glow, 0.55, 1.2)
        b.round = S.Round(b, 54, nil)
        b.round:SetPoint("CENTER")
        b.pointer = b:CreateTexture(nil, "OVERLAY")
        b.pointer:SetSize(14, 14)
        b.pointer:SetPoint("LEFT", b, "RIGHT", 1, 0)
        b.pointer:SetTexture(MEDIA .. "pointer")
        b.ring = b.glow   -- kept for the "open" state below
        local hl = b:CreateTexture(nil, "HIGHLIGHT")
        hl:SetPoint("TOPLEFT", b.round, "TOPLEFT", 5, -5); hl:SetPoint("BOTTOMRIGHT", b.round, "BOTTOMRIGHT", -5, 5)
        hl:SetTexture(S.DOT)
        hl:SetVertexColor(1, 0.9, 0.5, 0.18)
        hl:SetBlendMode("ADD")
        b:SetScript("OnEnter", function(self)
            if not self.item then return end
            S.TipOwner(self, "ANCHOR_RIGHT")
            S.TipTitle(self.item.text)
            if self.item.tip then GameTooltip:AddLine(self.item.tip, 1, 1, 1, true) end
            GameTooltip:Show()
        end)
        b:SetScript("OnLeave", function() GameTooltip:Hide() end)
        b:SetScript("OnClick", function(self) if self.item then AT.Safe("side", self.item.fn) end end)
        win.sideBtns[i] = b
    end

    content = CreateFrame("Frame", nil, win)
    content:SetPoint("TOPLEFT", 90, -86)
    content:SetPoint("BOTTOMRIGHT", -10, 10)
end

local ICON = "Interface\\Icons\\"
-- What each section offers in the left column. "on" tells which one is open now.
local function sideItems(key)
    local db = AzerothTaxiDB
    local list = {}
    local function add(text, icon, tip, fn, on) list[#list + 1] = { text = text, icon = icon, tip = tip, fn = fn, on = on } end
    if key == "map" or key == "travel" then
        add(L["Map"], ICON .. "INV_Misc_Map02", L["Every stop on the world map. Wheel to zoom."], function() db.travelView = "map"; AT.ShowTab("map") end, key == "map")
        add(L["List"], ICON .. "INV_Misc_Book_09", L["Every stop in a table: levels, zone, taxi, price."], function() db.travelView = "list"; AT.ShowTab("map") end, key == "travel")
    elseif key == "taxi" then
        local mage = AT.HostKind() == "mage"
        add(mage and L["Host portals"] or L["Host a summon"], mage and HOST_MAGE or HOST_LOCK,
            L["Your checklist, price and queue."], function() AT.ShowTab("taxi") end, true)
        add(L["Light above drivers"], ICON .. "Spell_Holy_HolyBolt", L["How travellers see you: the light above your head."], function() AT.OpenOptions("light") end)
    elseif key == "help" then
        add(L["Help & earn"], "Interface\\AddOns\\AzerothTaxi\\Media\\tab_help", L["Warlocks who need you, and your Helper switch."], function() AT.ShowTab("help") end, true)
    elseif key == "ratings" then
        add(L["Ratings"], "Interface\\AddOns\\AzerothTaxi\\Media\\tab_ratings", L["Stars you got and gave."], function() AT.ShowTab("ratings") end, true)
    elseif key == "earnings" then
        add(L["Overview"], "Interface\\AddOns\\AzerothTaxi\\Media\\tab_stats", L["Totals and charts."], function() AT.ShowTab("earnings"); if AT.EarnView then AT.EarnView(false) end end, not AT.EarnHistory)
        add(L["Ride history"], ICON .. "INV_Misc_Book_11", L["Every ride: who, where, when, how much."], function() AT.ShowTab("earnings"); if AT.EarnView then AT.EarnView(true) end end, AT.EarnHistory)
    elseif key == "addon" then
        add(L["Addon"], ICON .. "INV_Misc_Gear_01", nil, function() AT.ShowTab("addon") end, true)
    end
    -- the same everywhere, at the bottom: how it works (for this section), roles, options
    local track = (key == "taxi" and (AT.HostKind() == "mage" and "mage" or "host")) or (key == "help" and "helper") or "passenger"
    list.bottom = {
        { text = L["How it works"], icon = ICON .. "INV_Misc_QuestionMark", tip = L["Step by step, with pictures."], fn = function() AT.ShowTutorial(track) end, bottom = 1 },
        { text = L["Roles"], icon = ICON .. "INV_Misc_Head_Human_01", tip = L["Who you are today: traveller, warlock, mage or helper."], fn = function() AT.ShowWelcome() end, bottom = 2 },
        { text = L["Options"], icon = ICON .. "INV_Misc_Gear_02", tip = L["Sounds, the bar, the light above drivers."], fn = function() AT.OpenOptions() end, bottom = 3 },
    }
    return list
end

local function paintSide(key)
    local items = sideItems(key)
    local n = #items
    for i, b in ipairs(win.sideBtns) do
        local it
        b:ClearAllPoints()
        if i <= n then
            it = items[i]
            b:SetPoint("TOP", win.side, "TOP", 0, -10 - (i - 1) * 66)
        elseif i - n <= #items.bottom then
            local nb = #items.bottom
            it = items.bottom[i - n]
            b:SetPoint("BOTTOM", win.side, "BOTTOM", 0, 10 + (nb - (i - n)) * 66)
        end
        b.item = it
        b:SetShown(it ~= nil)
        if it then
            b.round.pic:SetTexture(it.icon)
            b.round.pic:SetTexCoord(0.08, 0.92, 0.08, 0.92)
            local on = it.on and true or false
            b.glow:SetShown(on)
            b.pointer:SetShown(on)
            if on then b.glowAnim:Play() else b.glowAnim:Stop() end
            b.round.pic:SetDesaturated(false)
            b.round.pic:SetVertexColor(on and 1 or 0.82, on and 1 or 0.82, on and 1 or 0.82)
        end
    end
end

-- "Driver  4.8 (12)  Rookie" - or just the rank while there are no stars yet
local function scoreLine(label, avg, n, rank)
    if n and n > 0 then return label .. " " .. AT.RatingText(avg, n) .. "  " .. GOLD .. rank .. "|r" end
    return label .. " " .. GOLD .. rank .. "|r"
end

local function paintTabs()
    local db = AzerothTaxiDB
    local tabKey = current == "travel" and "map" or current
    -- Host a taxi only for warlocks and mages (or in test mode); the rest help
    -- Host a taxi: everyone sees it; for classes that cannot host it stays grey (see the page's lock)
    tabs.taxi:Show()
    tabs.addon:SetShown(db.devTab)
    local y = -90
    for _, d in ipairs(win.tabDefs) do
        local t = tabs[d.key]
        if t:IsShown() then
            t:ClearAllPoints(); t:SetPoint("TOPLEFT", win, "TOPRIGHT", 7, y); y = y - 52
        end
        -- like the game's own side tabs: grey frames, icons in colour, the open one framed in gold and lit
        local on = d.key == tabKey
        local locked = d.key == "taxi" and not AT.HostKind()
        t.glow:SetShown(on)
        t.icon:SetDesaturated(locked)
        t.icon:SetVertexColor(locked and 0.6 or 1, locked and 0.6 or 1, locked and 0.6 or 1)
        if d.key == "taxi" then
            t.icon:SetTexture(AT.HostKind() == "mage" and HOST_MAGE or HOST_LOCK)
            t.icon:SetTexCoord(0, 1, 0, 1)
        end
    end
    paintSide(current)
    -- invented players on screen (demo or simulation): say so in the header, so nobody tries to ride with them
    local fake = (AT.demo and "DEMO DATA - invented players") or (AT.sim and "SIMULATION") or nil
    -- a newer version seen on other players: one quiet line next to ours
    local newer = AT.newVersion and ("   |cffffd100" .. AT.LF("v%s available on CurseForge", AT.newVersion) .. "|r") or ""
    win.version:SetText("v" .. tostring(AT.VERSION) .. newer .. (fake and ("   |cffff5050" .. fake .. " - /taxi dev to end|r") or ""))
    -- the score, on every tab
    local avg, n = AT.MyRating()
    local pavg, pn = AT.MyPaxRating()
    local drank, rides = AT.DriverRank()
    local pline = scoreLine(L["Passenger"], pavg, pn, (AT.PaxRank()))
    -- two lines, picked by who looks: a driver sees his driver line first; everyone sees the passenger
    -- line; a helper (or anyone who cannot host) sees his helper rank under it
    local hr, hn = AT.HelperRank()
    local hline = S.Hex(S.ROLE.helper) .. L["Helper"] .. "|r " .. GOLD .. hr .. "|r" .. GRAY .. " " .. AT.LF("(%s helped)", hn) .. "|r"
    if rides > 0 or (n or 0) > 0 then
        win.scoreD:SetText(scoreLine(L["Driver"], avg, n, drank))
        win.scoreP:SetText(pline)
    elseif AT.IsWarlock() or AT.IsMage() then
        win.scoreD:SetText(pline)
        win.scoreP:SetText(GRAY .. L["Driver: host your first taxi to get a rank"] .. "|r")
    else
        win.scoreD:SetText(pline)
        win.scoreP:SetText(hline)
    end
    if win.score then
        local w = math.max(tonumber(win.scoreD:GetStringWidth()) or 0, tonumber(win.scoreP:GetStringWidth()) or 0)
        win.score:SetWidth(math.max(60, w + 4))
    end
end

function AT.ShowTab(key)
    if not win then return end
    local db = AzerothTaxiDB
    if key == "addon" and not db.devTab then key = "map" end
    if key == "travel" then db.travelView = "list"; key = "map" end
    if key == "map" and db.travelView == "list" then key = "travel" end
    current = key
    for k, p in pairs(pages) do p:SetShown(k == key) end
    paintTabs()
    win:Show()
    if pages[key] and pages[key].OnOpen then AT.Safe("open " .. key, pages[key].OnOpen) end
    AT.Refresh()
    -- the first time: the quick tour
    if not db.tourDone and not AT.tourSeen then
        AT.tourSeen = true
        C_Timer.After(0.4, function() AT.Safe("tour", AT.ShowTour) end)
    end
end

function AT.ToggleWindow()
    if not win then return end
    if win:IsShown() then win:Hide() else AT.ShowTab(current or "map") end
end

local function newPage(key)
    local p = CreateFrame("Frame", nil, content)
    p:SetAllPoints()
    p:Hide()
    pages[key] = p
    return p
end

local function card(parent, title, x, y, w, h, color)
    local f = S.Panel(parent, S.BG2, color and { color[1] * 0.55, color[2] * 0.55, color[3] * 0.55 } or nil)
    f:SetPoint("TOPLEFT", x, y)
    f:SetSize(w, h)
    if title then
        f.title = S.Text(f, "GameFontNormal", title, color or S.GOLD)
        f.title:SetPoint("TOPLEFT", 10, -8)
    end
    return f
end

-- ===========================================================================
-- Travel: every stop in a table

local ROW_H, ROWS = 38, 10
local X_NAME = 84   -- where the name column starts in a row
local travel = {}

local BANDS = {
    { key = "b1", text = L["Levels 10 - 19"], lo = 10, hi = 19 },
    { key = "b2", text = L["Levels 20 - 29"], lo = 20, hi = 29 },
    { key = "b3", text = L["Levels 30 - 39"], lo = 30, hi = 39 },
    { key = "b4", text = L["Levels 40 - 49"], lo = 40, hi = 49 },
    { key = "b5", text = L["Levels 50 - 60"], lo = 50, hi = 60 },
}

local function bandOf(stop)
    for _, b in ipairs(BANDS) do if (stop.min or 0) <= b.hi then return b end end
    return BANDS[#BANDS]
end

-- "Desolace 30.2, 55.1": where a custom stop is
local function coordText(s)
    if not (s.x and s.y) then return s.zone or "" end
    return (s.zone or "?") .. string.format(" %.1f, %.1f", s.x * 100, s.y * 100)
end

-- a pin on the game's own world map (user waypoint), or the coordinates in chat if the game has none
function AT.PinStop(s)
    if not (s and s.map and s.x) then return end
    local ok = false
    if C_Map and C_Map.SetUserWaypoint and UiMapPoint and UiMapPoint.CreateFromCoordinates then
        ok = pcall(function()
            C_Map.SetUserWaypoint(UiMapPoint.CreateFromCoordinates(s.map, s.x, s.y))
            if C_SuperTrack and C_SuperTrack.SetSuperTrackedUserWaypoint then C_SuperTrack.SetSuperTrackedUserWaypoint(true) end
        end)
    end
    AT.Say(s.name .. (s.host and (" (" .. AT.Short(s.host) .. ")") or "") .. ": " .. coordText(s)
        .. (ok and (" - " .. L["pin set on your world map (M)."]) or "."))
end

-- who to whisper about a stop: the cheapest warlock, else the cheapest mage, else anyone hosting there
local function whisperTarget(st)
    local me = AT.FullName and AT.FullName("player")
    local pickH = st.best or st.bestPortal
    if not pickH then
        for _, h in ipairs(st.hosts or {}) do if h.role ~= "H" then pickH = h; break end end
    end
    if not pickH then pickH = (st.hosts or {})[1] end
    if pickH and pickH.name and pickH.name ~= me then return pickH.name end
end
local function whisperTo(name)
    if name and ChatFrame_SendTell then ChatFrame_SendTell(name) end
end

local function statusText(st)
    if st.ready > 0 then return S.Hex(S.ROLE.warlock) .. AT.LF("%s ready", st.ready) .. "|r", "ready" end
    if st.partial > 0 then return S.Hex(S.ROLE.warlock) .. AT.LF("%s need helpers", st.partial) .. "|r", "partial" end
    if st.mages > 0 then return S.Hex(S.ROLE.mage) .. AT.LF(st.mages > 1 and "%s mages - portals to capitals" or "%s mage - portals to capitals", st.mages) .. "|r", "mage" end
    if (st.onCall or 0) > 0 then return S.Hex(S.ROLE.warlock) .. AT.LF("%s on call", st.onCall) .. "|r", "oncall" end
    if st.helpers > 0 then return GRAY .. L["no taxi"] .. "|r - " .. S.Hex(S.ROLE.helper) .. AT.LF(st.helpers > 1 and "%s helpers here" or "%s helper here", st.helpers) .. "|r", "none" end
    return GRAY .. "-|r", "none"
end

-- The Cozy Sleeping Bag quest stops (kind "quest"): "Step 2 of 5 - Westfall", in the order of the player's faction
local function bagTitle(s)
    return AT.LF("Step %s of %s - %s", AT.BagStep(s) or "?", AT.BAG_STEPS or 5, AT.ZoneName(s) or s.zone or "?")
end
-- "Cozy Sleeping Bag - step 5 of 5" (gold) and "Hillsbrad Foothills - level 14+" (grey)
local function bagStepText(s)
    return AT.LF("Cozy Sleeping Bag - step %s of %s", AT.BagStep(s) or "?", AT.BAG_STEPS or 5)
end
local function bagWhereText(s)
    return AT.LF("%s - level %s+", AT.ZoneName(s) or s.zone or "?", s.min or 14)
end
-- the whole tooltip of a quest stop: place, step, zone and level, what to do, the taxi there (only when
-- someone is), one line for the reader's role, and what a click does
local function bagTip(s, hint)
    S.TipTitle(L[s.name])
    S.TipText(bagStepText(s), S.GOLD)
    S.TipText(bagWhereText(s), S.GRAY)
    if s.note then S.TipText(L[s.note], { 1, 1, 1 }) end
    local st = AT.StopStatus(s.id)
    local text, key = statusText(st)
    if key ~= "none" or st.demand > 0 or st.helpers > 0 then
        GameTooltip:AddLine(" ")
        if key ~= "none" then S.TipRow(L["Taxi"], text, S.TEXT, key == "ready" and { 0.35, 0.9, 0.3 } or key == "partial" and S.GOLD or S.GRAY) end
        if st.helpers > 0 and key ~= "none" then S.TipRow(L["Helpers here"], tostring(st.helpers), S.ROLE.helper) end
        if st.demand > 0 then S.TipRow(L["Passengers waiting"], tostring(st.demand), { 1, 0.55, 0.15 }) end
    end
    GameTooltip:AddLine(" ")
    if AT.IsWarlock and AT.IsWarlock() then
        S.TipText(L["Popular stop: players run this quest across both continents. Host here to get passengers."], S.ROLE.warlock)
    else
        S.TipText(L["Skip the long run: click Summon me."], S.ROLE.passenger)
    end
    S.TipText(L[hint or "Click: details"], S.GRAY)
end

-- A custom stop's region: its continent and its zone
local CONT_NAME = { [1414] = "Kalimdor", [1415] = "Eastern Kingdoms" }
function travel.regionOf(stop)
    local map, cont = stop.map, nil
    for _ = 1, 6 do
        if not map or CONT_NAME[map] then cont = map; break end
        local ok, info = pcall(C_Map.GetMapInfo, map)
        map = ok and type(info) == "table" and info.parentMapID or nil
    end
    return cont and CONT_NAME[cont] or "Other", stop.zone or "?"
end

local function buildTravelList()
    local list = {}
    local filter, search = travel.filter or "all", travel.search
    local myLevel = UnitLevel("player") or 1
    local collapsed = AzerothTaxiDB.collapsed or {}
    AzerothTaxiDB.collapsed = collapsed
    local function match(s)
        if search and search ~= "" then
            local hay = string.lower(s.name .. " " .. (s.zone or "") .. " " .. (s.note or ""))
            if s.kind == "quest" then hay = hay .. " " .. string.lower(L[s.name] .. " " .. L[s.note or ""] .. " " .. L["Sleeping Bag quest"] .. " sleeping bag") end
            if not string.find(hay, search, 1, true) then return false end
        end
        if filter == "all" then return true end
        if filter == "custom" or string.find(filter, "^c[cz]:") then return false end   -- custom stops only: no fixed stops
        if filter == "city" then return s.kind == "city" end
        if filter == "bg" then return false end
        if filter == "quest" then return s.kind == "quest" end
        if filter == "raid" then return s.kind == "raid" end
        if filter == "dungeon" then return s.kind == "dungeon" end
        if filter == "mine" then return s.kind == "city" or (s.min and myLevel >= s.min - 3 and myLevel <= (s.max or 60) + 2) end
        for _, b in ipairs(BANDS) do if filter == b.key then return s.kind == "dungeon" and bandOf(s) == b end end
        return true
    end
    local groups = { { key = "city", text = L["Capitals"], items = {} }, { key = "bg", text = L["Battlegrounds"], items = {} },
                     { key = "quest", text = L["Sleeping Bag quest"], items = {} } }
    for _, b in ipairs(BANDS) do groups[#groups + 1] = { key = b.key, text = b.text, items = {} } end
    groups[#groups + 1] = { key = "raid", text = L["Raids"], items = {} }
    groups[#groups + 1] = { key = "custom", text = L["Custom stops"], items = {} }
    local byKey = {}
    for _, g in ipairs(groups) do byKey[g.key] = g end
    for _, s in ipairs(AT.MyStops()) do
        if match(s) then
            local g = s.kind == "city" and byKey.city or (s.kind == "raid" and byKey.raid) or (s.kind == "quest" and byKey.quest)
                or byKey[bandOf(s).key]
            g.items[#g.items + 1] = s
        end
    end
    -- battlegrounds the player's level lets in: a player at a battlemaster queues him (no map pins)
    if filter == "all" or filter == "bg" or filter == "mine" then
        for _, b in ipairs(AT.Battlegrounds or {}) do
            if myLevel >= b.min and (not search or search == "" or string.find(string.lower(b.name), search, 1, true)) then
                byKey.bg.items[#byKey.bg.items + 1] = b
            end
        end
    end
    for _, cs in pairs(AT.CustomStops) do
        local cont, zone = travel.regionOf(cs)
        if filter == "all" or filter == "custom" or filter == "cc:" .. cont or filter == "cz:" .. zone then
            if not search or search == "" or string.find(string.lower(cs.name .. " " .. (cs.zone or "")), search, 1, true) then
                byKey.custom.items[#byKey.custom.items + 1] = cs
            end
        end
    end
    if filter == "all" or filter == "raid" then
        for _, r in ipairs(AT.SoonRaids) do
            if not search or search == "" or string.find(string.lower(r.name), search, 1, true) then
                byKey.raid.items[#byKey.raid.items + 1] = { soon = true, name = r.name, note = r.note, min = r.min }
            end
        end
    end
    for _, g in ipairs(groups) do
        if #g.items > 0 then
            list[#list + 1] = { header = true, key = g.key, text = g.text, count = #g.items }
            if not collapsed[g.key] then
                table.sort(g.items, function(a, b)
                    if g.key == "custom" then return (a.zone or "") .. a.name < (b.zone or "") .. b.name end
                    if g.key == "quest" then return (AT.BagStep(a) or 0) < (AT.BagStep(b) or 0) end   -- Horde: the Barrens first
                    return (a.min or 0) < (b.min or 0)
                end)
                for _, s in ipairs(g.items) do list[#list + 1] = { stop = s } end
            end
        end
    end
    return list
end

local function renderTravel()
    if not travel.rows then return end
    local list = buildTravelList()
    travel.list = list
    if travel.empty then
        local f = travel.filter or "all"
        local customView = f == "custom" or string.find(f, "^c[cz]:")
        travel.empty:SetText(#list > 0 and "" or (customView
            and L["No custom stops right now.\n\nWhen a warlock hosts somewhere other than a capital, dungeon or raid, the spot shows up here."]
            or L["Nothing matches."]))
        travel.empty:SetShown(#list == 0)
    end
    local maxOffset = math.max(0, #list - ROWS)
    travel.offset = math.max(0, math.min(travel.offset or 0, maxOffset))
    travel.maxOffset = maxOffset
    local r = AT.ride
    -- mages where the player stands: portals to the other capitals
    travel.hereMages, travel.hereCity, travel.herePortal, travel.meMage = 0, nil, nil, false
    local here = AT.ZoneMap and AT.ZoneMap()
    local myRole, myStation = AT.MyStatus()
    for _, c in ipairs(AT.MyStops("city")) do
        if c.map == here then
            local hs = AT.StopStatus(c.id)
            -- I may be one of them (hosting portals here): I do not take myself anywhere
            travel.meMage = myRole == "M" and myStation and myStation.id == c.id or false
            travel.hereMages, travel.hereCity = hs.mages - (travel.meMage and 1 or 0), c.id
            travel.herePortal = hs.bestPortal and hs.bestPortal.price
        end
    end
    for i = 1, ROWS do
        local row = travel.rows[i]
        local item = list[i + travel.offset]
        row.item = item
        if not item then
            row:Hide()
        elseif item.header then
            row:Show()
            row.head:Show(); row.body:Hide()
            row.bg:SetColorTexture(0.16, 0.12, 0.06, 1)
            row.headText:SetText(item.text)
            row.headCount:SetText(AT.LF(item.key == "city" and "%s cities" or (item.key == "bg" and "%s battlegrounds") or (item.key == "quest" and "%s steps") or (item.key == "raid" and "%s raids"
                or (item.key == "custom" and "%s warlocks away from the stops" or "%s dungeons")), item.count))
            row.arrow:SetText(AzerothTaxiDB.collapsed[item.key] and "+" or "-")
        else
            row:Show()
            row.head:Hide(); row.body:Show()
            row.bg:SetColorTexture(unpack(((i + travel.offset) % 2 == 0) and S.ROW or S.ROW2))
            local s = item.stop
            -- a quest stop has two lines (the step, the place); every other row one
            row.name:ClearAllPoints()
            row.name:SetPoint("LEFT", X_NAME, s.kind == "quest" and 7 or 0)
            row.sub:SetShown(s.kind == "quest")
            if s.kind == "bg" then
                -- a battleground: a queue ride
                row.thumb:Hide(); row.art:Show()
                AT.SetStopArt(row.art, s, true)
                row.name:SetText(GOLD .. s.name .. "|r")
                local br = AT.BgBracket(s.id, UnitLevel("player") or 0)
                row.level:SetText(br or (s.min .. "+"))
                row.level:SetTextColor(S.TEXT[1], S.TEXT[2], S.TEXT[3])
                row.terr:Hide()
                row.mapBtn:Hide()
                row.zone:SetText(L["Battlemaster"])
                row.status:SetText(GRAY .. L["queue ride"] .. "|r"); row.dot:SetStatus("none")
                row.price:SetText(GRAY .. "-|r")
                row.go:Show()
                local mine = r and r.stop.id == s.id and AT.RideActive()
                row.go:SetText(mine and L["Cancel"] or L["Queue me"])
                row.go:SetStyle(mine and nil or "primary")
                row.go:SetScript("OnClick", function()
                    if mine then AT.CancelRide() else AT.StartRide(s.id) end
                end)
            elseif s.soon then
                row.thumb:Hide(); row.art:Show()
                row.art:SetTexture("Interface\\Icons\\INV_Misc_QuestionMark"); row.art:SetTexCoord(0.08, 0.92, 0.3, 0.7)
                row.name:SetText(GRAY .. s.name .. "|r")
                row.level:SetText(GRAY .. "60|r")
                row.terr:Hide()
                row.zone:SetText(GRAY .. "Mount Hyjal|r")
                row.status:SetText(GRAY .. L["opens 9 Dec"] .. "|r"); row.dot:SetStatus("none")
                row.price:SetText("")
                row.go:Hide()
                row.mapBtn:Hide()
            else
                local drawn = s.kind == "city" and row.thumb:SetMap(s.map, 2.2)
                row.thumb:SetShown(drawn and true or false)
                row.art:SetShown(not drawn)
                if not drawn then AT.SetStopArt(row.art, s, true) end
                row.name:SetText(GOLD .. s.name .. "|r" .. (s.new and (" |cff40ff40" .. L["NEW"] .. "|r") or "")
                    .. (s.kind == "custom" and (" " .. S.Hex(s.role == "M" and S.ROLE.mage or S.ROLE.warlock) .. AT.LF("by %s", AT.Short(s.host)) .. "|r") or ""))
                local lc = s.min and S.LevelColor(s.min) or S.TEXT
                row.level:SetText(s.kind == "custom" and "" or (s.min and (s.min .. (s.max and s.max ~= s.min and ("-" .. s.max) or (s.kind == "quest" and "+" or ""))) or "-"))
                if s.kind == "quest" then
                    row.name:SetText(S.Hex(S.QUEST) .. bagTitle(s) .. "|r")
                    row.sub:SetText(L[s.name])
                end
                row.mapBtn:SetShown(s.kind == "custom")
                row.level:SetTextColor(lc[1], lc[2], lc[3])
                row.terr:Show(); S.SetTerritory(row.terr, s.territory)
                row.zone:SetText(s.zone or "")
                local st = AT.StopStatus(s.id)
                local magesHere = st.mages
                st.mages = 0   -- in this row: mages standing at this capital do not take you there
                local text, key = statusText(st)
                local price = st.best and st.best.price
                local hereName = travel.hereCity and AT.GetStop(travel.hereCity)
                hereName = hereName and hereName.name or L["here"]
                if s.kind == "city" and travel.hereMages > 0 and travel.hereCity ~= s.id and key == "none" then
                    -- a mage where I stand can send me to this capital
                    text, key = S.Hex(S.ROLE.mage) .. AT.LF("portal from %s", hereName) .. "|r", "mage"
                    price = travel.herePortal
                elseif key == "none" and magesHere > 0 then
                    -- mages standing in this capital (or at this stop): they send players next to them
                    -- to the other capitals - shown here, even though they do not bring you to it
                    local me = travel.meMage and s.id == travel.hereCity
                    local others = magesHere - (me and 1 or 0)
                    if me then
                        text = S.Hex(S.ROLE.mage) .. L["you host portals here"] .. "|r" .. (others > 0 and (GRAY .. " +" .. others .. "|r") or "")
                    else
                        text = S.Hex(S.ROLE.mage) .. AT.LF(others == 1 and "%s mage here" or "%s mages here", others) .. "|r"
                            .. (s.id ~= travel.hereCity and (GRAY .. " - " .. AT.LF("portals from %s", s.name) .. "|r") or "")
                    end
                    key = "mage"
                end
                if st.demand > 0 then text = text .. " |cffff8020" .. AT.LF("%s waiting", st.demand) .. "|r" end
                row.status:SetText(text)
                row.dot:SetStatus(st.demand > 0 and key == "none" and "demand" or key)
                row.price:SetText(price and AT.Money(price) or GRAY .. "-|r")
                row.go:Show()
                local mine = r and r.stop.id == s.id and AT.RideActive()
                row.go:SetText(mine and L["Cancel"] or (s.kind == "city" and L["Take me"] or L["Summon me"]))
                row.go:SetStyle(mine and nil or "primary")
                row.go:SetScript("OnClick", function()
                    if mine then AT.CancelRide() else AT.StartRide(s.id) end
                end)
            end
        end
    end
    -- scroll position
    if maxOffset > 0 then
        travel.thumb:Show()
        local trackH = travel.track:GetHeight()
        local thumbH = math.max(24, trackH * ROWS / #list)
        travel.thumb:SetHeight(thumbH)
        travel.thumb:SetPoint("TOP", travel.track, "TOP", 0, -(trackH - thumbH) * travel.offset / maxOffset)
    else
        travel.thumb:Hide()
    end
    travel.paintSide()
end

-- The sidebar tree: groups with more than one entry fold open and shut with + and -
function travel.paintSide()
    if not travel.sideBtns then return end
    local db = AzerothTaxiDB
    db.sideOpen = db.sideOpen or { dungeon = true, custom = true }
    local open = db.sideOpen
    local rows = {}
    local function add(key, text, indent, count, group, nkids)
        rows[#rows + 1] = { key = key, text = text, indent = indent or 0, count = count, group = (nkids or 0) > 1 and group or nil }
    end
    local stops = AT.MyStops()
    local nCity, nRaid, nDung, nQuest = 0, 0, 0, 0
    for _, st in ipairs(stops) do
        if st.kind == "city" then nCity = nCity + 1 elseif st.kind == "raid" then nRaid = nRaid + 1 elseif st.kind == "dungeon" then nDung = nDung + 1
        elseif st.kind == "quest" then nQuest = nQuest + 1 end
    end
    local nBg, lvl = 0, UnitLevel("player") or 0
    for _, b in ipairs(AT.Battlegrounds or {}) do if lvl >= b.min then nBg = nBg + 1 end end
    add("all", L["All"]); add("mine", L["For my level"]); add("city", L["Capitals"], 0, nCity)
    if nBg > 0 then add("bg", L["Battlegrounds"], 0, nBg) end
    if nQuest > 0 then add("quest", L["Sleeping Bag quest"], 0, nQuest) end
    add("dungeon", L["Dungeons"], 0, nDung, "dungeon", #BANDS)
    if open.dungeon then
        for _, b in ipairs(BANDS) do
            local n = 0
            for _, st in ipairs(stops) do if st.kind == "dungeon" and bandOf(st) == b then n = n + 1 end end
            add(b.key, b.text, 14, n)
        end
    end
    add("raid", L["Raids"], 0, nRaid + #AT.SoonRaids)
    -- custom stops by continent, then zone
    local conts, contOrder, total = {}, {}, 0
    for _, cs in pairs(AT.CustomStops) do
        local cont, zone = travel.regionOf(cs)
        if not conts[cont] then conts[cont] = { n = 0, zones = {}, order = {} }; contOrder[#contOrder + 1] = cont end
        local c = conts[cont]
        c.n = c.n + 1
        if not c.zones[zone] then c.zones[zone] = 0; c.order[#c.order + 1] = zone end
        c.zones[zone] = c.zones[zone] + 1
        total = total + 1
    end
    table.sort(contOrder)
    add("custom", L["Custom stops"], 0, total, "custom", #contOrder)
    if open.custom or #contOrder == 1 then
        for _, cont in ipairs(contOrder) do
            local c = conts[cont]
            table.sort(c.order)
            if #contOrder > 1 then add("cc:" .. cont, L[cont], 14, c.n, "cc:" .. cont, #c.order) end
            if #contOrder == 1 or open["cc:" .. cont] then
                for _, z in ipairs(c.order) do add("cz:" .. z, z, #contOrder > 1 and 28 or 14, c.zones[z]) end
            end
        end
    end
    local y = -56
    for i, b in ipairs(travel.sideBtns) do
        local row = rows[i]
        b:SetShown(row ~= nil)
        if row then
            b.key = row.key
            b:ClearAllPoints()
            b:SetPoint("TOPLEFT", travel.side, "TOPLEFT", 6 + row.indent, y)
            b:SetPoint("RIGHT", travel.side, "RIGHT", -6, 0)
            y = y - 24
            b.label:SetText(row.text)
            local c = row.indent > 0 and S.TEXT or S.GOLD
            b.label:SetTextColor(c[1], c[2], c[3])
            b.label:SetFontObject(row.indent > 0 and GameFontHighlight or GameFontNormal)
            b.count:SetText(row.count and row.count > 0 and row.count or "")
            b.toggle:SetShown(row.group ~= nil)
            b.toggle.group = row.group
            if row.group then b.toggle.t:SetText(open[row.group] and "-" or "+") end
            local on = row.key == travel.filter
            b.bg:SetColorTexture(on and 0.26 or 0, on and 0.19 or 0, on and 0.08 or 0, on and 1 or 0)
        end
    end
end

local function buildTravel()
    local p = newPage("travel")

    -- sidebar
    local side = S.Panel(p, S.BG2)
    side:SetPoint("TOPLEFT"); side:SetPoint("BOTTOMLEFT")
    side:SetWidth(170)
    local sIcon = S.Round(side, 34, "Interface\\AddOns\\AzerothTaxi\\Media\\logo", { 0, 1, 0, 1 })
    sIcon:SetPoint("TOPLEFT", 10, -10)
    local sTitle = S.Text(side, "GameFontNormal", L["Destinations"], S.GOLD)
    sTitle:SetPoint("LEFT", sIcon, "RIGHT", 8, 0)
    travel.side = side
    travel.sideBtns = {}
    for i = 1, 24 do
        local b = CreateFrame("Button", nil, side)
        b:SetHeight(22)
        b.bg = b:CreateTexture(nil, "BACKGROUND")
        b.bg:SetAllPoints()
        b.toggle = CreateFrame("Button", nil, b)
        b.toggle:SetSize(16, 16)
        b.toggle:SetPoint("LEFT", 2, 0)
        b.toggle.t = S.Text(b.toggle, "GameFontNormal", "+", S.GOLD)
        b.toggle.t:SetPoint("CENTER", 0, 1)
        local thl = b.toggle:CreateTexture(nil, "HIGHLIGHT")
        thl:SetAllPoints()
        thl:SetColorTexture(1, 0.82, 0.2, 0.2)
        b.label = S.Text(b, "GameFontNormal", "", S.GOLD)
        b.label:SetPoint("LEFT", 20, 0)
        b.label:SetPoint("RIGHT", b, "RIGHT", -24, 0)
        b.label:SetJustifyH("LEFT")
        b.label:SetWordWrap(false)
        b.count = S.Text(b, "GameFontHighlightSmall", "", S.GRAY)
        b.count:SetPoint("RIGHT", -6, 0)
        b:SetScript("OnClick", function(self) travel.filter = self.key; travel.offset = 0; renderTravel() end)
        b.toggle:SetScript("OnClick", function(self)
            local open = AzerothTaxiDB.sideOpen
            open[self.group] = not open[self.group]
            renderTravel()
        end)
        travel.sideBtns[i] = b
    end
    travel.filter = "all"


    -- main
    local main = CreateFrame("Frame", nil, p)
    main:SetPoint("TOPLEFT", side, "TOPRIGHT", 8, 0)
    main:SetPoint("BOTTOMRIGHT")
    local mIcon = S.Round(main, 36, "Interface\\Icons\\INV_Misc_Bone_HumanSkull_01", { 0.08, 0.92, 0.08, 0.92 })
    mIcon:SetPoint("TOPLEFT", 2, -2)
    local mTitle = S.Text(main, "GameFontNormalLarge", L["Where to?"], S.GOLD)
    mTitle:SetPoint("TOPLEFT", mIcon, "TOPRIGHT", 8, -2)
    local mSub = S.Text(main, "GameFontHighlightSmall", L["Capitals, dungeons and raids. Click Summon me: the addon finds a taxi there and joins you to it."], S.GRAY)
    mSub:SetPoint("TOPLEFT", mTitle, "BOTTOMLEFT", 0, -3)

    local search = CreateFrame("EditBox", nil, main, "InputBoxTemplate")
    search:SetSize(170, 20)
    search:SetPoint("TOPRIGHT", -8, -8)
    search:SetAutoFocus(false)
    local hint = S.Text(search, "GameFontDisableSmall", L["Search name or zone..."])
    hint:SetPoint("LEFT", 4, 0)
    search:SetScript("OnTextChanged", function(self)
        local t = self:GetText() or ""
        hint:SetShown(t == "")
        travel.search = string.lower(t)
        travel.offset = 0
        renderTravel()
    end)
    search:SetScript("OnEscapePressed", function(self) self:ClearFocus() end)

    -- column headers
    local cols = CreateFrame("Frame", nil, main)
    cols:SetPoint("TOPLEFT", 0, -46)
    cols:SetPoint("TOPRIGHT", -12, -46)
    cols:SetHeight(20)
    local cbg = cols:CreateTexture(nil, "BACKGROUND")
    cbg:SetAllPoints()
    cbg:SetColorTexture(0.13, 0.10, 0.06, 1)
    local X = { name = X_NAME, level = 258, terr = 314, zone = 348, taxi = 462, price = 556, go = 600 }
    local function head(text, x)
        local fs = S.Text(cols, "GameFontNormalSmall", text, S.HEAD)
        fs:SetPoint("LEFT", x, 0)
    end
    head(L["DESTINATION"], 8); head(L["LEVEL"], X.level); head(L["SIDE"], X.terr - 6); head(L["ZONE"], X.zone)
    head(L["TAXI"], X.taxi); head(L["PRICE"], X.price); head("", X.go)

    -- rows
    local listFrame = CreateFrame("Frame", nil, main)
    listFrame:SetPoint("TOPLEFT", cols, "BOTTOMLEFT", 0, -2)
    listFrame:SetPoint("BOTTOMRIGHT", -12, 0)
    listFrame:EnableMouseWheel(true)
    listFrame:SetScript("OnMouseWheel", function(_, d)
        travel.offset = (travel.offset or 0) - d * 2
        renderTravel()
    end)
    travel.empty = S.Text(listFrame, "GameFontHighlight", "", S.GRAY)
    travel.empty:SetPoint("TOP", 0, -40)
    travel.empty:SetWidth(420)
    travel.empty:SetJustifyH("CENTER")
    travel.empty:SetSpacing(3)
    travel.rows = {}
    for i = 1, ROWS do
        local row = CreateFrame("Button", nil, listFrame)
        row:SetHeight(ROW_H)
        row:SetPoint("TOPLEFT", 0, -(i - 1) * (ROW_H + 2))
        row:SetPoint("RIGHT", listFrame, "RIGHT", 0, 0)
        row.bg = row:CreateTexture(nil, "BACKGROUND")
        row.bg:SetAllPoints()
        local hl = row:CreateTexture(nil, "HIGHLIGHT")
        hl:SetAllPoints()
        hl:SetColorTexture(0.9, 0.66, 0.22, 0.08)

        row.head = CreateFrame("Frame", nil, row)
        row.head:SetAllPoints()
        row.arrow = S.Text(row.head, "GameFontNormalLarge", "-", S.GOLD)
        row.arrow:SetPoint("LEFT", 10, 0)
        row.headText = S.Text(row.head, "GameFontNormalLarge", "", S.GOLD)
        row.headText:SetPoint("LEFT", 30, 0)
        row.headCount = S.Text(row.head, "GameFontHighlightSmall", "", S.GRAY)
        row.headCount:SetPoint("RIGHT", -12, 0)

        row.body = CreateFrame("Frame", nil, row)
        row.body:SetAllPoints()
        row.art = row.body:CreateTexture(nil, "ARTWORK")
        row.art:SetSize(72, ROW_H - 4)
        row.art:SetPoint("LEFT", 2, 0)
        row.thumb = S.MapThumb(row.body, 72, ROW_H - 4)
        row.thumb:SetPoint("LEFT", 2, 0)
        row.name = S.Text(row.body, "GameFontNormal")
        row.name:SetPoint("LEFT", X.name, 0)
        row.name:SetWidth(172)
        row.name:SetJustifyH("LEFT")
        row.name:SetWordWrap(false)
        row.sub = S.Text(row.body, "GameFontHighlightSmall", "", S.GRAY)
        row.sub:SetPoint("LEFT", X.name, -8)
        row.sub:SetWidth(172)
        row.sub:SetJustifyH("LEFT")
        row.sub:SetWordWrap(false)
        row.sub:Hide()
        row.level = S.Text(row.body, "GameFontHighlight")
        row.level:SetPoint("LEFT", X.level, 0)
        -- custom stops have no level: a map button there instead
        row.mapBtn = CreateFrame("Button", nil, row.body)
        row.mapBtn:SetSize(24, 24)
        row.mapBtn:SetPoint("LEFT", X.level - 2, 0)
        row.mapBtn:SetNormalTexture("Interface\\Icons\\INV_Misc_Map_01")
        row.mapBtn:GetNormalTexture():SetTexCoord(0.08, 0.92, 0.08, 0.92)
        row.mapBtn:SetHighlightTexture("Interface\\Buttons\\ButtonHilight-Square", "ADD")
        S.Border(row.mapBtn, S.BORDER)
        row.mapBtn:SetScript("OnClick", function(self)
            local s = row.item and row.item.stop
            if s then travel.selected = s.id; AT.ShowStopOnMap(s.id) end
        end)
        row.mapBtn:SetScript("OnEnter", function(self)
            S.TipOwner(self, "ANCHOR_RIGHT")
            GameTooltip:AddLine(L["Show on the map"], 1, 0.82, 0)
            GameTooltip:AddLine(L["Where this warlock stands, with the details."], 1, 1, 1, true)
            GameTooltip:Show()
        end)
        row.mapBtn:SetScript("OnLeave", GameTooltip_Hide)
        row.mapBtn:Hide()
        row.terr = row.body:CreateTexture(nil, "ARTWORK")
        row.terr:SetSize(20, 20)
        row.terr:SetPoint("LEFT", X.terr, 0)
        row.zone = S.Text(row.body, "GameFontHighlight", nil, S.TEXT)
        row.zone:SetPoint("LEFT", X.zone, 0)
        row.zone:SetWidth(108)
        row.zone:SetJustifyH("LEFT")
        row.zone:SetWordWrap(false)
        row.dot = S.Dot(row.body, 12)
        row.dot:SetPoint("LEFT", X.taxi, 0)
        row.status = S.Text(row.body, "GameFontHighlightSmall")
        row.status:SetPoint("LEFT", X.taxi + 16, 0)
        row.status:SetWidth(78)
        row.status:SetJustifyH("LEFT")
        row.price = S.Text(row.body, "GameFontHighlight")
        row.price:SetPoint("LEFT", X.price, 0)
        row.go = S.Button(row.body, L["Summon me"], 104, 24)
        row.go:SetPoint("RIGHT", -6, 0)

        row:SetScript("OnClick", function(self)
            local item = self.item
            if not item then return end
            if item.header then
                AzerothTaxiDB.collapsed[item.key] = not AzerothTaxiDB.collapsed[item.key]
                renderTravel()
            elseif item.stop and not item.stop.soon and item.stop.kind ~= "bg" then
                travel.selected = item.stop.id
                AT.ShowStopOnMap(item.stop.id)
            end
        end)
        row:SetScript("OnEnter", function(self)
            local s = self.item and self.item.stop
            if not s then return end
            S.TipOwner(self, "ANCHOR_RIGHT")
            if s.kind == "quest" then
                bagTip(s, "Click the row: show it on the map.")
                GameTooltip:Show()
                return
            end
            S.TipTitle(s.name)
            if s.note then GameTooltip:AddLine(s.note, 1, 1, 1, true) end
            if s.kind == "bg" then
                GameTooltip:AddLine(AT.LF("From level %s. Your bracket: %s.", s.min, AT.BgBracket(s.id, UnitLevel("player") or 0) or "-"), 0.8, 0.8, 0.8)
                GameTooltip:AddLine(L["Far from a battlemaster? Click Queue me: a player standing at one (same level bracket) invites you, queues you both with Join as Group and leaves the group. You stay in the queue and pay him by mail."], 1, 1, 1, true)
                GameTooltip:AddLine(L["At a battlemaster yourself? Options > Queue driver: queue others for a tip."], 0.6, 0.6, 0.6, true)
                GameTooltip:Show()
                return
            end
            if s.kind == "custom" then
                GameTooltip:AddLine(AT.LF("Custom stop of %s: a warlock hosting away from the usual stops.", s.host or "?"), 0.7, 0.45, 1, true)
            end
            if not s.soon then
                if s.kind == "custom" then
                    GameTooltip:AddLine(AT.LF("Where: %s", coordText(s)), 0.8, 0.8, 0.8)
                    local yd = AT.DistanceTo and AT.DistanceTo(s)
                    if yd then GameTooltip:AddLine(AT.LF("You are %d yards away.", math.floor(yd)), 0.8, 0.8, 0.8) end
                else
                    GameTooltip:AddLine(AT.LF("Entrance in %s.", s.zone or "?"), 0.8, 0.8, 0.8)
                end
                local st = AT.StopStatus(s.id)
                local shown = 0
                for _, h in ipairs(st.hosts) do
                    if shown >= 6 then break end
                    if h.role == "H" then -- counted below, not listed: there can be many
                    else
                    shown = shown + 1
                    local what = (h.role == "M" and (h.state == "X" and L["mage - no runes, cannot portal now"] or L["mage - portals to capitals, stand next to him"]))
                        or AT.StateLabel(h)
                    GameTooltip:AddDoubleLine(h.name, what .. (h.price and (" - " .. AT.Money(h.price)) or ""), 1, 1, 1, 0.7, 0.7, 0.7)
                    end
                end
                if st.helpers > 0 then GameTooltip:AddLine(AT.LF(st.helpers > 1 and "%s helpers here" or "%s helper here", st.helpers), 0.35, 0.85, 0.75) end
                GameTooltip:AddLine(L["Click the row: show it on the map."], 0.6, 0.6, 0.6)
            end
            GameTooltip:Show()
        end)
        row:SetScript("OnLeave", function() GameTooltip:Hide() end)
        travel.rows[i] = row
    end
    -- scroll track
    travel.track = main:CreateTexture(nil, "BACKGROUND")
    travel.track:SetPoint("TOPRIGHT", listFrame, "TOPRIGHT", 10, 0)
    travel.track:SetPoint("BOTTOMRIGHT", listFrame, "BOTTOMRIGHT", 10, 0)
    travel.track:SetWidth(4)
    travel.track:SetColorTexture(0.2, 0.16, 0.1, 1)
    travel.thumb = main:CreateTexture(nil, "ARTWORK")
    travel.thumb:SetWidth(4)
    travel.thumb:SetColorTexture(S.BORDER[1], S.BORDER[2], S.BORDER[3], 1)
    travel.thumb:SetPoint("TOP", travel.track, "TOP")
    -- the bar can be dragged: a wide invisible grip over the track (a click here used to move the whole window)
    local grip = CreateFrame("Frame", nil, main)
    grip:SetPoint("TOPLEFT", travel.track, "TOPLEFT", -5, 0)
    grip:SetPoint("BOTTOMRIGHT", travel.track, "BOTTOMRIGHT", 5, 0)
    grip:SetFrameLevel(listFrame:GetFrameLevel() + 5)
    grip:EnableMouse(true)
    local function scrollTo()
        local maxO = travel.maxOffset or 0
        if maxO <= 0 then return end
        local top, h = travel.track:GetTop(), travel.track:GetHeight()
        local scale = travel.track:GetEffectiveScale()
        if not top or not h or h <= 0 then return end
        local _, cy = GetCursorPosition()
        local frac = (top - cy / scale) / h
        local o = math.floor(math.max(0, math.min(1, frac)) * maxO + 0.5)
        if o ~= travel.offset then travel.offset = o; renderTravel() end
    end
    grip:SetScript("OnMouseDown", function(self)
        scrollTo()
        self:SetScript("OnUpdate", function(f)
            if not IsMouseButtonDown("LeftButton") then f:SetScript("OnUpdate", nil) return end
            scrollTo()
        end)
    end)
    grip:SetScript("OnMouseUp", function(self) self:SetScript("OnUpdate", nil) end)
    grip:SetScript("OnMouseWheel", function(_, d) local h = listFrame:GetScript("OnMouseWheel"); if h then h(listFrame, d) end end)
    p.OnOpen = renderTravel
end

-- ===========================================================================
-- Map: the game's own continent maps with every stop as a pin; wheel to zoom, drag to move

local mapUI = { cont = nil, tiles = {}, pins = {}, zoom = 1, ox = 0, oy = 0 }
local CONTINENTS = { { id = 1414, name = "Kalimdor" }, { id = 1415, name = "Eastern Kingdoms" } }
local ZOOM_MAX = 4   -- the continent maps are low resolution: past this they turn to pixels

local function continentOf(map)
    if not (C_Map and C_Map.GetMapInfo) or not map then return nil end
    local contType = Enum and Enum.UIMapType and Enum.UIMapType.Continent or 2
    local m = map
    for _ = 1, 6 do
        local ok, info = pcall(C_Map.GetMapInfo, m)
        if not ok or type(info) ~= "table" then return nil end
        if info.mapType == contType then return m end
        m = info.parentMapID
        if not m or m == 0 then return nil end
    end
end

local function posOn(stop, cont)
    if not (C_Map and C_Map.GetMapRectOnMap) or not stop.map then return nil end
    local ok, minX, maxX, minY, maxY = pcall(C_Map.GetMapRectOnMap, stop.map, cont)
    if not ok or type(minX) ~= "number" or maxX == minX then return nil end
    return minX + stop.x * (maxX - minX), minY + stop.y * (maxY - minY)
end

-- keep the canvas over the whole window: no empty band at the sides once zoomed in
local function clampPan()
    local cw, ch = mapUI.canvas:GetWidth(), mapUI.canvas:GetHeight()
    local hw, hh = mapUI.maxW, mapUI.maxH
    if cw <= hw then mapUI.ox = (hw - cw) / 2 else mapUI.ox = math.max(hw - cw, math.min(0, mapUI.ox)) end
    if ch <= hh then mapUI.oy = (hh - ch) / 2 else mapUI.oy = math.max(hh - ch, math.min(0, mapUI.oy)) end
    mapUI.canvas:ClearAllPoints()
    mapUI.canvas:SetPoint("TOPLEFT", mapUI.holder, "TOPLEFT", mapUI.ox, -mapUI.oy)
end

local function drawTiles(cont)
    for _, t in ipairs(mapUI.tiles) do t:Hide() end
    local canvas = mapUI.canvas
    local ok, layers = pcall(C_Map.GetMapArtLayers, cont)
    local L = ok and type(layers) == "table" and layers[1]
    if not L then mapUI.noMap:Show(); return end
    mapUI.noMap:Hide()
    local okT, textures = pcall(C_Map.GetMapArtLayerTextures, cont, 1)
    if not okT or type(textures) ~= "table" then mapUI.noMap:Show(); return end
    local fit = math.min(mapUI.maxW / L.layerWidth, mapUI.maxH / L.layerHeight)
    local scale = fit * mapUI.zoom
    canvas:SetSize(L.layerWidth * scale, L.layerHeight * scale)
    local cols = math.ceil(L.layerWidth / L.tileWidth)
    for i, fileID in ipairs(textures) do
        local t = mapUI.tiles[i]
        if not t then t = canvas:CreateTexture(nil, "ARTWORK"); mapUI.tiles[i] = t end
        local col, row = (i - 1) % cols, math.floor((i - 1) / cols)
        t:ClearAllPoints()
        t:SetSize(L.tileWidth * scale, L.tileHeight * scale)
        t:SetPoint("TOPLEFT", canvas, "TOPLEFT", col * L.tileWidth * scale, -row * L.tileHeight * scale)
        t:SetTexture(fileID)
        t:SetTexCoord(0, 1, 0, 1)
        t:Show()
    end
    clampPan()
end

-- zoom by a step, keeping the point under (hx, hy) in place (holder coordinates from its top-left)
local function zoomAt(step, hx, hy)
    local old = mapUI.zoom
    local new = math.max(1, math.min(ZOOM_MAX, old * (step > 0 and 1.25 or 1 / 1.25)))
    if math.abs(new - old) < 0.01 then return end
    hx, hy = hx or mapUI.maxW / 2, hy or mapUI.maxH / 2
    local k = new / old
    mapUI.ox = hx - (hx - mapUI.ox) * k
    mapUI.oy = hy - (hy - mapUI.oy) * k
    mapUI.zoom = new
    drawTiles(mapUI.cont)
    AT.Refresh()
end

local function cursorInHolder()
    local x, y = GetCursorPosition()
    local scale = mapUI.holder:GetEffectiveScale()
    local left, top = mapUI.holder:GetLeft(), mapUI.holder:GetTop()
    if not left or not top then return nil end
    return x / scale - left, top - y / scale
end

-- a stop by id for the map: a battleground is its entrance pin (the plain table has no place)
local function mapStop(id)
    if id and AT.BgById and AT.BgById[id] then return AT.BgPin(AT.BgById[id]) end
    return id and AT.GetStop(id)
end

-- the battleground's tooltip lines (map pin)
local function bgTip(s)
    local br = AT.BgBracket(s.id, UnitLevel("player") or 0)
    S.TipText(AT.LF("Battleground - from level %s. Your bracket: %s.", s.min, br or "-"), br and S.TEXT or { 1, 0.35, 0.3 })
    if s.note then S.TipText(L[s.note], S.GRAY) end
    S.TipText(L["Far from a battlemaster? Click Queue me: a player standing at one (same level bracket) invites you, queues you both with Join as Group and leaves the group. You stay in the queue and pay him by mail."])
    if not br then S.TipText(AT.LF("You need level %s to queue.", s.min), { 1, 0.35, 0.3 }) end
end

local function pinFor(i)
    local pin = mapUI.pins[i]
    if pin then return pin end
    pin = CreateFrame("Button", nil, mapUI.canvas)
    pin:SetSize(16, 16)
    pin:SetFrameLevel(mapUI.canvas:GetFrameLevel() + 5)
    pin.ring = pin:CreateTexture(nil, "BACKGROUND")
    pin.ring:SetSize(30, 30)
    pin.ring:SetPoint("CENTER")
    pin.ring:SetTexture(S.DOT)
    pin.ring:SetVertexColor(S.STATUS.demand[1], S.STATUS.demand[2], S.STATUS.demand[3])
    pin.ringAnim = S.Pulse(pin.ring, 0.1, 0.6)
    -- a warlock looks for helpers here: a turquoise ring, like the passengers' one
    pin.hring = pin:CreateTexture(nil, "BACKGROUND")
    pin.hring:SetSize(30, 30)
    pin.hring:SetPoint("CENTER")
    pin.hring:SetTexture(S.DOT)
    pin.hring:SetVertexColor(S.ROLE.helper[1], S.ROLE.helper[2], S.ROLE.helper[3])
    pin.hringAnim = S.Pulse(pin.hring, 0.1, 0.6)
    pin.dot = S.Dot(pin, 14, "ARTWORK")
    pin.dot:SetPoint("CENTER")
    -- a battleground: the game's own icon of it in a dark frame instead of a dot
    pin.iconEdge = pin:CreateTexture(nil, "ARTWORK", nil, 1)
    pin.iconEdge:SetTexture(S.DOT)
    pin.iconEdge:SetVertexColor(0, 0, 0, 0.9)
    pin.icon = pin:CreateTexture(nil, "ARTWORK", nil, 2)
    pin.icon:SetPoint("CENTER")
    pin.icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
    S.RoundMask(pin, pin.icon)
    pin.iconEdge:SetPoint("TOPLEFT", pin.icon, "TOPLEFT", -1.5, 1.5)
    pin.iconEdge:SetPoint("BOTTOMRIGHT", pin.icon, "BOTTOMRIGHT", 1.5, -1.5)
    pin.icon:Hide(); pin.iconEdge:Hide()
    pin.sel = pin:CreateTexture(nil, "OVERLAY")
    pin.sel:SetSize(26, 26)
    pin.sel:SetPoint("CENTER")
    pin.sel:SetTexture("Interface\\AddOns\\AzerothTaxi\\Media\\minimap_ring")
    pin.lead = mapUI.canvas:CreateLine(nil, "OVERLAY")
    pin.lead:SetThickness(1.5)
    pin.lead:SetColorTexture(0.05, 0.04, 0.03, 0.85)
    pin.lead:Hide()
    pin.label = S.Text(pin, "GameFontNormalSmall", "", S.GOLD)
    pin.label:SetPoint("TOP", pin, "BOTTOM", 0, -1)
    pin.label:SetShadowColor(0, 0, 0, 1)
    pin.label:SetShadowOffset(1, -1)
    pin:RegisterForClicks("LeftButtonUp", "RightButtonUp")
    pin:SetScript("OnClick", function(self, button)
        if button == "RightButton" then if self.stop.kind ~= "bg" then whisperTo(whisperTarget(AT.StopStatus(self.stop.id))) end; return end
        mapUI.selected = self.stop.id; AT.Refresh()
    end)
    pin:SetScript("OnDoubleClick", function(self) AT.MarkClick(); AT.StartRide(self.stop.id) end)
    pin:SetScript("OnEnter", function(self)
        local s, st = self.stop, AT.StopStatus(self.stop.id)
        S.TipOwner(self, "ANCHOR_RIGHT")
        if s.kind == "bg" then
            S.TipTitle(s.name, AT.LF("Entrance: %s", AT.ZoneName(s) or s.zone or "?"))
            bgTip(s)
            GameTooltip:AddLine(" ")
            S.TipHint(L["Click: details"])
            if AT.BgBracket(s.id, UnitLevel("player") or 0) then S.TipHint(L["Double-click: queue me"]) end
            GameTooltip:Show()
            return
        end
        if s.kind == "quest" then
            bagTip(s)
            GameTooltip:Show()
            return
        end
        local sub = s.zone or ""
        if s.min then sub = sub .. (sub ~= "" and "  -  " or "") .. AT.LF("Level %s", s.min .. (s.max and s.max ~= s.min and ("-" .. s.max) or "")) end
        S.TipTitle(s.name, sub)
        if s.kind == "custom" then S.TipText(AT.LF("Custom stop of %s", AT.Short(s.host or "?")), s.role == "M" and S.ROLE.mage or S.ROLE.warlock) end
        S.TipHead(L["Taxi"])
        local text, key = statusText(st)
        S.TipRow(L["Status"], text, S.TEXT, key == "ready" and { 0.35, 0.9, 0.3 } or key == "partial" and S.GOLD or key == "mage" and S.ROLE.mage or key == "oncall" and S.ROLE.warlock or S.GRAY)
        if st.helpers > 0 then S.TipRow(L["Helpers here"], tostring(st.helpers), S.ROLE.helper) end
        if st.demand > 0 then S.TipRow(L["Passengers waiting"], tostring(st.demand), { 1, 0.55, 0.15 }) end
        local heat, _, ratio = 0, 0, 0
        if AT.DemandHeat then heat, _, ratio = AT.DemandHeat(s.id) end
        if heat >= 2 then
            local hc = AT.HEAT_COLORS[heat]
            S.TipRow(L["Demand"], (heat == 3 and L["Very high"] or L["High"]) .. " - " .. AT.LF("%sx the usual", math.floor(ratio + 0.5)), hc, hc)
            if heat == 3 then S.TipText(L["Taxis are needed here most."], hc) end
        end
        local day = AT.DemandDay and AT.DemandDay(s.id) or 0
        -- only when it says more than the passengers waiting right now (the same person is not counted twice)
        if day > st.demand then S.TipRow(L["Looked for a ride recently"], tostring(day), { 1, 0.65, 0.3 }) end
        GameTooltip:AddLine(" ")
        S.TipHint(L["Click: details"])
        S.TipHint(L["Double-click: go there"])
        local who = whisperTarget(st)
        if who then S.TipHint(AT.LF("Right-click: whisper %s", AT.Short(who))) end
        GameTooltip:Show()
    end)
    pin:SetScript("OnLeave", function() GameTooltip:Hide() end)
    mapUI.pins[i] = pin
    return pin
end

-- what the map shows: the stops (Sleeping Bag quest stops unless switched off), custom stops, and the
-- battlegrounds' entrances (unless switched off) - those are only pins, a ride there is a queue ride
local function mapStops()
    local list = {}
    local bagOn = AT.BagStopsShown()
    for _, s in ipairs(AT.MyStops()) do
        if s.kind ~= "quest" or bagOn then list[#list + 1] = s end
    end
    for _, cs in pairs(AT.CustomStops) do list[#list + 1] = cs end
    if AT.BgPinsShown() then
        for _, b in ipairs(AT.Battlegrounds or {}) do
            local pin = AT.BgPin(b)
            if pin then list[#list + 1] = pin end
        end
    end
    return list
end

-- counts of the network and the drop-down of the header's Network status (on every tab)
local function renderNet()
    if not (mapUI and mapUI.chips and mapUI.chips.live) then return end
    local online, by = 1, { W = 0, M = 0, H = 0 }
    if AT.OnlineCount then online, by = AT.OnlineCount() end
    -- taxis we know by name count for sure; the answers of the "who is there?" add the rest by role
    local nW, nM, nH = 0, 0, 0
    local pW, pM = 0, 0   -- taxis a player can find on the map or in the list (their stop is known)
    for _, h in pairs(AT.hosts) do
        if GetTime() - (h.seen or 0) < C.HOST_STALE then
            if h.role == "W" then nW = nW + 1 elseif h.role == "M" then nM = nM + 1 elseif h.role == "H" then nH = nH + 1 end
            if h.stop and AT.GetStop(h.stop) then
                if h.role == "W" then pW = pW + 1 elseif h.role == "M" and h.state ~= "X" then pM = pM + 1 end
            end
        end
    end
    nW, nM, nH = math.max(nW, by.W or 0), math.max(nM, by.M or 0), math.max(nH, by.H or 0)
    online = math.max(online, nW + nM + nH + 1)
    local function n(x, one, many) return x .. " " .. (x == 1 and one or many) end
    -- the full online count is only for the developer (Rides view): a small number scares new players away
    AT.onlineText = "|cff66ff44" .. online .. "|r online: " .. S.Hex(S.ROLE.warlock) .. n(nW, "warlock", "warlocks") .. "|r, "
        .. S.Hex(S.ROLE.mage) .. n(nM, "mage", "mages") .. "|r, " .. S.Hex(S.ROLE.helper) .. n(nH, "helper", "helpers") .. "|r, "
        .. n(online - nW - nM - nH, "traveller", "travellers")
        .. (AT.askedAt and (S.Hex(S.GRAY) .. " (" .. math.floor(GetTime() - AT.askedAt) .. "s ago)|r") or "")
    -- the network strip
    local C_ = mapUI.chips
    if C_ then
        local net = AT.NetId and AT.NetId()
        local nT = math.max(0, online - nW - nM - nH)
        local dayTotal, dayBy = 0, {}
        if AT.DemandDay then dayTotal, dayBy = AT.DemandDay() end
        -- the button shows the state, not a number: the counts are in the list it opens
        if C_.live.lastNet ~= (net and true or false) then
            C_.live.lastNet = net and true or false
            C_.live:SetText(net and L["Network status"] or L["Connecting..."])
        end
        C_.live.icon:SetStatus(net and "live" or "demand")
        C_.live.pulse:SetVertexColor(net and 0.35 or 1, net and 0.9 or 0.5, net and 0.3 or 0.15)
        C_.live.pulseAnim:Play()
        local est = (AT.OnlineSampled and AT.OnlineSampled()) and "~" or ""
        C_.W.num:SetText(est .. nW); C_.M.num:SetText(est .. nM); C_.H.num:SetText(est .. nH)
        C_.T.num:SetText(est .. nT); C_.want.num:SetText(tostring(dayTotal))
        -- who stands behind a number, and where they are
        local function hostsOf(role)
            local list = {}
            for _, h in pairs(AT.hosts) do
                if h.role == role and GetTime() - (h.seen or 0) < C.HOST_STALE then list[#list + 1] = h end
            end
            table.sort(list, function(a, b) return (a.price or 0) < (b.price or 0) end)
            return list
        end
        local function roleTip(role, title, color, what)
            return function(self)
                local list = hostsOf(role)
                S.TipOwner(self, "ANCHOR_RIGHT")
                S.TipTitle(title, what)
                if #list == 0 then
                    S.TipText(L["None heard from in the last 15 minutes."], S.GRAY)
                else
                    S.TipHead(L["Heard from lately"])
                    for k, h in ipairs(list) do
                        if k > 10 then S.TipText(AT.LF("and %s more", #list - 10), S.GRAY); break end
                        local st = h.stop and AT.GetStop(h.stop)
                        S.TipRow(AT.Short(h.name), (st and st.name or L["somewhere"]) .. (h.price and ("  " .. AT.Money(h.price, "0")) or ""), S.TEXT, color)
                    end
                end
                if role == "H" and AT.OnlineSampled and AT.OnlineSampled() then S.TipText(L["In a big network helpers tell only their guild and the warlocks near them, so you see fewer than there are."], S.GRAY) end
                GameTooltip:AddLine(" ")
                if #list > 0 and role ~= "H" then S.TipHint(L["Click: show the first one on the map"]) end
                GameTooltip:Show()
            end
        end
        local function goFirst(role)
            return function()
                for _, h in ipairs(hostsOf(role)) do
                    if h.stop and AT.GetStop(h.stop) then AT.ShowStopOnMap(h.stop); return end
                end
            end
        end
        C_.W.tip, C_.W.go = roleTip("W", L["Warlocks"], S.ROLE.warlock, L["Summon you to where they stand"]), goFirst("W")
        C_.M.tip, C_.M.go = roleTip("M", L["Mages"], S.ROLE.mage, L["Send players next to them to the capitals"]), goFirst("M")
        C_.H.tip, C_.H.go = roleTip("H", L["Helpers"], S.ROLE.helper, L["Click a warlock's portal for a share of the fare"]), nil
        C_.T.tip = function(self)
            S.TipOwner(self, "ANCHOR_RIGHT")
            S.TipTitle(L["Travellers online"], L["Players with the addon online now who are not hosting"])
            S.TipText(L["They look for summons and portals - every one of them is a possible passenger for a warlock or a mage."])
            GameTooltip:Show()
        end
        C_.live.tip = function(self)
            S.TipOwner(self, "ANCHOR_BOTTOM")
            S.TipTitle(net and L["The network is live"] or L["Connecting to the network"],
                net and L["All players with Azeroth Taxi right now (estimate)"] or L["It takes about 20 s after logging in"])
            if net then
                S.TipRow(L["Warlocks"], tostring(nW), S.ROLE.warlock); S.TipRow(L["Mages"], tostring(nM), S.ROLE.mage)
                S.TipRow(L["Helpers"], tostring(nH), S.ROLE.helper); S.TipRow(L["Travellers"], tostring(nT), S.ROLE.passenger)
            end
            GameTooltip:Show()
        end
        local tops = {}
        for id, n in pairs(dayBy or {}) do local st = AT.GetStop(id); if st then tops[#tops + 1] = { st = st, n = n } end end
        table.sort(tops, function(a, b) return a.n > b.n end)
        C_.want.tip = function(self)
            S.TipOwner(self, "ANCHOR_RIGHT")
            S.TipTitle(L["Ride requests (1 h)"], L["Searches that found no taxi, in the last hour"])
            if #tops == 0 then S.TipText(L["Nobody lately."], S.GRAY) end
            for k, e in ipairs(tops) do
                if k > 8 then break end
                S.TipRow(e.st.name, tostring(e.n), { 1, 0.65, 0.3 })
            end
            GameTooltip:AddLine(" ")
            if #tops > 0 then S.TipHint(L["Click: show the most wanted stop on the map"]) end
            if AT.IsWarlock() or AT.IsMage() then S.TipHint(L["Host there and they find you."]) end
            GameTooltip:Show()
        end
        C_.want.go = function() if tops[1] then AT.ShowStopOnMap(tops[1].st.id) end end
        -- rides done in the whole network (told by 0.6.5+ players when a ride ends paid)
        local done = AT.NetRides and AT.NetRides(24) or {}
        C_.done.num:SetText(tostring(#done))
        C_.done.tip = function(self)
            S.TipOwner(self, "ANCHOR_RIGHT")
            local sfac, srealm, sregion = AT.Scope()
            S.TipTitle(L["Rides done (24 h)"], AT.LF("Summons and portals that ended paid - %s, %s%s",
                sfac or "?", srealm or L["this realm"], sregion and (" (" .. sregion .. ")") or ""))
            if #done == 0 then S.TipText(L["None heard of yet today."], S.GRAY) end
            local me = AT.FullName("player")
            for k, e in ipairs(done) do
                if k > 10 then S.TipText(AT.LF("and %s more", #done - 10), S.GRAY); break end
                local st = AT.GetStop(e.stop)
                local ago = time() - (e.t or time())
                local when = ago < 3600 and AT.LF("%s min ago", math.max(1, math.floor(ago / 60))) or AT.LF("%s h ago", math.floor(ago / 3600))
                S.TipRow(AT.LF(e.kind == "portal" and "Portal to %s" or "Summon to %s", st and st.name or L["a custom stop"]),
                    AT.Short(e.driver) .. (AT.Same(e.driver, me) and (" " .. L["(you)"]) or "") .. "  " .. when, S.TEXT,
                    e.kind == "portal" and S.ROLE.mage or S.ROLE.warlock)
            end
            GameTooltip:AddLine(" ")
            S.TipText(L["Only rides of your faction on your realm: the other faction and other realms (Normal, PvP, Roleplay) are left out. Passengers are never named. Only players on 0.6.5 or newer tell the network."], S.GRAY)
            GameTooltip:Show()
        end
        C_.done.go = nil
        -- the tile on the bar, and the list in the drop-down: one full-width row per role
        local fac, realm, region = AT.Scope()
        local fc = fac == "Alliance" and "|cff4f8fff" or (fac == "Horde" and "|cffe03c32" or "|cffcccccc")
        mapUI.scope:SetText(fc .. (fac or "?") .. "|r |cff999999-|r " .. (realm or "?") .. (region and (" |cff999999(" .. region .. ")|r") or ""))
        local y = -44
        for _, k in ipairs(mapUI.chipOrder) do
            local c = C_[k]
            c:SetShown((k ~= "want" or dayTotal > 0) and (k ~= "done" or #done > 0))
            if c:IsShown() then
                c:ClearAllPoints()
                c:SetPoint("TOPLEFT", mapUI.drop, "TOPLEFT", 6, y)
                c:SetWidth(202)
                y = y - 28
            end
        end
        mapUI.age:ClearAllPoints(); mapUI.age:SetPoint("TOPLEFT", mapUI.drop, "TOPLEFT", 10, y - 6)
        mapUI.age:SetText(AT.askedAt and AT.LF("asked %ss ago - Refresh asks again", math.floor(GetTime() - AT.askedAt)) or L["Refresh asks who is there"])
        mapUI.help:ClearAllPoints(); mapUI.help:SetPoint("TOPRIGHT", mapUI.drop, "TOPRIGHT", -6, -4)
        mapUI.drop:SetHeight(-y + 26)
    end
end

local function renderMap()
    if not mapUI.canvas then return end
    local cont = mapUI.cont
    local cw, ch = mapUI.canvas:GetWidth(), mapUI.canvas:GetHeight()
    local z = mapUI.zoom

    -- where every stop of this continent falls, and its status
    local items = {}
    for _, s in ipairs(mapStops()) do
        if s.map and continentOf(s.map) == cont then
            local x, y = posOn(s, cont)
            if x then
                local st = AT.StopStatus(s.id)
                local _, key = statusText(st)
                local busy = key ~= "none"
                local size = (s.kind == "city" or busy or s.kind == "custom") and 14 or (z >= 1.8 and 12 or 10)
                if s.kind == "quest" then size = busy and 10 or (z >= 1.8 and 8 or 7)   -- a small dot, not the big one
                elseif s.kind == "bg" then size = z >= 1.8 and 18 or 15 end
                items[#items + 1] = { s = s, st = st, key = key, busy = busy, size = size, px = x * cw, py = y * ch }
            end
        end
    end
    -- spread pins that would sit on each other: the bigger ones keep their place, the others step aside
    table.sort(items, function(a, b)
        if a.size ~= b.size then return a.size > b.size end
        return a.s.name < b.s.name
    end)
    local placed = {}
    for _, it in ipairs(items) do
        it.dx, it.dy = it.px, it.py
        for ring = 0, 6 do
            local ok = true
            if ring > 0 then
                local found = false
                for k = 0, 7 do
                    local ang = (k / 8) * 2 * math.pi + ring * 0.4
                    local cx, cy = it.px + math.cos(ang) * ring * (it.size + 2), it.py + math.sin(ang) * ring * (it.size + 2)
                    local clear = true
                    for _, o in ipairs(placed) do
                        if math.abs(o.dx - cx) < (o.size + it.size) / 2 + 2 and math.abs(o.dy - cy) < (o.size + it.size) / 2 + 2 then clear = false; break end
                    end
                    if clear then it.dx, it.dy, found = cx, cy, true; break end
                end
                ok = found
            else
                for _, o in ipairs(placed) do
                    if math.abs(o.dx - it.px) < (o.size + it.size) / 2 + 2 and math.abs(o.dy - it.py) < (o.size + it.size) / 2 + 2 then ok = false; break end
                end
            end
            if ok then break end
        end
        placed[#placed + 1] = it
    end

    local n = 0
    local inView = {}
    for _, it in ipairs(items) do
        local s, st, key = it.s, it.st, it.key
        n = n + 1
        local pin = pinFor(n)
        pin.stop = s
        pin:ClearAllPoints()
        pin:SetPoint("CENTER", mapUI.canvas, "TOPLEFT", it.dx, -it.dy)
        pin.dot:SetStatus(key)
        pin:SetSize(it.size + 2, it.size + 2)
        -- small dots (quest stops) still take a click: the hit area is at least 18 px
        local pad = math.max(0, (18 - (it.size + 2)) / 2)
        pin:SetHitRectInsets(-pad, -pad, -pad, -pad)
        pin.dot:SetSize(it.size, it.size)
        if s.kind == "custom" then pin.dot:SetStatus(it.busy and key or "partial") end
        if s.kind == "quest" and not it.busy then pin.dot:SetStatus("quest") end
        local isBg = s.kind == "bg"
        pin.dot:SetShown(not isBg); pin.dot.edge:SetShown(not isBg)
        pin.icon:SetShown(isBg); pin.iconEdge:SetShown(isBg)
        if isBg then
            pin.icon:SetTexture(s.icon or "Interface\\Icons\\INV_BannerPVP_02")
            pin.icon:SetSize(it.size, it.size)
            local ok = AT.BgBracket(s.id, UnitLevel("player") or 0) ~= nil
            pin.icon:SetDesaturated(not ok)
            pin.icon:SetAlpha(ok and 1 or 0.6)
        end
        -- demand: orange, darker orange, red - and a bigger ring - as it grows against the rest of the network
        local heat = AT.DemandHeat and AT.DemandHeat(s.id) or 0
        if heat == 0 and st.demand > 0 then heat = 1 end
        if heat > 0 then
            local hc = AT.HEAT_COLORS[heat]
            pin.ring:SetVertexColor(hc[1], hc[2], hc[3])
            pin.ring:SetSize(heat == 3 and 44 or heat == 2 and 37 or 30, heat == 3 and 44 or heat == 2 and 37 or 30)
            pin.ring:Show(); pin.ringAnim:Play()
        else pin.ring:Hide(); pin.ringAnim:Stop() end
        if st.helpWanted and heat == 0 then pin.hring:Show(); pin.hringAnim:Play() else pin.hring:Hide(); pin.hringAnim:Stop() end
        pin.sel:SetShown(mapUI.selected == s.id)
        local moved = math.abs(it.dx - it.px) > 1 or math.abs(it.dy - it.py) > 1
        if moved then
            pin.lead:SetStartPoint("TOPLEFT", mapUI.canvas, it.px, -it.py)
            pin.lead:SetEndPoint("TOPLEFT", mapUI.canvas, it.dx, -it.dy)
            pin.lead:Show()
        else
            pin.lead:Hide()
        end
        local label = ""
        if s.kind == "city" or mapUI.selected == s.id or z >= 2.4 then label = s.kind == "quest" and L[s.name] or s.name end
        pin.label:SetText(label)
        pin:Show()
        -- in the window now?
        local vx, vy = it.dx + mapUI.ox, it.dy + mapUI.oy
        if vx >= 0 and vx <= mapUI.maxW and vy >= 0 and vy <= mapUI.maxH then inView[#inView + 1] = it end
    end
    for i = n + 1, #mapUI.pins do mapUI.pins[i]:Hide(); mapUI.pins[i].lead:Hide() end
    -- me: an arrow where I stand, turned the way I look (only info, not a button)
    if not mapUI.me then
        mapUI.me = CreateFrame("Frame", nil, mapUI.canvas)
        mapUI.me:SetSize(22, 22)
        mapUI.me:SetFrameLevel(mapUI.canvas:GetFrameLevel() + 15)
        mapUI.me.arrow = mapUI.me:CreateTexture(nil, "OVERLAY")
        mapUI.me.arrow:SetAllPoints()
        mapUI.me.arrow:SetTexture("Interface\\Minimap\\MinimapArrow")
        mapUI.me.label = S.Text(mapUI.me, "GameFontNormalSmall", L["You"], { 1, 1, 1 })
        mapUI.me.label:SetPoint("TOP", mapUI.me, "BOTTOM", 0, 1)
        mapUI.me.label:SetShadowColor(0, 0, 0, 1)
        mapUI.me.label:SetShadowOffset(1, -1)
    end
    local mx, my
    if C_Map and C_Map.GetPlayerMapPosition then
        local ok, pos = pcall(C_Map.GetPlayerMapPosition, cont, "player")
        if ok and pos and pos.GetXY then mx, my = pos:GetXY() end
    end
    if mx and my and (mx > 0 or my > 0) then
        mapUI.me:ClearAllPoints()
        mapUI.me:SetPoint("CENTER", mapUI.canvas, "TOPLEFT", mx * cw, -my * ch)
        local okF, facing = pcall(GetPlayerFacing)
        if okF and type(facing) == "number" then mapUI.me.arrow:SetRotation(facing) end
        mapUI.me:Show()
    else
        mapUI.me:Hide()
    end
    for _, b in pairs(mapUI.contBtns) do b:SetStyle(b.cont == cont and "on" or nil) end
    if mapUI.nextCont then mapUI.nextCont:SetShown(cont == 1414) end
    if mapUI.prevCont then mapUI.prevCont:SetShown(cont == 1415) end
    mapUI.zoomText:SetText(string.format("%d%%", math.floor(z * 100 + 0.5)))
    for _, b in ipairs(mapUI.legendToggles or {}) do b.paint() end

    -- the list of what is in view: taxis first, then cities, then by level
    local rank = { ready = 0, partial = 1, mage = 2, helpers = 3, none = 4 }
    table.sort(inView, function(a, b)
        local ra, rb = rank[a.key] or 4, rank[b.key] or 4
        if a.st.demand > 0 and ra == 4 then ra = 3.5 end
        if b.st.demand > 0 and rb == 4 then rb = 3.5 end
        if ra ~= rb then return ra < rb end
        local ca, cb = a.s.kind == "city" and 0 or 1, b.s.kind == "city" and 0 or 1
        if ca ~= cb then return ca < cb end
        if (a.s.min or 0) ~= (b.s.min or 0) then return (a.s.min or 0) < (b.s.min or 0) end
        return a.s.name < b.s.name
    end)
    mapUI.inView = inView
    local list = mapUI.list
    list.title:SetText(AT.LF("In view (%s)", #inView))
    local rows = math.max(1, math.min(#list.rows, math.floor(((list:GetHeight() or 240) - 24) / 31)))
    list.offset = math.max(0, math.min(list.offset or 0, #inView - rows))
    for i, row in ipairs(list.rows) do
        local it = i <= rows and inView[i + list.offset]
        row:SetShown(it and true or false)
        if it then
            row.stop = it.s
            row.dot:SetStatus(it.s.kind == "custom" and not it.busy and "partial" or (it.s.kind == "quest" and not it.busy and "quest") or it.key)
            row.name:SetText((mapUI.selected == it.s.id and WHITE or GOLD) .. (it.s.kind == "quest" and L[it.s.name] or it.s.name) .. "|r")
            local stt = statusText(it.st)
            if it.s.kind == "bg" then
                row.info:SetText(it.s.min .. "+  " .. GRAY .. L["Battleground"] .. "|r")
            elseif it.s.kind == "quest" then
                row.info:SetText(it.s.min .. "+  " .. (it.key ~= "none" and stt or (S.Hex(S.QUEST) .. bagTitle(it.s) .. "|r")))
            else
            row.info:SetText((it.s.min and (it.s.min .. "-" .. (it.s.max or it.s.min) .. "  ") or "") .. (it.key ~= "none" and stt or (GRAY .. (it.s.zone or "") .. "|r")))
            end
            row.sel:SetShown(mapUI.selected == it.s.id)
        end
    end

    -- the selected stop
    local s = mapStop(mapUI.selected)
    local d = mapUI.detail
    if s and s.kind == "bg" then
        -- a battleground's entrance: a queue ride, like the list's Queue me
        d.empty:Hide(); d.body:Show()
        d.thumb:Hide(); d.art:Show()
        AT.SetStopArt(d.art, s, true)
        local fac = UnitFactionGroup and UnitFactionGroup("player")
        if fac == "Horde" or fac == "Alliance" then
            d.emblem:SetTexture("Interface\\TargetingFrame\\UI-PVP-" .. fac)
            d.emblem:SetTexCoord(0, 0.625, 0, 0.625)
            d.emblem:Show()
        else d.emblem:Hide() end
        d.name:SetText(s.name)
        d.info:SetText(AT.LF("Battleground - from level %s", s.min) .. " - " .. (AT.ZoneName(s) or s.zone or ""))
        local br = AT.BgBracket(s.id, UnitLevel("player") or 0)
        local lines = { br and AT.LF("Your bracket: %s", br) or ("|cffff5a4d" .. AT.LF("You need level %s to queue.", s.min) .. "|r") }
        if s.note then lines[#lines + 1] = GRAY .. L[s.note] .. "|r" end
        lines[#lines + 1] = L["A player at a battlemaster invites you and queues you both with Join as Group. You pay him a small tip by mail."]
        d.hosts:SetText(table.concat(lines, "\n"))
        d.invite:Hide(); d.pin:Hide(); d.req:Hide()
        for _, b in ipairs(d.portalBtns) do b:Hide() end
        d.go:ClearAllPoints(); d.go:SetWidth(196); d.go:SetPoint("BOTTOM", 0, 6)
        d:SetHeight(220)
        local r = AT.ride
        local mine = r and r.stop and r.stop.id == s.id and AT.RideActive() and true or false
        d.go:SetText(mine and L["Cancel"] or L["Queue me"])
        d.go:SetEnabled(mine or br ~= nil)
        d.go:SetScript("OnClick", function() if mine then AT.CancelRide() else AT.StartRide(s.id) end end)
        d.go:Show()
    elseif s then
        d.empty:Hide(); d.body:Show()
        d.go:SetEnabled(true)
        d.emblem:Hide()
        local drawn = s.kind == "city" and d.thumb:SetMap(s.map, 1.4)
        d.thumb:SetShown(drawn and true or false)
        d.art:SetShown(not drawn)
        if not drawn then AT.SetStopArt(d.art, s, true) end
        d.name:SetText(s.kind == "quest" and L[s.name] or s.name)
        local custom = s.kind == "custom"
        -- the invitation is an extra: a small button on the bottom line, the main button above it
        local cands = (s.kind == "city" and AT.InviteCandidates) and AT.InviteCandidates(s.name) or {}
        d.invite:SetShown(#cands > 0 or (AT.InviteWait and AT.InviteWait() > 0 and s.kind == "city"))
        d.invite.n = #cands
        d.invite:SetScript("OnClick", function() AT.InviteNext(s.name) end)
        d.invite.tick()
        local up = d.invite:IsShown() and 24 or 0
        -- name your price: warlocks and mages on call get the request (always there, also with a taxi known)
        local canReq = not custom and AT.ShowRequestPopup ~= nil
        d.req:SetShown(canReq)
        if canReq then
            d.req:ClearAllPoints(); d.req:SetPoint("BOTTOM", 0, 6 + up)
            d.req:SetScript("OnClick", function() AT.ShowRequestPopup(s.id) end)
            up = up + 22
        end
        d.go:ClearAllPoints()
        -- a custom stop has two buttons side by side, both inside the panel
        if custom then
            -- both buttons fit the panel's width, whatever it is: pin 70, the main button the rest
            local w = (d.body:GetWidth() or 0) > 0 and d.body:GetWidth() or 244
            d.pin:SetWidth(70)
            d.go:SetWidth(math.max(110, w - 16 - 4 - 70)); d.go:SetPoint("BOTTOMLEFT", 8, 6 + up)
        else d.go:SetWidth(196); d.go:SetPoint("BOTTOM", 0, 6 + up) end
        for i, b in ipairs(d.portalBtns) do b:ClearAllPoints(); b:SetPoint("BOTTOMLEFT", 8 + (i - 1) * 72, 6 + up) end
        d.pin:SetShown(custom)
        d.pin:SetScript("OnClick", function() AT.PinStop(s) end)
        -- the panel grows by that line so no text runs under the buttons
        d:SetHeight(220 + up)
        if custom then
            d.info:SetText(S.Hex(S.ROLE.warlock) .. L["Custom stop"] .. "|r - " .. coordText(s))
        elseif s.kind == "quest" then
            d.info:SetText(GOLD .. bagStepText(s) .. "|r")
        else d.info:SetText((s.min and (AT.LF("Level %s", s.min .. (s.max and s.max ~= s.min and ("-" .. s.max) or "")) .. " - ") or "") .. (s.zone or "")) end
        local st = AT.StopStatus(s.id)
        local lines = { AT.LF("Taxi: %s", (statusText(st))) }
        if s.kind == "quest" then
            -- the place: zone and level, then what to do there, then the taxi
            table.insert(lines, 1, GRAY .. bagWhereText(s) .. "|r")
            if s.note then table.insert(lines, 2, WHITE .. L[s.note] .. "|r") end
        end
        if custom then
            -- whose stop it is, how far, how fresh
            local yd = AT.DistanceTo and AT.DistanceTo(s)
            lines[1] = AT.LF("Host: %s", WHITE .. (s.host or "?") .. "|r")
            local extra = {}
            if yd then extra[#extra + 1] = AT.LF("%d yd from you", math.floor(yd)) end
            if s.seen then extra[#extra + 1] = AT.LF("seen %ss ago", math.floor(math.max(0, GetTime() - s.seen))) end
            if #extra > 0 then lines[#lines + 1] = GRAY .. table.concat(extra, " - ") .. "|r" end
        end
        if st.demand > 0 then lines[#lines + 1] = "|cffff8020" .. AT.LF("%s passenger(s) waiting", st.demand) .. "|r" end
        if (st.onCall or 0) > 0 then lines[#lines + 1] = S.Hex(S.ROLE.warlock) .. AT.LF("%s warlock(s) on call for this zone: Request a ride names your price.", st.onCall) .. "|r" end
        if st.helpWanted then lines[#lines + 1] = S.Hex(S.ROLE.helper) .. AT.LF("%s looks for helpers here - go and help", AT.Short(st.helpWanted)) .. "|r" end
        local farMages = 0
        local listed = 0
        for _, h in ipairs(st.hosts) do
            if listed >= 5 then break end
            if h.role ~= "H" then   -- helpers: one line with their number below - there can be many
            listed = listed + 1
            local near = h.role ~= "M" or h.state == "X" or AT.MageNearMe(h)
            if not near then farMages = farMages + 1 end
            local what = h.role == "H" and (S.Hex(S.ROLE.helper) .. L["helper"] .. "|r")
                or h.role == "M" and (S.Hex(S.ROLE.mage) .. L["mage"] .. "|r " .. (h.state == "X" and AT.StateLabel(h, true) or (GRAY .. (near and L["near you"] or AT.LF("in %s", AT.ZoneName(s) or s.zone or "?")) .. "|r")))
                or AT.StateLabel(h, true)
            lines[#lines + 1] = WHITE .. AT.Short(h.name) .. "|r " .. what .. (h.price and (" " .. GRAY .. AT.Money(h.price) .. "|r") or "")
                .. " " .. AT.RatingText(h.rating, h.ratings)
                .. (h.speed and (GRAY .. " ~" .. (h.speed < 90 and (h.speed .. "s") or AT.MinutesText(h.speed)) .. "|r") or "")
            end
        end
        if st.helpers > 0 then
            lines[#lines + 1] = S.Hex(S.ROLE.helper) .. AT.LF(st.helpers > 1 and "%s helpers here" or "%s helper here", st.helpers) .. "|r"
                .. GRAY .. " - " .. (st.ready + st.partial > 0 and L["for the warlock's ritual"] or L["waiting for a warlock"]) .. "|r"
        end
        -- what can take ME there: warlocks at this stop, or (to a capital) a mage in my own zone.
        -- A mage standing at this stop opens portals FROM here - no use for getting here.
        local nearMages, nearBest = AT.MagesNearMe()
        local portalHere = s.kind == "city" and nearMages > 0 and not (nearBest and nearBest.stop == s.id)
        local taxiKnown = st.ready + st.partial > 0 or portalHere
        if portalHere then
            lines[#lines + 1] = S.Hex(S.ROLE.mage) .. L["A mage near you can portal you here"] .. "|r" .. (nearBest and nearBest.price and (" " .. GRAY .. AT.Money(nearBest.price) .. "|r") or "")
        end
        -- a mage here: say plainly what he does - he sends players who stand next to him to the capitals
        local nearMageHere = st.mages > 0 and farMages < st.mages
        if nearMageHere then
            lines[#lines + 1] = S.Hex(S.ROLE.mage) .. L["Walk to him and pick a capital below - he portals you there."] .. "|r"
        elseif st.mages > 0 then
            lines[#lines + 1] = GRAY .. L["A mage sends players standing next to him to the capitals. He cannot bring you here"]
                .. (st.ready + st.partial == 0 and (" - " .. L["for that you need a warlock."]) or ".") .. "|r"
        elseif not taxiKnown and not st.mine then
            lines[#lines + 1] = GRAY .. L["No taxi known here. The button asks every warlock in the zone."] .. "|r"
        end
        local fl = not custom and AT.FlightEstimate and AT.FlightEstimate(s)
        if fl then lines[#lines + 1] = GRAY .. AT.LF("By flight path: about %s - by taxi: a minute or two.", (AT.MinutesText(fl):gsub("~", ""))) .. "|r" end
        d.hosts:SetText(table.concat(lines, "\n"))
        d.go:SetText((taxiKnown or s.kind == "quest") and (s.kind == "city" and L["Take me"] or L["Summon me"])
            or ((st.mages > 0 and s.kind ~= "city") and L["Find a warlock"] or L["Search for a taxi"]))
        d.go:SetScript("OnClick", function() AT.StartRide(s.id) end)
        -- a mage near me at this stop: buttons for his portals (to my side's capitals), instead of "come here"
        local caps = {}
        if nearMageHere then
            for _, c in ipairs(AT.MyStops("city")) do if c.id ~= s.id then caps[#caps + 1] = c end end
        end
        for i, b in ipairs(d.portalBtns) do
            local c = caps[i]
            b:SetShown(c ~= nil)
            if c then
                b:SetText(c.name)
                b:SetScript("OnClick", function() AT.StartRide(c.id, "mage") end)
            end
        end
        d.go:SetShown(#caps == 0)
    else
        d.empty:Show(); d.body:Hide(); d:SetHeight(220)
    end
    local known = 0
    for _, h in pairs(AT.hosts) do if GetTime() - h.seen < C.HOST_STALE then known = known + 1 end end
    renderNet()
end

function AT.ShowStopOnMap(stopId)
    local s = mapStop(stopId)
    if not s then return end
    mapUI.selected = stopId
    AzerothTaxiDB.travelView = "map"   -- otherwise ShowTab("map") goes back to the list view
    local cont = continentOf(s.map)
    if cont then mapUI.cont = cont end
    AT.ShowTab("map")
    -- zoom in on it, once the map page is open and has its size
    mapUI.zoom = 2.2
    drawTiles(mapUI.cont)
    local x, y = posOn(s, mapUI.cont)
    if x then
        mapUI.ox = mapUI.maxW / 2 - x * mapUI.canvas:GetWidth()
        mapUI.oy = mapUI.maxH / 2 - y * mapUI.canvas:GetHeight()
        clampPan()
    end
    AT.Refresh()
end

local function buildMap()
    local p = newPage("map")
    local top = CreateFrame("Frame", nil, p)
    top:SetPoint("TOPLEFT"); top:SetPoint("TOPRIGHT")
    top:SetHeight(26)
    mapUI.contBtns = {}
    local x = 0
    for _, c in ipairs(CONTINENTS) do
        local b = S.Button(top, L[c.name], 140, 24, "tab")
        b:SetPoint("LEFT", x, 0)
        b.cont = c.id
        b:SetScript("OnClick", function() mapUI.cont = c.id; mapUI.zoom = 1; drawTiles(c.id); AT.Refresh() end)
        mapUI.contBtns[#mapUI.contBtns + 1] = b
        x = x + 146
    end
    -- the network strip: who is out there, live. Every number can be hovered (who) and clicked (where).
    mapUI.chips = {}
    mapUI.top = top
    AT.mapChips = mapUI.chips
    local function chip(key, icon, color, label)
        local c = CreateFrame("Button", nil, top)
        c:SetHeight(24)
        c.bg = c:CreateTexture(nil, "BACKGROUND")
        c.bg:SetAllPoints()
        c.bg:SetColorTexture(color[1], color[2], color[3], 0.10)
        c.edge = c:CreateTexture(nil, "BORDER")
        c.edge:SetPoint("BOTTOMLEFT"); c.edge:SetPoint("BOTTOMRIGHT")
        c.edge:SetHeight(2)
        c.edge:SetColorTexture(color[1], color[2], color[3], 0.75)
        if icon then
            c.icon = c:CreateTexture(nil, "ARTWORK")
            c.icon:SetSize(16, 16)
            c.icon:SetPoint("LEFT", 6, 0)
            c.icon:SetTexture(icon)
            c.icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
        else
            c.icon = S.Dot(c, 10, "ARTWORK")
            c.icon:SetPoint("LEFT", 8, 0)
            c.pulse = c:CreateTexture(nil, "BACKGROUND", nil, 1)
            c.pulse:SetSize(20, 20)
            c.pulse:SetPoint("CENTER", c.icon, "CENTER")
            c.pulse:SetTexture(S.DOT)
            c.pulseAnim = S.Pulse(c.pulse, 0.05, 0.7)
        end
        c.num = S.Text(c, "GameFontNormal", "0", { 1, 1, 1 })
        c.num:SetPoint("LEFT", c.icon, "RIGHT", 5, 0)
        c.label = S.Text(c, "GameFontHighlightSmall", label, { color[1] * 0.6 + 0.4, color[2] * 0.6 + 0.4, color[3] * 0.6 + 0.4 })
        c.label:SetPoint("LEFT", c.num, "RIGHT", 4, 0)
        c:SetScript("OnLeave", function() GameTooltip:Hide() end)
        c:SetScript("OnEnter", function(self) if self.tip then self.tip(self) end end)
        c:SetScript("OnClick", function(self) if self.go then self.go() end end)
        c.fit = function(self)
            local w = 6 + (self.icon:GetWidth() or 16) + 5 + (tonumber(self.num:GetStringWidth()) or 12) + 4 + (tonumber(self.label:GetStringWidth()) or 40) + 10
            self:SetWidth(w)
        end
        mapUI.chips[key] = c
        return c
    end
    -- the network status: a green button in the header, next to Refresh, on every tab
    local live = S.Button(win.hrefresh:GetParent(), L["Network status"], 136, 22)
    live:SetPoint("RIGHT", win.hrefresh, "LEFT", -6, 0)
    live:SetFrameLevel(win:GetFrameLevel() + 40)
    live:SetStyle("active")
    live.icon = S.Dot(live, 8, "OVERLAY")
    live.icon:SetPoint("LEFT", 8, 0)
    live.pulse = live:CreateTexture(nil, "OVERLAY", nil, -1)
    live.pulse:SetSize(16, 16)
    live.pulse:SetPoint("CENTER", live.icon, "CENTER")
    live.pulse:SetTexture(S.DOT)
    live.pulseAnim = S.Pulse(live.pulse, 0.05, 0.7)
    mapUI.chips.live = live
    chip("W", "Interface\\AddOns\\AzerothTaxi\\Media\\host_warlock", S.ROLE.warlock, L["warlocks"])
    chip("M", "Interface\\AddOns\\AzerothTaxi\\Media\\host_mage", S.ROLE.mage, L["mages"])
    chip("H", "Interface\\AddOns\\AzerothTaxi\\Media\\tab_help", S.ROLE.helper, L["helpers"])
    chip("T", "Interface\\Icons\\INV_Misc_Map02", S.ROLE.passenger, L["travellers online"])
    chip("want", "Interface\\Icons\\INV_Misc_PocketWatch_01", { 1, 0.55, 0.15 }, L["ride requests (1 h)"])
    chip("done", "Interface\\Icons\\INV_Misc_Coin_01", { 0.4, 1, 0.27 }, L["rides done (24 h)"])
    mapUI.chipOrder = { "W", "M", "H", "T", "want", "done" }
    mapUI.chipX = x + 8
    -- one small tile on the bar; hovering it opens the full status of every role below it
    local drop = S.Panel(UIParent, { 0.035, 0.035, 0.055, 0.96 }, { 0.60, 0.50, 0.30 })
    drop:SetFrameStrata("TOOLTIP")
    drop:SetWidth(214)
    drop:Hide()
    mapUI.drop = drop
    local dt = S.Text(drop, "GameFontNormal", L["Network status"], S.GOLD)
    dt:SetPoint("TOPLEFT", 10, -8)
    -- where these numbers are counted: your faction, your realm (server type) and region
    mapUI.scope = S.Text(drop, "GameFontNormalSmall", "", S.TEXT)
    mapUI.scope:SetPoint("TOPLEFT", 10, -26)
    mapUI.scope:SetWidth(194); mapUI.scope:SetJustifyH("LEFT")
    mapUI.scopeHit = CreateFrame("Frame", nil, drop)
    mapUI.scopeHit:SetAllPoints(mapUI.scope)
    mapUI.scopeHit:SetScript("OnEnter", function(self)
        local fac, realm, region = AT.Scope()
        S.TipOwner(self, "ANCHOR_RIGHT")
        S.TipTitle(L["Your side of the network"], (fac or "?") .. " - " .. (realm or "?") .. (region and (" (" .. region .. ")") or ""))
        GameTooltip:AddLine(AT.LF("Every number here counts only players you can ride with: the same faction, on the same realm (%s)%s.", realm or "?", region and (", " .. region) or ""), 1, 1, 1, true)
        GameTooltip:AddLine(L["Players of the other faction or of another realm (Normal, PvP, Roleplay) share the hidden channel but cannot summon or port you, so they are left out."], 0.75, 0.75, 0.75, true)
        GameTooltip:Show()
    end)
    mapUI.scopeHit:SetScript("OnLeave", function() GameTooltip:Hide() end)
    for _, k in ipairs(mapUI.chipOrder) do mapUI.chips[k]:SetParent(drop) end
    local function openDrop()
        drop:ClearAllPoints()
        drop:SetPoint("TOPRIGHT", live, "BOTTOMRIGHT", 0, -2)
        drop:Show()
    end
    live:HookScript("OnEnter", openDrop)
    local away = 0
    local function over(f)
        local ok, r = pcall(f.IsMouseOver, f)
        return ok and r
    end
    drop:SetScript("OnUpdate", function(self, el)
        if over(self) or over(live) then away = 0; return end
        away = away + (el or 0)
        if away > 0.25 then self:Hide(); away = 0 end
    end)
    drop:SetScript("OnHide", function() away = 0 end)
    mapUI.age = S.Text(drop, "GameFontDisableSmall", "", S.GRAY)
    local q = CreateFrame("Button", nil, drop)
    q:SetSize(22, 22)
    q.t = S.Text(q, "GameFontNormal", "(?)", S.GOLD)
    q.t:SetPoint("CENTER")
    mapUI.help = q
    q:SetScript("OnEnter", function(self)
        S.TipOwner(self, "ANCHOR_RIGHT")
        S.TipTitle(L["How the network works"])
        S.TipHead(L["Finding taxis"])
        S.TipRow(L["Everyone with Azeroth Taxi is in a hidden addon channel, joined about 20 s after logging in."], nil, nil, S.GOLD)
        S.TipRow(L["Refresh asks who is there; opening the map does it too (every 2 min). Answers arrive within seconds."], nil, nil, S.GOLD)
        S.TipRow(L["Taxis also announce themselves when they switch on, move or change price."], nil, nil, S.GOLD)
        S.TipHead(L["What the numbers mean"])
        S.TipRow(L["Warlocks, mages, helpers: players who sent their status in the last 5 minutes."], nil, nil, S.ROLE.warlock)
        S.TipRow(L["Travellers online: players with the addon, not hosting, who answered a check in the last 10 minutes."], nil, nil, S.ROLE.passenger)
        S.TipRow(L["Ride requests (1 h): searches that found no taxi in the last hour. One player searching two places counts twice."], nil, nil, { 1, 0.55, 0.15 })
        S.TipRow(L["With over 60 players online only a part answers, to keep the channel quiet. Numbers are then estimated and marked ~."], nil, nil, S.GRAY)
        S.TipHead(L["Limits of the game"])
        S.TipRow(L["Only your own faction and realm (shown under the title): the hidden channel reaches other realms, rides do not, so they are left out."], nil, nil, S.GRAY)
        S.TipRow(L["Addons may send about one message a second, so answers trickle in."], nil, nil, S.GRAY)
        S.TipRow(L["/who shows at most 50 players and works once every 2 seconds."], nil, nil, S.GRAY)
        S.TipRow(L["Drivers who are AFK, flying or in a dungeon are hidden until they are back."], nil, nil, S.GRAY)
        GameTooltip:AddLine(" ")
        S.TipHint(L["Hover a number: who it is. Click it: find them on the map."])
        GameTooltip:Show()
    end)
    q:SetScript("OnLeave", function() GameTooltip:Hide() end)

    local holder = S.Panel(p, { 0, 0, 0, 1 })
    holder:SetPoint("TOPLEFT", 0, -32)
    holder:SetPoint("BOTTOMRIGHT", p, "BOTTOMRIGHT", -240, 0)
    holder:SetClipsChildren(true)
    mapUI.holder = holder
    mapUI.maxW, mapUI.maxH = 658, 434
    holder:SetScript("OnSizeChanged", function(self, w, h)
        if not w or w < 50 then return end
        mapUI.maxW, mapUI.maxH = w - 2, h - 2
        if mapUI.cont then drawTiles(mapUI.cont); AT.Refresh() end
    end)
    mapUI.canvas = CreateFrame("Frame", nil, holder)
    mapUI.canvas:SetPoint("TOPLEFT")
    mapUI.canvas:SetSize(658, 434)
    mapUI.noMap = S.Text(holder, "GameFontHighlight", L["The game did not give the map here."], S.GRAY)
    mapUI.noMap:SetPoint("CENTER")
    mapUI.noMap:Hide()

    -- wheel: zoom at the cursor; drag: move
    holder:EnableMouse(true)
    holder:EnableMouseWheel(true)
    holder:SetScript("OnMouseWheel", function(_, d) local hx, hy = cursorInHolder(); zoomAt(d, hx, hy) end)
    holder:SetScript("OnMouseDown", function(self, btn)
        if btn ~= "LeftButton" then return end
        local hx, hy = cursorInHolder()
        if not hx then return end
        local sx, sy, ox, oy = hx, hy, mapUI.ox, mapUI.oy
        self:SetScript("OnUpdate", function()
            local cx, cy = cursorInHolder()
            if not cx then return end
            mapUI.ox, mapUI.oy = ox + (cx - sx), oy + (cy - sy)
            clampPan()
        end)
    end)
    holder:SetScript("OnMouseUp", function(self) self:SetScript("OnUpdate", nil); AT.Refresh() end)
    holder:SetScript("OnHide", function(self) self:SetScript("OnUpdate", nil) end)

    -- zoom buttons, top right of the map
    local zb = CreateFrame("Frame", nil, holder)
    zb:SetSize(96, 26)
    zb:SetPoint("TOPRIGHT", -8, -8)
    zb:SetFrameLevel(mapUI.canvas:GetFrameLevel() + 20)
    local zbg = zb:CreateTexture(nil, "BACKGROUND")
    zbg:SetAllPoints()
    zbg:SetColorTexture(0.05, 0.04, 0.03, 0.88)
    S.Border(zb, S.BORDER)
    local minus = S.Button(zb, "-", 26, 22)
    minus:SetPoint("LEFT", 2, 0)
    minus:SetScript("OnClick", function() zoomAt(-1) end)
    mapUI.zoomText = S.Text(zb, "GameFontHighlightSmall", "100%", S.TEXT)
    mapUI.zoomText:SetPoint("CENTER")
    local plus = S.Button(zb, "+", 26, 22)
    plus:SetPoint("RIGHT", -2, 0)
    plus:SetScript("OnClick", function() zoomAt(1) end)

    -- arrows on the map edge: Kalimdor -> Eastern Kingdoms on the right, back on the left
    local function contArrow(dir, target, name)
        local b = CreateFrame("Button", nil, holder)
        b:SetSize(34, 34)
        b:SetFrameLevel(mapUI.canvas:GetFrameLevel() + 20)
        local bg = b:CreateTexture(nil, "BACKGROUND")
        bg:SetPoint("TOPLEFT", -3, 3); bg:SetPoint("BOTTOMRIGHT", 3, -3)
        bg:SetColorTexture(0.05, 0.04, 0.03, 0.75)
        S.Border(b, S.BORDER)
        local pg = dir == "right" and "NextPage" or "PrevPage"
        b:SetNormalTexture("Interface\\Buttons\\UI-SpellbookIcon-" .. pg .. "-Up")
        b:SetPushedTexture("Interface\\Buttons\\UI-SpellbookIcon-" .. pg .. "-Down")
        b:SetHighlightTexture("Interface\\Buttons\\UI-Common-MouseHilight", "ADD")
        b:SetPoint(dir == "right" and "RIGHT" or "LEFT", dir == "right" and -10 or 10, 0)
        b:SetScript("OnClick", function()
            mapUI.cont = target; mapUI.zoom = 1; drawTiles(target); AT.Refresh()
            PlaySound(SOUNDKIT and SOUNDKIT.IG_ABILITY_PAGE_TURN or 836)
        end)
        b:SetScript("OnEnter", function(self)
            S.TipOwner(self, dir == "right" and "ANCHOR_LEFT" or "ANCHOR_RIGHT")
            GameTooltip:AddLine(L[name], 1, 0.82, 0)
            GameTooltip:AddLine(L["Show the other continent."], 1, 1, 1)
            GameTooltip:Show()
        end)
        b:SetScript("OnLeave", GameTooltip_Hide)
        b:Hide()
        return b
    end
    mapUI.nextCont = contArrow("right", 1415, "Eastern Kingdoms")
    mapUI.prevCont = contArrow("left", 1414, "Kalimdor")

    -- the legend, on the map in a frame
    local lg = CreateFrame("Frame", nil, holder)
    lg:SetSize(222, 187)
    lg:SetPoint("BOTTOMLEFT", 8, 8)
    lg:SetFrameLevel(mapUI.canvas:GetFrameLevel() + 20)
    local lbg = lg:CreateTexture(nil, "BACKGROUND")
    lbg:SetAllPoints()
    lbg:SetColorTexture(0.05, 0.04, 0.03, 0.88)
    S.Border(lg, S.BORDER)
    local lt = S.Text(lg, "GameFontNormal", L["Legend"], S.GOLD)
    lt:SetPoint("TOPLEFT", 10, -7)
    local ly = -26
    for _, e in ipairs({ { "ready", "Warlock, ready (2 helpers)" }, { "partial", "Warlock, needs helpers" },
                         { "mage", "Mage: portals to capitals" }, 
                         { "none", "Nobody known" }, { "demand", "Travellers waiting: few - most" }, { "helpwanted", "Warlock looks for helpers" }, { "me", "You are here" } }) do
        local dot
        if e[1] == "helpwanted" then
            dot = S.Dot(lg, 11)
            dot:SetPoint("TOPLEFT", 12, ly)
            dot:SetStatus("helpers")
        elseif e[1] == "me" then
            dot = lg:CreateTexture(nil, "ARTWORK")
            dot:SetSize(14, 14)
            dot:SetTexture("Interface\\Minimap\\MinimapArrow")
            dot:SetPoint("TOPLEFT", 10, ly + 2)
        elseif e[1] == "demand" then
            -- three steps of demand: waiting, more than usual, most wanted
            local prev
            for k = 1, 3 do
                local t = lg:CreateTexture(nil, "ARTWORK")
                t:SetSize(7, 7)
                t:SetTexture(S.DOT)
                local hc = AT.HEAT_COLORS[k]
                t:SetVertexColor(hc[1], hc[2], hc[3])
                if prev then t:SetPoint("LEFT", prev, "RIGHT", 0, 0) else t:SetPoint("TOPLEFT", 8, ly - 2) end
                prev = t
            end
            dot = prev
        else
            dot = S.Dot(lg, 11)
            dot:SetPoint("TOPLEFT", 12, ly)
            dot:SetStatus(e[1])
        end
        local fs = S.Text(lg, "GameFontHighlightSmall", L[e[2]], S.TEXT)
        fs:SetPoint("LEFT", dot, "RIGHT", 7, 0)
        if e[1] == "demand" then fs:ClearAllPoints(); fs:SetPoint("LEFT", lg, "TOPLEFT", 30, ly - 5.5) end
        ly = ly - 17
    end
    -- rows that are also switches: a click shows or hides those pins on the map (saved; Options > General too)
    mapUI.legendToggles = {}
    local function toggleRow(key, text, tipTitle, tipText, makeMark)
        local b = CreateFrame("Button", nil, lg)
        b:SetPoint("TOPLEFT", 4, ly + 2.5)
        b:SetSize(214, 16)
        local hl = b:CreateTexture(nil, "HIGHLIGHT")
        hl:SetAllPoints()
        hl:SetColorTexture(1, 0.82, 0.2, 0.12)
        makeMark(b)
        local fs = S.Text(b, "GameFontHighlightSmall", L[text], S.TEXT)
        fs:SetPoint("LEFT", 26, 0)
        local state = S.Text(b, "GameFontDisableSmall", "", S.GRAY)
        state:SetPoint("RIGHT", -4, 0)
        function b.paint()
            local off = AzerothTaxiDB and AzerothTaxiDB[key] and true or false
            b:SetAlpha(off and 0.45 or 1)
            state:SetText(off and L["hidden"] or "")
        end
        b:SetScript("OnClick", function()
            AzerothTaxiDB[key] = not AzerothTaxiDB[key]
            b.paint()
            AT.Refresh()
        end)
        b:SetScript("OnEnter", function(self)
            S.TipOwner(self, "ANCHOR_RIGHT")
            S.TipTitle(L[tipTitle])
            S.TipText(L[tipText])
            GameTooltip:AddLine(" ")
            S.TipHint(AzerothTaxiDB[key] and L["Click: show them on the map"] or L["Click: hide them on the map"])
            GameTooltip:Show()
        end)
        b:SetScript("OnLeave", GameTooltip_Hide)
        b.paint()
        mapUI.legendToggles[#mapUI.legendToggles + 1] = b
        ly = ly - 17
    end
    toggleRow("bagStopsOff", "Sleeping Bag quest", "Cozy Sleeping Bag quest",
        "Five places of the quest chain (level 14+), on both continents. Warlocks can host there like at a dungeon.",
        function(b)
            local dot = S.Dot(b, 7)
            dot:SetPoint("LEFT", 10, 0)
            dot:SetStatus("quest")
        end)
    toggleRow("bgPinsOff", "Battlegrounds", "Battlegrounds",
        "The entrances of your side. A player at a battlemaster queues you with Join as Group: click the pin, then Queue me.",
        function(b)
            local edge = b:CreateTexture(nil, "ARTWORK", nil, 1)
            edge:SetTexture(S.DOT)
            edge:SetVertexColor(0, 0, 0, 0.9)
            edge:SetSize(14, 14)
            edge:SetPoint("LEFT", 6.5, 0)
            local t = b:CreateTexture(nil, "ARTWORK", nil, 2)
            t:SetSize(12, 12)
            t:SetPoint("CENTER", edge, "CENTER")
            t:SetTexture("Interface\\Icons\\INV_Misc_Rune_07")
            t:SetTexCoord(0.08, 0.92, 0.08, 0.92)
            S.RoundMask(b, t)
        end)
    local hint = S.Text(holder, "GameFontDisableSmall", L["Wheel: zoom   Drag: move"])
    hint:SetPoint("BOTTOMRIGHT", -10, 8)

    -- right: the selected stop (compact) and the stops in view
    local right = S.Panel(p, S.BG2)
    right:SetPoint("TOPLEFT", holder, "TOPRIGHT", 8, 0)
    right:SetPoint("BOTTOMRIGHT")
    local d = CreateFrame("Frame", nil, right)
    d:SetPoint("TOPLEFT"); d:SetPoint("TOPRIGHT")
    d:SetHeight(220)
    mapUI.detail = d
    d.empty = S.Text(d, "GameFontHighlightSmall", L["Click a pin or a stop below for details. Double-click a pin to go."], S.GRAY)
    d.empty:SetPoint("TOPLEFT", 10, -10)
    d.empty:SetWidth(210)
    d.empty:SetJustifyH("LEFT")
    d.body = CreateFrame("Frame", nil, d)
    d.body:SetAllPoints()
    d.art = d.body:CreateTexture(nil, "ARTWORK")
    d.art:SetPoint("TOPLEFT", 8, -8)
    d.art:SetPoint("TOPRIGHT", -8, -8)
    d.art:SetHeight(64)
    -- a battleground: the faction emblem over its art, like the game's "battleground is ready" window
    d.emblem = d.body:CreateTexture(nil, "OVERLAY")
    d.emblem:SetSize(34, 34)
    d.emblem:SetPoint("TOPRIGHT", d.art, "TOPRIGHT", 2, 2)
    d.emblem:Hide()
    d.thumb = S.MapThumb(d.body, 210, 64)
    d.thumb:SetPoint("TOPLEFT", 8, -8)
    d.name = S.Text(d.body, "GameFontNormal", "", S.GOLD)
    d.name:SetPoint("TOPLEFT", d.art, "BOTTOMLEFT", 2, -5)
    d.name:SetWidth(210)
    d.name:SetJustifyH("LEFT")
    d.info = S.Text(d.body, "GameFontHighlightSmall", "", S.HEAD)
    d.info:SetPoint("TOPLEFT", d.name, "BOTTOMLEFT", 0, -2)
    d.hosts = S.Text(d.body, "GameFontHighlightSmall", "", S.TEXT)
    d.hosts:SetPoint("TOPLEFT", d.info, "BOTTOMLEFT", 0, -4)
    d.hosts:SetWidth(210)
    d.hosts:SetJustifyH("LEFT")
    d.hosts:SetSpacing(2)
    d.hosts:SetMaxLines(6)
    d.go = S.Button(d.body, L["Summon me"], 196, 28)
    d.go:SetPoint("BOTTOM", 0, 6)
    d.go:SetStyle("active")   -- the main action: green and larger, like "Become a helper"
    if d.go.label and d.go.label.SetFontObject then d.go.label:SetFontObject("GameFontNormalLarge") end
    d.invite = S.Button(d.body, L["Invite to the addon"], 150, 18)
    d.invite:SetPoint("BOTTOM", 0, 6)
    d.invite:Tip(L["Invite to the addon"], L["Puts a friendly whisper about Azeroth Taxi in your chat box for one warlock or mage here who does not have it. You read it and press Enter yourself. One at a time; nobody gets it twice."])
    -- the label counts down to the next invitation; the button waits greyed out until then
    d.invite.tick = function()
        local w = AT.InviteWait and AT.InviteWait() or 0
        if w > 0 then
            d.invite:SetText(AT.LF("Next invite in %s s", math.ceil(w)))
            d.invite:SetEnabled(false)
        else
            if (d.invite.n or 0) == 0 then d.invite:Hide(); return end
            d.invite:SetText(AT.LF("Invite to the addon (%s)", d.invite.n))
            d.invite:SetEnabled(true)
        end
    end
    local since = 0
    d.invite:SetScript("OnUpdate", function(_, el)
        since = since + el
        if since < 0.25 then return end
        since = 0
        d.invite.tick()
    end)
    d.invite:Hide()
    d.req = S.Button(d.body, L["Request a ride - your price"], 196, 18)
    d.req:SetPoint("BOTTOM", 0, 6)
    d.req:Tip(L["Request a ride"], L["Name where you go and what you pay. Warlocks and mages on call for that zone get it and answer with a click - also when nobody stands there now."])
    d.req:Hide()
    d.portalBtns = {}
    for i = 1, 3 do
        local b = S.Button(d.body, "", 70, 22)
        b:SetPoint("BOTTOMLEFT", 8 + (i - 1) * 72, 6)
        b:Tip(L["Portal to a capital"], L["Asks the mage near you for a portal there. Stand next to him."])
        b:Hide()
        d.portalBtns[i] = b
    end
    d.pin = S.Button(d.body, L["Map pin"], 70, 28)
    d.pin:SetPoint("LEFT", d.go, "RIGHT", 4, 0)
    d.pin:Tip(L["Pin on map"], L["Puts a pin on your world map (M) where this host stands, and writes the coordinates in chat. Handy to walk to a mage, or to a warlock you help."])
    local sep = right:CreateTexture(nil, "ARTWORK")
    sep:SetPoint("TOPLEFT", d, "BOTTOMLEFT", 8, 0)
    sep:SetPoint("TOPRIGHT", d, "BOTTOMRIGHT", -8, 0)
    sep:SetHeight(1)
    sep:SetColorTexture(S.BORDER[1], S.BORDER[2], S.BORDER[3], 0.8)

    local list = CreateFrame("Frame", nil, right)
    list:SetPoint("TOPLEFT", d, "BOTTOMLEFT", 0, -4)
    list:SetPoint("BOTTOMRIGHT")
    mapUI.list = list
    list.title = S.Text(list, "GameFontNormal", L["In view"], S.GOLD)
    list.title:SetPoint("TOPLEFT", 10, -4)
    local lh = S.Text(list, "GameFontDisableSmall", L["zoom in: fewer, out: more"])
    lh:SetPoint("TOPRIGHT", -8, -6)
    list.rows = {}
    for i = 1, 22 do
        local row = CreateFrame("Button", nil, list)
        row:SetHeight(30)
        row:SetPoint("TOPLEFT", 4, -22 - (i - 1) * 31)
        row:SetPoint("RIGHT", list, "RIGHT", -4, 0)
        local bg = row:CreateTexture(nil, "BACKGROUND")
        bg:SetAllPoints()
        bg:SetColorTexture(unpack(i % 2 == 0 and S.ROW or S.ROW2))
        row.sel = row:CreateTexture(nil, "BORDER")
        row.sel:SetAllPoints()
        row.sel:SetColorTexture(0.9, 0.66, 0.22, 0.15)
        local hl = row:CreateTexture(nil, "HIGHLIGHT")
        hl:SetAllPoints()
        hl:SetColorTexture(0.9, 0.66, 0.22, 0.08)
        row.dot = S.Dot(row, 10)
        row.dot:SetPoint("LEFT", 6, 0)
        row.name = S.Text(row, "GameFontNormalSmall", "")
        row.name:SetPoint("TOPLEFT", 22, -3)
        row.name:SetPoint("RIGHT", row, "RIGHT", -4, 0)
        row.name:SetJustifyH("LEFT")
        row.name:SetWordWrap(false)
        row.info = S.Text(row, "GameFontHighlightSmall", "", S.TEXT)
        row.info:SetPoint("TOPLEFT", row.name, "BOTTOMLEFT", 0, -1)
        row.info:SetPoint("RIGHT", row, "RIGHT", -4, 0)
        row.info:SetJustifyH("LEFT")
        row.info:SetWordWrap(false)
        row:RegisterForClicks("LeftButtonUp", "RightButtonUp")
        row:SetScript("OnClick", function(self, button)
            if not self.stop then return end
            if button == "RightButton" then if self.stop.kind ~= "bg" then whisperTo(whisperTarget(AT.StopStatus(self.stop.id))) end; return end
            mapUI.selected = self.stop.id; AT.Refresh()
        end)
        row:SetScript("OnDoubleClick", function(self) AT.MarkClick(); if self.stop then AT.StartRide(self.stop.id) end end)
        list.rows[i] = row
    end
    list:EnableMouseWheel(true)
    list:SetScript("OnMouseWheel", function(_, dl) list.offset = (list.offset or 0) - dl * 2; AT.Refresh() end)

    p.OnOpen = function()
        if not mapUI.cont then
            local mine = continentOf(AT.ZoneMap and AT.ZoneMap())
            mapUI.cont = (mine == 1414 or mine == 1415) and mine or 1414
        end
        drawTiles(mapUI.cont)
        if not AT.askedAt or GetTime() - AT.askedAt > 120 then
            AT.AskStatus(); AT.askedAt = GetTime()
        end
        renderMap()
    end
end

-- ===========================================================================
-- Host a taxi (warlocks and mages), Help & earn (everyone), Ratings

local taxi, helpUI, rateUI = {}, {}, {}
local READY, NOTREADY, WAITING = "Interface\\RaidFrame\\ReadyCheck-Ready", "Interface\\RaidFrame\\ReadyCheck-NotReady", "Interface\\RaidFrame\\ReadyCheck-Waiting"

local function checkRow(parent, y, w)
    local r = CreateFrame("Frame", nil, parent)
    r:SetPoint("TOPLEFT", 14, y)
    r:SetSize(w, 34)
    r.bg = r:CreateTexture(nil, "BACKGROUND")
    r.bg:SetAllPoints()
    r.edge = r:CreateTexture(nil, "ARTWORK")
    r.edge:SetPoint("TOPLEFT"); r.edge:SetPoint("BOTTOMLEFT")
    r.edge:SetWidth(3)
    r.icon = r:CreateTexture(nil, "ARTWORK")
    r.icon:SetSize(22, 22)
    r.icon:SetPoint("LEFT", 10, 0)
    r.title = S.Text(r, "GameFontNormal", "", S.GOLD)
    r.title:SetPoint("TOPLEFT", 40, -4)
    r.detail = S.Text(r, "GameFontHighlightSmall", "", S.TEXT)
    r.detail:SetPoint("TOPLEFT", r.title, "BOTTOMLEFT", 0, -2)
    r.detail:SetPoint("RIGHT", r, "RIGHT", -8, 0)
    r.detail:SetJustifyH("LEFT")
    r.detail:SetWordWrap(false)
    function r:Set(state, title, detail)
        self.ok = state
        self.icon:SetTexture(state == true and READY or (state == "wait" and WAITING or NOTREADY))
        local c = state == true and { 0.25, 0.85, 0.25 } or (state == "wait" and { 1, 0.75, 0.1 } or { 0.9, 0.2, 0.2 })
        self.bg:SetColorTexture(c[1] * 0.18, c[2] * 0.18, c[3] * 0.18, 0.9)
        self.edge:SetColorTexture(c[1], c[2], c[3], 1)
        self.title:SetText(title or "")
        self.detail:SetText(detail or "")
    end
    return r
end

local function buildTaxi()
    local p = newPage("taxi")

    local host = card(p, nil, 0, 0, 10, 300, S.ROLE.warlock)
    host:SetPoint("TOPRIGHT", 0, 0)
    taxi.host = host
    local hIcon = S.Round(host, 46, "Interface\\TargetingFrame\\UI-Classes-Circles",
        CLASS_ICON_TCOORDS and CLASS_ICON_TCOORDS.WARLOCK or { 0.75, 1, 0.25, 0.5 })
    hIcon:SetPoint("TOPLEFT", 12, -8)
    taxi.hIcon = hIcon
    taxi.ht = S.Text(host, "GameFontNormalHuge", L["Host a summon"], S.ROLE.warlock)
    taxi.ht:SetPoint("TOPLEFT", hIcon, "TOPRIGHT", 10, -4)
    taxi.hs = S.Text(host, "GameFontHighlightSmall", "", S.GRAY)
    taxi.hs:SetPoint("TOPLEFT", taxi.ht, "BOTTOMLEFT", 0, -3)

    -- the state, large, top right: HOSTING / NOT HOSTING
    -- the state as a button, like Network status: green with a light when you host, red when not; a click switches
    taxi.pill = S.Button(host, "", 190, 30)
    taxi.pill:SetPoint("TOPRIGHT", -14, -12)
    taxi.pillDot = S.Dot(taxi.pill, 10, "OVERLAY")
    taxi.pillDot:SetPoint("LEFT", 12, 0)
    taxi.pill:SetScript("OnClick", function() AT.SetTaxi(not AzerothTaxiDB.taxiOn) end)
    taxi.state = taxi.pill.label

    -- left: the checklist
    taxi.rows = {}
    for i = 1, 6 do taxi.rows[i] = checkRow(host, -66 - (i - 1) * 37, 440) end

    -- right: name, price, buttons
    local rx = 474
    local function label(text, y)
        local fs = S.Text(host, "GameFontNormal", text, S.HEAD)
        fs:SetPoint("TOPLEFT", rx, y)
        return fs
    end
    taxi.nameLabel = label(L["Stop name"], -66)
    taxi.nameBox = CreateFrame("EditBox", nil, host, "InputBoxTemplate")
    taxi.nameBox:SetSize(250, 22)
    taxi.nameBox:SetPoint("TOPLEFT", rx + 6, -84)
    taxi.nameBox:SetAutoFocus(false)
    taxi.nameBox:SetMaxLetters(40)
    taxi.nameBox:SetScript("OnEnterPressed", function(self) AT.SetCustomName(self:GetText()); self:ClearFocus() end)
    taxi.nameBox:SetScript("OnEscapePressed", function(self) self:ClearFocus(); AT.Refresh() end)
    taxi.nameBox:SetScript("OnEditFocusLost", function(self) AT.SetCustomName(self:GetText()) end)
    taxi.nameReset = S.Button(host, L["Suggest"], 80, 22)
    taxi.nameReset:SetPoint("LEFT", taxi.nameBox, "RIGHT", 6, 0)
    taxi.nameReset:Tip(L["Suggest"], L["Use the name of the nearest dungeon or city."])
    taxi.nameReset:SetScript("OnClick", function() AT.SetCustomName("") end)
    taxi.nameNote = S.Text(host, "GameFontHighlightSmall", "", S.GRAY)
    taxi.nameNote:SetPoint("TOPLEFT", rx, -110)
    taxi.nameNote:SetWidth(400)
    taxi.nameNote:SetJustifyH("LEFT")
    taxi.next = S.Button(host, L["Next stop"], 80, 22)
    taxi.next:SetPoint("LEFT", taxi.nameBox, "RIGHT", 6, 0)
    taxi.next:Tip(L["Next stop"], L["More than one stop here: pick the one you stand at."])
    taxi.next:SetScript("OnClick", AT.NextStation)

    label(L["Price"], -132)
    taxi.minus = S.Button(host, "-", 26, 24)
    taxi.minus:SetPoint("TOPLEFT", rx, -150)
    taxi.price = S.Text(host, "GameFontHighlightLarge", "")
    taxi.price:SetPoint("LEFT", taxi.minus, "RIGHT", 10, 0)
    taxi.price:SetWidth(90)
    taxi.plus = S.Button(host, "+", 26, 24)
    taxi.plus:SetPoint("LEFT", taxi.price, "RIGHT", 10, 0)
    taxi.keep = S.Text(host, "GameFontHighlightSmall", "", S.TEXT)
    taxi.keep:SetPoint("LEFT", taxi.plus, "RIGHT", 12, 0)
    taxi.keep:SetWidth(220)
    taxi.keep:SetJustifyH("LEFT")
    local function step(sign)
        local d = sign * (IsShiftKeyDown() and 100 or C.PRICE_STEP)
        if AT.HostKind() == "mage" then AT.SetPortalPrice(AT.MyPortalPrice() + d) else AT.SetPrice(AT.MyPrice() + d) end
    end
    taxi.minus:SetScript("OnClick", function() step(-1) end)
    taxi.plus:SetScript("OnClick", function() step(1) end)
    taxi.minus:Tip(L["Price"], L["Click: 5s. Shift-click: 1s."])
    taxi.plus:Tip(L["Price"], L["Click: 5s. Shift-click: 1s."])
    taxi.noReagent = CreateFrame("CheckButton", nil, host, "UICheckButtonTemplate")
    taxi.noReagent:SetSize(22, 22)
    taxi.noReagent:SetPoint("TOPLEFT", rx - 2, -198)
    -- the suggested price, from what other taxis ask; and a word for free rides
    -- one click sets the suggested price (or free) at once - no second step to confirm
    taxi.suggest = S.Button(host, "", 170, 20)
    taxi.suggest:SetPoint("TOPLEFT", rx, -180)
    taxi.free = S.Button(host, L["Free"], 50, 20)
    taxi.free:SetPoint("LEFT", taxi.suggest, "RIGHT", 6, 0)
    taxi.free:Tip(L["Free summons"], L["You set the price - any price, or free. Free rides help new players and low levels, and every free ride brings Azeroth Taxi to more players: more taxis for everyone. You still earn stars and rank."])
    taxi.free:SetScript("OnClick", function() if AT.HostKind() == "mage" then AT.SetPortalPrice(0) else AT.SetPrice(0) end end)
    local nrl = S.Text(taxi.noReagent, "GameFontHighlightSmall", L["I have Reagent Economy (no runes)"], S.TEXT)
    nrl:SetPoint("LEFT", taxi.noReagent, "RIGHT", 2, 0)
    taxi.noReagent:SetScript("OnClick", function(self) AzerothTaxiDB.noReagent = self:GetChecked() and true or false; AT.Refresh() end)

    taxi.findHelpers = S.Button(host, L["Find helpers"], 150, 28)
    taxi.findHelpers:SetPoint("TOPLEFT", rx, -226)
    taxi.findHelpers.tipTitle = nil   -- its own, richer tooltip below
    taxi.findHelpers:HookScript("OnEnter", function(self)
        S.TipOwner(self, "ANCHOR_RIGHT")
        S.TipTitle(L["Find helpers"], L["A summon needs you and two helpers"])
        S.TipHead(L["What happens when you click"])
        S.TipRow(L["Every player with Azeroth Taxi in this zone gets your request."], nil, nil, S.ROLE.helper)
        S.TipRow(L["Helpers say yes or no. Those who say yes join your group and walk to you."], nil, nil, S.ROLE.helper)
        S.TipRow(L["A turquoise ring marks your stop on everyone's map for 5 minutes."], nil, nil, S.ROLE.helper)
        S.TipRow(L["A /who search in your zone finds players you did not know yet."], nil, nil, S.ROLE.helper)
        S.TipHead(L["Then"])
        S.TipRow(L["When two helpers stand next to you, the line \"Two helpers near you\" turns green."], nil, nil, S.ROLE.fel)
        S.TipText(L["You can ask again after 30 seconds."], S.GRAY)
        GameTooltip:Show()
    end)
    taxi.findHelpers:SetScript("OnClick", function() AT.CallHelpers(true) end)
    -- an extra for players without the addon: one whisper to one player per click (Find helpers stays as it is)
    taxi.askNearby = S.Button(host, L["Ask a player nearby"], 150, 28)
    taxi.askNearby:SetPoint("LEFT", taxi.findHelpers, "RIGHT", 8, 0)
    taxi.askNearby:SetScript("OnClick", function() AT.AskNearby() end)
    taxi.askNearby:Tip(L["Ask a player nearby"], L["For players without Azeroth Taxi. Each click whispers one friendly player near you (or in your zone) once, offering a share of the fare. Find helpers still asks everyone with the addon."])
    taxi.go = S.Button(host, L["Start hosting"], 200, 34, "primary")
    taxi.go:SetPoint("BOTTOMRIGHT", -16, 26)
    taxi.go:SetScript("OnClick", function() AT.SetTaxi(not AzerothTaxiDB.taxiOn) end)
    taxi.goNote = S.Text(host, "GameFontHighlightSmall", "", S.GRAY)
    taxi.goNote:SetPoint("TOP", taxi.go, "BOTTOM", 0, -3)
    -- mages: on call - park here, log out, play another character; it calls you when a traveller comes
    taxi.onCall = S.Button(host, L["Go on call"], 110, 24)
    taxi.onCall:SetPoint("RIGHT", taxi.go, "LEFT", -10, 0)
    taxi.onCall:SetScript("OnClick", function() AT.GoOnCall() end)
    taxi.onCall:Tip(L["On call"], L["Park your mage here and log out. While you play another character of this account, travellers in this zone can still take you - that character tells you to log over, and the invites go out by themselves when you log in. Your guild sees you on call; others find you once they know your other character."])

    -- test mode: host as a warlock or as a mage with any class
    taxi.testTabs = CreateFrame("Frame", nil, host)
    taxi.testTabs:SetSize(200, 22)
    taxi.testTabs:SetPoint("TOPRIGHT", taxi.pill, "BOTTOMRIGHT", 0, -4)
    local tl = S.Text(taxi.testTabs, "GameFontDisableSmall", L["Test as:"])
    tl:SetPoint("LEFT", 0, 0)
    taxi.testBtns = {}
    for i, k in ipairs({ "warlock", "mage" }) do
        local b = S.Button(taxi.testTabs, k == "warlock" and "Warlock" or "Mage", 72, 20, "tab")
        b:SetPoint("LEFT", 46 + (i - 1) * 76, 0)
        b:SetScript("OnClick", function() AT.ShowTab("addon") end)
        b:Tip(k == "warlock" and "Testing as a warlock" or "Testing as a mage", "To test the other class, use the developer tab (the gear on the right).")
        taxi.testBtns[k] = b
    end

    -- the lock for classes that cannot host: covers the page, catches the clicks
    local lock = CreateFrame("Frame", nil, p)
    lock:SetAllPoints(p)
    lock:SetFrameLevel(p:GetFrameLevel() + 40)
    lock:EnableMouse(true)
    lock:EnableMouseWheel(true)
    local shade = lock:CreateTexture(nil, "BACKGROUND")
    shade:SetAllPoints()
    shade:SetColorTexture(0.03, 0.03, 0.03, 0.72)
    local box = S.Panel(lock, S.BG, S.GOLD)
    box:SetSize(420, 130)
    box:SetPoint("CENTER", 0, 20)
    local lt = S.Text(box, "GameFontNormalLarge", L["Only for warlocks and mages"], S.GOLD)
    lt:SetPoint("TOP", 0, -16)
    local ld = S.Text(box, "GameFontHighlight", L["Hosting a taxi needs Ritual of Summoning or mage portals. Any class can still earn: help a warlock with his summons."], S.TEXT)
    ld:SetPoint("TOP", lt, "BOTTOM", 0, -8)
    ld:SetWidth(380)
    local go = S.Button(box, L["Help & earn"], 160, 26, "primary")
    go:SetPoint("BOTTOM", 0, 14)
    go:SetScript("OnClick", function() AT.ShowTab("help") end)
    lock:Hide()
    taxi.lock = lock

    -- bottom, full width: the queue and where passengers wait
    local q = card(p, nil, 0, -308, 10, 10)
    q:SetPoint("BOTTOMRIGHT")
    taxi.qTitle = S.Text(q, "GameFontNormal", L["Queue"], S.GOLD)
    taxi.qTitle:SetPoint("TOPLEFT", 12, -8)
    taxi.queue = S.Text(q, "GameFontHighlightSmall", "", S.TEXT)
    taxi.queue:SetPoint("TOPLEFT", 12, -26)
    taxi.queue:SetPoint("RIGHT", q, "CENTER", -10, 0)
    taxi.queue:SetJustifyH("LEFT")
    taxi.queue:SetJustifyV("TOP")
    taxi.queue:SetSpacing(3)
    local wt = S.Text(q, "GameFontNormal", L["Passengers waiting elsewhere"], S.STATUS.demand)
    wt:SetPoint("TOPLEFT", q, "TOP", 10, -8)
    taxi.wanted = S.Text(q, "GameFontHighlightSmall", "", S.TEXT)
    taxi.wanted:SetPoint("TOPLEFT", wt, "BOTTOMLEFT", 0, -6)
    taxi.wanted:SetPoint("RIGHT", q, "RIGHT", -12, 0)
    taxi.wanted:SetJustifyH("LEFT")
    taxi.wanted:SetSpacing(3)
end

local function renderTaxi()
    local db = AzerothTaxiDB
    local kind = AT.HostKind()
    -- other classes: the page in grey, nothing to click, and why
    taxi.lock:SetShown(kind == nil)
    local mage = kind == "mage"
    local on = db.taxiOn and kind ~= nil
    local testable = db.testMode and db.devTab and not AT.IsWarlock() and not AT.IsMage()
    taxi.testTabs:SetShown(testable)
    -- only the class you are testing as; switch class in the developer panel (/taxi dev)
    if testable then
        local cur = db.testHost or "warlock"
        for k, b in pairs(taxi.testBtns) do
            b:SetShown(k == cur)
            b:ClearAllPoints(); b:SetPoint("LEFT", 46, 0)
            b:SetStyle("on")
        end
    end
    local c = mage and S.ROLE.mage or S.ROLE.warlock
    taxi.ht:SetText(mage and L["Host portals"] or L["Host a summon"])
    taxi.ht:SetTextColor(c[1], c[2], c[3])
    taxi.hs:SetText(mage and L["Portals to the capitals for travellers near you."] or L["Summon players to a city or dungeon and earn gold."])
    local cc = CLASS_ICON_TCOORDS and CLASS_ICON_TCOORDS[mage and "MAGE" or "WARLOCK"]
    if cc then taxi.hIcon.pic:SetTexCoord(cc[1], cc[2], cc[3], cc[4]) end
    S.SetBorderColor(taxi.host, { c[1] * 0.55, c[2] * 0.55, c[3] * 0.55 })

    if taxi.pill.isOn ~= (on and true or false) then
        taxi.pill.isOn = on and true or false
        taxi.pill:SetStyle(on and "active" or "primary")
        taxi.pill:SetText(on and L["HOSTING"] or L["NOT HOSTING"])
        taxi.pill:Tip(on and L["HOSTING"] or L["NOT HOSTING"], on and L["You are on everyone's map. Click to stop."] or L["Nobody sees your taxi. Click to start (the checklist must be green)."])
    end
    taxi.pillDot:SetStatus(on and "live" or "none")

    -- the checklist
    local checks = AT.HostChecks()
    local green = 0
    for i, row in ipairs(taxi.rows) do
        local ch = checks[i]
        row:SetShown(ch ~= nil)
        if ch then
            row:Set(ch.ok, ch.title, ch.detail)
            if ch.ok == true then green = green + 1 end
        end
    end
    local ready = AT.HostReady()

    -- name of the stop (warlock), the zone (mage)
    local station, choices = AT.Station()
    local custom = station and station.kind == "custom"
    taxi.nameBox:SetShown(not mage and custom)
    taxi.nameReset:SetShown(not mage and custom)
    taxi.next:SetShown(not mage and not custom and #choices > 1)
    if mage then
        taxi.nameLabel:SetText(L["Where you are"])
        taxi.nameNote:SetText(WHITE .. (AT.str(GetRealZoneText and GetRealZoneText()) or "?") .. "|r  " .. GRAY .. L["Travellers here are sent to you."] .. "|r")
        taxi.nameNote:SetPoint("TOPLEFT", 474, -86)
    elseif custom then
        taxi.nameLabel:SetText(L["Stop name"])
        if not taxi.nameBox:HasFocus() then taxi.nameBox:SetText(station.name or "") end
        taxi.nameNote:SetText(GRAY .. L["Suggested"] .. ": " .. (station.suggest or station.name or "") .. "|r")
        taxi.nameNote:SetPoint("TOPLEFT", 474, -110)
    else
        taxi.nameLabel:SetText(L["Your stop"])
        taxi.nameNote:SetText(station and (WHITE .. station.name .. "|r") or (GRAY .. L["Stand anywhere: away from a stop you get a custom stop."] .. "|r"))
        taxi.nameNote:SetPoint("TOPLEFT", 474, -88)
    end

    -- price and what you keep
    if mage then
        local nr = AT.NoReagent()
        taxi.price:SetText(AT.Money(AT.MyPortalPrice(), "0"))
        local keep = AT.MyPortalPrice() - (nr and 0 or C.RUNE_COST)
        taxi.keep:SetText(L["You keep"] .. " " .. (keep < 0 and ("-" .. AT.Money(-keep, "0")) or AT.Money(keep, "0"))
            .. GRAY .. "  " .. L["(after the rune)"] .. "|r")
        taxi.noReagent:Show()
        taxi.noReagent:SetChecked(db.noReagent and true or false)
        taxi.findHelpers:Hide()
        taxi.askNearby:Hide()
    else
        local shard, lock, helper = AT.SplitSummon(AT.MyPrice())
        taxi.price:SetText(AT.Money(AT.MyPrice(), "0"))
        taxi.keep:SetText(L["You keep"] .. " " .. AT.Money(lock, "0") .. ", " .. L["each helper"] .. " " .. AT.Money(helper, "0"))
        taxi.noReagent:Hide()
        taxi.findHelpers:Show()
        taxi.findHelpers:SetEnabled(AT.HelperCount() < C.HELPERS)
        taxi.askNearby:Show()
        taxi.askNearby:SetEnabled(AT.AskNearbyAvailable and AT.AskNearbyAvailable() or false)
    end

    -- suggested price
    local sp, sn, sfree = AT.SuggestPrice(mage and "M" or "W")
    taxi.suggest:SetText(L["Use suggested"] .. ": " .. (sp == 0 and L["free"] or AT.Money(sp, "0")))
    taxi.suggest:SetScript("OnClick", function() if mage then AT.SetPortalPrice(sp) else AT.SetPrice(sp) end end)
    taxi.suggest:SetEnabled(sp ~= (mage and AT.MyPortalPrice() or AT.MyPrice()))
    taxi.suggest:Tip(L["Suggested price"], sn >= 3
        and (L["The middle price of"] .. " " .. sn .. " " .. L["taxis seen in the last 14 days"] .. (sfree > 0 and (", " .. sfree .. " " .. L["of them free"]) or "") .. ".")
        or L["The default price: not enough taxis seen yet."])
    local cur = mage and AT.MyPortalPrice() or AT.MyPrice()
    taxi.free:Show()
    taxi.free:SetEnabled(cur > 0)

    taxi.onCall:SetShown(mage and not on)
    taxi.onCall:SetText(AT.OnCallMine and AT.OnCallMine() and L["On call: off"] or L["Go on call"])
    -- start only when every line is green
    taxi.go:SetText(on and (mage and L["Stop portals"] or L["Stop hosting"]) or (mage and L["Start portals"] or L["Start hosting"]))
    taxi.go:SetEnabled(on or ready)
    if on then
        taxi.goNote:SetText(GRAY .. L["You are on everyone's map."] .. "|r")
    elseif ready then
        taxi.goNote:SetText(FEL .. L["All green - you can start."] .. "|r")
    else
        taxi.goNote:SetText("|cffff6060" .. green .. "/" .. #checks .. " " .. L["green - finish the list first"] .. "|r")
    end

    -- queue
    local lines = {}
    if #AT.host.queue == 0 then lines[1] = GRAY .. (mage and L["No travellers yet."] or L["No passengers yet."]) .. "|r" end
    for i, e in ipairs(AT.host.queue) do
        if i > 8 then lines[#lines + 1] = GRAY .. "+" .. (#AT.host.queue - 8) .. " " .. L["more"] .. "|r"; break end
        local st
        if mage then
            st = e.ported and (FEL .. L["through the portal"] .. "|r") or (e.paid and (FEL .. L["paid - open the portal"] .. "|r")
                or (e.arrived and L["here, paying"] or (e.inGroup and L["walking to you"] or (GRAY .. L["invited"] .. "|r"))))
            local dest = AT.GetStop(e.stop)
            st = GRAY .. L["to"] .. " " .. (dest and dest.name or "?") .. "|r - " .. st
        else
            st = e.arrived and (FEL .. L["summoned, paying"] .. "|r") or (e.inGroup and L["in group"] or (GRAY .. L["invited"] .. "|r"))
            st = st .. GRAY .. (e.from and (" - " .. L["from"] .. " " .. e.from) or "") .. "|r"
        end
        lines[#lines + 1] = i .. ". " .. WHITE .. AT.Short(e.name) .. "|r " .. AT.RatingText(e.rating, e.ratings) .. "  " .. st
    end
    taxi.queue:SetText(table.concat(lines, "\n"))
    taxi.qTitle:SetText(L["Queue"] .. " (" .. #AT.host.queue .. ")")
    local wanted = {}
    for id, w in pairs(AT.host.wanted) do
        local s = AT.GetStop(id)
        if s then wanted[#wanted + 1] = WHITE .. s.name .. "|r: " .. w.count end
    end
    taxi.wanted:SetText(#wanted > 0 and table.concat(wanted, "\n") or (GRAY .. L["Nobody is waiting elsewhere."] .. "|r"))
end

-- ---------------------------------------------------------------------------
-- Help & earn

local function buildHelp()
    local p = newPage("help")
    local top = card(p, nil, 0, 0, 10, 150, S.ROLE.helper)
    top:SetPoint("TOPRIGHT")
    local icon = S.Round(top, 46, "Interface\\AddOns\\AzerothTaxi\\Media\\tab_help", { 0.05, 0.95, 0.05, 0.95 })
    icon:SetPoint("TOPLEFT", 12, -8)
    local t = S.Text(top, "GameFontNormalHuge", L["Help & earn"], S.ROLE.helper)
    t:SetPoint("TOPLEFT", icon, "TOPRIGHT", 10, -4)
    helpUI.sub = S.Text(top, "GameFontHighlight", "", S.TEXT)
    helpUI.sub:SetPoint("TOPLEFT", t, "BOTTOMLEFT", 0, -6)
    helpUI.sub:SetJustifyH("LEFT")
    helpUI.sub:SetWordWrap(true)
    helpUI.sub:SetSpacing(2)
    -- your state, and one big button that says what it does
    local stateBox = S.Panel(top, { 0.02, 0.02, 0.02, 0.6 }, S.BORDER)
    stateBox:SetPoint("TOPRIGHT", -12, -10)
    stateBox:SetSize(420, 92)
    helpUI.stateTitle = S.Text(stateBox, "GameFontNormalLarge", "", S.TEXT)
    helpUI.stateTitle:SetPoint("TOPLEFT", 12, -10)
    helpUI.stateText = S.Text(stateBox, "GameFontHighlightSmall", "", S.TEXT)
    helpUI.stateText:SetPoint("TOPLEFT", helpUI.stateTitle, "BOTTOMLEFT", 0, -5)
    helpUI.stateText:SetWidth(210)
    helpUI.stateText:SetJustifyH("LEFT")
    helpUI.toggle = S.Button(stateBox, "", 180, 40, "primary")
    helpUI.toggle:SetPoint("RIGHT", -12, 0)
    if helpUI.toggle.Text or helpUI.toggle.GetFontString then
        local fs = helpUI.toggle:GetFontString()
        if fs then fs:SetFontObject(GameFontNormalLarge) end
    end
    helpUI.toggle:SetScript("OnClick", function() AT.SetHelper(not AzerothTaxiDB.helperOn) end)
    helpUI.toggleDot = S.Dot(helpUI.toggle, 10, "OVERLAY")
    helpUI.toggleDot:SetPoint("LEFT", 12, 0)
    helpUI.status = S.Text(stateBox, "GameFontHighlightSmall", "", S.TEXT)
    helpUI.status:SetPoint("BOTTOMLEFT", 12, 8)
    helpUI.status:SetWidth(210)
    helpUI.status:SetJustifyH("LEFT")
    helpUI.sub:SetPoint("RIGHT", stateBox, "LEFT", -14, 0)

    -- how it goes, in four short steps
    local steps = { "Become a helper", "A warlock asks - say yes", "Walk to him", "Bar glows - click his portal" }
    local stepRow = CreateFrame("Frame", nil, top)
    stepRow:SetPoint("BOTTOMLEFT", 12, 10)
    stepRow:SetPoint("BOTTOMRIGHT", -12, 10)
    stepRow:SetHeight(30)
    local stepFrames = {}
    for i, s in ipairs(steps) do
        local f = S.Panel(stepRow, { 0.03, 0.03, 0.03, 0.7 }, S.BORDER)
        local n = S.Text(f, "GameFontNormalLarge", tostring(i), S.ROLE.helper)
        n:SetPoint("LEFT", 10, 0)
        n:SetWidth(14)
        f.fs = S.Text(f, "GameFontHighlight", L[s], S.TEXT)
        f.fs:SetPoint("LEFT", 30, 0)
        f.fs:SetJustifyH("LEFT")
        f.fs:SetWordWrap(false)
        f.n = n
        stepFrames[i] = f
    end
    local function layoutSteps()
        local w = stepRow:GetWidth()
        if not w or w < 100 then return end
        local each = w / #stepFrames
        for i, f in ipairs(stepFrames) do
            f:ClearAllPoints()
            f:SetPoint("TOPLEFT", stepRow, "TOPLEFT", (i - 1) * each + (i > 1 and 4 or 0), 0)
            f:SetSize(each - (i > 1 and 4 or 0) - (i < #stepFrames and 4 or 0), 30)
            f.fs:SetWidth(each - 44)
        end
    end
    stepRow:SetScript("OnSizeChanged", layoutSteps)
    layoutSteps()

    -- a request from a warlock
    local req = S.Panel(p, { 0.10, 0.08, 0.02, 0.95 }, S.ROLE.helper)
    req:SetPoint("TOPLEFT", 0, -158)
    req:SetPoint("TOPRIGHT", 0, -158)
    req:SetHeight(44)
    helpUI.req = req
    helpUI.reqText = S.Text(req, "GameFontNormal", "", S.TEXT)
    helpUI.reqText:SetPoint("LEFT", 14, 0)
    local no = S.Button(req, L["No"], 70, 26)
    no:SetPoint("RIGHT", -10, 0)
    no:SetScript("OnClick", AT.DeclineHelpRequest)
    local yes = S.Button(req, L["Help"], 100, 26, "primary")
    yes:SetPoint("RIGHT", no, "LEFT", -6, 0)
    yes:SetScript("OnClick", function() AT.AcceptHelpRequest() end)

    -- left: warlocks who need helpers; right: where they are
    local list = card(p, nil, 0, -210, 590, 10)
    list:SetPoint("BOTTOM", p, "BOTTOM", 0, 0)
    helpUI.list = list
    helpUI.listTitle = S.Text(list, "GameFontNormal", L["Warlocks who need helpers"], S.GOLD)
    helpUI.listTitle:SetPoint("TOPLEFT", 12, -8)
    helpUI.empty = S.Text(list, "GameFontHighlight", "", S.GRAY)
    helpUI.empty:SetPoint("TOP", 0, -60)
    helpUI.empty:SetWidth(520)
    helpUI.empty:SetSpacing(3)
    helpUI.rows = {}
    for i = 1, 8 do
        local row = CreateFrame("Frame", nil, list)
        row:SetHeight(30)
        row:SetPoint("TOPLEFT", 8, -34 - (i - 1) * 32)
        row:SetPoint("RIGHT", list, "RIGHT", -8, 0)
        local bg = row:CreateTexture(nil, "BACKGROUND")
        bg:SetAllPoints()
        bg:SetColorTexture(unpack(i % 2 == 0 and S.ROW or S.ROW2))
        row.dot = S.Dot(row, 10)
        row.dot:SetPoint("LEFT", 8, 0)
        row.name = S.Text(row, "GameFontNormal", "", S.TEXT)
        row.name:SetPoint("LEFT", 26, 0)
        row.name:SetWidth(130)
        row.name:SetJustifyH("LEFT")
        row.stop = S.Text(row, "GameFontHighlightSmall", "", S.TEXT)
        row.stop:SetPoint("LEFT", 160, 6)
        row.stop:SetWidth(205)
        row.stop:SetJustifyH("LEFT")
        row.stop:SetWordWrap(false)
        row.zone = S.Text(row, "GameFontDisableSmall", "", S.GRAY)
        row.zone:SetPoint("LEFT", 160, -7)
        row.zone:SetWidth(205)
        row.zone:SetJustifyH("LEFT")
        row.zone:SetWordWrap(false)
        row.helpers = S.Text(row, "GameFontHighlightSmall", "", S.TEXT)
        row.helpers:SetPoint("LEFT", 375, 0)
        row.go = S.Button(row, L["Help"], 80, 22)
        row.go:SetPoint("RIGHT", -6, 0)
        -- the row itself: click shows this warlock on the small map
        row:EnableMouse(true)
        row.hl = row:CreateTexture(nil, "HIGHLIGHT")
        row.hl:SetAllPoints()
        row.hl:SetColorTexture(1, 0.82, 0.3, 0.10)
        row:SetScript("OnMouseUp", function(self) if self.entry and self.entry.stop and helpUI.mini then helpUI.mini.focus(self.entry.stop) end end)
        row:SetScript("OnEnter", function(self)
            if not self.entry then return end
            S.TipOwner(self, "ANCHOR_RIGHT")
            S.TipTitle(AT.Short(self.entry.name), self.entry.stop and (self.entry.stop.name .. " - " .. (self.entry.stop.zone or "")) or nil, S.ROLE.warlock)
            S.TipHint(L["Click: show him on the map"])
            GameTooltip:Show()
        end)
        row:SetScript("OnLeave", function() GameTooltip:Hide() end)
        helpUI.rows[i] = row
    end

    local mapCard = card(p, L["Where warlocks need helpers"], 598, -210, 10, 10, S.ROLE.helper)
    helpUI.mapCard = mapCard
    mapCard:SetPoint("BOTTOMRIGHT")
    local holder = CreateFrame("Frame", nil, mapCard)
    holder:SetPoint("TOPLEFT", 8, -28)
    holder:SetPoint("BOTTOMRIGHT", -8, 8)
    holder:SetClipsChildren(true)
    local m = { holder = holder, tiles = {}, dots = {}, zoom = 1, ox = 0, oy = 0 }
    helpUI.mini = m
    m.canvas = CreateFrame("Frame", nil, holder)
    m.canvas:SetPoint("TOPLEFT")
    local miniPlace
    -- controls sit above the map
    local top = CreateFrame("Frame", nil, holder)
    top:SetAllPoints()
    top:SetFrameLevel(m.canvas:GetFrameLevel() + 10)
    local strip = top:CreateTexture(nil, "BACKGROUND")
    strip:SetPoint("BOTTOMLEFT")
    strip:SetPoint("BOTTOMRIGHT")
    strip:SetHeight(18)
    strip:SetColorTexture(0, 0, 0, 0.6)
    m.none = S.Text(top, "GameFontDisableSmall", "", S.GRAY)
    m.none:SetPoint("BOTTOM", 0, 4)
    m.cBtn = S.Button(top, L["Kalimdor"], 110, 20)
    m.cBtn:SetPoint("TOPLEFT", 4, -4)
    m.cBtn:SetScript("OnClick", function()
        m.pick = (m.cont == 1414) and 1415 or 1414
        m.cont = nil
        AT.Refresh()
    end)
    local function zoomBy(f, cx, cy)
        local W, H = m.holder:GetWidth(), m.holder:GetHeight()
        cx, cy = cx or W / 2, cy or H / 2
        local nz = math.max(1, math.min(8, m.zoom * f))
        if not m.lw then return end
        if nz == m.zoom then miniPlace() return end
        local cw, ch = m.lw * m.base * m.zoom, m.lh * m.base * m.zoom
        local fx, fy = (cx - m.ox) / cw, (cy - m.oy) / ch
        m.zoom = nz
        cw, ch = m.lw * m.base * nz, m.lh * m.base * nz
        m.ox, m.oy = cx - fx * cw, cy - fy * ch
        miniPlace()
    end
    m.zoomBy = zoomBy
    local plus = S.Button(top, "+", 22, 20)
    plus:SetPoint("TOPRIGHT", -4, -4)
    plus:SetScript("OnClick", function() zoomBy(1.5) end)
    local minus = S.Button(top, "-", 22, 20)
    minus:SetPoint("RIGHT", plus, "LEFT", -2, 0)
    minus:SetScript("OnClick", function() zoomBy(1 / 1.5) end)
    local meBtn = S.Button(top, L["Me"], 34, 20)
    meBtn:SetPoint("RIGHT", minus, "LEFT", -2, 0)
    meBtn:SetScript("OnClick", function()
        if not (m.meX and m.lw) then return end
        local W, H = m.holder:GetWidth(), m.holder:GetHeight()
        m.zoom = math.max(m.zoom, 3)
        local cw, ch = m.lw * m.base * m.zoom, m.lh * m.base * m.zoom
        m.ox, m.oy = W / 2 - m.meX * cw, H / 2 - m.meY * ch
        miniPlace()
    end)
    meBtn:SetScript("OnEnter", function(self)
        S.TipOwner(self, "ANCHOR_TOP")
        S.TipTitle(L["Zoom to where you are"])
        GameTooltip:Show()
    end)
    meBtn:SetScript("OnLeave", GameTooltip_Hide)
    m.meBtn = meBtn
    -- mouse: wheel zooms at the cursor, left drag moves, right click resets
    local function cursorIn()
        local x, y = GetCursorPosition()
        local sc = m.holder:GetEffectiveScale()
        return x / sc - (tonumber(m.holder:GetLeft()) or 0), (tonumber(m.holder:GetTop()) or 0) - y / sc
    end
    holder:EnableMouse(true)
    holder:EnableMouseWheel(true)
    holder:SetScript("OnMouseWheel", function(_, delta)
        local cx, cy = cursorIn()
        zoomBy(delta > 0 and 1.25 or 0.8, cx, cy)
    end)
    holder:SetScript("OnMouseDown", function(self, button)
        if button ~= "LeftButton" then return end
        local cx, cy = cursorIn()
        m.drag = { cx = cx, cy = cy, ox = m.ox, oy = m.oy }
        self:SetScript("OnUpdate", function()
            if not m.drag then return end
            local x, y = cursorIn()
            m.ox, m.oy = m.drag.ox + x - m.drag.cx, m.drag.oy + y - m.drag.cy
            miniPlace()
        end)
    end)
    holder:SetScript("OnMouseUp", function(self, button)
        if button == "RightButton" then
            m.zoom, m.ox, m.oy = 1, 0, 0
            miniPlace()
        end
        m.drag = nil
        self:SetScript("OnUpdate", nil)
    end)
    holder:SetScript("OnHide", function(self)
        m.drag = nil
        self:SetScript("OnUpdate", nil)
    end)

    -- lay out tiles, dots and me for the current zoom and offset
    miniPlace = function()
        if not m.lw then return end
        local W, H = m.holder:GetWidth(), m.holder:GetHeight()
        local s = m.base * m.zoom
        local cw, ch = m.lw * s, m.lh * s
        if cw <= W then m.ox = (W - cw) / 2 else m.ox = math.max(W - cw, math.min(0, m.ox)) end
        if ch <= H then m.oy = (H - ch) / 2 else m.oy = math.max(H - ch, math.min(0, m.oy)) end
        m.canvas:ClearAllPoints()
        m.canvas:SetPoint("TOPLEFT", m.holder, "TOPLEFT", m.ox, -m.oy)
        m.canvas:SetSize(cw, ch)
        for i = 1, m.ntiles or 0 do
            local t = m.tiles[i]
            local col, row = (i - 1) % m.cols, math.floor((i - 1) / m.cols)
            t:ClearAllPoints()
            t:SetSize(m.tw * s, m.th * s)
            t:SetPoint("TOPLEFT", m.canvas, "TOPLEFT", col * m.tw * s, -row * m.th * s)
        end
        for _, d in ipairs(m.dots) do
            if d:IsShown() and d.fx then
                d:ClearAllPoints()
                d:SetPoint("CENTER", m.canvas, "TOPLEFT", d.fx * cw, -d.fy * ch)
            end
        end
        if m.me and m.meX then
            m.me:ClearAllPoints()
            m.me:SetPoint("CENTER", m.canvas, "TOPLEFT", m.meX * cw, -m.meY * ch)
        end
        if m.sel and m.selX then
            m.sel:ClearAllPoints()
            m.sel:SetPoint("CENTER", m.canvas, "TOPLEFT", m.selX * cw, -m.selY * ch)
        end
    end
    m.place = miniPlace
    -- show one stop: switch to its continent if needed, then zoom in on it and mark it
    m.focus = function(stop)
        if not stop or not stop.map then return end
        local cont = continentOf(stop.map)
        if cont ~= 1414 and cont ~= 1415 then return end
        m.pendingFocus = stop
        if cont ~= m.cont then m.pick = cont; m.cont = nil end
        AT.Refresh()
    end
    m.sel = m.canvas:CreateTexture(nil, "OVERLAY")
    m.sel:SetSize(30, 30)
    m.sel:SetTexture("Interface\\AddOns\\AzerothTaxi\\Media\\minimap_ring")
    m.sel:Hide()
    AT.helpMini = m
end

-- the small map on Help & earn: my continent, warlocks who look for helpers, and me
local function renderMini(points)
    local m = helpUI.mini
    if not m then return end
    local W, H = m.holder:GetWidth(), m.holder:GetHeight()
    if not W or W < 50 or not H or H < 50 then return end
    local cont = m.pick or continentOf(AT.ZoneMap and AT.ZoneMap()) or 1414
    if cont ~= 1414 and cont ~= 1415 then cont = 1414 end
    if m.cont ~= cont or m.W ~= W or m.H ~= H then
        if m.cont ~= cont and not m.pendingFocus then m.zoom, m.ox, m.oy = 1, 0, 0; m.selX = nil end
        m.cont, m.W, m.H = cont, W, H
        m.cBtn:SetText(cont == 1414 and L["Eastern Kingdoms"] or L["Kalimdor"])
        for _, t in ipairs(m.tiles) do t:Hide() end
        m.ntiles = 0
        local ok, layers = pcall(C_Map.GetMapArtLayers, cont)
        local Lr = ok and type(layers) == "table" and layers[1]
        local okT, textures = pcall(C_Map.GetMapArtLayerTextures, cont, 1)
        if Lr and okT and type(textures) == "table" then
            m.lw, m.lh, m.tw, m.th = Lr.layerWidth, Lr.layerHeight, Lr.tileWidth, Lr.tileHeight
            m.base = math.min(W / m.lw, H / m.lh)
            m.cols = math.ceil(m.lw / m.tw)
            for i, fileID in ipairs(textures) do
                local t = m.tiles[i] or m.canvas:CreateTexture(nil, "ARTWORK")
                m.tiles[i] = t
                t:SetTexture(fileID)
                t:Show()
            end
            m.ntiles = #textures
        end
    end
    local n = 0
    for _, pt in ipairs(points) do
        local x, y
        if pt.stop and pt.stop.map and continentOf(pt.stop.map) == cont then x, y = posOn(pt.stop, cont) end
        if x and y then
            n = n + 1
            local d = m.dots[n]
            if not d then
                d = CreateFrame("Frame", nil, m.canvas)
                d:SetSize(14, 14)
                d.dot = S.Dot(d, 12)
                d.dot:SetPoint("CENTER")
                d.ring = d:CreateTexture(nil, "BACKGROUND")
                d.ring:SetSize(26, 26)
                d.ring:SetPoint("CENTER")
                d.ring:SetTexture(S.DOT)
                d.ring:SetVertexColor(S.ROLE.helper[1], S.ROLE.helper[2], S.ROLE.helper[3])
                d.anim = S.Pulse(d.ring, 0.1, 0.6)
                d:EnableMouse(true)
                d:SetScript("OnEnter", function(self)
                    S.TipOwner(self, "ANCHOR_RIGHT")
                    GameTooltip:SetText(self.pt.name or "?", 0.7, 0.45, 1)
                    GameTooltip:AddLine((self.pt.stop and self.pt.stop.name or "?") .. " - " .. (self.pt.stop and (self.pt.stop.zone or "") or ""), 1, 0.82, 0)
                    GameTooltip:AddLine(self.pt.me and L["This is you: helpers see you here."] or L["Looks for helpers. Click Help in the list."], 0.35, 0.85, 0.75)
                    GameTooltip:Show()
                end)
                d:SetScript("OnLeave", GameTooltip_Hide)
                -- clicks on a dot zoom in on it
                d:SetScript("OnMouseUp", function(self, button)
                    if button == "LeftButton" and m.zoomBy then
                        local W2, H2 = m.holder:GetWidth(), m.holder:GetHeight()
                        local cw, ch = m.canvas:GetWidth(), m.canvas:GetHeight()
                        m.ox, m.oy = W2 / 2 - self.fx * cw, H2 / 2 - self.fy * ch
                        m.zoomBy(2, W2 / 2, H2 / 2)
                    end
                end)
                m.dots[n] = d
            end
            d.pt, d.fx, d.fy = pt, x, y
            d.dot:SetStatus("partial")
            d.anim:Play()
            d:Show()
        end
    end
    for i = n + 1, #m.dots do m.dots[i]:Hide(); m.dots[i].anim:Stop() end
    -- me
    if not m.me then
        m.me = m.canvas:CreateTexture(nil, "OVERLAY")
        m.me:SetSize(16, 16)
        m.me:SetTexture("Interface\\Minimap\\MinimapArrow")
    end
    local ok, pos = pcall(C_Map.GetPlayerMapPosition, cont, "player")
    local mx, my
    if ok and pos and pos.GetXY then mx, my = pos:GetXY() end
    if mx and my and (mx > 0 or my > 0) then
        m.meX, m.meY = mx, my
        local okF, facing = pcall(GetPlayerFacing)
        if okF and type(facing) == "number" then m.me:SetRotation(facing) end
        m.me:Show()
    else
        m.meX, m.meY = nil, nil
        m.me:Hide()
    end
    m.meBtn:SetEnabled(m.meX ~= nil)
    m.none:SetText(n == 0 and L["No warlock here looks for helpers right now."]
        or L["Scroll: zoom   Drag: move   Right-click: reset"])
    -- a warlock clicked in the list: centre on him, zoomed in, with a gold ring
    if m.pendingFocus and m.lw then
        local fx, fy = posOn(m.pendingFocus, m.cont)
        if fx and fy then
            local Wf, Hf = m.holder:GetWidth(), m.holder:GetHeight()
            m.zoom = math.max(m.zoom, 3)
            local cw, ch = m.lw * m.base * m.zoom, m.lh * m.base * m.zoom
            m.ox, m.oy = Wf / 2 - fx * cw, Hf / 2 - fy * ch
            m.selX, m.selY = fx, fy
        end
        m.pendingFocus = nil
    end
    m.place()
    if m.selX and m.lw then
        local cw, ch = m.lw * m.base * m.zoom, m.lh * m.base * m.zoom
        m.sel:ClearAllPoints()
        m.sel:SetPoint("CENTER", m.canvas, "TOPLEFT", m.selX * cw, -m.selY * ch)
        m.sel:Show()
    else m.sel:Hide() end
end

local function renderHelp()
    local db = AzerothTaxiDB
    helpUI.sub:SetText(L["Any class, any level. A warlock needs two helpers for every summon: you stand next to him and click his summoning portal. Each fare is split: 2/3 for the warlock, 1/3 for the two helpers, half each."])
    if db.helperOn then
        helpUI.stateTitle:SetText(S.Hex(S.ROLE.helper) .. L["You are a helper"] .. "|r")
        local hidden = AT.HelperHidden and AT.HelperHidden()
        helpUI.stateText:SetText(hidden and ("|cffff9040" .. hidden .. "|r")
            or (db.helperChosen and L["Warlocks in your zone can call you: you join them by yourself, walk to them and click the portal."]
                or L["On by default. A warlock near you who needs a hand: a sound and HELP WANTED. Click Help, walk to him, click his portal when the bar glows."]))
        -- like Network status and Hosting: green with a light while on; a click stops
        if helpUI.toggle.isOn ~= true then
            helpUI.toggle.isOn = true
            helpUI.toggle:SetStyle("active")
            helpUI.toggle:SetText(L["HELPER: ON"])
            helpUI.toggle:Tip(L["Helper: on"], L["Warlocks in your zone can ask you. Click to stop being a helper."])
        end
        helpUI.toggleDot:SetStatus("live")
    else
        helpUI.stateTitle:SetText(GRAY .. L["You are not a helper"] .. "|r")
        helpUI.stateText:SetText(L["Warlocks cannot summon without helpers. Become one - it is free, and you can stop any time."])
        if helpUI.toggle.isOn ~= false then
            helpUI.toggle.isOn = false
            helpUI.toggle:SetStyle("primary")
            helpUI.toggle:SetText(L["Become a helper"])
            helpUI.toggle:Tip(L["Become a helper"], L["Free, any class, any level. Warlocks in your zone can then ask you for help - you say yes or no each time."])
        end
        helpUI.toggleDot:SetStatus("none")
    end
    local w = AT.help.warlock
    helpUI.status:SetText(w and (S.Hex(S.ROLE.helper) .. L["Helping"] .. " " .. AT.Short(w) .. "|r - " .. AT.helpSession.summons .. " " .. L["summons"] .. ", "
        .. AT.Money(AT.helpSession.earned, "0")) or "")
    local rq = AT.help.request
    helpUI.req:SetShown(rq ~= nil)
    -- no request: the list and the map move up into the free space
    local y = rq and -210 or -160
    if helpUI.listY ~= y then
        helpUI.listY = y
        helpUI.list:SetPoint("TOPLEFT", 0, y)
        helpUI.mapCard:SetPoint("TOPLEFT", 598, y)
    end
    if rq then
        helpUI.reqText:SetText(WHITE .. AT.Short(rq.from) .. "|r " .. L["needs a helper at"] .. " " .. GOLD .. rq.stop .. "|r")
    end
    local list = AT.WarlocksNeedingHelp()
    -- warlocks who clicked Find helpers but are not in the list yet (known only from the network)
    local seen = {}
    for _, e in ipairs(list) do seen[e.stop and e.stop.id or "?"] = true end
    local points = {}
    for _, e in ipairs(list) do points[#points + 1] = e end
    for stopId, hw in pairs(AT.helpWanted or {}) do
        if GetTime() - hw.seen < C.WANTED_FOR and not seen[stopId] and not AT.SameLoose(hw.name, AT.FullName("player")) then
            points[#points + 1] = { name = hw.name, stop = AT.GetStop(stopId) }
        end
    end
    helpUI.listTitle:SetText(L["Warlocks who need helpers"] .. " (" .. #list .. ")")
    helpUI.empty:SetShown(#list == 0)
    helpUI.empty:SetText(db.helperOn and L["Nobody right now. You are a helper: when a warlock in your zone needs a hand, he asks you - a sound and the bar glows."]
        or L["Nobody right now. Become a helper: warlocks in your zone can then ask you for help."])
    for i, row in ipairs(helpUI.rows) do
        local e = list[i]
        row:SetShown(e ~= nil)
        if e then
            row.dot:SetStatus("partial")
            row.name:SetText(S.Hex(S.ROLE.warlock) .. AT.Short(e.name) .. "|r" .. (e.me and (GRAY .. " " .. L["(you)"] .. "|r") or ""))
            row.stop:SetText(e.stop and e.stop.name or "?")
            row.zone:SetText(e.near and (FEL .. L["your zone"] .. "|r") or (e.stop and e.stop.zone or ""))
            row.helpers:SetText(math.min(e.helpers, C.HELPERS) .. "/" .. C.HELPERS .. " " .. L["helpers"])
            local helping = w and AT.Same(w, e.name)
            row.go:SetText(e.me and L["You"] or (helping and L["Helping"] or L["Help"]))
            row.go:SetEnabled(not e.me and not helping and not w)
            row.go:SetScript("OnClick", function() AT.AcceptHelpRequest(e.name) end)
        end
        row.entry = e
    end
    renderMini(points)
end

-- ---------------------------------------------------------------------------
-- Ratings: what you got and what you gave

local function buildRatings()
    local p = newPage("ratings")
    local function summary(x, title, color)
        local c = card(p, title, x, 0, 444, 96, color)
        c.big = S.Text(c, "GameFontNormalHuge", "", S.TEXT)
        c.big:SetPoint("TOPLEFT", 12, -32)
        c.rank = S.Text(c, "GameFontNormalLarge", "", S.GOLD)
        c.rank:SetPoint("TOPRIGHT", -12, -32)
        c.next = S.Text(c, "GameFontHighlightSmall", "", S.GRAY)
        c.next:SetPoint("BOTTOMLEFT", 12, 10)
        c.next:SetPoint("RIGHT", c, "RIGHT", -12, 0)
        c.next:SetJustifyH("LEFT")
        return c
    end
    rateUI.driver = summary(0, L["As a driver"], S.ROLE.warlock)
    rateUI.pax = summary(456, L["As a passenger"], S.ROLE.passenger)
    local function rankTip(c, list, unit)
        c:EnableMouse(true)
        c:SetScript("OnEnter", function(self)
            S.TipOwner(self, "ANCHOR_BOTTOM")
            S.TipTitle(L["Ranks"])
            -- the left card shows the helper rank for classes that cannot host: then its tip lists helper ranks
            local asHelper = c.asHelper
            for _, r in ipairs(asHelper and AT.HELPER_RANKS or list) do
                GameTooltip:AddDoubleLine(L[r[2]], r[1] .. "+ " .. (asHelper and L["summons helped"] or unit), 1, 0.82, 0.2, 1, 1, 1)
            end
            if not asHelper then
                GameTooltip:AddLine(" ")
                GameTooltip:AddLine(L["Stars: the average of the ratings people gave you, one per real ride."], 0.8, 0.8, 0.8, true)
            end
            if c.locked and not asHelper then GameTooltip:AddLine(L["Host a taxi once to start your driver rank."], 1, 0.4, 0.4, true) end
            GameTooltip:Show()
        end)
        c:SetScript("OnLeave", function() GameTooltip:Hide() end)
    end
    rankTip(rateUI.driver, AT.DRIVER_RANKS, L["rides given"])
    rankTip(rateUI.pax, AT.PAX_RANKS, L["rides taken"])
    -- rank ladders: driver (warlocks and mages), passenger and helper. Each: a bar to the next rank and
    -- what every rank means. Classes that cannot host see the passenger and helper ladders only.
    local function track(key, title, ranks, color)
        local lad = card(p, title, 0, -104, 900, 100, color)
        lad:ClearAllPoints()
        lad:SetPoint("TOPLEFT", 0, -104); lad:SetPoint("TOPRIGHT", 0, -104)
        lad.ranks = ranks
        lad.progress = S.Text(lad, "GameFontHighlightSmall", "", S.TEXT)
        lad.progress:SetPoint("TOPRIGHT", -12, -9)
        lad.barBg = lad:CreateTexture(nil, "ARTWORK")
        lad.barBg:SetColorTexture(1, 1, 1, 0.08)
        lad.barBg:SetPoint("TOPLEFT", 12, -28); lad.barBg:SetPoint("TOPRIGHT", -12, -28)
        lad.barBg:SetHeight(6)
        lad.bar = lad:CreateTexture(nil, "OVERLAY")
        lad.bar:SetColorTexture(color[1], color[2], color[3], 0.9)
        lad.bar:SetPoint("TOPLEFT", lad.barBg, "TOPLEFT")
        lad.bar:SetHeight(6)
        lad.cols = {}
        for i, r in ipairs(ranks) do
            local c = CreateFrame("Frame", nil, lad)
            c.bg = c:CreateTexture(nil, "BACKGROUND")
            c.bg:SetAllPoints()
            c.name = S.Text(c, "GameFontNormal", "", S.TEXT)
            c.name:SetPoint("TOPLEFT", 8, -5)
            c.need = S.Text(c, "GameFontDisableSmall", r[1] == 0 and L["start"] or (r[1] .. "+"), S.GRAY)
            c.need:SetPoint("TOPRIGHT", -6, -7)
            c.perk = S.Text(c, "GameFontHighlightSmall", "", S.TEXT)
            c.perk:SetPoint("TOPLEFT", c.name, "BOTTOMLEFT", 0, -3)
            c.perk:SetPoint("RIGHT", c, "RIGHT", -6, 0)
            c.perk:SetJustifyH("LEFT")
            c.rank = r
            lad.cols[i] = c
        end
        lad.layout = function(self, w)
            local n = #self.cols
            local cw = (w - 24 - (n - 1) * 6) / n
            local h = (self:GetHeight() or 100) - 46
            for i, c in ipairs(self.cols) do
                c:ClearAllPoints()
                c:SetPoint("TOPLEFT", self, "TOPLEFT", 12 + (i - 1) * (cw + 6), -40)
                c:SetSize(cw, math.max(30, h))
            end
        end
        lad:SetScript("OnSizeChanged", lad.layout)
        rateUI.tracks = rateUI.tracks or {}
        rateUI.tracks[key] = lad
        return lad
    end
    rateUI.ladder = track("driver", L["Driver ranks - every ride you give counts, free rides too"], AT.DRIVER_RANKS, S.ROLE.warlock)
    track("pax", L["Passenger ranks - every ride you take"], AT.PAX_RANKS, S.ROLE.passenger)
    track("helper", L["Helper ranks - every summon you help with"], AT.HELPER_RANKS, S.ROLE.helper)

    local function listCard(x, title)
        local c = card(p, title, x, -262, 444, 10)
        c:SetPoint("BOTTOMLEFT", p, "BOTTOMLEFT", x, 0)
        c.x = x
        c.rows = {}
        for i = 1, 12 do
            local fs = S.Text(c, "GameFontHighlightSmall", "", S.TEXT)
            fs:SetPoint("TOPLEFT", 12, -30 - (i - 1) * 17)
            fs.idx = i
            fs:SetWidth(420)
            fs:SetJustifyH("LEFT")
            fs:SetWordWrap(false)
            c.rows[i] = fs
        end
        return c
    end
    rateUI.got = listCard(0, L["Ratings you got"])
    rateUI.gave = listCard(456, L["Ratings you gave"])
    -- rides not rated yet (a fight at the landing, no time): rate them here, for a week
    rateUI.pending = {}
    for i = 1, 3 do
        local row = CreateFrame("Frame", nil, rateUI.gave)
        row:SetPoint("TOPLEFT", 8, -27 - (i - 1) * 17)
        row:SetSize(428, 17)
        row.text = S.Text(row, "GameFontHighlightSmall", "", S.TEXT)
        row.text:SetPoint("LEFT", 4, 0)
        row.text:SetWidth(300)
        row.text:SetJustifyH("LEFT")
        row.text:SetWordWrap(false)
        row.stars = {}
        local function paint(n)
            for k, b in ipairs(row.stars) do
                if k <= n then b.fs:SetTextColor(1, 0.82, 0) else b.fs:SetTextColor(0.45, 0.45, 0.45) end
            end
        end
        for k = 1, 5 do
            local b = CreateFrame("Button", nil, row)
            b:SetSize(20, 17)
            b:SetPoint("LEFT", row, "LEFT", 318 + (k - 1) * 21, 0)
            b.fs = b:CreateFontString(nil, "OVERLAY", "GameFontNormalLarge")
            b.fs:SetPoint("CENTER", 0, -2)
            b.fs:SetText("*")
            b:SetScript("OnEnter", function()
                paint(k)
                GameTooltip:SetOwner(b, "ANCHOR_TOP")
                GameTooltip:SetText(k .. "/5 - " .. (row.who or ""), 1, 0.82, 0)
                GameTooltip:AddLine(L["A ride from the last 7 days you did not rate yet."], 0.8, 0.8, 0.8, true)
                GameTooltip:Show()
            end)
            b:SetScript("OnLeave", function() paint(0); GameTooltip:Hide() end)
            b:SetScript("OnClick", function() if row.id then AT.RateLater(row.id, k) end end)
            row.stars[k] = b
        end
        paint(0)
        row:Hide()
        rateUI.pending[i] = row
    end
end

local function stars(n)
    return "|cffffd100" .. string.rep("*", n) .. "|r" .. GRAY .. string.rep("*", 5 - n) .. "|r"
end

local function renderRatings()
    local db = AzerothTaxiDB
    local avg, n = AT.MyRating()
    local pavg, pn = AT.MyPaxRating()
    local dr, dn, dnext = AT.DriverRank()
    local pr, pnn, pnext = AT.PaxRank()
    -- the driver part only for players who hosted at least once; grey for the others
    local hosted = dn > 0 or (n or 0) > 0
    rateUI.driver.locked = not hosted
    rateUI.driver:SetAlpha(hosted and 1 or 0.45)
    rateUI.driver.big:SetText(hosted and AT.RatingText(avg, n) or (GRAY .. "-|r"))
    rateUI.driver.rank:SetText(hosted and dr or (GRAY .. L["Not a driver yet"] .. "|r"))
    rateUI.driver.next:SetText(hosted and (dn .. " " .. L["rides given"] .. (dnext and (" - " .. L["next rank at"] .. " " .. dnext) or ""))
        or L["Host a taxi once to start your driver rank."])
    -- the ladders: which ones, stacked, then the two lists below them
    local host = AT.IsWarlock() or AT.IsMage()
    local hr, hn, hnext = AT.HelperRank()
    local show = host and { "driver", "pax", "helper" } or { "pax", "helper" }
    local data = {
        driver = { n = dn, on = hosted, info = AT.DRIVER_RANK_INFO, unit = L["rides given"], none = L["Host your first taxi to get on the ladder."] },
        pax    = { n = pnn, on = true, info = AT.PAX_RANK_INFO, unit = L["rides taken"] },
        helper = { n = hn, on = true, info = AT.HELPER_RANK_INFO, unit = L["summons helped"] },
    }
    local th = #show == 3 and 96 or 118
    local y = -104
    for _, key in pairs({ "driver", "pax", "helper" }) do rateUI.tracks[key]:Hide() end
    for _, key in ipairs(show) do
        local lad, d = rateUI.tracks[key], data[key]
        lad:ClearAllPoints()
        lad:SetPoint("TOPLEFT", 0, y); lad:SetPoint("TOPRIGHT", 0, y)
        lad:SetHeight(th)
        lad:Show()
        y = y - th - 6
        local w = lad:GetWidth()
        if type(w) == "number" and w > 0 then lad.layout(lad, w) end
        local ranks, cur = lad.ranks, 1
        for i, r in ipairs(ranks) do if d.n >= r[1] then cur = i end end
        for i, c in ipairs(lad.cols) do
            local info = d.info[c.rank[2]] or {}
            local got = i <= cur and d.on
            c.name:SetText((info.color or "") .. L[c.rank[2]] .. "|r" .. (got and i < cur and "  |TInterface\\RaidFrame\\ReadyCheck-Ready:12:12|t" or ""))
            c.perk:SetText(L[info.perk or ""])
            c:SetAlpha(got and 1 or 0.55)
            if i == cur and d.on then c.bg:SetColorTexture(1, 0.82, 0.3, 0.14) else c.bg:SetColorTexture(1, 1, 1, 0.03) end
        end
        local bw = lad.barBg:GetWidth()
        bw = type(bw) == "number" and bw > 0 and bw or 800
        local nextR = ranks[cur + 1]
        if not d.on then
            lad.progress:SetText(d.none or "")
            lad.bar:SetWidth(1)
        elseif nextR then
            local from = ranks[cur][1]
            local frac = math.max(0, math.min(1, (d.n - from) / math.max(1, nextR[1] - from)))
            lad.progress:SetText(d.n .. " " .. d.unit .. " - " .. S.Hex(S.GOLD) .. (nextR[1] - d.n) .. "|r " .. L["more to"] .. " " .. L[nextR[2]])
            lad.bar:SetWidth(math.max(1, bw * ((cur - 1 + frac) / (#ranks - 1))))
        else
            lad.progress:SetText(d.n .. " " .. d.unit .. " - " .. L["the highest rank"] .. "!")
            lad.bar:SetWidth(bw)
        end
    end
    for _, c in ipairs({ rateUI.got, rateUI.gave }) do
        c:ClearAllPoints()
        c:SetPoint("TOPLEFT", c:GetParent(), "TOPLEFT", c.x, y + 4)
        c:SetPoint("BOTTOMLEFT", c:GetParent(), "BOTTOMLEFT", c.x, 0)
        c:SetWidth(444)
        for _, fs in ipairs(c.rows) do
            local bottom = -30 - (fs.idx - 1) * 17 - 17
            local ch = c:GetHeight()
            fs:SetShown(not (type(ch) == "number" and ch > 0 and -bottom > ch - 4))
        end
    end
    -- classes that cannot host: the left card shows the helper rank instead of "not a driver yet"
    rateUI.driver.asHelper = not host
    if not host then
        rateUI.driver.locked = false
        rateUI.driver:SetAlpha(1)
        rateUI.driver.big:SetText(S.Hex(S.ROLE.helper) .. hn .. "|r " .. GRAY .. L["summons helped"] .. "|r")
        rateUI.driver.rank:SetText(hr)
        rateUI.driver.next:SetText(hnext and (L["next rank at"] .. " " .. hnext) or L["the highest rank"])
        if rateUI.driver.title then rateUI.driver.title:SetText(L["As a helper"]); rateUI.driver.title:SetTextColor(S.ROLE.helper[1], S.ROLE.helper[2], S.ROLE.helper[3]) end
    elseif rateUI.driver.title then
        rateUI.driver.title:SetText(L["As a driver"])
        rateUI.driver.title:SetTextColor(S.ROLE.warlock[1], S.ROLE.warlock[2], S.ROLE.warlock[3])
    end
    rateUI.pax.big:SetText(AT.RatingText(pavg, pn))
    rateUI.pax.rank:SetText(pr)
    rateUI.pax.next:SetText(pnn .. " " .. L["rides taken"] .. (pnext and (" - " .. L["next rank at"] .. " " .. pnext) or ""))

    local got = {}
    for _, e in ipairs((db.ratings and db.ratings.list) or {}) do got[#got + 1] = { t = e.t, stars = e.stars, who = e.from, as = L["as driver"] } end
    for _, e in ipairs((db.paxRatings and db.paxRatings.list) or {}) do got[#got + 1] = { t = e.t, stars = e.stars, who = e.from, as = L["as passenger"] } end
    local gave = {}
    for _, e in pairs(db.myRatings or {}) do gave[#gave + 1] = { t = e.t, stars = e.stars, who = e.name, as = L["driver"] } end
    for _, e in pairs(db.myPaxRatings or {}) do gave[#gave + 1] = { t = e.t, stars = e.stars, who = e.name, as = L["passenger"] } end
    -- not rated yet: on top of "Ratings you gave", with stars to click
    local pend = AT.PendingRatings and AT.PendingRatings() or {}
    local np = math.min(#pend, #rateUI.pending)
    for i, row in ipairs(rateUI.pending) do
        local x = pend[i]
        if x and i <= np then
            row.id, row.who = x.id, AT.Short(x.name or "?")
            row.text:SetText("|cffff9933" .. L["Rate"] .. "|r " .. WHITE .. row.who .. "|r " .. GRAY
                .. (x.as == "driver" and L["driver"] or L["passenger"]) .. " - " .. date("%d.%m %H:%M", x.t or 0) .. "|r")
            row:Show()
        else
            row.id = nil
            row:Hide()
        end
    end
    for _, pair in ipairs({ { got, rateUI.got, 0 }, { gave, rateUI.gave, np } }) do
        local list, c, skip = pair[1], pair[2], pair[3]
        table.sort(list, function(a, b) return (a.t or 0) > (b.t or 0) end)
        for i, fs in ipairs(c.rows) do
            local e = i > skip and list[i - skip]
            if i <= skip then
                fs:SetText("")
            elseif e then
                fs:SetText(stars(e.stars or 0) .. "  " .. WHITE .. AT.Short(e.who or "?") .. "|r " .. GRAY .. e.as .. " - " .. date("%d.%m %H:%M", e.t or 0) .. "|r")
            else
                fs:SetText(i == skip + 1 and #list == 0 and skip == 0 and (GRAY .. L["None yet."] .. "|r") or "")
            end
        end
    end
end

-- ===========================================================================
-- Earnings & Stats

local earn = { period = "all" }

local function periodStart()
    if earn.period == "session" then return AT.session.started end
    if earn.period == "week" then return time() - 7 * 86400 end
    return 0
end

local function tile(parent, x, y, w, label, color)
    local f = S.Panel(parent, S.ROW)
    f:SetPoint("TOPLEFT", x, y)
    f:SetSize(w, 52)
    f.label = S.Text(f, "GameFontHighlightSmall", L[label], S.GRAY)
    f.label:SetPoint("TOPLEFT", 8, -6)
    f.value = S.Text(f, "GameFontNormalLarge", "0", color or S.GOLD)
    f.value:SetPoint("BOTTOMLEFT", 8, 7)
    f.value:SetWidth(w - 16)
    f.value:SetJustifyH("LEFT")
    f.value:SetWordWrap(false)
    return f
end

local function bars(parent, x, y, w, h, title)
    local f = card(parent, title, x, y, w, h)
    f.bars, f.labels = {}, {}
    f.area = CreateFrame("Frame", nil, f)
    f.area:SetPoint("TOPLEFT", 10, -28)
    f.area:SetPoint("BOTTOMRIGHT", -10, 18)
    function f:SetData(values, labels, color)
        local n = #values
        local max = 1
        for _, v in ipairs(values) do if v > max then max = v end end
        local bw = (self.area:GetWidth() > 0 and self.area:GetWidth() or (w - 20)) / math.max(1, n)
        local ah = self.area:GetHeight() > 0 and self.area:GetHeight() or (h - 46)
        for i = 1, math.max(n, #self.bars) do
            local b, l = self.bars[i], self.labels[i]
            if i <= n then
                if not b then
                    b = self.area:CreateTexture(nil, "ARTWORK"); self.bars[i] = b
                    l = S.Text(self, "GameFontDisableSmall", ""); self.labels[i] = l
                end
                local c = color or S.GOLD
                b:SetColorTexture(c[1], c[2], c[3], 0.85)
                b:ClearAllPoints()
                b:SetPoint("BOTTOMLEFT", self.area, "BOTTOMLEFT", (i - 1) * bw + 1, 0)
                b:SetSize(math.max(1, bw - 2), math.max(1, ah * values[i] / max))
                b:Show()
                l:ClearAllPoints()
                l:SetPoint("TOP", self.area, "BOTTOMLEFT", (i - 0.5) * bw, -2)
                l:SetText(labels[i] or "")
                l:Show()
            elseif b then
                b:Hide(); l:Hide()
            end
        end
    end
    return f
end

local function buildEarnings()
    local p = newPage("earnings")
    local pb = {}
    local x = 0
    for _, d in ipairs({ { "session", "This session" }, { "week", "Last 7 days" }, { "all", "All time" } }) do
        local b = S.Button(p, L[d[2]], 110, 22, "tab")
        b:SetPoint("TOPLEFT", x, 0)
        b:SetScript("OnClick", function() earn.period = d[1]; AT.Refresh() end)
        pb[d[1]] = b
        x = x + 116
    end
    earn.periodBtns = pb
    earn.chartMode = "days"
    local mode = S.Button(p, L["Show hours"], 100, 22)
    mode:SetPoint("TOPRIGHT", 0, 0)
    mode:SetScript("OnClick", function()
        earn.chartMode = earn.chartMode == "days" and "hours" or "days"
        mode:SetText(earn.chartMode == "days" and L["Show hours"] or L["Show days"])
        AT.Refresh()
    end)

    local ov = CreateFrame("Frame", nil, p)
    ov:SetAllPoints()
    earn.overview = ov
    local hist = CreateFrame("Frame", nil, p)
    hist:SetPoint("TOPLEFT", 0, -30)
    hist:SetPoint("BOTTOMRIGHT")
    hist:Hide()
    earn.history = hist
    local view = S.Button(p, L["Ride history"], 110, 22)
    view:SetPoint("RIGHT", mode, "LEFT", -6, 0)
    function AT.EarnView(history)
        earn.showHistory = history and true or false
        AT.EarnHistory = earn.showHistory
        view:SetText(earn.showHistory and L["Overview"] or L["Ride history"])
        ov:SetShown(not earn.showHistory); hist:SetShown(earn.showHistory)
        AT.Refresh()
    end
    view:SetScript("OnClick", function() AT.EarnView(not earn.showHistory) end)
    view:Hide()   -- the circles on the left switch Overview / Ride history

    -- history: every ride, who, from where, to where, when, for how much
    earn.kind = "all"
    earn.kindBtns = {}
    local kx = 0
    for _, k in ipairs({ { "all", "All" }, { "given", "Rides given" }, { "taken", "Rides taken" }, { "helped", "Helped" } }) do
        local b = S.Button(hist, L[k[2]], 120, 22, "tab")
        b:SetPoint("TOPLEFT", kx, 0)
        b:SetScript("OnClick", function() earn.kind = k[1]; earn.histOffset = 0; AT.Refresh() end)
        earn.kindBtns[k[1]] = b
        kx = kx + 126
    end
    earn.histSum = S.Text(hist, "GameFontHighlightSmall", "", S.GRAY)
    earn.histSum:SetPoint("TOPRIGHT", 0, -5)
    -- columns by weight: they share the table's width, so a wider window gives every column more room
    local hcols = { { "WHEN", 88 }, { "TYPE", 140 }, { "WHO", 170 }, { "FROM", 150 }, { "TO", 170 }, { "FARE", 70 }, { "YOURS", 80 }, { "HELPERS", 80 }, { "WAIT", 56 } }
    earn.hcols = hcols
    local hb = CreateFrame("Frame", nil, hist)
    hb:SetPoint("TOPLEFT", 0, -28); hb:SetPoint("TOPRIGHT", 0, -28)
    hb:SetHeight(20)
    local hbg = hb:CreateTexture(nil, "BACKGROUND")
    hbg:SetAllPoints()
    hbg:SetColorTexture(0.13, 0.10, 0.06, 1)
    earn.histHead = {}
    for j, c in ipairs(hcols) do
        local fs = S.Text(hb, "GameFontNormalSmall", L[c[1]], S.HEAD)
        earn.histHead[j] = fs
    end
    earn.histRows = {}
    for i = 1, 40 do
        local r = CreateFrame("Frame", nil, hist)
        r:SetPoint("TOPLEFT", 0, -50 - (i - 1) * 24)
        r:SetPoint("RIGHT", hist, "RIGHT")
        r:SetHeight(22)
        r.bg = r:CreateTexture(nil, "BACKGROUND")
        r.bg:SetAllPoints()
        r.bg:SetColorTexture(unpack(i % 2 == 0 and S.ROW or S.ROW2))
        r.cells = {}
        for j in ipairs(hcols) do
            local fs = S.Text(r, "GameFontHighlightSmall", "", S.TEXT)
            fs:SetJustifyH("LEFT")
            fs:SetWordWrap(false)
            r.cells[j] = fs
        end
        -- the whole ride in a tooltip: nothing is lost when a cell is cut short
        r:EnableMouse(true)
        r:SetScript("OnEnter", function(self)
            if not self.entry then return end
            S.TipOwner(self, "ANCHOR_CURSOR")
            for j, c in ipairs(hcols) do
                local t = self.cells[j]:GetText()
                if t and t ~= "" then GameTooltip:AddDoubleLine(L[c[1]], t, 0.9, 0.75, 0.4, 1, 1, 1) end
            end
            GameTooltip:Show()
        end)
        r:SetScript("OnLeave", function() GameTooltip:Hide() end)
        earn.histRows[i] = r
    end
    -- lay the columns out for the current width
    local function layoutHist()
        local w = hist:GetWidth()
        if not w or w < 100 then return end
        local sum = 0
        for _, c in ipairs(hcols) do sum = sum + c[2] end
        local x = 6
        for j, c in ipairs(hcols) do
            local cw = math.floor((w - 12) * c[2] / sum)
            earn.histHead[j]:ClearAllPoints()
            earn.histHead[j]:SetPoint("LEFT", hb, "LEFT", x, 0)
            for _, r in ipairs(earn.histRows) do
                local fs = r.cells[j]
                fs:ClearAllPoints()
                fs:SetPoint("LEFT", r, "LEFT", x, 0)
                fs:SetWidth(cw - 8)
            end
            x = x + cw
        end
    end
    hist:SetScript("OnSizeChanged", layoutHist)
    hist:HookScript("OnShow", layoutHist)
    hist:EnableMouseWheel(true)
    hist:SetScript("OnMouseWheel", function(_, d) earn.histOffset = math.max(0, (earn.histOffset or 0) - d * 3); AT.Refresh() end)

    local tw = 145
    earn.t = {
        rides = tile(ov, 0, -30, tw, "Rides given", S.ROLE.warlock),
        gold = tile(ov, tw + 6, -30, tw, "Gold taken", S.ROLE.warlock),
        lock = tile(ov, 2 * (tw + 6), -30, tw, "Your share", S.ROLE.warlock),
        helpers = tile(ov, 3 * (tw + 6), -30, tw, "Helpers' share", S.ROLE.helper),
        shards = tile(ov, 4 * (tw + 6), -30, tw, "Shards and runes", S.ROLE.fel),
        avg = tile(ov, 5 * (tw + 6), -30, tw, "Average fare"),
        trips = tile(ov, 0, -88, tw, "Rides taken", S.ROLE.passenger),
        spent = tile(ov, tw + 6, -88, tw, "Spent on rides", S.ROLE.passenger),
        helped = tile(ov, 2 * (tw + 6), -88, tw, "Helped summons", S.ROLE.helper),
        helpEarn = tile(ov, 3 * (tw + 6), -88, tw, "Earned helping", S.ROLE.helper),
        wait = tile(ov, 4 * (tw + 6), -88, tw, "Avg wait (taken)"),
        paidOut = tile(ov, 5 * (tw + 6), -88, tw, "Paid to helpers", S.ROLE.helper),
    }
    -- helpers and travellers (classes that cannot host) get their own numbers in the same places
    earn.pt = {
        helped = tile(ov, 0, -30, tw, "Summons you helped", S.ROLE.helper),
        earned = tile(ov, tw + 6, -30, tw, "Earned helping", S.ROLE.helper),
        warlocks = tile(ov, 2 * (tw + 6), -30, tw, "Warlocks helped", S.ROLE.helper),
        perHelp = tile(ov, 3 * (tw + 6), -30, tw, "Average per summon", S.ROLE.helper),
        bestStop = tile(ov, 4 * (tw + 6), -30, 2 * tw + 6, "Where you help most", S.ROLE.helper),
        trips = tile(ov, 0, -88, tw, "Rides taken", S.ROLE.passenger),
        spent = tile(ov, tw + 6, -88, tw, "Spent on rides", S.ROLE.passenger),
        free = tile(ov, 2 * (tw + 6), -88, tw, "Free rides"),
        avgFare = tile(ov, 3 * (tw + 6), -88, tw, "Average fare"),
        wait = tile(ov, 4 * (tw + 6), -88, tw, "Avg wait"),
        fav = tile(ov, 5 * (tw + 6), -88, tw, "Favourite stop"),
    }
    earn.chart = bars(ov, 0, -148, 446, 150, L["Summons per day"])
    -- days / hours: on the chart it changes
    mode:SetParent(earn.chart)
    mode:ClearAllPoints()
    mode:SetPoint("TOPRIGHT", earn.chart, "TOPRIGHT", -6, -5)
    mode:SetSize(90, 18)
    earn.top = bars(ov, 454, -148, 446, 150, L["Top stops"])

    -- helper payouts
    local pay = card(ov, L["Helpers to pay"], 0, -306, 446, 160, S.ROLE.helper)
    earn.payRows = {}
    for i = 1, 4 do
        local row = CreateFrame("Frame", nil, pay)
        row:SetSize(426, 24)
        row:SetPoint("TOPLEFT", 10, -26 - (i - 1) * 28)
        row.name = S.Text(row, "GameFontHighlight", "")
        row.name:SetPoint("LEFT", 0, 0)
        row.amount = S.Text(row, "GameFontNormal", "")
        row.amount:SetPoint("LEFT", 220, 0)
        row.btn = S.Button(row, L["Pay"], 70, 22, "primary")
        row.btn:SetPoint("RIGHT", 0, 0)
        earn.payRows[i] = row
    end
    earn.payCard = pay
    -- for helpers: the warlocks you helped, and what each paid you
    local wh = card(ov, L["Warlocks you helped"], 0, -306, 446, 160, S.ROLE.helper)
    earn.whCard = wh
    earn.whText = S.Text(wh, "GameFontHighlightSmall", "", S.TEXT)
    earn.whText:SetPoint("TOPLEFT", 10, -28)
    earn.whText:SetWidth(426)
    earn.whText:SetJustifyH("LEFT")
    earn.whText:SetSpacing(3)
    earn.payEmpty = S.Text(pay, "GameFontHighlightSmall", L["Nothing owed. When a passenger pays, each helper's share is kept here until you pay it by trade."], S.GRAY)
    earn.payEmpty:SetPoint("TOPLEFT", 10, -28)
    earn.payEmpty:SetWidth(420)
    earn.payEmpty:SetJustifyH("LEFT")

    local recent = card(ov, L["Recent rides"], 454, -306, 446, 160)
    earn.recentCard = recent
    earn.recent = S.Text(recent, "GameFontHighlightSmall", "", S.TEXT)
    earn.recent:SetPoint("TOPLEFT", 10, -28)
    earn.recent:SetWidth(426)
    earn.recent:SetJustifyH("LEFT")
    earn.recent:SetSpacing(3)
end

local function stopName(id) local s = id and AT.GetStop(id); return s and s.name or (id or "-") end

local function ico(path) return "|T" .. path .. ":14:14:0:0:64:64:5:59:5:59|t " end
local IN = "|TInterface\\Buttons\\UI-SpellbookIcon-NextPage-Up:16:16|t"    -- money in: you drove or helped
local OUT = "|TInterface\\Buttons\\UI-SpellbookIcon-PrevPage-Up:16:16|t"   -- money out: you rode
local I_SUMMON = ico("Interface\\AddOns\\AzerothTaxi\\Media\\host_warlock")
local I_PORTAL = ico("Interface\\AddOns\\AzerothTaxi\\Media\\host_mage")
local I_HELP = ico("Interface\\AddOns\\AzerothTaxi\\Media\\tab_help")
local I_QUEUE = ico("Interface\\Icons\\INV_BannerPVP_02")

local function renderHistory(since)
    local hostView = AT.HostKind() ~= nil or #AzerothTaxiDB.rides > 0
    earn.kindBtns.given:SetShown(hostView)
    if not hostView and earn.kind == "given" then earn.kind = "all" end
    local db = AzerothTaxiDB
    local list = {}
    local kind = earn.kind
    if kind == "all" or kind == "given" then
        for _, r in ipairs(db.rides) do
            if r.t >= since then list[#list + 1] = { t = r.t, type = IN .. (r.kind == "portal" and (I_PORTAL .. S.Hex(S.ROLE.mage) .. L["portal"] .. "|r")
                or (r.kind == "queue" and (I_QUEUE .. GOLD .. L["queue"] .. "|r")) or (I_SUMMON .. S.Hex(S.ROLE.warlock) .. L["summon"] .. "|r")), who = r.passenger, from = r.from, to = stopName(r.stop),
                fare = r.fare, yours = r.lock, helpers = (r.helper or 0) * (r.helpers or 0), wait = r.wait } end
        end
    end
    if kind == "all" or kind == "taken" then
        for _, r in ipairs(db.trips) do
            if r.t >= since then list[#list + 1] = { t = r.t, type = OUT .. (r.kind == "portal" and I_PORTAL or (r.kind == "queue" and I_QUEUE or I_SUMMON)) .. GOLD
                .. (r.kind == "portal" and L["took portal"] or (r.kind == "queue" and L["took queue"] or L["took summon"])) .. "|r", who = r.driver, from = r.from, to = stopName(r.stop),
                fare = r.fare, wait = r.wait } end
        end
    end
    if kind == "all" or kind == "helped" then
        for _, r in ipairs(db.helps) do
            if r.t >= since then list[#list + 1] = { t = r.t, type = IN .. I_HELP .. S.Hex(S.ROLE.helper) .. L["helped"] .. "|r", who = r.warlock, to = stopName(r.stop),
                fare = r.amount, yours = r.amount } end
        end
    end
    table.sort(list, function(a, b) return a.t > b.t end)
    local total = 0
    for _, e in ipairs(list) do total = total + (e.fare or 0) end
    earn.histSum:SetText(AT.LF("%s rides - %s", #list, AT.Money(total, "0")) .. (#list > 0 and (" - " .. AT.LF("average %s", AT.Money(total / #list, "0"))) or ""))
    -- as many rows as the window height allows
    local fit = math.max(1, math.min(#earn.histRows, math.floor(((earn.history and earn.history:GetHeight() or 420) - 54) / 24)))
    earn.histOffset = math.max(0, math.min(earn.histOffset or 0, #list - fit))
    for i, row in ipairs(earn.histRows) do
        local e = i <= fit and list[i + earn.histOffset] or nil
        row.entry = e
        row:SetShown(e ~= nil)
        if e then
            local c = row.cells
            c[1]:SetText(date("%d.%m %H:%M", e.t)); c[2]:SetText(e.type); c[3]:SetText(e.who or "-")
            c[4]:SetText(e.from or (GRAY .. "-|r")); c[5]:SetText(e.to or "-"); c[6]:SetText(AT.Money(e.fare, "0"))
            c[7]:SetText(e.yours and AT.Money(e.yours, "0") or (GRAY .. "-|r")); c[8]:SetText(e.helpers and AT.Money(e.helpers, "0") or (GRAY .. "-|r"))
            c[9]:SetText(e.wait and (e.wait .. "s") or (GRAY .. "-|r"))
        end
    end
    if #list == 0 then
        earn.histRows[1]:Show()
        for j, c in ipairs(earn.histRows[1].cells) do c:SetText(j == 1 and (GRAY .. L["No rides yet."] .. "|r") or "") end
    end
    for k, b in pairs(earn.kindBtns) do b:SetStyle(k == earn.kind and "on" or nil) end
end

local function renderEarnings()
    local db = AzerothTaxiDB
    local since = periodStart()
    for key, b in pairs(earn.periodBtns) do b:SetStyle(key == earn.period and "on" or nil) end
    if earn.showHistory then renderHistory(since); return end
    local n, gold, lock, helpers, shards, waitSum = 0, 0, 0, 0, 0, 0
    local perStop, perDay, perHour = {}, {}, {}
    local today = math.floor(time() / 86400)
    for _, r in ipairs(db.rides) do
        if r.t >= since then
            n = n + 1
            gold, lock, shards = gold + r.fare, lock + (r.lock or 0), shards + (r.shard or 0)
            helpers = helpers + (r.helper or 0) * (r.helpers or 0)
            perStop[r.stop] = (perStop[r.stop] or 0) + 1
            local h = tonumber(date("%H", r.t)) or 0
            perHour[h] = (perHour[h] or 0) + 1
        end
        local d = today - math.floor(r.t / 86400)
        if d >= 0 and d < 14 then perDay[d] = (perDay[d] or 0) + 1 end
    end
    local trips, spent = 0, 0
    for _, t in ipairs(db.trips) do
        if t.t >= since then trips, spent, waitSum = trips + 1, spent + (t.fare or 0), waitSum + (t.wait or 0) end
    end
    local helped, helpEarn = 0, 0
    for _, h in ipairs(db.helps) do if h.t >= since then helped, helpEarn = helped + 1, helpEarn + (h.amount or 0) end end
    local paidOut = 0
    for _, h in ipairs(db.helperPaid) do if h.t >= since then paidOut = paidOut + (h.amount or 0) end end

    -- warlocks and mages see the whole overview; everyone else sees what he helped and rode
    local host = AT.HostKind() ~= nil or n > 0
    for _, tl in pairs(earn.t) do tl:SetShown(host) end
    for _, tl in pairs(earn.pt) do tl:SetShown(not host) end
    earn.payCard:SetShown(host)
    earn.whCard:SetShown(not host)
    if not host then
        local pt = earn.pt
        local byLock, byStop, perDayH, perHourH = {}, {}, {}, {}
        for _, h in ipairs(db.helps) do
            local d = today - math.floor(h.t / 86400)
            if d >= 0 and d < 14 then perDayH[d] = (perDayH[d] or 0) + 1 end
            if h.t >= since then
                local w = byLock[h.warlock or "?"] or { n = 0, gold = 0 }
                w.n, w.gold = w.n + 1, w.gold + (h.amount or 0)
                byLock[h.warlock or "?"] = w
                if h.stop then byStop[h.stop] = (byStop[h.stop] or 0) + 1 end
                local hr = tonumber(date("%H", h.t)) or 0
                perHourH[hr] = (perHourH[hr] or 0) + 1
            end
        end
        local locks, best = 0, nil
        for _ in pairs(byLock) do locks = locks + 1 end
        for id, c in pairs(byStop) do if not best or c > byStop[best] then best = id end end
        local free, toStop = 0, {}
        for _, tr in ipairs(db.trips) do
            if tr.t >= since then
                if (tr.fare or 0) == 0 then free = free + 1 end
                toStop[tr.stop] = (toStop[tr.stop] or 0) + 1
            end
        end
        local fav
        for id, c in pairs(toStop) do if not fav or c > toStop[fav] then fav = id end end
        local bs, fs = best and AT.GetStop(best), fav and AT.GetStop(fav)
        pt.helped.value:SetText(helped)
        pt.earned.value:SetText(AT.Money(helpEarn, "0"))
        pt.warlocks.value:SetText(locks)
        pt.perHelp.value:SetText(helped > 0 and AT.Money(helpEarn / helped, "0") or "-")
        pt.bestStop.value:SetText(bs and bs.name or "-")
        pt.trips.value:SetText(trips)
        pt.spent.value:SetText(AT.Money(spent, "0"))
        pt.free.value:SetText(free)
        pt.avgFare.value:SetText(trips > 0 and AT.Money(spent / trips, "0") or "-")
        pt.wait.value:SetText(trips > 0 and (math.floor(waitSum / trips) .. " s") or "-")
        pt.fav.value:SetText(fs and fs.name or "-")
        -- charts: helped summons by day or hour, and where you travel most
        if earn.chartMode == "days" then
            earn.chart.title:SetText(L["Summons you helped, per day (14 days)"])
            local values, labels = {}, {}
            for d = 13, 0, -1 do
                values[#values + 1] = perDayH[d] or 0
                labels[#labels + 1] = (d % 2 == 0) and date("%d", time() - d * 86400) or ""
            end
            earn.chart:SetData(values, labels, S.ROLE.helper)
        else
            earn.chart.title:SetText(L["When you help"])
            local values, labels = {}, {}
            for hr = 0, 23 do values[#values + 1] = perHourH[hr] or 0; labels[#labels + 1] = (hr % 3 == 0) and tostring(hr) or "" end
            earn.chart:SetData(values, labels, S.ROLE.helper)
        end
        earn.top.title:SetText(L["Where you travel"])
        local list = {}
        for id, c in pairs(toStop) do list[#list + 1] = { id = id, c = c } end
        table.sort(list, function(a, b) return a.c > b.c end)
        local values, labels = {}, {}
        for i = 1, math.min(6, #list) do
            local st = AT.GetStop(list[i].id)
            values[#values + 1] = list[i].c
            labels[#labels + 1] = st and string.sub(st.name, 1, 10) or list[i].id
        end
        earn.top:SetData(values, labels, S.ROLE.passenger)
        -- the warlocks you helped
        local wl = {}
        for name, w in pairs(byLock) do wl[#wl + 1] = { name = name, n = w.n, gold = w.gold } end
        table.sort(wl, function(a, b) return a.n > b.n end)
        local lines = {}
        for i = 1, math.min(7, #wl) do
            lines[#lines + 1] = WHITE .. AT.Short(wl[i].name) .. "|r  " .. wl[i].n .. " " .. L["summons"] .. "  " .. GOLD .. AT.Money(wl[i].gold, "0") .. "|r"
        end
        earn.whText:SetText(#lines > 0 and table.concat(lines, "\n")
            or (GRAY .. L["No help yet. Click Become a helper in Help & earn: warlocks near you will call you."] .. "|r"))
        -- recent: your helps and your rides, newest first
        local ev = {}
        for _, h in ipairs(db.helps) do ev[#ev + 1] = { t = h.t, text = S.Hex(S.ROLE.helper) .. L["helped"] .. "|r " .. AT.Short(h.warlock or "?") .. "  " .. GOLD .. "+" .. AT.Money(h.amount or 0, "0") .. "|r" } end
        for _, tr in ipairs(db.trips) do
            local st = AT.GetStop(tr.stop)
            ev[#ev + 1] = { t = tr.t, text = WHITE .. L["rode to"] .. " " .. (st and st.name or tr.stop) .. "|r  " .. GOLD .. ((tr.fare or 0) > 0 and AT.Money(tr.fare) or L["free"]) .. "|r" }
        end
        table.sort(ev, function(a, b) return a.t > b.t end)
        local rl = {}
        for i = 1, math.min(8, #ev) do rl[#rl + 1] = GRAY .. date("%d.%m %H:%M", ev[i].t) .. "|r  " .. ev[i].text end
        earn.recentCard.title:SetText(L["Recent"])
        earn.recent:SetText(#rl > 0 and table.concat(rl, "\n") or (GRAY .. L["Nothing yet."] .. "|r"))
        return
    end
    earn.recentCard.title:SetText(L["Recent rides"])
    earn.top.title:SetText(L["Top stops"])

    local t = earn.t
    t.rides.value:SetText(n)
    t.gold.value:SetText(AT.Money(gold, "0"))
    t.lock.value:SetText(AT.Money(lock, "0"))
    t.helpers.value:SetText(AT.Money(helpers, "0"))
    t.shards.value:SetText(AT.Money(shards, "0"))
    t.avg.value:SetText(n > 0 and AT.Money(gold / n, "0") or "-")
    t.trips.value:SetText(trips)
    t.spent.value:SetText(AT.Money(spent, "0"))
    t.helped.value:SetText(helped)
    t.helpEarn.value:SetText(AT.Money(helpEarn, "0"))
    t.wait.value:SetText(trips > 0 and (math.floor(waitSum / trips) .. " s") or "-")
    t.paidOut.value:SetText(AT.Money(paidOut, "0"))

    if earn.chartMode == "days" then
        earn.chart.title:SetText(L["Summons per day (14 days)"])
        local values, labels = {}, {}
        for d = 13, 0, -1 do
            values[#values + 1] = perDay[d] or 0
            labels[#labels + 1] = (d % 2 == 0) and date("%d", time() - d * 86400) or ""
        end
        earn.chart:SetData(values, labels, S.GOLD)
    else
        earn.chart.title:SetText(L["Busiest hours"])
        local values, labels = {}, {}
        for h = 0, 23 do values[#values + 1] = perHour[h] or 0; labels[#labels + 1] = (h % 3 == 0) and tostring(h) or "" end
        earn.chart:SetData(values, labels, S.ROLE.warlock)
    end
    local stops = {}
    for id, c in pairs(perStop) do stops[#stops + 1] = { id = id, c = c } end
    table.sort(stops, function(a, b) return a.c > b.c end)
    local values, labels = {}, {}
    for i = 1, math.min(6, #stops) do
        local s = AT.GetStop(stops[i].id)
        values[#values + 1] = stops[i].c
        labels[#labels + 1] = s and (string.sub(s.name, 1, 10)) or stops[i].id
    end
    earn.top:SetData(values, labels, S.ROLE.warlock)

    -- payouts
    local owed = {}
    for _, o in pairs(db.owed) do if o.amount > 0 then owed[#owed + 1] = o end end
    table.sort(owed, function(a, b) return a.amount > b.amount end)
    earn.payEmpty:SetShown(#owed == 0)
    for i, row in ipairs(earn.payRows) do
        local o = owed[i]
        row:SetShown(o ~= nil)
        if o then
            local here = AT.UnitOf(o.name)
            row.name:SetText(o.name .. (here and "" or (GRAY .. " " .. L["(not in group)"] .. "|r")))
            row.amount:SetText(AT.Money(o.amount))
            row.btn:SetEnabled(here ~= nil)
            row.btn:SetScript("OnClick", function() AT.PayHelper(o.name) end)
        end
    end

    local lines = {}
    for i = #db.rides, math.max(1, #db.rides - 7), -1 do
        local r = db.rides[i]
        local s = AT.GetStop(r.stop)
        lines[#lines + 1] = GRAY .. date("%d.%m %H:%M", r.t) .. "|r  " .. WHITE .. (s and s.name or r.stop) .. "|r  "
            .. AT.Short(r.passenger) .. "  " .. GOLD .. AT.Money(r.fare) .. "|r " .. GRAY .. AT.LF("(you %s, helpers %s)", AT.Money(r.lock or 0), AT.Money((r.helper or 0) * (r.helpers or 0))) .. "|r"
    end
    earn.recent:SetText(#lines > 0 and table.concat(lines, "\n") or (GRAY .. L["No summons yet."] .. "|r"))
end

-- ===========================================================================
-- Addon: every statistic of the addon (hidden unless /taxi dev)

local dev = {}

local function buildAddon()
    local p = newPage("addon")
    -- three columns that fill the page; long text is clipped to its card, the log scrolls with the wheel
    local function col(title, x, w)
        local f = card(p, title, x, 0, w or 292, 466)
        f:ClearAllPoints()
        f:SetPoint("TOPLEFT", x, -34)
        f:SetPoint("BOTTOM", p, "BOTTOM", 0, 0)
        if not w then f:SetPoint("RIGHT", p, "RIGHT", 0, 0) else f:SetWidth(w) end
        f:SetClipsChildren(true)
        return f
    end
    local function body(f, color, bottom)
        local t = S.Text(f, "GameFontHighlightSmall", "", color)
        t:SetPoint("TOPLEFT", 10, -28)
        t:SetPoint("RIGHT", f, "RIGHT", -10, 0)
        t:SetJustifyH("LEFT")
        t:SetJustifyV("TOP")
        t:SetSpacing(2)
        return t
    end
    -- LIVE TEST: real players, test mode; demo data; ask a player; the help screens
    local tools = card(p, "Live test with real players", 0, 0, 900, 220)
    tools:ClearAllPoints()
    tools:SetPoint("TOPLEFT", 0, -34); tools:SetPoint("TOPRIGHT", 0, -34)
    tools:SetHeight(220)
    local intro = S.Text(tools, "GameFontHighlightSmall", L["Test mode lets any class host or help, with no shards and no stop needed. Use it only with friends who know they are testing. Back to normal use (top right) turns it off."], S.GRAY)
    intro:SetPoint("TOPLEFT", 10, -26)
    intro:SetPoint("RIGHT", tools, "RIGHT", -10, 0)
    intro:SetJustifyH("LEFT")
    dev.btn = {}
    AT.devButtons = dev.btn
    local function devRun(cmd) SlashCmdList.AZEROTHTAXI(cmd) end
    local function tbtn(key, text, w, tip, fn, anchor, x, y)
        local b = S.Button(tools, text, w, 22)
        if anchor then b:SetPoint("LEFT", anchor, "RIGHT", x or 6, 0) else b:SetPoint("TOPLEFT", 10, y) end
        b:SetScript("OnClick", function() fn(); AT.Refresh() end)
        if tip then b:Tip(text, tip) end
        dev.btn[key] = b
        return b
    end
    local function head(text, y)
        local h = S.Text(tools, "GameFontNormal", text, S.HEAD)
        h:SetPoint("TOPLEFT", 10, y)
    end
    head("Host in test mode", -50)
    local b1 = tbtn("lock", "Test as warlock", 130, "Host summons as if you were a warlock. No shards or stop needed.", function() devRun("test warlock") end, nil, nil, -70)
    local b2 = tbtn("mage", "Test as mage", 120, "Host portals as if you were a mage.", function() devRun("test mage") end, b1)
    local b3 = tbtn("test", "Test mode", 130, "Turn test mode on or off. Any class can host or help.", function() devRun("test") end, b2)
    local b4 = tbtn("done", "Finish test ride", 130, "Ends the current test ride as if it went well.", function() devRun("done") end, b3)
    tbtn("helpers", "Simulate helpers", 150, "Two pretend helpers count as standing next to you: the checklist is green and passengers see you as ready. "
        .. "Offers, invites, the queue and paying work for real - the ritual itself still needs two real players to click (use Finish test ride).",
        function() AT.SetFakeHelpers(not AT.fakeHelpers) end, b4, 18)
    head("Ask one player directly", -102)
    dev.ask = CreateFrame("EditBox", nil, tools, "InputBoxTemplate")
    dev.ask:SetSize(180, 22)
    dev.ask:SetPoint("TOPLEFT", 16, -120)
    dev.ask:SetAutoFocus(false)
    dev.ask:SetScript("OnEscapePressed", dev.ask.ClearFocus)
    local function ask()
        local t = dev.ask:GetText()
        if t and t ~= "" then devRun("ask " .. t) end
        dev.ask:ClearFocus()
    end
    dev.ask:SetScript("OnEnterPressed", ask)
    local a = S.Button(tools, L["Ask player"], 96, 22)
    a:SetPoint("LEFT", dev.ask, "RIGHT", 6, 0)
    a:SetScript("OnClick", ask)
    a:Tip(L["Ask a player directly"], L["Type a name, optionally a stop id after it (Thrall wc)."])
    local hint = S.Text(tools, "GameFontDisableSmall", L["Name, optionally a stop id: Thrall wc"], S.GRAY)
    hint:SetPoint("LEFT", a, "RIGHT", 10, 0)
    head("Screens and screenshots", -152)
    local c0 = tbtn("demo", "Demo data", 130, "Invented taxis, ratings and history for screenshots. Nothing is saved.", function() devRun("demo") end, nil, nil, -172)
    local c1 = tbtn("tour", "Quick tour", 110, nil, function() devRun("tour") end, c0, 18)
    local c2 = tbtn("welcome", "Roles", 90, nil, function() devRun("welcome") end, c1)
    tbtn("tutorial", "How it works", 120, nil, function() devRun("tutorial") end, c2)

    local left = col("Counters", 0, 300)
    dev.counters = body(left, S.TEXT)
    local mid = col("Errors", 308, 292)
    dev.errors = body(mid, S.TEXT)
    dev.errors:SetPoint("BOTTOM", mid, "BOTTOM", 0, 40)
    local clear = S.Button(mid, L["Clear errors"], 110, 22)
    clear:SetPoint("BOTTOMLEFT", 10, 10)
    clear:SetScript("OnClick", function() AzerothTaxiDB.errors, AzerothTaxiDB.errorsNew = {}, 0; AT.Refresh() end)
    local right = col("Log (newest first)", 608)
    dev.log = body(right, S.GRAY)
    dev.log:SetPoint("BOTTOM", right, "BOTTOM", 0, 10)
    dev.log:SetWordWrap(true)
    dev.logHint = S.Text(right, "GameFontDisableSmall", "", S.GRAY)
    dev.logHint:SetPoint("TOPRIGHT", -10, -9)
    dev.logOffset = 0
    right:EnableMouseWheel(true)
    right:SetScript("OnMouseWheel", function(_, d)
        dev.logOffset = math.max(0, math.min((dev.logOffset or 0) - d * 5, math.max(0, #(AzerothTaxiDB.log or {}) - 5)))
        AT.Refresh()
    end)
    dev.mainFrames = { tools, left, mid, right }

    -- RIDES: what goes on now, and every ride this client took part in (the journal)
    local now = col("Now", 0, 360)
    dev.now = body(now, S.TEXT)
    dev.now:SetPoint("BOTTOM", now, "BOTTOM", 0, 10)
    local hist = col("Your rides - newest first", 368)
    dev.hist = body(hist, S.TEXT)
    dev.hist:SetPoint("BOTTOM", hist, "BOTTOM", 0, 10)
    dev.histSum = S.Text(hist, "GameFontNormalSmall", "", S.GRAY)
    dev.histSum:SetPoint("TOPRIGHT", -10, -9)
    dev.histOffset = 0
    hist:EnableMouseWheel(true)
    hist:SetScript("OnMouseWheel", function(_, d)
        dev.histOffset = math.max(0, math.min((dev.histOffset or 0) - d * 3, math.max(0, #(AzerothTaxiDB.journal or {}) - 3)))
        AT.Refresh()
    end)
    dev.rideFrames = { now, hist }

    -- REPORTS: bug reports players sent to the author (and the ones I sent)
    local repc = col("Bug reports", 0)
    dev.rep = body(repc, S.TEXT)
    dev.rep:SetPoint("BOTTOM", repc, "BOTTOM", 0, 40)
    dev.repHint = S.Text(repc, "GameFontNormalSmall", "", S.GRAY)
    dev.repHint:SetPoint("TOPRIGHT", -10, -9)
    dev.repOffset = 0
    repc:EnableMouseWheel(true)
    repc:SetScript("OnMouseWheel", function(_, d)
        dev.repOffset = math.max(0, math.min((dev.repOffset or 0) - d, math.max(0, #(AzerothTaxiDB.inbox or {}) - 1)))
        AT.Refresh()
    end)
    local repClear = S.Button(repc, L["Mark all read"], 120, 22)
    repClear:SetPoint("BOTTOMLEFT", 10, 10)
    repClear:SetScript("OnClick", function() AzerothTaxiDB.inboxNew = 0; AT.Refresh() end)
    dev.repFrames = { repc }
    for _, f in ipairs(dev.rideFrames) do f:Hide() end
    for _, f in ipairs(dev.repFrames) do f:Hide() end

    -- the switch: Simulator | Live test | Logs, and on the right the mode we are in + the way back
    dev.view = "sim"
    dev.views = {}
    local prevV
    for _, v in ipairs({ { "sim", "Simulator", "Guided scenarios with invented players. Nothing real happens." },
                         { "live", "Live test", "Test mode with real players, demo data, asking one player, the help screens." },
                         { "rides", "Rides", "What goes on now, and every ride you took part in: price, result, why it failed." },
                         { "reports", "Reports", "Bug reports and feedback players sent you." },
                         { "logs", "Logs", "Counters, errors and the addon's log." } }) do
        local b = S.Button(p, v[2], 92, 26)
        if prevV then b:SetPoint("LEFT", prevV, "RIGHT", 6, 0) else b:SetPoint("TOPLEFT", 0, 0) end
        b:Tip(v[2], v[3])
        b:SetScript("OnClick", function() dev.view = v[1]; AT.Refresh() end)
        dev.views[v[1]] = b
        prevV = b
    end
    local devOff = S.Button(p, L["Developer mode off"], 150, 26)
    devOff:SetPoint("TOPRIGHT", 0, 0)
    devOff:SetScript("OnClick", function() SlashCmdList.AZEROTHTAXI("dev") end)
    devOff:Tip(L["Developer mode off"], L["Back to normal use and hide this tab. /taxi dev brings it back."])
    dev.normal = S.Button(p, L["Back to normal use"], 150, 26, "primary")
    dev.normal:SetPoint("RIGHT", devOff, "LEFT", -6, 0)
    dev.normal:SetScript("OnClick", function() AT.BackToNormal() end)
    dev.normal:Tip(L["Back to normal use"], L["Ends the simulation, turns test mode and demo data off. The addon works for real again."])
    dev.inviteBar = S.Button(p, L["Invite bar"], 100, 26)
    dev.inviteBar:SetPoint("RIGHT", dev.normal, "LEFT", -6, 0)
    dev.inviteBar:Tip(L["Invite bar"], L["Your own bar for inviting warlocks and mages near you to the addon (only you see it). Click to show or hide. /taxi invitebar does the same."])
    dev.inviteBar:SetScript("OnClick", function() if AT.ToggleInviteBar then AT.ToggleInviteBar() end; AT.Refresh() end)
    dev.state = S.Text(p, "GameFontNormal", "", S.TEXT)
    dev.state:SetPoint("RIGHT", dev.inviteBar, "LEFT", -12, 0)
    dev.state:SetPoint("LEFT", prevV, "RIGHT", 12, 0)
    dev.state:SetJustifyH("RIGHT")

    -- SIMULATOR: scenarios | the step | what showed on your screen
    local function simCol(title, x, w)
        local f = card(p, title, x, 0, w or 292, 466)
        f:ClearAllPoints()
        f:SetPoint("TOPLEFT", x, -34)
        f:SetPoint("BOTTOM", p, "BOTTOM", 0, 0)
        if not w then f:SetPoint("RIGHT", p, "RIGHT", 0, 0) else f:SetWidth(w) end
        f:SetClipsChildren(true)
        return f
    end
    local sim = {}
    dev.sim = sim
    sim.list = simCol("1. Pick a scenario", 0, 270)
    sim.step = simCol("2. Follow the steps", 278, 380)
    sim.screen = simCol("3. What showed on your screen", 666)
    dev.simFrames = { sim.list, sim.step, sim.screen }

    -- scenario rows
    sim.rows = {}
    local ROLEC = { passenger = S.ROLE.passenger, warlock = S.ROLE.warlock, helper = S.ROLE.helper, mage = S.ROLE.mage }
    for i, sc in ipairs(AT.SimScenarios and AT.SimScenarios() or {}) do
        local r = CreateFrame("Button", nil, sim.list)
        r:SetPoint("TOPLEFT", 8, -30 - (i - 1) * 60)
        r:SetPoint("RIGHT", sim.list, "RIGHT", -8, 0)
        r:SetHeight(56)
        r.bg = r:CreateTexture(nil, "BACKGROUND")
        r.bg:SetAllPoints()
        r.bg:SetColorTexture(1, 1, 1, 0.03)
        local c = ROLEC[sc.role] or S.GOLD
        local acc = r:CreateTexture(nil, "ARTWORK")
        acc:SetPoint("TOPLEFT"); acc:SetPoint("BOTTOMLEFT"); acc:SetWidth(4)
        acc:SetColorTexture(c[1], c[2], c[3], 1)
        r.t = S.Text(r, "GameFontNormal", sc.title, c)
        r.t:SetPoint("TOPLEFT", 12, -6)
        r.t:SetPoint("RIGHT", r, "RIGHT", -6, 0)
        r.t:SetJustifyH("LEFT")
        r.d = S.Text(r, "GameFontHighlightSmall", sc.desc .. "  " .. S.Hex(S.GRAY) .. "(" .. #sc.steps .. " steps)|r", S.TEXT)
        r.d:SetPoint("TOPLEFT", r.t, "BOTTOMLEFT", 0, -3)
        r.d:SetPoint("RIGHT", r, "RIGHT", -6, 0)
        r.d:SetJustifyH("LEFT")
        r.d:SetMaxLines(2)
        local hl = r:CreateTexture(nil, "HIGHLIGHT")
        hl:SetAllPoints(); hl:SetColorTexture(1, 0.85, 0.4, 0.08)
        r.key = sc.key
        r:SetScript("OnClick", function() AT.SimStart(sc.key) end)
        sim.rows[#sim.rows + 1] = r
    end
    local note = S.Text(sim.list, "GameFontDisableSmall", L["Invented players. Nothing is sent to anyone, nothing is saved."], S.GRAY)
    note:SetPoint("BOTTOMLEFT", 10, 10)
    note:SetPoint("RIGHT", sim.list, "RIGHT", -10, 0)
    note:SetJustifyH("LEFT")

    -- the step
    local st = sim.step
    sim.scTitle = S.Text(st, "GameFontNormalSmall", "", S.GRAY)
    sim.scTitle:SetPoint("TOPLEFT", 12, -30)
    sim.stepTitle = S.Text(st, "GameFontNormalLarge", "", S.GOLD)
    sim.stepTitle:SetPoint("TOPLEFT", sim.scTitle, "BOTTOMLEFT", 0, -4)
    sim.stepTitle:SetPoint("RIGHT", st, "RIGHT", -12, 0)
    sim.stepTitle:SetJustifyH("LEFT")
    sim.happens = S.Text(st, "GameFontHighlight", "", S.TEXT)
    sim.happens:SetPoint("TOPLEFT", sim.stepTitle, "BOTTOMLEFT", 0, -8)
    sim.happens:SetPoint("RIGHT", st, "RIGHT", -12, 0)
    sim.happens:SetJustifyH("LEFT")
    sim.happens:SetSpacing(2)
    -- YOUR TURN box
    sim.turn = S.Panel(st, { 0.16, 0.12, 0.03, 0.95 }, S.GOLD)
    sim.turn:SetPoint("TOPLEFT", sim.happens, "BOTTOMLEFT", 0, -10)
    sim.turn:SetPoint("RIGHT", st, "RIGHT", -12, 0)
    sim.turn:SetHeight(46)
    sim.turnHead = S.Text(sim.turn, "GameFontNormalSmall", L["YOUR TURN"], S.GOLD)
    sim.turnHead:SetPoint("TOPLEFT", 8, -6)
    sim.turnText = S.Text(sim.turn, "GameFontHighlight", "", S.TEXT)
    sim.turnText:SetPoint("TOPLEFT", sim.turnHead, "BOTTOMLEFT", 0, -3)
    sim.turnText:SetPoint("RIGHT", sim.turn, "RIGHT", -8, 0)
    sim.turnText:SetJustifyH("LEFT")
    sim.seeHead = S.Text(st, "GameFontNormal", L["You should see"], S.HEAD)
    sim.seeHead:SetPoint("TOPLEFT", sim.turn, "BOTTOMLEFT", 0, -12)
    sim.see = S.Text(st, "GameFontHighlightSmall", "", S.TEXT)
    sim.see:SetPoint("TOPLEFT", sim.seeHead, "BOTTOMLEFT", 0, -5)
    sim.see:SetPoint("RIGHT", st, "RIGHT", -12, 0)
    sim.see:SetJustifyH("LEFT")
    sim.see:SetSpacing(4)
    -- buttons
    sim.next = S.Button(st, L["Next step"], 130, 26, "primary")
    sim.next:SetPoint("BOTTOMLEFT", 12, 12)
    sim.next:SetScript("OnClick", function() AT.SimNext() end)
    sim.skip = S.Button(st, L["Skip"], 60, 26)
    sim.skip:SetPoint("LEFT", sim.next, "RIGHT", 6, 0)
    sim.skip:SetScript("OnClick", function() AT.SimNext(true) end)
    sim.skip:Tip(L["Skip"], L["Go on without doing the step yourself."])
    sim.restart = S.Button(st, L["Restart"], 80, 26)
    sim.restart:SetPoint("LEFT", sim.skip, "RIGHT", 6, 0)
    sim.restart:SetScript("OnClick", function() local k = AT.sim and AT.sim.key or (AT.lastSim and AT.lastSim.key); if k then AT.SimStart(k) end end)
    sim.stop = S.Button(st, L["Stop"], 60, 26)
    sim.stop:SetPoint("LEFT", sim.restart, "RIGHT", 6, 0)
    sim.stop:SetScript("OnClick", function() AT.SimStop() end)
    sim.progress = S.Text(st, "GameFontNormalSmall", "", S.GRAY)
    sim.progress:SetPoint("BOTTOMLEFT", sim.next, "TOPLEFT", 0, 8)

    -- what showed on the screen
    sim.log = S.Text(sim.screen, "GameFontHighlightSmall", "", S.TEXT)
    sim.log:SetPoint("TOPLEFT", 10, -30)
    sim.log:SetPoint("RIGHT", sim.screen, "RIGHT", -10, 0)
    sim.log:SetPoint("BOTTOM", sim.screen, "BOTTOM", 0, 10)
    sim.log:SetJustifyH("LEFT")
    sim.log:SetJustifyV("TOP")
    sim.log:SetSpacing(3)
    for _, f in ipairs(dev.simFrames) do f:Hide() end
end

function AT.DevView(v)
    if not (win and win:IsShown()) then AT.ToggleWindow() end
    dev.view = v or "sim"
    AT.ShowTab("addon")
end

function AT.ShowSimulator()
    if not (win and win:IsShown()) then AT.ToggleWindow() end
    dev.view = "sim"
    AT.ShowTab("addon")
end

local function renderSim()
    local sim = dev.sim
    if not sim then return end
    local sm = AT.sim
    local list = AT.SimScenarios and AT.SimScenarios() or {}
    local cur
    for _, sc in ipairs(list) do if sm and sc.key == sm.key then cur = sc end end
    for _, r in ipairs(sim.rows) do r.bg:SetColorTexture(1, 0.82, 0.3, (sm and r.key == sm.key) and 0.16 or 0.03) end
    if not (sm and cur) then
        local last = AT.lastSim
        sim.scTitle:SetText(last and last.done and (S.Hex(S.ROLE.fel) .. "Scenario finished. Pick another or Restart.|r") or "")
        sim.stepTitle:SetText(L["Pick a scenario on the left"])
        sim.happens:SetText(L["Each step tells you what happens, what to click and what you should see on your screen. Keep an eye on the Azeroth Taxi bar, the middle of the screen and the chat. Popups open like in the game."])
        sim.turnText:SetText(L["Click a scenario to start."])
        sim.see:SetText("")
        sim.progress:SetText("")
        sim.next:SetEnabled(false); sim.skip:SetEnabled(false); sim.stop:SetEnabled(false)
        sim.restart:SetEnabled(last ~= nil)
        sim.next:SetText(L["Next step"])
    else
        local stp = cur.steps[sm.i] or {}
        sim.scTitle:SetText(cur.title)
        sim.stepTitle:SetText("Step " .. sm.i .. " of " .. #cur.steps .. ": " .. (stp.title or ""))
        sim.happens:SetText(stp.happens or "")
        if sm.waiting then
            sim.turnText:SetText(S.Hex(S.GOLD) .. (stp.todo or "") .. "|r  " .. S.Hex(S.GRAY) .. "(stuck? Skip)|r")
        else
            sim.turnText:SetText(stp.todo and (S.Hex(S.ROLE.fel) .. "Done.|r Click Next step.")
                or "Nothing to click: look at what changed, then click Next step.")
        end
        local see = {}
        for _, l in ipairs(stp.see or {}) do see[#see + 1] = "- " .. l end
        sim.see:SetText(table.concat(see, "\n"))
        local dots = {}
        for i = 1, #cur.steps do dots[#dots + 1] = i < sm.i and S.Hex(S.ROLE.fel) .. "o|r" or (i == sm.i and S.Hex(S.GOLD) .. "O|r" or S.Hex(S.GRAY) .. "o|r") end
        sim.progress:SetText(table.concat(dots, " "))
        sim.next:SetEnabled(not sm.waiting)
        sim.next:SetText(sm.waiting and "Waiting for you..." or (sm.i >= #cur.steps and "Finish" or "Next step"))
        sim.skip:SetEnabled(sm.waiting ~= nil); sim.stop:SetEnabled(true); sim.restart:SetEnabled(true)
    end
    -- the screen log, newest first
    local LBL = { chat = { "CHAT", { 0.70, 0.55, 1 } }, center = { "MIDDLE OF SCREEN", S.GOLD }, popup = { "WINDOW", { 0.85, 0.85, 0.85 } },
                  bar = { "BAR", { 0.45, 0.75, 1 } }, you = { "YOU", S.ROLE.fel } }
    local out = {}
    local log = sm and sm.log or {}
    for i = #log, math.max(1, #log - 24), -1 do
        local e = log[i]
        local l = LBL[e.kind] or { e.kind, S.GRAY }
        out[#out + 1] = S.Hex(S.GRAY) .. (e.step or "") .. "|r " .. S.Hex(l[2]) .. l[1] .. "|r  " .. e.text
    end
    sim.log:SetText(#out > 0 and table.concat(out, "\n") or (S.Hex(S.GRAY) .. "Bar lines, chat, popups and alerts of the running scenario show up here, newest first.|r"))
end

-- RIDES view
local RESULT_COLOR = { paid = "|cff66ff44", failed = "|cffff6060", cancelled = "|cffffb040", left = "|cffff8040", removed = "|cffffb040" }
local function renderRides()
    local db = AzerothTaxiDB
    local GRAYc, WHITEc = S.Hex(S.GRAY), "|cffffffff"
    local function stopName(id) local s = id and AT.GetStop(id); return s and s.name or tostring(id or "?") end
    -- now
    local L = {}
    local r = AT.ride
    local net = AT.NetId and AT.NetId()
    L[#L + 1] = S.Hex(S.GOLD) .. "Taxi network|r  " .. (net and ("|cff66ff44joined|r" .. GRAYc .. " (channel " .. net .. ")|r") or "|cffff6060not joined|r")
    L[#L + 1] = AT.onlineText or (GRAYc .. "online count: click Refresh at the top|r")
    L[#L + 1] = " "
    L[#L + 1] = S.Hex(S.GOLD) .. "My ride as a passenger|r"
    if r then
        L[#L + 1] = WHITEc .. (r.how or "summon") .. " to " .. stopName(r.stop and r.stop.id) .. "|r  state: " .. S.Hex(S.GOLD) .. tostring(r.state) .. "|r"
        L[#L + 1] = GRAYc .. "running " .. math.floor(GetTime() - (r.at or GetTime())) .. " s"
            .. (r.burst and (", asked " .. (r.burst.sent or 0) .. ", users " .. (r.users or 0)) or "")
            .. (r.offers and (", offers " .. #r.offers) or "") .. "|r"
        if r.chosen then L[#L + 1] = "driver " .. WHITEc .. tostring(r.chosen.name) .. "|r  " .. AT.Money(r.chosen.price or 0) end
        if r.msg then L[#L + 1] = GRAYc .. r.msg .. "|r" end
    else
        L[#L + 1] = GRAYc .. "none|r"
    end
    L[#L + 1] = " "
    L[#L + 1] = S.Hex(S.GOLD) .. "My taxi|r  " .. (db.taxiOn and "|cff66ff44ON|r" or (GRAYc .. "off|r"))
    if #AT.host.queue == 0 then L[#L + 1] = GRAYc .. "queue empty|r" end
    for i, e in ipairs(AT.host.queue) do
        local st = e.paid and "|cff66ff44paid|r" or (e.arrived and "arrived" or (e.inGroup and "in group" or "invited"))
        L[#L + 1] = i .. ". " .. WHITEc .. tostring(e.name) .. "|r  " .. (e.kind or "summon") .. " " .. stopName(e.stop) .. "  "
            .. AT.Money(e.price or 0) .. "  " .. st .. GRAYc .. "  " .. math.floor(GetTime() - (e.at or GetTime())) .. " s|r"
    end
    L[#L + 1] = " "
    -- every taxi the addon knows about right now
    local hosts = {}
    for _, h in pairs(AT.hosts) do if GetTime() - (h.seen or 0) < C.HOST_STALE then hosts[#hosts + 1] = h end end
    table.sort(hosts, function(a, b) return (a.seen or 0) > (b.seen or 0) end)
    local ROLE = { W = "warlock", M = "mage", H = "helper" }
    L[#L + 1] = S.Hex(S.GOLD) .. "Taxis seen now (" .. #hosts .. ")|r"
    for i = 1, math.min(#hosts, 14) do
        local h = hosts[i]
        local rc = S.Hex(S.ROLE[ROLE[h.role] or "passenger"] or S.ROLE.passenger)
        L[#L + 1] = rc .. AT.Short(h.name) .. "|r " .. rc .. (ROLE[h.role] or tostring(h.role)) .. "|r " .. GRAYc .. "at|r "
            .. (h.stop and stopName(h.stop) or (GRAYc .. "unknown place|r"))
            .. "  " .. AT.StateLabel(h, true) .. (h.queue and (GRAYc .. ", queue " .. h.queue .. "|r") or "")
            .. (h.price and (", " .. AT.Money(h.price)) or "")
            .. GRAYc .. " - heard " .. math.floor(GetTime() - h.seen) .. "s ago|r"
    end
    if #hosts == 0 then L[#L + 1] = GRAYc .. "nobody seen lately - click Refresh at the top|r" end
    L[#L + 1] = " "
    -- rides done anywhere in the network (0.6.5+ players tell it when a ride ends paid)
    local done = AT.NetRides and AT.NetRides(48) or {}
    L[#L + 1] = S.Hex(S.GOLD) .. "Network rides, 48 h (" .. #done .. ")|r"
    for i = 1, math.min(#done, 8) do
        local e = done[i]
        L[#L + 1] = date("%d.%m %H:%M", e.t) .. "  " .. (e.kind == "portal" and "portal" or "summon") .. " " .. stopName(e.stop)
            .. " - " .. AT.Short(e.driver) .. GRAYc .. "  heard from " .. (e.from == "me" and "my ride" or AT.Short(e.from or "?")) .. "|r"
    end
    if #done == 0 then L[#L + 1] = GRAYc .. "none heard yet - only 0.6.5+ players tell the network|r" end
    L[#L + 1] = " "
    L[#L + 1] = GRAYc .. "Taxis online now and how they stand - not their rides. Rides of other players are not sent to you; the right side shows only your own.|r"
    dev.now:SetText(table.concat(L, "\n"))
    -- history
    local j = db.journal or {}
    local today, ok, bad = date("%Y-%m-%d"), 0, 0
    for _, e in ipairs(j) do
        if date("%Y-%m-%d", e.t) == today then if e.result == "paid" then ok = ok + 1 else bad = bad + 1 end end
    end
    dev.histSum:SetText("today: " .. ok .. " ok, " .. bad .. " not" .. ((ok + bad) > 0 and (" (" .. math.floor(ok * 100 / (ok + bad)) .. "% ok)") or "")
        .. "   wheel: scroll")
    local H = {}
    local top = #j - (dev.histOffset or 0)
    for i = top, math.max(1, top - 14), -1 do
        local e = j[i]
        local rc = RESULT_COLOR[e.result] or WHITEc
        H[#H + 1] = GRAYc .. date("%d.%m %H:%M", e.t) .. "|r  " .. (e.role == "host" and S.Hex(S.ROLE.warlock) .. "HOST|r" or S.Hex(S.ROLE.passenger) .. "RIDE|r")
            .. "  " .. (e.how or "") .. " " .. WHITEc .. stopName(e.stop) .. "|r  " .. AT.Short(e.other or "-")
            .. "  " .. AT.Money(e.paid or e.price or 0) .. "  " .. rc .. tostring(e.result) .. "|r"
            .. GRAYc .. "  " .. (e.wait or 0) .. " s" .. (e.step and ("  at " .. e.step) or "") .. "|r"
        if e.why and e.result ~= "paid" then H[#H + 1] = "      " .. GRAYc .. string.sub(tostring(e.why), 1, 120) .. "|r" end
    end
    dev.hist:SetText(#H > 0 and table.concat(H, "\n") or (GRAYc .. "No rides yet since 0.6.0. Every ride you take or give shows here, with how it ended.|r"))
end

-- REPORTS view
local function renderReports()
    local db = AzerothTaxiDB
    local GRAYc = S.Hex(S.GRAY)
    local inbox = db.inbox or {}
    local out = {}
    if not AT.IsAuthor() then
        out[#out + 1] = GRAYc .. "Reports go to the author's character. Yours:|r"
        for i = #(db.reports or {}), 1, -1 do
            local r = db.reports[i]
            out[#out + 1] = date("%d.%m %H:%M", r.t) .. "  " .. (r.got and "|cff66ff44reached the author|r" or "|cffffb040waiting - sent again at your next login|r")
                .. GRAYc .. "  tries " .. (r.tries or 0) .. "|r"
        end
        dev.repHint:SetText("")
    else
        dev.repHint:SetText(#inbox .. " report(s)   wheel: older / newer")
        local i = #inbox - (dev.repOffset or 0)
        for k = i, math.max(1, i - 2), -1 do
            local r = inbox[k]
            out[#out + 1] = S.Hex(S.GOLD) .. "#" .. k .. "  " .. date("%d.%m %H:%M", r.t) .. "  from " .. tostring(r.from) .. "|r"
            out[#out + 1] = tostring(r.text)
            out[#out + 1] = " "
        end
        if #inbox == 0 then out[#out + 1] = GRAYc .. "No reports yet. Players send them from Options > Azeroth Taxi > Report a bug.|r" end
    end
    dev.rep:SetText(table.concat(out, "\n"))
end

local function renderAddon()
    local db = AzerothTaxiDB
    local view = dev.view or "sim"
    -- only SetShown to the final state: hiding a frame, even for a moment, takes the focus away from its
    -- edit box (the Ask player box), and then the keys typed move the character
    for _, f in ipairs(dev.simFrames or {}) do f:SetShown(view == "sim") end
    dev.mainFrames[1]:SetShown(view == "live")
    for i = 2, 4 do dev.mainFrames[i]:SetShown(view == "logs") end
    for _, f in ipairs(dev.rideFrames or {}) do f:SetShown(view == "rides") end
    for _, f in ipairs(dev.repFrames or {}) do f:SetShown(view == "reports") end
    if dev.views.reports then
        local n = AzerothTaxiDB.inboxNew or 0
        dev.views.reports:SetText(n > 0 and ("Reports (" .. n .. ")") or "Reports")
    end
    for k, b in pairs(dev.views) do b:SetStyle(k == view and "on" or nil) end
    if dev.inviteBar then
        local on = _G.AzerothTaxiInviteBar and _G.AzerothTaxiInviteBar:IsShown()
        dev.inviteBar:SetStyle(on and "on" or nil)
        dev.inviteBar:SetText(on and "Invite bar: on" or "Invite bar: off")
    end
    -- the mode we are in, in plain words
    local sm = AT.sim
    local modeText, real
    if sm then
        local n = 0
        for _, sc in ipairs(AT.SimScenarios()) do if sc.key == sm.key then n = #sc.steps end end
        modeText = "|cffff80ffSIMULATION running|r - step " .. sm.i .. "/" .. n
    elseif db.testMode then
        modeText = "|cffff8040TEST MODE on|r" .. (db.testHost and (" - as " .. db.testHost) or "") .. (AT.FakeHelpers() and ", simulated helpers" or "")
    elseif AT.demo then
        modeText = "|cffff8040DEMO DATA on|r"
    else
        modeText, real = "|cff66ff44Normal use|r - everything is real", true
    end
    dev.state:SetText(modeText)
    dev.normal:SetEnabled(not real)
    if view == "sim" then renderSim() return end
    if view == "rides" then AT.Safe("rides", renderRides) return end
    if view == "reports" then AT.Safe("reports", renderReports) return end
    local test, host = db.testMode, db.testHost
    dev.btn.test:SetText(test and "Test mode: ON" or "Test mode: OFF")
    dev.btn.test:SetStyle(test and "active" or nil)
    dev.btn.lock:SetStyle(test and host == "warlock" and "active" or nil)
    dev.btn.mage:SetStyle(test and host == "mage" and "active" or nil)
    dev.btn.helpers:SetText(AT.FakeHelpers() and "Simulate helpers: ON" or "Simulate helpers: OFF")
    dev.btn.helpers:SetStyle(AT.FakeHelpers() and "active" or nil)
    dev.btn.demo:SetText(AT.demo and "Demo data: ON" or "Demo data: OFF")
    dev.btn.demo:SetStyle(AT.demo and "active" or nil)
    local st = db.stats or {}
    local keys = {}
    for k, v in pairs(st) do if type(v) == "number" then keys[#keys + 1] = k end end
    table.sort(keys)
    local lines = {}
    for _, k in ipairs(keys) do lines[#lines + 1] = k .. ": " .. WHITE .. st[k] .. "|r" end
    local book, hosts = 0, 0
    for _ in pairs(db.book) do book = book + 1 end
    for _ in pairs(AT.hosts) do hosts = hosts + 1 end
    lines[#lines + 1] = " "
    lines[#lines + 1] = "known users (book): " .. WHITE .. book .. "|r"
    lines[#lines + 1] = "hosts on the map: " .. WHITE .. hosts .. "|r"
    lines[#lines + 1] = "rides given / taken / helps: " .. WHITE .. #db.rides .. " / " .. #db.trips .. " / " .. #db.helps .. "|r"
    lines[#lines + 1] = "rules code: " .. WHITE .. AT.RulesCode() .. "|r"
    lines[#lines + 1] = "state: " .. GRAY .. AT.DebugState() .. "|r"
    if st.versions then
        lines[#lines + 1] = " "
        lines[#lines + 1] = "versions seen:"
        for v, c in pairs(st.versions) do lines[#lines + 1] = "  " .. v .. ": " .. c end
    end
    dev.counters:SetText(table.concat(lines, "\n"))
    local el = {}
    for i = #db.errors, math.max(1, #db.errors - 6), -1 do
        local e = db.errors[i]
        el[#el + 1] = "|cffff6060" .. e.first .. " x" .. (e.count or 1) .. "|r\n" .. string.sub(e.msg, 1, 160)
    end
    dev.errors:SetText(#el > 0 and table.concat(el, "\n\n") or (GRAY .. "No errors.|r"))
    local ll = {}
    local top = #db.log - (dev.logOffset or 0)
    dev.logHint:SetText((dev.logOffset or 0) > 0 and ("-" .. dev.logOffset .. "  wheel: scroll") or "wheel: scroll")
    for i = top, math.max(1, top - 40), -1 do
        local e = db.log[i]
        ll[#ll + 1] = e.t .. " " .. e.k .. " " .. tostring(e.a or "") .. " " .. tostring(e.b or "") .. " " .. tostring(e.c or "")
    end
    dev.log:SetText(table.concat(ll, "\n"))
end


-- ===========================================================================
-- Quick tour: the first time the window opens, a few words on where things are

local tour

local function buildTour()
    tour = CreateFrame("Frame", "AzerothTaxiTour", UIParent)
    tour:SetFrameStrata("FULLSCREEN_DIALOG")
    tour:SetToplevel(true)
    tour:SetFrameLevel(100)
    tour:SetAllPoints(UIParent)
    tour:EnableMouse(true)
    tour:Hide()
    local shade = tour:CreateTexture(nil, "BACKGROUND")
    shade:SetAllPoints()
    shade:SetColorTexture(0, 0, 0, 0.35)
    -- the gold frame around what we talk about
    tour.spot = CreateFrame("Frame", nil, tour)
    S.Border(tour.spot, S.GOLD)
    tour.spotGlow = tour.spot:CreateTexture(nil, "BACKGROUND")
    tour.spotGlow:SetAllPoints()
    tour.spotGlow:SetColorTexture(1, 0.82, 0.2, 0.12)
    S.Pulse(tour.spotGlow, 0.03, 0.6):Play()
    -- the words
    local box = S.Panel(tour, S.BG, S.GOLD)
    box:SetSize(320, 150)
    tour.box = box
    tour.title = S.Text(box, "GameFontNormalLarge", "", S.GOLD)
    tour.title:SetPoint("TOPLEFT", 14, -12)
    tour.count = S.Text(box, "GameFontDisableSmall", "")
    tour.count:SetPoint("TOPRIGHT", -12, -14)
    tour.text = S.Text(box, "GameFontHighlight", "", S.TEXT)
    tour.text:SetPoint("TOPLEFT", tour.title, "BOTTOMLEFT", 0, -8)
    tour.text:SetWidth(292)
    tour.text:SetJustifyH("LEFT")
    tour.text:SetSpacing(3)
    tour.next = S.Button(box, L["Next"], 90, 24, "primary")
    tour.next:SetPoint("BOTTOMRIGHT", -12, 12)
    tour.skip = S.Button(box, L["Skip"], 70, 24)
    tour.skip:SetPoint("RIGHT", tour.next, "LEFT", -6, 0)
    tour.never = CreateFrame("CheckButton", nil, box, "UICheckButtonTemplate")
    tour.never:SetSize(20, 20)
    tour.never:SetPoint("BOTTOMLEFT", 10, 14)
    local nl = S.Text(tour.never, "GameFontHighlightSmall", L["Don't show again"], S.GRAY)
    nl:SetPoint("LEFT", tour.never, "RIGHT", 2, 0)
    local function finish()
        tour:Hide()
        if tour.prevView then AzerothTaxiDB.travelView = tour.prevView; tour.prevView = nil end   -- back to the view the player had
        if tour.never:GetChecked() then AzerothTaxiDB.tourDone = true end
    end
    tour.skip:SetScript("OnClick", finish)
    -- Esc during the tour ends the tour (and only that); other keys go on to the game as usual
    tour:EnableKeyboard(true)
    -- keys go on to the game from the start (Esc alone ends the tour), so a fight never finds them swallowed
    if not (InCombatLockdown and InCombatLockdown()) then tour:SetPropagateKeyboardInput(true) end
    tour:SetScript("OnKeyDown", function(self, key)
        local free = not (InCombatLockdown and InCombatLockdown())   -- in combat the game decides about keys
        if key == "ESCAPE" then
            if free then self:SetPropagateKeyboardInput(false) end
            finish()
        elseif free then
            self:SetPropagateKeyboardInput(true)
        end
    end)
    -- the window closed under the tour: nothing left to show, end it
    win:HookScript("OnHide", function() if tour:IsShown() then tour:Hide() end end)
    tour.next:SetScript("OnClick", function()
        tour.step = tour.step + 1
        if tour.step > #tour.steps then finish() else tour.ShowStep() end
    end)
end

local function tourSteps()
    local first, last
    for _, d in ipairs(win.tabDefs) do
        if tabs[d.key]:IsShown() then first = first or tabs[d.key]; last = tabs[d.key] end
    end
    local bot = {}
    for _, b in ipairs(win.sideBtns) do
        if b:IsShown() and b.item and b.item.bottom then bot[b.item.bottom] = b end
    end
    for i = 1, 3 do bot[i] = bot[i] or win.side end
    return {
        { title = L["Sections"], text = L["The squares on the right switch sections: Where to?, Host, Help, Ratings, Stats."],
          a = first, b = last, side = "left" },
        { title = L["Tools"], text = L["The circles on the left are the tools of the open section. Hover any of them for a tip."],
          a = win.side, b = win.side, side = "right" },
        { title = L["Get a taxi"], text = L["Here you pick where to go. Click Summon me - that sends your request to taxis there."],
          a = content, b = content, side = "inside", enter = function() AzerothTaxiDB.travelView = "map"; AT.ShowTab("map") end },
        { title = L["Map or list"], text = L["The second circle on the left switches to the list: every stop in a table, with levels, zone, taxis and prices. Pick a group on the side, and click Summon me right in the row."],
          a = content, b = content, side = "inside", enter = function() AzerothTaxiDB.travelView = "list"; AT.ShowTab("map") end },
        { title = L["You are a helper"], text = L["On by default, for everyone. A warlock needs two players next to him for every summon, and many give up without them.\nWhen one near you needs a hand: a sound and HELP WANTED. Click Help, accept his invite, walk to him and click his summoning portal when the bar glows. About a minute - and you get a share of the fare. Busy? Click No thanks.\nNever in a group, a fight or a dungeon. Off in Options > Helper."],
          a = tabs.help or win, b = tabs.help or win, side = "left", enter = function() AT.ShowTab("help") end },
        { title = L["The three circles below"], text = L["How it works: a step-by-step guide with pictures.\nRoles: pick who you are today - traveller, warlock, mage or helper.\nOptions: sounds, alerts, the status bar, the light above drivers and all /taxi commands."],
          a = bot[1], b = bot[3], side = "low", enter = function() AzerothTaxiDB.travelView = "map"; AT.ShowTab("map") end },
        { title = L["That's it!"], text = L["Have fun - and see you on the road."], a = win, b = win, side = "inside" },
    }
end


local function showTourStep()
    local st = tour.steps[tour.step]
    if st.enter then AT.Safe("tour step", st.enter) end
    tour.title:SetText(st.title)
    tour.text:SetText(st.text)
    tour.count:SetText(tour.step .. " / " .. #tour.steps)
    tour.next:SetText(tour.step < #tour.steps and L["Next"] or L["Have fun!"])
    tour.box:SetHeight(math.max(150, (tonumber(tour.text:GetStringHeight()) or 0) + 96))   -- room for longer texts
    tour.spot:ClearAllPoints()
    tour.spot:SetPoint("TOPLEFT", st.a, "TOPLEFT", -5, 5)
    tour.spot:SetPoint("BOTTOMRIGHT", st.b, "BOTTOMRIGHT", 5, -5)
    tour.spot:SetShown(st.a ~= win)
    tour.box:ClearAllPoints()
    if st.side == "left" then tour.box:SetPoint("TOPRIGHT", st.a, "TOPLEFT", -14, 0)
    elseif st.side == "right" then tour.box:SetPoint("TOPLEFT", st.a, "TOPRIGHT", 14, -40)
    elseif st.side == "low" then tour.box:SetPoint("BOTTOMLEFT", st.b, "BOTTOMRIGHT", 14, 0)
    else tour.box:SetPoint("CENTER", st.a, "CENTER", 0, 0) end
end

function AT.ShowTour()
    if not win then return end
    -- The game's options can only be closed by the player (closing them from an addon is blocked).
    -- So if they are open, the tour waits and starts the moment they close.
    local function optionsOpen()
        return (SettingsPanel and SettingsPanel:IsShown()) or (InterfaceOptionsFrame and InterfaceOptionsFrame:IsShown())
            or (GameMenuFrame and GameMenuFrame:IsShown())
    end
    if optionsOpen() then
        if AT.tourWaiting then return end
        AT.tourWaiting = true
        AT.Say(L["The quick tour starts when you close the options (Esc)."])
        local ticker
        ticker = C_Timer.NewTicker(0.3, function()
            if not optionsOpen() then
                ticker:Cancel()
                AT.tourWaiting = nil
                AT.Safe("tour", AT.StartTour)
            end
        end)
    else
        AT.StartTour()
    end
end

function AT.StartTour()
    if not tour then buildTour() end
    if not win:IsShown() then AT.ShowTab("map") end
    tour.ShowStep = showTourStep
    tour.steps = tourSteps()
    tour.prevView = AzerothTaxiDB.travelView or "map"
    tour.step = 1
    tour.never:SetChecked(true)
    tour:Show()
    showTourStep()
    AT.Log("tour", "show", tour:IsVisible() and "visible" or "NOT visible",
        "win " .. tostring(win:IsVisible()) .. " box " .. tostring(tour.box:IsVisible()) .. " steps " .. #tour.steps)
end

-- ===========================================================================

function AT.BuildMain()
    buildFrame()
    buildTravel()
    buildMap()
    buildTaxi()
    buildHelp()
    buildRatings()
    buildEarnings()
    buildAddon()
    current = AzerothTaxiDB.travelView == "list" and "travel" or "map"
    for k, p in pairs(pages) do p:SetShown(k == current) end
    paintTabs()
    AT.OnRefresh(function()
        if not (win and win:IsShown()) then return end
        paintTabs()
        renderNet()
        if shown("travel") then renderTravel()
        elseif shown("map") then renderMap()
        elseif shown("taxi") then renderTaxi()
        elseif shown("help") then renderHelp()
        elseif shown("ratings") then renderRatings()
        elseif shown("earnings") then renderEarnings()
        elseif shown("addon") then renderAddon() end
    end)
end


-- /taxi dev: open the developer tab (or leave it when developer mode goes off)
function AT.ShowDevPanel(show)
    if show == false then
        if win and current == "addon" then AT.ShowTab("map") end
        return
    end
    if win then AT.ShowTab("addon") end
end
