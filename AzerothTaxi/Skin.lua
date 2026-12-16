-- Azeroth Taxi - the look: flat dark panels, thin gold borders, gold titles (in the spirit of OneForAll
-- and the Forever Dungeon Journal), and small building blocks every window uses.

local ADDON, AT = ...

local S = {}
AT.Skin = S

S.GOLD   = { 1.00, 0.82, 0.20 }
S.HEAD   = { 0.90, 0.74, 0.42 }
S.TEXT   = { 0.92, 0.90, 0.85 }
S.GRAY   = { 0.62, 0.60, 0.55 }
-- Dark stone with gold, like the game's own Legacy and Achievement windows
S.BORDER = { 0.60, 0.47, 0.24 }
S.BG     = { 0.040, 0.038, 0.037, 0.97 }
S.BG2    = { 0.068, 0.064, 0.060, 0.96 }
S.ROW    = { 0.078, 0.073, 0.068, 0.96 }
S.ROW2   = { 0.056, 0.053, 0.050, 0.96 }
S.HOVER  = { 0.20, 0.16, 0.08, 0.98 }
S.ROCK   = "Interface\\FrameGeneral\\UI-Background-Rock"

-- Role colours: ONE per role, used everywhere - bar, cards, map, lists, tooltips, ratings.
--   traveller orange, warlock purple, mage blue, helper turquoise. Gold is for titles only, and green
--   (fel) only says "ready / all good", never who someone is.
S.ROLE = {
    passenger = { 1.00, 0.55, 0.15 },
    warlock   = { 0.70, 0.45, 1.00 },
    fel       = { 0.45, 0.95, 0.30 },
    mage      = { 0.40, 0.70, 1.00 },
    helper    = { 0.35, 0.85, 0.75 },
}
S.ROLE.traveller = S.ROLE.passenger
S.ROLE.warlockDim = { 0.48, 0.31, 0.72 }   -- a warlock still gathering helpers
-- Quest stops (the Cozy Sleeping Bag chain): warm amber - not orange, orange is for travellers
S.QUEST = { 1.00, 0.80, 0.30 }   -- #ffcc4d

-- Map and table status colours: the role's colour (bright = ready, dim = not yet)
S.STATUS = {
    ready   = S.ROLE.warlock,      -- warlock with both helpers and shards
    partial = S.ROLE.warlockDim,   -- warlock waiting for helpers
    helpers = S.ROLE.helper,       -- helpers waiting, no warlock
    none    = { 0.45, 0.45, 0.45 },   -- nobody known
    demand  = S.ROLE.passenger,    -- travellers waiting
    mage    = S.ROLE.mage,         -- a mage opens portals from here
    live    = S.ROLE.fel,          -- on / connected
    quest   = S.QUEST,             -- a quest stop with nobody known there
    oncall  = S.ROLE.warlockDim,   -- warlocks on call for this zone (ride requests)
}

S.DOT = "Interface\\CharacterFrame\\TempPortraitAlphaMask"   -- a clean white disc, tinted per status

function S.Hex(c)
    return string.format("|cff%02x%02x%02x", math.floor(c[1] * 255 + 0.5), math.floor(c[2] * 255 + 0.5), math.floor(c[3] * 255 + 0.5))
end

-- A 1px border of four lines around a frame
function S.Border(f, c, alpha)
    c = c or S.BORDER
    f.borders = f.borders or {}
    local function line(p1, p2, w, h)
        local t = f:CreateTexture(nil, "BORDER")
        t:SetColorTexture(c[1], c[2], c[3], alpha or 1)
        t:SetPoint(p1); t:SetPoint(p2)
        if w then t:SetWidth(w) end
        if h then t:SetHeight(h) end
        f.borders[#f.borders + 1] = t
        return t
    end
    line("TOPLEFT", "TOPRIGHT", nil, 1)
    line("BOTTOMLEFT", "BOTTOMRIGHT", nil, 1)
    line("TOPLEFT", "BOTTOMLEFT", 1, nil)
    line("TOPRIGHT", "BOTTOMRIGHT", 1, nil)
end

function S.SetBorderColor(f, c, alpha)
    for _, t in ipairs(f.borders or {}) do t:SetColorTexture(c[1], c[2], c[3], alpha or 1) end
    if f.edge and f.edge.SetBackdropBorderColor then f.edge:SetBackdropBorderColor(c[1], c[2], c[3], alpha or 1) end
end

-- The game's own panel edge (the rounded frame of tooltips and insets), tinted: every panel of the addon
-- gets it, like the game's windows. Falls back to a thin line where the game has no backdrops.
local EDGE = { edgeFile = "Interface\\Tooltips\\UI-Tooltip-Border", edgeSize = 14, insets = { left = 3, right = 3, top = 3, bottom = 3 } }
function S.Edge(f, c)
    c = c or S.BORDER
    local ok, e = pcall(CreateFrame, "Frame", nil, f, BackdropTemplateMixin and "BackdropTemplate" or nil)
    if not ok or not e or not e.SetBackdrop then S.Border(f, c); return end
    e:SetPoint("TOPLEFT", -3, 3)
    e:SetPoint("BOTTOMRIGHT", 3, -3)
    e:SetFrameLevel(f:GetFrameLevel() + 6)
    e:EnableMouse(false)
    e:SetBackdrop(EDGE)
    e:SetBackdropBorderColor(c[1], c[2], c[3], 1)
    f.edge = e
end

-- A square icon in the frame of the game's action buttons (as in Trail Blessing)
function S.IconFrame(b, size)
    local k = size / 44
    local hasAtlas = C_Texture and C_Texture.GetAtlasInfo and C_Texture.GetAtlasInfo("UI-HUD-ActionBar-IconFrame")
    local t = b:CreateTexture(nil, "OVERLAY")
    if hasAtlas then
        t:SetAtlas("UI-HUD-ActionBar-IconFrame")
        t:SetPoint("TOPLEFT", b, "TOPLEFT", -2.45 * k, 1.9 * k)
        t:SetPoint("BOTTOMRIGHT", b, "BOTTOMRIGHT", 4.85 * k, -3.85 * k)
    else
        t:SetTexture("Interface\\Buttons\\UI-Quickslot2")
        t:SetSize(76 * k, 76 * k)
        t:SetPoint("CENTER", 0, -1 * k)
    end
    b.frameTex = t
    return t
end

-- A flat panel with a background and a gold border
function S.Panel(parent, bg, border, name)
    local f = CreateFrame("Frame", name, parent)
    f.bg = f:CreateTexture(nil, "BACKGROUND")
    f.bg:SetAllPoints()
    local c = bg or S.BG
    f.bg:SetColorTexture(c[1], c[2], c[3], c[4] or 1)
    if border ~= false then S.Edge(f, border) end
    return f
end

function S.Text(parent, font, text, color, size)
    local fs = parent:CreateFontString(nil, "OVERLAY", font or "GameFontHighlight")
    if size then
        local path, _, flags = fs:GetFont()
        fs:SetFont(path, size, flags)
    end
    if text then fs:SetText(text) end
    if color then fs:SetTextColor(color[1], color[2], color[3]) end
    return fs
end

-- Two kinds of buttons in the whole addon:
--   actions: the game's own red button (UIPanelButtonTemplate); SetStyle("on") lights it and greens the text
--   choices: tabs, like the main window's top tabs; SetStyle("on") marks the chosen one
local function blizzardButton(parent, text, w, h)
    local b = CreateFrame("Button", nil, parent, "UIPanelButtonTemplate")
    b:SetSize(w or 90, h or 22)
    b:SetText(text or "")
    b.label = b:GetFontString()
    -- the button's own art, to tint it: green = on / active, red (the game's own) = everything else
    local function art(self)
        local list = {}
        for _, k in ipairs({ "Left", "Middle", "Right", "LeftSeparator", "RightSeparator" }) do
            local t = self[k]
            if type(t) == "table" and t.SetDesaturated then list[#list + 1] = t end
        end
        if #list == 0 then
            local n = self.GetNormalTexture and self:GetNormalTexture()
            if type(n) == "table" and n.SetDesaturated then list[1] = n end
        end
        return list
    end
    function b:SetStyle(st)
        self.style = st
        local green = st == "active"
        for _, t in ipairs(art(self)) do
            t:SetDesaturated(green)
            if green then t:SetVertexColor(0.35, 0.95, 0.35) else t:SetVertexColor(1, 1, 1) end
        end
        if st == "on" then
            self:LockHighlight()
            self.label:SetTextColor(0.55, 1, 0.45)
        elseif green then
            self:UnlockHighlight()
            self.label:SetTextColor(1, 1, 1)
        else
            self:UnlockHighlight()
            self.label:SetTextColor(1, 0.82, 0)
        end
    end
    function b:Paint() end
    function b:Tip(title, tipText) self.tipTitle, self.tipText = title, tipText end
    -- the label shrinks to fit when the text is longer than the button
    function b:FitText()
        local fs = self.label
        if not fs then return end
        fs:SetFontObject(GameFontNormal)
        if fs:GetStringWidth() > self:GetWidth() - 14 then fs:SetFontObject(GameFontNormalSmall) end
        if self.style == "on" then fs:SetTextColor(0.55, 1, 0.45) elseif self.style == "active" then fs:SetTextColor(1, 1, 1) end
    end
    hooksecurefunc(b, "SetText", function(self) self:FitText() end)
    b:HookScript("OnEnter", function(self)
        if self.tipTitle then
            S.TipOwner(self, "ANCHOR_RIGHT")
            S.TipTitle(self.tipTitle)
            if self.tipText then GameTooltip:AddLine(self.tipText, 1, 1, 1, true) end
            GameTooltip:Show()
        end
    end)
    b:HookScript("OnLeave", function() GameTooltip:Hide() end)
    b:FitText()
    return b
end

local function tabButton(parent, text, w, h)
    local b = CreateFrame("Button", nil, parent)
    b:SetSize(w or 90, h or 24)
    b.bg = b:CreateTexture(nil, "BACKGROUND")
    b.bg:SetAllPoints()
    S.Border(b, S.BORDER)
    b.under = b:CreateTexture(nil, "OVERLAY")
    b.under:SetPoint("BOTTOMLEFT", 1, 1); b.under:SetPoint("BOTTOMRIGHT", -1, 1)
    b.under:SetHeight(2)
    b.under:SetColorTexture(S.GOLD[1], S.GOLD[2], S.GOLD[3], 1)
    b.label = S.Text(b, "GameFontNormal", text, S.GOLD)
    b.label:SetPoint("CENTER", 0, 1)
    local function paint(over)
        local on = b.style == "on"
        if on then b.bg:SetColorTexture(0.26, 0.19, 0.08, 1)
        elseif over then b.bg:SetColorTexture(0.20, 0.15, 0.07, 1)
        else b.bg:SetColorTexture(0.11, 0.085, 0.05, 1) end
        b.under:SetShown(on)
        b.label:SetTextColor(on and 1 or S.GOLD[1], on and 0.92 or S.GOLD[2], on and 0.6 or S.GOLD[3])
    end
    b.Paint = paint
    function b:SetText(t) self.label:SetText(t) end
    function b:SetStyle(st) self.style = st; paint(false) end
    function b:Tip(title, tipText) self.tipTitle, self.tipText = title, tipText end
    b:SetScript("OnEnter", function(self)
        paint(true)
        if self.tipTitle then
            S.TipOwner(self, "ANCHOR_RIGHT")
            S.TipTitle(self.tipTitle)
            if self.tipText then GameTooltip:AddLine(self.tipText, 1, 1, 1, true) end
            GameTooltip:Show()
        end
    end)
    b:SetScript("OnLeave", function() paint(false); GameTooltip:Hide() end)
    paint(false)
    return b
end

function S.Button(parent, text, w, h, style)
    local b
    if style == "tab" then b = tabButton(parent, text, w, h) else b = blizzardButton(parent, text, w, h) end
    -- a click on any of our buttons may ask /who (protected: needs the player's own click)
    b:HookScript("PreClick", function() if AT.MarkClick then AT.MarkClick() end end)
    return b
end

-- A round picture in a gold ring (used for roles and portraits)
function S.Round(parent, size, texture, coords)
    local f = CreateFrame("Frame", nil, parent)
    f:SetSize(size, size)
    f.pic = f:CreateTexture(nil, "ARTWORK")
    f.pic:SetPoint("TOPLEFT", size * 0.08, -size * 0.08)
    f.pic:SetPoint("BOTTOMRIGHT", -size * 0.08, size * 0.08)
    f.pic:SetTexture(texture)
    if coords then f.pic:SetTexCoord(unpack(coords)) end
    if f.CreateMaskTexture then
        pcall(function()
            local mask = f:CreateMaskTexture()
            mask:SetTexture("Interface\\CharacterFrame\\TempPortraitAlphaMask", "CLAMPTOBLACKADDITIVE", "CLAMPTOBLACKADDITIVE")
            mask:SetAllPoints(f.pic)
            f.pic:AddMaskTexture(mask)
        end)
    end
    f.ring = f:CreateTexture(nil, "OVERLAY")
    f.ring:SetAllPoints()
    f.ring:SetTexture("Interface\\AddOns\\AzerothTaxi\\Media\\round_frame")
    return f
end

-- A coloured status dot
function S.Dot(parent, size, layer)
    local edge = parent:CreateTexture(nil, layer or "OVERLAY", nil, 1)
    edge:SetTexture(S.DOT)
    edge:SetVertexColor(0, 0, 0, 0.9)
    local t = parent:CreateTexture(nil, layer or "OVERLAY", nil, 2)
    t:SetSize(size or 12, size or 12)
    t:SetTexture(S.DOT)
    edge:SetPoint("TOPLEFT", t, "TOPLEFT", -2, 2)
    edge:SetPoint("BOTTOMRIGHT", t, "BOTTOMRIGHT", 2, -2)
    t.edge = edge
    function t:SetStatus(key)
        local c = S.STATUS[key] or S.STATUS.none
        self:SetVertexColor(c[1], c[2], c[3])
    end
    return t
end

-- A round cut of a square texture (an icon in a ring): a mask where the client has them, else a
-- tighter crop so the corners show less
function S.RoundMask(parent, tex)
    local ok = pcall(function()
        local m = parent:CreateMaskTexture()
        m:SetTexture(S.DOT, "CLAMPTOBLACKADDITIVE", "CLAMPTOBLACKADDITIVE")
        m:SetAllPoints(tex)
        tex:AddMaskTexture(m)
    end)
    if not ok then tex:SetTexCoord(0.15, 0.85, 0.15, 0.85) end
    return ok
end

-- A slow pulse (alpha and size) on a region, for "look here"
function S.Pulse(region, minA, dur)
    local g = region:CreateAnimationGroup()
    local a1 = g:CreateAnimation("Alpha")
    a1:SetFromAlpha(1); a1:SetToAlpha(minA or 0.25); a1:SetDuration(dur or 0.7); a1:SetOrder(1)
    local a2 = g:CreateAnimation("Alpha")
    a2:SetFromAlpha(minA or 0.25); a2:SetToAlpha(1); a2:SetDuration(dur or 0.7); a2:SetOrder(2)
    g:SetLooping("REPEAT")
    return g
end

-- The game's colour for a dungeon's level against the player's
function S.LevelColor(level)
    if GetQuestDifficultyColor then
        local ok, c = pcall(GetQuestDifficultyColor, level)
        if ok and type(c) == "table" then return { c.r, c.g, c.b } end
    end
    return S.TEXT
end

-- The faction icon of a stop's territory
function S.SetTerritory(tex, territory)
    if territory == "Horde" then
        tex:SetTexture("Interface\\TargetingFrame\\UI-PVP-Horde"); tex:SetTexCoord(0.08, 0.58, 0.03, 0.60)
    elseif territory == "Alliance" then
        tex:SetTexture("Interface\\TargetingFrame\\UI-PVP-Alliance"); tex:SetTexCoord(0.07, 0.60, 0.03, 0.60)
    else
        tex:SetTexture("Interface\\Icons\\Ability_DualWield"); tex:SetTexCoord(0.08, 0.92, 0.08, 0.92)
    end
end

-- A small window onto a map drawn from the game's own map tiles (used for the capitals' pictures)
function S.MapThumb(parent, w, h)
    local f = CreateFrame("Frame", nil, parent)
    f:SetSize(w, h)
    f:SetClipsChildren(true)
    f.tiles, f.w, f.h = {}, w, h
    function f:SetMap(map, zoom)
        if self.map == map then return true end
        self.map = map
        for _, t in ipairs(self.tiles) do t:Hide() end
        if not (C_Map and C_Map.GetMapArtLayers) then return false end
        local ok, layers = pcall(C_Map.GetMapArtLayers, map)
        local L = ok and type(layers) == "table" and layers[1]
        if not L then return false end
        local okT, tex = pcall(C_Map.GetMapArtLayerTextures, map, 1)
        if not okT or type(tex) ~= "table" then return false end
        local scale = self.w * (zoom or 1.7) / L.layerWidth
        if L.layerHeight * scale < self.h then scale = self.h / L.layerHeight end
        local W, H = L.layerWidth * scale, L.layerHeight * scale
        local ox, oy = (self.w - W) / 2, (self.h - H) / 2
        local cols = math.ceil(L.layerWidth / L.tileWidth)
        for i, id in ipairs(tex) do
            local t = self.tiles[i]
            if not t then t = self:CreateTexture(nil, "ARTWORK"); self.tiles[i] = t end
            local col, row = (i - 1) % cols, math.floor((i - 1) / cols)
            t:ClearAllPoints()
            t:SetSize(L.tileWidth * scale, L.tileHeight * scale)
            t:SetPoint("TOPLEFT", self, "TOPLEFT", ox + col * L.tileWidth * scale, -(oy + row * L.tileHeight * scale))
            t:SetTexture(id)
            t:Show()
        end
        return true
    end
    return f
end

-- ===========================================================================
-- Tooltips: dark, with a thin gold edge and clear sections (a gold title, section headers, rows with a
-- coloured square, hints in green). Only our own tooltips get the look; it goes back to the game's
-- default when the tooltip hides or anyone else takes it.
local TIP_BG   = { 0.035, 0.035, 0.055, 0.95 }
local TIP_EDGE = { 0.60, 0.50, 0.30, 1 }
local tipBusy = false

local function tipPaint(tt, bg, edge)
    pcall(function()
        if tt.NineSlice and tt.NineSlice.SetCenterColor then
            tt.NineSlice:SetCenterColor(bg[1], bg[2], bg[3], bg[4])
            tt.NineSlice:SetBorderColor(edge[1], edge[2], edge[3], edge[4])
        elseif tt.SetBackdropColor then
            tt:SetBackdropColor(bg[1], bg[2], bg[3], bg[4])
            tt:SetBackdropBorderColor(edge[1], edge[2], edge[3], edge[4])
        end
    end)
end

local function tipRestore(tt)
    if not tt.atStyled then return end
    tt.atStyled = nil
    local ok = false
    if SharedTooltip_SetBackdropStyle and GAME_TOOLTIP_BACKDROP_STYLE_DEFAULT then
        ok = pcall(SharedTooltip_SetBackdropStyle, tt, GAME_TOOLTIP_BACKDROP_STYLE_DEFAULT)
    end
    if not ok then tipPaint(tt, { 0.09, 0.09, 0.19, 1 }, { 1, 1, 1, 1 }) end
end

if GameTooltip and GameTooltip.HookScript then
    GameTooltip:HookScript("OnHide", tipRestore)
    GameTooltip:HookScript("OnShow", function(self) if self.atStyled then tipPaint(self, TIP_BG, TIP_EDGE) end end)
    if hooksecurefunc then
        hooksecurefunc(GameTooltip, "SetOwner", function(self) if not tipBusy then tipRestore(self) end end)
    end
end

-- use instead of GameTooltip:SetOwner for every tooltip of the addon
function S.TipOwner(owner, anchor)
    tipBusy = true
    GameTooltip:SetOwner(owner, anchor or "ANCHOR_RIGHT")
    tipBusy = false
    GameTooltip.atStyled = true
    tipPaint(GameTooltip, TIP_BG, TIP_EDGE)
end

local function sq(c)   -- a small coloured square for rows
    c = c or S.GOLD
    return "|TInterface\\Buttons\\WHITE8X8:7:7:0:0:8:8:0:8:0:8:" .. math.floor(c[1] * 255) .. ":" .. math.floor(c[2] * 255) .. ":" .. math.floor(c[3] * 255) .. "|t "
end
-- the title in gold, a subtitle under it in pale gold
function S.TipTitle(text, sub, color)
    local c = color or S.GOLD
    GameTooltip:SetText(text or "", c[1], c[2], c[3])
    if sub and sub ~= "" then GameTooltip:AddLine(sub, 0.90, 0.76, 0.45) end
end
-- a section: an empty line, then its name in gold
function S.TipHead(text)
    GameTooltip:AddLine(" ")
    GameTooltip:AddLine(text, 1, 0.82, 0.2)
end
-- a row: square + label on the left, value on the right (value colour optional)
function S.TipRow(label, value, vc, sqc)
    vc = vc or S.TEXT
    if value then
        GameTooltip:AddDoubleLine(sq(sqc or vc) .. label, value, 0.80, 0.80, 0.78, vc[1], vc[2], vc[3])
    else
        GameTooltip:AddLine(sq(sqc or S.GRAY) .. label, vc[1], vc[2], vc[3], true)
    end
end
-- plain text, wrapped
function S.TipText(text, c)
    c = c or S.TEXT
    GameTooltip:AddLine(text, c[1], c[2], c[3], true)
end
-- what clicks do, in green
function S.TipHint(text)
    GameTooltip:AddLine(text, 0.45, 0.88, 0.55, true)
end
