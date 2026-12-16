-- Azeroth Taxi - economy and tuning
-- Everything a player or the author may want to change lives in this one file.
-- Money is in copper: 1 silver = 100, 1 gold = 10000.

local ADDON, AT = ...
AT.Config = {
    -- Development build: test mode and "test as warlock / mage" are available.
    -- Set to false for the public release - test mode then disappears.
    DEV_BUILD = false,

    -- The market price of a mage portal. Everything else follows from it, so the
    -- warlock earns per summon what the mage earns per portal.
    PORTAL_DEFAULT = 5000,     -- 50s
    PORTAL_MAX     = 10000,    -- not a limit any more (0.6.8): kept only so the rules code stays the same

    -- What one service costs the one who gives it
    RUNE_COST  = 2000,         -- Rune of Portals, 20s (0 for a mage with the no-reagent talent)
    SHARD_COST = 0,            -- a Soul Shard is not counted as a cost (free from affliction and kills)

    -- A summon. Warlocks can stand anywhere, so a summon may cost more than a portal.
    SUMMON_DEFAULT = 6000,     -- 60s
    SUMMON_MAX     = 15000,    -- not a limit any more (0.6.8): kept only so the rules code stays the same
    -- 2/3 for the warlock, 1/3 for the two helpers to split
    HELPERS_SHARE = 1 / 3,
    HELPERS = 2,               -- Ritual of Summoning needs the warlock and 2 helpers
    HELPER_RANGE = 40,         -- yards: a helper this close to the warlock can click his portal
    STOP_RADIUS = 200,         -- yards: a warlock this close to a dungeon entrance hosts that dungeon

    -- Price steps on the - and + buttons (shift-click: 1s)
    PRICE_STEP = 500,          -- 5s

    -- Search
    OFFER_WINDOW = 2,          -- seconds to collect offers after the first one, then the best is taken
    SEARCH_TIMEOUT = 25,       -- seconds without an offer before the search gives up
    WHISPER_BURST = 8,         -- hidden whispers sent at once, then one a second (the client's own budget)
    WHISPER_MAX = 49,          -- the most players one search whispers
    INVITE_WAIT = 30,          -- seconds the passenger waits for the warlock's invite
    ONCALL_WAIT = 300,         -- seconds a passenger waits for a mage on call (he logs over to his alt)
    ONCALL_TTL = 8 * 3600,     -- a mage stays on call this long after he logged out

    -- Warlock queue
    QUEUE_MAX = 10,            -- passengers waiting at once
    SHARD_WARN = 2,            -- warn when this few free shards are left
    WANTED_FOR = 300,          -- seconds a "passengers waiting" notice stays on a warlock's bar

    -- Map and host status
    HOST_STALE = 330,          -- seconds a host's last status counts on the map (taxis tell it every 2 min)
    STATUS_ASK_MAX = 20,       -- known hosts asked for their status when the map opens
    GOSSIP = 4,                -- other hosts a status answer passes on

    -- Battleground queue rides (any class drives; not part of the rules code)
    QUEUE_DEFAULT = 2000,      -- 20s: the suggested price of one queue (0 allowed, no limits)
    QUEUE_INVITE_WAIT = 90,    -- seconds the rider waits for the driver's invite (the driver clicks Invite himself)
    QUEUE_WAIT = 300,          -- seconds the driver has to queue the rider once he is in the group

    -- Ride requests (on call, 0.7.0): the rider names his price, warlocks and mages on call take it
    REQ_TTL = 600,             -- a request stays open 10 minutes
    REQ_RESEND = 30,           -- the rider's addon repeats it this often while open
    REQ_STALE = 75,            -- a driver forgets a request not heard again for this long
    REQ_INVITE_WAIT = 60,      -- seconds the rider waits for the invite after a deal
    REQ_ANNOUNCE = 120,        -- a driver on call tells the network every 2 minutes
    REQ_DRIVER_TTL = 330,      -- a driver not heard for this long is no longer counted
    REQ_MIN_DEFAULT = 10000,   -- 1g: the default minimum a driver on call is told about
    REQ_ZONES_MAX = 5,         -- zones a driver picks besides the one he stands in

    -- Reputation
    UNPAID_LIMIT = 3,          -- unpaid summons (from different warlocks) before a passenger is ignored
}

local C = AT.Config

-- What the mage keeps from a portal at this price
local function portalProfit(portalPrice, noReagent)
    return portalPrice - (noReagent and 0 or C.RUNE_COST)
end

function AT.PortalDefault(noReagent) return C.PORTAL_DEFAULT - (noReagent and C.RUNE_COST or 0) end
function AT.PortalMax(noReagent)     return C.PORTAL_MAX - (noReagent and C.RUNE_COST or 0) end
function AT.SummonDefault()          return C.SUMMON_DEFAULT end
function AT.SummonMax()              return C.SUMMON_MAX end

-- How a summon fare splits: 2/3 to the warlock and 1/3 to the helpers (half each).
-- The Soul Shard is not counted as a cost: affliction warlocks and kills give shards for free.
-- The warlock gets the gold and pays the helpers. Returns shard (always 0), warlock, each helper.
function AT.SplitSummon(fare)
    local shard = 0
    local rest = fare
    local helper = math.floor(rest * C.HELPERS_SHARE / C.HELPERS)
    local lock = rest - helper * C.HELPERS
    return shard, lock, helper
end

AT.portalProfit = portalProfit

-- The rules everyone plays by, as one short code. Its numbers must never change: older copies refuse offers
-- with another code. (Prices have no limits since 0.6.8; the two MAX values only feed this code.) It rides in every offer: a copy of the addon whose limits
-- were changed by hand sends another code, and the offers it makes are ignored by everyone else.
function AT.RulesCode()
    local parts = { C.PORTAL_DEFAULT, C.PORTAL_MAX, C.RUNE_COST, 500, C.SUMMON_DEFAULT, C.SUMMON_MAX,
                    math.floor(C.HELPERS_SHARE * 1000), C.HELPERS }
    local h = 5381
    for _, v in ipairs(parts) do
        for ch in tostring(v):gmatch(".") do h = (h * 33 + ch:byte()) % 2147483647 end
        h = (h * 33 + 59) % 2147483647
    end
    return string.format("%x", h)
end
