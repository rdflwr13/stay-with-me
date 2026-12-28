BridgeMemo = BridgeMemo or {}
local M = BridgeMemo

M.enabled = true

local records = {}
local order = {}
local WEAK_K = { __mode = "k" }
local WEAK_V = { __mode = "v" }

local function nowTick()
    if Bridge ~= nil and tonumber(Bridge.tick) ~= nil then return tonumber(Bridge.tick) end
    if Bridge ~= nil and tonumber(Bridge.time) ~= nil then return tonumber(Bridge.time) end
    return 0
end

function M.tick() return nowTick() end

local function nowCell()
    if type(getCell) ~= "function" then return nil end
    local ok, cell = pcall(getCell)
    if ok then return cell end
    return nil
end

local function nowMs()
    local f = getTimestampMs
    if type(f) ~= "function" then return 0 end
    local ok, t = pcall(f)
    if ok and type(t) == "number" then return t end
    return 0
end

local function newRec(ns)
    local rec = {
        ns = ns,
        map = {},
        outer = setmetatable({}, WEAK_K),
        count = 0,
        nib = 0,
        pool = {},
        entries = {},
        hits = 0, misses = 0, builds = 0, spills = 0,
        lastMs = 0, maxMs = 0,
    }
    records[ns] = rec
    order[#order + 1] = ns
    return rec
end

local function recOf(ns)
    local rec = records[ns]
    if rec == nil then rec = newRec(ns) end
    return rec
end

local function acquire(rec)
    local n = #rec.pool
    if n > 0 then
        local e = rec.pool[n]
        rec.pool[n] = nil
        return e
    end
    return {}
end

local function release(rec, e)
    e.tick, e.cell, e.has, e.value, e.key, e.objw, e.subkey = nil, nil, nil, nil, nil, nil, nil
    rec.pool[#rec.pool + 1] = e
end

local function indexKey(key)
    if type(key) == "string" then return "s" .. key end
    if type(key) == "number" then return "n" .. tostring(key) end
    if type(key) == "boolean" then return "b" .. tostring(key) end
    return "o" .. tostring(key)
end

local function removeEntry(rec, e)
    if e.objw ~= nil then
        local obj = e.objw[1]
        if obj ~= nil then
            local inner = rec.outer[obj]
            if inner ~= nil and inner[e.subkey] == e then
                inner[e.subkey] = nil
                local empty = true
                for _ in pairs(inner) do empty = false break end
                if empty then rec.outer[obj] = nil end
            end
        end
    elseif e.idx ~= nil then
        if rec.map[e.idx] == e then rec.map[e.idx] = nil end
    end
end

local function evict(rec, max)
    local entries = rec.entries
    while rec.count > max and #entries > 0 do
        local e = table.remove(entries, 1)
        if e ~= nil then
            removeEntry(rec, e)
            release(rec, e)
            rec.count = rec.count - 1
            rec.spills = rec.spills + 1
        end
    end
end

local function compact(rec)
    local entries = rec.entries
    local live = 0
    for i = 1, #entries do
        if entries[i] ~= nil then live = live + 1 end
    end
    rec.count = live
end

local function store(rec, e, max)
    rec.entries[#rec.entries + 1] = e
    rec.count = rec.count + 1
    if rec.count > max then
        evict(rec, max)
    elseif #rec.entries > max * 4 + 32 then
        local kept = {}
        for i = 1, #rec.entries do
            local x = rec.entries[i]
            if x ~= nil then kept[#kept + 1] = x end
        end
        rec.entries = kept
        rec.count = #kept
    end
end

local function dropEntry(rec, e)
    for i = 1, #rec.entries do
        if rec.entries[i] == e then
            table.remove(rec.entries, i)
            rec.count = rec.count - 1
            return true
        end
    end
    return false
end

local function ttlOf(opts)
    if type(opts) == "table" then
        local ttl = tonumber(opts.ttl)
        if ttl ~= nil and ttl >= 1 then return math.floor(ttl) end
        if opts.ageKind ~= nil and BridgePerf ~= nil and type(BridgePerf.age) == "function" then
            local age = tonumber(BridgePerf.age(opts.ageKind, 1))
            if age ~= nil and age >= 1 then return math.floor(age) end
        end
    end
    return 1
end

local function maxOf(opts)
    local max = 64
    if type(opts) == "table" and tonumber(opts.max) ~= nil then max = math.floor(tonumber(opts.max)) end
    if max < 1 then max = 1 end
    return max
end

local function cellBound(opts)
    if type(opts) == "table" and opts.cellBound == false then return false end
    return true
end

local function validEntry(e, tick, ttl, cell, bound)
    if e == nil or e.has ~= true then return false end
    if tick - e.tick >= ttl then return false end
    if bound and e.cell ~= cell then return false end
    return true
end

local function finishBuild(rec, started, tick)
    local ms = nowMs() - started
    if ms < 0 then ms = 0 end
    rec.lastMs = ms
    if ms > rec.maxMs then rec.maxMs = ms end
end

function M.get(ns, key, build, opts)
    if type(build) ~= "function" then return nil end
    if not M.enabled then return build() end
    local rec = recOf(ns)
    local tick = nowTick()
    local ttl = ttlOf(opts)
    local bound = cellBound(opts)
    local cell = bound and nowCell() or nil
    local idx = indexKey(key)
    local e = rec.map[idx]
    if validEntry(e, tick, ttl, cell, bound) then
        rec.hits = rec.hits + 1
        return e.value
    end
    rec.misses = rec.misses + 1
    local started = nowMs()
    local value = build()
    rec.builds = rec.builds + 1
    finishBuild(rec, started, tick)
    if e ~= nil then
        if dropEntry(rec, e) then rec.count = rec.count - 1 end
        removeEntry(rec, e)
        release(rec, e)
    end
    local ne = acquire(rec)
    ne.tick = tick
    ne.cell = cell
    ne.has = true
    ne.value = value
    ne.idx = idx
    ne.key = key
    rec.map[idx] = ne
    store(rec, ne, maxOf(opts))
    return value
end

function M.getFor(ns, obj, subkey, build, opts)
    if type(build) ~= "function" then return nil end
    if obj == nil then return build() end
    if not M.enabled then return build() end
    local rec = recOf(ns)
    local tick = nowTick()
    local ttl = ttlOf(opts)
    local bound = cellBound(opts)
    local cell = bound and nowCell() or nil
    local inner = rec.outer[obj]
    local e = inner ~= nil and inner[subkey] or nil
    if validEntry(e, tick, ttl, cell, bound) then
        rec.hits = rec.hits + 1
        return e.value
    end
    rec.misses = rec.misses + 1
    local started = nowMs()
    local value = build()
    rec.builds = rec.builds + 1
    finishBuild(rec, started, tick)
    if e ~= nil then
        local removed = dropEntry(rec, e)
        if removed then rec.count = rec.count - 1 end
        removeEntry(rec, e)
        release(rec, e)
    end
    local ne = acquire(rec)
    ne.tick = tick
    ne.cell = cell
    ne.has = true
    ne.value = value
    ne.subkey = subkey
    ne.objw = setmetatable({ obj }, WEAK_V)
    if inner == nil then
        inner = {}
        rec.outer[obj] = inner
    end
    inner[subkey] = ne
    store(rec, ne, maxOf(opts))
    return value
end

function M.invalidate(ns)
    local rec = records[ns]
    if rec == nil then return 0 end
    local n = 0
    for i = 1, #rec.entries do
        local e = rec.entries[i]
        if e ~= nil then
            n = n + 1
            release(rec, e)
            rec.entries[i] = nil
        end
    end
    for k in pairs(rec.map) do rec.map[k] = nil end
    for k in pairs(rec.outer) do rec.outer[k] = nil end
    rec.entries = {}
    rec.count = 0
    return n
end

function M.invalidateAll(reason)
    local total = 0
    for ns in pairs(records) do
        total = total + M.invalidate(ns)
    end
    return total
end

function M.k(...)
    local n = select("#", ...)
    if n == 0 then return "" end
    local parts = {}
    for i = 1, n do
        local v = select(i, ...)
        if v == nil then parts[i] = "n"
        elseif type(v) == "number" then
            parts[i] = string.format("%.10g", v)
        elseif type(v) == "boolean" then
            parts[i] = v and "T" or "F"
        else
            parts[i] = tostring(v)
        end
    end
    return table.concat(parts, "|")
end

function M.reset()
    for ns in pairs(records) do
        local rec = records[ns]
        rec.hits, rec.misses, rec.builds, rec.spills = 0, 0, 0, 0
        rec.lastMs, rec.maxMs = 0, 0
    end
    return "memo reset"
end

function M.setOn(on)
    M.enabled = on == true
    return "memo " .. (M.enabled and "on" or "off")
end

function M.statusText()
    local names = {}
    for ns in pairs(records) do names[#names + 1] = ns end
    table.sort(names)
    local lines = { string.format("memo enabled=%d namespaces=%d", M.enabled and 1 or 0, #names) }
    local th, tm, tb, ts = 0, 0, 0, 0
    for i = 1, #names do
        local rec = records[names[i]]
        th, tm, tb, ts = th + rec.hits, tm + rec.misses, tb + rec.builds, ts + rec.spills
        lines[#lines + 1] = string.format("%s hits=%d misses=%d builds=%d spills=%d lastMs=%.3f maxMs=%.3f n=%d",
            rec.ns, rec.hits, rec.misses, rec.builds, rec.spills, rec.lastMs, rec.maxMs, rec.count)
    end
    lines[#lines + 1] = string.format("memo total hits=%d misses=%d builds=%d spills=%d", th, tm, tb, ts)
    return table.concat(lines, "\n")
end

function M.diagLine()
    local tops = {}
    local th, tm, tb, ts, n = 0, 0, 0, 0, 0
    for ns, rec in pairs(records) do
        n = n + 1
        th, tm, tb, ts = th + rec.hits, tm + rec.misses, tb + rec.builds, ts + rec.spills
        if rec.misses > 0 or rec.hits > 0 then
            tops[#tops + 1] = { ns = ns, h = rec.hits, m = rec.misses }
        end
    end
    table.sort(tops, function(a, b)
        if a.h == b.h then return a.ns < b.ns end
        return a.h > b.h
    end)
    local parts = {}
    for i = 1, math.min(5, #tops) do
        parts[#parts + 1] = string.format("%s:%d/%d", tops[i].ns, tops[i].h, tops[i].m)
    end
    return string.format("enabled=%d ns=%d hits=%d miss=%d builds=%d spills=%d top=%s",
        M.enabled and 1 or 0, n, th, tm, tb, ts, #parts > 0 and table.concat(parts, " ") or "none")
end

function M.selftest()
    local saved = {
        enabled = M.enabled,
        tick = Bridge ~= nil and Bridge.tick or nil,
        time = Bridge ~= nil and Bridge.time or nil,
        hadBridge = Bridge ~= nil,
        getCell = getCell,
        perf = BridgePerf,
    }
    local checks, fails = 0, {}
    local function check(name, ok)
        checks = checks + 1
        if not ok then fails[#fails + 1] = name end
    end
    local st = { tick = 10 }
    if Bridge == nil then Bridge = {} end
    Bridge.tick = st.tick
    local c1, c2 = {}, {}
    local curCell = c1
    getCell = function() return curCell end
    BridgePerf = nil
    M.enabled = true

    local builds = 0
    local function build(v)
        return function()
            builds = builds + 1
            return v
        end
    end

    local v = M.get("selftest.a", "k1", build("one"), { ttl = 1, max = 8 })
    check("get build", v == "one" and builds == 1)
    v = M.get("selftest.a", "k1", build("two"), { ttl = 1, max = 8 })
    check("ttl hit same tick", v == "one" and builds == 1)
    st.tick = 11
    Bridge.tick = st.tick
    v = M.get("selftest.a", "k1", build("two"), { ttl = 1, max = 8 })
    check("ttl expire next tick", v == "two" and builds == 2)

    st.tick = 20
    Bridge.tick = st.tick
    local n1 = M.get("selftest.b", 1, build("a"), { ttl = 1, max = 8 })
    local n2 = M.get("selftest.b", 2, build("b"), { ttl = 1, max = 8 })
    local n1b = M.get("selftest.b", 1, build("x"), { ttl = 1, max = 8 })
    check("multi entry retention", n1 == "a" and n2 == "b" and n1b == "a")

    local spilled = nil
    for i = 1, 10 do
        spilled = M.get("selftest.c", i, build(i), { ttl = 5, max = 4 })
    end
    local recC = records["selftest.c"]
    check("max spill evicts oldest", recC ~= nil and recC.spills >= 6 and recC.count <= 4 and spilled == 10)
    local firstGone = M.get("selftest.c", 1, build(-1), { ttl = 5, max = 4 })
    check("evicted key rebuilds", firstGone == -1)

    st.tick = 21
    Bridge.tick = st.tick
    local cellV = M.get("selftest.d", "c", build("cell1"), { ttl = 10, max = 4 })
    local cellHit = M.get("selftest.d", "c", build("cellx"), { ttl = 10, max = 4 })
    curCell = c2
    local cellNew = M.get("selftest.d", "c", build("cell2"), { ttl = 10, max = 4 })
    check("cell bound", cellV == "cell1" and cellHit == "cell1" and cellNew == "cell2")
    curCell = c1

    local nilBuilds = 0
    local function nilBuild() nilBuilds = nilBuilds + 1 return nil end
    M.get("selftest.nil", "k", nilBuild, { ttl = 10 })
    M.get("selftest.nil", "k", nilBuild, { ttl = 10 })
    check("cached nil", nilBuilds == 1)
    local nilB2 = 0
    local vb = M.get("selftest.nil2", "k", function() nilB2 = nilB2 + 1 return false end, { ttl = 10 })
    local vb2 = M.get("selftest.nil2", "k", function() nilB2 = nilB2 + 1 return true end, { ttl = 10 })
    check("cached false distinct", vb == false and vb2 == false and nilB2 == 1)

    M.invalidate("selftest.b")
    local invB = M.get("selftest.b", 1, build("fresh"), { ttl = 10 })
    check("invalidate namespace", invB == "fresh")
    M.invalidateAll("test")
    local afterAll = M.get("selftest.a", "k1", build("all"), { ttl = 10 })
    check("invalidateAll", afterAll == "all")

    local weakObj = { id = "weak" }
    M.getFor("selftest.for", weakObj, "sub", build(42), { ttl = 10 })
    local got = M.getFor("selftest.for", weakObj, "sub", build(43), { ttl = 10 })
    check("getFor hit", got == 42)
    local wr = setmetatable({ weakObj }, WEAK_V)
    weakObj = nil
    collectgarbage("collect")
    collectgarbage("collect")
    local recFor = records["selftest.for"]
    local outerN = 0
    if recFor ~= nil then for _ in pairs(recFor.outer) do outerN = outerN + 1 end end
    check("weak key released", wr[1] == nil and outerN == 0)

    local dis = 0
    M.enabled = false
    local d1 = M.get("selftest.off", "k", function() dis = dis + 1 return 7 end, { ttl = 10 })
    local d2 = M.get("selftest.off", "k", function() dis = dis + 1 return 8 end, { ttl = 10 })
    check("disabled bypass", d1 == 7 and d2 == 8 and dis == 2)
    M.enabled = true

    local recA = records["selftest.a"]
    check("stats counted", recA ~= nil and recA.hits >= 1 and recA.misses >= 1 and recA.builds >= 1)

    M.invalidateAll("test")
    M.enabled = saved.enabled
    if saved.hadBridge then
        Bridge.tick = saved.tick
        Bridge.time = saved.time
    else
        Bridge = nil
    end
    getCell = saved.getCell
    BridgePerf = saved.perf
    local keep = {}
    for i = 1, #order do
        local ns = order[i]
        if not string.find(ns, "^selftest%.") then keep[#keep + 1] = ns end
    end
    for ns in pairs(records) do
        if string.find(ns, "^selftest%.") then records[ns] = nil end
    end
    order = keep

    if #fails == 0 then return string.format("MEMOSELFTEST PASS (%d checks)", checks) end
    return string.format("MEMOSELFTEST FAIL %s (%d of %d)", table.concat(fails, "; "), #fails, checks)
end

if Events ~= nil and Events.OnGameStart ~= nil then
    pcall(function() Events.OnGameStart.Add(function() M.invalidateAll("start") end) end)
end

if Events ~= nil and Events.OnCreatePlayer ~= nil then
    pcall(function() Events.OnCreatePlayer.Add(function() M.invalidateAll("start") end) end)
end
