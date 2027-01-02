BridgeInjurySaveTrial = BridgeInjurySaveTrial or {}
local Trial = BridgeInjurySaveTrial

local TAG = "BRIDGE_INJURY_SAVE"
local PLAYER = { x = 10817, y = 10148, z = 0 }
local BRIDGE = { x = 10818.5, y = 10148.5, z = 0 }
local SPAWN = { x = 10818, y = 10148, z = 0 }
local SPAWN_TIMEOUT_MS = 15000
local TOTAL_TIMEOUT_MS = 150000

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

local function companionBody()
    if Bridge == nil or type(Bridge.alive) ~= "function" then return nil end
    local alive = false
    pcall(function() alive = Bridge.alive() == true end)
    if not alive then return nil end
    return Bridge.body
end

local function pinBody(body)
    if body == nil then return end
    pcall(function()
        body:setX(BRIDGE.x)
        body:setY(BRIDGE.y)
        body:setZ(PLAYER.z)
        body:setLastX(BRIDGE.x)
        body:setLastY(BRIDGE.y)
        body:setLastZ(PLAYER.z)
    end)
end

local function keepStage(state)
    local body = state.body
    if body == nil then return end
    local moved = false
    pcall(function()
        moved = math.abs(body:getX() - BRIDGE.x) > 0.05 or math.abs(body:getY() - BRIDGE.y) > 0.05
    end)
    if moved then pinBody(body) end
end

local function spawnFresh(state)
    local ok, res = pcall(function() return Bridge.spawnZombie(SPAWN.x, SPAWN.y, SPAWN.z) end)
    local text = ok and tostring(res) or ("error " .. tostring(res))
    logLine("SPAWN " .. text)
    if not ok then return false, text end
    local body = companionBody()
    if body == nil then return false, text end
    state.body = body
    pinBody(body)
    return true, text .. " body=" .. tostring(body)
end

local function flatten(t, prefix, out)
    if type(t) == "table" then
        local keys = {}
        for k in pairs(t) do keys[#keys + 1] = k end
        table.sort(keys, function(a, b) return tostring(a) < tostring(b) end)
        for _, k in ipairs(keys) do
            flatten(t[k], prefix .. "." .. tostring(k), out)
        end
    else
        out[prefix] = t
    end
end

local function snapDiff(a, b)
    local fa, fb = {}, {}
    flatten(a or {}, "s", fa)
    flatten(b or {}, "s", fb)
    local diffs = {}
    local seen = {}
    for k, va in pairs(fa) do
        seen[k] = true
        local vb = fb[k]
        if type(va) == "number" and type(vb) == "number" then
            if math.abs(va - vb) > 0.01 then
                diffs[#diffs + 1] = string.format("%s:%.3f->%.3f", k, va, vb)
            end
        elseif tostring(va) ~= tostring(vb) then
            diffs[#diffs + 1] = string.format("%s:%s->%s", k, tostring(va), tostring(vb))
        end
    end
    for k, vb in pairs(fb) do
        if not seen[k] then diffs[#diffs + 1] = string.format("%s:+%s", k, tostring(vb)) end
    end
    table.sort(diffs)
    return diffs
end

local function findRow(rows, key)
    for _, row in ipairs(rows or {}) do
        if row.key == key then return row end
    end
    return nil
end

local function rowHasLine(row, key)
    if row == nil then return false end
    for _, ln in ipairs(row.lines or {}) do
        if ln.key == key then return true end
    end
    return false
end

local function scanRow(wounds, key)
    for _, w in ipairs(wounds or {}) do
        if w.key == key then return w end
    end
    return nil
end

local reportResult

local function tickRun(state, now, api)
    local sub = state.sub
    keepStage(state)

    if sub == "inject" then
        SWMZombieTargetTest = { defendChance = 0, validate = false }
        local r1 = select(2, pcall(function() return CompanionInjury.testInjure("ForeArm_L", "SCRATCH") end))
        local r2 = select(2, pcall(function() return CompanionInjury.testInjure("Head", "BITE") end))
        local r3 = select(2, pcall(function() return CompanionInjury.testInjure("UpperLeg_R", "LACERATION") end))
        local s1, s2, s3 = tostring(r1), tostring(r2), tostring(r3)
        local okInj = string.find(s1, "ok", 1, true) == 1 and string.find(s2, "ok", 1, true) == 1
            and string.find(s3, "ok", 1, true) == 1
        local bandOk = false
        pcall(function()
            local part = BridgeCare.apply(state.body, { kind = "bandage", part = 2, life = 10.0, bandageType = "Base.Bandage" })
            bandOk = part ~= nil
        end)
        api.addCheck("fixture_injected", okInj and bandOk,
            string.format("inj=%s;%s;%s bandage=%s", s1, s2, s3, tostring(bandOk)))
        api.log("PLACE mode=injurysave case=despawn_respawn player=10817,10148 companion=10818.50,10148.50")
        state.subUntil = state.ticks + 120
        state.sub = "autosave_wait"
        return
    end

    if sub == "autosave_wait" then
        local rec = Bridge.store ~= nil and Bridge.store.injuries or nil
        local n = type(rec) == "table" and type(rec.parts) == "table" and #rec.parts or -1
        local ok = type(rec) == "table" and rec.v == 1 and n == 3
        if state.ticks < state.subUntil and not ok then return end
        api.addCheck("autosave_record", ok, string.format("record=%s v=%s parts=%d", tostring(rec ~= nil),
            tostring(type(rec) == "table" and rec.v or nil), n))
        state.before = BridgeHeal.captureInjuries(state.body)
        state.oldBody = state.body
        local res = "?"
        pcall(function() res = tostring(Bridge.despawn()) end)
        state.despawnRes = res
        local nilNow = Bridge.body == nil
        local rec2 = Bridge.store ~= nil and Bridge.store.injuries or nil
        local n2 = type(rec2) == "table" and #(rec2.parts or {}) or -1
        api.addCheck("despawn_saved", nilNow and rec2 ~= nil and n2 == 3,
            string.format("despawn=%s body=nil:%s record_parts=%d", res, tostring(nilNow), n2))
        local okSpawn, spawnText = spawnFresh(state)
        state.spawnText = spawnText
        local newBody = Bridge.body
        local restoredOk = okSpawn and newBody ~= nil and newBody ~= state.oldBody
        local after = nil
        if restoredOk then after = BridgeHeal.captureInjuries(newBody) end
        local diffs = {}
        if after ~= nil and state.before ~= nil then diffs = snapDiff(state.before, after) end
        local exact = restoredOk and #diffs == 0
        api.addCheck("respawn_body_restored", exact,
            string.format("spawn=%s new_body=%s restore_exact=%s diffs=%s", tostring(spawnText),
                tostring(newBody ~= nil and newBody ~= state.oldBody), tostring(#diffs == 0),
                #diffs == 0 and "none" or table.concat(diffs, ","):sub(1, 600)))
        api.addCheck("injuries_persisted_across_respawn", exact and restoredOk,
            string.format("before_parts=%d after_parts=%d", state.before ~= nil and #state.before.parts or -1,
                after ~= nil and #after.parts or -1))
        pinBody(newBody)
        pcall(function() Bridge.setMode("follow") end)
        state.subUntil = state.ticks + 20
        state.sub = "verify_live"
        return
    end

    if sub == "verify_live" then
        if state.ticks < state.subUntil then return end
        local body = state.body
        local wounds = BridgeHeal.scan(body) or {}
        local wFore = scanRow(wounds, "ForeArm_L")
        local wHead = scanRow(wounds, "Head")
        local wLeg = scanRow(wounds, "UpperLeg_R")
        local flagsOk = wFore ~= nil and wFore.bandaged == true and wHead ~= nil and wHead.bitten == true
            and wLeg ~= nil and wLeg.cut == true and wLeg.bleeding == true
        api.addCheck("scan_after_respawn", flagsOk,
            string.format("forearm_bandaged=%s head_bitten=%s leg_cut=%s leg_bleeding=%s describe=%s",
                tostring(wFore ~= nil and wFore.bandaged), tostring(wHead ~= nil and wHead.bitten),
                tostring(wLeg ~= nil and wLeg.cut), tostring(wLeg ~= nil and wLeg.bleeding),
                BridgeHeal.describe(wounds)))
        local snap = BridgeHealth.snapshot()
        local rFore = findRow(snap.rows, "ForeArm_L")
        local rHead = findRow(snap.rows, "Head")
        local rLeg = findRow(snap.rows, "UpperLeg_R")
        local uiOk = rFore ~= nil and rowHasLine(rFore, "IGUI_health_Bandaged")
            and rHead ~= nil and rowHasLine(rHead, "IGUI_health_Bitten")
            and rLeg ~= nil and rowHasLine(rLeg, "IGUI_health_Cut")
        api.addCheck("health_ui_after_respawn", uiOk,
            string.format("rows=%d forearm_bandaged=%s head_bitten=%s leg_cut=%s", #snap.rows,
                tostring(rFore ~= nil and rowHasLine(rFore, "IGUI_health_Bandaged")),
                tostring(rHead ~= nil and rowHasLine(rHead, "IGUI_health_Bitten")),
                tostring(rLeg ~= nil and rowHasLine(rLeg, "IGUI_health_Cut"))))
        SWMZombieTargetTest = { defendChance = 0, validate = false }
        local cleanRes = select(2, pcall(function() return CompanionInjury.testInjure("ForeArm_L", "CLEAN") end))
        local cleanText = tostring(cleanRes)
        state.cleanInjected = string.find(cleanText, "ok", 1, true) == 1
        api.log("CLEAN clear=" .. cleanText)
        state.subUntil = state.ticks + 120
        state.sub = "clean_clears"
        return
    end

    if sub == "clean_clears" then
        local rec = Bridge.store ~= nil and Bridge.store.injuries or nil
        local snap = BridgeHeal.captureInjuries(state.body)
        local n = snap ~= nil and #(snap.parts or {}) or -1
        local ok = state.cleanInjected and rec == nil and n == 0
        if state.ticks < state.subUntil and not ok then return end
        api.addCheck("clean_clears_record", ok,
            string.format("clean_fixture=%s record=%s captured_parts=%d", tostring(state.cleanInjected),
                tostring(rec ~= nil), n))
        pcall(function() state.prevBody = state.body end)
        local res = "?"
        pcall(function() res = tostring(Bridge.despawn()) end)
        local okSpawn, spawnText = spawnFresh(state)
        state.spawn2Text = spawnText
        api.addCheck("respawn_clean_stays_clean", okSpawn and state.body ~= nil,
            string.format("despawn=%s spawn=%s body=%s", res, tostring(spawnText), tostring(state.body ~= nil)))
        state.subUntil = state.ticks + 20
        state.sub = "clean_after_respawn"
        return
    end

    if sub == "clean_after_respawn" then
        if state.ticks < state.subUntil then return end
        local snap = BridgeHeal.captureInjuries(state.body)
        local n = snap ~= nil and #(snap.parts or {}) or -1
        local wounds = BridgeHeal.scan(state.body) or {}
        local rec = Bridge.store ~= nil and Bridge.store.injuries or nil
        local ok = n == 0 and #wounds == 0 and rec == nil
        api.addCheck("clean_after_respawn", ok,
            string.format("captured_parts=%d scan_wounds=%d record=%s", n, #wounds, tostring(rec ~= nil)))
        -- plugin gate
        local gateOk = false
        local savedGlobal = rawget(_G, "CompanionInjury")
        local pkg = rawget(_G, "swmzombietarget")
        local savedPkg = type(pkg) == "table" and pkg.CompanionInjury or nil
        rawset(_G, "CompanionInjury", nil)
        if type(pkg) == "table" then pcall(function() pkg.CompanionInjury = nil end) end
        local cap = BridgeHeal.captureInjuries(state.body)
        local saved = BridgeHeal.saveInjuries(true)
        local gateEn = BridgeHeal.companionInjuryOn() == true
        gateOk = gateEn == false and cap == nil and saved == false and Bridge.store.injuries == nil
        rawset(_G, "CompanionInjury", savedGlobal)
        if type(pkg) == "table" then pcall(function() pkg.CompanionInjury = savedPkg end) end
        api.addCheck("plugin_gate", gateOk,
            string.format("pluginOn=%s capture=%s save=%s record=%s", tostring(gateEn), tostring(cap ~= nil),
                tostring(saved), tostring(Bridge.store.injuries ~= nil)))
        api.addCheck("no_lua_error", true, "completed without phase error")
        reportResult(api.finish, state)
        return
    end
end

reportResult = function(finish, state)
    local failed = 0
    for _, c in ipairs(state.checks) do if not c.pass then failed = failed + 1 end end
    finish(failed == 0 and "PASS" or "FAIL", failed > 0 and "checks_failed" or nil)
end

function Trial.run(done)
    local finished = false
    local onTick = nil
    local state = {
        startMs = getTimestampMs(), waitStart = getTimestampMs(), waitUntil = 0, ticks = 0,
        phase = "setup", checks = {}, sub = nil, subUntil = 0,
    }
    local function finish(verdict, reason)
        if finished then return end
        finished = true
        if onTick ~= nil then Events.OnTick.Remove(onTick) end
        SWMZombieTargetTest = nil
        pcall(function()
            if Bridge ~= nil and type(Bridge.setOption) == "function" then
                Bridge.setOption("autoHeal", state.prevAutoHeal == true)
            end
        end)
        pcall(function()
            if state.prevSpeed ~= nil and UIManager ~= nil then
                UIManager.getSpeedControls():SetCurrentGameSpeed(state.prevSpeed)
            end
        end)
        pcall(function()
            if BridgeHeal ~= nil and type(BridgeHeal.selfStop) == "function" then BridgeHeal.selfStop("harness cleanup") end
        end)
        pcall(function() if Bridge.store ~= nil then Bridge.store.injuries = state.prevRecord end end)
        pcall(function()
            if CompanionInjury ~= nil and type(CompanionInjury.testInjure) == "function" and Bridge ~= nil and Bridge.body ~= nil then
                CompanionInjury.testInjure("ForeArm_L", "CLEAN")
            end
        end)
        pcall(function()
            if Bridge ~= nil and Bridge.body ~= nil then
                local bd = Bridge.body:getBodyDamage()
                if bd ~= nil then bd:RestoreToFullHealth() end
            end
        end)
        local passed, failed, failedNames = 0, 0, {}
        for _, c in ipairs(state.checks) do
            if c.pass then passed = passed + 1 else failed = failed + 1 failedNames[#failedNames + 1] = c.name end
        end
        local tail = ""
        if reason ~= nil then tail = tail .. " reason=" .. tostring(reason) end
        if #failedNames > 0 then tail = tail .. " failed=" .. table.concat(failedNames, ",") end
        logLine(string.format("RESULT verdict=%s checks=%d passed=%d failed=%d phase=%s elapsed_ms=%d%s",
            verdict, #state.checks, passed, failed, tostring(state.phase),
            getTimestampMs() - state.startMs, tail))
        if done ~= nil then done() end
    end
    local function setPhase(name, waitMs)
        local now = getTimestampMs()
        state.phase = name
        state.waitStart = now
        state.waitUntil = now + (waitMs or 0)
    end
    local api = { finish = finish, state = state, setPhase = setPhase, log = logLine,
        addCheck = function(name, pass, detail) addCheck(state.checks, name, pass, detail) end }
    local handlers = {}
    handlers.setup = function()
        if rawget(_G, "CompanionInjury") == nil then
            local pkg = rawget(_G, "swmzombietarget")
            if type(pkg) == "table" and type(pkg.CompanionInjury) == "table" then
                CompanionInjury = pkg.CompanionInjury
            end
        end
        if Bridge == nil or BridgeHeal == nil or type(CompanionInjury) ~= "table" or BridgeHealth == nil then
            finish("FAIL", "plugin_or_bridge_missing")
            return
        end
        local p = getSpecificPlayer(0)
        if p == nil then finish("FAIL", "no_player") return end
        protectPlayer(p)
        pcall(function() PZHarness.Fixtures.teleportToMiddle(p, PLAYER.x, PLAYER.y, PLAYER.z) end)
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
            state.prevRecord = Bridge.store.injuries
        end
        state.prevAutoHeal = BridgeData.optionOf(Bridge.store, "autoHeal")
        pcall(function() Bridge.setOption("autoHeal", false) end)
        pcall(function() state.prevSpeed = UIManager.getSpeedControls():getCurrentGameSpeed() end)
        pcall(function() UIManager.getSpeedControls():SetCurrentGameSpeed(1) end)
        pcall(function() Bridge.setMode("follow") end)
        local okSpawn, spawnText = spawnFresh(state)
        state.initialSpawn = spawnText
        logLine(string.format("STAGE setup mode=injurysave player=%d,%d companion=%.2f,%.2f spawn_ok=%s",
            PLAYER.x, PLAYER.y, BRIDGE.x, BRIDGE.y, tostring(okSpawn)))
        setPhase("wait_body", 100)
    end
    handlers.wait_body = function(now)
        local body = companionBody()
        local square = nil
        if body ~= nil then pcall(function() square = body:getCurrentSquare() end) end
        if body ~= nil and square ~= nil then
            state.body = body
            pinBody(body)
            setPhase("settle", 750)
            return
        end
        if now - state.waitStart > SPAWN_TIMEOUT_MS then finish("FAIL", "companion_missing") end
    end
    handlers.settle = function()
        local body = companionBody()
        if body == nil then finish("FAIL", "no_body") return end
        state.body = body
        pinBody(body)
        local bd = nil
        pcall(function() bd = body:getBodyDamage() end)
        local fnsOk = type(BridgeHeal.captureInjuries) == "function" and type(BridgeHeal.restoreInjuries) == "function"
            and type(BridgeHeal.saveInjuries) == "function" and type(BridgeHeal.persistInjuries) == "function"
        api.addCheck("plugin_present", type(CompanionInjury) == "table" and BridgeHeal.companionInjuryOn() == true
            and bd ~= nil and fnsOk,
            string.format("companionInjury=%s injuryOn=%s bodyDamage=%s fns=%s", tostring(type(CompanionInjury)),
                tostring(BridgeHeal.companionInjuryOn()), tostring(bd ~= nil), tostring(fnsOk)))
        state.sub = "inject"
        setPhase("run", 0)
    end
    handlers.run = function(now)
        return tickRun(state, now, api)
    end
    onTick = function()
        if finished then return end
        state.ticks = state.ticks + 1
        local now = getTimestampMs()
        if now - state.startMs > TOTAL_TIMEOUT_MS then
            finish("FAIL", "timeout_" .. tostring(state.phase))
            return
        end
        if state.waitUntil ~= nil and now < state.waitUntil then return end
        local handler = handlers[state.phase]
        if handler == nil then finish("FAIL", "unknown_phase_" .. tostring(state.phase)) return end
        local ok, err = pcall(handler, now)
        if not ok then finish("FAIL", "phase_error_" .. tostring(state.phase) .. "_" .. tostring(err)) end
    end
    Events.OnTick.Add(onTick)
end

return BridgeInjurySaveTrial
