BridgePerfTrial = BridgePerfTrial or {}
local Trial = BridgePerfTrial

-- Dev-only performance capture mode (--perftrial): runs fixed windows with the companion
-- absent, idle, with 50/150/300 distant zombies, and in a 1v3 fight. It enables the existing
-- Bridge.probe / verbose clock / zscan debug 1 / perf tier 2 diagnostics, prints per-window
-- frame, probe and zscan deltas, and restores the previous settings on finish.
-- Nothing here touches production behavior; it calls only existing Bridge public APIs.

local TAG = "BRIDGE_PERF"
local WINDOW_MS = 4000
local SETTLE_MS = 750
local COMPANION_TIMEOUT_MS = 15000
local TOTAL_TIMEOUT_MS = 120000
local PLAYER_X, PLAYER_Y, PLAYER_Z = 10817, 10148, 0
local BRIDGE_X, BRIDGE_Y = 10821, 10148
local ZOMBIE_PLAN = {
    { count = 50, name = "zombies_50" },
    { count = 150, name = "zombies_150" },
    { count = 300, name = "zombies_300" },
}
local COMBAT_SPOTS = { { 0, -2 }, { 2, 0 }, { 0, 2 } }

local function logLine(text)
    print(TAG .. " " .. tostring(text))
end

local function protectPlayer(p)
    if p == nil then return end
    pcall(function() p:setGodMod(true) end)
    pcall(function() p:setInvisible(true) end)
    pcall(function() p:setZombiesDontAttack(true) end)
end

local function companionAlive()
    if Bridge == nil or type(Bridge.alive) ~= "function" then return false end
    local ok, v = pcall(Bridge.alive)
    return ok and v == true
end

local function perfProfiler()
    local prof = rawget(_G, "SwmPerfProf")
    if type(prof) ~= "table" then
        local pkg = rawget(_G, "swmperfdev")
        if type(pkg) == "table" then prof = pkg.SwmPerfProf end
    end
    if type(prof) ~= "table" then return nil end
    if type(prof.startWith) ~= "function" and type(prof.start) ~= "function" then return nil end
    return prof
end

local function diagText()
    if Bridge == nil or type(Bridge.diagLines) ~= "function" then return "none" end
    local ok, lines = pcall(Bridge.diagLines)
    if not ok or type(lines) ~= "table" then return "none" end
    local out = {}
    for i = 1, #lines do out[#out + 1] = tostring(lines[i]) end
    return #out > 0 and table.concat(out, " ") or "none"
end

local function probeSummary()
    local acc = Bridge ~= nil and Bridge.probeAcc or nil
    local cnt = Bridge ~= nil and Bridge.probeCnt or nil
    if type(acc) ~= "table" then return "none" end
    local keys = {}
    for k in pairs(acc) do keys[#keys + 1] = k end
    table.sort(keys)
    if #keys == 0 then return "none" end
    local parts = {}
    for i = 1, #keys do
        local k = keys[i]
        local c = cnt ~= nil and tonumber(cnt[k]) or 0
        parts[#parts + 1] = string.format("%s=%.1f/%d", k, tonumber(acc[k]) or 0, c)
    end
    return table.concat(parts, ",")
end

local function zscanSnapshot()
    if BridgeZScan == nil or type(BridgeZScan.stats) ~= "table" then return nil end
    local s = BridgeZScan.stats
    return {
        refBuilds = tonumber(s.refBuilds) or 0,
        coordBuilds = tonumber(s.coordBuilds) or 0,
        listReads = tonumber(s.listReads) or 0,
        queries = tonumber(s.queries) or 0,
        memoHits = tonumber(s.memoHits) or 0,
        memoMisses = tonumber(s.memoMisses) or 0,
        fallbacks = tonumber(s.fallbacks) or 0,
        bucketBuilds = tonumber(s.bucketBuilds) or 0,
        buildMsMax = tonumber(s.buildMsMax) or 0,
        queryMsSum = tonumber(s.queryMsSum) or 0,
        queryN = tonumber(s.queryN) or 0,
    }
end

local function printStatus(phase)
    local perf = "none"
    if BridgePerf ~= nil and type(BridgePerf.statusText) == "function" then
        local ok, value = pcall(BridgePerf.statusText)
        if ok and value ~= nil then perf = tostring(value) end
    end
    local zscan = "none"
    if BridgeZScan ~= nil and type(BridgeZScan.statusText) == "function" then
        local ok, value = pcall(BridgeZScan.statusText)
        if ok and value ~= nil then zscan = tostring(value) end
    end
    logLine("PERF phase=" .. phase .. " " .. perf)
    logLine("ZSCAN_STATUS phase=" .. phase .. " " .. zscan)
    logLine("DIAG phase=" .. phase .. " " .. diagText())
end

local function placeZombie(z, x, y, zz, body)
    if z == nil then return end
    pcall(function() z:setX(x) end)
    pcall(function() z:setY(y) end)
    pcall(function() z:setZ(zz) end)
    pcall(function() z:setLastX(x) end)
    pcall(function() z:setLastY(y) end)
    pcall(function() z:setLastZ(zz) end)
    pcall(function()
        local pf = z:getPathFindBehavior2()
        if pf ~= nil then
            if type(pf.cancel) == "function" then pf:cancel() end
            if type(pf.reset) == "function" then pf:reset() end
        end
    end)
    pcall(function() z:setPath2(nil) end)
    pcall(function()
        if ZombieIdleState ~= nil and type(z.changeState) == "function" then
            z:changeState(ZombieIdleState.instance())
        end
    end)
    if body ~= nil then pcall(function() z:faceLocationF(body:getX(), body:getY()) end) end
end

function Trial.run(done)
    local finished = false
    local onTick = nil
    local state = {
        startMs = getTimestampMs(), phase = "setup", waitUntil = 0,
        windows = 0, zombies = {}, combatZombies = {}, zombieIdx = 1,
        zombiesRequested = 0, pendingZombieWindow = nil,
    }

    local function removeList(list)
        if type(list) ~= "table" then return end
        for i = #list, 1, -1 do
            local z = list[i]
            if z ~= nil then
                pcall(function() z:removeFromWorld() end)
            end
            list[i] = nil
        end
    end

    local function fail(reason)
        if finished then return end
        finished = true
        if onTick ~= nil then Events.OnTick.Remove(onTick) end
        removeList(state.zombies)
        removeList(state.combatZombies)
        if state.profiler ~= nil then
            pcall(state.profiler.stop)
            state.profiler = nil
        end
        printStatus("end")
        if BridgePerf ~= nil and state.prevTier ~= nil and type(BridgePerf.set) == "function" then
            pcall(BridgePerf.set, state.prevTier)
        end
        if BridgeZScan ~= nil and state.prevZDebug ~= nil and type(BridgeZScan.setDebug) == "function" then
            pcall(BridgeZScan.setDebug, state.prevZDebug)
        end
        if Bridge ~= nil then
            Bridge.verbose = state.prevVerbose
            Bridge.verboseOverride = state.prevVerboseOverride
            Bridge.probe = state.prevProbe
            if type(Bridge.store) == "table" and state.prevWant ~= nil then
                Bridge.store.want = state.prevWant
            end
        end
        logLine("RESULT verdict=FAIL reason=" .. tostring(reason) .. " windows=" .. tostring(state.windows))
        if done ~= nil then done() end
    end

    local function setPhase(name, waitMs)
        state.phase = name
        state.waitUntil = waitMs ~= nil and (getTimestampMs() + waitMs) or 0
    end

    local function beginWindow(name, nextPhase)
        local zombieCount = #state.zombies + #state.combatZombies
        state.current = {
            name = name,
            startMs = getTimestampMs(),
            tick0 = tonumber(Bridge ~= nil and Bridge.tick) or 0,
            time0 = tonumber(Bridge ~= nil and Bridge.time) or 0,
            z0 = zscanSnapshot(),
            nextPhase = nextPhase,
            zombieCount = zombieCount,
        }
        if Bridge ~= nil and Bridge.probe then
            Bridge.probeAcc = {}
            Bridge.probeCnt = {}
        end
        if state.profiler ~= nil then
            pcall(state.profiler.reset)
        end
        logLine(string.format("WINDOW_START name=%s companions=%s zombies=%d profiler=%s",
            name, tostring(companionAlive()), zombieCount,
            state.profiler ~= nil and "SwmPerfProf" or "none"))
        state.phase = "measure"
        state.waitUntil = state.current.startMs + WINDOW_MS
    end

    local function finishWindow()
        local now = getTimestampMs()
        local w = state.current
        if w == nil then return end
        local ticks = (tonumber(Bridge ~= nil and Bridge.tick) or 0) - w.tick0
        local ms = now - w.startMs
        local sim = (tonumber(Bridge ~= nil and Bridge.time) or 0) - w.time0
        local fps = ms > 0 and (ticks * 1000 / ms) or 0
        local dtAvg = ticks > 0 and (sim / ticks) or 0
        state.windows = state.windows + 1
        logLine(string.format("WINDOW name=%s ms=%d ticks=%d fps=%.1f sim=%.2f dt_avg=%.3f companion=%s zombies=%d",
            w.name, ms, ticks, fps, sim, dtAvg, tostring(companionAlive()), w.zombieCount))

        local probe = probeSummary()
        pcall(function() if Bridge ~= nil and Bridge.probeFlush ~= nil then Bridge.probeFlush() end end)
        logLine("PROBE name=" .. w.name .. " " .. probe)

        local z1 = zscanSnapshot()
        if w.z0 ~= nil and z1 ~= nil then
            local queryN = z1.queryN - w.z0.queryN
            local queryAvg = queryN > 0 and ((z1.queryMsSum - w.z0.queryMsSum) / queryN) or 0
            logLine(string.format(
                "ZSCAN name=%s refBuilds=%d coordBuilds=%d listReads=%d bucketBuilds=%d queries=%d memoHits=%d memoMisses=%d fallbacks=%d buildMsMax=%.2f queryMsAvg=%.3f",
                w.name, z1.refBuilds - w.z0.refBuilds, z1.coordBuilds - w.z0.coordBuilds,
                z1.listReads - w.z0.listReads, z1.bucketBuilds - w.z0.bucketBuilds,
                z1.queries - w.z0.queries, z1.memoHits - w.z0.memoHits,
                z1.memoMisses - w.z0.memoMisses, z1.fallbacks - w.z0.fallbacks,
                z1.buildMsMax, queryAvg))
        else
            logLine("ZSCAN name=" .. w.name .. " none")
        end
        if state.profiler ~= nil then
            pcall(state.profiler.flush)
        end
    end

    local function spawnZombieBatch(count, x, y)
        local added = 0
        local ok, list = pcall(addZombiesInOutfit, x, y, PLAYER_Z, count, "Naked", 0,
            false, false, false, false, false, false, 1)
        if ok and list ~= nil then
            local sz = 0
            pcall(function() sz = list:size() end)
            for i = 0, sz - 1 do
                local z = nil
                pcall(function() z = list:get(i) end)
                if z ~= nil then
                    state.zombies[#state.zombies + 1] = z
                    added = added + 1
                end
            end
        end
        return added
    end

    local function findZombiePoint()
        local candidates = {
            { PLAYER_X + 28, PLAYER_Y },
            { PLAYER_X + 24, PLAYER_Y + 12 },
            { PLAYER_X + 24, PLAYER_Y - 12 },
            { PLAYER_X + 20, PLAYER_Y + 16 },
            { PLAYER_X + 20, PLAYER_Y - 16 },
        }
        local cell = nil
        pcall(function() cell = getCell() end)
        if cell ~= nil then
            for _, c in ipairs(candidates) do
                local sq = nil
                pcall(function() sq = cell:getGridSquare(c[1], c[2], PLAYER_Z) end)
                if sq ~= nil then return c[1], c[2] end
            end
        end
        return PLAYER_X + 28, PLAYER_Y
    end

    local handlers = {}

    handlers.setup = function()
        local p = getSpecificPlayer(0)
        if p == nil then fail("no_player") return end
        protectPlayer(p)
        pcall(function() PZHarness.Fixtures.teleportToMiddle(p, PLAYER_X, PLAYER_Y, PLAYER_Z) end)
        if BridgePregame ~= nil then BridgePregame.gaveUp = true end
        if BridgeNews ~= nil then BridgeNews.DELAY_TICKS = 0 BridgeNews.timer = 0 end
        if BridgeWarn ~= nil then
            if type(BridgeWarn.shown) == "table" then BridgeWarn.shown.zombie = true end
            BridgeWarn.queue = {}
        end
        if type(Bridge.store) == "table" then
            Bridge.store.pregameState = "applied"
            Bridge.store.zombieWarned = true
        end
        if type(Bridge.store) == "table" then
            state.prevWant = Bridge.store.want
            Bridge.store.want = false
        end
        if companionAlive() and Bridge.body ~= nil then
            pcall(function() Bridge.hideBody(Bridge.body, true) end)
            pcall(function() Bridge.despawn(true) end)
        end
        pcall(function() Bridge.setMode("follow") end)

        state.prevTier = BridgePerf ~= nil and tonumber(BridgePerf.tier) or nil
        if BridgePerf ~= nil and type(BridgePerf.set) == "function" then
            pcall(BridgePerf.set, 2)
        end
        state.prevVerbose = Bridge.verbose
        state.prevVerboseOverride = Bridge.verboseOverride
        Bridge.verbose = true
        Bridge.verboseOverride = true
        state.prevProbe = Bridge.probe == true
        Bridge.probe = true
        Bridge.probeAcc = {}
        Bridge.probeCnt = {}
        if BridgeZScan ~= nil then
            state.prevZDebug = tonumber(BridgeZScan.debug) or 0
            if type(BridgeZScan.setDebug) == "function" then
                pcall(BridgeZScan.setDebug, 1)
            end
        end
        state.profiler = perfProfiler()
        if state.profiler ~= nil then
            local okStart = pcall(function()
                if type(state.profiler.startWith) == "function" then
                    state.profiler.startWith(3000, 12, "Bridge")
                else
                    state.profiler.start()
                end
            end)
            logLine("PROFILER backend=SwmPerfProf started=" .. tostring(okStart))
            if not okStart then state.profiler = nil end
        else
            logLine("PROFILER backend=builtin_probe reason=SwmPerfProf_not_loaded")
        end
        state.zombieX, state.zombieY = findZombiePoint()
        printStatus("start")
        logLine(string.format("SETUP player=%d,%d,%d bridge=%d,%d zombie_point=%d,%d window_ms=%d",
            PLAYER_X, PLAYER_Y, PLAYER_Z, BRIDGE_X, BRIDGE_Y, state.zombieX, state.zombieY, WINDOW_MS))
        beginWindow("baseline_no_companion", "spawn_companion")
    end

    handlers.measure = function()
        local nextPhase = state.current ~= nil and state.current.nextPhase or "finish"
        finishWindow()
        setPhase(nextPhase, 0)
    end

    handlers.spawn_companion = function()
        if type(Bridge.store) == "table" then Bridge.store.want = true end
        pcall(function() Bridge.setMode("follow") end)
        local okCall, callRes = pcall(function() return Bridge.spawnZombie(BRIDGE_X, BRIDGE_Y, PLAYER_Z) end)
        state.spawnCall = okCall and tostring(callRes) or ("error " .. tostring(callRes))
        state.waitSince = getTimestampMs()
        logLine("SPAWN_COMPANION result=" .. state.spawnCall)
        setPhase("wait_companion", 100)
    end

    handlers.wait_companion = function(now)
        local body = Bridge ~= nil and Bridge.body or nil
        local square = nil
        if body ~= nil then pcall(function() square = body:getCurrentSquare() end) end
        if companionAlive() and body ~= nil and square ~= nil then
            setPhase("settle_companion", SETTLE_MS)
            return
        end
        if now - (state.waitSince or now) > COMPANION_TIMEOUT_MS then
            fail("companion_timeout")
        end
    end

    handlers.settle_companion = function()
        beginWindow("idle_companion", "spawn_zombies")
    end

    handlers.spawn_zombies = function()
        local entry = ZOMBIE_PLAN[state.zombieIdx]
        if entry == nil then
            setPhase("cleanup_zombies", 0)
            return
        end
        local add = entry.count - state.zombiesRequested
        if add < 0 then add = 0 end
        local added = spawnZombieBatch(add, state.zombieX, state.zombieY)
        state.zombiesRequested = entry.count
        state.pendingZombieWindow = entry.name
        logLine(string.format("SPAWN_ZOMBIES target=%d requested=%d added=%d total=%d at=%d,%d",
            entry.count, add, added, #state.zombies, state.zombieX, state.zombieY))
        setPhase("settle_zombies", SETTLE_MS)
    end

    handlers.settle_zombies = function()
        local entry = ZOMBIE_PLAN[state.zombieIdx]
        if entry == nil then
            setPhase("cleanup_zombies", 0)
            return
        end
        local nextPhase = state.zombieIdx < #ZOMBIE_PLAN and "spawn_zombies" or "cleanup_zombies"
        if state.zombieIdx < #ZOMBIE_PLAN then state.zombieIdx = state.zombieIdx + 1 end
        beginWindow(entry.name, nextPhase)
    end

    handlers.cleanup_zombies = function()
        local removed = #state.zombies
        removeList(state.zombies)
        if BridgeZScan ~= nil and type(BridgeZScan.invalidate) == "function" then
            pcall(BridgeZScan.invalidate, "cell")
        end
        logLine("CLEANUP_ZOMBIES removed=" .. tostring(removed))
        setPhase("prepare_combat", 500)
    end

    handlers.prepare_combat = function()
        local body = Bridge ~= nil and Bridge.body or nil
        if body == nil then fail("no_companion_for_combat") return end
        pcall(function()
            Bridge.run(string.format("0 tp %.1f %.1f %d", BRIDGE_X + 0.5, BRIDGE_Y + 0.5, PLAYER_Z))
        end)
        pcall(function()
            if type(body.setX) == "function" then body:setX(BRIDGE_X + 0.5) end
            if type(body.setY) == "function" then body:setY(BRIDGE_Y + 0.5) end
            if type(body.setZ) == "function" then body:setZ(PLAYER_Z) end
        end)
        local okW, w = pcall(instanceItem, "Base.BaseballBat")
        if okW and w ~= nil then
            local inv = nil
            pcall(function() inv = body:getInventory() end)
            if inv ~= nil then pcall(function() inv:AddItem(w) end) end
        end
        pcall(function() Bridge.run("0 combat aggressive") end)
        pcall(function() if BridgeMove ~= nil and type(BridgeMove.stopPath) == "function" then BridgeMove.stopPath(body) end end)
        pcall(function() if BridgeRoute ~= nil and type(BridgeRoute.reset) == "function" then BridgeRoute.reset() end end)
        pcall(function()
            if BridgeMelee ~= nil and type(BridgeMelee.resetCombat) == "function" then
                BridgeMelee.resetCombat(body, "perftrial stage", "none")
            end
        end)
        pcall(function()
            if BridgeFight ~= nil and type(BridgeFight.clearStepRecord) == "function" then
                BridgeFight.clearStepRecord()
            end
        end)
        pcall(function() body:getStats():set(CharacterStat.ENDURANCE, 1.0) end)
        state.combatZombies = {}
        for _, s in ipairs(COMBAT_SPOTS) do
            local x, y = BRIDGE_X + s[1], BRIDGE_Y + s[2]
            local ok, list = pcall(addZombiesInOutfit, x, y, PLAYER_Z, 1, "Naked", 0,
                false, false, false, false, false, false, 1)
            if ok and list ~= nil then
                local z = nil
                pcall(function() if list:size() > 0 then z = list:get(0) end end)
                if z ~= nil then
                    placeZombie(z, x + 0.5, y + 0.5, PLAYER_Z, body)
                    state.combatZombies[#state.combatZombies + 1] = z
                end
            end
        end
        logLine("SPAWN_COMBAT zombies=" .. tostring(#state.combatZombies))
        if #state.combatZombies == 0 then
            fail("combat_zombie_spawn_failed")
            return
        end
        setPhase("settle_combat", SETTLE_MS)
    end

    handlers.settle_combat = function()
        beginWindow("combat_1v3", "finish")
    end

    handlers.finish = function()
        local removed = #state.combatZombies
        removeList(state.combatZombies)
        if BridgeZScan ~= nil and type(BridgeZScan.invalidate) == "function" then
            pcall(BridgeZScan.invalidate, "cell")
        end
        logLine("CLEANUP_COMBAT removed=" .. tostring(removed))
        state.doneWindows = state.windows
        if state.profiler ~= nil then
            pcall(state.profiler.flush)
            pcall(state.profiler.stop)
            state.profiler = nil
        end
        printStatus("end")
        if state.prevTier ~= nil and BridgePerf ~= nil and type(BridgePerf.set) == "function" then
            pcall(BridgePerf.set, state.prevTier)
        end
        if state.prevZDebug ~= nil and BridgeZScan ~= nil and type(BridgeZScan.setDebug) == "function" then
            pcall(BridgeZScan.setDebug, state.prevZDebug)
        end
        if Bridge ~= nil then
            Bridge.verbose = state.prevVerbose
            Bridge.verboseOverride = state.prevVerboseOverride
            Bridge.probe = state.prevProbe
            if type(Bridge.store) == "table" and state.prevWant ~= nil then
                Bridge.store.want = state.prevWant
            end
        end
        finished = true
        if onTick ~= nil then Events.OnTick.Remove(onTick) end
        logLine(string.format("RESULT verdict=PASS windows=%d elapsed_ms=%d",
            state.windows, getTimestampMs() - state.startMs))
        if done ~= nil then done() end
    end

    onTick = function()
        if finished then return end
        local now = getTimestampMs()
        if now - state.startMs > TOTAL_TIMEOUT_MS then
            fail("timeout_phase_" .. tostring(state.phase))
            return
        end
        if now < state.waitUntil then return end
        local handler = handlers[state.phase]
        if handler == nil then
            fail("unknown_phase_" .. tostring(state.phase))
            return
        end
        local ok, err = pcall(handler, now)
        if not ok then
            fail("phase_error_" .. tostring(state.phase) .. "_" .. tostring(err))
        end
    end

    if Bridge == nil or type(Bridge.spawnZombie) ~= "function" then
        logLine("RESULT verdict=FAIL reason=bridge_missing")
        if done ~= nil then done() end
        return
    end
    Events.OnTick.Add(onTick)
end

return BridgePerfTrial
