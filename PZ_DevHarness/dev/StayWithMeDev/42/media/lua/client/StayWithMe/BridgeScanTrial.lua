BridgeScanTrial = BridgeScanTrial or {}
local Trial = BridgeScanTrial

-- Dev-only harness mode (--scanexclude): proves the StayWithMeSleepFix combined patch hides the
-- companion from Lua-visible IsoCell:getZombieList() and IsoGridSquare:getMovingObjects()
-- while the raw engine lists still contain her and Bridge.goneCheck() still sees her.
local TAG = "BRIDGE_SCAN_FILTER"
local INSTALL_TIMEOUT_MS = 15000
local SPAWN_TIMEOUT_MS = 15000
local TOTAL_TIMEOUT_MS = 60000
local PLAYER_X, PLAYER_Y, PLAYER_Z = 10817, 10148, 0
local BRIDGE_X, BRIDGE_Y = 10821, 10148

local function logLine(text)
    print(TAG .. " " .. tostring(text))
end

local function addCheck(checks, name, pass, detail)
    checks[#checks + 1] = { name = name, pass = pass == true, detail = tostring(detail) }
    logLine(string.format("CHECK name=%s pass=%s detail=%s", name, pass and "true" or "false", tostring(detail)))
end

local function protectPlayer(p)
    if p == nil then return end
    pcall(function() p:setGodMod(true) end)
    pcall(function() p:setInvisible(true) end)
    pcall(function() p:setZombiesDontAttack(true) end)
end

local function scanPlugin()
    local scan = rawget(_G, "SwmScanTest")
    if type(scan) ~= "table" then
        local pkg = rawget(_G, "swmsleepfix")
        if type(pkg) == "table" then scan = pkg.SwmScanTest end
    end
    if type(scan) ~= "table" then return nil end
    if type(scan.install) ~= "function" or type(scan.installed) ~= "function" then return nil end
    if type(scan.rawZombieList) ~= "function" or type(scan.rawMovingObjects) ~= "function" then return nil end
    return scan
end

local function pluginInstalled(scan)
    if scan == nil then return false end
    local ok, value = pcall(scan.installed)
    return ok and value == true
end

local function tryInstall(scan)
    if scan == nil then return false end
    if pluginInstalled(scan) then return true end
    pcall(scan.install)
    return pluginInstalled(scan)
end

local function countHits(list, body, requireZombie)
    local hits, total = 0, 0
    if list == nil then return hits, total end
    local sz = 0
    pcall(function() sz = list:size() end)
    for i = 0, sz - 1 do
        local z = nil
        pcall(function() z = list:get(i) end)
        if z ~= nil then
            total = total + 1
            local hit = (z == body)
            if hit and requireZombie then
                local isZombie = false
                pcall(function() isZombie = instanceof(z, "IsoZombie") == true end)
                hit = isZombie
            end
            if hit then hits = hits + 1 end
        end
    end
    return hits, total
end

local function containsBody(list, body)
    local found = false
    if list == nil then return false end
    pcall(function() found = list:contains(body) == true end)
    return found
end

local function sizeOf(list)
    local n = -1
    if list == nil then return n end
    pcall(function() n = list:size() end)
    return n
end

function Trial.run(done)
    local finished = false
    local onTick = nil
    local state = {
        startMs = getTimestampMs(), phase = "install", waitStart = getTimestampMs(),
        checks = {}, checksDone = false,
    }

    local function finish(verdict, reason, failedNames)
        if finished then return end
        finished = true
        if onTick ~= nil then Events.OnTick.Remove(onTick) end
        local passed, failed = 0, 0
        for _, c in ipairs(state.checks) do
            if c.pass then passed = passed + 1 else failed = failed + 1 end
        end
        local tail = ""
        if reason ~= nil then tail = tail .. " reason=" .. tostring(reason) end
        if failedNames ~= nil and #failedNames > 0 then
            tail = tail .. " failed=" .. table.concat(failedNames, ",")
        end
        logLine(string.format("RESULT verdict=%s checks=%d passed=%d failed=%d phase=%s elapsed_ms=%d%s",
            verdict, #state.checks, passed, failed, tostring(state.phase),
            getTimestampMs() - state.startMs, tail))
        if done ~= nil then done() end
    end

    local function setPhase(name, waitMs)
        state.phase = name
        state.waitStart = getTimestampMs()
        state.waitUntil = state.waitStart + (waitMs or 0)
    end

    local handlers = {}

    handlers.install = function(now)
        local scan = scanPlugin()
        if scan == nil then
            finish("FAIL", "plugin_missing")
            return
        end
        if tryInstall(scan) then
            setPhase("setup", 0)
            return
        end
        if now - state.waitStart > INSTALL_TIMEOUT_MS then
            finish("FAIL", "not_installed")
        end
    end

    handlers.setup = function()
        local p = getSpecificPlayer(0)
        if p == nil then
            finish("FAIL", "no_player")
            return
        end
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
            Bridge.store.want = true
        end
        pcall(function() Bridge.setMode("follow") end)
        local okCall, callRes = pcall(function() return Bridge.spawnZombie(BRIDGE_X, BRIDGE_Y, PLAYER_Z) end)
        state.spawnCall = okCall and tostring(callRes) or ("error " .. tostring(callRes))
        logLine(string.format("STAGE setup player=%d,%d,%d bridge=%d,%d spawn=%s",
            PLAYER_X, PLAYER_Y, PLAYER_Z, BRIDGE_X, BRIDGE_Y, state.spawnCall))
        setPhase("wait_body", 100)
    end

    handlers.wait_body = function(now)
        local alive = false
        pcall(function() alive = Bridge.alive() == true end)
        local body = Bridge.body
        local square = nil
        if body ~= nil then
            pcall(function() square = body:getCurrentSquare() end)
        end
        if alive and body ~= nil and square ~= nil then
            setPhase("assert", 250)
            return
        end
        if now - state.waitStart > SPAWN_TIMEOUT_MS then
            finish("FAIL", "companion_missing", { "companion_alive" })
        end
    end

    handlers.assert = function()
        local scan = scanPlugin()
        local body = Bridge.body
        if scan == nil then
            finish("FAIL", "plugin_missing")
            return
        end
        if body == nil then
            finish("FAIL", "no_body")
            return
        end
        local sq = nil
        pcall(function() sq = body:getCurrentSquare() end)
        local cell = getCell()
        if sq == nil or cell == nil then
            finish("FAIL", "no_square")
            return
        end

        local checks = state.checks
        local installed = pluginInstalled(scan)
        addCheck(checks, "filter_installed", installed, "installed=" .. tostring(installed))

        local rawZ = nil
        pcall(function() rawZ = scan.rawZombieList(cell) end)
        local filtZ = nil
        pcall(function() filtZ = cell:getZombieList() end)
        local rawM = nil
        pcall(function() rawM = scan.rawMovingObjects(sq) end)
        local filtM = nil
        pcall(function() filtM = sq:getMovingObjects() end)

        local rawZSize, filtZSize = sizeOf(rawZ), sizeOf(filtZ)
        addCheck(checks, "raw_zombie_list_has_body", containsBody(rawZ, body),
            "raw=" .. tostring(rawZSize) .. " contains=" .. tostring(containsBody(rawZ, body)))
        addCheck(checks, "filtered_zombie_list_hides_body", not containsBody(filtZ, body),
            "filtered=" .. tostring(filtZSize) .. " contains=" .. tostring(containsBody(filtZ, body)))
        addCheck(checks, "filtered_zombie_list_shrinks", rawZSize >= 1 and filtZSize == rawZSize - 1,
            "raw=" .. tostring(rawZSize) .. " filtered=" .. tostring(filtZSize))

        local rawMSize, filtMSize = sizeOf(rawM), sizeOf(filtM)
        addCheck(checks, "raw_movers_has_body", containsBody(rawM, body),
            "raw=" .. tostring(rawMSize) .. " contains=" .. tostring(containsBody(rawM, body)))
        addCheck(checks, "filtered_movers_hides_body", not containsBody(filtM, body),
            "filtered=" .. tostring(filtMSize) .. " contains=" .. tostring(containsBody(filtM, body)))

        local zpHits, zpTotal = countHits(filtZ, body, true)
        addCheck(checks, "third_party_zombie_list_scan_hits_zero", zpHits == 0,
            "hits=" .. tostring(zpHits) .. " scanned=" .. tostring(zpTotal))
        local mpHits, mpTotal = countHits(filtM, body, false)
        addCheck(checks, "third_party_moving_scan_hits_zero", mpHits == 0,
            "hits=" .. tostring(mpHits) .. " scanned=" .. tostring(mpTotal))

        local rawZHits = countHits(rawZ, body, true)
        local rawMHits = countHits(rawM, body, false)
        addCheck(checks, "raw_scan_hits_one", rawZHits == 1 and rawMHits == 1,
            string.format("zombie=%d movers=%d", rawZHits, rawMHits))

        local goneOk, goneRes = pcall(function() return Bridge.goneCheck() end)
        local goneText = goneOk and tostring(goneRes) or ("error " .. tostring(goneRes))
        local gonePass = goneOk and goneText ~= "not in world" and goneText ~= "not in list"
        addCheck(checks, "bridge_gone_check", gonePass, "result=" .. goneText)

        local alive = false
        pcall(function() alive = Bridge.alive() == true end)
        local dead = true
        pcall(function() dead = body:isDead() == true end)
        local squareNow = nil
        pcall(function() squareNow = body:getCurrentSquare() end)
        addCheck(checks, "companion_alive", alive and not dead and squareNow ~= nil,
            string.format("alive=%s dead=%s square=%s", tostring(alive), tostring(dead), tostring(squareNow ~= nil)))

        local failedNames, failed = {}, 0
        for _, c in ipairs(checks) do
            if not c.pass then
                failed = failed + 1
                failedNames[#failedNames + 1] = c.name
            end
        end
        state.checksDone = true
        if failed == 0 then
            finish("PASS")
        else
            finish("FAIL", "checks_failed", failedNames)
        end
    end

    onTick = function()
        if finished then return end
        local now = getTimestampMs()
        if now - state.startMs > TOTAL_TIMEOUT_MS then
            finish("FAIL", "timeout_" .. tostring(state.phase))
            return
        end
        if state.waitUntil ~= nil and now < state.waitUntil then return end
        local handler = handlers[state.phase]
        if handler == nil then
            finish("FAIL", "unknown_phase_" .. tostring(state.phase))
            return
        end
        local ok, err = pcall(handler, now)
        if not ok then
            finish("FAIL", "phase_error_" .. tostring(state.phase) .. "_" .. tostring(err))
        end
    end

    if Bridge == nil or type(Bridge.setMode) ~= "function" or type(Bridge.spawnZombie) ~= "function" then
        logLine("RESULT verdict=FAIL reason=bridge_missing")
        if done ~= nil then done() end
        return
    end
    if scanPlugin() == nil then
        logLine("RESULT verdict=FAIL reason=plugin_missing")
        if done ~= nil then done() end
        return
    end
    Events.OnTick.Add(onTick)
end

return BridgeScanTrial
