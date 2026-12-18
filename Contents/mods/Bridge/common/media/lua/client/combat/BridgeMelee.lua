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

local M = {
    phase = "idle",
    reason = nil,
    engaged = false,
    stepBump = nil,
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
}
BridgeMelee.s = M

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

local function mirror(fields, clears)
    if BridgeFight == nil then return end
    if fields ~= nil then
        for k, v in pairs(fields) do BridgeFight[k] = v end
    end
    if clears ~= nil then
        for i = 1, #clears do BridgeFight[clears[i]] = nil end
    end
end

local function setPhase(phase, reason)
    if M.phase == phase and M.reason == reason then return end
    M.phase, M.reason = phase, reason
    log("phase " .. tostring(phase) .. (reason ~= nil and (" " .. tostring(reason)) or ""))
end

local function pickTarget(body, red, mode)
    mode = mode or BridgeFight.mode()
    local best, bestD = nil, math.huge
    local reach = 1.0
    pcall(function() reach = BridgeFight.weapon(body):getMaxRange() end)
    local bx, by = body:getX(), body:getY()
    local anchor = red
    local meetDefense = false
    if BridgeMeet ~= nil and type(BridgeMeet.selfDefense) == "function" and BridgeMeet.selfDefense() then
        meetDefense = true
        anchor = body
    end
    local rx, ry, rz = red:getX(), red:getY(), anchor:getZ()
    local az = rz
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
    local selfR2 = engageSelf * engageSelf
    local redR2 = engageRed * engageRed
    local guardOnly = BridgeFight.guardOnly
    local maxNear = guardOnly and engageSelf or math.max(engageSelf, engageRed)
    local list = nil
    if BridgeZS ~= nil and maxNear < 1000 then
        if guardOnly then
            list = BridgeZS.near(bx, by, maxNear + 0.2, { tag = "fight.pick" })
        else
            list = BridgeZS.nearUnion(bx, by, rx, ry, maxNear + 0.2, { tag = "fight.pick" })
        end
    end
    if list == nil then list = getCell():getZombieList() end
    local nearest, nearestD, nearestReason, nearestScore = nil, math.huge, nil, nil
    for i = 0, list:size() - 1 do
        local z = list:get(i)
        local nearEnough = false
        if z ~= nil then
            local zz = z:getZ()
            if math.abs(zz - rz) < 0.8 then
                local zx, zy = z:getX(), z:getY()
                local sdx, sdy = zx - bx, zy - by
                if sdx * sdx + sdy * sdy < selfR2 then
                    nearEnough = true
                elseif not guardOnly then
                    local rdx, rdy = zx - rx, zy - ry
                    nearEnough = (rdx * rdx + rdy * rdy) < redR2
                end
            end
        end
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
                local st = z:getActionStateName()
                busy = (st == "thump" and BridgeFight.barrierSide(z, body))
            end)

            local isRemote = z ~= nil and BridgeFight.remoteZombie(z)
            local gone = false
            if z ~= nil and type(z.isExistInTheWorld) == "function" then
                local okWorld, inWorld = pcall(function() return z:isExistInTheWorld() end)
                gone = okWorld and inWorld == false
            end
            local reason = nil
            if z == nil then reason = "dead"
            elseif banned then reason = "banned"
            elseif busy then reason = "busy"
            elseif gone then reason = "gone"
            elseif BridgeFight.isBody(z) then reason = "harmless"
            elseif not (BridgeFight.zsAlive(z) and BridgeFight.zsHealth(z)) then reason = "dead"
            elseif BridgeFight.zsRisen(z, red) then reason = "dead"
            elseif math.abs(z:getZ() - anchor:getZ()) >= 0.8 then reason = "remote"
            elseif BridgeFight.zsHarmless(z) then reason = "harmless"
            elseif not BridgeFight.visible(z, anchor) then reason = "invisible"
            end
            local candScore = nil
            if z ~= nil and not banned and not busy and not gone and not BridgeFight.isBody(z)
                and BridgeFight.zsAlive(z) and BridgeFight.zsHealth(z)
                and not BridgeFight.zsRisen(z, red)
                and math.abs(z:getZ() - anchor:getZ()) < 0.8 and not BridgeFight.zsHarmless(z)
                and BridgeFight.visible(z, anchor) then
                local dRed = dist(z, red)
                local dSelf = dist(z, body)
                local remoteOk = (not isRemote) or dSelf <= reach + 0.3
                local near = remoteOk and (dSelf < engageSelf or (not BridgeFight.guardOnly and dRed < engageRed))
                if near then
                    local score = BridgeFight.threat(z, body, red, mode)
                    if BridgeAim ~= nil and BridgeAim.zone.on and BridgeAim.inCone(z:getX(), z:getY(), z:getZ()) then
                        score = score + (BridgeAim.TARGET_PENALTY or 30)
                    end
                    candScore = score
                    if score < bestD and (BridgeFight.reachable(body, z)) then
                        best, bestD = z, score
                    elseif Bridge.verbose and not BridgeFight.reachable(body, z) then
                        reason = "unreachable"
                    end
                else
                    reason = reason or "remote"
                end
            end
            local cd = z ~= nil and dist(z, body) or math.huge
            if cd < nearestD then
                nearestD = cd
                nearest = z
                nearestReason = reason or "selected"
                nearestScore = candScore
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
                local near = dSelf < engageSelf or (not BridgeFight.guardOnly and dRed < engageRed)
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
    if BridgeKnoxNpc ~= nil and BridgeKnoxNpc.allowMelee() then
        pcall(function()
            local npcs = BridgeKnoxNpc.near(bx, by, maxNear, red)
            for i = 1, #npcs do
                local n = npcs[i]
                local zz = n:getZ()
                if math.abs(zz - rz) < 0.8 and BridgeFight.blacklist[n] == nil and BridgeFight.visible(n, anchor) then
                    local dSelf = dist(n, body)
                    local dRed = dist(n, red)
                    local near = dSelf < engageSelf or (not BridgeFight.guardOnly and dRed < engageRed)
                    if near then
                        local score = BridgeFight.threat(n, body, red, mode)
                        if BridgeAim ~= nil and BridgeAim.zone.on and BridgeAim.inCone(n:getX(), n:getY(), n:getZ()) then
                            score = score + (BridgeAim.TARGET_PENALTY or 30)
                        end
                        if score < bestD then
                            best, bestD = n, score
                        end
                    end
                end
            end
        end)
    end
    if Bridge.verbose and best ~= nil and nearest ~= nil then
        local pickedD = dist(best, body)
        if pickedD > nearestD + 2.0 then
            vlog(string.format("pick skip: nearest d=%.2f state=%s reason=%s score=%.1f; picked d=%.2f state=%s score=%.1f",
                nearestD, tostring(nearest:getActionStateName()), tostring(nearestReason or "?"),
                nearestScore or -1, pickedD, tostring(best:getActionStateName()), bestD))
        end
    end
    return best, nearestD
end

local function clearOwnedBump(body)
    if body == nil then return end
    local changed = false
    if M.stepBump ~= nil then
        local cur = ""
        pcall(function() cur = tostring(body:getBumpType()) end)
        if cur == M.stepBump then pcall(function() body:setBumpType("") end) changed = true end
    end
    if M.phase == "swing" and BridgeFight ~= nil then
        local anim = tostring(BridgeFight.anim or "")
        local cur = ""
        pcall(function() cur = tostring(body:getBumpType()) end)
        if anim ~= "" and cur == anim then pcall(function() body:setBumpType("") end) changed = true end
    end
    if changed then pcall(function() body:setAnimatingBackwards(false) end) end
    if BridgeFight ~= nil and BridgeFight.stepOwner == "melee" then
        mirror(nil, { "stepBump", "stepOwner" })
    end
    M.stepBump = nil
end

function BridgeMelee.ownsBump()
    if M.phase == "swing" then return true end
    if M.stepBump ~= nil then return true end
    return false
end

function BridgeMelee.owns(body)
    if M.phase ~= "idle" or M.engaged then return true end
    if BridgeFight ~= nil and BridgeFight.target ~= nil then return true end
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
    if M.stepBump ~= nil and body ~= nil then
        local cur = ""
        pcall(function() cur = tostring(body:getBumpType()) end)
        if cur == M.stepBump then pcall(function() body:setBumpType("") end) end
        pcall(function() body:setAnimatingBackwards(false) end)
    end
    M.stepBump = nil
    if BridgeFight ~= nil and BridgeFight.stepOwner == "melee" then
        mirror(nil, { "stepBump", "stepOwner" })
        if BridgeFight.state == "step" then mirror({ state = "idle" }) end
    end
end

function BridgeMelee.suspend(reason)
    reason = tostring(reason or "")
    local body = bodyNow()
    local wasActive = M.engaged or M.phase ~= "idle" or M.stepBump ~= nil
    clearOwnedBump(body)
    M.stepBump = nil
    if BridgeFight ~= nil and BridgeFight.stepOwner == "melee" then
        mirror(nil, { "stepBump", "stepOwner" })
    end
    if BridgeFight ~= nil and BridgeFight.state == "step" and BridgeFight.stepOwner == nil then
        mirror({ state = "idle" })
    end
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

function BridgeMelee.reset(body, reason)
    reason = tostring(reason or "reset")
    local b = body or bodyNow()
    clearOwnedBump(b)
    M.stepBump = nil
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
        info = "none",
        targetInfo = "none",
        gunShoveSwing = false,
        floorSwing = false,
        swingStart = 0,
        approachStart = 0,
        approachStuck = 0,
    }, { "target", "attackReadyAt", "stepBump", "stepOwner" })
    setPhase("idle", reason)
    log("reset " .. reason)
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
    local walled = d <= range + 0.1 and BridgeFight.wallBetween(body, t)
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
    elseif (now - (BridgeFight.approachStart or now)) > APPROACH_MAX then
        BridgeFight.blacklist[t] = { untilT = now + BLACKLIST_TICKS, x = t:getX(), y = t:getY(),
            st = tostring(t:getActionStateName()) }
        log(string.format("approach timeout: d=%.2f st=%s bump=%s path=%s elapsed=%.1f range=%.2f mode=%s walled=%s stuck=%d moved=%.2f hp=%.2f blacklistUntil=%.0f",
            d, tostring(t:getActionStateName()), tostring(body:getBumpType()), tostring(BridgeMove.pathResult),
            now - (BridgeFight.approachStart or now), range or -1, tostring(modeName),
            tostring(walled), BridgeFight.approachStuck or 0,
            math.sqrt((body:getX() - (BridgeFight.approachX or body:getX())) ^ 2
                + (body:getY() - (BridgeFight.approachY or body:getY())) ^ 2),
            t:getHealth(), now + BLACKLIST_TICKS))
        pcall(function() BridgeMove.stopPath(body) end)
        dropTarget("approach timeout", "approach timeout, blacklisted", "approach timeout")
        return false
    end
    local adx = body:getX() - (BridgeFight.approachX or body:getX())
    local ady = body:getY() - (BridgeFight.approachY or body:getY())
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
            now - (BridgeFight.approachStart or now), range or -1, tostring(modeName),
            tostring(walled), M.approachStuck or 0,
            math.sqrt((body:getX() - (BridgeFight.approachX or body:getX())) ^ 2
                + (body:getY() - (BridgeFight.approachY or body:getY())) ^ 2),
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
    if d <= (range or 0) + 0.35 then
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

local function scanThreats(S)
    if S ~= nil and type(S.threats) == "table" then return S.threats end
    return {}
end

local function isCrawler(z)
    if z == nil or BridgeFight.isCrawler == nil then return false end
    return BridgeFight.isCrawler(z) == true
end

local function isDowned(z)
    if z == nil then return false end
    if isCrawler(z) then return false end
    if BridgeFight.isKnockedDown == nil then return false end
    return BridgeFight.isKnockedDown(z) == true
end

local function threatUsable(z, body, maxD)
    if z == nil then return false end
    if BridgeFight.isBody ~= nil and BridgeFight.isBody(z) then return false end
    local ok = true
    pcall(function() ok = z:isAlive() and z:getHealth() > 0 end)
    if not ok then return false end
    if BridgeFight.zsRisen ~= nil then
        local red = BridgeData.owner()
        local risen = false
        pcall(function() risen = BridgeFight.zsRisen(z, red) == true end)
        if risen then return false end
    end
    if BridgeFight.zsHarmless ~= nil then
        local harmless = false
        pcall(function() harmless = BridgeFight.zsHarmless(z) == true end)
        if harmless then return false end
    end
    if isDowned(z) then return false end
    return dist(body, z) <= maxD
end

local function dangerScore(d, pressing, crawling)
    local s = d or 0
    if pressing then s = s - 0.35 end
    if crawling then s = s - 0.15 end
    return s
end

local function nearestDanger(body, t, S, maxD)
    local best, bestScore, bestD, bestPressing, bestCrawling = nil, math.huge, math.huge, false, false
    local function consider(z, dz, pressing, crawling)
        if not threatUsable(z, body, maxD) then return end
        if dz == nil then dz = dist(body, z) end
        local score = dangerScore(dz, pressing, crawling)
        if score < bestScore then
            best, bestScore, bestD = z, score, dz
            bestPressing, bestCrawling = pressing, crawling
        end
    end
    local list = scanThreats(S)
    for i = 1, #list do
        local e = list[i]
        consider(e.z, e.d, e.pressing, e.crawling)
    end
    if t ~= nil then
        local dt = dist(body, t)
        local pressing = S ~= nil and (S.pressThreat == t or dt <= PRESS_RANGE) or false
        consider(t, dt, pressing, isCrawler(t))
    end
    if S ~= nil then
        if S.pressThreat ~= nil then
            consider(S.pressThreat, tonumber(S.pressD) or dist(body, S.pressThreat), true, isCrawler(S.pressThreat))
        end
        if S.standThreat ~= nil then
            consider(S.standThreat, tonumber(S.standD) or dist(body, S.standThreat), false, isCrawler(S.standThreat))
        end
    end
    return best, bestD, bestPressing, bestCrawling
end

local function pickRetreatThreat(t, body, S, maxD)
    local best, bestScore = nil, math.huge
    local function consider(z, dz, pressing, crawling)
        if not threatUsable(z, body, maxD) then return end
        if dz == nil then dz = dist(body, z) end
        local s = dangerScore(dz, pressing, crawling)
        if s < bestScore then best, bestScore = z, s end
    end
    if t ~= nil then consider(t, nil, false, isCrawler(t)) end
    if S ~= nil then
        local list = scanThreats(S)
        for i = 1, #list do
            local e = list[i]
            consider(e.z, e.d, e.pressing, e.crawling)
        end
        consider(S.pressThreat, S.pressD, true, isCrawler(S.pressThreat))
        consider(S.standThreat, S.standD, false, isCrawler(S.standThreat))
    end
    if best == nil then return t end
    return best
end

local function pickShoveTarget(body, t, S, d, ready, crowded, targetDowned, pressingNow, allowEmergency)
    local SHOVE = BridgeFight.SHOVE or {}
    if SHOVE.ON ~= 1 then return nil end
    local now = Bridge.time or 0
    if now < (BridgeFight.shoveReadyAt or 0) then
        if M.cooldownLogAt == nil or now - M.cooldownLogAt > 30 then
            M.cooldownLogAt = now
            log(string.format("shove cooldown %.1f ticks remaining", (BridgeFight.shoveReadyAt or 0) - now))
        end
        return nil
    end
    if not ready and not allowEmergency then return nil end
    local trigger = SHOVE_TRIGGER
    local pressN = S ~= nil and (S.pressN or 0) or 0
    if crowded or targetDowned or pressN >= 2 or pressingNow then
        trigger = math.max(trigger, SHOVE_CROWD_RANGE)
    end
    local best, bestD = nil, math.huge
    local function consider(z, dz)
        if z == nil then return end
        if dz == nil then dz = dist(body, z) end
        if dz > trigger then return end
        if instanceof(z, "IsoAnimal") then return end
        if BridgeKnoxNpc ~= nil and BridgeKnoxNpc.isNpc ~= nil and BridgeKnoxNpc.isNpc(z) then return end
        if BridgeFight.isKnockedDown(z) == true then return end
        if BridgeFight.isProne ~= nil and BridgeFight.isProne(z) == true then return end
        if isCrawler(z) then return end
        if dz < bestD then best, bestD = z, dz end
    end
    consider(t, d)
    if S ~= nil then
        consider(S.pressThreat, S.pressD)
        local list = scanThreats(S)
        for i = 1, #list do
            local e = list[i]
            consider(e.z, e.d)
        end
    end
    return best, bestD
end

local function standoffFor(range)
    local r = range or 0
    return math.min(r + 0.25, math.max(SAFE_GAP, r - 0.05))
end

local function retreatGapFor(standoff)
    local floor = math.max(CRAWLER_ATTACK_REACH + 0.05, STAND_ATTACK_REACH + 0.35)
    return math.min(standoff, math.max(floor, standoff - 0.05))
end

local function gateGapFor(range)
    return math.max(CRAWLER_DAMAGE_REACH, (range or 0) + 0.25)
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

local function retreatTick(body, red, t, mode, S, range, d, now)
    local standoff = standoffFor(range)
    local deficit = standoff - d
    local want = math.max(RETREAT_MIN, math.min(RETREAT_CAP, deficit + RETREAT_EXTRA))
    local rthreat = pickRetreatThreat(t, body, S, math.max(range + 1.0, THREAT_ALERT))
    local leash = BridgeFight.footLeash(mode)
    local maxGap = gateGapFor(range)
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
    pcall(function() body:setBumpType(bump) end)
    pcall(function() body:setAnimatingBackwards(true) end)
    local fx, fy = rthreat:getX(), rthreat:getY()
    if S ~= nil and S.threat ~= nil and (S.pressN or 0) < 2 then fx, fy = S.threat:getX(), S.threat:getY() end
    pcall(function() body:faceLocationF(fx, fy) end)
    BridgeMove.walkType = "Walk"
    M.stepBump = bump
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
    if now < (BridgeFight.shoveReadyAt or 0) then
        log(string.format("shove blocked cooldown %.1f ticks", (BridgeFight.shoveReadyAt or 0) - now))
        return false
    end
    M.lastSwingNow = now
    M.hitAt = nil
    clearStepOwnership(body)
    M.stepBump = nil
    pcall(function() body:faceLocationF(t:getX(), t:getY()) end)
    pcall(function()
        local st = body:getActionStateName()
        if st ~= "bumped" and st ~= "idle" then body:changeState(ZombieIdleState.instance()) end
    end)
    pcall(function() body:setVariable(HIT_VAR, false) end)
    pcall(function() body:setVariable("BumpAnimFinished", false) end)
    if anim == "Shove" then pcall(function() body:playSound("AttackShove") end) end
    pcall(function() BridgeSound.voiceAuto(body, "MeleeShove", 40) end)
    body:setBumpType(anim)
    if Bridge.mp then
        pcall(function() sendClientCommand(BridgeData.owner(), "Bridge", "look", { a = anim }) end)
    end
    local len, at = 50, 8
    if anim == BridgeFight.BUTTSTROKE_ANIM then len, at = 45, 5 end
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
    local t = BridgeFight.target
    if t ~= nil then pcall(function() body:faceLocationF(t:getX(), t:getY()) end) end
    sampleTarget(body, t, now)
    if M.lastSwingNow ~= nil and now - M.lastSwingNow > SWING_GAP_LOG then
        local gap = now - M.lastSwingNow
        local start = BridgeFight.swingStart or now
        log(string.format("swing gap %d ticks age=%.2fs phase=%s state=%s",
            gap, (now - start) / 60, tostring(M.phase), tostring(BridgeFight.state)))
        mirror({ swingStart = start + gap - 1 })
    end
    M.lastSwingNow = now
    if BridgeFight.kind == "hit" and not BridgeFight.hit and S ~= nil and now >= (BridgeFight.shoveReadyAt or 0) then
        local threat = nearestDanger(body, BridgeFight.target, S, SHOVE_CROWD_RANGE)
        if threat ~= nil and S.pressThreat == threat and dist(body, threat) <= SHOVE_TRIGGER
                and threat ~= BridgeFight.target then
            pcall(function() body:setVariable(HIT_VAR, false) end)
            return BridgeMelee.startShove(body, threat, nil)
        end
    end
    local age = now - (BridgeFight.swingStart or now)
    local swingLen = BridgeFight.swingLen or 60
    local attackAt = BridgeFight.attackAt or 28
    local mark = false
    pcall(function() mark = body:getVariableBoolean(HIT_VAR) end)
    if not BridgeFight.hit and not mark and age >= attackAt then
        local playing = false
        pcall(function()
            playing = body:getActionStateName() == "bumped" and tostring(body:getBumpType()) == BridgeFight.anim
        end)
        if not playing then
            local st = "?"
            pcall(function() st = tostring(body:getActionStateName()) .. "/" .. tostring(body:getBumpType()) end)
            vlog("swing without animation (" .. st .. "), swinging again")
            if BridgeFight.kind == "shove" then
                mirror({
                    shoveStreak = (BridgeFight.shoveStreak or 0) + 1,
                    shoveReadyAt = now + (BridgeFight.SHOVE_COOLDOWN or 0),
                })
            end
            mirror({ state = "idle" })
            M.lastSwingNow = nil
            M.hitAt = nil
            setPhase("recover", "no anim")
            return true
        end
    end
    if not BridgeFight.hit and (mark or age >= attackAt) then
        mirror({ hit = true })
        M.hitAt = now
        pcall(function() body:setVariable(HIT_VAR, false) end)
        vlog(string.format("hit moment: %s at %.2f s of the swing", mark and "animation mark" or "time (no mark)", age / 60))
        if BridgeFight.kind == "shove" then
            pcall(function() BridgeFight.shoveResolve(body, t) end)
        elseif t ~= nil and BridgeFight.validTarget(t, body, red, mode) then
            local w = BridgeFight.weapon(body)
            local ok, res = pcall(function() return BridgeFight.hitTarget(body, w, t) end)
            mirror({ info = ok and ("swing " .. tostring(res)) or ("hit error: " .. tostring(res)) })
            if not ok or res ~= "hit" then
                local st, crawl = "?", false
                pcall(function() st = tostring(t:getActionStateName()) crawl = t:isCrawling() end)
                vlog("swing " .. BridgeFight.info .. " target state=" .. st .. " crawling=" .. tostring(crawl))
            else
                pcall(function() BridgeFight.multiHit(body, w, t) end)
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
    if BridgeFight.hit and not BridgeFight.guardOnly and not BridgeFight.flee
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
        local kind = BridgeFight.kind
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
                tostring(BridgeFight.anim), mx, my, math.sqrt(mx * mx + my * my),
                tostring(body:getBumpType()), tostring(BridgeFight.hit)))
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
    local prone = BridgeFight.isProne(t) == true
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
        local standoff = standoffFor(range)
        local estLen = tonumber(BridgeFight.swingLen) or 60
        local projected = d - closing * estLen
        if projected < retreatGapFor(standoff) then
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
    clearStepOwnership(body)
    M.stepBump = nil
    body:setBumpType(anim)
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
        BridgeFight.lastSwingAt and (now - BridgeFight.lastSwingAt) / 60 or -1,
        range or -1, Bridge.dt or 1))
    setPhase("swing", "attack")
    return true
end

function BridgeMelee.tick(body, red, mode, S)
    if body == nil or red == nil or BridgeFight == nil then return false end
    if type(BridgeFight.attackAnims) ~= "function" then return false end
    mode = mode or BridgeFight.mode()
    if S == nil and BridgeFight.scan ~= nil then S = BridgeFight.scan(body, red) end
    local now = Bridge.time or 0
    local modeName = BridgeFight.guardOnly and "bodyguard"
        or (BridgeData ~= nil and BridgeData.combatOf ~= nil and BridgeData.combatOf(Bridge.store) or "?")
    if M.phase == "swing" then return swingTick(body, red, mode, S, now) end

    local cur = BridgeFight.target
    if cur ~= nil and (now - (BridgeFight.lastPick or 0)) >= PICK_EVERY
            and BridgeFight.validTarget(cur, body, red, mode) then
        mirror({ lastPick = now })
        local okP, z = pcall(pickTarget, body, red, mode)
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
        if (now - (BridgeFight.lastPick or 0)) < PICK_EVERY then
            if M.phase ~= "idle" or M.stepBump ~= nil then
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
        local ok, z = pcall(pickTarget, body, red, mode)
        if not ok then
            mirror({ info = "pick error: " .. tostring(z) })
            BridgeFight.clearAimBump(body, "pick error")
            return false
        end
        cur = z
        mirror({ target = z })
        if z == nil then
            if M.phase ~= "idle" or M.stepBump ~= nil then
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

    if picked then
        pcall(function() BridgeCallout.engage(t) end)
        if BridgeFight.isUnarmed(item) then pcall(function() BridgeCallout.unarmed() end) end
    end
    if d > mode.approach then
        if M.phase ~= "idle" or M.stepBump ~= nil then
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
    local walled = d <= range + 0.1 and BridgeFight.wallBetween(body, t)
    if d > range + 0.1 or walled then
        if M.stepBump ~= nil then
            clearStepOwnership(body)
        end
        return approachTick(body, red, t, mode, item, range, d, modeName, now)
    end

    if M.phase == "approach" then setPhase("hold", "close") end
    local crossing = false
    pcall(function()
        local st = t:getActionStateName()
        crossing = st == "climbfence" or st == "climbwindow"
    end)
    if crossing and d > range + 0.1 then
        mirror({ info = "target crossing edge" })
        return true
    end
    local standoff = standoffFor(range)
    local crowded = S ~= nil and ((S.otherNear or 0) >= 1
        or ((S.nearN or 0) >= 1 and (S.pressN or 0) >= 2))
    local ready = now >= (BridgeFight.attackReadyAt or 0)
    local targetDowned = isDowned(t)
    local selfDef = BridgeMeet ~= nil and type(BridgeMeet.selfDefense) == "function"
        and BridgeMeet.selfDefense() == true
    local alertR = selfDef and (THREAT_ALERT + 1.0) or THREAT_ALERT
    local personalR = selfDef and (THREAT_PERSONAL + 0.4) or THREAT_PERSONAL
    local danger, dangerD, dangerPressing = nearestDanger(body, t, S, math.max(range + 1.0, alertR))
    local otherDanger = danger ~= nil and danger ~= t
    local dangerNear = otherDanger and dangerD <= personalR
    local dangerAlert = otherDanger and dangerD <= alertR

    local allowEmergency = dangerPressing and dangerD <= SHOVE_CROWD_RANGE
    local shoveT = pickShoveTarget(body, t, S, d, ready, crowded, targetDowned, dangerPressing, allowEmergency)
    if shoveT ~= nil then
        if shoveT ~= t then mirror({ target = shoveT, lastPick = now }) end
        return BridgeMelee.startShove(body, shoveT, nil)
    end

    if otherDanger then
        local override = false
        if dangerPressing and (targetDowned or dangerD + 0.35 < d) then override = true end
        if targetDowned and dangerD <= personalR then override = true end
        if override then
            mirror({ target = danger, lastPick = now })
            t = danger
            d = dist(body, t)
            item = BridgeFight.weapon(body)
            pcall(function() range = item:getMaxRange() end)
            standoff = standoffFor(range)
            targetDowned = isDowned(t)
            otherDanger = false
            dangerNear = false
            dangerAlert = false
            if M.phase == "approach" then setPhase("idle", "switch") end
            M.approachStuck = 0
        end
    end

    local shoveBlocked = now < (BridgeFight.shoveReadyAt or 0)
    local presserNear = dangerPressing and danger ~= nil and dangerD <= SHOVE_CROWD_RANGE
    local defend = presserNear and (shoveBlocked or not ready)
    local tooClose = (not targetDowned) and d < retreatGapFor(standoff)
    local needRetreat = tooClose or ((crowded or dangerNear) and not ready)

    if not needRetreat and not dangerAlert and not defend then
        local aimIdle = BridgeFight.aimBumpFor(item, false)
        if aimIdle ~= nil then
            pcall(function() body:faceLocationF(t:getX(), t:getY()) end)
            if not BridgeFight.actionBusy() then BridgeFight.plantAimBump(body, aimIdle, false, d) end
        else
            BridgeFight.clearAimBump(body, "weapon")
        end
    end
    pcall(function() BridgeMove.stopPath(body) end)

    local defended = false
    if defend then
        defended = true
        if retreatTick(body, red, t, mode, S, range, d, now) then return true end
    end

    if ready and d <= range + 0.1 then
        clearStepOwnership(body)
        M.stepBump = nil
        if M.phase == "retreat_move" then setPhase("hold", "standoff") end
        return startAttack(body, red, t, mode, item, range, d, S, now, closing)
    end

    if needRetreat and not defended then
        if retreatTick(body, red, t, mode, S, range, d, now) then return true end
        if ready then
            clearStepOwnership(body)
            M.stepBump = nil
            return startAttack(body, red, t, mode, item, range, d, S, now, closing)
        end
    end

    clearStepOwnership(body)
    M.stepBump = nil
    if M.phase == "retreat_move" then setPhase("hold", "standoff") end
    if M.phase ~= "recover" then setPhase("recover", "attack") end
    mirror({ state = "idle" })
    return true
end

log("loaded")
