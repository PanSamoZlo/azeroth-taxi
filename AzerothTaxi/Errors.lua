-- Azeroth Taxi - error log
-- Every Lua error that comes from this addon is kept in AzerothTaxiDB.errors (SavedVariables), with its
-- stack, how often it happened, the version and the game build: written to disk at /reload or logout,
-- where the author reads it. Errors of other addons are passed on untouched.

local ADDON, AT = ...

local MAX_ERRORS = 60
local pending = {}   -- errors raised before the saved variables are loaded

local function store(e)
    local db = AzerothTaxiDB
    if type(db) ~= "table" then pending[#pending + 1] = e; return end
    db.errors = db.errors or {}
    for _, old in ipairs(db.errors) do
        if old.msg == e.msg then
            old.count = (old.count or 1) + 1
            old.last = e.first
            old.version = e.version
            return
        end
    end
    if #db.errors >= MAX_ERRORS then table.remove(db.errors, 1) end
    db.errors[#db.errors + 1] = e
    db.errorsNew = (db.errorsNew or 0) + 1
end

function AT.RecordError(msg, stack, where)
    msg = tostring(msg)
    local build = select(2, GetBuildInfo())
    store({
        msg = msg,
        where = where,
        stack = stack or (debugstack and debugstack(3, 12, 0)) or "",
        first = date("%Y-%m-%d %H:%M:%S"),
        count = 1,
        version = AT.VERSION or "?",
        build = build,
        state = AT.DebugState and AT.DebugState() or nil,
    })
end

-- Move what came before the saved variables
function AT.FlushErrors()
    local list = pending
    pending = {}
    for _, e in ipairs(list) do store(e) end
end

-- Run fn safely: an error is logged, never shown as a popup to the player
function AT.Safe(where, fn, ...)
    local ok, err = xpcall(fn, function(m)
        return { m = m, s = debugstack and debugstack(2, 12, 0) or "" }
    end, ...)
    if not ok then
        AT.RecordError(type(err) == "table" and err.m or err, type(err) == "table" and err.s or nil, where)
    end
    return ok
end

-- The game's error handler: our errors are logged as well (they still show where the player has errors on)
do
    local previous = geterrorhandler and geterrorhandler()
    if seterrorhandler and previous then
        seterrorhandler(function(msg, ...)
            local text = tostring(msg)
            local stack = debugstack and debugstack(2, 14, 0) or ""
            if string.find(text, "AzerothTaxi", 1, true) or string.find(stack, "AddOns[/\\]AzerothTaxi") then
                pcall(AT.RecordError, text, stack, "game")
            end
            return previous(msg, ...)
        end)
    end
end
