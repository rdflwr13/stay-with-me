BridgeAnim = BridgeAnim or {}

BridgeAnim.TICKS_PER_SEC = 60
BridgeAnim.RANGE = 1.6
BridgeAnim.GAP = 0.247

-- bump is her clip, emote the player's; the A clip leads, B answers. gap is in squares.
local function pair(label, clip, playerLeads, ms, gap, mode, loop)
    local lead, answer = "SWM" .. clip .. "A", "SWM" .. clip .. "B"
    return {
        label = label, mode = mode, ms = ms, gap = gap, pinPlayer = true, loopUntilStop = loop,
        bump = "NA" .. (playerLeads and answer or lead),
        emote = playerLeads and lead or answer,
    }
end

BridgeAnim.VARIANTS = {
    hugYou = pair("Hug", "Hug", true, 3900, 0.247, "front"),
    hugHer = pair("Hug", "Hug", false, 3900, 0.247, "front"),
    hugClose = pair("Hug", "Hug2", true, 3333, 0.247, "front"),
    backYou = pair("BackHugYou", "BackHug", true, 6400, 0.203, "frontSame", true),
    backHer = pair("BackHugHer", "BackHug", false, 6400, 0.203, "behind", true),
    kissYou = pair("Kiss", "Kiss", true, 4267, 0.24, "front"),
    kissHer = pair("Kiss", "Kiss", false, 4267, 0.24, "front"),
    comfort1 = pair("Comfort", "Shoulders", true, 3133, 0.45, "front"),
    comfort2 = pair("Comfort", "Shoulder", true, 2867, 0.45, "front"),
    shoulderYou = pair("ShoulderComfortYou", "Massage", true, 7700, 0.405, "frontSame"),
    shoulderHer = pair("ShoulderComfortHer", "Massage", false, 7700, 0.405, "behind"),
    shake1 = pair("Handshake", "Shake1", true, 2000, 0.645, "front"),
    shake2 = pair("Handshake", "Shake2", true, 1833, 0.645, "front"),
    bump = pair("FistBump", "Bump", true, 1567, 0.75, "front"),
    dance = pair("SlowDance", "Dance", true, 3967, 0.307, "front", true),
}
BridgeAnim.POOLS = {
    hug = { "hugYou", "hugHer", "hugClose", "backYou", "backHer" },
    kiss = { "kissYou", "kissHer" },
    shake = { "shake1", "shake2" },
    comfort = { "comfort1", "comfort2" },
}
BridgeAnim.current = "hugYou"

BridgeAnim.SHIP = {
    Handshake = "shake",
    FistBump = "bump",
    Hug = "hug",
    Kiss = "kiss",
    SlowDance = "dance",
    SlowDance2 = "backYou",
    ShoulderMassage = "shoulderYou",
    Comfort = "comfort",
}

function BridgeAnim.pick(name)
    if BridgeAnim.VARIANTS[name] ~= nil then BridgeAnim.current = name end
    return BridgeAnim.current
end

function BridgeAnim.resolve(name)
    local pool = BridgeAnim.POOLS[name]
    if pool ~= nil then name = pool[ZombRand(#pool) + 1] end
    return BridgeAnim.pick(name)
end

BridgeAnim.DEBUG = false

function BridgeAnim.log(fmt, ...)
    if BridgeAnim.DEBUG ~= true then return end
    local ok, s = pcall(string.format, fmt, ...)
    print("[BridgeAnim] " .. tostring(ok and s or fmt))
end

local function hugSnapshot(body, owner, v)
    local px, py, pz = 0, 0, 0
    local pfx, pfy = 0, 0
    local bx, by, bz = 0, 0, 0
    local bfx, bfy = 0, 0
    if owner ~= nil then
        pcall(function()
            px, py, pz = owner:getX(), owner:getY(), owner:getZ()
            local f = owner:getForwardDirection()
            if f ~= nil then pfx, pfy = f:getX(), f:getY() end
        end)
    end
    if body ~= nil then
        pcall(function()
            bx, by, bz = body:getX(), body:getY(), body:getZ()
            local f = body:getForwardDirection()
            if f ~= nil then bfx, bfy = f:getX(), f:getY() end
        end)
    end
    local dx, dy = bx - px, by - py
    local dist = math.sqrt(dx * dx + dy * dy)
    local fdot = pfx * bfx + pfy * bfy
    local bodyToPlayer = 0
    if dist > 0.001 then bodyToPlayer = (bfx * (-dx) + bfy * (-dy)) / dist end
    local along, side = 0, 0
    if dist > 0.001 then
        along = dx * pfx + dy * pfy
        side = dx * (-pfy) + dy * pfx
    end
    local pAnim, bAnim = 0, 0
    if owner ~= nil then pcall(function() pAnim = tonumber(owner:getAnimAngle()) or 0 end) end
    if body ~= nil then pcall(function() bAnim = tonumber(body:getAnimAngle()) or 0 end) end
    local mode = v ~= nil and v.mode or "front"
    local gap = tonumber(v ~= nil and v.gap) or 0
    local faceOk = "?"
    if mode == "behind" or mode == "frontSame" then
        faceOk = tostring(fdot > 0.9)
    elseif mode == "front" then
        faceOk = tostring(fdot < -0.9)
    end
    local alongOk = "?"
    if gap > 0 then
        if mode == "behind" then
            alongOk = tostring(along < -gap * 0.5 and math.abs(side) < 0.15)
        else
            alongOk = tostring(along > gap * 0.5 and math.abs(side) < 0.15)
        end
    end
    local spotDelta = -1
    if BridgeTask ~= nil and BridgeTask.hugSpotX ~= nil and BridgeTask.hugSpotY ~= nil then
        local sx, sy = bx - BridgeTask.hugSpotX, by - BridgeTask.hugSpotY
        spotDelta = math.sqrt(sx * sx + sy * sy)
    end
    local asn, bump, bmoving = "?", "?", "?"
    local solidP, solidB = "?", "?"
    local collB = "?"
    local emote, emoting = "?", "?"
    local pMain, pSec, bMain, bSec = "?", "?", "?", "?"
    if body ~= nil then
        pcall(function() asn = tostring(body:getActionStateName()) end)
        pcall(function() bump = tostring(body:getBumpType()) end)
        pcall(function() bmoving = tostring(body:getVariableBoolean("bMoving")) end)
        pcall(function() solidB = tostring(body:isSolid()) end)
        pcall(function() collB = tostring(body:isCollidable()) end)
        pcall(function() local it = body:getPrimaryHandItem(); bMain = it ~= nil and tostring(it:getFullType()) or "nil" end)
        pcall(function() local it = body:getSecondaryHandItem(); bSec = it ~= nil and tostring(it:getFullType()) or "nil" end)
    end
    if owner ~= nil then
        pcall(function() solidP = tostring(owner:isSolid()) end)
        pcall(function() emote = tostring(owner:getVariableString("emote")) end)
        pcall(function() emoting = tostring(owner:getVariableBoolean("EmotePlaying")) end)
        pcall(function() local it = owner:getPrimaryHandItem(); pMain = it ~= nil and tostring(it:getFullType()) or "nil" end)
        pcall(function() local it = owner:getSecondaryHandItem(); pSec = it ~= nil and tostring(it:getFullType()) or "nil" end)
    end
    return string.format(
        "variant=%s mode=%s gap=%.3f bump=%s emote=%s | player=(%.3f,%.3f,%.3f) pf=(%.3f,%.3f) anim=%.3f hands=%s,%s | body=(%.3f,%.3f,%.3f) bf=(%.3f,%.3f) anim=%.3f hands=%s,%s | dist=%.3f along=%.3f side=%.3f fdot=%.3f b2p=%.3f spotDelta=%.3f | asn=%s bumpType=%s bMoving=%s solidP=%s solidB=%s collB=%s pEmote=%s pPlaying=%s faceOk=%s alongOk=%s",
        tostring(BridgeTask ~= nil and BridgeTask.hugVariant or BridgeAnim.current),
        tostring(v ~= nil and v.mode or "?"),
        tonumber(v ~= nil and v.gap) or -1,
        tostring(v ~= nil and v.bump or "?"),
        tostring(v ~= nil and v.emote or "?"),
        px, py, pz, pfx, pfy, pAnim, pMain, pSec,
        bx, by, bz, bfx, bfy, bAnim, bMain, bSec,
        dist, along, side, fdot, bodyToPlayer, spotDelta,
        asn, bump, bmoving, solidP, solidB, collB, emote, emoting, faceOk, alongOk)
end

function BridgeAnim.dump(tag, body, v)
    if BridgeAnim.DEBUG ~= true then return end
    local owner = nil
    pcall(function() owner = BridgeData.owner() end)
    local ok, info = pcall(hugSnapshot, body, owner, v)
    BridgeAnim.log("%s %s", tostring(tag), tostring(ok and info or "snapshot failed"))
end

function BridgeAnim.taskConfig()
    local id = nil
    if BridgeTask ~= nil then id = BridgeTask.hugVariant end
    return BridgeAnim.VARIANTS[id] or BridgeAnim.VARIANTS.hugYou
end
BridgeAnim.END_BUFFER = 6
BridgeAnim.PREP_MAX = 90
BridgeAnim.PREP_TICKS = 30
BridgeAnim.TURN_TICKS = 15
BridgeAnim.TURN_MAX = 240
BridgeAnim.TURN_WAIT = 8
BridgeAnim.TURN_STEP = 2
BridgeAnim.WALK_MAX = 180
BridgeAnim.WALK_STUCK = 20
BridgeAnim.WALK_NEAR = 0.1
BridgeAnim.WALK_AROUND = 0.55
BridgeAnim.SETTLE_STEP = 0.02
BridgeAnim.SETTLE_MAX = 0.5
BridgeAnim.RETRY_TICKS = 24
BridgeAnim.RETRY_MAX = 1

function BridgeAnim.enabled()
    return true
end

function BridgeAnim.tip(option, text)
    pcall(function()
        local t = ISInventoryPaneContextMenu.addToolTip()
        t.description = text
        option.toolTip = t
    end)
end

local function faceAt(character, x, y)
    if character == nil then return end
    pcall(function()
        local dx, dy = x - character:getX(), y - character:getY()
        local d = math.sqrt(dx * dx + dy * dy)
        if d > 0.001 then character:setForwardDirection(dx / d, dy / d) end
        character:faceLocationF(x, y)
    end)
end

local function hasMethod(object, name)
    if object == nil then return false end
    local ok, method = pcall(function() return object[name] end)
    return ok and type(method) == "function"
end

local function playerReady(body, waiting)
    local owner = BridgeData.owner()
    if owner == nil then return "Player not found" end
    if body == nil then return "Companion not present" end

    local dx, dy, dz = 0, 0, 0
    pcall(function()
        dx = owner:getX() - body:getX()
        dy = owner:getY() - body:getY()
        dz = math.abs(owner:getZ() - body:getZ())
    end)
    if dz >= 0.5 then return "Player is on another floor" end
    if dx * dx + dy * dy > BridgeAnim.RANGE * BridgeAnim.RANGE then return "Player is too far away" end

    local inCar = false
    pcall(function() inCar = owner:getVehicle() ~= nil end)
    if inCar then return "Player is in a vehicle" end

    local aiming = false
    pcall(function() aiming = owner:isAiming() == true end)
    if aiming then return "Player is aiming" end

    local asleep = false
    pcall(function() asleep = owner:isAsleep() == true end)
    if asleep then return "Player is asleep" end

    local acting = false
    if hasMethod(owner, "isPerformingAnAction") then
        pcall(function() acting = owner:isPerformingAnAction() == true end)
    end
    if not acting then
        pcall(function() acting = owner:getVariableBoolean("IsPerformingAnAction") == true end)
    end
    if acting and not waiting then return "Player is busy" end

    local emoting = false
    pcall(function() emoting = owner:getVariableBoolean("EmotePlaying") == true end)
    if emoting then return "Player is already emoting" end

    local seated = false
    pcall(function() seated = owner:isSittingOnFurniture() == true end)
    if seated then return "Player is sitting" end

    local prone = false
    pcall(function() prone = owner:isProne() == true end)
    if prone then return "Player is on the ground" end

    local moving = false
    pcall(function()
        moving = owner:isPlayerMoving() == true
        if not moving then moving = owner:pressedMovement(false) == true end
    end)
    if moving then return "Player is moving" end

    return nil
end

local function playerBusy(owner)
    if owner == nil then return true end
    local busy = false
    if hasMethod(owner, "isPerformingAnAction") then
        pcall(function() busy = owner:isPerformingAnAction() == true end)
    end
    if not busy then
        pcall(function() busy = owner:getVariableBoolean("IsPerformingAnAction") == true end)
    end
    if not busy and ISTimedActionQueue ~= nil and type(ISTimedActionQueue.isPlayerDoingAction) == "function" then
        pcall(function() busy = ISTimedActionQueue.isPlayerDoingAction(owner) == true end)
    end
    if not busy and hasMethod(owner, "getCurrentActionContextStateName") then
        local st = nil
        pcall(function() st = owner:getCurrentActionContextStateName() end)
        if st ~= nil and st ~= "idle" and st ~= "emote" then busy = true end
    end
    return busy
end

-- Ticks since the last look, so a slow computer turns and moves them as fast as a quick one.
function BridgeAnim.sincePrep()
    return math.max(1, math.min(10, BridgeTask.hugPrepTicks or 1))
end

local TURN_FLAGS = { "isTurning", "isTurning90", "isTurningAround" }

-- True once the character stands exactly where it looks. The engine gives up a few degrees short, and hands that
-- should meet would miss each other, so the rest is turned here.
local function turned(character, slot, ticks)
    local st = BridgeTask[slot]
    if st == nil then
        st = {}
        BridgeTask[slot] = st
    end
    for _, name in ipairs(TURN_FLAGS) do
        local on = false
        if hasMethod(character, name) then pcall(function() on = character[name](character) == true end) end
        if on then
            st.at = nil
            return false
        end
    end
    local angle, want = nil, nil
    pcall(function()
        local f = character:getForwardDirection()
        want = math.deg(math.atan2(f:getY(), f:getX()))
        angle = tonumber(character:getAnimAngle())
    end)
    if angle == nil or want == nil then return true end
    local off = want - angle
    while off > 180 do off = off - 360 end
    while off < -180 do off = off + 360 end
    if math.abs(off) > 1 then
        st.at = nil
        if st.angle ~= nil and st.mine ~= true and math.abs(angle - st.angle) > 0.3 then st.movedAt = Bridge.time end
        st.angle = angle
        if Bridge.time - (st.movedAt or BridgeTask.hugArmedAt or 0) >= BridgeAnim.TURN_WAIT then
            st.mine = true
            local step = BridgeAnim.TURN_STEP * ticks
            local to = math.rad(angle + math.max(-step, math.min(step, off)))
            pcall(function() character:setTargetAndCurrentDirection(math.cos(to), math.sin(to)) end)
        end
        return false
    end
    if st.at == nil then st.at = Bridge.time end
    return Bridge.time - st.at >= BridgeAnim.TURN_TICKS
end

local function bothTurned(body, owner)
    local ticks = BridgeAnim.sincePrep()
    local his, hers = turned(owner, "hugHisTurn", ticks), turned(body, "hugHerTurn", ticks)
    return his and hers
end

local function unit(x, y)
    local d = math.sqrt(x * x + y * y)
    if d < 0.01 then return nil end
    return x / d, y / d, d
end

-- For the poses that share one facing: she comes to his front, so he turns to her; from behind he stays as he is.
local function setFacing(body, owner, v)
    BridgeTask.hugFaceX, BridgeTask.hugFaceY = nil, nil
    if v.mode ~= "behind" and v.mode ~= "frontSame" then return end
    local fx, fy = nil, nil
    if v.mode == "frontSame" then
        pcall(function() fx, fy = unit(body:getX() - owner:getX(), body:getY() - owner:getY()) end)
    end
    if fx == nil then
        pcall(function()
            local f = owner:getForwardDirection()
            fx, fy = unit(f:getX(), f:getY())
        end)
    end
    BridgeTask.hugFaceX, BridgeTask.hugFaceY = fx or 0, fy or 1
end

-- Where she has to stand; nil and the reason when there is no room.
local function spotFor(body, owner, v)
    local px, py, pz = owner:getX(), owner:getY(), math.floor(owner:getZ())
    local gap = v.gap or BridgeAnim.GAP
    local dx, dy = BridgeTask.hugFaceX, BridgeTask.hugFaceY
    if v.mode == "behind" then
        dx, dy = -(dx or 0), -(dy or 1)
    elseif dx == nil or dy == nil then
        dx, dy = unit(body:getX() - px, body:getY() - py)
        if dx == nil then
            local f = owner:getForwardDirection()
            dx, dy = unit(f:getX(), f:getY())
        end
        dx, dy = dx or 0, dy or 1
    end
    local tx, ty = px + dx * gap, py + dy * gap

    local sq = getCell():getGridSquare(math.floor(tx), math.floor(ty), pz)
    if sq == nil then return nil, "no square" end
    if sq:isSolid() == true or sq:isSolidTrans() == true then return nil, "solid" end
    local cur = owner:getCurrentSquare()
    if cur ~= nil and cur ~= sq and cur:isBlockedTo(sq) == true then return nil, "blocked" end
    return tx, ty
end

local function faceBoth(body, owner, v)
    local px, py = owner:getX(), owner:getY()
    local fx, fy = BridgeTask.hugFaceX, BridgeTask.hugFaceY
    if fx ~= nil and fy ~= nil then
        faceAt(body, body:getX() + fx * 2, body:getY() + fy * 2)
        pcall(function() owner:setForwardDirection(fx, fy) end)
    else
        faceAt(body, px, py)
        faceAt(owner, body:getX(), body:getY())
    end
end

-- A way round him when he stands between her and the spot behind his back.
local function wayRound(bx, by, tx, ty, px, py)
    local ux, uy, d = unit(tx - bx, ty - by)
    if ux == nil then return tx, ty end
    local along = (px - bx) * ux + (py - by) * uy
    if along <= 0 or along >= d then return tx, ty end
    local side = (px - bx) * uy - (py - by) * ux
    if math.abs(side) >= BridgeAnim.WALK_AROUND * 0.7 then return tx, ty end
    local s = side >= 0 and -1 or 1
    return px + uy * s * BridgeAnim.WALK_AROUND, py - ux * s * BridgeAnim.WALK_AROUND
end

-- A chair or a table corner between them: she goes along one side first, then along the other.
local function roundCorner(body, gx, gy)
    local bx, by, bz = body:getX(), body:getY(), body:getZ()
    if BridgeMove.lineClear(body, gx, gy, bz) then return gx, gy end
    local best, bestX, bestY = nil, gx, gy
    for _, c in ipairs({ { math.floor(bx) + 0.5, math.floor(gy) + 0.5 }, { math.floor(gx) + 0.5, math.floor(by) + 0.5 } }) do
        local sq = getCell():getGridSquare(math.floor(c[1]), math.floor(c[2]), math.floor(bz))
        if sq ~= nil and sq:isFree(false) and BridgeMove.lineClear(body, c[1], c[2], bz) then
            local _, _, d = unit(c[1] - bx, c[2] - by)
            if d ~= nil and d > BridgeAnim.WALK_NEAR and (best == nil or d < best) then best, bestX, bestY = d, c[1], c[2] end
        end
    end
    return bestX, bestY
end

-- She walks the last steps up to him. True while she is on the way.
local function walkUp(body, owner, v)
    if BridgeTask.hugWalked then return false end
    if BridgeTask.hugWalkAt == nil then
        BridgeTask.hugWalkAt = Bridge.time
        BridgeTask.hugWalkBest = nil
        setFacing(body, owner, v)
    end
    local going = false
    pcall(function()
        local tx, ty = spotFor(body, owner, v)
        if tx == nil then return end
        local bx, by, px, py = body:getX(), body:getY(), owner:getX(), owner:getY()
        local _, _, left = unit(tx - bx, ty - by)
        if left == nil or left <= BridgeAnim.WALK_NEAR then return end
        local gx, gy = wayRound(bx, by, tx, ty, px, py)
        gx, gy = roundCorner(body, gx, gy)
        local round = gx ~= tx or gy ~= ty
        if round or BridgeTask.hugWalkBest == nil or left < BridgeTask.hugWalkBest - 0.01 then
            BridgeTask.hugWalkBest = left
            BridgeTask.hugWalkGain = Bridge.time
        end
        if Bridge.time - BridgeTask.hugWalkAt > BridgeAnim.WALK_MAX then return end
        if Bridge.time - BridgeTask.hugWalkGain > BridgeAnim.WALK_STUCK then return end
        if BridgeTask.hugFaceX ~= nil then
            owner:setForwardDirection(BridgeTask.hugFaceX, BridgeTask.hugFaceY)
        else
            faceAt(owner, bx, by)
        end
        going = BridgeMove.goStraight(body, gx, gy, body:getZ(), false, nil, false, true) == true
    end)
    if not going then
        BridgeTask.hugWalked = true
        BridgeAnim.log("walk up took %s ticks", tostring(Bridge.time - BridgeTask.hugWalkAt))
    end
    return going
end

local function placeCompanion(body, owner, v)
    if body == nil or owner == nil then return false end
    local ok, tx, ty = pcall(spotFor, body, owner, v)
    if not ok or tx == nil then
        BridgeAnim.log("place fail mode=%s reason=%s", tostring(v.mode), tostring(ok and ty or tx))
        return false
    end
    BridgeTask.hugSpotX, BridgeTask.hugSpotY = tx, ty
    faceBoth(body, owner, v)
    return true
end

-- The last centimetres while they turn: she drifts onto the spot. Too far for that, she is put there.
local function settleAt(body, x, y)
    local bx, by = body:getX(), body:getY()
    local ux, uy, d = unit(x - bx, y - by)
    local step = BridgeAnim.SETTLE_STEP * BridgeAnim.sincePrep()
    if BridgeTask.hugAt == nil and ux ~= nil and d > step and d <= BridgeAnim.SETTLE_MAX then
        x, y = bx + ux * step, by + uy * step
    end
    body:setX(x)
    body:setY(y)
    body:setLastX(x)
    body:setLastY(y)
    body:setNextX(x)
    body:setNextY(y)
end

local function holdPose(body, owner, v)
    if body == nil then return end
    if BridgeTask.hugSpotX ~= nil and BridgeTask.hugSpotY ~= nil then
        pcall(settleAt, body, BridgeTask.hugSpotX, BridgeTask.hugSpotY)
    end
    if owner ~= nil and v ~= nil and v.pinPlayer and BridgeTask.hugPlayerX ~= nil and BridgeTask.hugPlayerY ~= nil then
        pcall(function()
            owner:setX(BridgeTask.hugPlayerX)
            owner:setY(BridgeTask.hugPlayerY)
            owner:setLastX(BridgeTask.hugPlayerX)
            owner:setLastY(BridgeTask.hugPlayerY)
            owner:setNextX(BridgeTask.hugPlayerX)
            owner:setNextY(BridgeTask.hugPlayerY)
        end)
    end
    local mode = v ~= nil and v.mode or "front"
    if mode == "behind" or mode == "frontSame" then
        local fx, fy = BridgeTask.hugFaceX, BridgeTask.hugFaceY
        if fx == nil or fy == nil then fx, fy = 0, 1 end
        pcall(function() body:setForwardDirection(fx, fy) end)
        if owner ~= nil then pcall(function() owner:setForwardDirection(fx, fy) end) end
    elseif owner ~= nil then
        local px, py = 0, 0
        pcall(function() px, py = owner:getX(), owner:getY() end)
        faceAt(body, px, py)
    end
end

function BridgeAnim.reason(solo)
    if Bridge == nil or not Bridge.alive() or Bridge.body == nil then return "Companion not present" end
    if Bridge.kind ~= "zombie" then return "Unsupported companion body" end
    if BridgeTask == nil or BridgeTask.kinds == nil or BridgeTask.kinds.anim == nil then return "Anim task not loaded" end
    if BridgeTask.ENABLED ~= 1 then return "Companion tasks are disabled" end
    if Bridge.drivable ~= nil and not Bridge.drivable() then return "Companion not drivable" end
    if BridgeTask.active then return "Companion is busy" end
    local body = Bridge.body
    local seated, lying = false, false
    pcall(function() seated = BridgeTask.isSitting(body) == true end)
    pcall(function() lying = BridgeTask.isLying(body) == true end)
    if seated or lying then return "Companion is seated or lying down" end
    local inCar = false
    pcall(function() inCar = BridgeCar ~= nil and BridgeCar.holdsBody() == true end)
    pcall(function() inCar = inCar or body:getVehicle() ~= nil end)
    if inCar then return "Companion is in a vehicle" end
    local busy = false
    pcall(function() busy = BridgeHeal ~= nil and BridgeHeal.active == true end)
    pcall(function() busy = busy or (BridgeWash ~= nil and BridgeWash.busy ~= nil and BridgeWash.busy()) end)
    pcall(function() busy = busy or (BridgeFight ~= nil and (BridgeFight.target ~= nil or BridgeFight.state ~= "idle")) end)
    if busy then return "Companion is busy" end
    if solo ~= true then
        local ready = playerReady(body)
        if ready ~= nil then return ready end
    end
    return nil
end

function BridgeAnim.play(action)
    local why = BridgeAnim.reason()
    if why ~= nil then return false, why end
    local id = BridgeAnim.SHIP[action] or action
    local variant = BridgeAnim.resolve(id)
    BridgeAnim.current = variant
    BridgeTask.hugVariant = variant
    local res = BridgeTask.start("anim", {})
    if res ~= "started" then
        BridgeTask.hugVariant = nil
        return false, res
    end
    return true
end

BridgeAnim.PLUSHIE_ACTIVE = nil

function BridgeAnim.plushieModActive()
    local cached = BridgeAnim.PLUSHIE_ACTIVE
    if cached ~= nil then return cached end
    if getActivatedMods == nil then return false end
    local ok, active = pcall(function()
        local mods = getActivatedMods()
        if mods == nil then return nil end
        return mods:contains("HugThePlushie") or mods:contains("\\HugThePlushie")
    end)
    if not ok or active == nil then return false end
    BridgeAnim.PLUSHIE_ACTIVE = active == true
    return BridgeAnim.PLUSHIE_ACTIVE
end

function BridgeAnim.plushieClip(item)
    if item == nil then return nil end
    if not BridgeAnim.plushieModActive() then return nil end
    local api = HugThePlushie_PlushieHugAnims
    if type(api) ~= "table" or type(api.get) ~= "function" then return nil end
    local clip = nil
    pcall(function() clip = api.get(item) end)
    if type(clip) ~= "string" or clip == "" then return nil end
    return clip
end

function BridgeAnim.plushieVariant(clip)
    local id = "plushie_" .. tostring(clip)
    local v = BridgeAnim.VARIANTS[id]
    if v == nil then
        v = { label = "Hug", bump = "NA" .. tostring(clip), solo = true, loopUntilStop = true,
            mode = "solo", ms = 3900, gap = 0 }
        BridgeAnim.VARIANTS[id] = v
    end
    return v
end

function BridgeAnim.plushieReason(item)
    if BridgeAnim.plushieClip(item) == nil then return "Not a plushie" end
    return BridgeAnim.reason(true)
end

function BridgeAnim.playPlushie(item)
    local clip = BridgeAnim.plushieClip(item)
    if clip == nil then return false, "Not a plushie" end
    local why = BridgeAnim.reason(true)
    if why ~= nil then return false, why end
    BridgeAnim.plushieVariant(clip)
    BridgeTask.hugVariant = "plushie_" .. clip
    BridgeTask.hugPlushieItem = item
    local res = BridgeTask.start("anim", {})
    if res ~= "started" then
        BridgeTask.hugVariant = nil
        BridgeTask.hugPlushieItem = nil
        return false, res
    end
    return true
end

function BridgeAnim.stopPlushie()
    if BridgeTask ~= nil and BridgeTask.active == true and BridgeTask.kind == "anim"
            and BridgeTask.hugSolo == true then
        BridgeTask.cancel("plushie menu")
    end
end

function BridgeAnim.plushieMenu(rin, b, player, list)
    if rin == nil or b == nil or type(list) ~= "table" or #list ~= 1 then return end
    local item = list[1]
    local clip = BridgeAnim.plushieClip(item)
    if clip == nil then return end
    local function label(key)
        local text = key
        pcall(function()
            if BridgeData ~= nil and type(BridgeData.text) == "function" then text = BridgeData.text(key) end
        end)
        if type(text) ~= "string" or text == "" or text == key then
            pcall(function() text = getText("IGUI_NotAlone_" .. key) end)
        end
        return text
    end
    if BridgeTask ~= nil and BridgeTask.active == true and BridgeTask.kind == "anim"
            and BridgeTask.hugSolo == true and BridgeTask.hugPlushieItem == item then
        rin:addOption(label("MenuStopHugPlushie"), b, BridgeAnim.stopPlushie)
        return
    end
    local opt = rin:addOption(label("MenuHugPlushie"), item, BridgeAnim.playPlushie)
    local why = BridgeAnim.plushieReason(item)
    if why ~= nil then
        opt.notAvailable = true
        BridgeAnim.tip(opt, why)
    end
end

function BridgeAnim.test(name)
    local requested = name
    name = BridgeAnim.resolve(name)
    BridgeAnim.log("roll %s -> %s", tostring(requested), tostring(name))
    local why = BridgeAnim.reason()
    if why ~= nil then
        print("[BridgeAnim] cannot test " .. tostring(name) .. ": " .. tostring(why))
        return
    end
    local res = BridgeTask.start("anim", {})
    print("[BridgeAnim] " .. tostring(name) .. " result: " .. tostring(res))
end

local function loopKeepAlive(body, v)
    local waited = Bridge.time - (BridgeTask.hugAt or 0)
    local bt, asn = "", ""
    local fin = false
    pcall(function() bt = tostring(body:getBumpType()) end)
    pcall(function() asn = tostring(body:getActionStateName()) end)
    pcall(function() fin = body:getVariableBoolean("BumpAnimFinished") == true end)
    if not BridgeTask.hugLoopLogged and waited >= v.ms then
        BridgeTask.hugLoopLogged = true
        BridgeAnim.log("loop boundary bumpType=%s asn=%s finished=%s", bt, asn, tostring(fin))
    end
    if waited > 30 and Bridge.time >= (BridgeTask.hugNextBumpAt or 0) then
        if bt ~= v.bump or asn ~= "bumped" or fin then
            pcall(function() body:setVariable("BumpAnimFinished", false) end)
            pcall(function() body:setBumpType(v.bump) end)
            BridgeTask.hugNextBumpAt = Bridge.time + 30
            BridgeAnim.log("loop restart bump=%s was=%s asn=%s finished=%s", v.bump, bt, asn, tostring(fin))
        end
    end
end

local function soloHugUpdate(body, v)
    if body == nil then return BridgeTask.cancel("hug target") end
    if BridgeTask.hugAt == nil then
        local item = BridgeTask.hugPlushieItem
        if item == nil then return BridgeTask.cancel("hug plushie") end
        local main, sec = nil, nil
        pcall(function()
            main = body:getPrimaryHandItem()
            sec = body:getSecondaryHandItem()
        end)
        BridgeTask.hugHandMain = main
        BridgeTask.hugHandSec = sec
        if BridgeWeapon ~= nil and BridgeWeapon.isOut(body) then
            pcall(function() BridgeWeapon.putAway(body) end)
        end
        BridgeTask.hugStowed = true
        BridgeTask.hugSolo = true
        local prop = nil
        pcall(function() prop = BridgeTask.holdModelProp(body, item) end)
        BridgeTask.hugProp = prop
        pcall(function() body:setVariable("BumpAnimFinished", false) end)
        pcall(function() body:setBumpType(v.bump) end)
        BridgeTask.hugAt = Bridge.time
        BridgeTask.info = "hug: playing " .. tostring(v.bump)
        BridgeAnim.log("solo start bump=%s prop=%s", tostring(v.bump), tostring(prop ~= nil))
        local idx = ZombRand(3) + 1
        pcall(function() Bridge.speak("HugPlushie" .. tostring(idx)) end)
        return true
    end
    loopKeepAlive(body, v)
    return true
end

local function registerAnimTask()
    if BridgeTask == nil or BridgeTask.kinds == nil then return end

    BridgeTask.kinds.anim = {
        noTargets = true,
        restoreMode = true,
        dangerRadius = 3.0,
    }

    function BridgeTask.kinds.anim.available(body)
        local solo = false
        if BridgeTask ~= nil and BridgeTask.hugVariant ~= nil then
            local v = BridgeAnim.VARIANTS[BridgeTask.hugVariant]
            solo = v ~= nil and v.solo == true
        end
        return BridgeAnim.reason(solo) == nil
    end

    function BridgeTask.kinds.anim.missing(body)
        return nil
    end

    local function cancelHug(why)
        BridgeTask.hugEndReason = tostring(why)
        BridgeAnim.log("cancel %s", tostring(why))
        return BridgeTask.cancel(why)
    end

    local function finishHug(why)
        BridgeTask.hugEndReason = tostring(why)
        BridgeAnim.log("finish %s", tostring(why))
        if BridgeTask.hugSolo == true and BridgeTask.hugAt ~= nil then
            pcall(function() Bridge.speak("HugPlushieEnd") end)
        end
        return BridgeTask.finish()
    end

    function BridgeTask.kinds.anim.update(body)
        if BridgeTask.hugVariant == nil then BridgeTask.hugVariant = BridgeAnim.current or "hugYou" end
        local v = BridgeAnim.taskConfig()
        if v.solo == true then return soloHugUpdate(body, v) end
        if BridgeTask.hugAt == nil then
            local owner = BridgeData.owner()
            if owner == nil or body == nil then return cancelHug("hug target") end

            if not BridgeTask.hugArmed then
                local why = playerReady(body)
                if why ~= nil then return cancelHug("hug " .. why) end

                if BridgeTask.hugPlayerSolid == nil then
                    local playerSolid, bodySolid = true, true
                    pcall(function() playerSolid = owner:isSolid() end)
                    pcall(function() bodySolid = body:isSolid() end)
                    BridgeTask.hugPlayerSolid = playerSolid
                    BridgeTask.hugBodySolid = bodySolid
                    pcall(function() owner:setSolid(false) end)
                    pcall(function() body:setSolid(false) end)
                    BridgeTask.hugBodyCollidable = nil
                    pcall(function() BridgeTask.hugBodyCollidable = body:isCollidable() end)
                    pcall(function() body:setCollidable(false) end)
                end
                if walkUp(body, owner, v) then return true end

                if BridgeMove ~= nil and BridgeMove.stopPath ~= nil then
                    pcall(function() BridgeMove.stopPath(body) end)
                end
                pcall(function()
                    body:setVariable("bPathfind", false)
                    body:setVariable("bMoving", false)
                    body:setMoving(false)
                end)

                local asn = ""
                pcall(function() asn = tostring(body:getActionStateName()) end)
                if asn == "walktoward" or asn == "pathfind" or asn == "turnalerted" or asn == "lunge" then
                    BridgeTask.hugWait = (BridgeTask.hugWait or 0) + 1
                    if BridgeTask.hugWait > BridgeAnim.PREP_MAX then return cancelHug("hug busy") end
                    return true
                end
                BridgeTask.hugWait = nil

                if not placeCompanion(body, owner, v) then return cancelHug("hug no room") end
                BridgeTask.hugPlayerX = nil
                BridgeTask.hugPlayerY = nil
                if v.pinPlayer then
                    BridgeTask.hugPlayerX = owner:getX()
                    BridgeTask.hugPlayerY = owner:getY()
                end
                BridgeTask.hugPlayerHandMain = nil
                BridgeTask.hugPlayerHandSec = nil
                pcall(function()
                    BridgeTask.hugPlayerHandMain = owner:getPrimaryHandItem()
                    BridgeTask.hugPlayerHandSec = owner:getSecondaryHandItem()
                    owner:setPrimaryHandItem(nil)
                    owner:setSecondaryHandItem(nil)
                    owner:resetEquippedHandsModels()
                end)

                BridgeTask.hugStowed = false
                BridgeTask.hugHandMain = nil
                BridgeTask.hugHandSec = nil

                if BridgeWeapon ~= nil and BridgeWeapon.isOut(body) then
                    BridgeTask.hugHandMain = body:getPrimaryHandItem()
                    BridgeTask.hugHandSec = body:getSecondaryHandItem()
                    pcall(function() BridgeWeapon.putAway(body) end)
                    BridgeTask.hugStowed = true
                end

                BridgeAnim.dump("arm", body, v)
                BridgeTask.hugArmed = true
                BridgeTask.hugHisTurn = nil
                BridgeTask.hugHerTurn = nil
                BridgeTask.hugReadyAt = nil
                BridgeTask.hugArmedAt = Bridge.time
                BridgeTask.hugRetries = 0
                BridgeTask.info = "hug: ready"
                return true
            end

            local why = playerReady(body, true)
            if why ~= nil then return cancelHug("hug " .. why) end

            BridgeTask.hugPrepTicks = Bridge.time - (BridgeTask.hugPrepAt or Bridge.time)
            BridgeTask.hugPrepAt = Bridge.time
            holdPose(body, owner, v)

            local armed = Bridge.time - (BridgeTask.hugArmedAt or 0)
            if armed < BridgeAnim.TURN_MAX and not bothTurned(body, owner) then return true end
            if BridgeTask.hugReadyAt == nil then BridgeTask.hugReadyAt = Bridge.time end
            local waited = Bridge.time - BridgeTask.hugReadyAt
            if waited > BridgeAnim.PREP_MAX then return cancelHug("hug busy") end
            if armed >= BridgeAnim.PREP_TICKS and not playerBusy(owner) then
                BridgeAnim.dump("go", body, v)
                pcall(function() body:setVariable("BumpAnimFinished", false) end)
                pcall(function() body:setBumpType(v.bump) end)
                pcall(function() owner:playEmote(v.emote) end)
                pcall(function() if Bridge.lookShare ~= nil then Bridge.lookShare(body) end end)

                BridgeTask.hugPlaced = true
                BridgeTask.hugPlayerEmote = v.emote
                BridgeTask.hugAt = Bridge.time
                BridgeTask.hugEndAt = Bridge.time + math.floor((v.ms / 1000) * BridgeAnim.TICKS_PER_SEC) + BridgeAnim.END_BUFFER
                BridgeTask.hugRetryAt = Bridge.time + BridgeAnim.RETRY_TICKS
                BridgeTask.hugSettleAt = Bridge.time + 30
                BridgeTask.hugSettleLogged = false

                BridgeTask.info = "hug: playing " .. v.bump
                print("[BridgeAnim] playing " .. v.bump)
            end
            return true
        end

        local owner = BridgeData.owner()
        if owner == nil then return finishHug("no owner") end

        holdPose(body, owner, v)

        local moving, dead = false, false
        pcall(function()
            moving = owner:pressedMovement(false) == true
            dead = owner:isDead() == true
        end)
        if moving then return finishHug("player moved") end
        if dead then return finishHug("player dead") end

        if not BridgeTask.hugSettleLogged and BridgeTask.hugSettleAt ~= nil and Bridge.time >= BridgeTask.hugSettleAt then
            BridgeTask.hugSettleLogged = true
            BridgeAnim.dump("settle", body, v)
        end

        if BridgeTask.hugRetryAt ~= nil and Bridge.time >= BridgeTask.hugRetryAt then
            local busy = playerBusy(owner)
            local playing = false
            pcall(function()
                playing = owner:getVariableBoolean("EmotePlaying") == true
                    and owner:getVariableString("emote") == v.emote
            end)
            local retries = BridgeTask.hugRetries or 0
            if (not playing or busy) and retries < BridgeAnim.RETRY_MAX then
                if busy then
                    BridgeTask.hugRetryAt = Bridge.time + 6
                else
                    BridgeTask.hugRetries = retries + 1
                    pcall(function() owner:playEmote(v.emote) end)
                    BridgeTask.hugRetryAt = Bridge.time + BridgeAnim.RETRY_TICKS
                end
            else
                BridgeTask.hugRetryAt = nil
            end
        end

        if v.loopUntilStop == true then
            loopKeepAlive(body, v)
        end

        local finished = false
        pcall(function() finished = body:getVariableBoolean("BumpAnimFinished") == true end)
        if v.loopUntilStop ~= true then
            if finished then return finishHug("anim end") end

            if Bridge.time >= (BridgeTask.hugEndAt or 0) then
                return finishHug("timer")
            end
        end
        return true
    end

    function BridgeTask.kinds.anim.leave(body)
        local owner = BridgeData.owner()
        local v = BridgeAnim.taskConfig()
        BridgeAnim.log("end reason=%s elapsed=%s", tostring(BridgeTask.hugEndReason or "?"),
            tostring(BridgeTask.hugAt ~= nil and (Bridge.time - BridgeTask.hugAt) or 0))
        BridgeAnim.dump("end", body, v)
        if BridgeTask.hugSolo ~= true and owner ~= nil then
            local dead = false
            pcall(function() dead = owner:isDead() == true end)
            if not dead then
                local emote = nil
                pcall(function() emote = owner:getVariableString("emote") end)
                if emote == v.emote then
                    pcall(function() owner:setVariable("EmotePlaying", false) end)
                end
            end

            if BridgeTask.hugPlayerSolid ~= nil then
                pcall(function() owner:setSolid(BridgeTask.hugPlayerSolid) end)
            end

            local inv = nil
            pcall(function() inv = owner:getInventory() end)
            local function holds(item)
                if item == nil or inv == nil then return false end
                local yes = false
                pcall(function() yes = inv:contains(item) == true end)
                return yes
            end

            local main = BridgeTask.hugPlayerHandMain
            if main ~= nil and holds(main) then
                local cur = nil
                pcall(function() cur = owner:getPrimaryHandItem() end)
                if cur == nil then pcall(function() owner:setPrimaryHandItem(main) end) end
            end

            local sec = BridgeTask.hugPlayerHandSec
            if sec ~= nil and holds(sec) then
                local cur = nil
                pcall(function() cur = owner:getSecondaryHandItem() end)
                if cur == nil then pcall(function() owner:setSecondaryHandItem(sec) end) end
            end

            pcall(function() owner:resetEquippedHandsModels() end)
        end

        if body ~= nil then
            if BridgeTask.hugBodySolid ~= nil then
                pcall(function() body:setSolid(BridgeTask.hugBodySolid) end)
            end
            if BridgeTask.hugBodyCollidable ~= nil then
                pcall(function() body:setCollidable(BridgeTask.hugBodyCollidable) end)
            end
            pcall(function() BridgeMove.releaseBump(body) end)
            local prop = BridgeTask.hugProp
            if prop ~= nil then
                local cur = nil
                pcall(function() cur = body:getSecondaryHandItem() end)
                if cur == prop then pcall(function() body:setSecondaryHandItem(nil) end) end
            end
            BridgeTask.hugProp = nil
            if BridgeTask.hugStowed then
                local main, sec = BridgeTask.hugHandMain, BridgeTask.hugHandSec
                if main ~= nil then pcall(function() body:setPrimaryHandItem(main) end) end
                if sec ~= nil then pcall(function() body:setSecondaryHandItem(sec) end) end
                pcall(function() body:resetModelNextFrame() end)
            end
        end

        BridgeTask.hugAt = nil
        BridgeTask.hugEndAt = nil
        BridgeTask.hugStowed = nil
        BridgeTask.hugHandMain = nil
        BridgeTask.hugHandSec = nil
        BridgeTask.hugPlayerHandMain = nil
        BridgeTask.hugPlayerHandSec = nil
        BridgeTask.hugPlayerSolid = nil
        BridgeTask.hugBodySolid = nil
        BridgeTask.hugBodyCollidable = nil
        BridgeTask.hugPlayerEmote = nil
        BridgeTask.hugPlaced = nil
        BridgeTask.hugWait = nil
        BridgeTask.hugSpotX = nil
        BridgeTask.hugSpotY = nil
        BridgeTask.hugArmed = nil
        BridgeTask.hugArmedAt = nil
        BridgeTask.hugHisTurn = nil
        BridgeTask.hugHerTurn = nil
        BridgeTask.hugReadyAt = nil
        BridgeTask.hugPrepTicks = nil
        BridgeTask.hugPrepAt = nil
        BridgeTask.hugWalkAt = nil
        BridgeTask.hugWalked = nil
        BridgeTask.hugWalkBest = nil
        BridgeTask.hugWalkGain = nil
        BridgeTask.hugRetries = nil
        BridgeTask.hugRetryAt = nil
        BridgeTask.hugVariant = nil
        BridgeTask.hugSettleAt = nil
        BridgeTask.hugSettleLogged = nil
        BridgeTask.hugEndReason = nil
        BridgeTask.hugFaceX = nil
        BridgeTask.hugFaceY = nil
        BridgeTask.hugPlayerX = nil
        BridgeTask.hugPlayerY = nil
        BridgeTask.hugNextBumpAt = nil
        BridgeTask.hugLoopLogged = nil
        BridgeTask.hugSolo = nil
        BridgeTask.hugPlushieItem = nil
        BridgeTask.hugProp = nil
    end
end

local function install()
    if BridgeTask == nil then return end
    if BridgeAnim.taskRegistered then return end
    BridgeAnim.taskRegistered = true
    registerAnimTask()
end

Events.OnGameStart.Add(install)

