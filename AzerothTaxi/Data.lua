-- Azeroth Taxi - taxi stops: the capitals and every dungeon and raid entrance of WoW Forever
--
-- id       travels in the hidden messages: never change an existing id, only add new ones
-- map, x, y  the zone map the entrance stands on and its position there (0..1)
-- zone     the zone's English name (the /who fallback); the client's own name comes from the map
-- faction  "Horde" / "Alliance" when only one side can stand there; nil = both
-- territory  "Horde", "Alliance" or "Contested" (the icon in the table)
-- art      the game's own loading screen (a FileDataID) or an icon path
-- Levels and entrance positions: the Forever dungeon guides (QuestieDB Forever, Warcraft Tavern).

local ADDON, AT = ...

local ICON = "Interface\\Icons\\"
local LOADSCREEN = "Interface\\Glues\\LoadingScreens\\"   -- the game's loading screens by path (battlegrounds)

AT.Stops = {
    -- Capitals
    { id = "org", name = "Orgrimmar", kind = "city", map = 1454, x = 0.50, y = 0.50, zone = "Orgrimmar",
      faction = "Horde", territory = "Horde", icon = ICON .. "Spell_Arcane_TeleportOrgrimmar" },
    { id = "uc", name = "Undercity", kind = "city", map = 1458, x = 0.50, y = 0.50, zone = "Undercity",
      faction = "Horde", territory = "Horde", icon = ICON .. "Spell_Arcane_TeleportUnderCity" },
    { id = "tb", name = "Thunder Bluff", kind = "city", map = 1456, x = 0.50, y = 0.50, zone = "Thunder Bluff",
      faction = "Horde", territory = "Horde", icon = ICON .. "Spell_Arcane_TeleportThunderBluff" },
    { id = "sw", name = "Stormwind", kind = "city", map = 1453, x = 0.50, y = 0.50, zone = "Stormwind City",
      faction = "Alliance", territory = "Alliance", icon = ICON .. "Spell_Arcane_TeleportStormWind" },
    { id = "if", name = "Ironforge", kind = "city", map = 1455, x = 0.50, y = 0.50, zone = "Ironforge",
      faction = "Alliance", territory = "Alliance", icon = ICON .. "Spell_Arcane_TeleportIronForge" },
    { id = "dar", name = "Darnassus", kind = "city", map = 1457, x = 0.50, y = 0.50, zone = "Darnassus",
      faction = "Alliance", territory = "Alliance", icon = ICON .. "Spell_Arcane_TeleportDarnassus" },

    -- Dungeons (sorted by level)
    { id = "hall", name = "Hall of Thanes", kind = "dungeon", min = 13, max = 20, map = 1455, x = 0.276, y = 0.478,
      zone = "Ironforge", faction = "Alliance", territory = "Alliance", art = 7963781, new = true },
    { id = "rfc", name = "Ragefire Chasm", kind = "dungeon", min = 13, max = 18, map = 1454, x = 0.526, y = 0.490,
      zone = "Orgrimmar", faction = "Horde", territory = "Horde", art = 131862 },
    { id = "lord", name = "Ruins of Lordaeron", kind = "dungeon", min = 15, max = 22, map = 1420, x = 0.634, y = 0.674,
      zone = "Tirisfal Glades", territory = "Horde", art = 7963782, new = true },
    { id = "dm", name = "The Deadmines", kind = "dungeon", min = 17, max = 26, map = 1436, x = 0.425, y = 0.717,
      zone = "Westfall", territory = "Alliance", art = 131833 },
    { id = "wc", name = "Wailing Caverns", kind = "dungeon", min = 15, max = 24, map = 1413, x = 0.460, y = 0.364,
      zone = "The Barrens", territory = "Horde", art = 131882 },
    { id = "sfk", name = "Shadowfang Keep", kind = "dungeon", min = 20, max = 30, map = 1421, x = 0.448, y = 0.678,
      zone = "Silverpine Forest", territory = "Horde", art = 131869 },
    { id = "bfd", name = "Blackfathom Deeps", kind = "dungeon", min = 24, max = 32, map = 1440, x = 0.145, y = 0.142,
      zone = "Ashenvale", territory = "Contested", art = 131823 },
    { id = "stk", name = "The Stockade", kind = "dungeon", min = 25, max = 29, map = 1453, x = 0.524, y = 0.700,
      zone = "Stormwind City", faction = "Alliance", territory = "Alliance", art = 131870 },
    { id = "exc", name = "Excavation Site", kind = "dungeon", min = 26, max = 33, map = 1437, x = 0.478, y = 0.562,
      zone = "Wetlands", territory = "Contested", art = 7963777, new = true },
    { id = "dal", name = "City of Dalaran", kind = "dungeon", min = 28, max = 35, map = 1416, x = 0.085, y = 0.593,
      zone = "Alterac Mountains", territory = "Contested", art = 7963775, new = true },
    { id = "gno", name = "Gnomeregan", kind = "dungeon", min = 29, max = 38, map = 1426, x = 0.243, y = 0.398,
      zone = "Dun Morogh", territory = "Alliance", art = 131841 },
    { id = "rfk", name = "Razorfen Kraul", kind = "dungeon", min = 29, max = 38, map = 1413, x = 0.429, y = 0.902,
      zone = "The Barrens", territory = "Horde", art = 131865 },
    { id = "sm", name = "Scarlet Monastery", kind = "dungeon", min = 30, max = 46, map = 1420, x = 0.826, y = 0.338,
      zone = "Tirisfal Glades", territory = "Horde", art = 131852, note = "Graveyard, Library, Armory, Cathedral" },
    { id = "drown", name = "The Drowned City", kind = "dungeon", min = 35, max = 42, map = 1434, x = 0.214, y = 0.279,
      zone = "Stranglethorn Vale", territory = "Contested", art = 7963741, new = true, note = "Underwater, west of the Vile Reef" },
    { id = "rfd", name = "Razorfen Downs", kind = "dungeon", min = 37, max = 46, map = 1413, x = 0.490, y = 0.939,
      zone = "The Barrens", territory = "Horde", art = 131864 },
    { id = "krol", name = "Krol'dok Stronghold", kind = "dungeon", min = 40, max = 47, map = 2548, x = 0.375, y = 0.373,
      zone = "Riverglades", territory = "Contested", art = 7963780, new = true },
    { id = "ulda", name = "Uldaman", kind = "dungeon", min = 41, max = 51, map = 1418, x = 0.443, y = 0.120,
      zone = "Badlands", territory = "Contested", art = 131876 },
    { id = "zf", name = "Zul'Farrak", kind = "dungeon", min = 44, max = 54, map = 1446, x = 0.387, y = 0.200,
      zone = "Tanaris", territory = "Contested", art = 131885 },
    { id = "mara", name = "Maraudon", kind = "dungeon", min = 46, max = 55, map = 1443, x = 0.291, y = 0.625,
      zone = "Desolace", territory = "Contested", art = 131850 },
    { id = "alcaz", name = "Alcaz Prison", kind = "dungeon", min = 48, max = 55, map = 1445, x = 0.753, y = 0.141,
      zone = "Dustwallow Marsh", territory = "Contested", art = 7963734, new = true },
    { id = "st", name = "Sunken Temple", kind = "dungeon", min = 50, max = 60, map = 1435, x = 0.695, y = 0.535,
      zone = "Swamp of Sorrows", territory = "Contested", art = 131872 },
    { id = "brm", name = "Blackrock Mountain", kind = "dungeon", min = 52, max = 60, map = 1427, x = 0.348, y = 0.840,
      zone = "Searing Gorge", territory = "Contested", art = 131824, note = "Blackrock Depths, Lower and Upper Blackrock Spire" },
    { id = "dmau", name = "Dire Maul", kind = "dungeon", min = 54, max = 60, map = 1444, x = 0.590, y = 0.450,
      zone = "Feralas", territory = "Contested", art = 131835, note = "East, West, North" },
    { id = "blackmaw", name = "Blackmaw Hold", kind = "dungeon", min = 55, max = 60, map = 1447, x = 0.386, y = 0.332,
      zone = "Azshara", territory = "Contested", art = 7963784, new = true },
    { id = "scho", name = "Scholomance", kind = "dungeon", min = 58, max = 60, map = 1422, x = 0.697, y = 0.732,
      zone = "Western Plaguelands", territory = "Contested", art = 131868 },
    { id = "strat", name = "Stratholme", kind = "dungeon", min = 58, max = 60, map = 1423, x = 0.300, y = 0.150,
      zone = "Eastern Plaguelands", territory = "Contested", art = 131871, note = "Main gate (Living side)" },
    { id = "stratud", name = "Stratholme: Service Gate", kind = "dungeon", min = 58, max = 60, map = 1423, x = 0.440, y = 0.190,
      zone = "Eastern Plaguelands", territory = "Contested", art = 131871, note = "Undead side" },
    { id = "shapers", name = "Shaper's Terrace", kind = "dungeon", min = 58, max = 60, map = 1449, x = 0.481, y = 0.061,
      zone = "Un'Goro Crater", territory = "Contested", art = 7963783, new = true },

    -- Raids
    { id = "ony", name = "Onyxia's Lair", kind = "raid", min = 60, max = 60, map = 1445, x = 0.526, y = 0.768,
      zone = "Dustwallow Marsh", territory = "Contested", art = 131863, note = "40 players, opens 9 December 2026" },

    -- The Cozy Sleeping Bag quest chain (level 14+, reward item 211527): five places across both continents.
    -- Alliance and Horde do the first two in reverse order: stepA / stepH = the step for each side.
    -- note = what to click there (translated where it is shown). Mages do not portal here: warlock summons only.
    -- Source: Wowhead's Forever guide "Cozy Sleeping Bag: Quests, Locations and Rewards".
    { id = "bag_wf", name = "Alexston Farmstead", kind = "quest", min = 14, map = 1436, x = 0.370, y = 0.500,
      zone = "Westfall", territory = "Contested", icon = ICON .. "INV_Misc_Bag_EnchantedRunecloth", stepA = 1, stepH = 2,
      note = "Search the Burned-Out Remains." },
    { id = "bag_bar", name = "Burnt tower south of Camp Taurajo", kind = "quest", min = 14, map = 1413, x = 0.467, y = 0.743,
      zone = "The Barrens", territory = "Contested", icon = ICON .. "INV_Misc_Bag_EnchantedRunecloth", stepA = 2, stepH = 1,
      note = "Search the Burned-Out Remains in the tower." },
    { id = "bag_stm", name = "Abandoned camp", kind = "quest", min = 14, map = 1442, x = 0.406, y = 0.524,
      zone = "Stonetalon Mountains", territory = "Contested", icon = ICON .. "INV_Misc_Bag_EnchantedRunecloth", stepA = 3, stepH = 3,
      note = "Search the Pocket Litter and the Mound of Dirt." },
    { id = "bag_lm", name = "Loch Modan Dam", kind = "quest", min = 14, map = 1432, x = 0.494, y = 0.129,
      zone = "Loch Modan", territory = "Contested", icon = ICON .. "INV_Misc_Bag_EnchantedRunecloth", stepA = 4, stepH = 4,
      note = "Take the Eagle Figurine from the carved heads on the dam." },
    { id = "bag_tw", name = "Thoradin's Wall", kind = "quest", min = 14, map = 1424, x = 0.873, y = 0.496,
      zone = "Hillsbrad Foothills", territory = "Contested", icon = ICON .. "INV_Misc_Bag_EnchantedRunecloth", stepA = 5, stepH = 5,
      note = "Climb up with the cart and open the Messenger Bag." },
}
AT.BAG_STEPS = 5   -- the steps of the Cozy Sleeping Bag chain

-- The step of a Sleeping Bag quest stop for this character's faction (Horde: the Barrens first)
function AT.BagStep(stop)
    if not stop or stop.kind ~= "quest" then return nil end
    local faction = UnitFactionGroup and UnitFactionGroup("player")
    return faction == "Alliance" and stop.stepA or stop.stepH
end

-- Sleeping Bag quest stops on the map: on unless switched off (legend row or Options > General)
function AT.BagStopsShown()
    return not (AzerothTaxiDB and AzerothTaxiDB.bagStopsOff)
end

-- Raids announced for Forever and not in the client yet: listed, not bookable
AT.SoonRaids = {
    { name = "Barrow Deeps", note = "10 players, Mount Hyjal - opens 9 December 2026", min = 60 },
    { name = "Hyjal Summit", note = "20 players, Mount Hyjal - opens 9 December 2026", min = 60 },
}

-- Battlegrounds (WoW Forever 1.60.1): queue rides. Never in AT.Stops (those are places to travel to).
-- id travels in the hidden messages: never change an existing one. min = the lowest level the game lets in.
-- name = the English name; GetBattlefieldStatus gives the client's own (matched in BgQueue.lua).
-- art = the game's loading screen by path (a missing one falls back to the icon); Darkspear Islands: icon only.
-- pins = where each side's entrance (portal and supply officer) stands, for the map only: a pin there
-- shows the battleground; a ride is still a queue ride, nobody is summoned to it.
-- Positions: Warcraft Tavern's Forever PvP vendor guide (the supply officers stand by the portals).
AT.Battlegrounds = {
    { id = "bg_wsg", name = "Warsong Gulch", kind = "bg", min = 10, icon = ICON .. "INV_Misc_Rune_07", art = LOADSCREEN .. "LoadScreenWarsongGulch", note = "10 v 10",
      pins = { Horde = { map = 1413, x = 0.467, y = 0.084, zone = "The Barrens" },
               Alliance = { map = 1440, x = 0.616, y = 0.838, zone = "Ashenvale" } } },
    { id = "bg_ab", name = "Arathi Basin", kind = "bg", min = 20, icon = ICON .. "INV_Jewelry_Amulet_07", art = LOADSCREEN .. "LoadScreenArathiBasin", note = "15 v 15",
      pins = { Horde = { map = 1417, x = 0.736, y = 0.298, zone = "Arathi Highlands" },
               Alliance = { map = 1417, x = 0.460, y = 0.456, zone = "Arathi Highlands" } } },
    { id = "bg_dsi", name = "Darkspear Islands", kind = "bg", min = 30, icon = ICON .. "INV_BannerPVP_02", note = "15 v 15",
      pins = { Horde = { map = 1413, x = 0.651, y = 0.345, zone = "The Barrens" },
               Alliance = { map = 1413, x = 0.635, y = 0.588, zone = "The Barrens" } } },
    { id = "bg_av", name = "Alterac Valley", kind = "bg", min = 51, icon = ICON .. "INV_Jewelry_Necklace_21", art = LOADSCREEN .. "LoadScreenAlteracValley", note = "40 v 40, one bracket 51-60",
      pins = { Horde = { map = 1416, x = 0.628, y = 0.596, zone = "Alterac Mountains" },
               Alliance = { map = 1416, x = 0.396, y = 0.816, zone = "Alterac Mountains" } } },
}
AT.BgById = {}
for _, b in ipairs(AT.Battlegrounds) do AT.BgById[b.id] = b end

-- A battleground's pin for the map: its entrance on this character's side, as a stop-like table
-- (id, kind "bg", map, x, y, zone, name, min, bg). nil when it has none. Not a place to be summoned to.
local bgPins = {}
function AT.BgPin(b)
    local faction = UnitFactionGroup and UnitFactionGroup("player")
    local p = b and b.pins and (b.pins[faction] or b.pins.Horde)
    if not p then return nil end
    local key = b.id .. (faction or "")
    local pin = bgPins[key]
    if not pin then
        pin = { id = b.id, kind = "bg", bg = b, name = b.name, min = b.min, icon = b.icon, art = b.art, note = b.note,
                map = p.map, x = p.x, y = p.y, zone = p.zone, territory = faction == "Alliance" and "Alliance" or "Horde" }
        bgPins[key] = pin
    end
    return pin
end

-- Battleground pins on the map: on unless switched off (legend row or Options > General)
function AT.BgPinsShown()
    return not (AzerothTaxiDB and AzerothTaxiDB.bgPinsOff)
end

-- The bracket a level is in for a battleground: 10-19 ... 50-59, 60; Alterac Valley is one 51-60 bracket.
-- nil = too low. A group queue works only when the driver and the rider are in the same bracket.
function AT.BgBracket(bgId, level)
    local b = AT.BgById[bgId]
    level = tonumber(level) or 0
    if not b or level < b.min then return nil end
    if bgId == "bg_av" then return "51-60" end
    if level >= 60 then return "60" end
    local lo = math.floor(level / 10) * 10
    return lo .. "-" .. (lo + 9)
end

AT.StopById = {}
for _, s in ipairs(AT.Stops) do AT.StopById[s.id] = s end

-- The stops this character's faction can use
function AT.MyStops(kind)
    local faction = UnitFactionGroup("player")
    local list = {}
    for _, s in ipairs(AT.Stops) do
        if (not s.faction or s.faction == faction) and (not kind or s.kind == kind) then list[#list + 1] = s end
    end
    return list
end

-- The zone's name as this client shows it (the map's own name), else the English fallback
function AT.ZoneName(stop)
    if stop.map and C_Map and C_Map.GetMapInfo then
        local ok, info = pcall(C_Map.GetMapInfo, stop.map)
        if ok and type(info) == "table" and type(info.name) == "string" and info.name ~= "" then return info.name end
    end
    return stop.zone
end

-- The picture of a stop for a texture: loading screen (cropped to a wide strip) or icon
function AT.SetStopArt(tex, stop, wide)
    -- a path (battlegrounds) that the client cannot load: SetTexture says false - the icon instead
    local loaded = stop.art and tex:SetTexture(stop.art) ~= false
    if loaded then
        if type(stop.art) == "number" and stop.art >= 7000000 then tex:SetTexCoord(0.20, 0.80, 0.30, 0.70)   -- Forever's new screens
        else tex:SetTexCoord(0.18, 0.82, 0.30, 0.70) end
    else
        tex:SetTexture(stop.icon or "Interface\\Icons\\INV_Misc_Map_01")
        if wide then tex:SetTexCoord(0.08, 0.92, 0.30, 0.70) else tex:SetTexCoord(0.08, 0.92, 0.08, 0.92) end
    end
end
