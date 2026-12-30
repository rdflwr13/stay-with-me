BridgeInjuryTrial = BridgeInjuryTrial or {}
local Trial = BridgeInjuryTrial


local TAG = "BRIDGE_INJURY"
local PLAYER = { x = 10817, y = 10148, z = 0 }
local ARENA = { x = 10821, y = 10148, z = 0 }
local BRIDGE = { x = 10821.5, y = 10148.5, z = 0 }
local ZOMBIE = { x = 10822.15, y = 10148.5, z = 0 }

local SPAWN_TIMEOUT_MS = 15000
local SETTLE_MS = 500
local ATTACK_TIMEOUT_MS = 30000
local ROLL_TOTAL_TIMEOUT_MS = 180000
local WOUND_TOTAL_TIMEOUT_MS = 180000
local SELFTREAT_CASE_TIMEOUT_MS = 90000
local SELFTREAT_TOTAL_TIMEOUT_MS = 360000
local SELFCARE_CASE_TIMEOUT_MS = 90000
local SELFCARE_TOTAL_TIMEOUT_MS = 600000
local SELFCARE_NO_REPEAT_MS = 1500

local FIXTURE_TYPES = {
    ["Base.Bandage"] = true, ["Base.AlcoholWipes"] = true, ["Base.Tweezers"] = true,
    ["Base.Needle"] = true, ["Base.Thread"] = true,
}

local ROLL_CASES = {
    { id = "case1", kind = "SCRATCH", part = "Torso_Upper", partIndex = 6, blocked = false,
        garment = "tshirt", control = "control" },
    { id = "case2", kind = "LACERATION", part = "ForeArm_L", partIndex = 2, blocked = true,
        garment = "shirt", control = "control", onlyPart = true },
    { id = "case3", kind = "BITE", part = "UpperLeg_R", partIndex = 12, blocked = false,
        garment = "trousers", control = "control" },
    { id = "case4", natural = true },
}

local WOUND_CASES = {
    { id = "case1", kind = "SCRATCH", part = "ForeArm_L", partIndex = 2 },
    { id = "case2", kind = "LACERATION", part = "UpperLeg_R", partIndex = 12 },
    { id = "case3", kind = "BITE", part = "Neck", partIndex = 9 },
}

local SELF_CASES = {
    { id = "case1", part = "ForeArm_L", partIndex = 2, kind = "SCRATCH", anim = "BandageLeftArm",
        items = { { "Base.Bandage", 1 }, { "Base.AlcoholWipes", 1 } },
        sounds = { "FirstAidApplyAlcoholWipes", "FirstAidApplyBandage" } },
    { id = "case2", part = "UpperLeg_R", partIndex = 12, kind = "LACERATION", anim = "BandageRightLeg",
        items = { { "Base.Bandage", 1 }, { "Base.AlcoholWipes", 1 } },
        sounds = { "FirstAidApplyAlcoholWipes", "FirstAidApplyBandage" } },
    { id = "case3", part = "Torso_Upper", partIndex = 6, kind = "BITE", anim = "BandageUpperBody",
        items = { { "Base.Bandage", 1 }, { "Base.AlcoholWipes", 1 } },
        sounds = { "FirstAidApplyAlcoholWipes", "FirstAidApplyBandage" } },
    { id = "case4", part = "UpperLeg_L", partIndex = 11, kind = "DEEP_SHARD", anim = "BandageLeftLeg",
        items = { { "Base.Bandage", 2 }, { "Base.AlcoholWipes", 1 }, { "Base.Tweezers", 1 },
            { "Base.Needle", 1 }, { "Base.Thread", 1 } },
        sounds = { "FirstAidRemoveFromWound", "FirstAidApplyStitch", "FirstAidApplyAlcoholWipes",
            "FirstAidApplyBandage" } },
    { id = "case5", part = "ForeArm_L", partIndex = 2, kind = "DEEP_BULLET", anim = "BandageLeftArm",
        items = { { "Base.Bandage", 2 }, { "Base.AlcoholWipes", 1 }, { "Base.Tweezers", 1 },
            { "Base.Needle", 1 }, { "Base.Thread", 1 } },
        sounds = { "FirstAidRemoveFromWound", "FirstAidApplyStitch", "FirstAidApplyAlcoholWipes",
            "FirstAidApplyBandage" } },
}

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

local function resetWornItems(body)
    if body == nil then return end
    pcall(function()
        local worn = body:getWornItems()
        if worn == nil then return end
        for i = worn:size() - 1, 0, -1 do
            local item = worn:getItemByIndex(i)
            if item ~= nil then pcall(function() body:removeWornItem(item) end) end
        end
    end)
end

local function addGarment(body, fullType)
    local item = nil
    pcall(function() item = body:getInventory():AddItem(fullType) end)
    if item == nil then return nil end
    local loc = nil
    pcall(function() loc = item:getBodyLocation() end)
    if loc ~= nil then pcall(function() body:setWornItem(loc, item, false) end) end
    return item
end

local function itemHoleAt(item, partIndex)
    if item == nil then return 0 end
    local hole = 0
    pcall(function()
        local visual = item:getVisual()
        if visual ~= nil and BloodBodyPartType ~= nil then
            hole = tonumber(visual:getHole(BloodBodyPartType.FromIndex(partIndex))) or 0
        end
    end)
    return hole
end

local function garmentSnapshot(item, fullType)
    local snap = { item = item, fullType = fullType, id = -1, cond = -1, holes = -1 }
    if item == nil then return snap end
    pcall(function() snap.id = item:getID() end)
    pcall(function() snap.cond = item:getCondition() end)
    pcall(function() snap.holes = item:getHolesNumber() end)
    return snap
end

local function garmentChanged(snap, partIndex)
    local item = snap.item
    if item == nil then return false end
    local cond, holes, holeAt = -1, -1, 0
    pcall(function() cond = item:getCondition() end)
    pcall(function() holes = item:getHolesNumber() end)
    holeAt = itemHoleAt(item, partIndex)
    return cond, holes, holeAt
end

local function onlyHolePart(item, partIndex)
    if item == nil or BloodBodyPartType == nil then return false end
    local count = 0
    for i = 0, 16 do
        if itemHoleAt(item, i) > 0 then
            count = count + 1
            if i ~= partIndex then return false end
        end
    end
    return count == 1
end

local function bodyItems(body)
    if BridgeInventoryScan ~= nil and type(BridgeInventoryScan.items) == "function" then
        local ok, list = pcall(BridgeInventoryScan.items, body)
        if ok and type(list) == "table" then return list end
    end
    return {}
end

local function itemUses(item)
    local uses = 0
    local ok, v = pcall(function() return item:getCurrentUsesFloat() end)
    if ok and type(v) == "number" then uses = v
    else
        ok, v = pcall(function() return item:getCurrentUses() end)
        if ok and type(v) == "number" then uses = v end
    end
    return uses
end

local function invStats(body)
    local out = {}
    for _, it in ipairs(bodyItems(body)) do
        local ft = nil
        pcall(function() ft = it:getFullType() end)
        if ft ~= nil then
            local row = out[ft]
            if row == nil then row = { count = 0, uses = 0 } out[ft] = row end
            row.count = row.count + 1
            row.uses = row.uses + itemUses(it)
        end
    end
    return out
end

local function statCount(stats, fullType)
    local row = stats[fullType]
    return row ~= nil and row.count or 0
end

local function statUses(stats, fullType)
    local row = stats[fullType]
    return row ~= nil and row.uses or 0
end

local function clearFixtureItems(body)
    if body == nil then return end
    pcall(function()
        local inv = body:getInventory()
        local items = inv:getItems()
        for i = items:size() - 1, 0, -1 do
            local it = items:get(i)
            local ft = nil
            pcall(function() ft = it:getFullType() end)
            if ft ~= nil and FIXTURE_TYPES[ft] then inv:Remove(it) end
        end
    end)
end

local function addFixtureItem(body, fullType)
    pcall(function() body:getInventory():AddItem(fullType) end)
end

local function placeZombie(z, x, y, zz, body)
    if z == nil then return end
    pcall(function() z:setX(x) z:setY(y) z:setZ(zz) end)
    pcall(function() z:setLastX(x) z:setLastY(y) z:setLastZ(zz) end)
    pcall(function()
        local pf = z:getPathFindBehavior2()
        if pf ~= nil then
            if type(pf.cancel) == "function" then pf:cancel() end
            if type(pf.reset) == "function" then pf:reset() end
        end
    end)
    pcall(function() z:setPath2(nil) end)
    if body ~= nil then pcall(function() z:faceLocationF(body:getX(), body:getY()) end) end
end

local function spawnAttackZombie(state)
    local ok, list = pcall(addZombiesInOutfit, math.floor(ZOMBIE.x), math.floor(ZOMBIE.y), PLAYER.z,
        1, "Naked", 0, false, false, false, false, false, false, 1)
    local z = nil
    if ok and list ~= nil and list:size() > 0 then z = list:get(0) end
    if z == nil then return nil end
    placeZombie(z, ZOMBIE.x, ZOMBIE.y, PLAYER.z, state.body)
    state.zombies[#state.zombies + 1] = z
    return z
end

local function keepAttackStage(state)
    local body, z = state.body, state.attackZombie
    if body == nil or z == nil then return "?" end
    local moved = false
    pcall(function()
        moved = math.abs(body:getX() - BRIDGE.x) > 0.05 or math.abs(body:getY() - BRIDGE.y) > 0.05
    end)
    if moved then pinBody(body) end
    local zst = "?"
    pcall(function() zst = tostring(z:getActionStateName() or "") end)
    local active = zst == "attack" or zst == "attack-network" or zst == "hitreaction"
        or zst == "staggerback" or zst == "lunge"
    if not active then
        local off = false
        pcall(function()
            off = math.abs(z:getX() - ZOMBIE.x) > 0.05 or math.abs(z:getY() - ZOMBIE.y) > 0.05
        end)
        if off then placeZombie(z, ZOMBIE.x, ZOMBIE.y, PLAYER.z, body) end
        pcall(function() z:faceLocationF(body:getX(), body:getY()) end)
    end
    pcall(function() if z:getTarget() ~= body then z:setTarget(body) end end)
    pcall(function() body:faceLocationF(z:getX(), z:getY()) end)
    return zst
end

local function stageCombat(body)
    local res, ver = "", ""
    pcall(function() res = tostring(Bridge.run("0 combat stayback")) end)
    pcall(function() ver = tostring(Bridge.run("0 verbose on")) end)
    pcall(function() if BridgeMove ~= nil and type(BridgeMove.stopPath) == "function" then BridgeMove.stopPath(body) end end)
    pcall(function() if BridgeRoute ~= nil and type(BridgeRoute.reset) == "function" then BridgeRoute.reset() end end)
    pcall(function()
        if BridgeMelee ~= nil and type(BridgeMelee.resetCombat) == "function" then
            BridgeMelee.resetCombat(body, "injury trial", "none")
        end
    end)
    pcall(function()
        if BridgeFight ~= nil and type(BridgeFight.clearStepRecord) == "function" then
            BridgeFight.clearStepRecord()
        end
    end)
    pcall(function() body:getStats():set(CharacterStat.ENDURANCE, 1.0) end)
    return res, ver
end

local function historyStart()
    return BridgeSound ~= nil and type(BridgeSound.history) == "table" and #BridgeSound.history or 0
end

local function historyHas(startIdx, pattern)
    if BridgeSound == nil or type(BridgeSound.history) ~= "table" then return false end
    local needle = string.lower(tostring(pattern))
    for i = startIdx + 1, #BridgeSound.history do
        local entry = string.lower(tostring(BridgeSound.history[i]))
        if string.find(entry, needle, 1, true) ~= nil then return true end
    end
    return false
end

local function historyList(startIdx)
    if BridgeSound == nil or type(BridgeSound.history) ~= "table" then return "" end
    local out = {}
    for i = startIdx + 1, #BridgeSound.history do out[#out + 1] = tostring(BridgeSound.history[i]) end
    return table.concat(out, ",")
end

local function partNameOf(index)
    local name = "?"
    pcall(function() name = tostring(BodyPartType.FromIndex(index)) end)
    return name
end

local function selfHurtPool()
    local pool = {}
    if BridgeSpeech == nil or type(BridgeSpeech.get) ~= "function" then return pool end
    for i = 1, 20 do
        local key = "IGUI_NotAlone_Soc_EvSelfHurt_Near_" .. i
        local text = nil
        pcall(function() text = BridgeSpeech.get(key) end)
        if text == nil then break end
        pool[#pool + 1] = tostring(text)
    end
    return pool
end

local function selfHurtInPool(pool, text)
    if text == nil then return false end
    for _, line in ipairs(pool) do
        if line == tostring(text) then return true end
    end
    return false
end

local function speechPool(event)
    local pool = {}
    if BridgeSpeech == nil or type(BridgeSpeech.get) ~= "function" or event == nil then return pool end
    for i = 1, 20 do
        local key = "IGUI_NotAlone_Soc_" .. tostring(event) .. "_Near_" .. i
        local text = nil
        pcall(function() text = BridgeSpeech.get(key) end)
        if text == nil or text == key then break end
        pool[#pool + 1] = tostring(text)
    end
    return pool
end

local function resetCrySpeech()
    if Bridge ~= nil then
        Bridge.speakGraceUntil = 0
        Bridge.lastSpokeText = nil
        Bridge.lastSpokeWhere = nil
    end
    if BridgeMoments ~= nil then
        if type(BridgeMoments.cool) == "table" then BridgeMoments.cool["SelfHurt"] = 0 end
        BridgeMoments.info = "none"
    end
end

local function reportResult(finish, state)
    local failed = 0
    for _, c in ipairs(state.checks) do if not c.pass then failed = failed + 1 end end
    finish(failed == 0 and "PASS" or "FAIL", failed > 0 and "checks_failed" or nil)
end

local function runMode(mode, done, totalTimeout, prepareFn, tickFn)
    local finished = false
    local onTick = nil
    local state = {
        mode = mode, startMs = getTimestampMs(), phase = "setup", waitStart = getTimestampMs(),
        waitUntil = 0, checks = {}, zombies = {},
    }
    local function finish(verdict, reason)
        if finished then return end
        finished = true
        if onTick ~= nil then Events.OnTick.Remove(onTick) end
        SWMZombieTargetTest = nil
        if BridgeHeal ~= nil and type(BridgeHeal.selfStop) == "function" then
            pcall(BridgeHeal.selfStop, "harness cleanup")
        end
        if Bridge ~= nil and Bridge.body ~= nil then
            pcall(function() Bridge.body:setBumpType("") end)
        end
        for _, z in ipairs(state.zombies) do pcall(function() z:removeFromWorld() end) end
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
    local api = {
        finish = finish, state = state, setPhase = setPhase,
        addCheck = function(name, pass, detail) addCheck(state.checks, name, pass, detail) end,
        log = logLine,
    }
    local handlers = {}
    handlers.setup = function()
        if rawget(_G, "CompanionInjury") == nil then
            local pkg = rawget(_G, "swmzombietarget")
            if type(pkg) == "table" and type(pkg.CompanionInjury) == "table" then
                CompanionInjury = pkg.CompanionInjury
            end
        end
        if Bridge == nil or BridgeHeal == nil or type(CompanionInjury) ~= "table" then
            logLine(string.format("SETUP_FAIL bridge=%s bridgeHeal=%s companionInjury=%s",
                tostring(type(Bridge)), tostring(type(BridgeHeal)), tostring(type(CompanionInjury))))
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
        end
        pcall(function() Bridge.setMode("follow") end)
        local okCall, callRes = pcall(function() return Bridge.spawnZombie(ARENA.x, ARENA.y, ARENA.z) end)
        logLine(string.format("STAGE setup mode=%s pinned_arena=%d,%d pinned_player=%d,%d spawn=%s",
            mode, ARENA.x, ARENA.y, PLAYER.x, PLAYER.y, okCall and tostring(callRes) or ("error " .. tostring(callRes))))
        setPhase("wait_body", 100)
    end
    handlers.wait_body = function(now)
        local body = companionBody()
        local square = nil
        if body ~= nil then pcall(function() square = body:getCurrentSquare() end) end
        if body ~= nil and square ~= nil then
            setPhase("settle", 750)
            return
        end
        if now - state.waitStart > SPAWN_TIMEOUT_MS then finish("FAIL", "companion_missing") end
    end
    handlers.settle = function()
        setPhase("stage", 0)
    end
    handlers.stage = function()
        local body = companionBody()
        if body == nil then finish("FAIL", "no_body") return end
        pinBody(body)
        state.body = body
        state.healthBefore = 0
        pcall(function() state.healthBefore = body:getHealth() end)
        local combat, verbose = stageCombat(body)
        logLine(string.format("STAGE mode=%s pinned_player=%d,%d pinned_arena=%d,%d pinned_companion=%.2f,%.2f pinned_zombie=%.2f,%.2f combat=%s verbose=%s",
            mode, PLAYER.x, PLAYER.y, ARENA.x, ARENA.y, BRIDGE.x, BRIDGE.y, ZOMBIE.x, ZOMBIE.y,
            tostring(combat), tostring(verbose)))
        if prepareFn ~= nil then prepareFn(state, body, api) end
        setPhase("run", 0)
    end
    handlers.run = function(now)
        return tickFn(state, now, api)
    end
    onTick = function()
        if finished then return end
        local now = getTimestampMs()
        if now - state.startMs > totalTimeout then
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
        if not ok then finish("FAIL", "phase_error_" .. tostring(state.phase) .. "_" .. tostring(err)) end
    end
    Events.OnTick.Add(onTick)
end

local function tickRoll(state, now, api)
    state.substep = state.substep or "prep"
    if state.untilAt ~= nil and now < state.untilAt then return end
    if state.caseIndex == nil then
        state.caseIndex = 1
        state.rollAttempts = 0
        state.beforeSeq = 0
    end
    local last = CompanionInjury.lastRoll()
    local seq = last ~= nil and tonumber(last.seq) or 0
    if state.substep == "prep" then
        if state.caseIndex > #ROLL_CASES then
            api.addCheck("no_lua_error", true, "completed without phase error")
            reportResult(api.finish, state)
            return
        end
        local c = ROLL_CASES[state.caseIndex]
        state.cur = c
        state.beforeSeq = seq
        state.untilAt = nil
        resetCrySpeech()
        if c.natural then
            SWMZombieTargetTest = { defendChance = 0 }
            state.before = { hist = historyStart() }
            api.log(string.format("PLACE case=%s kind=NATURAL part=random pinned_companion=%.2f,%.2f pinned_zombie=%.2f,%.2f garment=none garment_id=none attempts=%d",
                c.id, BRIDGE.x, BRIDGE.y, ZOMBIE.x, ZOMBIE.y, state.rollAttempts))
        else
            resetWornItems(state.body)
            local targetType = c.garment == "tshirt" and "Base.Tshirt_ArmyGreen"
                or (c.garment == "shirt" and "Base.Shirt_Jockey01" or "Base.Trousers")
            local controlType = "Base.Shoes_TrainerTINT"
            local targetSnap = garmentSnapshot(addGarment(state.body, targetType), targetType)
            local ctrlSnap = garmentSnapshot(addGarment(state.body, controlType), controlType)
            state.before = {
                hist = historyStart(),
                target = targetSnap,
                control = ctrlSnap,
            }
            SWMZombieTargetTest = { defendChance = 0, part = c.part, woundKind = c.kind, blocked = c.blocked }
            api.log(string.format("PLACE case=%s kind=%s part=%s part_index=%d pinned_companion=%.2f,%.2f pinned_zombie=%.2f,%.2f garment=%s garment_id=%s control=%s control_id=%s attempts=%d",
                c.id, c.kind, c.part, c.partIndex, BRIDGE.x, BRIDGE.y, ZOMBIE.x, ZOMBIE.y,
                tostring(targetSnap.fullType), tostring(targetSnap.id), tostring(ctrlSnap.fullType),
                tostring(ctrlSnap.id), state.rollAttempts))
        end
        state.substep = "wait"
        state.caseStart = now
        return
    end
    if state.substep == "wait" then
        if now - state.caseStart > ATTACK_TIMEOUT_MS then
            api.addCheck(state.cur.id .. "_roll", false, "timeout waiting for attack roll")
            reportResult(api.finish, state)
            return
        end
        keepAttackStage(state)
        if seq > state.beforeSeq then
            state.rollAttempts = state.rollAttempts + 1
            local c = state.cur
            api.log(string.format("ROLL case=%s attempt=%d kind=%s part=%s part_index=%d blocked=%s noHit=%s hitReaction=%s",
                c.id, state.rollAttempts, tostring(last.kind), tostring(last.part), tonumber(last.partIndex) or -1,
                tostring(last.blocked), tostring(last.noHit), tostring(last.hitReaction)))
            local matched = false
            if c.natural then
                local k = tostring(last.kind)
                local pi = tonumber(last.partIndex) or -1
                matched = (k == "SCRATCH" or k == "LACERATION" or k == "BITE") and pi >= 0 and pi <= 16 and last.noHit ~= true
            else
                matched = tostring(last.kind) == c.kind and (tonumber(last.partIndex) or -1) == c.partIndex
                    and (last.blocked == true) == (c.blocked == true) and last.noHit ~= true
            end
            if matched then
                state.substep = "verify"
                state.untilAt = now + 150
            end
        end
        return
    end
    if state.substep == "verify" then
        local c = state.cur
        local roll = CompanionInjury.lastRoll()
        if c.natural then
            local k = tostring(roll.kind)
            local pi = tonumber(roll.partIndex) or -1
            local valid = (k == "SCRATCH" or k == "LACERATION" or k == "BITE") and pi >= 0 and pi <= 16 and roll.noHit ~= true
            api.addCheck("natural_roll_valid", valid, string.format("kind=%s part=%s part_index=%d blocked=%s noHit=%s",
                k, tostring(roll.part), pi, tostring(roll.blocked), tostring(roll.noHit)))
            local impactOk = false
            if k == "BITE" then impactOk = historyHas(state.before.hist, "bite")
            elseif k == "SCRATCH" or k == "LACERATION" then impactOk = historyHas(state.before.hist, "ZombieScratch") end
            api.addCheck("natural_sound", impactOk, "history=" .. historyList(state.before.hist))
        else
            local pidx = c.partIndex
            local target = state.before.target
            local control = state.before.control
            local tcond, tholes, tholeAt = garmentChanged(target, pidx)
            local ccond, choles = garmentChanged(control, pidx)
            api.addCheck(c.id .. "_roll",
                tostring(roll.kind) == c.kind and (tonumber(roll.partIndex) or -1) == pidx
                    and (roll.blocked == true) == (c.blocked == true),
                string.format("kind=%s part_index=%d blocked=%s expected=%s/%d/%s",
                    tostring(roll.kind), tonumber(roll.partIndex) or -1, tostring(roll.blocked),
                    c.kind, pidx, tostring(c.blocked)))
            local targetHoleOk = itemHoleAt(target.item, pidx) > 0
            api.addCheck(c.id .. "_target_hole", targetHoleOk,
                string.format("part=%s holeAt=%.2f holes=%d->%d", c.part, itemHoleAt(target.item, pidx),
                    target.holes, tholes))
            local condOk = target.cond >= 0 and tcond < target.cond
            api.addCheck(c.id .. "_cond_drop", condOk,
                string.format("item=%s cond=%d->%d", tostring(target.fullType), target.cond, tcond))
            local controlOk = ccond == control.cond and choles == control.holes
            api.addCheck(c.id .. "_control_unchanged", controlOk,
                string.format("item=%s cond=%d->%d holes=%d->%d", tostring(control.fullType),
                    control.cond, ccond, control.holes, choles))
            local ripOk = historyHas(state.before.hist, "ZombieRipClothing")
            api.addCheck(c.id .. "_rip_sound", ripOk, "history=" .. historyList(state.before.hist))
            if c.onlyPart then
                local single = onlyHolePart(target.item, pidx)
                api.addCheck(c.id .. "_single_part_hole", single,
                    string.format("part=%s holes=%d", c.part, tholes))
            end
        end
        local cryExpected = false
        if c.natural then
            local nk = tostring(roll.kind)
            cryExpected = (nk == "SCRATCH" or nk == "LACERATION" or nk == "BITE")
                and roll.blocked ~= true and roll.noHit ~= true
        else
            cryExpected = (c.kind == "SCRATCH" or c.kind == "LACERATION" or c.kind == "BITE")
                and c.blocked ~= true
        end
        local spokeText = Bridge ~= nil and Bridge.lastSpokeText or nil
        local spokeWhere = Bridge ~= nil and Bridge.lastSpokeWhere or nil
        local cryInfo = BridgeMoments ~= nil and tostring(BridgeMoments.info) or "nil"
        local cryPool = selfHurtPool()
        if cryExpected then
            local cryOk = spokeWhere == "overhead" and selfHurtInPool(cryPool, spokeText)
                and cryInfo == "EvSelfHurt"
            api.addCheck(c.id .. "_cry", cryOk, string.format("where=%s text=%s info=%s pool=%d",
                tostring(spokeWhere), tostring(spokeText), cryInfo, #cryPool))
        else
            local cryOk = spokeText == nil and cryInfo ~= "EvSelfHurt"
            api.addCheck(c.id .. "_no_cry", cryOk, string.format("where=%s text=%s info=%s",
                tostring(spokeWhere), tostring(spokeText), cryInfo))
        end
        state.caseIndex = state.caseIndex + 1
        state.substep = "prep"
        state.untilAt = now + 250
        return
    end
end

local function partRawMatches(tableRow, p)
    if tableRow == nil or p == nil then return false end
    local function sameBool(key, value) return tableRow[key] == value end
    local function near(key, value) return math.abs((tonumber(tableRow[key]) or -999) - value) < 0.01 end
    return sameBool("scratched", p:scratched()) and sameBool("cut", p:isCut())
        and sameBool("bitten", p:bitten()) and sameBool("bleeding", p:bleeding())
        and sameBool("bandaged", p:bandaged()) and sameBool("deep", p:isDeepWounded())
        and sameBool("infectedWound", p:isInfectedWound()) and sameBool("glass", p:haveGlass())
        and sameBool("bullet", p:haveBullet()) and near("scratchTime", p:getScratchTime())
        and near("cutTime", p:getCutTime()) and near("biteTime", p:getBiteTime())
end

local function partIsClean(p)
    if p == nil then return false end
    return not p:HasInjury() and not p:scratched() and not p:isCut() and not p:bitten()
        and not p:bleeding() and not p:bandaged() and not p:isDeepWounded() and not p:haveGlass()
        and not p:haveBullet() and not p:isInfectedWound() and not p:stitched()
        and p:getScratchTime() <= 0 and p:getCutTime() <= 0 and p:getBiteTime() <= 0
        and p:getDeepWoundTime() <= 0 and p:getBleedingTime() <= 0 and p:getBandageLife() <= 0
        and p:getStitchTime() <= 0 and p:getAlcoholLevel() <= 0
end

local function scanFlagMatch(w, p)
    if w == nil or p == nil then return false end
    return (w.scratched == true) == p:scratched() and (w.cut == true) == p:isCut()
        and (w.bitten == true) == p:bitten() and (w.bleeding == true) == p:bleeding()
        and (w.deep == true) == p:isDeepWounded() and (w.glass == true) == p:haveGlass()
        and (w.bullet == true) == p:haveBullet() and (w.infected == true) == p:isInfectedWound()
        and (w.bandaged == true) == p:bandaged() and (w.stitched == true) == p:stitched()
end

local function tickWound(state, now, api)
    state.substep = state.substep or "prep"
    if state.untilAt ~= nil and now < state.untilAt then return end
    if state.caseIndex == nil then
        state.caseIndex = 1
        state.rollAttempts = 0
        state.beforeSeq = 0
    end
    local last = CompanionInjury.lastRoll()
    local seq = last ~= nil and tonumber(last.seq) or 0
    if state.substep == "prep" then
        if state.caseIndex > #WOUND_CASES then
            api.addCheck("no_lua_error", true, "completed without phase error")
            reportResult(api.finish, state)
            return
        end
        local c = WOUND_CASES[state.caseIndex]
        state.cur = c
        local bd = nil
        pcall(function() bd = state.body:getBodyDamage() end)
        if bd == nil then
            api.addCheck("append_installed", false, "body:getBodyDamage() nil")
            reportResult(api.finish, state)
            return
        end
        if state.caseIndex == 1 then
            local apiOk = type(CompanionInjury) == "table" and type(CompanionInjury.injuries) == "function"
            api.addCheck("append_installed", apiOk, "bodyDamage=" .. tostring(bd ~= nil) .. " companionInjury=" .. tostring(apiOk))
        end
        pcall(function() bd:RestoreToFullHealth() end)
        state.beforeSeq = seq
        state.reactionSeen = false
        state.before = { hist = historyStart() }
        SWMZombieTargetTest = { defendChance = 0, part = c.part, woundKind = c.kind, blocked = false }
        api.log(string.format("PLACE mode=injurywound case=%s kind=%s part=%s part_index=%d pinned_companion=%.2f,%.2f pinned_zombie=%.2f,%.2f garment=none garment_id=none attempts=%d",
            c.id, c.kind, c.part, c.partIndex, BRIDGE.x, BRIDGE.y, ZOMBIE.x, ZOMBIE.y, state.rollAttempts))
        state.substep = "wait"
        state.caseStart = now
        return
    end
    if state.substep == "wait" then
        if now - state.caseStart > ATTACK_TIMEOUT_MS then
            api.addCheck(state.cur.id .. "_roll", false, "timeout waiting for attack roll")
            reportResult(api.finish, state)
            return
        end
        keepAttackStage(state)
        pcall(function()
            local asn = tostring(state.body:getActionStateName() or "")
            local hr = tostring(state.body:getHitReaction() or "")
            if asn == "hitreaction" or (hr ~= "" and string.find(string.lower(hr), "bite", 1, true) ~= nil) then
                state.reactionSeen = true
            end
        end)
        if seq > state.beforeSeq then
            state.rollAttempts = state.rollAttempts + 1
            local c = state.cur
            api.log(string.format("ROLL case=%s attempt=%d kind=%s part=%s part_index=%d blocked=%s noHit=%s hitReaction=%s",
                c.id, state.rollAttempts, tostring(last.kind), tostring(last.part), tonumber(last.partIndex) or -1,
                tostring(last.blocked), tostring(last.noHit), tostring(last.hitReaction)))
            local matched = tostring(last.kind) == c.kind and (tonumber(last.partIndex) or -1) == c.partIndex
                and last.blocked ~= true and last.noHit ~= true
            if matched then
                state.substep = "verify"
                state.untilAt = now + 300
            end
        end
        return
    end
    if state.substep == "verify" then
        local c = state.cur
        local roll = CompanionInjury.lastRoll()
        local body = state.body
        local bd, p, pname = nil, nil, c.part
        pcall(function() bd = body:getBodyDamage() end)
        pcall(function() p = bd:getBodyParts():get(c.partIndex) end)
        local flagsOk, timerOk, detail = false, false, "no part"
        local key = c.kind
        local timerKey = key == "SCRATCH" and "scratchTime" or (key == "LACERATION" and "cutTime" or "biteTime")
        local timerVal = 0
        if p ~= nil then
            if key == "SCRATCH" then
                timerVal = p:getScratchTime()
                flagsOk = p:scratched() and p:HasInjury() and not p:bleeding()
                timerOk = timerVal > 0
            elseif key == "LACERATION" then
                timerVal = p:getCutTime()
                flagsOk = p:isCut() and p:HasInjury() and p:bleeding()
                timerOk = timerVal > 0
            else
                timerVal = p:getBiteTime()
                local infState = p:IsInfected() or p:IsFakeInfected()
                if bd ~= nil then
                    local okInf = false
                    pcall(function() okInf = bd:isInfected() or bd:isIsFakeInfected() end)
                    infState = infState or okInf
                end
                flagsOk = p:bitten() and p:HasInjury() and p:bleeding() and p:isInfectedWound() and infState
                timerOk = timerVal > 0
            end
            detail = string.format("kind=%s scratched=%s cut=%s bitten=%s bleeding=%s infectedWound=%s injury=%s %s=%.2f",
                key, tostring(p:scratched()), tostring(p:isCut()), tostring(p:bitten()), tostring(p:bleeding()),
                tostring(p:isInfectedWound()), tostring(p:HasInjury()), timerKey, timerVal)
        end
        api.addCheck(c.id .. "_part_flags", flagsOk, detail)
        api.addCheck(c.id .. "_part_timer", timerOk, string.format("%s=%.2f", timerKey, timerVal))
        local snapOk = false
        local snapDetail = "no row"
        local inv = CompanionInjury.injuries()
        local row = inv ~= nil and inv[c.part] or nil
        local desc = tostring(CompanionInjury.describe())
        if row ~= nil and p ~= nil then
            snapOk = partRawMatches(row, p) and string.find(desc, c.part, 1, true) ~= nil
            snapDetail = string.format("row=%s describe=%s", tostring(row ~= nil), desc)
        end
        api.addCheck(c.id .. "_lua_snapshot_match", snapOk, snapDetail)
        local scanOk = false
        local scanDetail = "scan missing"
        local wounds = BridgeHeal.scan(body)
        local w = nil
        for _, item in ipairs(wounds or {}) do if item.key == c.part then w = item break end end
        if w ~= nil and p ~= nil then
            scanOk = scanFlagMatch(w, p)
            scanDetail = string.format("wound=%s describe=%s", tostring(scanOk), BridgeHeal.describe(wounds))
        elseif type(wounds) == "table" then
            scanDetail = "no part; describe=" .. BridgeHeal.describe(wounds)
        end
        api.addCheck(c.id .. "_bridgescan_match", scanOk, scanDetail)
        local clean = true
        local dirty = {}
        local parts = nil
        pcall(function() parts = bd:getBodyParts() end)
        if parts ~= nil then
            for i = 0, 16 do
                if i ~= c.partIndex then
                    local q = parts:get(i)
                    if q == nil or not partIsClean(q) then clean = false dirty[#dirty + 1] = tostring(i) end
                end
            end
        else
            clean = false
        end
        if inv ~= nil then
            local n = 0
            for _ in pairs(inv) do n = n + 1 end
            if n ~= 1 or inv[c.part] == nil then clean = false dirty[#dirty + 1] = "invkeys=" .. tostring(n) end
        end
        api.addCheck(c.id .. "_other_parts_clean", clean, "dirty=" .. table.concat(dirty, ","))
        local overall, hp, dead = -1, -1, true
        pcall(function() overall = bd:getOverallBodyHealth() end)
        pcall(function() hp = body:getHealth() end)
        pcall(function() dead = body:isDead() == true end)
        local healthOk = math.abs(overall - 100) < 0.01 and math.abs(hp - state.healthBefore) < 0.001 and not dead
        api.addCheck(c.id .. "_health_unchanged", healthOk,
            string.format("overall=%.2f bodyHealth=%.2f->%.2f dead=%s", overall, state.healthBefore, hp, tostring(dead)))
        local hrNow = ""
        pcall(function() hrNow = tostring(body:getHitReaction() or "") end)
        local reactionOk = state.reactionSeen == true or hrNow ~= ""
        api.addCheck(c.id .. "_reaction_seen", reactionOk,
            string.format("sampled=%s hitReaction=%s rollReaction=%s", tostring(state.reactionSeen),
                hrNow, tostring(roll.hitReaction)))
        local impact = key == "BITE" and historyHas(state.before.hist, "bite")
            or historyHas(state.before.hist, "ZombieScratch")
        api.addCheck(c.id .. "_sound_seen", impact, "history=" .. historyList(state.before.hist))
        state.caseIndex = state.caseIndex + 1
        state.substep = "prep"
        state.untilAt = now + 500
        return
    end
end

local function selfCaseStateOk(c, p, bd)
    if p == nil then return false, "no part" end
    local detail = string.format("scratched=%s cut=%s bitten=%s bleeding=%s bandaged=%s stitched=%s infectedWound=%s scratchTime=%.2f cutTime=%.2f biteTime=%.2f stitchTime=%.2f glass=%s alcohol=%.2f",
        tostring(p:scratched()), tostring(p:isCut()), tostring(p:bitten()), tostring(p:bleeding()),
        tostring(p:bandaged()), tostring(p:stitched()), tostring(p:isInfectedWound()),
        p:getScratchTime(), p:getCutTime(), p:getBiteTime(), p:getStitchTime(),
        tostring(p:haveGlass()), p:getAlcoholLevel())
    local ok = p:bandaged() and not p:bleeding() and p:getAlcoholLevel() > 0
    if c.kind == "SCRATCH" then
        ok = ok and p:getScratchTime() > 0
    elseif c.kind == "LACERATION" then
        ok = ok and p:getCutTime() > 0
    elseif c.kind == "BITE" then
        local infState = p:IsInfected() or p:IsFakeInfected()
        if bd ~= nil then pcall(function() infState = infState or bd:isInfected() or bd:isIsFakeInfected() end) end
        ok = ok and p:getBiteTime() > 0 and infState
        detail = detail .. " zombieInfection=" .. tostring(infState == true)
    else
        ok = ok and not p:haveGlass() and not p:haveBullet() and p:getStitchTime() > 0
    end
    return ok, detail
end

local function selfConsumeOk(c, before, after)
    local detail = {}
    local ok = true
    local bandBefore, bandAfter = statCount(before, "Base.Bandage"), statCount(after, "Base.Bandage")
    local bandUsed = bandBefore - bandAfter
    local maxBand = (c.kind == "DEEP_SHARD" or c.kind == "DEEP_BULLET") and 2 or 1
    if bandUsed < 1 or bandUsed > maxBand then ok = false end
    detail[#detail + 1] = string.format("bandage=%d->%d", bandBefore, bandAfter)
    local alcBefore, alcAfter = statUses(before, "Base.AlcoholWipes"), statUses(after, "Base.AlcoholWipes")
    local alcCountBefore, alcCountAfter = statCount(before, "Base.AlcoholWipes"), statCount(after, "Base.AlcoholWipes")
    if not (alcAfter < alcBefore or alcCountAfter < alcCountBefore) then ok = false end
    detail[#detail + 1] = string.format("alcoholUses=%.2f->%.2f count=%d->%d",
        alcBefore, alcAfter, alcCountBefore, alcCountAfter)
    if c.kind == "DEEP_SHARD" or c.kind == "DEEP_BULLET" then
        local twB, twA = statCount(before, "Base.Tweezers"), statCount(after, "Base.Tweezers")
        if twA < 1 or twA ~= twB then ok = false end
        detail[#detail + 1] = string.format("tweezers=%d->%d", twB, twA)
        local ndB, ndA = statCount(before, "Base.Needle"), statCount(after, "Base.Needle")
        if ndA < 1 then ok = false end
        detail[#detail + 1] = string.format("needle=%d->%d", ndB, ndA)
        local thB, thA = statUses(before, "Base.Thread"), statUses(after, "Base.Thread")
        local thCB, thCA = statCount(before, "Base.Thread"), statCount(after, "Base.Thread")
        if not (thA < thB or thCA < thCB) then ok = false end
        detail[#detail + 1] = string.format("threadUses=%.2f->%.2f count=%d->%d", thB, thA, thCB, thCA)
    end
    return ok, table.concat(detail, " ")
end

local function verifySelfCase(state, api, c)
    local body = state.body
    local bd, p = nil, nil
    pcall(function() bd = body:getBodyDamage() end)
    pcall(function() p = bd:getBodyParts():get(c.partIndex) end)
    local dd = BridgeHeal.selfDone or 0
    local sdone = BridgeHeal.self ~= nil and BridgeHeal.self.done or 0
    local missing = BridgeHeal.selfMissing or (BridgeHeal.self ~= nil and BridgeHeal.self.missing) or {}
    local active = BridgeHeal.self ~= nil and BridgeHeal.self.active == true
    api.addCheck(c.id .. "_finished", not active and sdone > 0 and dd > 0,
        string.format("active=%s selfDone=%s self.done=%s", tostring(active), tostring(dd), tostring(sdone)))
    local bumpSeen = state.observedBumps[c.anim] == true
    local bumpFinal = ""
    pcall(function() bumpFinal = tostring(body:getBumpType() or "") end)
    local bumpCleared = bumpFinal == "" or string.find(bumpFinal, "Bandage", 1, true) == nil
    local observed = {}
    for k in pairs(state.observedBumps) do observed[#observed + 1] = tostring(k) end
    table.sort(observed)
    api.addCheck(c.id .. "_anim", bumpSeen and bumpCleared,
        string.format("expected=%s observed=%s final=%s cleared=%s", c.anim, table.concat(observed, ","),
            bumpFinal, tostring(bumpCleared)))
    local missingSounds = {}
    for _, snd in ipairs(c.sounds) do
        if not historyHas(state.beforeHist, snd) then missingSounds[#missingSounds + 1] = snd end
    end
    api.addCheck(c.id .. "_sounds", #missingSounds == 0,
        "missing=" .. table.concat(missingSounds, ",") .. " history=" .. historyList(state.beforeHist))
    local stateOk, stateDetail = selfCaseStateOk(c, p, bd)
    api.addCheck(c.id .. "_state", stateOk, stateDetail)
    local afterInv = invStats(body)
    local consumeOk, consumeDetail = selfConsumeOk(c, state.beforeInv, afterInv)
    api.addCheck(c.id .. "_inventory", consumeOk, consumeDetail)
    api.addCheck(c.id .. "_missing", #missing == 0, "selfMissing=" .. tostring(#missing))
    local overall, hp, dead = -1, -1, true
    pcall(function() overall = bd:getOverallBodyHealth() end)
    pcall(function() hp = body:getHealth() end)
    pcall(function() dead = body:isDead() == true end)
    local healthOk = math.abs(overall - 100) < 0.01 and math.abs(hp - state.healthBefore) < 0.001 and not dead
    api.addCheck(c.id .. "_health", healthOk,
        string.format("overall=%.2f bodyHealth=%.2f->%.2f dead=%s", overall, state.healthBefore, hp, tostring(dead)))
end

local function tickSelfTreat(state, now, api)
    state.substep = state.substep or "prep"
    if state.untilAt ~= nil and now < state.untilAt then return end
    if state.caseIndex == nil then state.caseIndex = 1 end
    if state.substep == "prep" then
        if state.caseIndex > #SELF_CASES then
            api.addCheck("no_lua_error", true, "completed without phase error")
            reportResult(api.finish, state)
            return
        end
        local c = SELF_CASES[state.caseIndex]
        state.cur = c
        local bd = nil
        pcall(function() bd = state.body:getBodyDamage() end)
        if bd == nil then
            api.addCheck("append_installed", false, "body:getBodyDamage() nil")
            reportResult(api.finish, state)
            return
        end
        pcall(function() bd:RestoreToFullHealth() end)
        clearFixtureItems(state.body)
        for _, pair in ipairs(c.items) do
            for _ = 1, pair[2] do addFixtureItem(state.body, pair[1]) end
        end
        pcall(function() if Bridge.itemsChanged ~= nil then Bridge.itemsChanged() end end)
        state.beforeInv = invStats(state.body)
        state.beforeHist = historyStart()
        state.observedBumps = {}
        local okInject, injectRes = pcall(function() return CompanionInjury.testInjure(c.part, c.kind) end)
        local injectText = okInject and tostring(injectRes) or ("error " .. tostring(injectRes))
        state.injectOk = okInject and string.find(injectText, "ok", 1, true) == 1
        api.addCheck(c.id .. "_fixture", state.injectOk, injectText)
        api.log(string.format("PLACE mode=selftreat case=%s kind=%s part=%s part_index=%d pinned_companion=%.2f,%.2f garment=fixture garment_id=none attempts=%d",
            c.id, c.kind, c.part, c.partIndex, BRIDGE.x, BRIDGE.y, state.rollAttempts or 0))
        state.substep = "arm"
        state.untilAt = now + 300
        return
    end
    if state.substep == "arm" then
        local c = state.cur
        local res = ""
        pcall(function() res = tostring(Bridge.run("0 heal self")) end)
        api.log("HEAL_SELF case=" .. c.id .. " result=" .. res)
        state.healRes = res
        if BridgeHeal.self == nil or BridgeHeal.self.active ~= true then
            api.addCheck(c.id .. "_finished", false, "self not active after command: " .. res)
            state.caseIndex = state.caseIndex + 1
            state.substep = "prep"
            state.untilAt = now + 300
            return
        end
        state.substep = "treat"
        state.caseStart = now
        return
    end
    if state.substep == "treat" then
        local c = state.cur
        local bump = ""
        pcall(function() bump = tostring(state.body:getBumpType() or "") end)
        if bump ~= "" then state.observedBumps[bump] = true end
        if now - state.caseStart > SELFTREAT_CASE_TIMEOUT_MS then
            api.addCheck(c.id .. "_finished", false, "timeout waiting for self treatment")
            pcall(function() BridgeHeal.selfStop("harness timeout") end)
            state.caseIndex = state.caseIndex + 1
            state.substep = "prep"
            state.untilAt = now + 300
            return
        end
        if BridgeHeal.self.active ~= true then
            state.substep = "verify"
            state.untilAt = now + 150
        end
        return
    end
    if state.substep == "verify" then
        verifySelfCase(state, api, state.cur)
        state.caseIndex = state.caseIndex + 1
        state.substep = "prep"
        state.untilAt = now + 250
        return
    end
end

local function resetProbeSpeech()
    resetCrySpeech()
    if Bridge ~= nil then
        Bridge.lastSpokeAt = 0
        Bridge.lastSpokeText = nil
        Bridge.lastSpokeWhere = nil
    end
    if BridgeMoments ~= nil then
        if type(BridgeMoments.cool) == "table" then
            BridgeMoments.cool["EvSelfNeedBandage"] = 0
            BridgeMoments.cool["EvSelfTreatStart"] = 0
            BridgeMoments.cool["EvSelfTreatDone"] = 0
            BridgeMoments.cool["EvSelfTreatInterrupted"] = 0
            BridgeMoments.cool["EvSelfTreatStep"] = 0
        end
        BridgeMoments.info = "none"
        BridgeMoments.known = nil
        BridgeMoments.pending = {}
    end
end

local function sampleSpeech(state)
    if Bridge == nil or Bridge.lastSpokeText == nil then return end
    local text = tostring(Bridge.lastSpokeText)
    local info = BridgeMoments ~= nil and tostring(BridgeMoments.info) or "none"
    local at = tonumber(Bridge.lastSpokeAt) or 0
    if state.sampleText == text and state.sampleInfo == info and state.sampleAt == at then return end
    state.sampleText, state.sampleInfo, state.sampleAt = text, info, at
    state.speechLog = state.speechLog or {}
    state.speechLog[#state.speechLog + 1] = { text = text, info = info, where = tostring(Bridge.lastSpokeWhere), at = at }
end

local function removeZombieNow(z)
    if z == nil then return end
    pcall(function() z:removeFromWorld() end)
end

local function selfCareCase(index)
    if index <= #SELF_CASES then return SELF_CASES[index] end
    if index == #SELF_CASES + 1 then
        return { id = "abort", kind = "ABORT", woundKind = "LACERATION", part = "ForeArm_L", partIndex = 2,
            anim = "BandageLeftArm", items = { { "Base.Bandage", 1 }, { "Base.AlcoholWipes", 1 } }, sounds = {} }
    end
    if index == #SELF_CASES + 2 then
        return { id = "missing", kind = "MISSING", woundKind = "LACERATION", part = "ForeArm_L", partIndex = 2,
            anim = "BandageLeftArm", items = {}, sounds = {} }
    end
    return nil
end

local function tickSelfCare(state, now, api)
    sampleSpeech(state)
    state.substep = state.substep or "prep"
    if state.untilAt ~= nil and now < state.untilAt then return end
    if state.caseIndex == nil then state.caseIndex = 1 end
    if state.substep == "prep" then
        local c = selfCareCase(state.caseIndex)
        if c == nil then
            api.addCheck("no_lua_error", true, "completed without phase error")
            reportResult(api.finish, state)
            return
        end
        state.cur = c
        local bd = nil
        pcall(function() bd = state.body:getBodyDamage() end)
        if bd == nil then
            api.addCheck("append_installed", false, "body:getBodyDamage() nil")
            reportResult(api.finish, state)
            return
        end
        pcall(function() bd:RestoreToFullHealth() end)
        clearFixtureItems(state.body)
        for _, pair in ipairs(c.items) do
            for _ = 1, pair[2] do addFixtureItem(state.body, pair[1]) end
        end
        pcall(function() if Bridge.itemsChanged ~= nil then Bridge.itemsChanged() end end)
        if BridgeHeal.self ~= nil then
            BridgeHeal.self.emptySig = nil
            BridgeHeal.self.emptyUntil = 0
            BridgeHeal.self.quietSince = nil
        end
        resetProbeSpeech()
        state.speechLog = {}
        state.sampleText, state.sampleInfo, state.sampleAt = nil, nil, nil
        state.beforeInv = invStats(state.body)
        state.beforeHist = historyStart()
        state.observedBumps = {}
        if c.kind == "ABORT" then
            SWMZombieTargetTest = { defendChance = 100 }
        else
            SWMZombieTargetTest = { defendChance = 0 }
        end
        local okInject, injectRes = pcall(function() return CompanionInjury.testInjure(c.part, c.woundKind or c.kind) end)
        local injectText = okInject and tostring(injectRes) or ("error " .. tostring(injectRes))
        state.injectOk = okInject and string.find(injectText, "ok", 1, true) == 1
        api.addCheck(c.id .. "_fixture", state.injectOk, injectText)
        api.log(string.format("PLACE mode=selfcare case=%s kind=%s part=%s part_index=%d pinned_companion=%.2f,%.2f garment=fixture garment_id=none attempts=%d",
            c.id, c.kind, c.part, c.partIndex, BRIDGE.x, BRIDGE.y, state.rollAttempts or 0))
        state.caseStart = now
        state.untilAt = nil
        if c.kind == "MISSING" then
            state.substep = "speak"
        else
            state.substep = "arm"
        end
        return
    end
    local c = state.cur
    if state.substep == "arm" then
        if BridgeHeal.self ~= nil and BridgeHeal.self.active == true then
            if c.kind == "ABORT" then
                api.addCheck("abort_started", true, "info=" .. tostring(BridgeHeal.self.info))
                state.abortZombie = spawnAttackZombie(state)
                if state.abortZombie == nil then
                    api.addCheck("abort_spawn", false, "no zombie spawned")
                    state.caseIndex = state.caseIndex + 1
                    state.substep = "prep"
                    state.untilAt = now + 300
                    return
                end
                placeZombie(state.abortZombie, ZOMBIE.x, ZOMBIE.y, PLAYER.z, state.body)
                pcall(function() state.abortZombie:setTarget(state.body) end)
                api.log(string.format("ABORT case=abort zombie=%.2f,%.2f companion=%.2f,%.2f",
                    ZOMBIE.x, ZOMBIE.y, BRIDGE.x, BRIDGE.y))
                state.substep = "waitstop"
                state.caseStart = now
                return
            end
            api.addCheck(c.id .. "_auto_started", true, "info=" .. tostring(BridgeHeal.self.info))
            api.log("HEAL_SELF_AUTO case=" .. c.id .. " info=" .. tostring(BridgeHeal.self.info))
            state.substep = "treat"
            state.caseStart = now
            return
        end
        if now - state.caseStart > SELFCARE_CASE_TIMEOUT_MS then
            local name = c.kind == "ABORT" and "abort_started" or (c.id .. "_auto_started")
            api.addCheck(name, false, "timeout info=" .. tostring(BridgeHeal.self ~= nil and BridgeHeal.self.info or "nil"))
            state.caseIndex = state.caseIndex + 1
            state.substep = "prep"
            state.untilAt = now + 300
        end
        return
    end
    if state.substep == "treat" then
        local bump = ""
        pcall(function() bump = tostring(state.body:getBumpType() or "") end)
        if bump ~= "" then state.observedBumps[bump] = true end
        if now - state.caseStart > SELFCARE_CASE_TIMEOUT_MS then
            api.addCheck(c.id .. "_finished", false, "timeout waiting for automatic self treatment")
            pcall(function() BridgeHeal.selfStop("harness timeout") end)
            state.caseIndex = state.caseIndex + 1
            state.substep = "prep"
            state.untilAt = now + 300
            return
        end
        if BridgeHeal.self == nil or BridgeHeal.self.active ~= true then
            state.substep = "verify"
            state.untilAt = now + 150
        end
        return
    end
    if state.substep == "verify" then
        verifySelfCase(state, api, c)
        state.caseIndex = state.caseIndex + 1
        state.substep = "prep"
        state.untilAt = now + 250
        return
    end
    if state.substep == "waitstop" then
        local z = state.abortZombie
        if z ~= nil and BridgeHeal.self ~= nil and BridgeHeal.self.active == true then
            pcall(function()
                if math.abs(z:getX() - ZOMBIE.x) > 0.05 or math.abs(z:getY() - ZOMBIE.y) > 0.05 then
                    placeZombie(z, ZOMBIE.x, ZOMBIE.y, PLAYER.z, state.body)
                end
            end)
        end
        local active = BridgeHeal.self ~= nil and BridgeHeal.self.active == true
        if not active then
            local info = BridgeHeal.self ~= nil and tostring(BridgeHeal.self.info) or "nil"
            api.addCheck("abort_stopped", string.find(info, "zombie", 1, true) ~= nil, "info=" .. info)
            local bump = ""
            pcall(function() bump = tostring(state.body:getBumpType() or "") end)
            local cleaned = bump == "" or string.find(bump, "Bandage", 1, true) == nil
            api.addCheck("abort_cleanup", cleaned, "bump=" .. bump)
            removeZombieNow(state.abortZombie)
            state.abortZombie = nil
            SWMZombieTargetTest = { defendChance = 0 }
            state.caseIndex = state.caseIndex + 1
            state.substep = "prep"
            state.untilAt = now + 300
            return
        end
        if now - state.caseStart > SELFCARE_CASE_TIMEOUT_MS then
            api.addCheck("abort_stopped", false, "timeout waiting for threat abort")
            removeZombieNow(state.abortZombie)
            state.abortZombie = nil
            pcall(function() BridgeHeal.selfStop("harness timeout") end)
            SWMZombieTargetTest = { defendChance = 0 }
            state.caseIndex = state.caseIndex + 1
            state.substep = "prep"
            state.untilAt = now + 300
        end
        return
    end
    if state.substep == "speak" then
        local needPool = speechPool("EvSelfNeedBandage")
        local hit = nil
        for _, s in ipairs(state.speechLog or {}) do
            if s.where == "overhead" and selfHurtInPool(needPool, s.text) then hit = s break end
        end
        if hit == nil and BridgeMoments ~= nil and tostring(BridgeMoments.info) == "EvSelfNeedBandage"
                and Bridge ~= nil and selfHurtInPool(needPool, Bridge.lastSpokeText) then
            hit = { text = tostring(Bridge.lastSpokeText), info = "EvSelfNeedBandage",
                where = tostring(Bridge.lastSpokeWhere), at = tonumber(Bridge.lastSpokeAt) or 0 }
        end
        if hit ~= nil then
            local active = BridgeHeal.self ~= nil and BridgeHeal.self.active == true
            api.addCheck("missing_line", true, string.format("where=%s text=%s info=%s pool=%d",
                tostring(hit.where), tostring(hit.text), tostring(hit.info), #needPool))
            api.addCheck("missing_no_start", not active, "active=" .. tostring(active)
                .. " info=" .. tostring(BridgeHeal.self ~= nil and BridgeHeal.self.info or "nil"))
            local cool = 0
            pcall(function() cool = tonumber(BridgeMoments.cool["EvSelfNeedBandage"]) or 0 end)
            state.missingCool = cool
            api.addCheck("missing_cooldown", cool > (Bridge.time or 0),
                "cool=" .. tostring(cool) .. " time=" .. tostring(Bridge.time))
            if Bridge ~= nil then
                Bridge.lastSpokeText = nil
                Bridge.lastSpokeWhere = nil
                Bridge.lastSpokeAt = 0
            end
            if BridgeMoments ~= nil then BridgeMoments.info = "none" end
            state.speechLog = {}
            state.sampleText, state.sampleInfo, state.sampleAt = nil, nil, nil
            state.substep = "norepeat"
            state.caseStart = now
            return
        end
        if now - state.caseStart > SELFCARE_CASE_TIMEOUT_MS then
            api.addCheck("missing_line", false, "timeout info=" .. tostring(BridgeMoments ~= nil and BridgeMoments.info or "nil"))
            state.caseIndex = state.caseIndex + 1
            state.substep = "prep"
            state.untilAt = now + 300
        end
        return
    end
    if state.substep == "norepeat" then
        if now - state.caseStart >= SELFCARE_NO_REPEAT_MS then
            local needPool = speechPool("EvSelfNeedBandage")
            local repeated = false
            for _, s in ipairs(state.speechLog or {}) do
                if selfHurtInPool(needPool, s.text) or s.info == "EvSelfNeedBandage" then repeated = true end
            end
            local active = BridgeHeal.self ~= nil and BridgeHeal.self.active == true
            local inCool = (state.missingCool or 0) > (Bridge.time or 0)
            api.addCheck("missing_no_repeat", not repeated and not active and inCool,
                string.format("repeated=%s active=%s in_cooldown=%s", tostring(repeated), tostring(active), tostring(inCool)))
            state.caseIndex = state.caseIndex + 1
            state.substep = "prep"
            state.untilAt = now + 250
        end
        return
    end
end

local function prepareRoll(state, body)
    resetWornItems(body)
    state.attackZombie = spawnAttackZombie(state)
    if state.attackZombie == nil then error("no attack zombie spawned") end
end

local function prepareWound(state, body)
    resetWornItems(body)
    state.attackZombie = spawnAttackZombie(state)
    if state.attackZombie == nil then error("no attack zombie spawned") end
end

local function prepareSelfTreat(state, body)
    SWMZombieTargetTest = SWMZombieTargetTest or {}
    pcall(function() Bridge.run("0 mode wait") end)
    pcall(function() if BridgeMove ~= nil and type(BridgeMove.stopPath) == "function" then BridgeMove.stopPath(body) end end)
    pcall(function() if BridgeHeal ~= nil and type(BridgeHeal.selfStop) == "function" then BridgeHeal.selfStop("stage cleanup") end end)
    clearFixtureItems(body)
end

function Trial.runRoll(done)
    runMode("injuryroll", done, ROLL_TOTAL_TIMEOUT_MS, prepareRoll, tickRoll)
end

function Trial.runWound(done)
    runMode("injurywound", done, WOUND_TOTAL_TIMEOUT_MS, prepareWound, tickWound)
end

function Trial.runSelfTreat(done)
    runMode("selftreat", done, SELFTREAT_TOTAL_TIMEOUT_MS, prepareSelfTreat, tickSelfTreat)
end

local function prepareSelfCare(state, body)
    SWMZombieTargetTest = {}
    pcall(function() Bridge.run("0 mode wait") end)
    pcall(function() if BridgeMove ~= nil and type(BridgeMove.stopPath) == "function" then BridgeMove.stopPath(body) end end)
    pcall(function() if BridgeHeal ~= nil and type(BridgeHeal.selfStop) == "function" then BridgeHeal.selfStop("stage cleanup") end end)
    clearFixtureItems(body)
    resetProbeSpeech()
end

function Trial.runSelfCare(done)
    runMode("selfcare", done, SELFCARE_TOTAL_TIMEOUT_MS, prepareSelfCare, tickSelfCare)
end

function Trial.run(done)
    Trial.runRoll(done)
end

return BridgeInjuryTrial
