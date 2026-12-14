-- Azeroth Taxi - the welcome screen (the three roles) and the interactive tutorial with animations

local ADDON, AT = ...
local C = AT.Config
local S = AT.Skin

local GRAY, WHITE = "|cffa9a294", "|cffffffff"
local CIRCLES = "Interface\\TargetingFrame\\UI-Classes-Circles"

local function classCoords(class)
    local t = CLASS_ICON_TCOORDS and CLASS_ICON_TCOORDS[class]
    if t then return { t[1], t[2], t[3], t[4] } end
    return class == "MAGE" and { 0.25, 0.49, 0, 0.25 } or { 0.75, 0.99, 0.25, 0.5 }
end

local function window(name, w, h, title, sub)
    local f = S.Panel(UIParent, S.BG, S.BORDER, name)
    f:SetSize(w, h)
    f:SetPoint("CENTER", 0, 40)
    f:SetFrameStrata("DIALOG")
    f:SetToplevel(true)
    f:SetMovable(true)
    f:EnableMouse(true)
    f:RegisterForDrag("LeftButton")
    f:SetClampedToScreen(true)
    f:SetScript("OnDragStart", f.StartMoving)
    f:SetScript("OnDragStop", f.StopMovingOrSizing)
    f:Hide()
    tinsert(UISpecialFrames, name)
    local head = f:CreateTexture(nil, "BACKGROUND", nil, 1)
    head:SetPoint("TOPLEFT", 1, -1); head:SetPoint("TOPRIGHT", -1, -1)
    head:SetHeight(64)
    head:SetTexture(131824)
    head:SetTexCoord(0, 1, 0.40, 0.56)
    head:SetAlpha(0.5)
    f.title = S.Text(f, "GameFontNormalHuge", title, S.GOLD)
    f.title:SetPoint("TOP", 0, -14)
    f.sub = S.Text(f, "GameFontHighlight", sub, S.HEAD)
    f.sub:SetPoint("TOP", f.title, "BOTTOM", 0, -6)
    local close = CreateFrame("Button", nil, f, "UIPanelCloseButton")
    close:SetPoint("TOPRIGHT", -4, -4)
    f.close = close
    return f
end

-- ===========================================================================
-- welcome: the three roles

local welcome

local L = AT.L

-- Short lines, easy to translate: what you do, what happens, what you get
local ROLES = {
    { key = "travel", title = L["I want to travel"], tag = L["Anywhere in Azeroth"], color = S.ROLE.passenger,
      pic = "Interface\\Icons\\INV_Misc_Map_01",
      lines = { L["Pick a place on the map."], L["A taxi invites you."], L["Pay the driver."] },
      button = L["Where to?"] },
    { key = "warlock", title = L["I am a Warlock"], tag = L["Summon and earn"], color = S.ROLE.warlock, pic = CIRCLES, coords = classCoords("WARLOCK"),
      lines = { L["Stand anywhere."], L["Two helpers click with you."], L["Passengers pay after the summon."] },
      button = L["Host a summon"] },
    { key = "mage", title = L["I am a Mage"], tag = L["Portals and earn"], color = S.ROLE.mage, pic = CIRCLES, coords = classCoords("MAGE"),
      lines = { L["Stand in a city or a zone."], L["Travellers come to you."], L["They pay before the portal."] },
      button = L["Open portals"] },
    { key = "helper", title = L["I want to help"], tag = L["On by default - any level"], color = S.ROLE.helper,
      pic = "Interface\\Icons\\INV_Misc_Coin_02",
      lines = { L["Already on for you: warlocks need 2 helpers for every summon."], L["A sound and HELP WANTED: click Help, walk to him."], L["Click his portal, earn a share of the fare."] },
      button = L["Help & earn"] },
}

local function chooseRole(key)
    local db = AzerothTaxiDB
    db.role, db.welcomed = key, true
    welcome:Hide()
    if key == "warlock" or key == "mage" then
        AT.ShowTab("taxi")
    elseif key == "helper" then
        AT.SetHelper(true)   -- the card's button says it: you become a helper now (off again in one click)
        AT.ShowTab("help")
    else
        db.travelView = "map"
        AT.ShowTab("map")
    end
end

local function buildWelcome()
    local colW, gap = 200, 10
    welcome = window("AzerothTaxiWelcome", 4 * colW + 3 * gap + 40, 470, L["Welcome to Azeroth Taxi"],
        L["Summons and portals between players. Who are you today?"])
    welcome.close:SetScript("OnClick", function() AzerothTaxiDB.welcomed = true; welcome:Hide() end)
    for i, r in ipairs(ROLES) do
        local col = CreateFrame("Button", nil, welcome)
        col:SetSize(colW, 330)
        col:SetPoint("TOPLEFT", 20 + (i - 1) * (colW + gap), -82)
        local bg = col:CreateTexture(nil, "BACKGROUND")
        bg:SetAllPoints()
        bg:SetColorTexture(0.06, 0.05, 0.04, 0.95)
        local tint = col:CreateTexture(nil, "BACKGROUND", nil, 1)
        tint:SetPoint("TOPLEFT"); tint:SetPoint("TOPRIGHT")
        tint:SetHeight(150)
        tint:SetColorTexture(r.color[1], r.color[2], r.color[3], 0.10)
        local line = col:CreateTexture(nil, "ARTWORK")
        line:SetPoint("TOPLEFT"); line:SetPoint("TOPRIGHT")
        line:SetHeight(2)
        line:SetColorTexture(r.color[1], r.color[2], r.color[3], 0.9)
        S.Border(col, S.BORDER)
        local pic = S.Round(col, 104, r.pic, r.coords or { 0.08, 0.92, 0.08, 0.92 })
        pic:SetPoint("TOP", 0, -18)
        local t = S.Text(col, "GameFontNormalLarge", L[r.title], r.color)
        t:SetPoint("TOP", pic, "BOTTOM", 0, -12)
        local tag = S.Text(col, "GameFontNormalSmall", string.upper(L[r.tag]), S.HEAD)
        tag:SetPoint("TOP", t, "BOTTOM", 0, -4)
        local prev = tag
        for n, line in ipairs(r.lines) do
            local fs = S.Text(col, "GameFontHighlight", n .. ". " .. L[line], S.TEXT)
            fs:SetPoint("TOP", prev, "BOTTOM", 0, n == 1 and -14 or -8)
            fs:SetWidth(colW - 24)
            prev = fs
        end
        local b = S.Button(col, L[r.button], colW - 40, 26)
        b:SetPoint("BOTTOM", 0, 14)
        b:SetScript("OnClick", function() chooseRole(r.key) end)
        col:SetScript("OnClick", function() chooseRole(r.key) end)
        col:SetScript("OnEnter", function() S.SetBorderColor(col, r.color, 0.9) end)
        col:SetScript("OnLeave", function() S.SetBorderColor(col, S.BORDER) end)
    end
    local how = S.Button(welcome, L["Show me how it works"], 200, 26)
    how:SetPoint("BOTTOMLEFT", 20, 18)
    how:SetScript("OnClick", function() AzerothTaxiDB.welcomed = true; welcome:Hide(); AT.ShowTutorial() end)
    local note = S.Text(welcome, "GameFontHighlightSmall", L["Stop walking, start playing: pick a place, and a warlock or a mage takes you there. Host a taxi or help with summons, and earn gold on every ride."], S.HEAD)
    note:SetPoint("BOTTOM", 0, 14)
    note:SetWidth(420)
    note:SetSpacing(2)
    local hide = CreateFrame("CheckButton", nil, welcome, "UICheckButtonTemplate")
    hide:SetSize(24, 24)
    hide:SetPoint("BOTTOMRIGHT", -190, 18)
    local hl = S.Text(hide, "GameFontHighlightSmall", L["Don't show this at login"], S.TEXT)
    hl:SetPoint("LEFT", hide, "RIGHT", 2, 0)
    hide:SetScript("OnShow", function(self) self:SetChecked(AzerothTaxiDB.hideWelcome and true or false) end)
    hide:SetScript("OnClick", function(self) AzerothTaxiDB.hideWelcome = self:GetChecked() and true or false end)
end

function AT.ShowWelcome()
    if not welcome then return end
    welcome:Show()
end

function AT.WelcomeVisible() return welcome and welcome:IsShown() and true or false end

-- ===========================================================================
-- tutorial: a stage with small animated actors, one scene per step

local tut, stage
local pool = {}

local function clearStage()
    for _, a in ipairs(pool) do
        a:Hide()
        if a.anims then for _, g in ipairs(a.anims) do g:Stop() end end
        a.anims = nil
        a:ClearAllPoints()
        a:SetAlpha(1)
    end
    stage.used = 0
end

-- An actor: a round picture, a plain icon, a coloured dot, a text or a mock button
local function actor(kind, x, y, size, a1, a2)
    stage.used = stage.used + 1
    local f = pool[stage.used]
    if not f then
        f = CreateFrame("Frame", nil, stage)
        f.round = S.Round(f, 64, nil)
        f.round:SetAllPoints()
        f.tex = f:CreateTexture(nil, "ARTWORK")
        f.tex:SetAllPoints()
        f.text = S.Text(f, "GameFontNormal", "")
        f.text:SetPoint("CENTER")
        f.btn = CreateFrame("Button", nil, f, "UIPanelButtonTemplate")
        f.btn:SetAllPoints()
        f.btn:EnableMouse(false)
        pool[stage.used] = f
    end
    f.round:Hide(); f.tex:Hide(); f.text:Hide(); f.btn:Hide()
    f:SetFrameLevel(stage:GetFrameLevel() + stage.used)
    f:SetSize(size or 48, size or 48)
    f:SetPoint("CENTER", stage, "BOTTOMLEFT", x, y)
    if kind == "portrait" then
        f.round:Show()
        if a1 == "player" then
            SetPortraitTexture(f.round.pic, "player")
            f.round.pic:SetTexCoord(0, 1, 0, 1)
        else
            f.round.pic:SetTexture(a1)
            f.round.pic:SetTexCoord(unpack(a2 or { 0.08, 0.92, 0.08, 0.92 }))
        end
    elseif kind == "icon" then
        f.tex:Show()
        f.tex:SetTexture(a1)
        f.tex:SetTexCoord(unpack(a2 or { 0.08, 0.92, 0.08, 0.92 }))
        f.tex:SetVertexColor(1, 1, 1)
    elseif kind == "dot" then
        f.tex:Show()
        f.tex:SetTexture(S.DOT)
        f.tex:SetTexCoord(0, 1, 0, 1)
        f.tex:SetVertexColor(a1[1], a1[2], a1[3])
    elseif kind == "text" then
        f.text:Show()
        f.text:SetFontObject(a2 or GameFontNormal)
        f.text:SetText(a1)
        f:SetSize(260, 20)
    elseif kind == "button" then
        f.btn:Show()
        f.btn:SetText(a1)
        local fs = f.btn:GetFontString()
        if a2 == "fel" then fs:SetTextColor(0.55, 1, 0.45) else fs:SetTextColor(1, 0.82, 0) end
        if a2 == "on" then f.btn:LockHighlight() else f.btn:UnlockHighlight() end
        f:SetSize(math.max(110, fs:GetStringWidth() + 34), 26)
    end
    f:Show()
    return f
end

local function anim(f, setup, loop)
    local g = f:CreateAnimationGroup()
    setup(g)
    g:SetLooping(loop == false and "NONE" or "REPEAT")
    f.anims = f.anims or {}
    f.anims[#f.anims + 1] = g
    g:Play()
    return g
end

-- move by dx, dy over dur after delay, then hold; the loop restarts the scene
local function move(f, dx, dy, dur, delay, hold)
    return anim(f, function(g)
        local t = g:CreateAnimation("Translation")
        t:SetOffset(dx, dy); t:SetDuration(dur); t:SetStartDelay(delay or 0); t:SetSmoothing("IN_OUT"); t:SetOrder(1)
        local h = g:CreateAnimation("Alpha")
        h:SetFromAlpha(1); h:SetToAlpha(1); h:SetDuration(hold or 1.2); h:SetOrder(2)
    end)
end

local function pulse(f, minA, dur)
    return anim(f, function(g)
        local a = g:CreateAnimation("Alpha"); a:SetFromAlpha(1); a:SetToAlpha(minA or 0.3); a:SetDuration(dur or 0.6); a:SetOrder(1)
        local b = g:CreateAnimation("Alpha"); b:SetFromAlpha(minA or 0.3); b:SetToAlpha(1); b:SetDuration(dur or 0.6); b:SetOrder(2)
    end)
end

local function grow(f, scale, dur)
    return anim(f, function(g)
        local a = g:CreateAnimation("Scale"); a:SetScale(scale, scale); a:SetDuration(dur or 0.6); a:SetOrder(1); a:SetSmoothing("IN_OUT")
        local b = g:CreateAnimation("Scale"); b:SetScale(1 / scale, 1 / scale); b:SetDuration(dur or 0.6); b:SetOrder(2); b:SetSmoothing("IN_OUT")
    end)
end

local function spin(f, dur)
    return anim(f, function(g)
        local r = g:CreateAnimation("Rotation"); r:SetDegrees(-360); r:SetDuration(dur or 4); r:SetOrder(1)
    end)
end

-- fade out, wait, fade in (someone vanishing here and appearing there)
local function blink(f, outAt, inAt, inverse)
    return anim(f, function(g)
        local w = g:CreateAnimation("Alpha"); w:SetFromAlpha(inverse and 0 or 1); w:SetToAlpha(inverse and 0 or 1); w:SetDuration(outAt); w:SetOrder(1)
        local a = g:CreateAnimation("Alpha"); a:SetFromAlpha(inverse and 0 or 1); a:SetToAlpha(inverse and 1 or 0); a:SetDuration(0.6); a:SetOrder(2)
        local h = g:CreateAnimation("Alpha"); h:SetFromAlpha(inverse and 1 or 0); h:SetToAlpha(inverse and 1 or 0); h:SetDuration(inAt); h:SetOrder(3)
    end)
end

-- a dot that flies from one point to another again and again
local function courier(x1, y1, x2, y2, color, delay, dur)
    local d = actor("dot", x1, y1, 12, color)
    anim(d, function(g)
        local t = g:CreateAnimation("Translation")
        t:SetOffset(x2 - x1, y2 - y1); t:SetDuration(dur or 0.9); t:SetStartDelay(delay or 0); t:SetOrder(1)
        local a = g:CreateAnimation("Alpha"); a:SetFromAlpha(1); a:SetToAlpha(0); a:SetDuration(0.2); a:SetOrder(2)
        local h = g:CreateAnimation("Alpha"); h:SetFromAlpha(0); h:SetToAlpha(0); h:SetDuration(1.0); h:SetOrder(3)
    end)
    return d
end

local WARLOCK = { CIRCLES, classCoords("WARLOCK") }
local HELPER = { "Interface\\Icons\\INV_Misc_Coin_02" }
local PORTAL = "Interface\\Icons\\Spell_Shadow_Twilight"
local MPORTAL = "Interface\\Icons\\Spell_Arcane_PortalOrgrimmar"
local COIN = "Interface\\Icons\\INV_Misc_Coin_01"
local CURSOR = "Interface\\CURSOR\\Point"
local STEP_TIME = 5   -- seconds per step on autoplay

local function portrait(who, x, y, size)
    if who == "player" then return actor("portrait", x, y, size or 56, "player") end
    if who == "warlock" then return actor("portrait", x, y, size or 56, WARLOCK[1], WARLOCK[2]) end
    if who == "mage" then return actor("portrait", x, y, size or 56, CIRCLES, classCoords("MAGE")) end
    return actor("portrait", x, y, size or 48, HELPER[1])
end

local function caption(text, x, y, color, font)
    local t = actor("text", x, y, nil, text, font or GameFontHighlight)
    if color then t.text:SetTextColor(color[1], color[2], color[3]) else t.text:SetTextColor(S.GOLD[1], S.GOLD[2], S.GOLD[3]) end
    return t
end

-- a helper with a small label under him, so nobody takes him for a coin
local function helperAt(x, y, size)
    local h = portrait("helper", x, y, size or 40)
    caption(L["helper"], x, y - (size or 40) / 2 - 9, S.ROLE.helper, GameFontHighlightSmall)
    return h
end

-- An example button: a cursor flies to it and clicks (a ring pops), so it reads as "you will click this",
-- not as a button of this window.
local function demoButton(x, y, text, style)
    local b = actor("button", x, y, nil, text, style)
    b:SetAlpha(0.95)
    local ring = actor("dot", x, y, 30, S.GOLD); ring:SetAlpha(0)
    anim(ring, function(g)
        local w = g:CreateAnimation("Alpha"); w:SetFromAlpha(0); w:SetToAlpha(0); w:SetDuration(1.3); w:SetOrder(1)
        local a = g:CreateAnimation("Alpha"); a:SetFromAlpha(0.6); a:SetToAlpha(0); a:SetDuration(0.5); a:SetOrder(2)
        local s = g:CreateAnimation("Scale"); s:SetScale(3, 1.4); s:SetDuration(0.5); s:SetOrder(2)
        local h = g:CreateAnimation("Alpha"); h:SetFromAlpha(0); h:SetToAlpha(0); h:SetDuration(1.0); h:SetOrder(3)
    end)
    local cur = actor("icon", x - 110, y - 60, 26, CURSOR, { 0, 1, 0, 1 })
    move(cur, 110 + 8, 60 - 8, 1.2, 0.1, 1.6)
    caption(GRAY .. L["(example)"] .. "|r", x, y - 24, S.GRAY, GameFontDisableSmall)
    return b
end

local function portalScene(px, py, mage)
    local glow = actor("dot", px, py or 130, 110, mage and S.ROLE.mage or S.ROLE.warlock); glow:SetAlpha(0.35); pulse(glow, 0.15, 0.8)
    local p = actor("icon", px, py or 130, 64, mage and MPORTAL or PORTAL); spin(p, 5)
    return p
end

-- the map and the list, small (the first step of travelling)
local function mapAndList()
    local m = stage.demo
    if not m then
        m = CreateFrame("Frame", nil, stage)
        m:SetAllPoints()
        m.map = S.MapThumb(m, 230, 160)
        m.map:SetPoint("TOPLEFT", 16, -16)
        S.Border(m.map, S.BORDER)
        m.pins = {}
        for i, pos in ipairs({ { 120, -40, "ready" }, { 150, -90, "partial" }, { 80, -110, "none" }, { 170, -60, "mage" } }) do
            local d = S.Dot(m.map, 11)
            d:SetPoint("CENTER", m.map, "TOPLEFT", pos[1], pos[2])
            d:SetStatus(pos[3])
            m.pins[i] = d
        end
        m.list = S.Panel(m, { 0.03, 0.03, 0.03, 0.9 })
        m.list:SetPoint("TOPLEFT", m.map, "TOPRIGHT", 14, 0)
        m.list:SetSize(250, 160)
        local rows = { { "ready", "Orgrimmar", "2 ready" }, { "partial", "Ragefire Chasm", "needs helpers" },
                       { "mage", "Undercity", "1 mage" }, { "none", "Wailing Caverns", "-" } }
        for i, r in ipairs(rows) do
            local d = S.Dot(m.list, 10)
            d:SetPoint("TOPLEFT", 10, -14 - (i - 1) * 34)
            d:SetStatus(r[1])
            local t = S.Text(m.list, "GameFontNormal", r[2], S.GOLD)
            t:SetPoint("LEFT", d, "RIGHT", 8, 6)
            local i2 = S.Text(m.list, "GameFontHighlightSmall", L[r[3]], S.TEXT)
            i2:SetPoint("TOPLEFT", t, "BOTTOMLEFT", 0, -1)
        end
        stage.demo = m
    end
    m.map:SetMap(1414, 1)
    m:Show()
end

local TRACKS = {
    passenger = {
        title = L["Travel"],
        steps = {
            { title = L["Pick where to go"],
              text = L["Open Azeroth Taxi (minimap button or /taxi). Pick a city or a dungeon on the map or in the list, and click Summon me."],
              scene = function()
                  mapAndList()
                  demoButton(440, 26, L["Summon me"])
              end },
            { title = L["The addon finds a taxi"],
              text = L["It asks the warlocks and mages there with hidden messages - nothing shows in anyone's chat - and takes the best offer."],
              scene = function()
                  portrait("player", 70, 130)
                  local who = { { "warlock", 210 }, { "mage", 150 }, { "warlock", 90 }, { "mage", 30 } }
                  for i, w in ipairs(who) do
                      portrait(w[1], 420, w[2] + 10, 44)
                      courier(100, 130, 395, w[2] + 10, S.GOLD, (i - 1) * 0.3)
                  end
                  local ok = actor("dot", 452, 160, 14, S.STATUS.ready); pulse(ok, 0.2, 0.4)
                  caption(L["hidden messages"], 240, 210, S.GRAY)
              end },
            { title = L["Join the taxi"],
              text = L["The taxi invites you and the invite is accepted for you. A warlock comes with two helpers; a mage comes alone - walk to him."],
              scene = function()
                  portrait("warlock", 230, 170, 48)
                  helperAt(300, 170, 40); helperAt(370, 170, 40)
                  local me = portrait("player", 80, 60, 46); move(me, 360, 110, 1.4, 0.4, 1.6)
                  caption(L["your group"], 330, 222, S.GRAY)
                  portrait("mage", 200, 60, 40); caption(L["or a mage"], 200, 30, S.ROLE.mage, GameFontHighlightSmall)
              end },
            { title = L["Summon or portal"],
              text = L["Warlock: accept the summon when it pops up. Mage: click his portal. The bar glows to tell you."],
              scene = function()
                  portalScene(150, 140)
                  portrait("warlock", 150, 222, 36); helperAt(95, 80, 32); helperAt(205, 80, 32)
                  caption(L["Accept the summon"], 150, 26, S.ROLE.fel)
                  portalScene(400, 140, true)
                  portrait("mage", 400, 222, 36)
                  local me = portrait("player", 470, 90, 34); move(me, -70, 50, 1.2, 0.3, 1.4)
                  caption(L["Click the portal"], 400, 26, S.ROLE.mage)
              end },
            { title = L["Pay the driver"],
              text = L["Click Pay on the bar: the trade opens and the addon shows the fare to put in. A warlock is paid after the summon, a mage before the portal."],
              scene = function()
                  portrait("player", 90, 130); portrait("warlock", 400, 160, 44); portrait("mage", 400, 70, 44)
                  local c = actor("icon", 120, 130, 28, COIN); move(c, 240, 25, 1.0, 0.3, 1.2)
                  demoButton(240, 40, L["Pay"] .. " " .. AT.Money(AT.SummonDefault()), "primary")
              end },
            { title = L["You are a helper too"],
              text = L["On by default for everyone: a warlock needs two players next to him for every summon. When one near you needs a hand, you hear a sound and see HELP WANTED. Click Help, walk to him, click his portal when the bar glows - about a minute, and you get a share of the fare. Busy? Click No thanks. Off in Options > Helper."],
              scene = function()
                  portrait("warlock", 110, 130, 56)
                  courier(140, 130, 300, 130, S.ROLE.helper, 0)
                  local t = caption(L["HELP WANTED"], 360, 200, S.ROLE.helper); pulse(t, 0.3, 0.5)
                  demoButton(330, 120, L["Help"], "primary")
                  actor("button", 450, 120, nil, L["No thanks"]):SetAlpha(0.8)
                  local _, _, helper = AT.SplitSummon(AT.SummonDefault())
                  local plus = caption("+" .. AT.Money(helper), 360, 60, S.GOLD); pulse(plus, 0.2, 0.5)
              end },
        },
    },
    host = {
        title = L["Host summons"],
        steps = {
            { title = L["Open Host a taxi"],
              text = L["Your checklist: you are a warlock, you have Soul Shards, two helpers, your group. Every line must be green."],
              scene = function()
                  portrait("warlock", 90, 130, 64)
                  local rows = { { L["Soul Shards"], S.STATUS.ready }, { L["Two helpers"], S.STATUS.partial }, { L["Group"], S.STATUS.ready } }
                  for i, r in ipairs(rows) do
                      local d = actor("dot", 210, 200 - (i - 1) * 50, 16, r[2])
                      caption(r[1], 330, 200 - (i - 1) * 50)
                      if i == 2 then pulse(d, 0.3, 0.5) end
                  end
              end },
            { title = L["Find helpers"],
              text = L["Click Find helpers. Players with Azeroth Taxi in your zone get your request and come to you."],
              scene = function()
                  portrait("warlock", 140, 130, 60)
                  demoButton(140, 40, L["Find helpers"])
                  local h1 = helperAt(460, 190, 40); move(h1, -230, -20, 1.2, 0.4, 1.6)
                  local h2 = helperAt(460, 80, 40); move(h2, -230, 20, 1.2, 0.8, 1.2)
              end },
            { title = L["Start hosting"],
              text = L["All green? Start hosting. Your taxi shows on everyone's map - away from a stop it becomes your own stop."],
              scene = function()
                  portrait("warlock", 110, 130, 64)
                  helperAt(60, 60, 30); helperAt(160, 60, 30)
                  demoButton(360, 130, L["Start hosting"], "primary")
              end },
            { title = L["Passengers come"],
              text = L["A passenger who wants your stop gets your offer and is invited by itself. You hear a sound."],
              scene = function()
                  portrait("warlock", 120, 130, 60)
                  local p = portrait("player", 470, 130, 50); move(p, -230, 0, 1.3, 0.2, 1.4)
                  caption(L["Passenger"] .. ": " .. AT.Money(AT.SummonDefault()), 300, 200, S.GOLD)
              end },
            { title = L["Summon"],
              text = L["Click the green Summon button above the bar. It casts the ritual on the next passenger; your helpers click the portal."],
              scene = function()
                  portalScene(330)
                  local b = demoButton(110, 200, L["Summon"] .. " Gromlok", "fel")
                  helperAt(260, 70, 36); helperAt(400, 70, 36)
                  local there = portrait("player", 330, 130, 40); blink(there, 1.2, 1.4, true)
              end },
            { title = L["Get paid, share fairly"],
              text = L["The passenger pays you by trade. You keep two thirds; the helpers share one third - it waits in Earnings until you pay it."],
              scene = function()
                  portrait("player", 70, 150, 46); portrait("warlock", 250, 150, 56)
                  helperAt(430, 200, 36); helperAt(430, 90, 36)
                  local c = actor("icon", 95, 150, 26, COIN); move(c, 140, 0, 0.9, 0.1, 1.8)
                  local c1 = actor("icon", 280, 160, 20, COIN); move(c1, 130, 40, 0.9, 1.1, 0.8)
                  local c2 = actor("icon", 280, 140, 20, COIN); move(c2, 130, -50, 0.9, 1.1, 0.8)
                  local _, lock, helper = AT.SplitSummon(AT.SummonDefault())
                  caption(L["you"] .. " " .. AT.Money(lock) .. " - " .. L["each helper"] .. " " .. AT.Money(helper), 250, 40, S.GOLD)
              end },
        },
    },
    mage = {
        title = L["Host portals"],
        steps = {
            { title = L["Learn portals, carry runes"],
              text = L["Portals to the capitals come at level 40. Each costs a Rune of Portals - none with Reagent Economy."],
              scene = function()
                  portrait("mage", 120, 130, 70)
                  actor("icon", 300, 150, 44, "Interface\\Icons\\Spell_Arcane_PortalOrgrimmar")
                  actor("icon", 360, 150, 44, "Interface\\Icons\\Spell_Arcane_PortalUnderCity")
                  actor("icon", 420, 150, 44, "Interface\\Icons\\Spell_Arcane_PortalThunderBluff")
                  caption("Rune of Portals x 10", 360, 90, S.ROLE.mage)
              end },
            { title = L["Start portals"],
              text = L["Open Host a taxi. All green? Click Start portals. Travellers in your zone get your offer."],
              scene = function()
                  portrait("mage", 110, 130, 60)
                  demoButton(330, 150, L["Start portals"], "primary")
                  local p = portrait("player", 480, 60, 40); move(p, -150, 0, 1.3, 0.3, 1.4)
              end },
            { title = L["Get paid first"],
              text = L["The traveller walks to you and pays by trade before the portal opens - you never lose a rune."],
              scene = function()
                  portrait("player", 120, 130, 50); portrait("mage", 380, 130, 56)
                  local c = actor("icon", 150, 130, 28, COIN); move(c, 200, 0, 1.0, 0.3, 1.4)
                  local plus = caption("+" .. AT.Money(AT.PortalDefault()), 380, 190, S.GOLD); pulse(plus, 0.2, 0.5)
              end },
            { title = L["Open the portal"],
              text = L["Click the blue Portal button above the bar: it casts the portal paid travellers want. One portal takes them all."],
              scene = function()
                  portalScene(340, 130, true)
                  demoButton(120, 200, "Portal: Orgrimmar (2)")
                  local t1 = portrait("player", 240, 70, 40); blink(t1, 1.0, 1.6)
                  local t2 = portrait("player", 440, 70, 40); blink(t2, 1.3, 1.3)
              end },
        },
    },
    helper = {
        title = L["Help & earn"],
        steps = {
            { title = L["You are a helper - on by default"],
              text = L["Any class, any level, everyone with the addon. Warlocks need two players next to them for every summon, and the warlocks near you see you. Nothing to do until one calls; off in Options > Helper."],
              scene = function()
                  helperAt(120, 140, 70)
                  demoButton(340, 140, L["Become a helper"])
              end },
            { title = L["A warlock calls you"],
              text = L["You hear a sound and the bar glows: Helper wanted. Click Help - you join his group."],
              scene = function()
                  portrait("warlock", 110, 130, 56)
                  courier(140, 130, 300, 130, S.ROLE.helper, 0)
                  local t = caption(L["Helper wanted"], 360, 200, S.ROLE.helper); pulse(t, 0.3, 0.5)
                  demoButton(360, 120, L["Help"], "primary")
              end },
            { title = L["Walk to him"],
              text = L["He is in your group, so you see him on the map. Stand next to him and wait."],
              scene = function()
                  portrait("warlock", 380, 130, 56)
                  local h = helperAt(80, 130, 46); move(h, 230, 0, 1.4, 0.3, 1.5)
              end },
            { title = L["Click the portal"],
              text = L["When the bar glows Click the summoning portal now, right-click the portal and stand still."],
              scene = function()
                  portalScene(330)
                  local cur = actor("icon", 120, 60, 26, CURSOR, { 0, 1, 0, 1 }); move(cur, 200, 60, 1.0, 0.2, 1.5)
                  local t = caption(L["Click the summoning portal now!"], 200, 215, S.ROLE.fel); pulse(t, 0.3, 0.4)
              end },
            { title = L["Get your share"],
              text = L["For every summon you helped, you get half of the helpers' third. The warlock pays you by trade."],
              scene = function()
                  portrait("warlock", 120, 130, 56); helperAt(380, 130, 50)
                  local c = actor("icon", 150, 130, 26, COIN); move(c, 200, 0, 1.0, 0.3, 1.4)
                  local _, _, helper = AT.SplitSummon(AT.SummonDefault())
                  local plus = caption("+" .. AT.Money(helper), 380, 195, S.GOLD); pulse(plus, 0.2, 0.5)
              end },
        },
    },
}

local TRACK_ORDER = { "passenger", "host", "mage", "helper" }
local MAX_STEPS = 6

local function showStep()
    local track = TRACKS[tut.track]
    local step = track.steps[tut.step]
    clearStage()
    if stage.demo then stage.demo:Hide() end
    AT.Safe("tutorial scene", step.scene)
    tut.stepAt = GetTime()
    tut.stepTitle:SetText(tut.step .. ". " .. L[step.title])
    tut.stepText:SetText(L[step.text])
    tut.back:SetEnabled(tut.step > 1)
    tut.next:SetText(tut.step < #track.steps and L["Next"] or L["Got it"])
    for i, b in ipairs(tut.stepBtns) do
        local s = track.steps[i]
        b:SetShown(s ~= nil)
        if s then
            b.label:SetText(i .. ". " .. L[s.title])
            b.bg:SetColorTexture(i == tut.step and 0.26 or 0, i == tut.step and 0.19 or 0, i == tut.step and 0.08 or 0, i == tut.step and 1 or 0)
        end
    end
    for key, b in pairs(tut.trackBtns) do b:SetStyle(key == tut.track and "on" or nil) end
    for i, d in ipairs(tut.dots) do
        d:SetShown(i <= #track.steps)
        d:SetVertexColor(i == tut.step and 1 or 0.4, i == tut.step and 0.82 or 0.35, i == tut.step and 0.2 or 0.3)
    end
    tut.autoBox:SetChecked(tut.auto)
end

-- a click on Back, Next or a step stops the autoplay
local function manual()
    tut.auto = false
    AzerothTaxiDB.tutAuto = false
end

local function buildTutorial()
    tut = window("AzerothTaxiTutorial", 820, 520, L["How Azeroth Taxi works"], L["Pick what you want to do - step by step."])
    tut.track, tut.step = "passenger", 1
    tut.trackBtns = {}
    local x = 20
    for _, key in ipairs(TRACK_ORDER) do
        local b = S.Button(tut, L[TRACKS[key].title], 150, 26, "tab")
        b:SetPoint("TOPLEFT", x, -76)
        b:SetScript("OnClick", function() tut.track, tut.step = key, 1; showStep() end)
        tut.trackBtns[key] = b
        x = x + 154
    end
    -- the steps on the left
    local side = S.Panel(tut, S.BG2)
    side:SetPoint("TOPLEFT", 20, -110)
    side:SetSize(230, 390)
    tut.stepBtns = {}
    for i = 1, MAX_STEPS do
        local b = CreateFrame("Button", nil, side)
        b:SetSize(214, 30)
        b:SetPoint("TOPLEFT", 8, -8 - (i - 1) * 34)
        b.bg = b:CreateTexture(nil, "BACKGROUND")
        b.bg:SetAllPoints()
        b.label = S.Text(b, "GameFontNormal", "", S.GOLD)
        b.label:SetPoint("LEFT", 8, 0)
        b.label:SetWidth(200)
        b.label:SetJustifyH("LEFT")
        b.label:SetWordWrap(false)
        b:SetScript("OnClick", function() manual(); tut.step = i; showStep() end)
        tut.stepBtns[i] = b
    end
    -- the stage
    stage = S.Panel(tut, { 0.02, 0.02, 0.03, 1 })
    stage:SetPoint("TOPLEFT", side, "TOPRIGHT", 12, 0)
    stage:SetSize(540, 250)
    stage:SetClipsChildren(true)
    stage.used = 0
    local floor = stage:CreateTexture(nil, "BACKGROUND", nil, 1)
    floor:SetAllPoints()
    floor:SetTexture(131824)
    floor:SetTexCoord(0.1, 0.9, 0.3, 0.7)
    floor:SetAlpha(0.18)
    tut.stepTitle = S.Text(tut, "GameFontNormalLarge", "", S.GOLD)
    tut.stepTitle:SetPoint("TOPLEFT", stage, "BOTTOMLEFT", 2, -12)
    tut.stepText = S.Text(tut, "GameFontHighlight", "", S.TEXT)
    tut.stepText:SetPoint("TOPLEFT", tut.stepTitle, "BOTTOMLEFT", 0, -6)
    tut.stepText:SetWidth(536)
    tut.stepText:SetJustifyH("LEFT")
    tut.stepText:SetSpacing(3)
    tut.back = S.Button(tut, L["Back"], 90, 26)
    tut.back:SetPoint("BOTTOMLEFT", stage, "BOTTOMLEFT", 0, -132)
    tut.back:SetScript("OnClick", function() manual(); tut.step = math.max(1, tut.step - 1); showStep() end)
    tut.next = S.Button(tut, L["Next"], 90, 26, "primary")
    tut.next:SetPoint("BOTTOMRIGHT", stage, "BOTTOMRIGHT", 0, -132)
    tut.next:SetScript("OnClick", function()
        manual()
        local n = #TRACKS[tut.track].steps
        if tut.step < n then tut.step = tut.step + 1; showStep()
        else
            tut:Hide()
            AT.ShowTab(tut.track == "passenger" and "map" or (tut.track == "helper" and "help" or "taxi"))
        end
    end)
    tut.dots = {}
    for i = 1, MAX_STEPS do
        local d = tut:CreateTexture(nil, "OVERLAY")
        d:SetSize(10, 10)
        d:SetTexture(S.DOT)
        d:SetPoint("BOTTOM", stage, "BOTTOM", (i - 3.5) * 16, -122)
        tut.dots[i] = d
    end
    -- autoplay: the steps go by themselves; off with this box or any step click
    tut.autoBox = CreateFrame("CheckButton", nil, tut, "UICheckButtonTemplate")
    tut.autoBox:SetSize(22, 22)
    tut.autoBox:SetPoint("BOTTOM", stage, "BOTTOM", -40, -150)
    local al = S.Text(tut.autoBox, "GameFontHighlightSmall", L["Autoplay"], S.TEXT)
    al:SetPoint("LEFT", tut.autoBox, "RIGHT", 2, 0)
    tut.autoBox:SetScript("OnClick", function(self)
        tut.auto = self:GetChecked() and true or false
        AzerothTaxiDB.tutAuto = tut.auto
        tut.stepAt = GetTime()
    end)
    tut.auto = AzerothTaxiDB.tutAuto ~= false
    C_Timer.NewTicker(0.25, function()
        if not (tut:IsShown() and tut.auto and tut.stepAt) then return end
        if GetTime() - tut.stepAt < STEP_TIME then return end
        local n = #TRACKS[tut.track].steps
        if tut.step < n then tut.step = tut.step + 1 else tut.step = 1 end
        AT.Safe("tutorial", showStep)
    end)
    tut:SetScript("OnHide", clearStage)
end

function AT.ShowTutorial(track)
    if not tut then return end
    if track and TRACKS[track] then tut.track, tut.step = track, 1 end
    tut.auto = AzerothTaxiDB.tutAuto ~= false
    tut:Show()
    showStep()
end

function AT.BuildWelcome()
    buildWelcome()
    buildTutorial()
end
