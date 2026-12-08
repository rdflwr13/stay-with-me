BridgeAnimalScan = BridgeAnimalScan or {}
local S = BridgeAnimalScan

S.enabled = true
S.TTL = 300
S.MAX_ANIMALS = 64
S.DEFAULT_MAX = 8

S.stats = {
    builds = 0, hits = 0, misses = 0, evictions = 0,
    queries = 0, lastMs = 0, maxMs = 0, lastError = nil,
}

local snap = nil
local snapTick = nil
local snapCell = nil
local memo = {}

local function nowMs()
    local f = getTimestampMs
    if type(f) ~= "function" then return 0 end
    local t = f()
    if type(t) == "number" then return t end
    return 0
end

local function tickNow()
    if Bridge ~= nil and tonumber(Bridge.tick) ~= nil then return tonumber(Bridge.tick) end
    if Bridge ~= nil and tonumber(Bridge.time) ~= nil then return tonumber(Bridge.time) end
    return 0
end

local function cellNow()
    if type(getCell) ~= "function" then return nil end
    local cell = nil
    pcall(function() cell = getCell() end)
    return cell
end

local function posOf(a)
    local x, y, z = nil, nil, nil
    pcall(function() x, y, z = a:getX(), a:getY(), a:getZ() end)
    if x == nil then
        pcall(function()
            local sq = a:getCurrentSquare()
            if sq ~= nil then x, y, z = sq:getX(), sq:getY(), sq:getZ() end
        end)
    end
    return x, y, z
end

local function build()
    if not S.enabled then return nil end
    local cell = cellNow()
    if cell == nil then
        S.stats.lastError = "no cell"
        return nil
    end
    if BridgeAnimals == nil or type(BridgeAnimals.eachAnimal) ~= "function" then
        S.stats.lastError = "no BridgeAnimals"
        return nil
    end

    local t0 = nowMs()
    local entries = {}
    local ok, err = pcall(function()
        BridgeAnimals.eachAnimal(function(a)
            if #entries >= S.MAX_ANIMALS then return end
            if a == nil then return end
            local x, y, z = posOf(a)
            if x == nil or y == nil then return end
            entries[#entries + 1] = { a = a, x = x, y = y, z = math.floor(z or 0) }
        end)
    end)
    if not ok then
        S.stats.lastError = "build failed: " .. tostring(err)
        return nil
    end

    snap = entries
    snapTick = tickNow()
    snapCell = cell
    memo = {}
    S.stats.builds = S.stats.builds + 1
    local ms = nowMs() - t0
    S.stats.lastMs = ms
    if ms > S.stats.maxMs then S.stats.maxMs = ms end
    return snap
end

local function refresh()
    local cell = cellNow()
    if snap == nil or snapCell ~= cell then return build() end
    local tick = tickNow()
    if snapTick == nil or tick - snapTick >= S.TTL then return build() end
    return snap
end

function S.near(x, y, z, radius, opts)
    x, y = tonumber(x), tonumber(y)
    if x == nil or y == nil then return {} end
    z = math.floor(tonumber(z) or 0)
    radius = tonumber(radius) or 10
    local max = S.DEFAULT_MAX
    if type(opts) == "table" and tonumber(opts.max) ~= nil then max = math.floor(tonumber(opts.max)) end

    local key = string.format("%.1f|%.1f|%d|%.1f|%d", x, y, z, radius, max)
    local rec = memo[key]
    local tick = tickNow()
    if rec ~= nil and rec.tick == tick then
        S.stats.hits = S.stats.hits + 1
        return rec.out
    end

    local list = refresh()
    if list == nil then return {} end
    S.stats.queries = S.stats.queries + 1
    S.stats.misses = S.stats.misses + 1

    local r2 = radius * radius
    local found = {}
    for i = 1, #list do
        local e = list[i]
        if e.z == z then
            local d2 = (e.x - x) ^ 2 + (e.y - y) ^ 2
            if d2 <= r2 then found[#found + 1] = { a = e.a, d2 = d2 } end
        end
    end
    table.sort(found, function(a, b) return a.d2 < b.d2 end)

    local out = {}
    for i = 1, math.min(max, #found) do
        out[#out + 1] = { a = found[i].a, d = math.sqrt(found[i].d2) }
    end

    if #memo > 32 then memo = {} end
    memo[key] = { tick = tick, out = out }
    return out
end

function S.count(x, y, z, radius)
    local list = S.near(x, y, z, radius, { max = S.MAX_ANIMALS })
    return #list
end

function S.invalidate(reason)
    snap = nil
    snapTick = nil
    snapCell = nil
    memo = {}
end

function S.statsText()
    local s = S.stats
    return string.format("n=%d builds=%d hits=%d miss=%d q=%d ms=%.2f/%.2f err=%s",
        snap ~= nil and #snap or 0, s.builds, s.hits, s.misses, s.queries,
        s.lastMs, s.maxMs, tostring(s.lastError or "none"))
end

if Events ~= nil and Events.OnGameStart ~= nil then
    pcall(function() Events.OnGameStart.Add(function() S.invalidate("start") end) end)
end

if Events ~= nil and Events.OnCreatePlayer ~= nil then
    pcall(function() Events.OnCreatePlayer.Add(function() S.invalidate("start") end) end)
end
