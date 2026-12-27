-- Fast decision-level checks for BridgeMelee.tick.
-- Runs the real BridgeMelee.lua under LuaJIT with small stubs for the engine
-- and neighboring modules. No game boot and no map/world access.

local scriptDir = arg[0] and arg[0]:match("^(.*)[\\/]") or "."
local defaultMod = scriptDir .. "/../../../Workshop/stay-with-me/Contents/mods/Bridge/common/media/lua/client/combat/BridgeMelee.lua"
local modFile = arg[1] or defaultMod

local function fail(msg)
    io.stderr:write("FAIL: " .. tostring(msg) .. "\n")
    os.exit(1)
end

-- Shared recording state.
local action = nil
local goStraightCalls = 0
local goTowardCalls = 0
local resolveCalls = 0
local moveLog = {}
local poseTokens = {}

local function clearRecord()
    action = nil
    goStraightCalls = 0
    goTowardCalls = 0
    resolveCalls = 0
    moveLog = {}
    for k in pairs(poseTokens) do poseTokens[k] = nil end
end

local function newItem()
    local item = {}
    item.getMaxRange = function(self) return 1.35 end
    item.getMinAngle = function(self) return 0 end
    item.getFullType = function(self) return "Base.WoodAxe" end
    item.getType = function(self) return "WoodAxe" end
    item.getSwingSound = function(self) return nil end
    item.isTwoHandWeapon = function(self) return true end
    item.isRequiresEquippedBothHands = function(self) return false end
    item.isRanged = function(self) return false end
    item.getID = function(self) return 1 end
    return item
end

local function newBody(x, y)
    local b = { x = x or 10821.5, y = y or 10148.5, z = 0, asn = "idle", bump = "", vars = {},
        primary = newItem(), secondary = newItem(), faceX = 0, faceY = 0 }
    b.getX = function(self) return self.x end
    b.getY = function(self) return self.y end
    b.getZ = function(self) return self.z end
    b.setX = function(self, v) self.x = v end
    b.setY = function(self, v) self.y = v end
    b.setZ = function(self, v) self.z = v end
    b.setLastX = function(self, v) self.lastX = v end
    b.setLastY = function(self, v) self.lastY = v end
    b.setLastZ = function(self, v) self.lastZ = v end
    b.getActionStateName = function(self) return self.asn end
    b.getHealth = function(self) return self.health or 1.0 end
    b.getVariableString = function(self, k) return self.vars[k] or "" end
    b.getVariableBoolean = function(self, k) return self.vars[k] == true end
    b.setVariable = function(self, k, v) self.vars[k] = v end
    b.getPrimaryHandItem = function(self) return self.primary end
    b.getSecondaryHandItem = function(self) return self.secondary end
    b.setPrimaryHandItem = function(self, v) self.primary = v end
    b.setSecondaryHandItem = function(self, v) self.secondary = v end
    b.getBumpType = function(self) return self.bump end
    b.setBumpType = function(self, v) self.bump = v end
    b.faceLocationF = function(self, fx, fy) self.faceX, self.faceY = fx, fy end
    b.playSound = function(self, s) end
    b.changeState = function(self, s) self.asn = "idle" end
    b.getInventory = function(self) return { AddItem = function() end } end
    return b
end

local function newZombie(x, y, state, kind)
    local z = { x = x, y = y, z = 0, state = state or "idle", kind = kind or "standing",
        danger = true, downed = kind == "downed", shoveable = kind == "standing",
        pressing = true, health = 1.0 }
    z.getX = function(self) return self.x end
    z.getY = function(self) return self.y end
    z.getZ = function(self) return self.z end
    z.getActionStateName = function(self) return self.state end
    z.getHealth = function(self) return self.health end
    z.isCrawling = function(self) return self.kind == "crawler" end
    return z
end

local function dist(a, b)
    local dx, dy = a:getX() - b:getX(), a:getY() - b:getY()
    return math.sqrt(dx * dx + dy * dy)
end

local CLASS_STANDING = { kind = "standing", targetable = true, danger = true, crowd = true,
    shoveable = true, floorAnim = false, pressing = false }
local CLASS_CRAWLER = { kind = "crawler", targetable = true, danger = true, crowd = true,
    shoveable = false, floorAnim = true, pressing = false }
local CLASS_DOWNED = { kind = "downed", targetable = true, danger = false, crowd = false,
    shoveable = false, floorAnim = true, pressing = false }

-- Globals needed by BridgeMelee.lua.
BridgeLog = { on = function() return false end }
Bridge = { time = 1000, tick = 1, verbose = false, mp = false, store = {} }
BridgeData = {
    owner = function() return nil end,
    combatOf = function() return "aggressive" end,
    foreign = function() return false end,
    bandit = function() return false, false end,
    alifeHostile = function() return false end,
}
BridgeMove = {
    pathing = false, steering = false, moving = false, redMoving = false, walkType = "Walk",
    pendingClimb = nil, cross = nil,
    stopPath = function(body) moveLog[#moveLog + 1] = "stopPath" end,
    goStraight = function(body, gx, gy, gz, run, clear, backwards)
        goStraightCalls = goStraightCalls + 1
        moveLog[#moveLog + 1] = string.format("goStraight %.2f,%.2f back=%s", gx, gy, tostring(backwards))
        local dx, dy = gx - body:getX(), gy - body:getY()
        local l = math.sqrt(dx * dx + dy * dy)
        if l > 0.001 then
            local step = math.min(0.05, l)
            body:setX(body:getX() + dx / l * step)
            body:setY(body:getY() + dy / l * step)
        end
        return true
    end,
    goToward = function(body, gx, gy, gz, way)
        goTowardCalls = goTowardCalls + 1
        moveLog[#moveLog + 1] = string.format("goToward %.2f,%.2f way=%s", gx, gy, tostring(way))
        return true
    end,
    setCollide = function(body, on) end,
    endFollowBump = function(body, to) end,
    pivotToward = function(body, x, y, deg) return 0 end,
    lineClear = function(body, x, y, z) return true end,
    pointAt = function(x, y, z) return {} end,
}
BridgeRoute = { state = { detour = nil } }
BridgeDoors = nil
BridgeCallout = {
    engage = function() end, unarmed = function() end, shove = function() end,
    breakOff = function() end, inTheWay = function() end, cantReach = function() end,
    lostTarget = function() end,
}
BridgeSound = { voiceAuto = function() end }
BridgeWeapon = {}
BridgeFight = {
    enabled = true,
    guardOnly = false,
    target = nil,
    state = "idle",
    SHOVE = { ON = 1, RANGE = 1.3, DOT = 0.5, MAX = 3, COOLDOWN = 25, KNOCKDOWN = 1 },
    SHOVE_COOLDOWN = 25,
    stepOwner = nil,
    stepGoalX = nil, stepGoalY = nil, stepGoalZ = nil,
    stepTarget = nil, stepWhy = nil,
    stepStart = nil, stepUntil = nil,
    stepBump = nil,
}
ZombieIdleState = { instance = function() return {} end }
ZombRand = function(n) return 0 end

-- BridgeFight stubs used by the decision path.
local weaponItem = newItem()
BridgeFight.weapon = function(body) return weaponItem end
BridgeFight.isUnarmed = function(item) return false end
BridgeFight.weaponReach = function(body, item)
    return {
        item = item or weaponItem, range = 1.35, hitTol = 0.3, minAngle = 0,
        shoveReach = 1.35, shoveDot = 0.5, shoveGunReach = 1.05,
    }
end
BridgeFight.classifyTarget = function(z)
    if z.kind == "downed" then return CLASS_DOWNED end
    if z.kind == "crawler" then return CLASS_CRAWLER end
    return CLASS_STANDING
end
BridgeFight.nightRelease = function(v) return 1 end
BridgeFight.remoteZombie = function(z) return false end
BridgeFight.isBody = function(z) return false end
BridgeFight.zsRisen = function(z, red) return false end
BridgeFight.zsHarmless = function(z) return false end
BridgeFight.visible = function(z, anchor) return true end
BridgeFight.reachable = function(body, z) return true end
BridgeFight.barrierSide = function(z, body) return false end
BridgeFight.wallBetween = function(body, z) return false end
BridgeFight.nightRange = function(v) return 1 end
BridgeFight.actionBusy = function() return false end
BridgeFight.aimBumpFor = function(item, moving) return nil end
BridgeFight.clearAimBump = function(body, reason) end
BridgeFight.plantAimBump = function(body, name, moving, d) end
BridgeFight.plantWalkAim = function(body, name, d) return true end
BridgeFight.playerInArc = function(body, red, item) return false end
BridgeFight.critRoll = function(item) return false, 0, 1 end
BridgeFight.attackAnims = function(item, prone, crit) return { "Attack2H3" }, nil end
BridgeFight.swingFrames = function(body, item, anim, crit) return 75, 16, nil end
BridgeFight.swingTiming = function(anim)
    if anim == "Shove" then return 50, 8 end
    return 75, 16
end
BridgeFight.backAttackNode = function(name)
    if name ~= nil and name:match("^Attack2H%d$") then return "NA_" .. name .. "Bwd" end
    return nil
end
BridgeFight.footBump = function(body) return "NA_Backstep1H" end
BridgeFight.footClear = function(body, x, y, z, skip, gap) return true end
BridgeFight.footPoint = function(body, dx, dy, len)
    local l = math.sqrt(dx * dx + dy * dy)
    if l < 0.001 then return nil end
    return body:getX() + dx / l * len, body:getY() + dy / l * len
end
BridgeFight.footLeash = function(mode) return 99 end
BridgeFight.engagedHold = function(body, red, mode) return false end
BridgeFight.flee = false
BridgeFight.escapePoint = function() return nil end
BridgeFight.hitTarget = function(body, w, t, extra, primaryDmg, reach, kind)
    BridgeFight.lastRawDmg = 1.0
    BridgeFight.lastHitDmg = 1.0
    if t ~= nil and type(t.health) == "number" then t.health = math.max(0, t.health - 0.05) end
    return "hit"
end
BridgeFight.multiHit = function() return 0 end
BridgeFight.shoveResolve = function(body, t, S, reach)
    return { count = 1, hits = 1, lethal = false, crit = false, chance = 35 }
end
BridgeFight.clearStepRecord = function()
    BridgeFight.stepOwner = nil
    BridgeFight.stepGoalX, BridgeFight.stepGoalY, BridgeFight.stepGoalZ = nil, nil, nil
    BridgeFight.stepTarget, BridgeFight.stepWhy = nil, nil
    BridgeFight.stepBump = nil
end
BridgeFight.resolveStepGoal = function(body, red, t, mode, S, opts)
    resolveCalls = resolveCalls + 1
    local bx, by = body:getX(), body:getY()
    local tx, ty = bx + 2, by
    if t ~= nil then tx, ty = t:getX(), t:getY() end
    local dx, dy = bx - tx, by - ty
    local l = math.sqrt(dx * dx + dy * dy)
    if l < 0.001 then dx, dy, l = 1, 0, 1 end
    local step = (opts and tonumber(opts.step)) or 1.2
    return bx + dx / l * step, by + dy / l * step, "push"
end
BridgeFight.setCombatPose = function(body, token, bump, backwards)
    if token == nil or bump == nil then return end
    poseTokens[token] = { bump = bump, backwards = backwards == true }
    BridgeFight.stepBump = bump
end
BridgeFight.clearCombatPose = function(body, token, bump)
    if token ~= nil then poseTokens[token] = nil end
end
BridgeFight.poseToken = function(token)
    return poseTokens[token]
end
BridgeFight.resetCombatPose = function(body) for k in pairs(poseTokens) do poseTokens[k] = nil end end

-- Load the real owner.
local chunk, loadErr = loadfile(modFile)
if chunk == nil then fail("cannot load " .. modFile .. ": " .. tostring(loadErr)) end
local ok, runErr = pcall(chunk)
if not ok then fail("BridgeMelee load failed: " .. tostring(runErr)) end

local M = BridgeMelee.s
local origValidTarget = BridgeMelee.validTarget
BridgeMelee.validTarget = function(z, body, red, mode) return true end

local origBeginSwing = BridgeMelee.beginSwing
BridgeMelee.beginSwing = function(body, t, opts)
    opts = opts or {}
    local result = origBeginSwing(body, t, opts)
    if result == true then
        action = {
            type = opts.kind == "shove" and "shove" or "swing",
            kind = opts.kind,
            anim = opts.anim,
            target = t,
            backwards = opts.swingWasBwd == true,
            opts = opts,
        }
    end
    return result
end

local mode = { rank = "self", engageSelf = 4.5, engageRed = 11.0, targetMax = 13.0, approach = 12.0, leash = 12.0 }

local function buildSnapshot(body, red, zombieSpecs)
    local enemies = {}
    local sx, sy, count = 0, 0, 0
    local target = zombieSpecs.target
    local nearN, otherNear, pressN, g2, g25 = 0, 0, 0, 0, 0
    for i, spec in ipairs(zombieSpecs) do
        local z = spec.z
        local dSelf = dist(body, z)
        local dRed = dist(red, z)
        local pressing = spec.pressing ~= false
        local enemy = {
            z = z, x = z:getX(), y = z:getY(), sz = z:getZ(),
            dSelf = dSelf, dRed = dRed, kind = z.kind,
            pressing = pressing, crawling = z.kind == "crawler",
            downed = z.kind == "downed", angle = 0, threatScore = i,
            floorAnim = z.kind ~= "standing", shoveable = z.shoveable,
            targetable = true, danger = z.danger, crowd = true, npc = false,
        }
        enemies[#enemies + 1] = enemy
        if pressing and not enemy.downed then pressN = pressN + 1 end
        if dSelf <= 1.1 and not enemy.downed then
            nearN = nearN + 1
            if z ~= target then otherNear = otherNear + 1 end
        end
        if not enemy.downed then
            if dSelf <= 2.0 then g2 = g2 + 1 end
            if dSelf <= 2.5 then g25 = g25 + 1 end
        end
        if dSelf <= 2.2 then
            sx, sy, count = sx + z:getX(), sy + z:getY(), count + 1
        end
    end
    local cx, cy = nil, nil
    if count > 0 then cx, cy = sx / count, sy / count end
    return {
        n = #enemies, enemies = enemies, pressN = pressN, nearN = nearN,
        otherNear = otherNear, g2 = g2, g25 = g25, crowded = otherNear >= 1 or (nearN >= 1 and pressN >= 2),
        cx = cx, cy = cy,
        centerDist = cx ~= nil and math.sqrt((cx - body:getX()) ^ 2 + (cy - body:getY()) ^ 2) or nil,
        pushX = cx ~= nil and (body:getX() - cx) or 0,
        pushY = cy ~= nil and (body:getY() - cy) or 0,
        sectorN = #enemies, opposite = 0, sectorNGun = 0, oppositeGun = 0,
        sectorNCrowd = #enemies, oppositeCrowd = 0,
        standD = #enemies > 0 and dist(body, enemies[1].z) or nil,
        standThreat = enemies[1] and enemies[1].z or nil,
        nearThreat = nil, pressThreat = nil, pressD = nil,
        threat = target, threatD = target ~= nil and dist(body, target) or math.huge,
        sectorMask = 0, sectorMaskGun = 0, sectorMaskCrowd = 0,
    }
end

local function prepare(def)
    clearRecord()
    local body = newBody(def.bodyX, def.bodyY or 10148.5)
    local red = newBody(def.redX or 10817.5, def.redY or 10148.5)
    local specs = {}
    local target = nil
    for i, zdef in ipairs(def.zombies) do
        local z = newZombie(zdef.x, zdef.y or 10148.5, zdef.state or "idle", zdef.kind or "standing")
        z.danger = zdef.danger ~= false
        z.downed = (zdef.kind or "standing") == "downed"
        z.shoveable = zdef.shoveable ~= false and z.kind == "standing"
        local spec = { z = z, pressing = zdef.pressing ~= false }
        specs[i] = spec
        if i == (def.targetIndex or 1) then target = z end
    end
    specs.target = target
    local S = buildSnapshot(body, red, specs)

    BridgeMelee.resetCombat(body, "test")
    M = BridgeMelee.s
    Bridge.time = def.now or 1000
    M.phase = def.phase or "hold"
    M.reason = "test"
    M.engaged = true
    M.fleeGoalX, M.fleeGoalY, M.fleeGoalZ = nil, nil, nil
    M.fleeUntil = 0
    M.fleeFails = 0
    M.suspendReason = nil
    M.threat = nil
    M.prevTarget = nil
    M.prevGap = nil
    M.prevTX, M.prevTY, M.prevTick = nil, nil, nil
    M.pub.kind = def.kind or "hit"
    M.pub.anim = def.kind == "shove" and "Shove" or "Attack2H3"
    M.pub.attackReadyAt = def.attackReady == false and (Bridge.time + 100) or -100000
    M.pub.shoveReadyAt = def.shoveReady == false and (Bridge.time + 100) or -100000
    M.pub.floorSwing = false
    M.pub.hit = false
    M.pub.swingLen = nil
    M.pub.attackAt = nil
    if def.prevTarget ~= false then
        M.pub.target = target
        M.prevTarget = target
        M.threat = { z = target, danger = true, pressing = true, shoveable = true, kind = "standing", score = 1, d = dist(body, target), dRed = dist(red, target) }
    else
        M.pub.target = nil
    end
    -- Target movement history: closing is computed from the target's move toward the body.
    local tx, ty = target:getX(), target:getY()
    if def.closing and def.closing > 0 then
        local ux, uy = body:getX() - tx, body:getY() - ty
        local l = math.sqrt(ux * ux + uy * uy)
        if l > 0.001 then ux, uy = ux / l, uy / l else ux, uy = 1, 0 end
        M.prevTX, M.prevTY, M.prevTick = tx - ux * 0.1, ty - uy * 0.1, Bridge.time - 1
    else
        M.prevTX, M.prevTY, M.prevTick = tx, ty, Bridge.time - 1
    end
    return body, red, S, target, specs
end

local function classifyResult(body, result)
    if action ~= nil then
        if action.type == "shove" then return "shove", action end
        if action.type == "swing" then
            if action.backwards then return "back_swing", action end
            return "forward_swing", action
        end
    end
    if BridgeFight.stepOwner == "melee" or M.phase == "retreat_move" then
        return "retreat", { moves = moveLog }
    end
    if M.phase == "approach" then return "approach", { moves = moveLog } end
    if result == false then return "no_action", { moves = moveLog } end
    return "idle", { moves = moveLog }
end

local function moveZombies(body, specs, speed)
    if speed == nil or speed <= 0 then return end
    local bx, by = body:getX(), body:getY()
    for _, spec in ipairs(specs) do
        local z = spec.z
        if z ~= nil and z.kind ~= "downed" then
            local dx, dy = bx - z.x, by - z.y
            local d = math.sqrt(dx * dx + dy * dy)
            if d > 0.6 then
                local step = math.min(speed / 60, d - 0.6)
                z.x = z.x + dx / d * step
                z.y = z.y + dy / d * step
            end
        end
    end
end

local function advanceSwing(body, red, specs, act, def)
    local len = (act.opts and act.opts.len) or (act.type == "shove" and 50 or 75)
    local tgt = act.target
    local tx, ty = nil, nil
    if tgt ~= nil then
        local dx, dy = tgt.x - body.x, tgt.y - body.y
        local l = math.sqrt(dx * dx + dy * dy)
        if l > 0.001 then tx, ty = dx / l, dy / l end
    end
    local speed = def.zSpeed or 0
    local unsafe = false
    for _ = 1, len do
        moveZombies(body, specs, speed)
        if tx ~= nil then
            local mv = 0
            if act.backwards then
                mv = 0.85 / len
            elseif act.type == "shove" then
                mv = 0.25 / len
            end
            if mv > 0 then
                body.x = body.x - tx * mv
                body.y = body.y - ty * mv
            end
        end
        Bridge.time = Bridge.time + 1
        local S = buildSnapshot(body, red, specs)
        local okTick, tickRes = pcall(BridgeMelee.tick, body, red, mode, S)
        if not okTick then return false, tostring(tickRes) end
        if def.checkSafe ~= false then
            for _, spec in ipairs(specs) do
                local z = spec.z
                if z ~= tgt and z.kind ~= "downed" then
                    if dist(body, z) <= 1.1 then unsafe = true end
                end
            end
        end
        if M.phase ~= "swing" then break end
    end
    return true, unsafe
end

local function runCase(def)
    local body, red, S, target, specs = prepare(def)
    if not def.multi then
        local okTick, tickResult = pcall(BridgeMelee.tick, body, red, mode, S)
        if not okTick then return "error", { error = tostring(tickResult), unsafe = false }, { unsafe = false } end
        local actual, detail = classifyResult(body, tickResult)
        if detail == nil then detail = {} end
        detail.unsafe = false
        return actual, detail, { unsafe = false }
    end
    local steps = def.steps or 60
    local zSpeed = def.zSpeed or 0
    local firstAction = nil
    local firstActual = nil
    local unsafe = false
    local errorMsg = nil
    local lastResult = nil
    for _ = 1, steps do
        moveZombies(body, specs, zSpeed)
        S = buildSnapshot(body, red, specs)
        action = nil
        local okTick, tickResult = pcall(BridgeMelee.tick, body, red, mode, S)
        lastResult = tickResult
        if not okTick then errorMsg = tostring(tickResult); break end
        if action ~= nil then
            local act = action
            action = nil
            if firstAction == nil then firstAction = act end
            if firstActual == nil then
                if act.type == "shove" then firstActual = "shove"
                elseif act.backwards then firstActual = "back_swing"
                else firstActual = "forward_swing" end
            end
            if act.type == "swing" or act.type == "shove" then
                if act.type == "shove" then
                    body.asn, body.bump = "bumped", act.anim or "Shove"
                else
                    body.asn, body.bump = "bumped", act.anim or "Attack2H3"
                end
                local okSw, swRes = advanceSwing(body, red, specs, act, def)
                if not okSw then errorMsg = tostring(swRes); break end
                if swRes == true then unsafe = true end
                body.asn, body.bump = "idle", ""
            end
        else
            if firstActual == nil then
                if BridgeFight.stepOwner == "melee" or M.phase == "retreat_move" then
                    firstActual = "retreat"
                elseif M.phase == "approach" then
                    firstActual = "approach"
                elseif tickResult == false then
                    firstActual = "no_action"
                else
                    firstActual = "idle"
                end
            end
            Bridge.time = Bridge.time + 1
        end
    end
    if errorMsg ~= nil then return "error", { error = errorMsg, unsafe = unsafe }, { unsafe = unsafe } end
    local actual = firstActual or "idle"
    local detail = { unsafe = unsafe, firstAction = firstAction }
    if firstAction ~= nil then
        detail.anim, detail.kind, detail.backwards = firstAction.anim, firstAction.kind, firstAction.backwards
    end
    return actual, detail, { unsafe = unsafe }
end

local cases = {
    {
        name = "1v1 close pressing, shove ready",
        zombies = { { x = 10822.7, y = 10148.5, state = "idle" } },
        attackReady = true, shoveReady = true, closing = 0,
        expect = { "shove" },
    },
    {
        name = "1v3 close pressing, shove ready",
        zombies = {
            { x = 10822.7, y = 10148.5, state = "idle" },
            { x = 10823.1, y = 10149.0, state = "lunge" },
            { x = 10823.2, y = 10147.8, state = "lunge" },
        },
        attackReady = true, shoveReady = true, closing = 0,
        expect = { "shove" },
        note = "Original 1v3 shove gate (closeN <= 1) blocks this in current source.",
    },
    {
        name = "crowd at 1.43, no target closing",
        zombies = {
            { x = 10822.93, y = 10148.5, state = "lunge" },
            { x = 10822.9, y = 10149.2, state = "lunge" },
            { x = 10822.9, y = 10147.7, state = "lunge" },
        },
        attackReady = true, shoveReady = true, closing = 0,
        expect = { "shove", "retreat", "back_swing" },
        note = "At 1.43 the attack gate opens before shoveBand, producing a stationary swing.",
    },
    {
        name = "1v1 in recovery, no shove ready",
        zombies = { { x = 10822.7, y = 10148.5, state = "idle" } },
        attackReady = false, shoveReady = false, closing = 0,
        expect = { "retreat" },
    },
    {
        name = "3 zombies close, shove on cooldown",
        zombies = {
            { x = 10822.5, y = 10148.5, state = "idle" },
            { x = 10822.9, y = 10149.0, state = "lunge" },
            { x = 10822.9, y = 10148.0, state = "lunge" },
        },
        attackReady = true, shoveReady = false, closing = 0,
        expect = { "retreat" },
    },
    {
        name = "target attacking at 1.44, ready",
        zombies = { { x = 10822.94, y = 10148.5, state = "attack" } },
        attackReady = true, shoveReady = true, closing = 0,
        expect = { "retreat", "shove", "back_swing" },
        note = "underAttack is computed in tick but current defend only checks not-ready.",
    },
    {
        name = "picked close target at 1.3",
        zombies = { { x = 10822.8, y = 10148.5, state = "idle" } },
        prevTarget = false, attackReady = true, shoveReady = true, closing = 0,
        expect = { "retreat", "shove", "back_swing" },
    },
    {
        name = "1v3 far target, not outnumbered retreat",
        zombies = {
            { x = 10824.5, y = 10148.5, state = "lunge" },
            { x = 10824.8, y = 10149.5, state = "lunge" },
            { x = 10824.8, y = 10147.5, state = "lunge" },
        },
        attackReady = true, shoveReady = true, closing = 0,
        expect = { "approach" },
        note = "S.n >= 2 must not automatically become retreat while approaching.",
    },
    {
        name = "shove follow-up melee at 1.3",
        zombies = { { x = 10822.8, y = 10148.5, state = "staggerback" } },
        kind = "shove", attackReady = true, shoveReady = true, closing = 0,
        expect = { "swing", "back_swing", "forward_swing" },
    },
    {
        name = "single target at 1.2, shove ready, closing",
        zombies = { { x = 10822.7, y = 10148.5, state = "lunge" } },
        attackReady = true, shoveReady = true, closing = 0.08,
        expect = { "shove" },
    },
    {
        name = "multi: 1v1 shove then recovery window",
        zombies = { { x = 10822.7, y = 10148.5, state = "idle" } },
        attackReady = true, shoveReady = true, closing = 0,
        multi = true, steps = 60, zSpeed = 0,
        expect = { "shove" }, expectUnsafe = false,
    },
    {
        name = "multi: 1v1 retreat under pressure stays back",
        zombies = { { x = 10822.7, y = 10148.5, state = "idle" } },
        attackReady = false, shoveReady = false, closing = 0,
        multi = true, steps = 30, zSpeed = 0.6,
        expect = { "retreat" }, expectUnsafe = false,
    },
    {
        name = "multi: 1v3 far approach not automatic retreat",
        zombies = {
            { x = 10824.5, y = 10148.5, state = "lunge" },
            { x = 10824.8, y = 10149.5, state = "lunge" },
            { x = 10824.8, y = 10147.5, state = "lunge" },
        },
        attackReady = true, shoveReady = true, closing = 0,
        multi = true, steps = 5, zSpeed = 0,
        expect = { "approach" }, expectUnsafe = false,
    },
    {
        name = "multi: 1v3 shove flanker arrives during swing",
        zombies = {
            { x = 10822.7, y = 10148.5, state = "idle" },
            { x = 10825.5, y = 10148.5, state = "lunge" },
            { x = 10821.5, y = 10152.5, state = "lunge" },
        },
        attackReady = true, shoveReady = true, closing = 0,
        multi = true, steps = 60, zSpeed = 12, checkSafe = true,
        expect = { "shove" }, expectUnsafe = true,
        note = "A flanker arriving inside reach during the shove window is flagged unsafe.",
    },
}

local failures = 0
print("BridgeMelee decision checks")
print("Loaded: " .. modFile)
print("")
print(string.format("%-42s %-22s %-20s %s", "case", "expected", "actual", "result"))
print(string.rep("-", 110))
for _, def in ipairs(cases) do
    local actual, detail, meta = runCase(def)
    local expectedOk = false
    for _, exp in ipairs(def.expect) do
        if exp == actual then expectedOk = true end
    end
    local unsafe = meta ~= nil and meta.unsafe == true
    if def.expectUnsafe ~= nil and unsafe ~= def.expectUnsafe then expectedOk = false end
    if not expectedOk then failures = failures + 1 end
    local expectedText = table.concat(def.expect, "/")
    if def.expectUnsafe ~= nil then
        expectedText = expectedText .. (def.expectUnsafe and " " or " ") .. "unsafe=" .. tostring(def.expectUnsafe)
    end
    local status = expectedOk and "PASS" or "FAIL"
    print(string.format("%-42s %-22s %-20s %s", def.name, expectedText, actual, status))
    if not expectedOk then
        local zparts = {}
        local body, red, S, target = prepare(def)
        for i, z in ipairs(def.zombies) do
            if S.enemies[i] ~= nil then
                local zz = S.enemies[i].z
                local dx = zz:getX() - body:getX()
                local dy = zz:getY() - body:getY()
                zparts[#zparts + 1] = string.format("%d:d=%.2f st=%s", i, math.sqrt(dx * dx + dy * dy), zz.state)
            end
        end
        print(string.format("    detail: targetState=%s closing=%s attackReady=%s shoveReady=%s kind=%s prevTarget=%s unsafe=%s",
            target.state, tostring(def.closing or 0), tostring(def.attackReady ~= false),
            tostring(def.shoveReady ~= false), tostring(def.kind or "hit"), tostring(def.prevTarget ~= false), tostring(unsafe)))
        print("    detail: zombies=" .. table.concat(zparts, " ") .. "  moves=" .. table.concat(moveLog, ","))
        if detail ~= nil and detail.error ~= nil then
            print("    error: " .. tostring(detail.error))
        end
        if detail ~= nil and detail.anim ~= nil then
            print(string.format("    detail: swing anim=%s kind=%s backwards=%s",
                tostring(detail.anim), tostring(detail.kind), tostring(detail.backwards)))
        end
        if def.note then print("    note: " .. def.note) end
    end
end
print("")
print(string.format("%d cases, %d failures", #cases, failures))
os.exit(failures == 0 and 0 or 1)
