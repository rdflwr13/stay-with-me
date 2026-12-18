BridgeMelee = BridgeMelee or {}

local SHOVE_TRIGGER = 0.75
local STAND_ATTACK_REACH = 1.0
local CRAWLER_ATTACK_REACH = 1.3
local CRAWLER_DAMAGE_REACH = 1.5
local SAFE_GAP = 1.5
local ATTACK_RECOVER = 19
local APPROACH_MAX = 150
local BLACKLIST_TICKS = 900
local STUCK_TICKS = 60
local STUCK_MOVE = 0.4
local PICK_EVERY = 10
local RETREAT_MIN = 0.4
local RETREAT_EXTRA = 0.15
local RETREAT_CAP = 1.0
local THREAT_PERSONAL = 1.5
local THREAT_ALERT = 2.6
local SHOVE_CROWD_RANGE = 1.3
local PRESS_RANGE = 1.2
local SWING_GAP_LOG = 2
local ATTACK_GAP = 0.1
local APPROACH_STOP = 0.35

local M = {
    phase = "idle",
    reason = nil,
    engaged = false,
    suspendReason = nil,
    prevGap = nil,
    prevTick = nil,
    prevTX = nil,
    prevTY = nil,
    prevTarget = nil,
    swingWasBwd = false,
    swingStartX = nil,
    swingStartY = nil,
    bwdLearned = 0,
    approachStuck = 0,
    lastSwingNow = nil,
    hitAt = nil,
    cooldownLogAt = nil,
    gunShoveSwing = false,
    step = { active = false, bump = nil, gx = nil, gy = nil, gz = nil, threat = nil,
        threatX = nil, threatY = nil, why = nil },
    pub = {
        state = "idle",
        target = nil,
        anim = nil,
        kind = "hit",
        attackReadyAt = 0,
        info = "none",
        targetInfo = "none",
        floorSwing = false,
        swingStart = 0,
        swingLen = nil,
        attackAt = nil,
        hit = false,
        shoveReadyAt = 0,
        shoveStreak = 0,
        stepOwner = nil,
        stepBump = nil,
        gunShoveSwing = false,
        swingStartX = nil,
        swingStartY = nil,
        lastSwingAt = nil,
        lastPick = 0,
        approachStart = 0,
        approachX = nil,
        approachY = nil,
        approachStuck = 0,
        swingCrit = nil,
        swingCritChance = nil,
        swingCritMult = nil,
        stepGoalX = nil,
        stepGoalY = nil,
        stepGoalZ = nil,
        stepTarget = nil,
        stepWhy = nil,
        stepThreatX = nil,
        stepThreatY = nil,
    },
}
BridgeMelee.s = M

local MIRROR_KEYS = {
    "state", "target", "anim", "kind", "attackReadyAt", "info", "targetInfo", "floorSwing",
    "swingStart", "swingLen", "attackAt", "hit", "shoveReadyAt", "shoveStreak", "stepOwner",
    "stepBump", "gunShoveSwing", "swingStartX", "swingStartY", "lastSwingAt", "lastPick",
    "approachStart", "approachX", "approachY", "approachStuck", "swingCrit", "swingCritChance",
    "swingCritMult", "stepGoalX", "stepGoalY", "stepGoalZ", "stepTarget", "stepWhy",
    "stepThreatX", "stepThreatY",
}

function BridgeMelee.publishMirror()
    if BridgeFight == nil then return end
    local P = M.pub
    for i = 1, #MIRROR_KEYS do
        local k = MIRROR_KEYS[i]
        BridgeFight[k] = P[k]
    end
end

local function mirror(fields, clears)
    local P = M.pub
    if fields ~= nil then
        for k, v in pairs(fields) do P[k] = v end
    end
    if clears ~= nil then
        for i = 1, #clears do P[clears[i]] = nil end
    end
    BridgeMelee.publishMirror()
end

local function log(text)
    if BridgeLog ~= nil and BridgeLog.on() then print("[BridgeMelee] " .. tostring(text)) end
end

local function vlog(text)
    if Bridge ~= nil and Bridge.verbose then log(text) end
end

local function dist(a, b)
    local dx, dy = a:getX() - b:getX(), a:getY() - b:getY()
    return math.sqrt(dx * dx + dy * dy)
end

local function setPhase(phase, reason)
    if M.phase == phase and M.reason == reason then return end
    M.phase, M.reason = phase, reason
    log("phase " .. tostring(phase) .. (reason ~= nil and (" " .. tostring(reason)) or ""))
end

function BridgeMelee.reachContext(range, selfDef)
    local r = tonumber(range) or 0
    local standoff = math.min(r + 0.25, math.max(SAFE_GAP, r - 0.05))
    local floor = math.max(CRAWLER_ATTACK_REACH + 0.05, STAND_ATTACK_REACH + 0.35)
    local retreatGap = math.min(standoff, math.max(floor, standoff - 0.05))
    local gateGap = math.max(CRAWLER_DAMAGE_REACH, r + 0.25)
    local personal = THREAT_PERSONAL
    local alert = THREAT_ALERT
    if selfDef then
        alert = alert + 1.0
        personal = personal + 0.4
    end
    return {
        range = r,
        standoff = standoff,
        retreatGap = retreatGap,
        gateGap = gateGap,
        personal = personal,
        alert = alert,
        shoveTrigger = SHOVE_TRIGGER,
        shoveCrowdRange = SHOVE_CROWD_RANGE,
        attackGap = ATTACK_GAP,
        approachStop = APPROACH_STOP,
    }
end

function BridgeMelee.shoveReady(now)
    now = now or (Bridge ~= nil and Bridge.time or 0)
    return now >= (M.pub.shoveReadyAt or 0)
end

function BridgeMelee.setGunShoveSwing(value)
    M.gunShoveSwing = value == true
    mirror({ gunShoveSwing = M.gunShoveSwing })
end

function BridgeMelee.clearShoveStreak()
    mirror({ shoveStreak = 0 })
end

function BridgeMelee.setPose(body, bump, backwards)
    if body == nil or bump == nil then return end
    pcall(function() body:setBumpType(bump) end)
    if backwards then pcall(function() body:setAnimatingBackwards(true) end) end
end

function BridgeMelee.clearPose(body, bump)
    if body == nil then return end
    if bump ~= nil then
        local cur = ""
        pcall(function() cur = tostring(body:getBumpType()) end)
        if cur == bump then pcall(function() body:setBumpType("") end) end
    end
    pcall(function() body:setAnimatingBackwards(false) end)
end

local function pickTarget(body, red, mode, S)
    mode = mode or BridgeFight.mode()
    local best, bestD = nil, math.huge
    local reach = BridgeFight.weaponReach(body)
    local bx, by = body:getX(), body:getY()
    local anchor = red
    local meetDefense = false
    if BridgeMeet ~= nil and type(BridgeMeet.selfDefense) == "function" and BridgeMeet.selfDefense() then
        meetDefense = true
        anchor = body
    end
    local rx, ry = red:getX(), red:getY()
    local night = BridgeFight.nightRange(1, body)
    local engageSelf = mode.engageSelf or math.huge
    local engageRed = mode.engageRed or math.huge
    if meetDefense then
        engageSelf = 8.0
    else
        engageSelf = engageSelf * night
        engageRed = engageRed * night
    end
    if engageSelf < 0 then engageSelf = 0 end
    if engageRed < 0 then engageRed = 0 end
    local guardOnly = BridgeFight.guardOnly
    local nearest, nearestD, nearestReason, nearestScore = nil, math.huge, nil, nil
    local enemies = S ~= nil and S.enemies or nil
    if enemies ~= nil then
        for i = 1, #enemies do
            local e = enemies[i]
            local z = e.z
            if z ~= nil and z ~= body then
                local nearEnough = e.dSelf < engageSelf or (not guardOnly and e.dRed < engageRed)
                if nearEnough then
                    local banned = false
                    pcall(function()
                        local b = BridgeFight.blacklist[z]
                        if b == nil then return end
                        if type(b) == "number" then banned = BridgeFight.numberBan(z, b) return end
                        local st = tostring(z:getActionStateName())
                        local broke = BridgeFight.BARRIER_STATE[b.st] and not BridgeFight.BARRIER_STATE[st]
                        local came = (z:getX() - b.x) ^ 2 + (z:getY() - b.y) ^ 2 > 1.0 and dist(z, red) < engageRed
                            and not BridgeFight.wallBetween(body, z)
                        if b.untilT <= Bridge.time or broke or came then
                            BridgeFight.blacklist[z] = nil
                            if b.untilT > Bridge.time then
                                vlog(string.format("target unbanned: %s", broke and ("stopped " .. b.st .. ", now " .. st) or "came to player"))
                            end
                        else
                            banned = true
                        end
                    end)

                    local busy = false
                    pcall(function()
                        if e.kind == "standing" and z:getActionStateName() == "thump" then
                            busy = BridgeFight.barrierSide(z, body)
                        end
                    end)

                    local isRemote = e.npc ~= true and BridgeFight.remoteZombie(z)
                    local reason = nil
                    if banned then reason = "banned"
                    elseif busy then reason = "busy"
                    elseif e.kind == "dead" or e.kind == "invalid" then reason = "dead"
                    elseif BridgeFight.isBody(z) then reason = "harmless"
                    elseif e.npc ~= true and not e.targetable then reason = "dead"
                    end
                    if reason == nil and e.npc == true then
                        local okNpc = BridgeKnoxNpc ~= nil and BridgeKnoxNpc.isNpc ~= nil and BridgeKnoxNpc.isNpc(z) == true
                            and BridgeKnoxNpc.hostile(z, red) == true
                        if not okNpc then reason = "harmless" end
                    end
                    if reason == nil and e.npc ~= true then
                        if BridgeFight.zsRisen ~= nil then
                            local risen = false
                            pcall(function() risen = BridgeFight.zsRisen(z, red) == true end)
                            if risen then reason = "dead" end
                        end
                        if reason == nil and BridgeFight.zsHarmless ~= nil then
                            local harmless = false
                            pcall(function() harmless = BridgeFight.zsHarmless(z) == true end)
                            if harmless then reason = "harmless" end
                        end
                    end
                    if reason == nil and not BridgeFight.visible(z, anchor) then reason = "invisible" end
                    local candScore = nil
                    if reason == nil then
                        local dSelf, dRed = e.dSelf, e.dRed
                        local remoteOk = (not isRemote) or dSelf <= reach.range + reach.hitTol
                        local near = remoteOk and (dSelf < engageSelf or (not guardOnly and dRed < engageRed))
                        if near then
                            local score = e.threatScore
                            if score == nil then score = BridgeFight.threat(z, body, red, mode) end
                            if BridgeAim ~= nil and BridgeAim.zone.on and BridgeAim.inCone(e.x, e.y, e.sz) then
                                score = score + (BridgeAim.TARGET_PENALTY or 30)
                            end
                            candScore = score
                            if score < bestD and BridgeFight.reachable(body, z) then
                                best, bestD = z, score
                            elseif Bridge.verbose and not BridgeFight.reachable(body, z) then
                                reason = "unreachable"
                            end
                        else
                            reason = reason or "remote"
                        end
                    end
                    local cd = e.dSelf or math.huge
                    if cd < nearestD then
                        nearestD = cd
                        nearest = z
                        nearestReason = reason or "selected"
                        nearestScore = candScore
                    end
                end
            end
        end
    end

    if BridgeAnimals ~= nil and BridgeAnimals.wanted
            and BridgeAnimalScan ~= nil and type(BridgeAnimalScan.find) == "function" then
        pcall(function()
            local found = BridgeAnimalScan.find(function(e)
                local a = e.a
                if a == nil then return false end
                local hostile, alive = false, false
                pcall(function() hostile = BridgeAnimals.hostile(a) == true end)
                pcall(function() alive = a:isAlive() == true end)
                return hostile and alive and math.abs(a:getZ() - anchor:getZ()) < 0.8 and BridgeFight.visible(a, anchor)
            end, nil, { tag = "combat" })
            for i = 1, #found do
                local a = found[i].a
                local dSelf = dist(a, body)
                local dRed = dist(a, red)
                local near = dSelf < engageSelf or (not guardOnly and dRed < engageRed)
                if near then
                    local score = BridgeFight.threat(a, body, red, mode)
                    if BridgeAim ~= nil and BridgeAim.zone.on and BridgeAim.inCone(a:getX(), a:getY(), a:getZ()) then
                        score = score + (BridgeAim.TARGET_PENALTY or 30)
                    end
                    if score < bestD then
                        best, bestD = a, score
                    end
                end
            end
        end)
    end
    if Bridge.verbose and best ~= nil and nearest ~= nil then
        local pickedD = dist(best, body)
        if pickedD > nearestD + 2.0 then
            local nst = "?"
            pcall(function() nst = tostring(nearest:getActionStateName()) end)
            local bst = "?"
            pcall(function() bst = tostring(best:getActionStateName()) end)
            vlog(string.format("pick skip: nearest d=%.2f state=%s reason=%s score=%.1f; picked d=%.2f state=%s score=%.1f",
                nearestD, nst, tostring(nearestReason or "?"),
                nearestScore or -1, pickedD, bst, bestD))
        end
    end
    return best, nearestD
end

local function clearOwnedBump(body)
    if body == nil then return end
    local changed = false
    if M.step.bump ~= nil then
        local cur = ""
        pcall(function() cur = tostring(body:getBumpType()) end)
        if cur == M.step.bump then pcall(function() body:setBumpType("") end) changed = true end
    end
    if M.phase == "swing" then
        local anim = tostring(M.pub.anim or "")
        local cur = ""
        pcall(function() cur = tostring(body:getBumpType()) end)
        if anim ~= "" and cur == anim then pcall(function() body:setBumpType("") end) changed = true end
    end
    if changed then pcall(function() body:setAnimatingBackwards(false) end) end
    if BridgeFight ~= nil and BridgeFight.stepOwner == "melee" then
        mirror(nil, { "stepBump", "stepOwner" })
    end
    M.step.bump = nil
    M.step.active = false
end

function BridgeMelee.ownsBump()
    if M.phase == "swing" then return true end
    if M.step.bump ~= nil then return true end
    return false
end

function BridgeMelee.owns(body)
    if M.phase ~= "idle" or M.engaged then return true end
    if M.pub.target ~= nil then return true end
    return false
end

function BridgeMelee.ownsMove()
    return M.phase == "retreat_move" or M.phase == "swing"
end

local function bodyNow()
    if Bridge ~= nil and Bridge.body ~= nil then return Bridge.body end
    return nil
end

local function clearStepOwnership(body)
    if M.step.bump ~= nil and body ~= nil then
        BridgeMelee.clearPose(body, M.step.bump)
    end
    M.step.bump = nil
    M.step.active = false
    local P = M.pub
    if P.stepOwner == "melee" or P.stepBump ~= nil then
        P.stepBump = nil
        P.stepOwner = nil
        if P.state == "step" then P.state = "idle" end
        BridgeMelee.publishMirror()
    end
end

function BridgeMelee.suspend(reason)
    reason = tostring(reason or "")
    local body = bodyNow()
    local wasActive = M.engaged or M.phase ~= "idle" or M.step.bump ~= nil
    clearOwnedBump(body)
    M.step.bump = nil
    M.step.active = false
    local P = M.pub
    if P.stepOwner == "melee" or P.stepBump ~= nil then
        P.stepBump = nil
        P.stepOwner = nil
    end
    if P.state == "step" and P.stepOwner == nil then P.state = "idle" end
    BridgeMelee.publishMirror()
    if M.phase ~= "idle" then setPhase("idle", "suspend " .. reason) end
    if wasActive and M.suspendReason ~= reason then
        log("suspend " .. reason)
    end
    M.engaged = false
    M.suspendReason = reason
    M.prevGap = nil
    M.prevTick = nil
    M.prevTarget = nil
    M.prevTX = nil
    M.prevTY = nil
    M.approachStuck = 0
    M.lastSwingNow = nil
    M.hitAt = nil
end

function BridgeMelee.reset(body, reason, info)
    reason = tostring(reason or "reset")
    local b = body or bodyNow()
    local P = M.pub
    local wasActive = M.engaged or M.phase ~= "idle" or P.target ~= nil or M.step.bump ~= nil
    clearOwnedBump(b)
    M.step.bump = nil
    M.step.active = false
    M.engaged = false
    M.prevGap = nil
    M.prevTick = nil
    M.prevTarget = nil
    M.prevTX = nil
    M.prevTY = nil
    M.swingWasBwd = false
    M.approachStuck = 0
    M.bwdLearned = 0
    M.lastSwingNow = nil
    M.hitAt = nil
    M.cooldownLogAt = nil
    mirror({
        state = "idle",
        hit = false,
        kind = "hit",
        info = info ~= nil and info or "none",
        targetInfo = "none",
        gunShoveSwing = false,
        floorSwing = false,
        swingStart = 0,
        approachStart = 0,
        approachStuck = 0,
    }, { "target", "attackReadyAt", "stepBump", "stepOwner", "stepGoalX", "stepGoalY", "stepGoalZ",
        "stepTarget", "stepWhy", "stepThreatX", "stepThreatY", "approachX", "approachY",
        "swingLen", "attackAt", "anim", "lastSwingAt", "swingCrit", "swingCritChance", "swingCritMult" })
    M.gunShoveSwing = false
    setPhase("idle", reason)
    if wasActive then log("reset " .. reason) end
    M.suspendReason = nil
end

local function dropTarget(reason, infoText, clearAim)
    local body = bodyNow()
    if body ~= nil then clearStepOwnership(body) end
    mirror({ state = "idle", info = infoText or reason }, { "target" })
    if clearAim and BridgeFight ~= nil and BridgeFight.clearAimBump ~= nil then
        pcall(BridgeFight.clearAimBump, body, clearAim)
    end
    setPhase("idle", reason)
    log("suspend " .. tostring(reason))
    M.engaged = false
    M.suspendReason = reason
    M.prevGap = nil
    M.prevTick = nil
    M.prevTarget = nil
    M.prevTX = nil
    M.prevTY = nil
    M.approachStuck = 0
    M.lastSwingNow = nil
    M.hitAt = nil
end

local function approachTick(body, red, t, mode, item, range, d, modeName, now)
    local ctx = BridgeMelee.reachContext(range)
    local wallRange = range or 0
    local walled = d <= wallRange + ctx.attackGap and BridgeFight.wallBetween(body, t)
    local P = M.pub
    if M.phase ~= "approach" then
        M.approachStuck = 0
        setPhase("approach", "target")
        mirror({
            state = "approach",
            approachStart = now,
            approachX = body:getX(),
            approachY = body:getY(),
            approachStuck = 0,
        })
        log(string.format("approach start: t=%.0f d=%.2f range=%.2f mode=%s approach=%.1f leash=%.1f targetState=%s hp=%.2f walled=%s redMoving=%s path=%s",
            now, d, range or -1, tostring(modeName), mode.approach or -1, mode.leash or -1,
            tostring(t:getActionStateName()), t:getHealth(), tostring(walled),
            tostring(BridgeMove.redMoving), tostring(BridgeMove.pathResult)))
    elseif (now - (P.approachStart or now)) > APPROACH_MAX then
        BridgeFight.blacklist[t] = { untilT = now + BLACKLIST_TICKS, x = t:getX(), y = t:getY(),
            st = tostring(t:getActionStateName()) }
        log(string.format("approach timeout: d=%.2f st=%s bump=%s path=%s elapsed=%.1f range=%.2f mode=%s walled=%s stuck=%d moved=%.2f hp=%.2f blacklistUntil=%.0f",
            d, tostring(t:getActionStateName()), tostring(body:getBumpType()), tostring(BridgeMove.pathResult),
            now - (P.approachStart or now), range or -1, tostring(modeName),
            tostring(walled), P.approachStuck or 0,
            math.sqrt((body:getX() - (P.approachX or body:getX())) ^ 2
                + (body:getY() - (P.approachY or body:getY())) ^ 2),
            t:getHealth(), now + BLACKLIST_TICKS))
        pcall(function() BridgeMove.stopPath(body) end)
        dropTarget("approach timeout", "approach timeout, blacklisted", "approach timeout")
        return false
    end
    local adx = body:getX() - (P.approachX or body:getX())
    local ady = body:getY() - (P.approachY or body:getY())
    if math.sqrt(adx * adx + ady * ady) < STUCK_MOVE then
        M.approachStuck = (M.approachStuck or 0) + 1
    else
        M.approachStuck = 0
        mirror({ approachX = body:getX(), approachY = body:getY(), approachStart = now })
    end
    mirror({ approachStuck = M.approachStuck })
    if (M.approachStuck or 0) >= STUCK_TICKS then
        BridgeFight.blacklist[t] = { untilT = now + BLACKLIST_TICKS, x = t:getX(), y = t:getY(),
            st = tostring(t:getActionStateName()) }
        log(string.format("approach stuck: d=%.2f st=%s bump=%s path=%s elapsed=%.1f range=%.2f mode=%s walled=%s stuck=%d moved=%.2f hp=%.2f blacklistUntil=%.0f",
            d, tostring(t:getActionStateName()), tostring(body:getBumpType()), tostring(BridgeMove.pathResult),
            now - (P.approachStart or now), range or -1, tostring(modeName),
            tostring(walled), M.approachStuck or 0,
            math.sqrt((body:getX() - (P.approachX or body:getX())) ^ 2
                + (body:getY() - (P.approachY or body:getY())) ^ 2),
            t:getHealth(), now + BLACKLIST_TICKS))
        pcall(function() BridgeMove.stopPath(body) end)
        dropTarget("approach stuck", "stuck approaching, blacklisted", "approach stuck")
        return false
    end
    mirror({ targetInfo = string.format("d=%.1f hp=%.2f st=%s", d, t:getHealth(), tostring(t:getActionStateName())) })
    if walled then mirror({ info = "target behind wall" }) end
    local aimLimit = (BridgeFight.aimBump ~= nil) and 3.0 or 2.5
    local aim = nil
    local aimReason = "weapon"
    if d <= aimLimit then
        aim = BridgeFight.aimBumpFor(item, true)
        if aim ~= nil then aimReason = nil end
    else
        aimReason = "far"
    end
    if aim ~= nil then
        BridgeMove.walkType = "Walk"
    else
        BridgeMove.walkType = (d > 3) and "Run" or "Walk"
    end
    pcall(function() BridgeMove.endFollowBump(body, "") end)
    pcall(function() BridgeMove.setCollide(body, true) end)
    if BridgeFight.vaultToward ~= nil then pcall(BridgeFight.vaultToward, body, t) end
    if d <= (range or 0) + ctx.approachStop then
        pcall(function()
            BridgeMove.stopPath(body)
            BridgeMove.goStraight(body, t:getX(), t:getY(), t:getZ(), false, nil, false)
        end)
    else
        pcall(function() BridgeMove.goToward(body, t:getX(), t:getY(), t:getZ(), true) end)
    end
    if aim ~= nil then
        BridgeFight.plantWalkAim(body, aim, d)
    else
        BridgeFight.clearAimBump(body, aimReason)
    end
    return true
end

local function sampleTarget(body, t, now)
    if t == nil then
        M.prevTX, M.prevTY, M.prevTick = nil, nil, nil
        return 0
    end
    local tx, ty = t:getX(), t:getY()
    local closing = 0
    if M.prevTX ~= nil and M.prevTY ~= nil and M.prevTick ~= nil and now > M.prevTick then
        local dt = now - M.prevTick
        if dt > 6 then dt = 6 end
        local bx, by = body:getX(), body:getY()
        local ux, uy = bx - tx, by - ty
        local ul = math.sqrt(ux * ux + uy * uy)
        if ul > 0.001 then
            ux, uy = ux / ul, uy / ul
            local toward = ((tx - M.prevTX) / dt) * ux + ((ty - M.prevTY) / dt) * uy
            if toward > 0 then closing = math.min(toward, 0.08) end
        end
    end
    M.prevTX, M.prevTY, M.prevTick = tx, ty, now
    return closing
end

local function dangerScore(d, pressing, crawling)
    local s = d or 0
    if pressing then s = s - 0.35 end
    if crawling then s = s - 0.15 end
    return s
end

local function rankThreats(S, body, t, maxD)
    local ranked = {}
    if S ~= nil and S.enemies ~= nil then
        for i = 1, #S.enemies do
            local e = S.enemies[i]
            if e.targetable and e.danger and not e.downed and e.kind ~= "dead" and e.kind ~= "invalid"
                and e.dSelf <= maxD then
                local crawling = e.kind == "crawler"
                ranked[#ranked + 1] = {
                    e = e,
                    z = e.z,
                    d = e.dSelf,
                    pressing = e.pressing == true,
                    crawling = crawling,
                    score = dangerScore(e.dSelf, e.pressing == true, crawling),
                }
            end
        end
    end
    if t ~= nil then
        local found = false
        for i = 1, #ranked do
            if ranked[i].z == t then found = true break end
        end
        if not found then
            local cls = BridgeFight.classifyTarget(t)
            if cls.danger and cls.kind ~= "downed" then
                local dt = dist(body, t)
                if dt <= maxD then
                    local pressing = (S ~= nil and S.pressThreat == t) or dt <= PRESS_RANGE
                    local crawling = cls.kind == "crawler"
                    ranked[#ranked + 1] = {
                        z = t,
                        d = dt,
                        pressing = pressing,
                        crawling = crawling,
                        score = dangerScore(dt, pressing, crawling),
                    }
                end
            end
        end
    end
    table.sort(ranked, function(a, b)
        if a.score == b.score then return a.d < b.d end
        return a.score < b.score
    end)
    return ranked
end

local function nearestDanger(body, t, S, maxD)
    local ranked = rankThreats(S, body, t, maxD)
    local first = ranked[1]
    if first == nil then return nil, math.huge, false, false end
    return first.z, first.d, first.pressing, first.crawling
end

local function pickRetreatThreat(t, body, S, maxD)
    local ranked = rankThreats(S, body, t, maxD)
    if ranked[1] ~= nil then return ranked[1].z end
    return t
end

local function pickShoveTarget(body, t, S, d, ready, crowded, targetDowned, pressingNow, allowEmergency, ctx)
    local SHOVE = BridgeFight.SHOVE or {}
    if SHOVE.ON ~= 1 then return nil end
    local now = Bridge.time or 0
    if not BridgeMelee.shoveReady(now) then return nil end
    if not ready and not allowEmergency then return nil end
    local trigger = ctx.shoveTrigger
    local pressN = S ~= nil and (S.pressN or 0) or 0
    if crowded or targetDowned or pressN >= 2 or pressingNow then
        trigger = math.max(trigger, ctx.shoveCrowdRange)
    end
    local best, bestD = nil, math.huge
    local function consider(e)
        if e == nil then return end
        local z = e.z
        if z == nil or z == body then return end
        if e.npc or e.kind ~= "standing" or not e.shoveable then return end
        local dz = e.dSelf
        if dz == nil then dz = dist(body, z) end
        if dz > trigger then return end
        if dz < bestD then best, bestD = z, dz end
    end
    if S ~= nil and S.enemies ~= nil then
        for i = 1, #S.enemies do consider(S.enemies[i]) end
    end
    return best, bestD
end

local function gateToGap(body, red, t, mode, x, y, maxGap)
    local bx, by, bz = body:getX(), body:getY(), body:getZ()
    local dx, dy = x - bx, y - by
    local len = math.sqrt(dx * dx + dy * dy)
    if len < 0.001 then return nil end
    local s = 1
    if t ~= nil then
        local ux, uy = dx / len, dy / len
        local wx, wy = bx - t:getX(), by - t:getY()
        local c = wx * wx + wy * wy - maxGap * maxGap
        if c > 0 then return nil end
        local b = 2 * (wx * ux + wy * uy)
        local disc = b * b - 4 * c
        if disc < 0 then return nil end
        local maxS = (-b + math.sqrt(disc)) / 2
        if maxS < 0 then return nil end
        if maxS < len then s = maxS / len end
    end
    if s < 0.2 then return nil end
    local gx, gy = bx + dx * s, by + dy * s
    if not BridgeFight.footClear(body, gx, gy, bz) then return nil end
    local rx, ry = red:getX(), red:getY()
    local leash = BridgeFight.footLeash(mode)
    local lx, ly = gx - rx, gy - ry
    if lx * lx + ly * ly > leash * leash then return nil end
    return gx, gy
end

local function retreatTick(body, red, t, mode, S, range, d, now, ctx)
    ctx = ctx or BridgeMelee.reachContext(range)
    local deficit = ctx.standoff - d
    local want = math.max(RETREAT_MIN, math.min(RETREAT_CAP, deficit + RETREAT_EXTRA))
    local rthreat = pickRetreatThreat(t, body, S, math.max(range + 1.0, ctx.alert))
    local leash = BridgeFight.footLeash(mode)
    local maxGap = ctx.gateGap
    local gx, gy, how = nil, nil, nil
    if BridgeFight.escapePoint ~= nil then
        local ex, ey = nil, nil
        local r1 = want
        local r2 = math.max(RETREAT_MIN, want * 0.6)
        pcall(function()
            ex, ey = BridgeFight.escapePoint(body, red, S, mode, { r1, r2 }, leash)
        end)
        if ex ~= nil then
            gx, gy = gateToGap(body, red, rthreat, mode, ex, ey, maxGap)
            if gx ~= nil then how = "escape" end
        end
    end
    if gx == nil then
        local bx, by = body:getX(), body:getY()
        local dirX, dirY = bx - rthreat:getX(), by - rthreat:getY()
        if S ~= nil and (S.pressN or 0) >= 2 then dirX, dirY = S.pushX, S.pushY end
        local size = math.sqrt(dirX * dirX + dirY * dirY)
        if size < 0.001 and S ~= nil and S.cx ~= nil then
            dirX, dirY = bx - S.cx, by - S.cy
            size = math.sqrt(dirX * dirX + dirY * dirY)
        end
        if size < 0.001 then
            dirX, dirY = bx - rthreat:getX(), by - rthreat:getY()
            size = math.sqrt(dirX * dirX + dirY * dirY)
        end
        if size > 0.001 then
            local cx, cy = BridgeFight.footCandidate(body, red, mode, dirX, dirY, want, "push", nil)
            if cx ~= nil then
                gx, gy = gateToGap(body, red, rthreat, mode, cx, cy, maxGap)
                if gx ~= nil then how = "push" end
            end
        end
        if gx == nil and size > 0.001 then
            local px, py = -dirY / size, dirX / size
            local refX, refY = rthreat:getX(), rthreat:getY()
            if S ~= nil and S.cx ~= nil then refX, refY = S.cx, S.cy end
            local d1 = (bx + px - refX) ^ 2 + (by + py - refY) ^ 2
            local d2 = (bx - px - refX) ^ 2 + (by - py - refY) ^ 2
            if d2 > d1 then px, py = -px, -py end
            local sx, sy = BridgeFight.footCandidate(body, red, mode, px, py, want, "side", nil)
            if sx ~= nil then
                gx, gy = gateToGap(body, red, rthreat, mode, sx, sy, maxGap)
                if gx ~= nil then how = "side" end
            end
        end
        if gx == nil then
            local bestX, bestY, bestDot = nil, nil, nil
            for i = 0, 7 do
                local a = i * math.pi / 4
                local ox, oy = math.cos(a), math.sin(a)
                local px, py = BridgeFight.footPoint(body, ox, oy, want)
                if px ~= nil then
                    local fits = true
                    if range ~= nil and rthreat ~= nil then
                        local fx, fy = px - rthreat:getX(), py - rthreat:getY()
                        fits = fx * fx + fy * fy <= maxGap * maxGap
                    end
                    local dot = 0
                    if size > 0.001 then dot = (ox * dirX + oy * dirY) / size end
                    if fits and (bestDot == nil or dot > bestDot) then
                        bestX, bestY, bestDot = px, py, dot
                    end
                end
            end
            if bestX ~= nil then
                local rx, ry = red:getX(), red:getY()
                local ddx, ddy = bestX - rx, bestY - ry
                if ddx * ddx + ddy * ddy <= leash * leash then
                    gx, gy, how = bestX, bestY, "out"
                end
            end
        end
    end
    if gx == nil then return false end
    local gz = body:getZ()
    local bump = BridgeFight.footBump(body)
    local ok = BridgeMove.goStraight(body, gx, gy, gz, false,
        function(b, x, y, zzz) return BridgeFight.footClear(b, x, y, zzz) end, true)
    if not ok then return false end
    BridgeMelee.setPose(body, bump, true)
    local fx, fy = rthreat:getX(), rthreat:getY()
    if S ~= nil and S.threat ~= nil and (S.pressN or 0) < 2 then fx, fy = S.threat:getX(), S.threat:getY() end
    pcall(function() body:faceLocationF(fx, fy) end)
    BridgeMove.walkType = "Walk"
    M.step.active = true
    M.step.bump = bump
    M.step.gx, M.step.gy, M.step.gz = gx, gy, gz
    M.step.threat = rthreat
    M.step.threatX, M.step.threatY = fx, fy
    M.step.why = how
    mirror({
        state = "step",
        stepOwner = "melee",
        stepBump = bump,
        info = string.format("step %s %.1f", tostring(how), math.sqrt((gx - body:getX()) ^ 2 + (gy - body:getY()) ^ 2)),
        stepGoalX = gx,
        stepGoalY = gy,
        stepGoalZ = gz,
        stepTarget = rthreat,
        stepWhy = how,
        stepThreatX = fx,
        stepThreatY = fy,
    })
    setPhase("retreat_move", "standoff")
    return true
end

local HIT_VAR = "NotAloneHitNow"
local SECOND_NODE = { AttackKnife = true, AttackKnifeFloor = true, AttackStomp = true, Attack1HFloor = true,
    Attack2HFloor = true, AttackS1Floor = true, AttackS1 = true, AttackS2 = true }

function BridgeMelee.startShove(body, t, anim)
    if body == nil or t == nil then return false end
    anim = anim or "Shove"
    local now = Bridge.time or 0
    if not BridgeMelee.shoveReady(now) then
        log(string.format("shove blocked cooldown %.1f ticks", (M.pub.shoveReadyAt or 0) - now))
        return false
    end
    M.lastSwingNow = now
    M.hitAt = nil
    pcall(function() BridgeMove.stopPath(body) end)
    clearStepOwnership(body)
    M.step.bump = nil
    M.step.active = false
    pcall(function() body:faceLocationF(t:getX(), t:getY()) end)
    pcall(function()
        local st = body:getActionStateName()
        if st ~= "bumped" and st ~= "idle" then body:changeState(ZombieIdleState.instance()) end
    end)
    pcall(function() body:setVariable(HIT_VAR, false) end)
    pcall(function() body:setVariable("BumpAnimFinished", false) end)
    if anim == "Shove" then pcall(function() body:playSound("AttackShove") end) end
    pcall(function() BridgeSound.voiceAuto(body, "MeleeShove", 40) end)
    BridgeMelee.setPose(body, anim, false)
    if Bridge.mp then
        pcall(function() sendClientCommand(BridgeData.owner(), "Bridge", "look", { a = anim }) end)
    end
    local len, at = BridgeFight.swingTiming(anim)
    M.phase = "swing"
    M.engaged = true
    M.suspendReason = nil
    M.swingWasBwd = false
    M.swingStartX, M.swingStartY = body:getX(), body:getY()
    mirror({
        target = t,
        anim = anim,
        kind = "shove",
        state = "swing",
        swingStart = now,
        swingLen = len,
        attackAt = at,
        hit = false,
        swingStartX = M.swingStartX,
        swingStartY = M.swingStartY,
        info = "shove " .. tostring(len) .. "f",
        lastSwingAt = now,
        floorSwing = false,
    })
    vlog(string.format("shove start len=%d anim=%s gap=%.2f", len, tostring(anim), dist(body, t)))
    setPhase("swing", "shove")
    return true
end

local function swingTick(body, red, mode, S, now)
    BridgeWeapon.lastFight = now
    local P = M.pub
    local t = P.target
    if t ~= nil then pcall(function() body:faceLocationF(t:getX(), t:getY()) end) end
    sampleTarget(body, t, now)
    if M.lastSwingNow ~= nil and now - M.lastSwingNow > SWING_GAP_LOG then
        local gap = now - M.lastSwingNow
        local start = P.swingStart or now
        log(string.format("swing gap %d ticks age=%.2fs phase=%s state=%s",
            gap, (now - start) / 60, tostring(M.phase), tostring(P.state)))
        mirror({ swingStart = start + gap - 1 })
        P = M.pub
    end
    M.lastSwingNow = now
    if P.kind == "hit" and not P.hit and S ~= nil and BridgeMelee.shoveReady(now) then
        local threat = nearestDanger(body, P.target, S, SHOVE_CROWD_RANGE)
        if threat ~= nil and S.pressThreat == threat and dist(body, threat) <= SHOVE_TRIGGER
                and threat ~= P.target then
            pcall(function() body:setVariable(HIT_VAR, false) end)
            return BridgeMelee.startShove(body, threat, nil)
        end
    end
    local age = now - (P.swingStart or now)
    local swingLen = P.swingLen or 60
    local attackAt = P.attackAt or 28
    local mark = false
    pcall(function() mark = body:getVariableBoolean(HIT_VAR) end)
    if not P.hit and not mark and age >= attackAt then
        local playing = false
        pcall(function()
            playing = body:getActionStateName() == "bumped" and tostring(body:getBumpType()) == P.anim
        end)
        if not playing then
            local st = "?"
            pcall(function() st = tostring(body:getActionStateName()) .. "/" .. tostring(body:getBumpType()) end)
            vlog("swing without animation (" .. st .. "), swinging again")
            if P.kind == "shove" then
                local streak = (P.shoveStreak or 0) + 1
                local readyAt = now + (BridgeFight.SHOVE_COOLDOWN or 0)
                mirror({
                    shoveStreak = streak,
                    shoveReadyAt = readyAt,
                })
            end
            mirror({ state = "idle" })
            M.lastSwingNow = nil
            M.hitAt = nil
            setPhase("recover", "no anim")
            return true
        end
    end
    if not P.hit and (mark or age >= attackAt) then
        mirror({ hit = true })
        M.hitAt = now
        pcall(function() body:setVariable(HIT_VAR, false) end)
        vlog(string.format("hit moment: %s at %.2f s of the swing", mark and "animation mark" or "time (no mark)", age / 60))
        if P.kind == "shove" then
            local reach = BridgeFight.weaponReach(body)
            local res = nil
            local okR, r = pcall(function() return BridgeFight.shoveResolve(body, t, S, reach) end)
            if okR and type(r) == "table" then res = r end
            if res ~= nil then
                local streak = (P.shoveStreak or 0) + 1
                local remainder = math.max(0, (P.swingLen or 50) - (P.attackAt or 8))
                local readyAt = now + math.min(BridgeFight.SHOVE_COOLDOWN or 0, remainder)
                mirror({
                    shoveStreak = streak,
                    shoveReadyAt = readyAt,
                    info = string.format("shove %d%s", res.count or 0, res.crit and " KD" or ""),
                })
                vlog(string.format("shove: %d target(s) crit=%s (%.0f%%) streak=%d",
                    res.count or 0, tostring(res.crit), res.chance or 0, streak))
            end
        elseif t ~= nil and BridgeFight.validTarget(t, body, red, mode) then
            local w = BridgeFight.weapon(body)
            local reach = BridgeFight.weaponReach(body, w)
            local cls = BridgeFight.classifyTarget(t)
            local ok, res = pcall(function() return BridgeFight.hitTarget(body, w, t, false, nil, reach, cls.kind) end)
            mirror({ info = ok and ("swing " .. tostring(res)) or ("hit error: " .. tostring(res)) })
            if not ok or res ~= "hit" then
                local st, crawl = "?", false
                pcall(function() st = tostring(t:getActionStateName()) crawl = t:isCrawling() end)
                vlog("swing " .. tostring(M.pub.info) .. " target state=" .. st .. " crawling=" .. tostring(crawl))
            else
                pcall(function() BridgeFight.multiHit(body, w, t, reach) end)
                pcall(function()
                    if BridgeSkills ~= nil and BridgeSkills.categoryFor ~= nil then
                        local cat = BridgeSkills.categoryFor(w)
                        if cat ~= nil then
                            BridgeSkills.add(cat, math.min((BridgeFight.lastRawDmg or 0) * 0.9, 3), "swing")
                        end
                    end
                end)
                pcall(function()
                    if BridgeSkills ~= nil and BridgeSkills.rollMaintenance ~= nil then
                        local mxp = BridgeSkills.rollMaintenance(w)
                        if mxp > 0 then BridgeSkills.add("Maintenance", mxp, "hit") end
                    end
                end)
                pcall(function()
                    local endur, warn = 1.0, 0.5
                    pcall(function() endur = body:getStats():get(CharacterStat.ENDURANCE) end)
                    pcall(function() warn = body:getStats():getEnduranceWarning() end)
                    if endur > warn then BridgeSkills.add("Fitness", 1, "swing") end
                end)
            end
        else
            vlog("swing lost target before the hit")
        end
    end
    if M.pub.hit and not BridgeFight.guardOnly and not BridgeFight.flee
            and dist(body, red) > mode.leash and not BridgeFight.engagedHold(body, red, mode) then
        mirror({ state = "idle", info = "gave up mid-swing: player far" }, { "target" })
        pcall(function() BridgeCallout.breakOff() end)
        setPhase("idle", "gave up mid-swing")
        M.engaged = false
        M.suspendReason = "player far"
        log("suspend player far")
        return false
    end
    if age >= swingLen and M.hitAt ~= now then
        local kind = M.pub.kind
        M.hitAt = nil
        M.lastSwingNow = nil
        mirror({
            gunShoveSwing = false,
            attackReadyAt = now + ((kind == "shove") and 0 or ATTACK_RECOVER),
        })
        if Bridge.verbose then
            local sx = M.swingStartX or body:getX()
            local sy = M.swingStartY or body:getY()
            local mx, my = body:getX() - sx, body:getY() - sy
            vlog(string.format("swing end %s dx=%.2f dy=%.2f dist=%.2f bump=%s hit=%s",
                tostring(M.pub.anim), mx, my, math.sqrt(mx * mx + my * my),
                tostring(body:getBumpType()), tostring(M.pub.hit)))
        end
        if M.swingWasBwd then
            local sx = M.swingStartX or body:getX()
            local sy = M.swingStartY or body:getY()
            local mx, my = body:getX() - sx, body:getY() - sy
            M.bwdLearned = math.sqrt(mx * mx + my * my)
        end
        M.swingWasBwd = false
        mirror({ state = "idle" })
        setPhase("recover", kind == "shove" and "shove" or "swing")
        return true
    end
    return true
end

local function startAttack(body, red, t, mode, item, range, d, S, now, closing)
    local cls = BridgeFight.classifyTarget(t)
    local prone = cls.floorAnim
    pcall(function()
        local st = body:getActionStateName()
        if st ~= "bumped" and st ~= "idle" then
            vlog("swing from state " .. tostring(st) .. ": to idle first")
            body:changeState(ZombieIdleState.instance())
        end
    end)
    pcall(function() body:faceLocationF(t:getX(), t:getY()) end)
    if BridgeFight.playerInArc(body, red, item) then pcall(function() BridgeCallout.inTheWay() end) end
    local crit, critChance, critMult = BridgeFight.critRoll(item)
    mirror({ swingCrit = crit, swingCritChance = critChance, swingCritMult = critMult, floorSwing = prone })
    local anims, swingSound = BridgeFight.attackAnims(item, prone, crit)
    local anim = anims[1 + ZombRand(#anims)]
    local curBump = nil
    pcall(function()
        if tostring(body:getActionStateName()) == "bumped" then curBump = tostring(body:getBumpType()) end
    end)
    local curBase = curBump
    if curBase ~= nil and string.sub(curBase, -3) == "Bwd" then curBase = string.sub(curBase, 1, #curBase - 3) end
    if curBase ~= nil and string.sub(curBase, 1, 3) == "NA_" then curBase = string.sub(curBase, 4) end
    if curBase ~= nil and (curBase == anim or curBase == anim .. "B") then
        if #anims > 1 then
            local others = {}
            for _, a in ipairs(anims) do if a ~= curBase then others[#others + 1] = a end end
            anim = others[1 + ZombRand(#others)]
        elseif SECOND_NODE[anim] and curBase == anim then
            anim = anim .. "B"
        end
    end
    if not prone and closing > 0 then
        local ctx = BridgeMelee.reachContext(range)
        local estLen = tonumber(M.pub.swingLen) or 60
        local projected = d - closing * estLen
        if projected < ctx.retreatGap then
            local back = BridgeFight.backAttackNode(anim)
            if back ~= nil then anim = back end
        end
    end
    pcall(function() if swingSound then body:playSound(swingSound) end end)
    pcall(function() BridgeSound.voiceAuto(body, "MeleeAttack", 40) end)
    pcall(function() body:setVariable(HIT_VAR, false) end)
    local sfLen, sfAt, sfSpeed = BridgeFight.swingFrames(body, item, anim, crit)
    pcall(function() body:setVariable("BumpAnimFinished", false) end)
    if sfSpeed ~= nil then pcall(function() body:setVariable("NotAloneCombatSpeed", sfSpeed) end) end
    pcall(function() BridgeMove.stopPath(body) end)
    clearStepOwnership(body)
    M.step.bump = nil
    M.step.active = false
    BridgeMelee.setPose(body, anim, false)
    if Bridge.mp then pcall(function() sendClientCommand(BridgeData.owner(), "Bridge", "look", { a = anim }) end) end
    local isBwd = string.sub(anim, -3) == "Bwd"
    M.swingStartX, M.swingStartY = body:getX(), body:getY()
    M.swingWasBwd = isBwd
    M.phase = "swing"
    M.engaged = true
    M.suspendReason = nil
    M.lastSwingNow = now
    M.hitAt = nil
    mirror({
        anim = anim,
        kind = "hit",
        state = "swing",
        swingStart = now,
        swingLen = sfLen,
        attackAt = sfAt,
        hit = false,
        swingStartX = M.swingStartX,
        swingStartY = M.swingStartY,
        info = "swing " .. anim .. " " .. tostring(sfLen) .. "f",
        lastSwingAt = now,
    })
    vlog(string.format("swing start %s kind=hit back=%s gap=%.2f len=%d since=%.2fs range=%.2f dt=%.3f",
        tostring(anim), tostring(isBwd), d, sfLen,
        M.pub.lastSwingAt and (now - M.pub.lastSwingAt) / 60 or -1,
        range or -1, Bridge.dt or 1))
    setPhase("swing", "attack")
    return true
end

function BridgeMelee.tick(body, red, mode, S)
    if body == nil or red == nil or BridgeFight == nil then return false end
    if type(BridgeFight.attackAnims) ~= "function" then return false end
    mode = mode or BridgeFight.mode()
    if S == nil and BridgeFight.combatSnapshot ~= nil then S = BridgeFight.combatSnapshot(body, red) end
    local now = Bridge.time or 0
    local P = M.pub
    local modeName = BridgeFight.guardOnly and "bodyguard"
        or (BridgeData ~= nil and BridgeData.combatOf ~= nil and BridgeData.combatOf(Bridge.store) or "?")
    if M.phase == "swing" then return swingTick(body, red, mode, S, now) end

    local cur = P.target
    if cur ~= nil and (now - (P.lastPick or 0)) >= PICK_EVERY
            and BridgeFight.validTarget(cur, body, red, mode) then
        mirror({ lastPick = now })
        local okP, z = pcall(pickTarget, body, red, mode, S)
        if okP and z ~= nil and z ~= cur then
            local curScore = BridgeFight.threat(cur, body, red, mode)
            local newScore = BridgeFight.threat(z, body, red, mode)
            if newScore + 1.0 < curScore then
                vlog(string.format("target switched: threat %.1f (%s) -> %.1f (%s) (dred %.1f -> %.1f)",
                    curScore, BridgeFight.speedName(cur), newScore, BridgeFight.speedName(z),
                    dist(cur, red), dist(z, red)))
                mirror({ target = z })
                if M.phase == "approach" then setPhase("idle", "switch") end
                M.approachStuck = 0
                cur = z
            end
        end
    end

    local picked = false
    if not BridgeFight.validTarget(cur, body, red, mode) then
        local had = cur ~= nil
        cur = nil
        mirror(nil, { "target" })
        if (now - (M.pub.lastPick or 0)) < PICK_EVERY then
            if M.phase ~= "idle" or M.step.bump ~= nil then
                clearStepOwnership(body)
                dropTarget("target lost", "target lost", "target lost")
            elseif had and M.engaged then
                setPhase("idle", "target lost")
                log("suspend target lost")
                M.engaged = false
                M.suspendReason = "target lost"
            end
            return false
        end
        mirror({ lastPick = now })
        local ok, z = pcall(pickTarget, body, red, mode, S)
        if not ok then
            mirror({ info = "pick error: " .. tostring(z) })
            BridgeFight.clearAimBump(body, "pick error")
            return false
        end
        cur = z
        mirror({ target = z })
        if z == nil then
            if M.phase ~= "idle" or M.step.bump ~= nil then
                clearStepOwnership(body)
                dropTarget("no target", "none", "no target")
            else
                if M.engaged then
                    setPhase("idle", "no target")
                    log("suspend no target")
                    M.engaged = false
                    M.suspendReason = "no target"
                end
                BridgeFight.clearAimBump(body, "no target")
            end
            return false
        end
        mirror({ info = "target picked", approachEnterAt = now })
        picked = true
        pcall(function()
            local foreign = BridgeData.foreign(z)
            if foreign or Bridge.verbose then
                local banditNpc, banditHostile = BridgeData.bandit(z)
                local line = string.format("target picked: hp=%.2f d=%.1f dred=%.1f state=%s foreign=%s hostile=%s",
                    z:getHealth(), dist(z, body), dist(z, red), tostring(z:getActionStateName()), tostring(foreign),
                    banditNpc and ("bandit " .. tostring(banditHostile)) or tostring(foreign and BridgeData.alifeHostile(z) or "-"))
                if foreign then log(line) else vlog(line) end
            end
        end)
    end
    if cur == nil then return false end
    if M.prevTarget ~= cur then
        M.prevTarget = cur
        M.prevGap = nil
        M.prevTick = nil
        M.prevTX = nil
        M.prevTY = nil
    end

    local t = cur
    local item = BridgeFight.weapon(body)
    local range = 1.0
    pcall(function() range = item:getMaxRange() end)
    local d = dist(body, t)
    local closing = sampleTarget(body, t, now)
    local ctx = BridgeMelee.reachContext(range)

    if picked then
        pcall(function() BridgeCallout.engage(t) end)
        if BridgeFight.isUnarmed(item) then pcall(function() BridgeCallout.unarmed() end) end
    end
    if d > mode.approach then
        if M.phase ~= "idle" or M.step.bump ~= nil then
            clearStepOwnership(body)
            dropTarget("too far", "target too far, waiting", "too far")
        else
            mirror({ state = "idle", info = "target too far, waiting" }, { "target" })
            BridgeFight.clearAimBump(body, "too far")
            if M.engaged then log("suspend too far") end
            M.engaged = false
            M.suspendReason = "too far"
        end
        return false
    end

    M.engaged = true
    M.suspendReason = nil
    local walled = d <= range + ctx.attackGap and BridgeFight.wallBetween(body, t)
    if d > range + ctx.attackGap or walled then
        if M.step.bump ~= nil then
            clearStepOwnership(body)
        end
        return approachTick(body, red, t, mode, item, range, d, modeName, now)
    end

    pcall(function() BridgeMove.stopPath(body) end)

    if M.phase == "approach" then setPhase("hold", "close") end
    local crossing = false
    pcall(function()
        local st = t:getActionStateName()
        crossing = st == "climbfence" or st == "climbwindow"
    end)
    if crossing and d > range + ctx.attackGap then
        mirror({ info = "target crossing edge" })
        return true
    end
    local crowded = S ~= nil and ((S.otherNear or 0) >= 1
        or ((S.nearN or 0) >= 1 and (S.pressN or 0) >= 2))
    local ready = now >= (M.pub.attackReadyAt or 0)
    local cls = BridgeFight.classifyTarget(t)
    local targetDowned = cls.kind == "downed"
    local selfDef = BridgeMeet ~= nil and type(BridgeMeet.selfDefense) == "function"
        and BridgeMeet.selfDefense() == true
    ctx = BridgeMelee.reachContext(range, selfDef)
    local danger, dangerD, dangerPressing = nearestDanger(body, t, S, math.max(range + 1.0, ctx.alert))
    local otherDanger = danger ~= nil and danger ~= t
    local dangerNear = otherDanger and dangerD <= ctx.personal
    local dangerAlert = otherDanger and dangerD <= ctx.alert
    local group = 0
    if S ~= nil and S.enemies ~= nil then
        for i = 1, #S.enemies do
            local e = S.enemies[i]
            if e.targetable and e.danger and not e.downed and e.dSelf <= ctx.alert then
                group = group + 1
            end
        end
    end

    local allowEmergency = dangerPressing and dangerD <= ctx.shoveCrowdRange
    local shoveT = pickShoveTarget(body, t, S, d, ready, crowded, targetDowned, dangerPressing, allowEmergency, ctx)
    if shoveT ~= nil then
        if shoveT ~= t then mirror({ target = shoveT, lastPick = now }) end
        return BridgeMelee.startShove(body, shoveT, nil)
    end

    if otherDanger then
        local override = false
        if dangerPressing and (targetDowned or dangerD + 0.35 < d) then override = true end
        if targetDowned and dangerD <= ctx.personal then override = true end
        if override then
            mirror({ target = danger, lastPick = now })
            t = danger
            d = dist(body, t)
            item = BridgeFight.weapon(body)
            pcall(function() range = item:getMaxRange() end)
            ctx = BridgeMelee.reachContext(range, selfDef)
            cls = BridgeFight.classifyTarget(t)
            targetDowned = cls.kind == "downed"
            otherDanger = false
            dangerNear = false
            dangerAlert = false
            if M.phase == "approach" then setPhase("idle", "switch") end
            M.approachStuck = 0
        end
    end

    local shoveBlocked = not BridgeMelee.shoveReady(now)
    local presserNear = dangerPressing and danger ~= nil and dangerD <= ctx.shoveCrowdRange
    local crowdPressure = crowded or dangerNear or group >= 2
    local defend = presserNear and (crowdPressure or shoveBlocked or not ready)
    local groupBackpedal = group >= 2 and (shoveBlocked or targetDowned)
    local tooClose = (not targetDowned) and d < ctx.retreatGap
    local needRetreat = tooClose or ((crowded or dangerNear or group >= 2) and (not ready or shoveBlocked or targetDowned))
    if groupBackpedal then needRetreat = true end

    if not needRetreat and not dangerAlert and not defend then
        local aimIdle = BridgeFight.aimBumpFor(item, false)
        if aimIdle ~= nil then
            pcall(function() body:faceLocationF(t:getX(), t:getY()) end)
            if not BridgeFight.actionBusy() then BridgeFight.plantAimBump(body, aimIdle, false, d) end
        else
            BridgeFight.clearAimBump(body, "weapon")
        end
    end

    local defended = false
    if defend then
        defended = true
        if retreatTick(body, red, t, mode, S, range, d, now, ctx) then return true end
    end

    if ready and d <= range + ctx.attackGap then
        clearStepOwnership(body)
        M.step.bump = nil
        M.step.active = false
        if M.phase == "retreat_move" then setPhase("hold", "standoff") end
        return startAttack(body, red, t, mode, item, range, d, S, now, closing)
    end

    if needRetreat and not defended then
        if retreatTick(body, red, t, mode, S, range, d, now, ctx) then return true end
        if ready then
            clearStepOwnership(body)
            M.step.bump = nil
            M.step.active = false
            return startAttack(body, red, t, mode, item, range, d, S, now, closing)
        end
    end

    clearStepOwnership(body)
    M.step.bump = nil
    M.step.active = false
    if M.phase == "retreat_move" then setPhase("hold", "standoff") end
    if M.phase ~= "recover" then setPhase("recover", "attack") end
    mirror({ state = "idle" })
    return true
end

BridgeMelee.publishMirror()

log("loaded")
