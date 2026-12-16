-- Azeroth Taxi - "What's new": a small window shown once, on the first login after an update.
-- Each release only adds its lines to AT.CHANGELOG (short, plain, translated in the Locales).

local ADDON, AT = ...
local S = AT.Skin
local L = AT.L

-- newest first is not needed: the window sorts by version
AT.CHANGELOG = {
    ["0.6.9"] = {
        "Battleground rides: a player at a battlemaster queues you for a battleground.",
        "Ask a player nearby: a warlock asks one player to help; a yes invites him.",
        "Cozy Sleeping Bag quest stops on the map and in the list.",
    },
    ["0.7.0"] = {
        "Request a ride: name your price - warlocks and mages on call answer with a click.",
        "On call (options): warlocks and mages get ride requests for their zones while they play.",
        "This window: what changed, once after each update.",
        "The new-version reminder is more reliable and also shows in the window header.",
    },
}

local MAX_LINES = 5

local function newer(a, b) return AT.VersionNewer and AT.VersionNewer(a, b) end

-- the lines of every version after `since` up to ours, ours first
local function linesSince(since)
    local vers = {}
    for v in pairs(AT.CHANGELOG) do
        if not newer(v, AT.VERSION) and (not since or newer(v, since)) then vers[#vers + 1] = v end
    end
    table.sort(vers, function(a, b) return newer(a, b) end)
    local out = {}
    for _, v in ipairs(vers) do
        for _, line in ipairs(AT.CHANGELOG[v]) do
            if #out < MAX_LINES then out[#out + 1] = line end
        end
    end
    return out
end

local win

local function build()
    win = S.Panel(UIParent, S.BG, S.BORDER, "AzerothTaxiWhatsNew")
    win:SetSize(380, 220)
    win:SetPoint("CENTER", 0, 120)
    win:SetFrameStrata("DIALOG")
    win:SetToplevel(true)
    win:SetMovable(true)
    win:EnableMouse(true)
    win:RegisterForDrag("LeftButton")
    win:SetClampedToScreen(true)
    win:SetScript("OnDragStart", win.StartMoving)
    win:SetScript("OnDragStop", win.StopMovingOrSizing)
    win:Hide()
    tinsert(UISpecialFrames, "AzerothTaxiWhatsNew")

    local logo = S.Round(win, 34, "Interface\\AddOns\\AzerothTaxi\\Media\\logo", { 0, 1, 0, 1 })
    logo:SetPoint("TOPLEFT", 12, -10)
    win.title = S.Text(win, "GameFontNormal", "", S.GOLD)
    win.title:SetPoint("LEFT", logo, "RIGHT", 8, 0)
    win.title:SetPoint("RIGHT", -34, 0)
    win.title:SetJustifyH("LEFT")
    local close = CreateFrame("Button", nil, win, "UIPanelCloseButton")
    close:SetPoint("TOPRIGHT", -2, -2)

    local line = win:CreateTexture(nil, "ARTWORK")
    line:SetPoint("TOPLEFT", 10, -50); line:SetPoint("TOPRIGHT", -10, -50)
    line:SetHeight(1)
    line:SetColorTexture(S.BORDER[1], S.BORDER[2], S.BORDER[3], 0.8)

    win.body = S.Text(win, "GameFontHighlightSmall", "", { 0.92, 0.90, 0.84 })
    win.body:SetPoint("TOPLEFT", 16, -60)
    win.body:SetPoint("TOPRIGHT", -16, -60)
    win.body:SetJustifyH("LEFT")
    win.body:SetJustifyV("TOP")
    win.body:SetSpacing(4)

    local ok = S.Button(win, L["Close"], 90, 22)
    ok:SetPoint("BOTTOMRIGHT", -12, 10)
    ok:SetScript("OnClick", function() win:Hide() end)
    win.hint = S.Text(win, "GameFontDisableSmall", L["/taxi news shows this again."])
    win.hint:SetPoint("BOTTOMLEFT", 14, 16)
end

function AT.ShowWhatsNew(since)
    local lines = linesSince(since)
    if #lines == 0 then lines = linesSince(nil) end
    if #lines == 0 then return end
    if not win then build() end
    win.title:SetText(AT.LF("Azeroth Taxi %s - what's new", tostring(AT.VERSION)))
    local t = {}
    for _, s in ipairs(lines) do t[#t + 1] = "|cffffd100-|r  " .. L[s] end
    win.body:SetText(table.concat(t, "\n"))
    -- grow a little if a language needs more room, never past 300
    local h = 60 + (win.body:GetStringHeight() or 100) + 50
    win:SetHeight(math.max(220, math.min(300, h)))
    win:Show()
end

-- once, on the first login after an update; a new player (fresh install) gets the welcome instead
function AT.WhatsNewOnLogin(freshInstall)
    local db = AzerothTaxiDB
    local last = db.lastSeenVersion
    db.lastSeenVersion = AT.VERSION
    if freshInstall then return end
    if last and not newer(AT.VERSION, last) then return end
    C_Timer.After(6, function() AT.Safe("whatsnew", function() AT.ShowWhatsNew(last) end) end)
end
