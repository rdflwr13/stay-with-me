BridgeMelee = BridgeMelee or {}
BridgeMelee.blacklist = BridgeMelee.blacklist or setmetatable({}, { __mode = "k" })

local FLEE = {}
FLEE.ON              = true
FLEE.SECTOR_R        = 2.2
FLEE.GUN_SECTOR_R    = 3.2
FLEE.GUN_CROWD_R     = 5.0
FLEE.GUN_ENTER_SECTORS = 5
FLEE.ENTER_SECTORS   = 5
FLEE.ENTER_PRESS     = 3
FLEE.EXIT_SECTORS    = 3
FLEE.EXIT_NEAR       = 3
FLEE.CLEAR_TICKS     = 22
FLEE.LOCKOUT         = 60
FLEE.LEASH_MULT      = 1.5
FLEE.BURST_MIN       = 2.0
FLEE.BURST_MAX       = 4.0
FLEE.REPLAN          = 20
FLEE.STUCK           = 30
FLEE.MAX_FAILS       = 3
BridgeMelee.FLEE = FLEE

local ANIMAL_COMBAT_OPTS = { tag = "combat" }
local RETREAT_PROBES = { 0.9, 0.7, 0.5 }
local RETREAT_ANGLES = { 0, 45, -45, 90, -90 }
local CARDINAL_DIRS = { { 1, 0 }, { -1, 0 }, { 0, 1 }, { 0, -1 } }
local ROUTE_EXIT_RADII = { 1.4, 2.1, 3.0, 4.0 }
local ROUTE_EXIT_INDOOR_EXTRA = 5.0
local ROUTE_FRONT_RANGE = 3.8
local ROUTE_FRONT_DOT = 0.5
local FENCE_CROWD_RANGE = 6.0
local FENCE_CROWD_MIN = 3
local STAIR_SCAN_R = 4
local STAIR_ENTRY_MAX = 1.8
local STAIR_ENEMY_CLEAR = 1.6
local STAIR_TOP_HOLD = 300
local STAIR_COOLDOWN = 900
local STAIR_FIGHT_TICKS = 30
local STAIR_BOTTOM_WINDOW = 240
local STAIR_BOTTOM_RADIUS = 3.0
local STAIR_BOTTOM_SAFE_R = 0.9
local approachInfoD, approachInfoHp, approachInfoSt, approachInfoLast = nil, nil, nil, nil

local function memoGetFor(ns, obj, sub, build, opts)
    local memo = BridgeMemo
    if memo ~= nil and type(memo.getFor) == "function" then return memo.getFor(ns, obj, sub, build, opts) end
    return build()
end

local MEMO_STATIC = { ageKind = "meleeStatic", cellBound = true, max = 64 }
local MEMO_TICK = { ttl = 1, cellBound = true, max = 128 }

local function clearMeleeMemo()
    local memo = BridgeMemo
    if memo == nil or type(memo.invalidate) ~= "function" then return end
    memo.invalidate("melee.openings")
    memo.invalidate("melee.kitchen")
    memo.invalidate("melee.stairNear")
    memo.invalidate("melee.stairStep")
    memo.invalidate("melee.routeExit")
    memo.invalidate("melee.pin")
    memo.invalidate("melee.vault")
    memo.invalidate("melee.fence")
    memo.invalidate("melee.valid")
end

local function goTowardTarget(body, t)
    BridgeMove.goToward(body, t:getX(), t:getY(), t:getZ(), true)
end

local function approachMove(body, t, walled)
    if BridgeMove.pathing then
        goTowardTarget(body, t)
        return
    end
    local okNear = BridgeMove.goStraight(body, t:getX(), t:getY(), t:getZ(), false, nil, false)
    if walled or not okNear then
        goTowardTarget(body, t)
    end
end

local HIT_VAR = "NotAloneHitNow"
local SHOVE_TRIGGER = 0.75
local STAND_ATTACK_REACH = 1.0
local CRAWLER_ATTACK_REACH = 1.3
local CRAWLER_DAMAGE_REACH = 1.5
local SAFE_GAP = 1.5
local ATTACK_RECOVER = 0
local APPROACH_MAX = 150
local BLACKLIST_TICKS = 900
local STUCK_TICKS = 60
local STUCK_MOVE = 0.4
local RETREAT_MIN = 0.4
local RETREAT_EXTRA = 0.15
local RETREAT_CAP = 1.0
local THREAT_PERSONAL = 1.5
local THREAT_ALERT = 2.6
local SHOVE_CROWD_RANGE = 1.3
local SWING_GAP_LOG = 2
local ATTACK_GAP = 0.1
local APPROACH_STOP = 0.35
local NEAR_MARGIN = 0.35

local M = {
    phase = "idle",
    reason = nil,
    engaged = false,
    suspendReason = nil,
    prevTick = nil,
    prevTX = nil,
    prevTY = nil,
    prevTarget = nil,
    threat = nil,
    swingWasBwd = false,
    swingStartX = nil,
    swingStartY = nil,
    approachStuck = 0,
    lastSwingNow = nil,
    hitAt = nil,
    cooldownLogAt = nil,
    gunShoveSwing = false,
    flee = false,
    fleeUntil = 0,
    fleeClearAt = nil,
    fleeNext = 0,
    fleeFails = 0,
    fleePathAt = nil,
    fleePathX = nil,
    fleePathY = nil,
    routeVia = nil,
    routeEscapes = 0,
    stairTop = nil,
    stairStep = nil,
    stairBottomAt = 0,
    stairBottomX = nil,
    stairBottomY = nil,
    stairBottomZ = 0,
    stairFightUntil = 0,
    stairFightN = 0,
    stairEntryLoggedKey = nil,
    stairCooldownUntil = 0,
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
        stepBump = nil,
        gunShoveSwing = false,
        flee = false,
        swingStartX = nil,
        swingStartY = nil,
        lastSwingAt = nil,
        approachStart = 0,
        approachX = nil,
        approachY = nil,
        approachStuck = 0,
        swingCrit = nil,
        swingCritChance = nil,
        swingCritMult = nil,
    },
}
BridgeMelee.s = M

function BridgeMelee.publishFacade(fields, clears)
    local P = M.pub
    if fields ~= nil then
        for k, v in pairs(fields) do P[k] = v end
    end
    if clears ~= nil then
        for i = 1, #clears do P[clears[i]] = nil end
    end
    if BridgeFight == nil then return end
    BridgeFight.state = P.state
    BridgeFight.target = P.target
    BridgeFight.info = P.info
    BridgeFight.targetInfo = P.targetInfo
    BridgeFight.swingLen = P.swingLen
    BridgeFight.gunShoveSwing = P.gunShoveSwing
    BridgeFight.flee = P.flee
    BridgeFight.lastSwingAt = P.lastSwingAt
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

local errLogSig = {}
local function logErrorOnce(where, err)
    local key = tostring(where)
    local sig = tostring(err)
    if errLogSig[key] == sig then return end
    errLogSig[key] = sig
    log("error " .. key .. ": " .. sig)
end

local function devTrace(channel, fields)
    if SWMDevTrace == nil then return end
    local ok, err = pcall(SWMDevTrace, channel, fields)
    if not ok then logErrorOnce("devTrace." .. tostring(channel), err) end
end

local function traceUnitId(z)
    if z == nil then return nil end
    local id = nil
    pcall(function() id = z:getID() end)
    return id
end

local stairDownRejSig = nil
local function stairDownReject(reason, info)
    info = info or {}
    local body = info.body
    local bx, by, bz = nil, nil, nil
    if body ~= nil then pcall(function() bx, by, bz = body:getX(), body:getY(), body:getZ() end) end
    local sig = table.concat({
        tostring(reason), tostring(info.key or ""),
        tostring(bx ~= nil and math.floor(bx * 2) / 2 or ""),
        tostring(by ~= nil and math.floor(by * 2) / 2 or ""),
        tostring(bz ~= nil and math.floor(bz * 10) / 10 or ""),
        tostring(info.goalX ~= nil and math.floor(info.goalX * 2) / 2 or ""),
        tostring(info.goalY ~= nil and math.floor(info.goalY * 2) / 2 or ""),
        tostring(info.awayDot ~= nil and math.floor(info.awayDot * 20) / 20 or ""),
        tostring(info.minFoe ~= nil and math.floor(info.minFoe * 2) / 2 or ""),
        tostring(info.pressN or ""), tostring(info.idx or ""),
    }, "|")
    if stairDownRejSig == sig then return end
    stairDownRejSig = sig
    log(string.format("stair down reject reason=%s body=%.2f,%.2f,z=%.2f bK=%s near=%s press=%s n=%s d=%s found=%s key=%s idx=%s goal=%s,%s away=%s oldD=%s newD=%s minFoe=%s threat=%s,%s cx=%s,cy=%s exitGoal=%s stairTop=%s stairStep=%s stairDown=%s scanLayer=%s sq=%s free=%s stairs=%s",
        tostring(reason), bx or -1, by or -1, bz or -1, tostring(info.bK),
        tostring(info.near), tostring(info.pressN), tostring(info.n), info.d ~= nil and string.format("%.2f", info.d) or "-",
        tostring(info.found), tostring(info.key), tostring(info.idx),
        info.goalX ~= nil and string.format("%.2f", info.goalX) or "-",
        info.goalY ~= nil and string.format("%.2f", info.goalY) or "-",
        info.awayDot ~= nil and string.format("%.3f", info.awayDot) or "-",
        info.oldD ~= nil and string.format("%.2f", info.oldD) or "-",
        info.newD ~= nil and string.format("%.2f", info.newD) or "-",
        info.minFoe ~= nil and string.format("%.2f", info.minFoe) or "-",
        info.threatX ~= nil and string.format("%.2f", info.threatX) or "-",
        info.threatY ~= nil and string.format("%.2f", info.threatY) or "-",
        info.cx ~= nil and string.format("%.2f", info.cx) or "-",
        info.cy ~= nil and string.format("%.2f", info.cy) or "-",
        tostring(info.exitGoal), tostring(info.stairTop), tostring(info.stairStep), tostring(info.stairDown),
        tostring(info.scanLayer), tostring(info.square), tostring(info.free), tostring(info.stairs)))
    if SWMDevTrace ~= nil then
        devTrace("melee.stair", {
            kind = "down_reject", reason = reason, body = traceUnitId(body),
            bodyX = bx, bodyY = by, bodyZ = bz, bK = info.bK, near = info.near,
            pressN = info.pressN, n = info.n, d = info.d, found = info.found,
            key = info.key, idx = info.idx, goalX = info.goalX, goalY = info.goalY,
            awayDot = info.awayDot, oldD = info.oldD, newD = info.newD, minFoe = info.minFoe,
            threatX = info.threatX, threatY = info.threatY, cx = info.cx, cy = info.cy,
            exitGoal = info.exitGoal, stairTop = info.stairTop, stairStep = info.stairStep,
            stairDown = info.stairDown, scanLayer = info.scanLayer, bodySquare = info.square,
            free = info.free, stairs = info.stairs, selection = info.selection,
        })
    end
end

local function stairDownFace(body, S, dnX, dnY)
    if body == nil or S == nil or S.enemies == nil then return nil end
    local bx, by = body:getX(), body:getY()
    local best, bestScore, bestX, bestY, bestId = nil, nil, nil, nil, nil
    local prevId = (M.stairStep ~= nil and M.stairStep.mode == "down") and M.stairStep.faceId or nil
    for i = 1, #S.enemies do
        local e = S.enemies[i]
        if e ~= nil and e.z ~= nil and e.danger == true and e.downed ~= true then
            local ex, ey = e.x, e.y
            if ex == nil or ey == nil then pcall(function() ex, ey = e.z:getX(), e.z:getY() end) end
            if type(ex) == "number" and type(ey) == "number" then
                local vx, vy = bx - ex, by - ey
                local vl = math.sqrt(vx * vx + vy * vy)
                if vl > 0.15 then
                    local dot = (vx * dnX + vy * dnY) / vl
                    local id = traceUnitId(e.z)
                    local keep = prevId ~= nil and id == prevId
                    local score = dot + (keep and 0.25 or 0) - math.min(vl, 6) * 0.02
                    if dot >= 0.2 and (bestScore == nil or score > bestScore) then
                        best, bestScore, bestX, bestY, bestId = e.z, score, ex, ey, id
                    end
                end
            end
        end
    end
    if best == nil then return nil end
    return bestX, bestY, best, bestId
end

local indoorDiag = {}
local function exteriorOpeningsFor(bld, z)
    if bld == nil or BridgeDoors == nil or type(BridgeDoors.exteriorOpenings) ~= "function" then return nil end
    local zf = math.floor(z or 0)
    return memoGetFor("melee.openings", bld, zf, function()
        local ok, opens = pcall(BridgeDoors.exteriorOpenings, bld, zf)
        if not ok then logErrorOnce("BridgeDoors.exteriorOpenings", opens) end
        return (ok and opens) or {}
    end, MEMO_STATIC)
end
function indoorDiag.roomName(sq)
    if sq == nil then return nil end
    local r = nil
    local okRoom, errRoom = pcall(function() r = sq:getRoom() end)
    if not okRoom then logErrorOnce("roomName.getRoom", errRoom) return nil end
    if r == nil then return nil end
    local n = nil
    local okName, errName = pcall(function() n = r:getName() end)
    if not okName then logErrorOnce("roomName.getName", errName) return nil end
    return n
end
function indoorDiag.ctx(body, red)
    local out = {}
    if body ~= nil then
        local bsq = nil
        pcall(function() bsq = body:getCurrentSquare() end)
        if bsq ~= nil then
            if BridgeDoors ~= nil and type(BridgeDoors.enclosureKey) == "function" then
                pcall(function() out.bK = BridgeDoors.enclosureKey(bsq) end)
            end
            if BridgeDoors ~= nil and type(BridgeDoors.buildingId) == "function" then
                pcall(function() out.bld = BridgeDoors.buildingId(bsq) end)
            end
            if BridgeDoors ~= nil and type(BridgeDoors.roomLabel) == "function" then
                pcall(function() out.room = BridgeDoors.roomLabel(bsq:getRoom()) end)
            end
            out.roomName = indoorDiag.roomName(bsq)
            out.cell = string.format("%d,%d", bsq:getX(), bsq:getY())
        end
    end
    if red ~= nil then
        local rsq = nil
        pcall(function() rsq = red:getCurrentSquare() end)
        if rsq ~= nil then
            if BridgeDoors ~= nil and type(BridgeDoors.enclosureKey) == "function" then
                pcall(function() out.redK = BridgeDoors.enclosureKey(rsq) end)
            end
            if BridgeDoors ~= nil and type(BridgeDoors.roomLabel) == "function" then
                pcall(function() out.redRoom = BridgeDoors.roomLabel(rsq:getRoom()) end)
            end
            out.redRoomName = indoorDiag.roomName(rsq)
            out.redCell = string.format("%d,%d", rsq:getX(), rsq:getY())
        end
    end
    return out
end

function indoorDiag.desc(d)
    if d == nil then return nil end
    local out = { key = d.key, kind = d.kind }
    local state = tostring(d.kind or "?")
    if d.inside ~= nil then
        out.inside = string.format("%d,%d", d.inside:getX(), d.inside:getY())
        if BridgeDoors ~= nil and type(BridgeDoors.roomLabel) == "function" then
            pcall(function() out.roomIn = BridgeDoors.roomLabel(d.inside:getRoom()) end)
        end
        out.roomInName = indoorDiag.roomName(d.inside)
    end
    if d.outside ~= nil then
        out.outside = string.format("%d,%d", d.outside:getX(), d.outside:getY())
        if BridgeDoors ~= nil and type(BridgeDoors.roomLabel) == "function" then
            pcall(function() out.roomOut = BridgeDoors.roomLabel(d.outside:getRoom()) end)
        end
        out.roomOutName = indoorDiag.roomName(d.outside)
    end
    if d.kind == "door" and d.obj ~= nil then
        local open, barricaded, obstructed = nil, nil, nil
        pcall(function() open = d.obj:IsOpen() == true end)
        pcall(function() barricaded = d.obj:isBarricaded() == true end)
        pcall(function() obstructed = d.obj:isObstructed() == true end)
        state = state .. (open and ":open" or ":closed")
        if barricaded then state = state .. ":barricaded" end
        if obstructed then state = state .. ":obstructed" end
        if BridgeDoors ~= nil and type(BridgeDoors.canOpen) == "function" then
            local can = false
            pcall(function() can = BridgeDoors.canOpen(d.obj, d.inside) == true end)
            if can then state = state .. ":canOpen" end
        end
    elseif d.kind == "window" and d.obj ~= nil then
        local climb = false
        if BridgeDoors ~= nil and type(BridgeDoors.isClimbable) == "function" then
            pcall(function() climb = BridgeDoors.isClimbable(d.obj) == true end)
        end
        if climb then state = state .. ":climbable" end
    end
    out.state = state
    return out
end

function indoorDiag.openings(bld, z)
    local list = {}
    local opens = exteriorOpeningsFor(bld, z)
    if opens == nil then return list end
    for i = 1, #opens do
        local d = indoorDiag.desc(opens[i])
        if d ~= nil then list[#list + 1] = d end
    end
    return list
end

function indoorDiag.pushCenter(S, t)
    local cx, cy, n = 0, 0, 0
    if S ~= nil and S.enemies ~= nil then
        for i = 1, #S.enemies do
            local e = S.enemies[i]
            if e ~= nil and e.z ~= nil and e.danger == true and e.downed ~= true then
                local ex, ey = e.x, e.y
                if ex == nil or ey == nil then
                    pcall(function() ex, ey = e.z:getX(), e.z:getY() end)
                end
                if type(ex) == "number" and type(ey) == "number" then
                    cx, cy, n = cx + ex, cy + ey, n + 1
                end
            end
        end
    end
    if n == 0 and t ~= nil then
        local tx, ty = nil, nil
        pcall(function() tx, ty = t:getX(), t:getY() end)
        if type(tx) == "number" and type(ty) == "number" then return tx, ty, 1 end
    end
    if n == 0 then return nil, nil, 0 end
    return cx / n, cy / n, n
end

function indoorDiag.findKitchen(building, z, tx, ty)
    if building == nil then return nil end
    local def = nil
    pcall(function() def = building:getDef() end)
    if def == nil then return nil end
    local x1, y1, x2, y2 = def:getX(), def:getY(), def:getX2(), def:getY2()
    if (x2 - x1 + 1) * (y2 - y1 + 1) > 3600 then return nil end
    local key = tostring(x1) .. "," .. tostring(y1) .. "," .. tostring(x2) .. "," .. tostring(y2) .. "|" .. tostring(z)
    local cell = getCell()
    if cell == nil then return nil end
    local function buildKitchen()
        local squares = {}
        local cx, cy, n = 0.5, 0.5, 0
        local label, rname = nil, nil
        for x = x1, x2 do
            for y = y1, y2 do
                local sq = cell:getGridSquare(x, y, z)
                if sq ~= nil then
                    local r = nil
                    pcall(function() r = sq:getRoom() end)
                    if r ~= nil then
                        local nm = indoorDiag.roomName(sq)
                        if nm ~= nil and string.find(string.lower(tostring(nm)), "kitchen", 1, true) then
                            if label == nil and BridgeDoors ~= nil and type(BridgeDoors.roomLabel) == "function" then
                                pcall(function() label = BridgeDoors.roomLabel(r) end)
                            end
                            rname = rname or tostring(nm)
                            cx, cy, n = cx + x, cy + y, n + 1
                            local stand = false
                            pcall(function() stand = sq:isFree(false) == true end)
                            if stand then squares[#squares + 1] = { x = x, y = y } end
                        end
                    end
                end
            end
        end
        if n == 0 then return {} end
        return { squares = squares, cx = cx / n, cy = cy / n, label = label, rname = rname }
    end
    local scan
    if BridgeMemo ~= nil and type(BridgeMemo.get) == "function" then
        scan = BridgeMemo.get("melee.kitchen", key, buildKitchen, MEMO_STATIC)
    else
        scan = buildKitchen()
    end
    if scan.squares == nil or #scan.squares == 0 then return nil end
    local cx, cy = scan.cx, scan.cy
    local label, rname = scan.label, scan.rname
    local squares = scan.squares
    local best, bestScore = nil, -math.huge
    for i = 1, #squares do
        local p = squares[i]
        local dThreat = 0
        if tx ~= nil and ty ~= nil then
            dThreat = math.sqrt((p.x + 0.5 - tx) ^ 2 + (p.y + 0.5 - ty) ^ 2)
        end
        local dCenter = math.sqrt((p.x - cx) ^ 2 + (p.y - cy) ^ 2)
        local score = dThreat - dCenter * 1.2
        if score > bestScore then best, bestScore = p, score end
    end
    if best == nil then return nil end
    return { kind = "kitchen", key = "kitchen:" .. tostring(label or "?"), x = best.x + 0.5, y = best.y + 0.5,
        z = z, roomLabel = label, roomName = rname, centerX = cx + 0.5, centerY = cy + 0.5 }
end

function indoorDiag.goalFor(body, red, t, S, bK, gz, cornered, avoidKey)
    if body == nil or bK == nil or bK == -1 then return nil end
    if BridgeDoors == nil or type(BridgeDoors.exteriorOpenings) ~= "function" then return nil end
    local bsq = nil
    pcall(function() bsq = body:getCurrentSquare() end)
    if bsq == nil then return nil end
    local building = nil
    pcall(function() building = BridgeDoors.buildingOf(bsq) end)
    if building == nil then return nil end
    local z = math.floor(gz)
    local bRoom = nil
    if cornered then pcall(function() bRoom = bsq:getRoom() end) end
    local tx, ty, tn = indoorDiag.pushCenter(S, t)
    local bx, by = body:getX(), body:getY()
    local bodyD = 0
    if tx ~= nil and ty ~= nil then bodyD = math.sqrt((bx - tx) ^ 2 + (by - ty) ^ 2) end
    local list = exteriorOpeningsFor(building, z) or {}
    local bestDoor, bestScore = nil, nil
    for i = 1, #list do
        local d = list[i]
        if d ~= nil and d.kind == "door" and d.obj ~= nil and d.inside ~= nil and d.outside ~= nil
                and (avoidKey == nil or d.key ~= avoidKey) then
            local roomIn = indoorDiag.roomName(d.inside)
            local isKitchenDoor = roomIn ~= nil and string.find(string.lower(tostring(roomIn)), "kitchen", 1, true) ~= nil
            if not isKitchenDoor then
                local can = false
                pcall(function()
                    can = d.obj:IsOpen() == true
                    if not can and BridgeDoors.canOpen ~= nil then can = BridgeDoors.canOpen(d.obj, d.inside) == true end
                end)
                if can then
                    local ox, oy = d.outside:getX() + 0.5, d.outside:getY() + 0.5
                    local dThreat = 0
                    local towardDot = 0
                    if tx ~= nil and ty ~= nil then
                        dThreat = math.sqrt((ox - tx) ^ 2 + (oy - ty) ^ 2)
                        local dBodyAll = math.sqrt((ox - bx) ^ 2 + (oy - by) ^ 2)
                        if dBodyAll > 0.001 and bodyD > 0.001 then
                            towardDot = ((ox - bx) * (tx - bx) + (oy - by) * (ty - by)) / (dBodyAll * bodyD)
                        end
                    end
                    local dBody = math.sqrt((ox - bx) ^ 2 + (oy - by) ^ 2)
                    local closeOk = true
                    if cornered then
                        local sameRoom = false
                        if bRoom ~= nil then
                            pcall(function() sameRoom = d.inside:getRoom() == bRoom end)
                        end
                        closeOk = dBody <= 3.5 and sameRoom
                            and (towardDot <= 0.25 or dThreat >= 2.5)
                    else
                        closeOk = towardDot <= 0.25
                    end
                    if closeOk then
                        local score = dThreat * 2.0 - dBody * 0.4
                        if bestScore == nil or score > bestScore then
                            bestScore = score
                            bestDoor = { kind = "exit", key = d.key, bld = bK, obj = d.obj,
                                near = d.inside, far = d.outside, x = ox, y = oy, z = z,
                                insideX = d.inside:getX(), insideY = d.inside:getY(),
                                outsideX = d.outside:getX(), outsideY = d.outside:getY(),
                                reason = cornered and "corner_door_close" or "back_door_safest",
                                cornerClose = cornered == true or nil,
                                threatDist = dThreat, bodyThreatDist = bodyD,
                                gain = dThreat - bodyD, dBody = dBody, towardDot = towardDot, threatN = tn }
                        end
                    end
                end
            end
        end
    end
    if bestDoor ~= nil then
        if bestDoor.cornerClose == true and BridgeMove ~= nil and BridgeMove.lineClear ~= nil
                and BridgeMove.pointAt ~= nil then
            local ix, iy = bestDoor.insideX + 0.5, bestDoor.insideY + 0.5
            local nx, ny = bestDoor.x - ix, bestDoor.y - iy
            local nl = math.sqrt(nx * nx + ny * ny)
            if nl > 0.001 then
                nx, ny = nx / nl, ny / nl
                local cell = getCell()
                local farPt = BridgeMove.pointAt(bestDoor.x, bestDoor.y, z)
                for _, sd in ipairs({ 1.5, 2.0, 2.5, 3.0, 1.0 }) do
                    local sx, sy = bestDoor.x + nx * sd, bestDoor.y + ny * sd
                    local sq = nil
                    if cell ~= nil then
                        sq = cell:getGridSquare(math.floor(sx), math.floor(sy), z)
                    end
                    if sq ~= nil and sq:isFree(false) == true
                            and BridgeMove.lineClear(farPt, sx, sy, z) == true then
                        bestDoor.standX, bestDoor.standY = sx, sy
                        break
                    end
                end
            end
        end
        return bestDoor
    end
    if cornered then return nil end
    local k = indoorDiag.findKitchen(building, z, tx, ty)
    if k ~= nil then
        k.bld = bK
        k.reason = "kitchen_fallback_no_door"
        k.threatDist = tx ~= nil and math.sqrt((k.x - tx) ^ 2 + (k.y - ty) ^ 2) or 0
        return k
    end
    return nil
end

function indoorDiag.fallbackKitchen(body, t, S, bK, gz)
    if body == nil or bK == nil or bK == -1 then return nil end
    local bsq = nil
    pcall(function() bsq = body:getCurrentSquare() end)
    if bsq == nil then return nil end
    local building = nil
    pcall(function() building = BridgeDoors.buildingOf(bsq) end)
    if building == nil then return nil end
    local tx, ty = indoorDiag.pushCenter(S, t)
    local k = indoorDiag.findKitchen(building, math.floor(gz), tx, ty)
    if k == nil then return nil end
    k.kind = "kitchen"
    k.bld = bK
    k.reason = "kitchen_fallback_back_door_blocked"
    k.threatDist = tx ~= nil and math.sqrt((k.x - tx) ^ 2 + (k.y - ty) ^ 2) or 0
    return k
end

function indoorDiag.stairNear(body, bK, maxDist)
    if body == nil or bK == nil or bK == -1 then return false end
    local lim = maxDist or 1.6
    local bx, by, bz = body:getX(), body:getY(), body:getZ()
    local sub
    local memo = BridgeMemo
    if memo ~= nil and type(memo.getFor) == "function" and type(memo.k) == "function" then
        sub = memo.k(math.floor(bx), math.floor(by), math.floor(bz), bK, lim)
    else
        sub = nil
    end
    return memoGetFor("melee.stairNear", body, sub, function()
        local val = false
        local cell = getCell()
        if cell ~= nil then
            local z0 = math.floor(bz + 0.001)
            local r = math.ceil(lim + 0.5)
            local cx0, cy0 = math.floor(bx), math.floor(by)
            local layers = { z0 }
            if z0 >= 1 then layers[2] = z0 - 1 end
            for li = 1, #layers do
                local layer = layers[li]
                for sy = cy0 - r, cy0 + r do
                    for sx = cx0 - r, cx0 + r do
                        local sq = cell:getGridSquare(sx, sy, layer)
                        if sq ~= nil and sq.HasStairs ~= nil and sq:HasStairs() then
                            local nx = math.max(sx, math.min(bx, sx + 1))
                            local ny = math.max(sy, math.min(by, sy + 1))
                            local dx, dy = bx - nx, by - ny
                            if dx * dx + dy * dy <= lim * lim then val = true break end
                        end
                    end
                    if val then break end
                end
                if val then break end
            end
        end
        return val == true
    end, MEMO_STATIC)
end

local function stairStepForImpl(body, red, t, S, bK, gz, now, descent)
    if body == nil or bK == nil or bK == -1 then return nil end
    local cell = getCell()
    if cell == nil then return nil end
    if descent == true then
        local bxD, byD = body:getX(), body:getY()
        local bzD = body:getZ()
        local bsqD = nil
        pcall(function() bsqD = body:getCurrentSquare() end)
        if bsqD == nil then
            stairDownReject("no_square", { body = body, bK = bK })
            return nil
        end
        local onStairD = false
        pcall(function() onStairD = bsqD.HasStairs ~= nil and bsqD:HasStairs() == true end)
        local floorD = math.floor(bzD + 0.001)
        local scanLayer = onStairD and floorD or (floorD - 1)
        if scanLayer < 0 then
            stairDownReject("no_layer", { body = body, bK = bK, scanLayer = scanLayer,
                square = bsqD:getX() .. "," .. bsqD:getY() .. "," .. bsqD:getZ() })
            return nil
        end
        local function upDirOf(sq)
            if sq == nil then return nil, nil end
            local west, north = false, false
            pcall(function() west = sq:HasStairsWest() == true end)
            pcall(function() north = sq:HasStairsNorth() == true end)
            if west and not north then return -1, 0 end
            if north and not west then return 0, -1 end
            return nil, nil
        end
        local function topOf(sx, sy, layer)
            local sq0 = cell:getGridSquare(sx, sy, layer)
            if sq0 == nil then return nil end
            local has = false
            pcall(function() has = sq0.HasStairs ~= nil and sq0:HasStairs() == true end)
            if not has then return nil end
            local ux0, uy0 = upDirOf(sq0)
            if ux0 == nil then return nil end
            for k = -2, 2 do
                local cx, cy = sx + ux0 * k, sy + uy0 * k
                local csq = cell:getGridSquare(cx, cy, layer)
                if csq ~= nil and csq.HasStairs ~= nil and csq:HasStairs() then
                    local isTop, same = false, false
                    pcall(function() isTop = csq:HasStairTop() == true end)
                    if isTop then pcall(function() same = sq0:isSameStaircase(cx, cy, layer) == true end) end
                    if isTop and same then return cx, cy, ux0, uy0 end
                end
            end
            return nil
        end
        local selKey = (M.stairStep ~= nil and M.stairStep.mode == "down") and M.stairStep.key or nil
        local sel = nil
        if onStairD then
            local sxq, syq = bsqD:getX(), bsqD:getY()
            local tx, ty, ux, uy = topOf(sxq, syq, scanLayer)
            if tx ~= nil then sel = { tx = tx, ty = ty, ux = ux, uy = uy } end
        end
        if sel == nil then
            local bestD = nil
            local scanR = 3
            for sy0 = math.floor(byD) - scanR, math.floor(byD) + scanR do
                for sx0 = math.floor(bxD) - scanR, math.floor(bxD) + scanR do
                    local sq0 = cell:getGridSquare(sx0, sy0, scanLayer)
                    if sq0 ~= nil and sq0.HasStairs ~= nil and sq0:HasStairs() then
                        local ux0, uy0 = upDirOf(sq0)
                        if ux0 ~= nil then
                            local tx, ty, ux, uy = topOf(sx0, sy0, scanLayer)
                            if tx ~= nil then
                                local lx, ly = tx + ux, ty + uy
                                local upperSq = cell:getGridSquare(lx, ly, scanLayer + 1)
                                if upperSq ~= nil then
                                    local ucx, ucy = upperSq:getX() + 0.5, upperSq:getY() + 0.5
                                    local dd = math.sqrt((bxD - ucx) ^ 2 + (byD - ucy) ^ 2)
                                    local keyD = "stair:" .. tx .. "," .. ty .. ":" .. scanLayer
                                    local upperMatch = dd <= 1.35
                                    local onUpper = floorD >= scanLayer + 1 or onStairD
                                    local sameLane = false
                                    if keyD == selKey then
                                        if onStairD then
                                            sameLane = true
                                        else
                                            sameLane = math.floor(bxD) == upperSq:getX()
                                                and math.floor(byD) == upperSq:getY()
                                        end
                                    end
                                    local sc = sameLane and -1 or dd
                                    if upperMatch and onUpper and (bestD == nil or sc < bestD) then
                                        bestD = sc
                                        sel = { tx = tx, ty = ty, ux = ux, uy = uy, key = keyD,
                                            landX = lx, landY = ly, landZ = scanLayer + 1 }
                                    end
                                end
                            end
                        end
                    end
                end
            end
        end
        if sel == nil then
            stairDownReject("no_stair", { body = body, bK = bK, scanLayer = scanLayer,
                found = false, near = indoorDiag.stairNear(body, bK, 1.6),
                square = bsqD:getX() .. "," .. bsqD:getY() .. "," .. bsqD:getZ() })
            return nil
        end
        local tx, ty, ux, uy = sel.tx, sel.ty, sel.ux, sel.uy
        local dnX, dnY = -ux, -uy
        local key = sel.key or ("stair:" .. tx .. "," .. ty .. ":" .. scanLayer)
        local topCx, topCy = tx + 0.5, ty + 0.5
        local rel = (bxD - topCx) * dnX + (byD - topCy) * dnY
        local idx = math.floor(rel + 1.5)
        if idx < 0 then idx = 0 end
        local lowerLandX, lowerLandY = topCx + dnX * 3, topCy + dnY * 3
        local landX, landY = sel.landX or (tx + ux), sel.landY or (ty + uy)
        if idx >= 4 then
            return { reached = true, key = key, topStairX = tx, topStairY = ty,
                landX = landX, landY = landY, landZ = scanLayer + 1,
                bottomX = lowerLandX, bottomY = lowerLandY, bottomZ = scanLayer,
                dirX = dnX, dirY = dnY, idx = idx, z0 = scanLayer + 1, z1 = scanLayer }
        end
        local goalX, goalY = topCx + dnX * idx, topCy + dnY * idx
        if dnX ~= 0 then
            local loY, hiY = ty + 0.12, ty + 0.88
            if byD < loY then goalY = loY elseif byD > hiY then goalY = hiY else goalY = byD end
        else
            local loX, hiX = tx + 0.12, tx + 0.88
            if bxD < loX then goalX = loX elseif bxD > hiX then goalX = hiX else goalX = bxD end
        end
        local stage = idx == 0 and "down_top" or (idx <= 2 and "down_stair" or "down_landing")
        local gsx, gsy = math.floor(goalX), math.floor(goalY)
        local dsq = cell:getGridSquare(gsx, gsy, scanLayer)
        if dsq == nil then
            stairDownReject("no_dest_sq", { body = body, bK = bK, key = key, idx = idx,
                goalX = goalX, goalY = goalY, scanLayer = scanLayer })
            return nil
        end
        local freeD, stairsD = false, false
        pcall(function()
            freeD = dsq:isFree(false) == true
            stairsD = dsq.HasStairs ~= nil and dsq:HasStairs() == true
        end)
        if not freeD then
            stairDownReject("not_free", { body = body, bK = bK, key = key, idx = idx,
                goalX = goalX, goalY = goalY, scanLayer = scanLayer,
                square = gsx .. "," .. gsy .. "," .. scanLayer, free = freeD, stairs = stairsD })
            return nil
        end
        if idx <= 2 and not stairsD then
            stairDownReject("not_stairs", { body = body, bK = bK, key = key, idx = idx,
                goalX = goalX, goalY = goalY, scanLayer = scanLayer,
                square = gsx .. "," .. gsy .. "," .. scanLayer, free = freeD, stairs = stairsD })
            return nil
        end
        if idx == 3 and stairsD then
            stairDownReject("landing_is_stairs", { body = body, bK = bK, key = key, idx = idx,
                goalX = goalX, goalY = goalY, scanLayer = scanLayer,
                square = gsx .. "," .. gsy .. "," .. scanLayer, free = freeD, stairs = stairsD })
            return nil
        end
        local ddx, ddy = goalX - bxD, goalY - byD
        local sl = math.sqrt(ddx * ddx + ddy * ddy)
        if sl < 0.05 or sl > 2.2 then
            stairDownReject(sl < 0.05 and "too_close" or "too_far", { body = body, bK = bK, key = key,
                idx = idx, goalX = goalX, goalY = goalY, scanLayer = scanLayer, d = sl })
            return nil
        end
        local faceZ, faceId = nil, nil
        local txP, tyP, refSrc = nil, nil, "crowd"
        txP, tyP, faceZ, faceId = stairDownFace(body, S, dnX, dnY)
        if txP == nil then
            refSrc = "target"
            if t ~= nil then pcall(function() txP, tyP = t:getX(), t:getY() end) end
        end
        if type(txP) ~= "number" or type(tyP) ~= "number" then
            stairDownReject("no_face", { body = body, bK = bK, key = key, idx = idx,
                goalX = goalX, goalY = goalY, scanLayer = scanLayer, selection = "none" })
            return nil
        end
        local oldD, newD, awayDot = 0, 0, 1
        if txP ~= nil and tyP ~= nil then
            oldD = math.sqrt((bxD - txP) ^ 2 + (byD - tyP) ^ 2)
            newD = math.sqrt((goalX - txP) ^ 2 + (goalY - tyP) ^ 2)
            if oldD > 0.001 then
                awayDot = (ddx * (bxD - txP) + ddy * (byD - tyP)) / (sl * oldD)
            end
            if awayDot < 0.05 then
                stairDownReject("away", { body = body, bK = bK, key = key, idx = idx,
                    goalX = goalX, goalY = goalY, scanLayer = scanLayer, awayDot = awayDot,
                    oldD = oldD, newD = newD, threatX = txP, threatY = tyP, selection = refSrc,
                    cx = S ~= nil and S.cx or nil, cy = S ~= nil and S.cy or nil })
                return nil
            end
            if newD < oldD - 0.02 then
                stairDownReject("newd", { body = body, bK = bK, key = key, idx = idx,
                    goalX = goalX, goalY = goalY, scanLayer = scanLayer, awayDot = awayDot,
                    oldD = oldD, newD = newD, threatX = txP, threatY = tyP, selection = refSrc,
                    cx = S ~= nil and S.cx or nil, cy = S ~= nil and S.cy or nil })
                return nil
            end
        end
        local minFoe = 99
        if S ~= nil and S.enemies ~= nil then
            for i = 1, #S.enemies do
                local e = S.enemies[i]
                if e ~= nil and e.z ~= nil and e.danger == true and e.downed ~= true then
                    local ex, ey = e.x, e.y
                    if ex == nil or ey == nil then pcall(function() ex, ey = e.z:getX(), e.z:getY() end) end
                    if type(ex) == "number" and type(ey) == "number" then
                        local de = math.sqrt((goalX - ex) ^ 2 + (goalY - ey) ^ 2)
                        if de < minFoe then minFoe = de end
                    end
                end
            end
        end
        if minFoe < 0.75 then
            stairDownReject("minfoe", { body = body, bK = bK, key = key, idx = idx,
                goalX = goalX, goalY = goalY, scanLayer = scanLayer, awayDot = awayDot,
                oldD = oldD, newD = newD, minFoe = minFoe, threatX = txP, threatY = tyP,
                cx = S ~= nil and S.cx or nil, cy = S ~= nil and S.cy or nil })
            return nil
        end
        return { kind = "stair", key = key, mode = "descent", x = goalX, y = goalY, z = scanLayer,
            stage = stage, idx = idx, topStairX = tx, topStairY = ty,
            dirX = dnX, dirY = dnY, landX = landX, landY = landY, landZ = scanLayer + 1,
            bottomX = lowerLandX, bottomY = lowerLandY, bottomZ = scanLayer,
            z0 = scanLayer + 1, z1 = scanLayer, entryDist = sl, minFoe = minFoe,
            threatD = oldD, newThreatD = newD, awayDot = awayDot, reason = "stair_" .. stage,
            threatX = txP, threatY = tyP, refSrc = refSrc, faceX = txP, faceY = tyP,
            faceZ = faceZ, faceId = faceId,
            crowdX = S ~= nil and S.cx or nil,
            crowdY = S ~= nil and S.cy or nil, scanLayer = scanLayer }
    end
    local bx, by = body:getX(), body:getY()
    local z0 = math.floor(body:getZ() + 0.001)
    local z1 = z0 + 1
    local bsq = nil
    pcall(function() bsq = body:getCurrentSquare() end)
    if bsq == nil then return nil end
    local bld = nil
    if BridgeDoors ~= nil and type(BridgeDoors.buildingOf) == "function" then
        pcall(function() bld = BridgeDoors.buildingOf(bsq) end)
    end
    local tx, ty = indoorDiag.pushCenter(S, t)
    local oldThreatD = 0
    local awayX, awayY = nil, nil
    if tx ~= nil and ty ~= nil then
        oldThreatD = math.sqrt((bx - tx) ^ 2 + (by - ty) ^ 2)
        if oldThreatD > 0.001 then
            awayX, awayY = (bx - tx) / oldThreatD, (by - ty) / oldThreatD
        end
    end
    if awayX == nil and S ~= nil then
        local px, py = tonumber(S.pushX) or 0, tonumber(S.pushY) or 0
        local pl = math.sqrt(px * px + py * py)
        if pl > 0.001 then awayX, awayY = px / pl, py / pl end
    end
    local foes = {}
    if S ~= nil and S.enemies ~= nil then
        for i = 1, #S.enemies do
            local e = S.enemies[i]
            if e ~= nil and e.z ~= nil and e.danger == true and e.downed ~= true then
                local ex, ey = e.x, e.y
                if ex == nil or ey == nil then
                    pcall(function() ex, ey = e.z:getX(), e.z:getY() end)
                end
                if type(ex) == "number" and type(ey) == "number" then
                    foes[#foes + 1] = { x = ex, y = ey }
                end
            end
        end
    end
    if #foes == 0 and t ~= nil then
        local ex, ey = nil, nil
        pcall(function() ex, ey = t:getX(), t:getY() end)
        if type(ex) == "number" and type(ey) == "number" then foes[1] = { x = ex, y = ey } end
    end
    local function candidate(gx, gy, gz2, topX, topY, ddx, ddy, landX, landY, stage)
        local sx, sy, sz = math.floor(gx), math.floor(gy), math.floor(gz2)
        local dsq = cell:getGridSquare(sx, sy, sz)
        if dsq == nil then return nil end
        local destFree, destStairs = false, false
        pcall(function()
            destFree = dsq:isFree(false) == true
            destStairs = dsq.HasStairs ~= nil and dsq:HasStairs() == true
        end)
        if not destFree then return nil end
        if stage ~= "top" then
            if not destStairs then return nil end
        else
            if destStairs then return nil end
            local lb = nil
            if bld ~= nil and BridgeDoors ~= nil and type(BridgeDoors.buildingOf) == "function" then
                pcall(function() lb = BridgeDoors.buildingOf(dsq) end)
            end
            if lb ~= nil and lb ~= bld then return nil end
        end
        local ddx2, ddy2 = gx - bx, gy - by
        local sl = math.sqrt(ddx2 * ddx2 + ddy2 * ddy2)
        if sl < 0.05 or sl > 2.2 then return nil end
        local awayDot = 1
        if awayX ~= nil then awayDot = (ddx2 * awayX + ddy2 * awayY) / sl end
        if awayX ~= nil and awayDot < 0.05 then return nil end
        local newThreatD = 0
        if tx ~= nil and ty ~= nil then
            newThreatD = math.sqrt((gx - tx) ^ 2 + (gy - ty) ^ 2)
            if newThreatD < oldThreatD + 0.1 then return nil end
        end
        local minFoe = 99
        for fi = 1, #foes do
            local f = foes[fi]
            local de = math.sqrt((gx - f.x) ^ 2 + (gy - f.y) ^ 2)
            if de < minFoe then minFoe = de end
        end
        if #foes > 0 and minFoe < 0.55 then return nil end
        return { kind = "stair", key = "stair:" .. topX .. "," .. topY,
            x = gx, y = gy, z = gz2, stage = stage,
            topStairX = topX, topStairY = topY, dirX = ddx, dirY = ddy,
            landX = landX, landY = landY, landZ = z1, z0 = z0, z1 = z1,
            entryDist = sl, minFoe = minFoe, threatD = oldThreatD,
            newThreatD = newThreatD, awayDot = awayDot,
            reason = "stair_" .. stage }
    end
    local onStair = false
    pcall(function() onStair = bsq.HasStairs ~= nil and bsq:HasStairs() == true end)
    if onStair then
        local sx, sy = bsq:getX(), bsq:getY()
        local west, north = false, false
        pcall(function() west = bsq:HasStairsWest() == true end)
        pcall(function() north = bsq:HasStairsNorth() == true end)
        local ddx, ddy = nil, nil
        if west and not north then ddx, ddy = -1, 0
        elseif north and not west then ddx, ddy = 0, -1 end
        if ddx == nil then return nil end
        local topX, topY = nil, nil
        for k = -2, 2 do
            local cx, cy = sx + ddx * k, sy + ddy * k
            local csq = cell:getGridSquare(cx, cy, z0)
            if csq ~= nil and csq.HasStairs ~= nil and csq:HasStairs() then
                local isTop, same = false, false
                pcall(function() isTop = csq:HasStairTop() == true end)
                if isTop then
                    pcall(function() same = bsq:isSameStaircase(cx, cy, z0) == true end)
                end
                if isTop and same then topX, topY = cx, cy break end
            end
        end
        if topX == nil then return nil end
        local isTop = false
        pcall(function() isTop = bsq:HasStairTop() == true end)
        local lx, ly = topX + ddx, topY + ddy
        if isTop then
            local lsq = cell:getGridSquare(lx, ly, z1)
            if lsq ~= nil then
                local c = candidate(lx + 0.5, ly + 0.5, z1, topX, topY, ddx, ddy, lx, ly, "top")
                if c ~= nil then return c end
            end
        else
            local nx, ny = sx + ddx, sy + ddy
            local nsq = cell:getGridSquare(nx, ny, z0)
            if nsq ~= nil then
                local c = candidate(nx + 0.5, ny + 0.5, z0, topX, topY, ddx, ddy, lx, ly, "stair")
                if c ~= nil then return c end
            end
        end
        return nil
    end
    local best, bestScore = nil, nil
    local seen = {}
    local scanR = 3
    for sy0 = math.floor(by) - scanR, math.floor(by) + scanR do
        for sx0 = math.floor(bx) - scanR, math.floor(bx) + scanR do
            local sq = cell:getGridSquare(sx0, sy0, z0)
            if sq ~= nil and sq.HasStairs ~= nil and sq:HasStairs() then
                local west, north = false, false
                pcall(function() west = sq:HasStairsWest() == true end)
                pcall(function() north = sq:HasStairsNorth() == true end)
                local ddx, ddy = nil, nil
                if west and not north then ddx, ddy = -1, 0
                elseif north and not west then ddx, ddy = 0, -1 end
                if ddx ~= nil then
                    local topX, topY = nil, nil
                    for k = -2, 2 do
                        local cx, cy = sx0 + ddx * k, sy0 + ddy * k
                        local csq = cell:getGridSquare(cx, cy, z0)
                        if csq ~= nil and csq.HasStairs ~= nil and csq:HasStairs() then
                            local isTop, same = false, false
                            pcall(function() isTop = csq:HasStairTop() == true end)
                            if isTop then
                                pcall(function() same = sq:isSameStaircase(cx, cy, z0) == true end)
                            end
                            if isTop and same then topX, topY = cx, cy break end
                        end
                    end
                    if topX ~= nil then
                        local key = topX .. "," .. topY
                        if not seen[key] then
                            seen[key] = true
                            local botX, botY = topX - ddx * 2, topY - ddy * 2
                            local lx, ly = topX + ddx, topY + ddy
                            local manh = math.abs(math.floor(bx) - botX) + math.abs(math.floor(by) - botY)
                            local edgeDist = math.sqrt((bx - (botX + 0.5)) ^ 2 + (by - (botY + 0.5)) ^ 2)
                            if edgeDist <= 0.9 or manh == 0 then
                                local c = candidate(botX + 0.5, botY + 0.5, z0, topX, topY, ddx, ddy, lx, ly, "floor")
                                if c ~= nil then
                                    local score = c.minFoe * 2.0 + c.awayDot - edgeDist * 0.8
                                    if bestScore == nil or score > bestScore then
                                        best, bestScore = c, score
                                        c.score = score
                                    end
                                end
                            end
                        end
                    end
                end
            end
        end
    end
    return best
end

function indoorDiag.stairStepFor(body, red, t, S, bK, gz, now, descent)
    local isDescent = descent == true
    local sub = tostring(t) .. "|" .. tostring(S) .. "|" .. tostring(bK) .. "|" .. tostring(gz)
        .. "|" .. (isDescent and "d" or "u")
    local memo = BridgeMemo
    if memo ~= nil and type(memo.getFor) == "function" and type(memo.k) == "function" and body ~= nil then
        sub = memo.k(tostring(t), tostring(S), bK, gz, isDescent and 1 or 0,
            math.floor(body:getX()), math.floor(body:getY()), math.floor(body:getZ()))
    end
    return memoGetFor("melee.stairStep", body, sub, function()
        return stairStepForImpl(body, red, t, S, bK, gz, now, descent)
    end, MEMO_TICK)
end

local function faceOff(body, x, y)
    if body == nil or x == nil or y == nil then return 999 end
    if BridgeMove ~= nil and type(BridgeMove.facingOff) == "function" then
        local ok, deg = pcall(BridgeMove.facingOff, body, x, y)
        if ok and type(deg) == "number" then return deg end
        if not ok then logErrorOnce("BridgeMove.facingOff", deg) end
    end
    return 999
end

local function markFace(body, why, x, y, target)
    local tick = Bridge ~= nil and Bridge.tick or nil
    if tick ~= nil then M.lastFaceTick = tick end
    if SWMDevTrace ~= nil then
        devTrace("melee.facing", {
            why = why, target = traceUnitId(target), body = traceUnitId(body),
            x = x, y = y, bodyX = body:getX(), bodyY = body:getY(),
        })
    end
end

local function faceSoft(body, t, why, minOff)
    if body == nil or t == nil then return end
    local tx, ty = t:getX(), t:getY()
    local off = faceOff(body, tx, ty)
    if off <= (minOff or 8) then return end
    local tick = Bridge ~= nil and Bridge.tick or nil
    if tick ~= nil and M.lastFaceTick == tick - 1 and off <= 25 then return end
    pcall(function() body:faceLocationF(tx, ty) end)
    markFace(body, why, tx, ty, t)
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
    BridgeMelee.publishFacade({ gunShoveSwing = M.gunShoveSwing })
end

function BridgeMelee.clearShoveStreak()
    BridgeMelee.publishFacade({ shoveStreak = 0 })
end

function BridgeMelee.setPose(body, bump, backwards, token)
    if body == nil or bump == nil then return end
    if BridgeFight ~= nil and type(BridgeFight.setCombatPose) == "function" then
        BridgeFight.setCombatPose(body, token or "melee", bump, backwards)
    end
end

function BridgeMelee.clearPose(body, bump, token)
    if BridgeFight ~= nil and type(BridgeFight.clearCombatPose) == "function" then
        BridgeFight.clearCombatPose(body, token or "melee", bump)
    end
end

function BridgeMelee.mode()
    if BridgeFight.guardOnly then return BridgeData.COMBAT.bodyguard end
    local m = BridgeData.COMBAT[BridgeData.combatOf(Bridge.store)] or BridgeData.COMBAT.bodyguard
    if m.assist and (Bridge.time or 0) >= (BridgeFight.playerFightUntil or 0) then
        return BridgeData.COMBAT.stayback or m
    end
    return m
end

local function engageRadii(body, red, mode)
    mode = mode or BridgeMelee.mode()
    local engageSelf = mode.engageSelf or 0
    local engageRed = mode.engageRed or 0
    local meetDefense = false
    if BridgeMeet ~= nil and type(BridgeMeet.selfDefense) == "function" and BridgeMeet.selfDefense() then
        meetDefense = true
        engageSelf = 8.0
    else
        local night = BridgeFight.nightRange(1, body)
        engageSelf = engageSelf * night
        engageRed = engageRed * night
    end
    if engageSelf < 0 then engageSelf = 0 end
    if engageRed < 0 then engageRed = 0 end
    return engageSelf, engageRed, meetDefense
end

function BridgeMelee.engageRadius(body, red, mode)
    local engageSelf, engageRed, meetDefense = engageRadii(body, red, mode)
    local guardOnly = BridgeFight.guardOnly
    if meetDefense or guardOnly or red == nil then return engageSelf end
    return math.max(engageSelf, engageRed)
end

function BridgeMelee.blacklistBan(z, now)
    if z == nil then return end
    BridgeMelee.blacklist[z] = { untilT = (now or Bridge.time or 0) + BLACKLIST_TICKS, x = z:getX(), y = z:getY(),
        st = tostring(z:getActionStateName()) }
end

function BridgeMelee.blacklistCheck(z, body, red, engageRed)
    local b = BridgeMelee.blacklist[z]
    if b == nil then return false end
    if type(b) == "number" then
        if b > (Bridge.tick or 0) then return true end
        BridgeMelee.blacklist[z] = nil
        return false
    end
    local st = tostring(z:getActionStateName())
    local broke = BridgeFight.BARRIER_STATE[b.st] and not BridgeFight.BARRIER_STATE[st]
    local came = false
    if engageRed ~= nil then
        came = (z:getX() - b.x) ^ 2 + (z:getY() - b.y) ^ 2 > 1.0 and dist(z, red) < engageRed
            and not BridgeFight.wallBetween(body, z)
    end
    if b.untilT <= Bridge.time or broke or came then
        BridgeMelee.blacklist[z] = nil
        if b.untilT > Bridge.time then
            vlog(string.format("target unbanned: %s", broke and ("stopped " .. b.st .. ", now " .. st) or "came to player"))
        end
        return false
    end
    return true
end

local function validTargetUncached(z, body, red, mode)
    mode = mode or BridgeMelee.mode()
    if z == nil then return false end
    if type(z.isExistInTheWorld) == "function" then
        local okWorld, inWorld = pcall(function() return z:isExistInTheWorld() end)
        if okWorld and inWorld == false then return false end
    end
    local meetDefense = false
    local anchor = red
    if BridgeMeet ~= nil and type(BridgeMeet.selfDefense) == "function" and BridgeMeet.selfDefense() then
        meetDefense = true
        anchor = body
    end
    local keep = BridgeFight.nightRelease(1, body)
    local guardMax = BridgeData.COMBAT.bodyguard.targetMax * keep
    if meetDefense then guardMax = 8.0 end
    local targetMax = mode.targetMax * keep
    local reachCtx = BridgeFight.weaponReach(body)
    if BridgeKnoxNpc ~= nil and BridgeKnoxNpc.isNpc(z) then
        if not BridgeKnoxNpc.hostile(z, red) then return false end
        local cls = BridgeFight.classifyTarget(z)
        if cls.kind == "dead" or cls.kind == "invalid" then return false end
        if math.abs(z:getZ() - anchor:getZ()) >= 0.8 then return false end
        if not BridgeFight.visible(z, anchor) then return false end
        if BridgeFight.guardOnly then
            return dist(z, body) <= guardMax
        end
        local d = mode.rank == "self" and dist(z, body) or dist(z, red)
        return d <= targetMax
    end
    if instanceof(z, "IsoAnimal") then
        if BridgeAnimals == nil or not BridgeAnimals.hostile(z) then return false end
        local cls = BridgeFight.classifyTarget(z)
        if cls.kind == "dead" or cls.kind == "invalid" then return false end
        if math.abs(z:getZ() - anchor:getZ()) >= 0.8 then return false end
        if not BridgeFight.visible(z, anchor) then return false end
        if BridgeFight.guardOnly then
            return dist(z, body) <= guardMax
        end
        return dist(z, body) <= targetMax
    end
    local cls = BridgeFight.classifyTarget(z)
    if cls.kind == "dead" or cls.kind == "invalid" then return false end
    if BridgeFight.zsRisen(z, red) or BridgeFight.zsHarmless(z) or BridgeFight.isBody(z) then return false end
    if BridgeFight.remoteZombie(z) then
        if dist(z, body) > reachCtx.range + reachCtx.hitTol then
            BridgeMelee.publishFacade({ info = "target remote, out of reach" })
            return false
        end
    end
    local thumping = false
    local okThump, thumpState = pcall(z.getActionStateName, z)
    if okThump then thumping = tostring(thumpState) == "thump" end
    if thumping and BridgeFight.barrierSide(z, body) then
        BridgeMelee.publishFacade({ info = "target behind a barrier (thump)" })
        if not meetDefense then pcall(function() BridgeCallout.cantReach() end) end
        return false
    end

    if BridgeFight.visible(z, anchor) then
        BridgeFight.unseenSince = nil
    else
        BridgeFight.unseenSince = BridgeFight.unseenSince or Bridge.time
        if Bridge.time - BridgeFight.unseenSince > 60 then
            BridgeFight.unseenSince = nil
            BridgeMelee.publishFacade({ info = "target out of sight" })
            if not meetDefense then pcall(function() BridgeCallout.lostTarget() end) end
            return false
        end
    end
    if BridgeFight.guardOnly then
        if dist(z, body) > guardMax then return false end
    else
        local d = mode.rank == "self" and dist(z, body) or dist(z, red)
        if d > targetMax then return false end
    end
    if BridgeAim ~= nil and BridgeAim.zone.on and BridgeAim.inCone(z:getX(), z:getY(), z:getZ()) then
        if dist(z, body) > reachCtx.range + reachCtx.hitTol then
            BridgeMelee.publishFacade({ info = "target in the aim line, out of reach" })
            return false
        end
    end
    return true
end

function BridgeMelee.validTarget(z, body, red, mode)
    mode = mode or BridgeMelee.mode()
    local sub = tostring(body) .. "|" .. tostring(red) .. "|" .. tostring(mode)
    local memo = BridgeMemo
    if memo ~= nil and type(memo.getFor) == "function" and type(memo.k) == "function" then
        sub = memo.k(tostring(body), tostring(red), tostring(mode))
    end
    return memoGetFor("melee.valid", z, sub, function()
        return validTargetUncached(z, body, red, mode) == true
    end, MEMO_TICK) == true
end

local function enemyState(z)
    if z == nil then return "", false, false end
    local st = ""
    if BridgeZScan ~= nil and type(BridgeZScan.action) == "function" then
        st = BridgeZScan.action(z)
        if st == "?" then st = "" end
    else
        local ok, now = pcall(z.getActionStateName, z)
        if ok and now ~= nil then st = tostring(now) end
    end
    local prone = st == "falldown" or st == "knockdown" or st == "onground"
        or st == "sitonground" or string.sub(st, 1, 5) == "getup"
    local attack
    if BridgeZScan ~= nil and type(BridgeZScan.attack) == "function" then
        attack = BridgeZScan.attack(z) == true
    else
        attack = st == "attack"
    end
    return st, prone, attack
end

local function selectThreat(body, red, mode, S)
    mode = mode or BridgeMelee.mode()
    local reach = BridgeFight.weaponReach(body)
    local anchor = red
    local meetDefense = false
    if BridgeMeet ~= nil and type(BridgeMeet.selfDefense) == "function" and BridgeMeet.selfDefense() then
        meetDefense = true
        anchor = body
    end
    local engageSelf, engageRed = engageRadii(body, red, mode)
    local guardOnly = BridgeFight.guardOnly
    local best, bestScore = nil, math.huge
    local bestDanger, bestDangerScore = nil, math.huge
    local floorCount, floorPos = 0, nil
    if S ~= nil and S.enemies ~= nil and (S.n or 0) >= 4 then
        for i = 1, #S.enemies do
            local e = S.enemies[i]
            if e.z ~= nil then
                local isFloor = e.downed == true or e.kind == "downed" or e.danger ~= true
                if not isFloor then
                    if e.proneAsn ~= nil then isFloor = e.proneAsn == true
                    else
                        local _, proneE = enemyState(e.z)
                        isFloor = proneE == true
                    end
                end
                if isFloor then floorCount = floorCount + 1 end
            end
        end
        if floorCount >= 3 then
            floorPos = {}
            for i = 1, #S.enemies do
                local e = S.enemies[i]
                if e.z ~= nil and e.x ~= nil and e.y ~= nil then
                    local isFloor = e.downed == true or e.kind == "downed" or e.danger ~= true
                    if not isFloor then
                        if e.proneAsn ~= nil then isFloor = e.proneAsn == true
                        else
                            local _, proneE = enemyState(e.z)
                            isFloor = proneE == true
                        end
                    end
                    floorPos[i] = { z = e.z, x = e.x, y = e.y, floor = isFloor,
                        standing = (not isFloor and e.danger == true) }
                end
            end
        end
    end
    local floorCluster = floorPos ~= nil
    local traceRows = nil
    if SWMDevTrace ~= nil then traceRows = {} end

    local function consider(z, e, dSelf, dRed, isAnimal)
        local kind = e ~= nil and e.kind or "standing"
        local pressing = e ~= nil and e.pressing == true or false
        local danger = e ~= nil and e.danger == true or false
        local downed = e ~= nil and (e.downed == true or e.kind == "downed") or false
        local shoveable = e ~= nil and e.shoveable == true or false
        local npc = e ~= nil and e.npc == true or false
        if isAnimal then
            local cls = BridgeFight.classifyTarget(z)
            kind = cls.kind
            danger = cls.danger == true
            downed = cls.kind == "downed"
            shoveable = false
            npc = false
        end
        local score = dSelf
        local actState, proneNow
        if e ~= nil and e.act ~= nil then
            actState, proneNow = e.act, e.proneAsn == true
        else
            actState, proneNow = enemyState(z)
        end
        if M ~= nil and M.pub ~= nil and M.pub.target == z and not proneNow then score = score - 0.45 end
        if actState == "attack" then score = score - 0.5 end
        if proneNow then score = score + 0.9 end
        if pressing then score = score - 0.35 end
        if kind == "crawler" then score = score - 0.15 end
        if downed then score = score + 2.0 end
        local nearOthers, nearDowned, nearStanding, packDist, packDot = nil, nil, nil, nil, nil
        if floorCluster and e ~= nil and e.x ~= nil and e.y ~= nil then
            nearOthers, nearDowned, nearStanding = 0, 0, 0
            for i = 1, #floorPos do
                local o = floorPos[i]
                if o ~= nil and o.z ~= z then
                    local dx, dy = o.x - e.x, o.y - e.y
                    if dx * dx + dy * dy <= 4.0 then
                        nearOthers = nearOthers + 1
                        if o.floor then nearDowned = nearDowned + 1
                        elseif o.standing then nearStanding = nearStanding + 1 end
                    end
                end
            end
            packDist, packDot = 0, 0
            if S ~= nil and S.cx ~= nil and S.cy ~= nil then
                local cdx, cdy = e.x - S.cx, e.y - S.cy
                local clen = math.sqrt(cdx * cdx + cdy * cdy)
                packDist = clen
                local bvx, bvy = body:getX() - S.cx, body:getY() - S.cy
                local blen = math.sqrt(bvx * bvx + bvy * bvy)
                if clen > 0.001 and blen > 0.001 then
                    packDot = (cdx * bvx + cdy * bvy) / (clen * blen)
                end
            end
            local loneRiser = nearDowned >= 3 and nearStanding == 0
            if downed or proneNow then
                score = score + nearOthers * 0.55 - math.min(1.2, packDist * 0.35) - packDot * 0.5
            elseif danger and not downed and loneRiser then
                score = score + nearOthers * 2.0
            end
        end
        local surrounded = false
        if floorCluster and danger and not downed and nearDowned ~= nil then
            surrounded = nearDowned >= 3 and nearStanding == 0
        end
        if BridgeAim ~= nil and BridgeAim.zone.on and BridgeAim.inCone(z:getX(), z:getY(), z:getZ()) then
            score = score + (BridgeAim.TARGET_PENALTY or 30)
        end
        if traceRows ~= nil then
            local ex, ey = nil, nil
            if e ~= nil then ex, ey = e.x, e.y end
            if ex == nil or ey == nil then pcall(function() ex, ey = z:getX(), z:getY() end) end
            traceRows[#traceRows + 1] = {
                id = traceUnitId(z), d = dSelf, dRed = dRed, score = score, act = actState,
                kind = kind, downed = downed, danger = danger, pressing = pressing,
                prone = proneNow, x = ex, y = ey, near = nearOthers, packDist = packDist,
                nearDowned = nearDowned, nearStanding = nearStanding, packDot = packDot,
                surrounded = surrounded,
            }
        end
        local winsDanger = danger and not downed
            and (score < bestDangerScore or (score == bestDangerScore and (bestDanger == nil or dSelf < bestDanger.d)))
        local winsBest = score < bestScore or (score == bestScore and (best == nil or dSelf < best.d))
        if not winsDanger and not winsBest then return end
        local cand = {
            z = z,
            e = e,
            d = dSelf,
            dRed = dRed,
            kind = kind,
            pressing = pressing,
            danger = danger,
            downed = downed,
            shoveable = shoveable,
            npc = npc,
            score = score,
            surrounded = surrounded,
        }
        if winsDanger then bestDanger, bestDangerScore = cand, score end
        if winsBest then best, bestScore = cand, score end
    end

    local enemies = S ~= nil and S.enemies or nil
    if enemies ~= nil then
        for i = 1, #enemies do
            local e = enemies[i]
            local z = e.z
            if z ~= nil and z ~= body then
                local nearEnough = e.dSelf < engageSelf or (not guardOnly and e.dRed < engageRed)
                local banned = false
                if BridgeMelee.blacklist[z] ~= nil then
                    local okBan, banRes = pcall(BridgeMelee.blacklistCheck, z, body, red, engageRed)
                    banned = okBan and banRes == true
                end
                local busy = false
                if e.kind == "standing" and (e.thump == true or (e.thump == nil and enemyState(z) == "thump")) then
                    busy = BridgeFight.barrierSide(z, body)
                end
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
                        local okR, risenNow = pcall(BridgeFight.zsRisen, z, red)
                        if okR and risenNow == true then reason = "dead" end
                    end
                    if reason == nil and BridgeFight.zsHarmless ~= nil then
                        local okH, harmlessNow = pcall(BridgeFight.zsHarmless, z)
                        if okH and harmlessNow == true then reason = "harmless" end
                    end
                end
                if reason == nil then
                    local dSelf = e.dSelf
                    local dRed = e.dRed or dSelf
                    local limit = reach.range + reach.hitTol
                    if isRemote and dSelf > limit then reason = "remote" end
                    if reason == nil and BridgeAim ~= nil and BridgeAim.zone.on
                            and BridgeAim.inCone(z:getX(), z:getY(), z:getZ())
                            and dSelf > limit then
                        reason = "aimline"
                    end
                    if reason == nil then
                        if nearEnough then
                            local keep = BridgeFight.nightRelease(1, body)
                            local maxD = mode.targetMax or 0
                            if guardOnly then
                                maxD = BridgeData.COMBAT.bodyguard.targetMax
                                if meetDefense then maxD = 8.0 end
                            end
                            maxD = maxD * keep
                            local dc = (guardOnly or mode.rank == "self" or meetDefense) and dSelf or dRed
                            if dc > maxD then reason = "far" end
                        else
                            reason = "far"
                        end
                    end
                    if reason == nil and not BridgeFight.visible(z, anchor) then reason = "invisible" end
                    if reason == nil and not BridgeFight.reachable(body, z) then reason = "unreachable" end
                    if reason == nil then consider(z, e, dSelf, dRed, false) end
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
                local okH, hostile = pcall(BridgeAnimals.hostile, a)
                if not (okH and hostile == true) then return false end
                local aliveFn = a.isAlive
                local okA, alive = false, false
                if type(aliveFn) == "function" then okA, alive = pcall(aliveFn, a) end
                if not (okA and alive == true) then return false end
                return math.abs(a:getZ() - anchor:getZ()) < 0.8 and BridgeFight.visible(a, anchor)
            end, nil, ANIMAL_COMBAT_OPTS)
            for i = 1, #found do
                local a = found[i].a
                local dSelf = dist(a, body)
                local dRed = dist(a, red)
                if dSelf < engageSelf or (not guardOnly and dRed < engageRed) then
                    consider(a, nil, dSelf, dRed, true)
                end
            end
        end)
    end

    if bestDanger ~= nil then
        if (not bestDanger.surrounded or best == nil or best.z == bestDanger.z)
            and (best == nil or best.downed ~= true) then
            best, bestScore = bestDanger, bestDangerScore
        end
    end
    if traceRows ~= nil and best ~= nil then
        local tick = Bridge ~= nil and Bridge.tick or 0
        local changed = best.z ~= M.selTraceTarget
        if changed or tick - (M.selTraceTick or -999) >= 30 then
            M.selTraceTarget, M.selTraceTick = best.z, tick
            local bx, by = body:getX(), body:getY()
            local chx, chy = nil, nil
            pcall(function() chx, chy = best.z:getX(), best.z:getY() end)
            local function countsNear(px, py)
                local standing, downed, getup, total = 0, 0, 0, 0
                if px ~= nil and py ~= nil and S ~= nil and S.enemies ~= nil then
                    for i = 1, #S.enemies do
                        local e = S.enemies[i]
                        if e.z ~= nil and e.x ~= nil and e.y ~= nil then
                            local dx, dy = e.x - px, e.y - py
                            if dx * dx + dy * dy <= 4.0 then
                                total = total + 1
                                if e.downed == true or e.kind == "downed" then
                                    local isGetup
                                    if e.getup ~= nil then isGetup = e.getup == true
                                    else isGetup = string.sub(enemyState(e.z), 1, 5) == "getup" end
                                    if isGetup then getup = getup + 1 else downed = downed + 1 end
                                elseif e.danger == true then
                                    standing = standing + 1
                                end
                            end
                        end
                    end
                end
                return { standing = standing, downed = downed, getup = getup, total = total }
            end
            local fromPack = nil
            if chx ~= nil and S ~= nil and S.cx ~= nil and S.cy ~= nil then
                fromPack = math.sqrt((chx - S.cx) ^ 2 + (chy - S.cy) ^ 2)
            end
            devTrace("melee.select", {
                chosen = traceUnitId(best.z), target = traceUnitId(M.pub.target),
                picked = changed, d = best.d, dRed = best.dRed, score = best.score,
                kind = best.kind, downed = best.downed, danger = best.danger,
                fromPack = fromPack, centerDist = S ~= nil and S.centerDist or nil,
                bodyX = bx, bodyY = by, chosenX = chx, chosenY = chy,
                bodyNear = countsNear(bx, by), chosenNear = countsNear(chx, chy),
                candidates = traceRows,
            })
        end
    end
    if best ~= nil then return best end
    return nil
end

local function meleeStepActive()
    return BridgeFight ~= nil and type(BridgeFight.poseToken) == "function"
        and BridgeFight.poseToken("melee_step") ~= nil
end

local function clearOwnedPose(body, includeMelee)
    if BridgeFight ~= nil and type(BridgeFight.clearCombatPose) == "function" then
        if includeMelee then
            local melee = BridgeFight.poseToken ~= nil and BridgeFight.poseToken("melee") or nil
            if melee ~= nil then BridgeFight.clearCombatPose(body, "melee", melee.bump) end
        end
        local step = BridgeFight.poseToken ~= nil and BridgeFight.poseToken("melee_step") or nil
        if step ~= nil then BridgeFight.clearCombatPose(body, "melee_step", step.bump) end
    end
    if BridgeFight ~= nil and BridgeFight.stepOwner == "melee" then
        local gunStep = BridgeFight.poseToken ~= nil and BridgeFight.poseToken("gun_step") or nil
        if gunStep ~= nil then
            BridgeFight.stepOwner = "gun"
            BridgeFight.stepBump = gunStep.bump
        else
            if type(BridgeFight.clearStepRecord) == "function" then BridgeFight.clearStepRecord() end
            if BridgeFight.state == "step" then BridgeMelee.publishFacade({ state = "idle" }) end
        end
    end
end

function BridgeMelee.ownsBump()
    if M.phase == "swing" then return true end
    return meleeStepActive()
end

function BridgeMelee.owns(body)
    if M.phase ~= "idle" or M.engaged then return true end
    if M.pub.target ~= nil then return true end
    return false
end

local stairBottomHold
function BridgeMelee.ownsMove()
    if M.phase == "swing" then return true end
    if meleeStepActive() then return true end
    if M.stairTop ~= nil or M.stairStep ~= nil then return true end
    local now = Bridge ~= nil and Bridge.time or 0
    if stairBottomHold ~= nil then
        local b = Bridge ~= nil and Bridge.body or nil
        if b ~= nil and stairBottomHold(b, now) then return true end
    end
    return (M.stairFightUntil or 0) > now
end

local function bodyNow()
    if Bridge ~= nil and Bridge.body ~= nil then return Bridge.body end
    return nil
end

function BridgeMelee.suspend(reason)
    reason = tostring(reason or "")
    local body = bodyNow()
    local wasActive = M.engaged or M.phase ~= "idle" or meleeStepActive()
    clearOwnedPose(body, true)
    if BridgeFight ~= nil and BridgeFight.state == "step" and BridgeFight.stepOwner == nil then
        BridgeMelee.publishFacade({ state = "idle" })
    end
    if M.phase ~= "idle" then setPhase("idle", "suspend " .. reason) end
    if wasActive and M.suspendReason ~= reason then
        log("suspend " .. reason)
    end
    M.engaged = false
    M.suspendReason = reason
    M.threat = nil
    M.prevTick = nil
    M.prevTarget = nil
    M.prevTX = nil
    M.prevTY = nil
    M.approachStuck = 0
    M.lastSwingNow = nil
    M.hitAt = nil
    M.pinEscapeHeld = false
    M.pinEscapeFollow = 0
    M.pinEscapeAllow = false
    M.pinConfinedPrev = false
    M.pinLogSig, M.pinFailKey, M.pinScan, M.pinRunKey = nil, nil, nil, nil
    M.routeVia = nil
    M.routeNoneAt = nil
    M.shoveBlockSig = nil
    M.escapePathAt, M.escapePathX, M.escapePathY = nil, nil, nil
    M.fenceDiagSig = nil
    M.escapeAsn = nil
    M.fenceEarlyAt = nil
    M.stairTop = nil
    M.stairStep = nil
    M.stairBottomAt = 0
    M.stairBottomX = nil
    M.stairBottomY = nil
    M.stairBottomZ = 0
    M.stairFightUntil = 0
    M.stairFightN = 0
    M.stairEntryLoggedKey = nil
    M.stairStepSig = nil
    M.stairCooldownUntil = 0
    if reason ~= "drawing" then
        M.exitGoal = nil
        M.exitGoalAt = nil
        M.exitEvalSig = nil
        M.exitCommitSig = nil
        M.exitAvoidKey = nil
        M.exitAvoidUntil = 0
        M.exitNextTryAt = 0
    end
    clearMeleeMemo()
end

function BridgeMelee.resetCombat(body, reason, info)
    reason = tostring(reason or "reset")
    local b = body or bodyNow()
    local P = M.pub
    local wasActive = M.engaged or M.phase ~= "idle" or P.target ~= nil or meleeStepActive()
    clearOwnedPose(b, true)
    M.engaged = false
    M.threat = nil
    M.prevTick = nil
    M.prevTarget = nil
    M.prevTX = nil
    M.prevTY = nil
    M.swingWasBwd = false
    M.approachStuck = 0
    M.lastSwingNow = nil
    M.hitAt = nil
    M.cooldownLogAt = nil
    M.gunShoveSwing = false
    M.flee = false
    M.fleeUntil = 0
    M.fleeClearAt = nil
    M.fleeNext = 0
    M.fleeFails = 0
    M.fleePathAt, M.fleePathX, M.fleePathY = nil, nil, nil
    M.pinEscapeHeld = false
    M.pinEscapeFollow = 0
    M.pinEscapeAllow = false
    M.pinConfinedPrev = false
    M.routeVia = nil
    M.shoveBlockSig = nil
    M.pinLogSig, M.pinFailKey, M.pinScan, M.pinRunKey = nil, nil, nil, nil
    M.routeNoneAt = nil
    M.escapePathAt, M.escapePathX, M.escapePathY = nil, nil, nil
    M.fenceDiagSig = nil
    M.escapeAsn = nil
    M.fenceEarlyAt = nil
    if reason == "trial stage" or reason == "reset" then
        M.routeEscapes = 0
        M.exitGoal = nil
        M.exitGoalAt = nil
        M.exitEvalSig = nil
        M.exitCommitSig = nil
        M.exitAvoidKey = nil
        M.exitAvoidUntil = 0
        M.exitNextTryAt = 0
        M.stairTop = nil
        M.stairStep = nil
        M.stairBottomAt = 0
        M.stairBottomX = nil
        M.stairBottomY = nil
        M.stairBottomZ = 0
        M.stairFightUntil = 0
        M.stairFightN = 0
        M.stairEntryLoggedKey = nil
        M.stairStepSig = nil
        M.stairCooldownUntil = 0
    end
    clearMeleeMemo()
    BridgeMelee.publishFacade({
        state = "idle",
        hit = false,
        kind = "hit",
        info = info ~= nil and info or "none",
        targetInfo = "none",
        gunShoveSwing = false,
        flee = false,
        floorSwing = false,
        swingStart = 0,
        approachStart = 0,
        approachStuck = 0,
    }, { "target", "attackReadyAt", "approachX", "approachY",
        "swingLen", "attackAt", "anim", "lastSwingAt", "swingCrit", "swingCritChance", "swingCritMult" })
    setPhase("idle", reason)
    if wasActive then log("reset " .. reason) end
    approachInfoLast, approachInfoD, approachInfoHp, approachInfoSt = nil, nil, nil, nil
    M.suspendReason = nil
end

function BridgeMelee.reset(body, reason, info)
    return BridgeMelee.resetCombat(body, reason, info)
end

function BridgeMelee.breakOff(body, reason, info, callout)
    reason = tostring(reason or "break off")
    BridgeMelee.reset(body, reason, info)
    if callout then pcall(function() BridgeCallout.breakOff() end) end
end

function BridgeMelee.playerFar(body, red, mode)
    if BridgeFight.guardOnly or BridgeFight.flee then return false end
    if dist(body, red) <= mode.leash then return false end
    return not BridgeFight.engagedHold(body, red, mode)
end

function BridgeMelee.fleeStart(body, red, mode, S, gunMode, sectors, panic)
    if BridgeGunfight ~= nil and BridgeGunfight.isAssigned(body) then
        pcall(function() BridgeGunfight.interruptForFlee(body) end)
    end
    BridgeFight.handoffMelee(body, "flee", "flee")
    if BridgeFight.footEnd ~= nil then pcall(BridgeFight.footEnd, body) end
    pcall(function() BridgeMove.stopPath(body) end)
    BridgeFight.clearAimBump(body, "flee")
    BridgeMelee.publishFacade({ flee = true })
    M.fleeClearAt = nil
    M.fleeNext = 0
    M.fleeFails = 0
    M.fleePathAt, M.fleePathX, M.fleePathY = nil, nil, nil
    pcall(function() body:setVariable(HIT_VAR, false) end)
    pcall(function() body:changeState(ZombieIdleState.instance()) end)
    pcall(function() BridgeCallout.breakOff() end)
    vlog(string.format("flee start sectors=%d opp=%d pressN=%d g2=%d dist=%.1f gun=%s panic=%s ring=%.1f",
        sectors or 0, gunMode and (S.oppositeGun or 0) or (S.opposite or 0), S.pressN or 0, S.g2 or 0,
        dist(body, red), tostring(gunMode), tostring(panic), gunMode and FLEE.GUN_SECTOR_R or FLEE.SECTOR_R))
    return true
end

function BridgeMelee.fleeEnd(body, reason, sectors, nearN, gunMode, clearFor)
    local now = Bridge.time or 0
    BridgeMelee.publishFacade({ flee = false, state = "idle", info = "flee end" })
    M.fleeUntil = now + FLEE.LOCKOUT
    M.fleeClearAt = nil
    M.fleePathAt, M.fleePathX, M.fleePathY = nil, nil, nil
    BridgeMove.walkType = "Walk"
    pcall(function() BridgeMove.stopPath(body) end)
    if BridgeGunfight ~= nil and BridgeGunfight.isAssigned(body) then
        pcall(function() BridgeGunfight.resetAim(body, "flee end") end)
    end
    if reason == "stuck" then
        vlog(string.format("flee end reason=stuck sectors=%d gun=%s ring=%.1f",
            sectors or 0, tostring(gunMode == true), gunMode == true and FLEE.GUN_SECTOR_R or FLEE.SECTOR_R))
    else
        vlog(string.format("flee end clearFor=%d sectors=%d nearN=%d gun=%s ring=%.1f",
            clearFor or 0, sectors or 0, nearN or 0, tostring(gunMode == true), gunMode == true and FLEE.GUN_SECTOR_R or FLEE.SECTOR_R))
        vlog(string.format("flee lockout until=%d", M.fleeUntil))
    end
end

function BridgeMelee.fleeTick(body, red, mode, S, gunMode)
    local now = Bridge.time or 0
    local sectors = gunMode == true and (S.sectorNGun or 0) or (S.sectorN or 0)
    local nearN = S.nearN or 0
    local panicHold = gunMode == true and (S.g2 or 0) >= 2 and (S.pressN or 0) >= 2
    local separated = S.cx == nil or (S.centerDist or 0) >= FLEE.SECTOR_R
    if not panicHold and separated and sectors <= FLEE.EXIT_SECTORS and nearN < FLEE.EXIT_NEAR then
        if M.fleeClearAt == nil then M.fleeClearAt = now end
        local clearFor = now - M.fleeClearAt
        if clearFor >= FLEE.CLEAR_TICKS then
            BridgeMelee.fleeEnd(body, "clear", sectors, nearN, gunMode, clearFor)
            return false
        end
    elseif M.fleeClearAt ~= nil then
        M.fleeClearAt = nil
    end
    local bx, by = body:getX(), body:getY()
    if M.fleePathAt == nil then
        M.fleePathAt = now
        M.fleePathX, M.fleePathY = bx, by
    elseif now - M.fleePathAt >= FLEE.STUCK then
        local px, py = M.fleePathX or bx, M.fleePathY or by
        local moved = math.sqrt((bx - px) * (bx - px) + (by - py) * (by - py))
        if moved < 0.4 then
            M.fleeFails = (M.fleeFails or 0) + 1
            vlog(string.format("flee blocked reason=stuck moved=%.2f fails=%d", moved, M.fleeFails))
            M.fleeNext = 0
            if M.fleeFails >= FLEE.MAX_FAILS * 2 then
                BridgeMelee.fleeEnd(body, "stuck", sectors, nearN, gunMode)
                return false
            end
        else
            M.fleeFails = 0
        end
        M.fleePathAt = now
        M.fleePathX, M.fleePathY = bx, by
    end
    return BridgeFight.fleeTick(body, red, mode, S, gunMode)
end

local retreatTick
local vaultLandingSafe

local function approachTick(body, red, t, mode, item, range, d, modeName, now, S, ctx, closing)
    ctx = ctx or BridgeMelee.reachContext(range)
    local wallRange = range or 0
    local walled = d <= wallRange + ctx.attackGap and BridgeFight.wallBetween(body, t)
    if S ~= nil and BridgeDoors ~= nil and type(BridgeDoors.enclosureKey) == "function" then
        local bsq = body:getCurrentSquare()
        local bK = -1
        if bsq ~= nil then pcall(function() bK = BridgeDoors.enclosureKey(bsq) end) end
        local goalA = M.exitGoal
        local exitStand = goalA ~= nil and goalA.cornerClose == true and goalA.reached == true
            and goalA.kind == "exit" and goalA.standX ~= nil and not goalA.standDone
        local exitCommit = goalA ~= nil and goalA.kind == "exit" and goalA.reached ~= true
        local exitGo = exitCommit or exitStand
        local downedTarget = false
        do
            local clsD = BridgeFight.classifyTarget(t)
            downedTarget = clsD ~= nil and clsD.kind == "downed"
        end
        if (exitGo or (((S.n or 0) >= 2) and not downedTarget)) and (bK ~= -1 or exitGo) and retreatTick ~= nil then
            local any = 0
            local bld = nil
            if bK ~= -1 then
                local okBld, gotBld = pcall(BridgeDoors.buildingOf, bsq)
                if okBld then bld = gotBld else logErrorOnce("BridgeDoors.buildingOf", gotBld) end
            end
            if bld ~= nil then
                local opens = exteriorOpeningsFor(bld, math.floor(body:getZ()))
                any = opens ~= nil and #opens or 0
            end
            if SWMDevTrace ~= nil then
                local ctxIA = indoorDiag.ctx(body, red)
                local sigIA = tostring(bK) .. "|" .. tostring(bld) .. "|" .. tostring(any)
                    .. "|" .. tostring(ctxIA.redK) .. "|" .. tostring(M.phase)
                if M.indoorApproachSig ~= sigIA then
                    M.indoorApproachSig = sigIA
                    devTrace("melee.indoor_approach", {
                        bK = bK, bld = ctxIA.bld, any = any, room = ctxIA.room, cell = ctxIA.cell,
                        redK = ctxIA.redK, redRoom = ctxIA.redRoom, redCell = ctxIA.redCell,
                        phase = M.phase, n = S ~= nil and S.n or 0,
                        pressN = S ~= nil and S.pressN or 0, d = d,
                    })
                end
            end
            if (exitGo or any > 0) and retreatTick(body, red, t, mode, S, range, d, now) then return true end
        end
    end
    local P = M.pub
    if M.phase ~= "approach" then
        M.approachStuck = 0
        pcall(function() BridgeMove.stopPath(body) end)
        setPhase("approach", "target")
        BridgeMelee.publishFacade({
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
        BridgeMelee.blacklistBan(t, now)
        log(string.format("approach timeout: d=%.2f st=%s bump=%s path=%s elapsed=%.1f range=%.2f mode=%s walled=%s stuck=%d moved=%.2f hp=%.2f blacklistUntil=%.0f",
            d, tostring(t:getActionStateName()), tostring(body:getBumpType()), tostring(BridgeMove.pathResult),
            now - (P.approachStart or now), range or -1, tostring(modeName),
            tostring(walled), P.approachStuck or 0,
            math.sqrt((body:getX() - (P.approachX or body:getX())) ^ 2
                + (body:getY() - (P.approachY or body:getY())) ^ 2),
            t:getHealth(), now + BLACKLIST_TICKS))
        pcall(function() BridgeMove.stopPath(body) end)
        BridgeMelee.resetCombat(body, "approach timeout", "approach timeout, blacklisted")
        BridgeFight.clearAimBump(body, "approach timeout")
        return false
    end
    local adx = body:getX() - (P.approachX or body:getX())
    local ady = body:getY() - (P.approachY or body:getY())
    if math.sqrt(adx * adx + ady * ady) < STUCK_MOVE and not (closing ~= nil and closing > 0) then
        M.approachStuck = (M.approachStuck or 0) + 1
    else
        M.approachStuck = 0
        P.approachX, P.approachY, P.approachStart = body:getX(), body:getY(), now
    end
    if P.approachStuck ~= M.approachStuck then
        BridgeMelee.publishFacade({ approachStuck = M.approachStuck })
    end
    if (M.approachStuck or 0) >= STUCK_TICKS then
        pcall(function() BridgeMove.stopPath(body) end)
        BridgeFight.clearAimBump(body, "approach stuck")
        if retreatTick ~= nil and retreatTick(body, red, t, mode, S, range, d, now) then
            return true
        end
        BridgeMelee.blacklistBan(t, now)
        log(string.format("approach stuck: d=%.2f st=%s bump=%s path=%s elapsed=%.1f range=%.2f mode=%s walled=%s stuck=%d moved=%.2f hp=%.2f blacklistUntil=%.0f",
            d, tostring(t:getActionStateName()), tostring(body:getBumpType()), tostring(BridgeMove.pathResult),
            now - (P.approachStart or now), range or -1, tostring(modeName),
            tostring(walled), M.approachStuck or 0,
            math.sqrt((body:getX() - (P.approachX or body:getX())) ^ 2
                + (body:getY() - (P.approachY or body:getY())) ^ 2),
            t:getHealth(), now + BLACKLIST_TICKS))
        BridgeMelee.resetCombat(body, "approach stuck", "stuck approaching, blacklisted")
        return false
    end
    local hpNow = t:getHealth()
    local stKey = tostring(t:getActionStateName())
    local dKey = math.floor(d * 10 + 0.5) / 10
    local hpKey = math.floor((tonumber(hpNow) or 0) * 100 + 0.5) / 100
    if approachInfoLast == nil or P.targetInfo ~= approachInfoLast
            or approachInfoD ~= dKey or approachInfoHp ~= hpKey or approachInfoSt ~= stKey then
        local infoStr = string.format("d=%.1f hp=%.2f st=%s", d, hpNow, stKey)
        BridgeMelee.publishFacade({ targetInfo = infoStr })
        approachInfoLast, approachInfoD, approachInfoHp, approachInfoSt = infoStr, dKey, hpKey, stKey
    end
    if walled and P.info ~= "target behind wall" then
        BridgeMelee.publishFacade({ info = "target behind wall" })
    end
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
    pcall(BridgeMove.endFollowBump, body, "")
    pcall(BridgeMove.setCollide, body, true)
    local fenceHold = false
    if BridgeFight.vaultToward ~= nil then
        local vok, vwhy, vnear, vcone = true, nil, nil, nil
        if vaultLandingSafe ~= nil then vok, vwhy, vnear, vcone = vaultLandingSafe(body, t, S) end
        if vok then
            pcall(BridgeFight.vaultToward, body, t)
        elseif vwhy == "near" or vwhy == "cone" or vwhy == "not_free" or vwhy == "vault_unsafe" then
            fenceHold = true
        end
        if not vok and SWMDevTrace ~= nil and vwhy ~= "no_fence" and vwhy ~= "invalid" then
            local cellV = body:getCurrentSquare()
            local cellStrV = cellV ~= nil and string.format("%d,%d", cellV:getX(), cellV:getY()) or "nil"
            local sigV = tostring(t ~= nil and traceUnitId(t) or "t0") .. "|" .. cellStrV .. "|" .. tostring(vwhy)
            if M.vaultSkipSig ~= sigV then
                M.vaultSkipSig = sigV
                devTrace("melee.fence_vault", {
                    kind = "skip", why = vwhy, near = vnear, cone = vcone,
                    target = traceUnitId(t), body = traceUnitId(body),
                    bodyX = body:getX(), bodyY = body:getY(), cell = cellStrV,
                    targetX = t ~= nil and t:getX() or nil, targetY = t ~= nil and t:getY() or nil,
                })
            end
        end
    end
    if fenceHold then
        M.approachStuck = 0
        P.approachX, P.approachY, P.approachStart = body:getX(), body:getY(), now
        pcall(BridgeMove.stopPath, body)
        pcall(function() faceSoft(body, t, "fence_hold", 10) end)
        BridgeMelee.publishFacade({ info = "fence landing unsafe" })
        if SWMDevTrace ~= nil then
            local sigH = tostring(t ~= nil and traceUnitId(t) or "t0") .. "|" ..
                string.format("%.1f", body:getX()) .. "," .. string.format("%.1f", body:getY())
            if M.fenceHoldSig ~= sigH then
                M.fenceHoldSig = sigH
                devTrace("melee.decision", {
                    action = "approach_blocked", reason = "fence_landing_unsafe",
                    target = traceUnitId(t), body = traceUnitId(body),
                    d = d, bodyX = body:getX(), bodyY = body:getY(),
                    targetX = t ~= nil and t:getX() or nil, targetY = t ~= nil and t:getY() or nil,
                })
            end
        end
        return true
    end
    if d <= (range or 0) + ctx.approachStop then
        local okMove, errMove = pcall(approachMove, body, t, walled)
        if not okMove then logErrorOnce("approachMove", errMove) end
    else
        local okGo, errGo = pcall(goTowardTarget, body, t)
        if not okGo then logErrorOnce("goTowardTarget", errGo) end
    end
    if aim ~= nil then
        BridgeFight.plantWalkAim(body, aim, d)
    else
        BridgeFight.clearAimBump(body, aimReason)
    end
    if SWMDevTrace ~= nil then
        devTrace("melee.decision", {
            action = "approach", target = traceUnitId(t), body = traceUnitId(body),
            d = d, range = range, walled = walled == true, phase = M.phase,
            aimReason = aimReason, targetState = tostring(t:getActionStateName()),
            bodyX = body:getX(), bodyY = body:getY(), targetX = t:getX(), targetY = t:getY(),
        })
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

local function retreatClear(body, gx, gy, gz)
    if body == nil or gx == nil or gy == nil then return false end
    local bx, by = body:getX(), body:getY()
    local dx, dy = gx - bx, gy - by
    local len = math.sqrt(dx * dx + dy * dy)
    if len < 0.001 then return false end
    if not BridgeFight.footClear(body, gx, gy, gz) then return false end
    local probe = math.max(len, 0.85)
    local px, py = bx + dx / len * probe, by + dy / len * probe
    if not BridgeFight.footClear(body, px, py, gz) then return false end
    return true
end

local function clearRetreatPoint(body, red, t, mode, S, opts)
    if body == nil or red == nil or t == nil then return nil end
    local bx, by, bz = body:getX(), body:getY(), body:getZ()
    local ax, ay = bx - t:getX(), by - t:getY()
    local al = math.sqrt(ax * ax + ay * ay)
    if al < 0.001 then
        if S ~= nil then ax, ay = S.pushX or 1, S.pushY or 0
        else ax, ay = 1, 0 end
        al = math.sqrt(ax * ax + ay * ay)
        if al < 0.001 then ax, ay, al = 1, 0, 1 end
    end
    local rawax, raway = ax, ay
    ax, ay = ax / al, ay / al
    local rx, ry = red:getX(), red:getY()
    local leash = BridgeFight.footLeash(mode)
    if opts ~= nil and opts.routeExit == true then
        local pinBlocked = opts.pinBlocked
        local confined = opts.confined == true
        local indoor = opts.indoor == true
        local surroundMode = opts.surround == true
        local sub = tostring(t) .. "|" .. tostring(red) .. "|" .. tostring(S)
            .. "|" .. (pinBlocked ~= nil and "p" or "-") .. "|" .. (confined and "c" or "-") .. "|" .. (indoor and "i" or "-")
            .. "|" .. (surroundMode and "s" or "-")
        local memo = BridgeMemo
        if memo ~= nil and type(memo.getFor) == "function" and type(memo.k) == "function" then
            local pe, pw, ps, pn = 0, 0, 0, 0
            if pinBlocked ~= nil then
                if pinBlocked.E then pe = 1 end
                if pinBlocked.W then pw = 1 end
                if pinBlocked.S then ps = 1 end
                if pinBlocked.N then pn = 1 end
            end
            sub = memo.k(tostring(t), tostring(red), tostring(S), pinBlocked ~= nil and 1 or 0,
                pe, pw, ps, pn, confined and 1 or 0, indoor and 1 or 0, surroundMode and 1 or 0,
                math.floor(bx), math.floor(by), math.floor(bz))
        end
        local res = memoGetFor("melee.routeExit", body, sub, function()
        local routeLeash = leash
        if surroundMode then routeLeash = math.max(1.0, routeLeash - 1.0) end
        local tcx = surroundMode and S ~= nil and S.threatCx or nil
        local tcy = surroundMode and S ~= nil and S.threatCy or nil
        local tcn = surroundMode and S ~= nil and (S.threatN or 0) or 0
        local cx0 = surroundMode and tcx or (S ~= nil and S.cx or nil)
        local cy0 = surroundMode and tcy or (S ~= nil and S.cy or nil)
        local oldRedD = math.sqrt((bx - rx) ^ 2 + (by - ry) ^ 2)
        local oldCrowdD = cx0 ~= nil and math.sqrt((bx - cx0) ^ 2 + (by - cy0) ^ 2) or 0
        local wMin = surroundMode and 3.0 or 2.2
        local minCap = surroundMode and 5.0 or 3.2
        local wCrowd = surroundMode and 0.85 or 0.60
        local wRed = surroundMode and 0.0 or 0.35
        local wRad = surroundMode and 0.10 or 0.25
        local tightCorner = math.floor(bz) >= 1 or confined
        local minNeed = ((pinBlocked ~= nil) or tightCorner) and STAND_ATTACK_REACH or 1.5
        local indoorMinE = tightCorner and STAND_ATTACK_REACH or 2.0
        local bestX, bestY, bestScore, bestMin, bestOpen, bestRad, bestFront = nil, nil, nil, 0, 0, 0, 0
        local wantRows = SWMDevTrace ~= nil
        local diag = { point = 0, leash = 0, cand = 0, fit = 0, away = 0, path = 0, min = 0, open = 0,
            safe = 0, minNeed = minNeed, leashMax = routeLeash, rawax = rawax, raway = raway,
            surround = surroundMode, crowdCx = cx0, crowdCy = cy0, crowdN = tcn,
            rows = wantRows and {} or nil, rowN = 0 }
        local ef, efN = {}, 0
        if S ~= nil and S.enemies ~= nil then
            for i = 1, #S.enemies do
                local en = S.enemies[i]
                if en.z ~= nil and en.danger == true and en.downed ~= true then
                    local exx = en.x or en.z:getX()
                    local eyy = en.y or en.z:getY()
                    local fx, fy = 0, 0
                    pcall(function()
                        fx = tonumber(en.z:getForwardDirectionX()) or 0
                        fy = tonumber(en.z:getForwardDirectionY()) or 0
                    end)
                    local fl = math.sqrt(fx * fx + fy * fy)
                    if fl < 0.05 then
                        fx, fy = bx - exx, by - eyy
                        fl = math.sqrt(fx * fx + fy * fy)
                        if fl < 0.05 then fx, fy, fl = 0, 0, 1 end
                    end
                    efN = efN + 1
                    ef[efN] = { x = exx, y = eyy, fx = fx / fl, fy = fy / fl }
                end
            end
        end
        M.pinScan = diag
        local nRouteRadii = #ROUTE_EXIT_RADII + (opts.indoor == true and 1 or 0)
        local maxStdRad = ROUTE_EXIT_RADII[#ROUTE_EXIT_RADII]
        for ra = 0, 7 do
            local ang = ra * math.pi / 4
            local ux, uy = math.cos(ang), math.sin(ang)
            for ri = 1, nRouteRadii do
                local rad = ROUTE_EXIT_RADII[ri] or ROUTE_EXIT_INDOOR_EXTRA
                local cx, cy = BridgeFight.footPoint(body, ux, uy, rad)
                if cx == nil then
                    if wantRows then
                        diag.rowN = diag.rowN + 1
                        diag.rows[diag.rowN] = string.format("%d:%.1f point", ra, rad)
                    end
                else
                    diag.point = diag.point + 1
                    local lx, ly = cx - rx, cy - ry
                    if lx * lx + ly * ly > routeLeash * routeLeash then
                        if wantRows then
                            diag.rowN = diag.rowN + 1
                            diag.rows[diag.rowN] = string.format("%d:%.1f leash", ra, rad)
                        end
                    else
                        diag.leash = diag.leash + 1
                        local ddx, ddy = cx - bx, cy - by
                        local pt = BridgeMove.pointAt ~= nil and BridgeMove.pointAt(cx, cy, bz) or body
                        local fitPin = true
                        local clearPin = false
                        if pinBlocked ~= nil and not confined then
                            if pinBlocked.E then clearPin = false; pcall(function() clearPin = BridgeMove.lineClear(pt, cx + 1.4, cy, bz) == true end); if not clearPin then fitPin = false end end
                            if pinBlocked.W then clearPin = false; pcall(function() clearPin = BridgeMove.lineClear(pt, cx - 1.4, cy, bz) == true end); if not clearPin then fitPin = false end end
                            if pinBlocked.S then clearPin = false; pcall(function() clearPin = BridgeMove.lineClear(pt, cx, cy + 1.4, bz) == true end); if not clearPin then fitPin = false end end
                            if pinBlocked.N then clearPin = false; pcall(function() clearPin = BridgeMove.lineClear(pt, cx, cy - 1.4, bz) == true end); if not clearPin then fitPin = false end end
                        end
                        if fitPin then diag.fit = diag.fit + 1 end
                        local awayOk = true
                        if pinBlocked ~= nil and not confined and fitPin then
                            local cax, cay = rawax + ddx, raway + ddy
                            local tap = math.abs(cax) - math.abs(cay)
                            if tap >= 0 then
                                if cax >= 0 then clearPin = false; pcall(function() clearPin = BridgeMove.lineClear(pt, cx + 1.4, cy, bz) == true end)
                                else clearPin = false; pcall(function() clearPin = BridgeMove.lineClear(pt, cx - 1.4, cy, bz) == true end) end
                            else
                                if cay >= 0 then clearPin = false; pcall(function() clearPin = BridgeMove.lineClear(pt, cx, cy + 1.4, bz) == true end)
                                else clearPin = false; pcall(function() clearPin = BridgeMove.lineClear(pt, cx, cy - 1.4, bz) == true end) end
                            end
                            if not clearPin then awayOk = false end
                        end
                        if awayOk then diag.away = diag.away + 1 end
                        local minE = 99
                        local frontN = 0
                        for i = 1, efN do
                            local en = ef[i]
                            local edx, edy = cx - en.x, cy - en.y
                            local de = math.sqrt(edx * edx + edy * edy)
                            if de < minE then minE = de end
                            if de > 0.05 and de <= ROUTE_FRONT_RANGE then
                                local dot = (edx * en.fx + edy * en.fy) / de
                                if dot >= ROUTE_FRONT_DOT then frontN = frontN + 1 end
                            end
                        end
                        if frontN == 0 then diag.safe = diag.safe + 1 end
                        local okPath = true
                        if BridgeMove ~= nil and type(BridgeMove.lineClear) == "function" then
                            local okP1, c1 = pcall(BridgeMove.lineClear, body, bx + ddx * 0.35, by + ddy * 0.35, bz)
                            if not okP1 or c1 ~= true then okPath = false end
                            if okPath then
                                local okP2, c2 = pcall(BridgeMove.lineClear, body, bx + ddx * 0.65, by + ddy * 0.65, bz)
                                if not okP2 or c2 ~= true then okPath = false end
                            end
                        end
                        if okPath then diag.path = diag.path + 1 end
                        if minE >= minNeed then diag.min = diag.min + 1 end
                        local rowStage = "fit"
                        if fitPin then
                            rowStage = "away"
                            if awayOk then
                                rowStage = "path"
                                if okPath then
                                    rowStage = "min"
                                    if minE >= minNeed then rowStage = "cand" end
                                end
                            end
                        end
                        local rowOpen, rowScore = nil, nil
                        if fitPin and awayOk and okPath and minE >= minNeed then
                            diag.cand = diag.cand + 1
                            local openN = 0
                            if BridgeMove.pointAt ~= nil then
                                for _, cd in ipairs(CARDINAL_DIRS) do
                                    local okC, gotC = pcall(BridgeMove.lineClear, pt, cx + cd[1] * 1.2, cy + cd[2] * 1.2, bz)
                                    if okC and gotC == true then openN = openN + 1 end
                                end
                            end
                            rowOpen = openN
                            rowStage = openN >= 3 and "cand" or "open"
                            local indoorUnsafe = opts.indoor == true and (frontN > 0 or minE < indoorMinE)
                            if openN >= 3 and not indoorUnsafe then
                                diag.open = diag.open + 1
                                local newRedD = math.sqrt((cx - rx) ^ 2 + (cy - ry) ^ 2)
                                local newCrowdD = cx0 ~= nil and math.sqrt((cx - cx0) ^ 2 + (cy - cy0) ^ 2) or 0
                                local sc = math.min(minE, minCap) * wMin + openN * 0.30
                                    + (newCrowdD - oldCrowdD) * wCrowd + (oldRedD - newRedD) * wRed
                                    + rad * wRad - frontN * 4.0
                                rowScore = sc
                                local allowPick = rad <= maxStdRad or bestX == nil or (bestRad or 0) > maxStdRad
                                if allowPick and (bestScore == nil or sc > bestScore) then
                                    bestX, bestY, bestScore, bestMin, bestOpen, bestRad, bestFront = cx, cy, sc, minE, openN, rad, frontN
                                end
                            end
                        end
                        if wantRows then
                            diag.rowN = diag.rowN + 1
                            diag.rows[diag.rowN] = string.format("%d:%.1f %s fit=%s away=%s path=%s minE=%.2f open=%s front=%d score=%s",
                                ra, rad, rowStage, tostring(fitPin), tostring(awayOk), tostring(okPath), minE,
                                tostring(rowOpen or "-"), frontN, rowScore ~= nil and string.format("%.2f", rowScore) or "-")
                        end
                    end
                end
            end
        end
        diag.ok = bestX ~= nil
        diag.rad, diag.bestMin, diag.bestOpen, diag.bestScore, diag.bestFront =
            bestRad, bestMin, bestOpen, bestScore, bestFront
        return { bestX, bestY, bestRad, bestMin, bestOpen }
        end, MEMO_TICK)
        if res == nil or res[1] == nil then return nil end
        return res[1], res[2], res[3], res[4], res[5]
    end
    local base = math.atan2(ay, ax)
    local probes = RETREAT_PROBES
    local angles = RETREAT_ANGLES
    local bestX, bestY, bestProbe, bestScore = nil, nil, nil, nil
    for pi = 1, #probes do
        local probe = probes[pi]
        for ai = 1, #angles do
            local a = base + angles[ai] * math.pi / 180
            local dx, dy = math.cos(a), math.sin(a)
            local px, py = BridgeFight.footPoint(body, dx, dy, probe)
            if px ~= nil then
                local lx, ly = px - rx, py - ry
                if lx * lx + ly * ly <= leash * leash then
                    local openN = 0
                    if BridgeMove ~= nil and BridgeMove.pointAt ~= nil and BridgeMove.lineClear ~= nil then
                        local pt = BridgeMove.pointAt(px, py, bz)
                        for _, cd in ipairs(CARDINAL_DIRS) do
                            local okC, gotC = pcall(BridgeMove.lineClear, pt, px + cd[1] * 1.2, py + cd[2] * 1.2, bz)
                            if okC and gotC == true then openN = openN + 1 end
                        end
                    end
                    local score = openN * 2.0 + probe - ai * 0.15
                    if bestScore == nil or score > bestScore then
                        bestX, bestY, bestProbe, bestScore = px, py, probe, score
                    end
                end
            end
        end
    end
    if bestX ~= nil then return bestX, bestY, bestProbe end
    return nil
end

local function nearestCloseEnemy(S, limit)
    if S == nil or S.enemies == nil then return nil end
    local best, bestD = nil, limit or 2.0
    for i = 1, #S.enemies do
        local e = S.enemies[i]
        if e.z ~= nil and e.danger == true and e.downed ~= true and e.dSelf ~= nil and e.dSelf < bestD then
            best, bestD = e.z, e.dSelf
        end
    end
    return best, bestD
end

local function pinProbeRaw(body, t, gz, bK0)
    local blocked = nil
    local nearBlocked = nil
    if BridgeMove ~= nil and type(BridgeMove.lineClear) == "function" then
        local bE, bW, bS, bN = false, false, false, false
        local bxP, byP = body:getX(), body:getY()
        pcall(function() bE = BridgeMove.lineClear(body, bxP + 1.4, byP, gz) ~= true end)
        pcall(function() bW = BridgeMove.lineClear(body, bxP - 1.4, byP, gz) ~= true end)
        pcall(function() bS = BridgeMove.lineClear(body, bxP, byP + 1.4, gz) ~= true end)
        pcall(function() bN = BridgeMove.lineClear(body, bxP, byP - 1.4, gz) ~= true end)
        if bE or bW or bS or bN then
            nearBlocked = { E = bE, W = bW, S = bS, N = bN }
            blocked = { E = bE, W = bW, S = bS, N = bN }
        end
    end
    local confined = t ~= nil and blocked ~= nil and (blocked.E or blocked.W) and (blocked.S or blocked.N)
    local pinBlocked = nil
    if t ~= nil then
        local pax, pay = body:getX() - t:getX(), body:getY() - t:getY()
        local anyPin = false
        local pb = {}
        if blocked ~= nil then
            if pax > 0.05 and blocked.E then pb.E = true; anyPin = true end
            if pax < -0.05 and blocked.W then pb.W = true; anyPin = true end
            if pay > 0.05 and blocked.S then pb.S = true; anyPin = true end
            if pay < -0.05 and blocked.N then pb.N = true; anyPin = true end
        end
        local farOk = bK0 == -1
        if not farOk and nearBlocked ~= nil and not confined then
            local nearXAxis = nearBlocked.E or nearBlocked.W
            local nearYAxis = nearBlocked.S or nearBlocked.N
            farOk = (nearXAxis and not nearYAxis) or (nearYAxis and not nearXAxis)
        end
        if farOk and BridgeMove ~= nil and type(BridgeMove.lineClear) == "function" then
            local farLen = (bK0 == -1) and 2.8 or 3.4
            local far = false
            local wpx, wpy = nil, nil
            local farX = false
            if bK0 == -1 then
                farX = math.abs(pax) >= math.abs(pay)
                if farX then
                    if pax > 0.05 then wpx, wpy = body:getX() + farLen, body:getY()
                    elseif pax < -0.05 then wpx, wpy = body:getX() - farLen, body:getY() end
                else
                    if pay > 0.05 then wpx, wpy = body:getX(), body:getY() + farLen
                    elseif pay < -0.05 then wpx, wpy = body:getX(), body:getY() - farLen end
                end
            elseif nearBlocked ~= nil then
                local nearXAxis = nearBlocked.E or nearBlocked.W
                local nearYAxis = nearBlocked.S or nearBlocked.N
                if nearYAxis and not nearXAxis then
                    farX = true
                    if pax > 0.05 then wpx, wpy = body:getX() + farLen, body:getY()
                    elseif pax < -0.05 then wpx, wpy = body:getX() - farLen, body:getY() end
                elseif nearXAxis and not nearYAxis then
                    farX = false
                    if pay > 0.05 then wpx, wpy = body:getX(), body:getY() + farLen
                    elseif pay < -0.05 then wpx, wpy = body:getX(), body:getY() - farLen end
                end
            end
            if wpx ~= nil then
                pcall(function() far = BridgeMove.lineClear(body, wpx, wpy, gz) ~= true end)
            end
            if far then
                if blocked == nil then
                    if nearBlocked ~= nil then
                        blocked = { E = nearBlocked.E, W = nearBlocked.W, S = nearBlocked.S, N = nearBlocked.N }
                    else
                        blocked = { E = false, W = false, S = false, N = false }
                    end
                end
                if farX then
                    if pax > 0.05 then blocked.E = true else blocked.W = true end
                else
                    if pay > 0.05 then blocked.S = true else blocked.N = true end
                end
                anyPin = true
            end
        end
        if anyPin then
            pb = {}
            if blocked ~= nil then
                if pax > 0.05 and blocked.E then pb.E = true end
                if pax < -0.05 and blocked.W then pb.W = true end
                if pay > 0.05 and blocked.S then pb.S = true end
                if pay < -0.05 and blocked.N then pb.N = true end
            end
            pinBlocked = pb
        end
    end
    local blkKey = blocked ~= nil and ((blocked.E and "E" or "") .. (blocked.W and "W" or "")
        .. (blocked.S and "S" or "") .. (blocked.N and "N" or "")) or ""
    local pinKey = pinBlocked ~= nil and ((pinBlocked.E and "E" or "") .. (pinBlocked.W and "W" or "")
        .. (pinBlocked.S and "S" or "") .. (pinBlocked.N and "N" or "")) or "none"
    return blocked, confined, pinBlocked, blkKey, pinKey
end

local function pinProbe(body, t, gz, bK0)
    local sub = tostring(t) .. "|" .. tostring(bK0) .. "|" .. tostring(gz)
    local memo = BridgeMemo
    if memo ~= nil and type(memo.getFor) == "function" and type(memo.k) == "function" and body ~= nil then
        sub = memo.k(tostring(t), bK0, gz, math.floor(body:getX()), math.floor(body:getY()), math.floor(body:getZ()))
    end
    local res = memoGetFor("melee.pin", body, sub, function()
        local blocked, confined, pinBlocked, blkKey, pinKey = pinProbeRaw(body, t, gz, bK0)
        return { blocked, confined, pinBlocked, blkKey, pinKey }
    end, MEMO_TICK)
    if res == nil then return nil, false, nil, nil, nil end
    return res[1], res[2], res[3], res[4], res[5]
end

local function surroundDanger(body, S, bK)
    if body == nil or S == nil or S.enemies == nil then return false end
    if bK ~= nil and bK ~= -1 then return false end
    local bz = tonumber(body:getZ()) or 0
    if bz < -0.5 or bz >= 0.5 then return false end
    if (S.pressN or 0) < FLEE.ENTER_PRESS then return false end
    if (S.ringCount or 0) < 3 or (S.ringOctants or 0) < 3 then return false end
    if (S.ringMaxGap or 8) > 3 then return false end
    return true
end

local function fenceCrowdN(S, radius)
    local n = 0
    if S == nil or S.enemies == nil then return n end
    for i = 1, #S.enemies do
        local en = S.enemies[i]
        if en.z ~= nil and en.kind == "standing" and en.downed ~= true and en.npc ~= true
                and (en.dSelf or 99) <= radius then
            n = n + 1
        end
    end
    return n
end

local function vaultLandingSafeImpl(body, t, S)
    if body == nil or t == nil or BridgeMove == nil then return false, "invalid" end
    if type(BridgeMove.edgeBetween) ~= "function" or type(BridgeMove.vaultSafe) ~= "function" then
        return false, "invalid"
    end
    local cur = body:getCurrentSquare()
    local cell = getCell()
    if cur == nil or cell == nil then return false, "invalid" end
    local dx, dy = t:getX() - body:getX(), t:getY() - body:getY()
    if math.abs(dx) < 0.05 and math.abs(dy) < 0.05 then return false, "invalid" end
    local sx, sy = 0, 0
    if math.abs(dx) >= math.abs(dy) then sx = (dx >= 0) and 1 or -1 else sy = (dy >= 0) and 1 or -1 end
    local ahead = cell:getGridSquare(cur:getX() + sx, cur:getY() + sy, cur:getZ())
    if ahead == nil then return false, "no_fence" end
    local kind = nil
    pcall(function() kind = BridgeMove.edgeBetween(body, cur, ahead) end)
    if kind ~= "fence" then return false, "no_fence" end
    local safe = false
    pcall(function() safe = BridgeMove.vaultSafe(body, cur, ahead) == true end)
    if not safe then return false, "vault_unsafe" end
    local free = false
    pcall(function() free = ahead:isFree(false) == true end)
    if not free then return false, "not_free" end
    local tx, ty = ahead:getX() + 0.5, ahead:getY() + 0.5
    local landSafe, whyL, nearD, coneN = BridgeMove.fenceLandingCheck(tx, ty, S)
    if not landSafe then return false, whyL, nearD, coneN end
    return true, "ok", nearD, coneN
end
vaultLandingSafe = function(body, t, S)
    local sub = tostring(t) .. "|" .. tostring(S)
    local memo = BridgeMemo
    if memo ~= nil and type(memo.getFor) == "function" and type(memo.k) == "function" and body ~= nil then
        sub = memo.k(tostring(t), tostring(S), math.floor(body:getX()), math.floor(body:getY()), math.floor(body:getZ()))
    end
    local res = memoGetFor("melee.vault", body, sub, function()
        local ok, why, nearD, coneN = vaultLandingSafeImpl(body, t, S)
        return { ok, why, nearD, coneN }
    end, MEMO_TICK)
    if res == nil then return false, "invalid" end
    return res[1], res[2], res[3], res[4]
end

local function scanFenceEscapeRaw(body, t, S, wantDiag)
    local rows = nil
    local best, bestGain = nil, nil
    local cell = getCell()
    local cur = body:getCurrentSquare()
    if cell == nil or cur == nil then return best, bestGain, rows end
    local cz = cur:getZ()
    local bx, by = body:getX(), body:getY()
    if wantDiag then rows = {} end
    for _, e in ipairs(CARDINAL_DIRS) do
        local nx, ny = cur:getX() + e[1], cur:getY() + e[2]
        local nextSq = cell:getGridSquare(nx, ny, cz)
        if nextSq ~= nil then
            local edgeKind = nil
            pcall(function() edgeKind = BridgeMove.edgeBetween(body, cur, nextSq) end)
            if edgeKind == "fence" then
                local tx, ty = nx + 0.5, ny + 0.5
                local safe, beyond, free = false, false, false
                pcall(function() safe = BridgeMove.vaultSafe(body, cur, nextSq) == true end)
                pcall(function() beyond = BridgeMove.beyondEdge(cur, nextSq, tx, ty, 0) == true end)
                pcall(function() free = nextSq:isFree(false) == true end)
                local okZ, gain = false, nil
                local landSafe, whyL, nearD, coneN, dangerN = BridgeMove.fenceLandingCheck(tx, ty, S)
                if safe and beyond and free then
                    local okZv = true
                    local gainV = nil
                    if S ~= nil and S.enemies ~= nil then
                        for i = 1, #S.enemies do
                            local en = S.enemies[i]
                            local ez = en.z
                            if ez ~= nil and en.kind == "standing" then
                                local oldD = math.sqrt((ez:getX() - bx) ^ 2 + (ez:getY() - by) ^ 2)
                                local newD = math.sqrt((ez:getX() - tx) ^ 2 + (ez:getY() - ty) ^ 2)
                                local g2 = newD - oldD
                                if g2 < 0.5 then okZv = false end
                                if gainV == nil or g2 < gainV then gainV = g2 end
                            end
                        end
                    end
                    okZ = okZv and gainV ~= nil
                    gain = gainV
                    if okZ and landSafe and (bestGain == nil or gain > bestGain) then
                        best = { x = tx, y = ty, z = cz, from = cur, to = nextSq }
                        bestGain = gain
                    end
                end
                if wantDiag then
                    local dirName = "N"
                    if e[1] > 0 then dirName = "E"
                    elseif e[1] < 0 then dirName = "W"
                    elseif e[2] > 0 then dirName = "S" end
                    rows[#rows + 1] = string.format(
                        "%s:%d,%d edge=%s safe=%s beyond=%s free=%s near=%s cone=%d danger=%d gain=%s okZ=%s land=%s",
                        dirName, nx, ny, tostring(edgeKind), tostring(safe), tostring(beyond), tostring(free),
                        nearD >= 1e6 and "99" or string.format("%.2f", nearD), coneN, dangerN,
                        gain ~= nil and string.format("%.2f", gain) or "nil", tostring(okZ), tostring(landSafe))
                end
            end
        end
    end
    return best, bestGain, rows
end

local function scanFenceEscape(body, t, S, wantDiag)
    local cur = body ~= nil and body:getCurrentSquare() or nil
    local wx, wy = cur ~= nil and cur:getX() or -9999, cur ~= nil and cur:getY() or -9999
    local sub = tostring(t) .. "|" .. tostring(S) .. "|" .. tostring(wx) .. "|" .. tostring(wy)
        .. "|" .. (wantDiag and "1" or "0")
    local memo = BridgeMemo
    if memo ~= nil and type(memo.getFor) == "function" and type(memo.k) == "function" and body ~= nil then
        sub = memo.k(tostring(t), tostring(S), wx, wy, wantDiag and 1 or 0,
            math.floor(body:getX()), math.floor(body:getY()), math.floor(body:getZ()))
    end
    local res = memoGetFor("melee.fence", body, sub, function()
        local best, gain, rows = scanFenceEscapeRaw(body, t, S, wantDiag)
        return { best, gain, rows }
    end, MEMO_TICK)
    if res == nil then return nil, nil, nil end
    return res[1], res[2], res[3]
end

local function setMeleeStepRecord(t, gx, gy, gz, why, threatX, threatY)
    BridgeFight.stepOwner = "melee"
    BridgeFight.stepGoalX, BridgeFight.stepGoalY, BridgeFight.stepGoalZ = gx, gy, gz
    BridgeFight.stepTarget = t
    BridgeFight.stepWhy = why
    if threatX ~= nil and threatY ~= nil then
        BridgeFight.stepThreatX, BridgeFight.stepThreatY = threatX, threatY
    end
end

local function tryFenceEscape(body, t, S, now, pinned)
    if S == nil or BridgeFight.stepWhy == "escape" or M.escapePathAt ~= nil then return false end
    if BridgeMove == nil or type(BridgeMove.edgeBetween) ~= "function"
            or type(BridgeMove.vaultSafe) ~= "function" or type(BridgeMove.askClimb) ~= "function" then
        return false
    end
    local pressed = (S.n or 0) >= 2 and (S.crowded == true or (S.pressN or 0) >= 1)
    local early = pinned == true and fenceCrowdN(S, FENCE_CROWD_RANGE) >= FENCE_CROWD_MIN
    if not pressed and not early then return false end
    local best, bestGain, rows = scanFenceEscape(body, t, S, SWMDevTrace ~= nil)
    if best == nil then return false end
    clearOwnedPose(body, false)
    pcall(function() BridgeMove.stopPath(body) end)
    pcall(function() body:faceLocationF(best.x, best.y) end)
    if SWMDevTrace ~= nil then
        devTrace("melee.facing", {
            why = "escape_fence", target = traceUnitId(t), body = traceUnitId(body),
            x = best.x, y = best.y, bodyX = body:getX(), bodyY = body:getY(),
        })
    end
    local okAsk = false
    pcall(function() okAsk = BridgeMove.askClimb(body, "fence", nil) == true end)
    if not (okAsk and BridgeMove.pendingClimb ~= nil) then return false end
    local dir = nil
    pcall(function()
        if BridgeMove.stepDir ~= nil then dir = BridgeMove.stepDir(best.from, best.to) end
    end)
    if dir ~= nil then BridgeMove.pendingClimb.dir = dir end
    M.escapePathAt = now
    M.escapePathX, M.escapePathY = body:getX(), body:getY()
    M.escapeAsn = nil
    setMeleeStepRecord(t, best.x, best.y, best.z, "escape")
    BridgeFight.stepStart = now
    BridgeFight.stepUntil = now + 120
    BridgeMelee.publishFacade({ state = "step", info = string.format("escape fence %.1f", bestGain) })
    setPhase("retreat_move", "fence escape")
    log(string.format("escape fence start from=%d,%d to=%d,%d goal=%.1f,%.1f gain=%.2f body=%.2f,%.2f",
        best.from:getX(), best.from:getY(), best.to:getX(), best.to:getY(),
        best.x, best.y, bestGain, body:getX(), body:getY()))
    if SWMDevTrace ~= nil then
        devTrace("melee.fence_escape", {
            kind = "start", body = traceUnitId(body), target = traceUnitId(t),
            bodyX = body:getX(), bodyY = body:getY(),
            fromX = best.from:getX(), fromY = best.from:getY(),
            toX = best.to:getX(), toY = best.to:getY(),
            goalX = best.x, goalY = best.y, gain = bestGain,
            dir = dir, pinned = pinned == true, early = early == true,
            n = S.n or 0, pressN = S.pressN or 0,
            crowded = S.crowded == true, crowdN = fenceCrowdN(S, FENCE_CROWD_RANGE), rows = rows,
        })
    end
    pcall(function() BridgeMove.climbStep(body) end)
    return true
end

local function stairSquareText(body)
    local sq = nil
    local x, y, z = nil, nil, nil
    pcall(function()
        sq = body:getCurrentSquare()
        if sq ~= nil then x, y, z = sq:getX(), sq:getY(), sq:getZ() end
    end)
    if sq == nil then return "nil" end
    return string.format("%d,%d,%d", x or -1, y or -1, z or -1)
end

local function stairDownTrack(body, cand, now, t, blkKey, confined, pinKey)
    local sd = (M.stairStep ~= nil and M.stairStep.mode == "down") and M.stairStep or nil
    local bzNow = body:getZ()
    local bsq = nil
    pcall(function() bsq = body:getCurrentSquare() end)
    local sqz = nil
    local onStairSq = false
    if bsq ~= nil then
        pcall(function() sqz = bsq:getZ() end)
        pcall(function() onStairSq = bsq.HasStairs ~= nil and bsq:HasStairs() == true end)
    end
    if sd == nil then
        sd = { mode = "down", cand = cand, key = cand.key, started = now, tick0 = Bridge ~= nil and Bridge.tick or 0,
            stage = nil, topStairX = cand.topStairX, topStairY = cand.topStairY,
            bottomX = cand.bottomX, bottomY = cand.bottomY, bottomZ = cand.bottomZ,
            dirX = cand.dirX, dirY = cand.dirY, topZ = cand.z0, lowZ = cand.z1,
            entryLogged = false, floorLogged = false, bottomLogged = false, stepSig = nil }
        M.stairStep = sd
    end
    sd.cand = cand
    sd.paused = false
    if cand.faceX ~= nil then
        sd.faceX, sd.faceY = cand.faceX, cand.faceY
        sd.faceZ, sd.faceId = cand.faceZ, cand.faceId
    end
    if cand.topStairX ~= nil then
        sd.topStairX, sd.topStairY = cand.topStairX, cand.topStairY
        sd.dirX, sd.dirY = cand.dirX, cand.dirY
        sd.bottomX, sd.bottomY, sd.bottomZ = cand.bottomX, cand.bottomY, cand.bottomZ or 0
    end
    local sqText = stairSquareText(body)
    local sig = string.format("%s|%s|%d|%d|%s", tostring(cand.key), tostring(cand.stage),
        cand.x ~= nil and math.floor(cand.x) or -1, cand.y ~= nil and math.floor(cand.y) or -1,
        tostring(cand.idx))
    if sd.stepSig ~= sig then
        local prevStage, prevKey = sd.stage, sd.key
        sd.stepSig, sd.stage, sd.key = sig, cand.stage, cand.key
        stairDownRejSig = nil
        local fpose = nil
        pcall(function() fpose = BridgeFight.stepBump end)
        local facingOff = nil
        local faceX, faceY = sd.faceX, sd.faceY
        if faceX == nil and t ~= nil then faceX, faceY = t:getX(), t:getY() end
        if faceX ~= nil then facingOff = faceOff(body, faceX, faceY) end
        log(string.format("stair step start body=%.2f,%.2f,z=%.2f sq=%s stage=%s goal=%.2f,%.2f,%.2f key=%s minFoe=%.2f away=%.2f threatD=%.2f->%.2f dir=%.0f,%.0f back=true mode=descent idx=%s threat=%.2f,%.2f face=%s crowd=%s,%s",
            body:getX(), body:getY(), bzNow, sqText, cand.stage, cand.x, cand.y, cand.z, tostring(cand.key),
            cand.minFoe, cand.awayDot, cand.threatD, cand.newThreatD, cand.dirX, cand.dirY,
            tostring(cand.idx), cand.threatX or -1, cand.threatY or -1, tostring(cand.faceId),
            cand.crowdX ~= nil and string.format("%.2f", cand.crowdX) or "-",
            cand.crowdY ~= nil and string.format("%.2f", cand.crowdY) or "-"))
        if SWMDevTrace ~= nil then
            devTrace("melee.stair", {
                kind = "step_start", mode = "descent", body = traceUnitId(body), target = traceUnitId(t),
                bodyX = body:getX(), bodyY = body:getY(), bodyZ = bzNow, bodySquare = sqText,
                key = cand.key, stage = cand.stage, goalX = cand.x, goalY = cand.y, goalZ = cand.z,
                topStairX = cand.topStairX, topStairY = cand.topStairY,
                landingX = cand.landX, landingY = cand.landY, landingZ = cand.landZ,
                z0 = cand.z0, z1 = cand.z1, dirX = cand.dirX, dirY = cand.dirY,
                entryDist = cand.entryDist, minFoe = cand.minFoe,
                bodyThreatD = cand.threatD, stepThreatD = cand.newThreatD, awayDot = cand.awayDot,
                clearance = "dest_free|stair_floor|enemy_clear", reason = cand.reason,
                backwards = true, pose = "melee_step", facing = "target", stepBump = fpose,
                facingOff = facingOff, prevStage = prevStage, prevKey = prevKey,
                replan = prevStage ~= nil, blocked = blkKey or "", confined = confined == true,
                pin = pinKey or "none", phase = M.phase, idx = cand.idx,
                threatX = cand.threatX, threatY = cand.threatY, refSrc = cand.refSrc,
                faceX = cand.faceX, faceY = cand.faceY, faceId = cand.faceId,
                faceTarget = t ~= nil and cand.faceId ~= nil and cand.faceId == traceUnitId(t) or false,
                crowdX = cand.crowdX, crowdY = cand.crowdY, scanLayer = cand.scanLayer,
            })
        end
    end
    if not sd.entryLogged and (onStairSq or (cand.idx or 0) >= 1) then
        sd.entryLogged = true
        log(string.format("stair entry body=%.2f,%.2f,z=%.2f sq=%s z1=%d mode=descent key=%s",
            body:getX(), body:getY(), bzNow, sqText, cand.z1 or 0, tostring(cand.key)))
        if SWMDevTrace ~= nil then
            devTrace("melee.stair", {
                kind = "entry", mode = "descent", body = traceUnitId(body), target = traceUnitId(t),
                bodyX = body:getX(), bodyY = body:getY(), bodyZ = bzNow, square = sqText,
                z0 = cand.z0, z1 = cand.z1, key = cand.key, topStairX = cand.topStairX,
                topStairY = cand.topStairY, landingX = cand.landX, landingY = cand.landY,
                landingZ = cand.landZ, onStair = onStairSq == true, sqZ = sqz,
            })
        end
    end
    if not sd.floorLogged and bzNow <= 0.5 then
        sd.floorLogged = true
        log(string.format("stair floor body=%.2f,%.2f,z=%.2f sq=%s from=%s to=%s mode=descent",
            body:getX(), body:getY(), bzNow, sqText, tostring(cand.z0 or 1), tostring(cand.z1 or 0)))
        if SWMDevTrace ~= nil then
            devTrace("melee.stair", {
                kind = "floor", mode = "descent", body = traceUnitId(body), target = traceUnitId(t),
                bodyX = body:getX(), bodyY = body:getY(), bodyZ = bzNow, square = sqText,
                fromFloor = cand.z0, toFloor = cand.z1, key = cand.key, stage = cand.stage,
                backwards = true, pose = "melee_step", facing = "target",
            })
        end
    end
    return sd
end

local function stairDownBottom(body, cand, now)
    local sd = (M.stairStep ~= nil and M.stairStep.mode == "down") and M.stairStep or nil
    local bzNow = body:getZ()
    local sqText = stairSquareText(body)
    local elapsed = sd ~= nil and sd.started ~= nil and (now - sd.started) or nil
    local keyNow = cand ~= nil and cand.key or (sd ~= nil and sd.key)
    log(string.format("stair bottom body=%.2f,%.2f,%.2f sq=%s key=%s elapsed=%s",
        body:getX(), body:getY(), bzNow, sqText, tostring(keyNow),
        elapsed ~= nil and string.format("%.2f", elapsed / 60) or "-"))
    if SWMDevTrace ~= nil then
        devTrace("melee.stair", {
            kind = "bottom", mode = "descent", body = traceUnitId(body),
            bodyX = body:getX(), bodyY = body:getY(), bodyZ = bzNow, square = sqText,
            key = keyNow, bottomX = cand ~= nil and cand.bottomX or nil,
            bottomY = cand ~= nil and cand.bottomY or nil,
            bottomZ = cand ~= nil and cand.bottomZ or 0,
            elapsed = elapsed, startTick = sd ~= nil and sd.tick0 or nil,
            tick = Bridge ~= nil and Bridge.tick or nil,
        })
    end
    M.stairBottomAt = now
    if cand ~= nil and cand.bottomX ~= nil then
        M.stairBottomX, M.stairBottomY = cand.bottomX, cand.bottomY
        M.stairBottomZ = cand.bottomZ or 0
    elseif sd ~= nil then
        M.stairBottomX, M.stairBottomY = sd.bottomX, sd.bottomY
        M.stairBottomZ = sd.bottomZ or 0
    end
end

local function stairDownCheckBottom(body, now)
    local sd = (M.stairStep ~= nil and M.stairStep.mode == "down") and M.stairStep or nil
    if sd == nil or body == nil then return false end
    if body:getZ() > 0.1 then return false end
    local topCx, topCy = (sd.topStairX or 0) + 0.5, (sd.topStairY or 0) + 0.5
    local rel = (body:getX() - topCx) * (sd.dirX or 1) + (body:getY() - topCy) * (sd.dirY or 0)
    if rel < 2.55 then return false end
    stairDownBottom(body, { key = sd.key, bottomX = sd.bottomX, bottomY = sd.bottomY,
        bottomZ = sd.bottomZ }, now)
    M.stairStep = nil
    return true
end

stairBottomHold = function(body, now)
    if M.stairBottomAt == nil or M.stairBottomAt <= 0 then return false end
    if now - M.stairBottomAt > STAIR_BOTTOM_WINDOW then
        M.stairBottomAt = 0
        M.stairBottomX, M.stairBottomY, M.stairBottomZ = nil, nil, 0
        return false
    end
    if body == nil or body:getZ() > 0.15 then return false end
    if M.stairBottomX ~= nil then
        local dx, dy = body:getX() - M.stairBottomX, body:getY() - M.stairBottomY
        if dx * dx + dy * dy > STAIR_BOTTOM_RADIUS * STAIR_BOTTOM_RADIUS then return false end
    end
    return true
end

local function stairFaceBias(bx, by, fx, fy, ix, iy, maxBias)
    local vx, vy = fx - bx, fy - by
    local vl = math.sqrt(vx * vx + vy * vy)
    if vl < 0.001 then return fx, fy end
    local il = math.sqrt(ix * ix + iy * iy)
    if il < 0.001 then return fx, fy end
    local aV = math.atan2(vy, vx)
    local aI = math.atan2(iy / il, ix / il)
    local diff = aI - aV
    while diff > math.pi do diff = diff - 2 * math.pi end
    while diff < -math.pi do diff = diff + 2 * math.pi end
    if math.abs(diff) <= maxBias then return fx, fy end
    local rot = diff > 0 and maxBias or -maxBias
    local aN = aV + rot
    return bx + math.cos(aN) * 2.0, by + math.sin(aN) * 2.0
end

local function stairBottomZone(body)
    if body == nil or M.stairBottomAt == nil or M.stairBottomAt <= 0 then return false end
    if body:getZ() > 0.15 then return false end
    if M.stairBottomX == nil then return false end
    local dx, dy = body:getX() - M.stairBottomX, body:getY() - M.stairBottomY
    return dx * dx + dy * dy <= 4.5 * 4.5
end

local function stairBottomGoalOk(gx, gy)
    if gx == nil or gy == nil then return false end
    if M.stairBottomX == nil then return true end
    local dx, dy = gx - M.stairBottomX, gy - M.stairBottomY
    return dx * dx + dy * dy <= STAIR_BOTTOM_SAFE_R * STAIR_BOTTOM_SAFE_R
end

local function stairDownGate(body, t, S, bK0, d)
    if body == nil or bK0 == nil or bK0 == -1 then return false end
    local bz = body:getZ()
    local downActive = M.stairStep ~= nil and M.stairStep.mode == "down"
    if bz < 0.5 and not downActive then return false end
    local near = nil
    if S ~= nil then near = indoorDiag.stairNear(body, bK0, 1.6) end
    local why = nil
    if M.stairStep ~= nil and not downActive then why = "stair_step_busy"
    elseif M.exitGoal ~= nil then why = "exit_goal"
    elseif M.stairTop ~= nil then why = "stair_top_hold"
    elseif t == nil or S == nil then why = "no_threat"
    elseif not downActive then
        if bz < 0.5 then why = "below_floor"
        elseif (S.pressN or 0) < 1 then why = "no_press"
        elseif not near then why = "stair_not_near" end
    end
    if why ~= nil then
        stairDownReject(why, {
            body = body, bK = bK0, near = near,
            pressN = S ~= nil and S.pressN or 0, n = S ~= nil and S.n or 0, d = d,
            exitGoal = M.exitGoal ~= nil, stairTop = M.stairTop ~= nil,
            stairStep = M.stairStep ~= nil, stairDown = downActive,
        })
        return false
    end
    return true
end

local function stairRetreatClear(body, x, y, z)
    if body == nil or x == nil or y == nil then return false end
    local cell = getCell()
    if cell == nil then return false end
    local bx, by, bz = body:getX(), body:getY(), body:getZ()
    local dx, dy = x - bx, y - by
    if dx * dx + dy * dy < 0.0001 then return false end
    local gx, gy, gz = math.floor(x), math.floor(y), math.floor(z or bz)
    local dest = cell:getGridSquare(gx, gy, gz)
    if dest == nil or dest:isFree(false) ~= true then return false end
    if dest:isVehicleIntersecting() then return false end
    local stairs = false
    local okStairs, errStairs = pcall(function() stairs = dest.HasStairs ~= nil and dest:HasStairs() == true end)
    if not okStairs then logErrorOnce("stairRetreatClear.HasStairs", errStairs) end
    if stairs then
        local bfloor = math.floor(bz + 0.001)
        if bfloor ~= gz then
            local crossOk = false
            if bfloor == gz + 1 then
                local isTop, west, north = false, false, false
                pcall(function()
                    isTop = dest.HasStairTop ~= nil and dest:HasStairTop() == true
                    west = dest.HasStairsWest ~= nil and dest:HasStairsWest() == true
                    north = dest.HasStairsNorth ~= nil and dest:HasStairsNorth() == true
                end)
                local ux, uy = nil, nil
                if west and not north then ux, uy = -1, 0
                elseif north and not west then ux, uy = 0, -1 end
                if isTop and ux ~= nil then
                    local lx, ly = gx + ux + 0.5, gy + uy + 0.5
                    local ddx, ddy = bx - lx, by - ly
                    if ddx * ddx + ddy * ddy <= 1.8 * 1.8 then crossOk = true end
                end
            end
            if not crossOk then return false end
        end
    elseif math.abs(bz - (z or bz)) >= 0.5 then
        return false
    end
    local movers = nil
    pcall(function() movers = dest:getMovingObjects() end)
    if movers ~= nil then
        local n = movers:size()
        for i = 0, n - 1 do
            local m = movers:get(i)
            if m ~= nil and m ~= body then
                local mx, my = m:getX(), m:getY()
                local ddx, ddy = mx - x, my - y
                if ddx * ddx + ddy * ddy < 0.45 * 0.45 then return false end
            end
        end
    end
    return true
end

local function stairTopUpdate(body, now)
    if body == nil then return end
    local st = M.stairTop
    if st ~= nil then
        if now > (st.holdUntil or 0) then
            local held = now - (st.at or now)
            log(string.format("stair top hold done body=%.2f,%.2f,%.2f held=%d",
                body:getX(), body:getY(), body:getZ(), held))
            if SWMDevTrace ~= nil then
                devTrace("melee.stair", {
                    kind = "top_hold_done", body = traceUnitId(body),
                    bodyX = body:getX(), bodyY = body:getY(), bodyZ = body:getZ(),
                    held = held, holdUntil = st.holdUntil,
                })
            end
            M.stairCooldownUntil = now + STAIR_COOLDOWN
            M.pinEscapeHeld = false
            M.pinEscapeFollow = 0
            M.pinEscapeAllow = false
            M.stairTop = nil
        end
        return
    end
    local tr = (M.stairStep ~= nil and M.stairStep.mode == "up") and M.stairStep.cand or nil
    if tr == nil then return end
    local sq = nil
    pcall(function() sq = body:getCurrentSquare() end)
    if sq == nil then return end
    local sqz = nil
    pcall(function() sqz = sq:getZ() end)
    local onStair = false
    pcall(function() onStair = sq.HasStairs ~= nil and sq:HasStairs() == true end)
    if onStair and M.stairEntryLoggedKey ~= tr.key then
        M.stairEntryLoggedKey = tr.key
        local sqText = stairSquareText(body)
        log(string.format("stair entry body=%.2f,%.2f,z=%.2f sq=%s z1=%d",
            body:getX(), body:getY(), body:getZ(), sqText, tr.z1))
        if SWMDevTrace ~= nil then
            devTrace("melee.stair", {
                kind = "entry", body = traceUnitId(body),
                bodyX = body:getX(), bodyY = body:getY(), bodyZ = body:getZ(), square = sqText,
                z0 = tr.z0, z1 = tr.z1, topStairX = tr.topStairX, topStairY = tr.topStairY,
                landingX = tr.landX, landingY = tr.landY, landingZ = tr.landZ,
            })
        end
    end
    if sqz == nil or sqz < (tr.z1 or 1) then return end
    local dx, dy = body:getX() - tr.landX, body:getY() - tr.landY
    if dx * dx + dy * dy > 2.2 * 2.2 then return end
    local sqText = stairSquareText(body)
    M.stairTop = { at = now, holdUntil = now + STAIR_TOP_HOLD, x = body:getX(), y = body:getY(),
        z = body:getZ(), z1 = tr.z1, topStairX = tr.topStairX, topStairY = tr.topStairY }
    log(string.format("stair top arrived body=%.2f,%.2f,%.2f sq=%s topStair=%.2f,%.2f landing=%.2f,%.2f,%.2f holdUntil=%.1f",
        body:getX(), body:getY(), body:getZ(), sqText, tr.topStairX + 0.5, tr.topStairY + 0.5,
        tr.landX, tr.landY, tr.landZ, M.stairTop.holdUntil))
    if SWMDevTrace ~= nil then
        devTrace("melee.stair", {
            kind = "top", body = traceUnitId(body),
            bodyX = body:getX(), bodyY = body:getY(), bodyZ = body:getZ(), square = sqText,
            landingX = tr.landX, landingY = tr.landY, landingZ = tr.landZ, z0 = tr.z0, z1 = tr.z1,
            topStairX = tr.topStairX, topStairY = tr.topStairY,
            elapsed = tr.at ~= nil and (now - tr.at) or nil, holdUntil = M.stairTop.holdUntil,
        })
    end
end

function retreatTick(body, red, t, mode, S, range, d, now, ctx, pinOnly)
    ctx = ctx or BridgeMelee.reachContext(range)
    local deficit = ctx.standoff - d
    local want = math.max(RETREAT_MIN, math.min(RETREAT_CAP, deficit + RETREAT_EXTRA))
    local maxGap = ctx.gateGap
    local gz = body:getZ()
    local gx, gy, how = nil, nil, nil
    local forwardRoute = false
    local exitDiag = nil
    local exitGoalKey = nil
    local exitGoalKind = nil
    local bK0 = -1
    if BridgeDoors ~= nil and type(BridgeDoors.enclosureKey) == "function" then
        local bsqT = body:getCurrentSquare()
        if bsqT ~= nil then pcall(function() bK0 = BridgeDoors.enclosureKey(bsqT) end) end
    end
    local blocked, confined, pinBlocked, blkKey, pinKey = pinProbe(body, t, gz, bK0)
    local surround = surroundDanger(body, S, bK0)
    local redD0 = dist(body, red)
    local pinSig = blkKey .. "|" .. tostring(confined) .. "|" .. pinKey
    if M.pinLogSig ~= pinSig then
        local hadSig = M.pinLogSig ~= nil
        M.pinLogSig = pinSig
        if hadSig or pinBlocked ~= nil or confined then
            log(string.format("pin state blocked=%s confined=%s pin=%s body=%.2f,%.2f tgt=%s d=%s press=%d n=%d",
                blkKey ~= "" and blkKey or "none", tostring(confined), pinKey,
                body:getX(), body:getY(), tostring(traceUnitId(t)), tostring(d),
                S ~= nil and S.pressN or 0, S ~= nil and S.n or 0))
        end
    end
    if SWMDevTrace ~= nil and M.pinTraceTick ~= (Bridge ~= nil and Bridge.tick or nil)
            and (pinBlocked ~= nil or confined or blkKey ~= "") then
        M.pinTraceTick = Bridge ~= nil and Bridge.tick or nil
        devTrace("melee.pin", {
            target = traceUnitId(t), body = traceUnitId(body),
            bodyX = body:getX(), bodyY = body:getY(),
            targetX = t ~= nil and t:getX() or nil, targetY = t ~= nil and t:getY() or nil,
            d = d, want = want, blocked = blkKey, confined = confined, pin = pinKey,
            pressN = S ~= nil and S.pressN or 0, n = S ~= nil and S.n or 0,
            crowded = S ~= nil and S.crowded == true, standD = S ~= nil and S.standD or nil,
            held = M.pinEscapeHeld == true, follow = M.pinEscapeFollow or 0,
            allow = M.pinEscapeAllow == true, pinOnly = pinOnly == true, phase = M.phase,
            stepWhy = BridgeFight ~= nil and BridgeFight.stepWhy or nil,
        })
    end
    if SWMDevTrace ~= nil and (pinBlocked ~= nil or confined or blkKey ~= "") then
        local curD = body:getCurrentSquare()
        local diagBest, diagGain, rows = nil, nil, nil
        if BridgeMove ~= nil and type(BridgeMove.edgeBetween) == "function"
                and type(BridgeMove.vaultSafe) == "function" then
            diagBest, diagGain, rows = scanFenceEscape(body, t, S, true)
        end
        local rowSig = rows ~= nil and table.concat(rows, ";") or ""
        local nS = S ~= nil and S.n or 0
        local pS = S ~= nil and S.pressN or 0
        local cS = S ~= nil and S.crowded == true
        local db = math.floor((d or 0) * 2 + 0.5) / 2
        local cellStr = curD ~= nil and string.format("%d,%d", curD:getX(), curD:getY()) or "nil"
        local sig = string.format("r|%s|%s|%s|%s|%d|%d|%s|%s|%.1f|%s|%s|%s",
            blkKey, pinKey, tostring(confined), tostring(pinBlocked ~= nil),
            nS, pS, tostring(cS), cellStr, db,
            tostring(BridgeFight.stepWhy), tostring(M.escapePathAt ~= nil), rowSig)
        if M.fenceDiagSig ~= sig then
            M.fenceDiagSig = sig
            devTrace("melee.fence_gate", {
                via = "retreat", body = traceUnitId(body), target = traceUnitId(t),
                bodyX = body:getX(), bodyY = body:getY(), cell = cellStr,
                targetX = t ~= nil and t:getX() or nil, targetY = t ~= nil and t:getY() or nil,
                d = d, range = range, n = nS, pressN = pS, nearN = S ~= nil and S.nearN or 0,
                crowded = cS, blocked = blkKey, confined = confined == true, pin = pinKey,
                pinOnly = pinOnly == true, phase = M.phase, stepWhy = BridgeFight.stepWhy,
                escapeActive = M.escapePathAt ~= nil, pinHeld = M.pinEscapeHeld == true,
                gate = (d ~= nil and range ~= nil and d > (range + 0.1)) and "far" or "close",
                bestX = diagBest ~= nil and diagBest.x or nil,
                bestY = diagBest ~= nil and diagBest.y or nil,
                bestGain = diagGain, rows = rows,
            })
        end
    end
    if pinOnly and not confined and pinBlocked == nil and not surround then return false end
    local stairDownCand = nil
    local downActive = M.stairStep ~= nil and M.stairStep.mode == "down"
    if M.stairTop == nil and (M.stairStep == nil or downActive) then
        if downActive and stairDownCheckBottom(body, now) then
            M.stairStep = nil
            downActive = false
        end
        if stairDownGate(body, t, S, bK0, d) then
            local candD = indoorDiag.stairStepFor(body, red, t, S, bK0, gz, now, true)
            if candD ~= nil then
                if candD.reached == true then
                    stairDownBottom(body, candD, now)
                    M.stairStep = nil
                else
                    stairDownCand = candD
                    stairDownTrack(body, candD, now, t, blkKey, confined, pinKey)
                end
            end
        end
        if downActive and stairDownCand == nil and M.stairStep ~= nil and M.stairStep.mode == "down" then
            M.stairStep.paused = true
        end
    end
    if confined and not M.pinConfinedPrev then
        M.pinEscapeHeld = false
        M.pinEscapeFollow = 0
        M.pinEscapeAllow = false
    end
    M.pinConfinedPrev = confined == true
    if M.stairStep ~= nil and not (M.stairStep.mode == "down" and M.stairStep.paused == true) then
        local stS = M.stairStep
        local cand = stS.cand
        local isDown = stS.mode == "down"
        local csq = nil
        pcall(function() csq = body:getCurrentSquare() end)
        local sxq, syq, szq = nil, nil, nil
        if csq ~= nil then
            pcall(function() sxq, syq, szq = csq:getX(), csq:getY(), csq:getZ() end)
        end
        local cdx, cdy = cand.x - body:getX(), cand.y - body:getY()
        local cd = math.sqrt(cdx * cdx + cdy * cdy)
        if not isDown then
            local arrived = cd <= 0.35
            if not arrived and cand.stage == "top" and szq ~= nil and szq >= (cand.z1 or 1)
                    and cd <= 1.1 then
                arrived = true
            end
            if not arrived and cand.stage ~= "top" and sxq == math.floor(cand.x)
                    and syq == math.floor(cand.y) and cd <= 0.85 then
                arrived = true
            end
            local timeout = now >= (stS.stopAt or 0)
            if arrived or timeout then
                local moved = math.sqrt((body:getX() - (stS.x0 or body:getX())) ^ 2
                    + (body:getY() - (stS.y0 or body:getY())) ^ 2)
                pcall(function() BridgeMove.stopPath(body) end)
                clearOwnedPose(body, false)
                if type(BridgeFight.clearStepRecord) == "function" then BridgeFight.clearStepRecord() end
                BridgeMelee.publishFacade({ state = "idle", info = "stair step done" })
                setPhase("hold", "stair step")
                local wantFight = cand.stage == "stair" and math.floor(cand.x) == cand.topStairX
                    and t ~= nil and d ~= nil and d >= 1.15
                    and (M.stairFightN or 0) < 2 and now >= (M.stairFightUntil or 0)
                if wantFight then
                    M.stairFightN = (M.stairFightN or 0) + 1
                    M.stairFightUntil = now + STAIR_FIGHT_TICKS
                else
                    M.stairFightUntil = now
                end
                log(string.format("stair step done body=%.2f,%.2f,z=%.2f sq=%s stage=%s arrived=%s moved=%.2f d=%s fight=%s fightUntil=%.1f",
                    body:getX(), body:getY(), body:getZ(), stairSquareText(body), cand.stage,
                    tostring(arrived), moved, d ~= nil and string.format("%.2f", d) or "-",
                    tostring(wantFight), M.stairFightUntil))
                if SWMDevTrace ~= nil then
                    devTrace("melee.stair", {
                        kind = "step_done", body = traceUnitId(body), target = traceUnitId(t),
                        bodyX = body:getX(), bodyY = body:getY(), bodyZ = body:getZ(),
                        bodySquare = stairSquareText(body), stage = cand.stage, key = cand.key,
                        arrived = arrived == true, moved = moved, timeout = timeout == true,
                        goalX = cand.x, goalY = cand.y, goalZ = cand.z, d = d,
                        wantFight = wantFight == true, fightUntil = M.stairFightUntil,
                    })
                end
                if cand.stage == "top" then stairTopUpdate(body, now) end
                M.stairStep = nil
                if wantFight then return false end
                return true
            end
        end
        BridgeMove.walkType = "Walk"
        local okS = BridgeMove.goStraight(body, cand.x, cand.y, cand.z, false,
            function(b, x, y, zzz) return stairRetreatClear(b, x, y, zzz) end,
            isDown == true, true)
        if not okS then
            pcall(function() BridgeMove.goToward(body, cand.x, cand.y, cand.z, true) end)
        end
        local sxT, syT = t:getX(), t:getY()
        if isDown and stS.faceX ~= nil then sxT, syT = stS.faceX, stS.faceY end
        setMeleeStepRecord(t, cand.x, cand.y, cand.z, "stair", sxT, syT)
        if isDown then
            local bump = BridgeFight.footBump(body)
            BridgeFight.setCombatPose(body, "melee_step", bump, true)
            local bxD, byD = body:getX(), body:getY()
            local fx, fy = t:getX(), t:getY()
            if stS.faceX ~= nil then
                local dnX, dnY = stS.dirX or 1, stS.dirY or 0
                fx, fy = stairFaceBias(bxD, byD, stS.faceX, stS.faceY, -dnX, -dnY, 0.61)
            end
            local faceChanged = M.retreatFaceT ~= t or M.retreatFaceGX ~= cand.x
                or M.retreatFaceGY ~= cand.y or M.retreatFaceFY ~= fy or M.retreatFaceWhy ~= "stair"
            local off = faceOff(body, fx, fy)
            if faceChanged or off > 15 then
                local tickF = Bridge ~= nil and Bridge.tick or nil
                if not (tickF ~= nil and M.lastFaceTick == tickF - 1 and off <= 30) then
                    pcall(function() body:faceLocationF(fx, fy) end)
                    M.retreatFaceT, M.retreatFaceGX, M.retreatFaceGY, M.retreatFaceWhy = t, cand.x, cand.y, "stair"
                    M.retreatFaceFX, M.retreatFaceFY = stS.faceX or fx, fy
                    markFace(body, "retreat_face", fx, fy, stS.faceZ or t)
                end
            end
        end
        BridgeMelee.publishFacade({ state = "step", info = string.format("step stair %.1f", cd) })
        local dsig = tostring(cand.key) .. "|" .. tostring(cand.stage) .. "|" .. tostring(traceUnitId(t))
        if stS.decSig ~= dsig then
            stS.decSig = dsig
            if SWMDevTrace ~= nil then
                devTrace("melee.decision", {
                    action = "retreat", reason = "stair", target = traceUnitId(t), body = traceUnitId(body),
                    d = d, gx = cand.x, gy = cand.y, gz = cand.z, how = "stair", maxGap = maxGap,
                    time = now, targetState = tostring(t:getActionStateName()), stage = cand.stage,
                    mode = stS.mode, backwards = isDown == true,
                    bodyX = body:getX(), bodyY = body:getY(), bodyZ = body:getZ(),
                    targetX = t:getX(), targetY = t:getY(),
                })
            end
        end
        setPhase("retreat_move", "stair step")
        return true
    end
    if now < (M.stairFightUntil or 0) then return false end
    if gx == nil and bK0 ~= -1 and S ~= nil and (S.pressN or 0) >= 1 and t ~= nil
            and M.exitGoal == nil and M.stairTop == nil and M.stairStep == nil
            and d ~= nil and d <= (range or 1.0) + 0.6
            and now >= (M.stairCooldownUntil or 0) then
        local candS = indoorDiag.stairStepFor(body, red, t, S, bK0, gz, now)
        if candS ~= nil then
            M.stairStep = { mode = "up", cand = candS, started = now, stopAt = now + 120,
                x0 = body:getX(), y0 = body:getY(), decSig = nil }
            local sigS = string.format("%s|%.1f|%.1f|%.1f|%s",
                tostring(candS.key), candS.x, candS.y, candS.z, candS.stage)
            if M.stairStepSig ~= sigS then
                M.stairStepSig = sigS
                log(string.format("stair step start body=%.2f,%.2f,z=%.2f sq=%s stage=%s goal=%.2f,%.2f,%.2f key=%s minFoe=%.2f away=%.2f threatD=%.2f->%.2f dir=%.0f,%.0f",
                    body:getX(), body:getY(), body:getZ(), stairSquareText(body), candS.stage,
                    candS.x, candS.y, candS.z, tostring(candS.key), candS.minFoe, candS.awayDot,
                    candS.threatD, candS.newThreatD, candS.dirX, candS.dirY))
                if SWMDevTrace ~= nil then
                    devTrace("melee.stair", {
                        kind = "step_start", body = traceUnitId(body), target = traceUnitId(t),
                        bodyX = body:getX(), bodyY = body:getY(), bodyZ = body:getZ(),
                        bodySquare = stairSquareText(body), key = candS.key, stage = candS.stage,
                        goalX = candS.x, goalY = candS.y, goalZ = candS.z,
                        topStairX = candS.topStairX, topStairY = candS.topStairY,
                        landingX = candS.landX, landingY = candS.landY, landingZ = candS.landZ,
                        z0 = candS.z0, z1 = candS.z1, dirX = candS.dirX, dirY = candS.dirY,
                        entryDist = candS.entryDist, minFoe = candS.minFoe,
                        bodyThreatD = candS.threatD, stepThreatD = candS.newThreatD, awayDot = candS.awayDot,
                        clearance = "dest_free|stairs_or_landing|enemy_clear", reason = candS.reason,
                        n = S.n or 0, pressN = S.pressN or 0, blocked = blkKey,
                        confined = confined == true, pin = pinKey, bK = bK0, phase = M.phase, d = d,
                    })
                end
            end
            BridgeMove.walkType = "Walk"
            local okD = BridgeMove.goStraight(body, candS.x, candS.y, candS.z, false,
                function(b, x, y, zzz) return stairRetreatClear(b, x, y, zzz) end, false, true)
            if not okD then
                pcall(function() BridgeMove.goToward(body, candS.x, candS.y, candS.z, true) end)
            end
            setMeleeStepRecord(t, candS.x, candS.y, candS.z, "stair", t:getX(), t:getY())
            BridgeMelee.publishFacade({ state = "step", info = "stair step" })
            setPhase("retreat_move", "stair step")
            return true
        end
    end
    local stairNear = bK0 ~= -1 and now >= (M.stairCooldownUntil or 0)
        and indoorDiag.stairNear(body, bK0, 1.6)
    if not stairNear and not stairBottomZone(body) and S ~= nil and (M.exitGoal ~= nil
            or ((S.n or 0) >= 2 and (confined or pinBlocked ~= nil)
                and ((S.pressN or 0) >= 1 or (S.nearN or 0) >= 1 or S.crowded == true)
                and (M.threat ~= nil or (M.pub ~= nil and M.pub.target ~= nil))))
            and not M.pinEscapeHeld
            and BridgeDoors ~= nil and type(BridgeDoors.enclosureKey) == "function"
            and BridgeRoute ~= nil and type(BridgeRoute.openingWay) == "function" then
        local bsq = body:getCurrentSquare()
        local bK = -1
        if bsq ~= nil then pcall(function() bK = BridgeDoors.enclosureKey(bsq) end) end
        if bK ~= -1 then
            local ex, ey, ez = nil, nil, nil
            local exitWhy = nil
            local curKey, curKind = nil, nil
            local goalE = M.exitGoal
            if goalE ~= nil and goalE.bld ~= bK then
                M.exitGoal = nil
                goalE = nil
            end
            if goalE == nil then
                if now < (M.exitNextTryAt or 0) then
                    exitWhy = "retry_wait"
                else
                    local avoidK = (M.exitAvoidUntil ~= nil and now < M.exitAvoidUntil)
                        and M.exitAvoidKey or nil
                    goalE = indoorDiag.goalFor(body, red, t, S, bK, gz,
                        confined == true or pinBlocked ~= nil, avoidK)
                    M.exitGoal = goalE
                    M.exitGoalAt = Bridge.time
                    M.exitNextTryAt = goalE ~= nil and 0 or (now + 30)
                    exitWhy = goalE ~= nil and (goalE.kind .. ":" .. tostring(goalE.reason)) or "no_goal"
                    if goalE ~= nil then
                        log(string.format("exit goal select kind=%s key=%s reason=%s from=%.2f,%.2f goal=%.2f,%.2f bK=%s",
                            tostring(goalE.kind), tostring(goalE.key), tostring(goalE.reason),
                            body:getX(), body:getY(), goalE.x or -1, goalE.y or -1, tostring(bK)))
                        if SWMDevTrace ~= nil then
                            devTrace("melee.exit_select", {
                                goal = goalE.key, goalKind = goalE.kind, reason = goalE.reason,
                                x = goalE.x, y = goalE.y, z = goalE.z, bK = bK,
                                threatDist = goalE.threatDist, bodyThreatDist = goalE.bodyThreatDist,
                                gain = goalE.gain, dBody = goalE.dBody, towardDot = goalE.towardDot, threatN = goalE.threatN,
                                insideX = goalE.insideX, insideY = goalE.insideY,
                                outsideX = goalE.outsideX, outsideY = goalE.outsideY,
                            })
                        end
                    end
                end
            else
                exitWhy = "committed:" .. tostring(goalE.reason)
            end
            if goalE ~= nil then
                if goalE.kind == "kitchen" then
                    local roomNow = nil
                    if BridgeDoors ~= nil and type(BridgeDoors.roomLabel) == "function" and bsq ~= nil then
                        pcall(function() roomNow = BridgeDoors.roomLabel(bsq:getRoom()) end)
                    end
                    if goalE.roomLabel ~= nil and roomNow == goalE.roomLabel then
                        if not goalE.reached then
                            goalE.reached = true
                            log(string.format("exit goal reached kind=kitchen key=%s cell=%d,%d",
                                tostring(goalE.key), bsq:getX(), bsq:getY()))
                            if SWMDevTrace ~= nil then
                                devTrace("melee.exit_reached", {
                                    goal = goalE.key, goalKind = "kitchen", bK = bK,
                                    bodyX = body:getX(), bodyY = body:getY(),
                                    cell = string.format("%d,%d", bsq:getX(), bsq:getY()),
                                })
                            end
                        end
                    elseif not goalE.reached then
                        pcall(function() ex, ey, ez = BridgeRoute.openingWay(body, goalE.x, goalE.y, goalE.z or gz) end)
                        curKey, curKind = goalE.key, "kitchen"
                    end
                elseif BridgeRoute.state == nil or BridgeRoute.state.exitedBld == nil then
                    if goalE.obj ~= nil and goalE.near ~= nil and goalE.far ~= nil and BridgeMove ~= nil and not goalE.reached then
                        local cur = BridgeMove.openingWay
                        local needPlan = cur == nil or (not cur.interior and (cur.bld ~= bK or cur.key ~= goalE.key))
                        if needPlan then
                            BridgeMove.openingWay = { x = goalE.near:getX() + 0.5, y = goalE.near:getY() + 0.5,
                                z = math.floor(gz), key = goalE.key, bld = bK, obj = goalE.obj, kind = "door",
                                far = goalE.far, near = goalE.near, best = math.huge, bestAt = Bridge.time }
                        end
                    end
                    if not goalE.reached then
                        pcall(function() ex, ey, ez = BridgeRoute.openingWay(body, goalE.x, goalE.y, goalE.z or gz) end)
                        if ex == nil and goalE.far ~= nil then
                            pcall(function()
                                ex, ey, ez = BridgeRoute.openingWay(body, goalE.far:getX() + 0.5,
                                    goalE.far:getY() + 0.5, goalE.far:getZ())
                            end)
                        end
                    end
                    curKey, curKind = goalE.key, "door"
                else
                    exitWhy = (exitWhy or "") .. "+exitedBld_set"
                    curKey, curKind = goalE.key, "door"
                end
            end
            if ex ~= nil and goalE ~= nil then
                gx, gy, gz, how = ex, ey, ez or gz, (goalE.kind == "kitchen" and "kitchen" or "exit")
                exitGoalKey, exitGoalKind = curKey, curKind
                goalE.noWayN = nil
            elseif goalE ~= nil and goalE.reached ~= true and bK ~= -1 then
                goalE.noWayN = (goalE.noWayN or 0) + 1
                if goalE.noWayN >= 2 then
                    local deadKey = goalE.key
                    M.exitAvoidKey = deadKey
                    M.exitAvoidUntil = now + 120
                    M.exitGoal = nil
                    M.exitGoalAt = now
                    M.exitNextTryAt = now + 30
                    BridgeMove.openingWay = nil
                    exitWhy = (exitWhy or "") .. "+dropped_no_way"
                    log(string.format("exit goal drop kind=%s key=%s reason=no_way body=%.2f,%.2f bK=%s",
                        tostring(goalE.kind), tostring(deadKey), body:getX(), body:getY(), tostring(bK)))
                    if SWMDevTrace ~= nil then
                        devTrace("melee.exit_drop", {
                            goal = deadKey, goalKind = goalE.kind, reason = "no_way",
                            bodyX = body:getX(), bodyY = body:getY(), bK = bK,
                            d = d, phase = M.phase, stepWhy = BridgeFight.stepWhy,
                        })
                    end
                end
            end
            if SWMDevTrace ~= nil then
                local bldD = nil
                if bsq ~= nil then pcall(function() bldD = BridgeDoors.buildingOf(bsq) end) end
                local ctxD = indoorDiag.ctx(body, red)
                exitDiag = {
                    bK = bK, bld = ctxD.bld, room = ctxD.room, cell = ctxD.cell,
                    redK = ctxD.redK, redRoom = ctxD.redRoom, redCell = ctxD.redCell,
                    exitedBld = BridgeRoute.state ~= nil and BridgeRoute.state.exitedBld ~= nil,
                    why = exitWhy,
                    chosenKey = curKey, chosenKind = curKind,
                    goalKind = goalE ~= nil and goalE.kind or nil,
                    goalReason = goalE ~= nil and goalE.reason or nil,
                    goalX = goalE ~= nil and goalE.x or nil, goalY = goalE ~= nil and goalE.y or nil,
                    goalReached = goalE ~= nil and goalE.reached == true or nil,
                    ex = ex, ey = ey, ez = ez,
                    openings = indoorDiag.openings(bldD, math.floor(gz)),
                }
            end
        elseif BridgeMove ~= nil and BridgeMove.openingWay ~= nil then
            BridgeMove.openingWay = nil
        end
    end
    local goalS = M.exitGoal
    if goalS ~= nil and goalS.reached == true and goalS.kind == "exit"
            and goalS.standX ~= nil and not goalS.standDone and bK0 == -1 then
        if goalS.standAt == nil then goalS.standAt = now end
        local sdx, sdy = goalS.standX - body:getX(), goalS.standY - body:getY()
        if sdx * sdx + sdy * sdy <= 0.2 or now - goalS.standAt > 60 then
            goalS.standDone = true
        else
            gx, gy, gz, how = goalS.standX, goalS.standY, goalS.z or gz, "exit"
        end
    end
    local exitRejectWhy = nil
    if gx ~= nil and (how == "exit" or how == "kitchen") then
        local towardThreat = false
        if how == "exit" and t ~= nil
                and not (M.exitGoal ~= nil and M.exitGoal.cornerClose == true) then
            local bxE, byE = body:getX(), body:getY()
            local gxT, gyT = gx, gy
            if M.exitGoal ~= nil and M.exitGoal.kind == "exit" and M.exitGoal.x ~= nil then
                gxT, gyT = M.exitGoal.x, M.exitGoal.y
            end
            local oldD2 = (t:getX() - bxE) ^ 2 + (t:getY() - byE) ^ 2
            local newD2 = (t:getX() - gxT) ^ 2 + (t:getY() - gyT) ^ 2
            towardThreat = newD2 < oldD2 - 0.01
        end
        local clearOk = retreatClear(body, gx, gy, gz)
        local doorGoal = M.exitGoal ~= nil and M.exitGoal.kind == "exit"
            and M.exitGoal.obj ~= nil and M.exitGoal.reached ~= true
        if (how == "exit" and towardThreat) or (not doorGoal and not clearOk) then
            exitRejectWhy = (how == "exit" and towardThreat) and "toward_threat" or "not_clear"
            gx, gy, how = nil, nil, nil
            local goalE = M.exitGoal
            if goalE ~= nil and goalE.kind == "exit" and not goalE.fallbackTried
                    and not goalE.reached then
                goalE.fallbackTried = true
                goalE.blockedReason = exitRejectWhy
                local kg = indoorDiag.fallbackKitchen(body, t, S, bK0, gz)
                if kg ~= nil then
                    M.exitGoal = kg
                    M.exitGoalAt = Bridge.time
                    M.exitNextTryAt = 0
                    BridgeMove.openingWay = nil
                    log(string.format("exit goal fallback kind=kitchen key=%s reason=back_door_%s from=%s bK=%s",
                        tostring(kg.key), tostring(exitRejectWhy), tostring(goalE.key), tostring(bK0)))
                    if SWMDevTrace ~= nil then
                        devTrace("melee.exit_replan", {
                            from = goalE.key, to = kg.key, toKind = "kitchen",
                            reason = "back_door_" .. tostring(exitRejectWhy), bK = bK0,
                            bodyX = body:getX(), bodyY = body:getY(),
                        })
                    end
                end
            end
        end
    end
    if SWMDevTrace ~= nil and exitDiag ~= nil then
        exitDiag.result = ((how == "exit" or how == "kitchen") and gx ~= nil) and how or "rejected"
        if exitRejectWhy ~= nil then exitDiag.reject = exitRejectWhy end
        local sigE = string.format("%s|%s|%s|%s|%s|%s|%s|%s|%d",
            tostring(exitDiag.bK), tostring(exitDiag.chosenKey), tostring(exitDiag.why),
            tostring(exitDiag.result), tostring(exitDiag.reject), tostring(exitDiag.redK),
            tostring(exitDiag.exitedBld), tostring(#exitDiag.openings),
            S ~= nil and S.n or 0)
        if M.exitEvalSig ~= sigE then
            M.exitEvalSig = sigE
            devTrace("melee.exit_eval", exitDiag)
        end
    end
    if (how == "exit" or how == "kitchen") and gx ~= nil then
        local goalC = M.exitGoal
        local gk = exitGoalKey or (goalC ~= nil and goalC.key) or string.format("%d,%d", math.floor(gx), math.floor(gy))
        local sigC = string.format("%s|%s|%s", tostring(gk), tostring(exitGoalKind or ""),
            tostring(goalC ~= nil and goalC.reason or "committed"))
        if M.exitCommitSig ~= sigC then
            M.exitCommitSig = sigC
            local ctxC = indoorDiag.ctx(body, red)
            devTrace("melee.exit_commit", {
                goal = gk, goalKind = exitGoalKind, x = gx, y = gy, z = gz, goalX = gx, goalY = gy,
                bK = bK0, room = ctxC.room, cell = ctxC.cell,
                redK = ctxC.redK, redRoom = ctxC.redRoom,
                reason = goalC ~= nil and goalC.reason or nil,
                n = S ~= nil and S.n or 0, pressN = S ~= nil and S.pressN or 0,
                d = d, phase = M.phase,
            })
        end
    end
    local exitMode = (M.exitGoal ~= nil) or (bK0 ~= -1)
    local escapeDetour = false
    if BridgeRoute ~= nil and BridgeRoute.state ~= nil and BridgeFight.stepWhy == "route_forward"
            and M.phase == "retreat_move" then
        local rd0 = BridgeRoute.state.detour
        if rd0 ~= nil and rd0.x ~= nil and rd0.expires ~= nil and now < rd0.expires
                and math.abs((rd0.z or gz) - gz) < 0.5 then
            escapeDetour = true
        end
    end
    if not exitMode and tryFenceEscape(body, t, S, now, pinBlocked ~= nil or confined) then return true end
    local pinFar = bK0 ~= -1 and S ~= nil and (S.n or 0) >= 2
        and (S.pressN or 0) >= 1 and (confined or pinBlocked ~= nil)
    if gx == nil and d ~= nil and d > maxGap and not escapeDetour and not pinFar and not surround then
        if SWMDevTrace ~= nil and M.navBlockTick ~= (Bridge ~= nil and Bridge.tick or nil) then
            M.navBlockTick = Bridge ~= nil and Bridge.tick or nil
            devTrace("melee.nav_block", {
                reason = "d_gt_maxGap", d = d, range = range, maxGap = maxGap, phase = M.phase,
                crowded = S ~= nil and S.crowded == true, n = S ~= nil and S.n or 0,
                pressN = S ~= nil and S.pressN or 0, nearN = S ~= nil and S.nearN or 0,
                otherNear = S ~= nil and S.otherNear or 0, sectorN = S ~= nil and S.sectorN or 0,
                centerDist = S ~= nil and S.centerDist or nil,
                bodyX = body:getX(), bodyY = body:getY(),
                targetX = t ~= nil and t:getX() or nil, targetY = t ~= nil and t:getY() or nil,
            })
        end
        if BridgeRoute ~= nil and BridgeRoute.state ~= nil and BridgeRoute.state.detour ~= nil then
            BridgeRoute.state.detour = nil
        end
        return false
    end
    if gx == nil and BridgeFight.stepOwner == "melee" and BridgeFight.stepGoalX ~= nil
            and BridgeFight.stepGoalY ~= nil and BridgeFight.stepWhy ~= nil
            and (BridgeFight.stepTarget == nil or BridgeFight.stepTarget == t)
            and (BridgeFight.stepWhy == "push" or BridgeFight.stepWhy == "side"
                or BridgeFight.stepWhy == "out" or BridgeFight.stepWhy == "around")
            and now < (BridgeFight.stepUntil or 0) then
        local rgx, rgy, rgz = BridgeFight.stepGoalX, BridgeFight.stepGoalY, BridgeFight.stepGoalZ or gz
        local rdx, rdy = rgx - body:getX(), rgy - body:getY()
        if math.abs(rgz - gz) < 0.5 and (rdx * rdx + rdy * rdy) > 0.1225
                and retreatClear(body, rgx, rgy, rgz) then
            gx, gy, gz, how = rgx, rgy, rgz, BridgeFight.stepWhy
        end
    end
    if gx == nil then
        gx, gy, how = BridgeFight.resolveStepGoal(body, red, t, mode, S, {
            directThreat = t,
            step = want,
            gateThreat = t,
            maxGap = maxGap,
            fallbackT = t,
            sideRef = t,
            outRadius = want,
            outFit = function(px, py)
                if range ~= nil and t ~= nil then
                    local fx, fy = px - t:getX(), py - t:getY()
                    return fx * fx + fy * fy <= maxGap * maxGap
                end
                return true
            end,
        })
        if gx ~= nil then BridgeFight.stepUntil = now + 72 end
    end
    if gx ~= nil and how ~= "exit" and not retreatClear(body, gx, gy, gz) then
        gx, gy = clearRetreatPoint(body, red, t, mode, S)
        how = gx ~= nil and "around" or nil
    end
    if gx ~= nil and how ~= "exit" and stairBottomHold(body, now)
            and not stairBottomGoalOk(gx, gy) then
        gx, gy = clearRetreatPoint(body, red, t, mode, S)
        how = gx ~= nil and "around" or nil
        if gx ~= nil and not stairBottomGoalOk(gx, gy) then
            gx, gy, how = nil, nil, nil
        end
    end
    local routeOn = false
    local bxR, byR = body:getX(), body:getY()
    local RS = BridgeRoute ~= nil and BridgeRoute.state or nil
    local detR = RS ~= nil and RS.detour or nil
    local detActive = false
    if detR ~= nil and detR.x ~= nil and detR.y ~= nil and detR.expires ~= nil
            and now < detR.expires and math.abs((detR.z or gz) - gz) < 0.5 then
        detActive = true
    end
    if detActive then
        local gxR, gyR = detR.x, detR.y
        local rdx, rdy = gxR - bxR, gyR - byR
        local rd = math.sqrt(rdx * rdx + rdy * rdy)
        local okClear = false
        pcall(function() okClear = retreatClear(body, gxR, gyR, gz) == true end)
        local midOk = okClear
        local midFail = nil
        if not okClear then
            local gl, gf = false, false
            pcall(function() gl = BridgeMove.lineClear(body, gxR, gyR, gz) == true end)
            pcall(function() gf = BridgeFight.footClear(body, gxR, gyR, gz) == true end)
            midFail = string.format("goal line=%s foot=%s", tostring(gl), tostring(gf))
        end
        if midOk then
            for _, frac in ipairs({ 0.35, 0.65 }) do
                local mx, my = bxR + rdx * frac, byR + rdy * frac
                local okM = false
                pcall(function() okM = BridgeMove.lineClear(body, mx, my, gz) == true end)
                if not okM then
                    midOk = false
                    if midFail == nil then
                        local mf = false
                        pcall(function() mf = BridgeFight.footClear(body, mx, my, gz) == true end)
                        midFail = string.format("frac=%.2f at=%.2f line=false foot=%s", frac, mx, my, tostring(mf))
                    end
                end
            end
        end
        if rd <= 0.45 then
            log(string.format("route exit arrived body=%.2f,%.2f goal=%.2f,%.2f", bxR, byR, gxR, gyR))
            if BridgeFight.stepWhy == "route_forward" then
                M.routeEscapes = (M.routeEscapes or 0) + 1
            end
            if SWMDevTrace ~= nil then
                devTrace("melee.route_exit", {
                    kind = "arrived", body = traceUnitId(body), bodyX = bxR, bodyY = byR,
                    goalX = gxR, goalY = gyR, rd = rd, stepWhy = BridgeFight.stepWhy,
                    via = M.routeVia or "pin", owner = "retreatTick",
                    crowded = S ~= nil and S.crowded == true,
                    nearN = S ~= nil and S.nearN or 0, pressN = S ~= nil and S.pressN or 0,
                    sectorN = S ~= nil and S.sectorN or 0, opposite = S ~= nil and S.opposite or 0,
                    cx = S ~= nil and S.cx or nil, cy = S ~= nil and S.cy or nil,
                    centerDist = S ~= nil and S.centerDist or nil,
                    redD = redD0, escapes = M.routeEscapes or 0,
                })
            end
            M.routeVia = nil
            if RS ~= nil then RS.detour = nil end
            detActive = false
            if BridgeFight.stepWhy == "route_forward" then
                local allowFollow = (M.pinEscapeFollow or 0) < 1
                if allowFollow and bK0 == -1 and not confined then
                    allowFollow = S ~= nil and (S.crowded == true or (d ~= nil and d <= 1.6))
                end
                if allowFollow and bK0 ~= -1 and not confined and pinBlocked ~= nil then
                    allowFollow = false
                end
                M.pinEscapeAllow = allowFollow
            end
        elseif midOk then
            gx, gy, how = gxR, gyR, "route"
            routeOn = true
            if BridgeFight.stepWhy == "route_forward" then forwardRoute = true end
        else
            local changedB = true
            if BridgeFight.stepGoalX ~= nil and BridgeFight.stepGoalY ~= nil then
                changedB = math.abs(BridgeFight.stepGoalX - gxR) > 0.5
                    or math.abs(BridgeFight.stepGoalY - gyR) > 0.5
            end
            log(string.format("route exit replan reason=blocked body=%.2f,%.2f goal=%.2f,%.2f rd=%.2f why=%s stepWhy=%s",
                bxR, byR, gxR, gyR, rd, tostring(midFail), tostring(BridgeFight.stepWhy)))
            if SWMDevTrace ~= nil then
                devTrace("melee.route_exit", {
                    kind = "replan", body = traceUnitId(body), bodyX = bxR, bodyY = byR,
                    goalX = gxR, goalY = gyR, rd = rd, why = tostring(midFail),
                    stepWhy = BridgeFight.stepWhy, changedGoal = changedB == true,
                    via = M.routeVia or (surround and "surround" or "pin"),
                    reason = "blocked", owner = "retreatTick",
                    crowded = S ~= nil and S.crowded == true,
                    pressN = S ~= nil and S.pressN or 0, n = S ~= nil and S.n or 0,
                    nearN = S ~= nil and S.nearN or 0, sectorN = S ~= nil and S.sectorN or 0,
                    cx = S ~= nil and S.cx or nil, cy = S ~= nil and S.cy or nil,
                    centerDist = S ~= nil and S.centerDist or nil,
                    escapes = M.routeEscapes or 0,
                })
            end
            if RS ~= nil then RS.detour = nil end
            detActive = false
            if BridgeFight.stepWhy == "route_forward" then
                M.pinEscapeAllow = ((M.pinEscapeFollow or 0) < 1)
            end
        end
    end
    local weakStep = gx == nil
    if not weakStep and gx ~= nil and gy ~= nil then
        local wdx, wdy = gx - body:getX(), gy - body:getY()
        if wdx * wdx + wdy * wdy < 0.25 then weakStep = true end
    end
    if M.pinEscapeHeld and pinBlocked == nil and not confined and not detActive then
        M.pinEscapeHeld = false
        M.pinEscapeFollow = 0
        M.pinEscapeAllow = false
    end
    if not stairNear and not stairBottomZone(body) and M.exitGoal == nil
            and (not exitMode or (bK0 ~= -1 and (confined or pinBlocked ~= nil)))
            and not routeOn and not detActive
            and ((not M.pinEscapeHeld) or (M.pinEscapeAllow == true and (M.pinEscapeFollow or 0) < 1))
            and (confined or pinBlocked ~= nil or surround) then
        if S ~= nil and ((S.pressN or 0) >= 1 or surround)
                and BridgeFight.escapePoint ~= nil
                and BridgeMove ~= nil and type(BridgeFight.footPoint) == "function" then
            M.pinEscapeAllow = false
            local wasHeld = M.pinEscapeHeld == true
            local bestX, bestY, bestRad, bestMin, bestOpen = clearRetreatPoint(body, red, t, mode, S, {
                routeExit = true, pinBlocked = pinBlocked, confined = confined, indoor = bK0 ~= -1,
                surround = surround,
            })
            local diag = M.pinScan or {}
            local scanKey = string.format("%s|%s|%s|%d|%d|%d|%d|%d|%d|%d|%s", tostring(pinKey), tostring(confined),
                tostring(surround), diag.point or 0, diag.leash or 0, diag.fit or 0, diag.away or 0,
                diag.path or 0, diag.min or 0, diag.open or 0, tostring(bestX ~= nil))
            if SWMDevTrace ~= nil then
                devTrace("melee.pin_scan", {
                    target = traceUnitId(t), body = traceUnitId(body), bodyX = bxR, bodyY = byR,
                    targetX = t ~= nil and t:getX() or nil, targetY = t ~= nil and t:getY() or nil,
                    d = d, pin = pinKey, blocked = blkKey, confined = confined,
                    via = surround and "surround" or "pin", surround = surround == true,
                    reason = surround and "surround" or "pin", owner = "retreatTick",
                    pressN = S.pressN or 0, n = S.n or 0, crowded = S.crowded == true,
                    nearN = S.nearN or 0, otherNear = S.otherNear or 0,
                    sectorN = S.sectorN or 0, opposite = S.opposite or 0,
                    g2 = S.g2 or 0, g25 = S.g25 or 0,
                    cx = S.cx, cy = S.cy, centerDist = S.centerDist, standD = S.standD,
                    crowdCx = diag.crowdCx, crowdCy = diag.crowdCy, crowdN = diag.crowdN,
                    octants = S ~= nil and S.ringOctants or nil,
                    maxGap = S ~= nil and S.ringMaxGap or nil,
                    scanLimit = S ~= nil and S.aggLimit or nil,
                    count = S ~= nil and S.ringCount or nil,
                    near = S ~= nil and S.ringNearest or nil,
                    redD = redD0, leash = BridgeFight.footLeash(mode),
                    point = diag.point or 0, leashOK = diag.leash or 0, cand = diag.cand or 0,
                    fit = diag.fit or 0, away = diag.away or 0, path = diag.path or 0,
                    min = diag.min or 0, open = diag.open or 0, safe = diag.safe or 0, minNeed = diag.minNeed,
                    leashMax = diag.leashMax, rawax = diag.rawax, raway = diag.raway, ok = diag.ok == true,
                    bestX = bestX, bestY = bestY, bestRad = bestRad, bestMin = bestMin, bestOpen = bestOpen,
                    dirX = bestX ~= nil and (bestX - bxR) or nil,
                    dirY = bestY ~= nil and (bestY - byR) or nil,
                    bestLen = bestX ~= nil and math.sqrt((bestX - bxR) ^ 2 + (bestY - byR) ^ 2) or nil,
                    bestFront = diag.bestFront, bestScore = diag.bestScore, rows = diag.rows or {},
                    escapes = M.routeEscapes or 0,
                })
            end
            if bestX ~= nil then
                M.pinFailKey = nil
                M.routeNoneAt = nil
                gx, gy, how = bestX, bestY, "route"
                routeOn = true
                if not M.pinEscapeHeld then
                    M.pinEscapeHeld = true
                    M.pinEscapeFollow = 0
                else
                    M.pinEscapeFollow = (M.pinEscapeFollow or 0) + 1
                end
                M.pinEscapeAllow = false
                M.routeVia = surround and "surround" or "pin"
                if confined or pinBlocked ~= nil or surround then
                    forwardRoute = true
                end
                if RS ~= nil then
                    RS.detour = { x = bestX, y = bestY, z = gz, expires = now + 180 }
                end
                local changed = true
                if BridgeFight.stepGoalX ~= nil and BridgeFight.stepGoalY ~= nil then
                    changed = math.abs(BridgeFight.stepGoalX - bestX) > 0.5
                        or math.abs(BridgeFight.stepGoalY - bestY) > 0.5
                end
                if changed then
                    log(string.format("route exit start body=%.2f,%.2f goal=%.2f,%.2f rad=%.1f d=%.2f clear=%.2f open=%d press=%d n=%d front=%d safe=%d",
                        bxR, byR, bestX, bestY, bestRad, d, bestMin, bestOpen, S.pressN or 0, S.n or 0,
                        diag.bestFront or 0, diag.safe or 0))
                    if SWMDevTrace ~= nil then
                        devTrace("melee.route_exit", {
                            kind = "start", body = traceUnitId(body), bodyX = bxR, bodyY = byR,
                            target = traceUnitId(t), goalX = bestX, goalY = bestY, rad = bestRad,
                            d = d, bestMin = bestMin, open = bestOpen, pin = pinKey, blocked = blkKey,
                            confined = confined, pressN = S.pressN or 0, n = S.n or 0,
                            front = diag.bestFront or 0, safe = diag.safe or 0, score = diag.bestScore,
                            via = surround and "surround" or "pin", reason = surround and "surround" or "pin",
                            owner = "retreatTick", motion = "route_forward",
                            commit = not wasHeld, replan = wasHeld,
                            crowded = S.crowded == true, nearN = S.nearN or 0,
                            otherNear = S.otherNear or 0, sectorN = S.sectorN or 0,
                            opposite = S.opposite or 0, g2 = S.g2 or 0, g25 = S.g25 or 0,
                            cx = S.cx, cy = S.cy, centerDist = S.centerDist, standD = S.standD,
                            crowdCx = diag.crowdCx, crowdCy = diag.crowdCy, crowdN = diag.crowdN,
                            octants = S ~= nil and S.ringOctants or nil,
                            maxGap = S ~= nil and S.ringMaxGap or nil,
                            scanLimit = S ~= nil and S.aggLimit or nil,
                            count = S ~= nil and S.ringCount or nil,
                            near = S ~= nil and S.ringNearest or nil,
                            dirX = bestX - bxR, dirY = bestY - byR,
                            len = math.sqrt((bestX - bxR) ^ 2 + (bestY - byR) ^ 2),
                            clear = bestMin, leash = BridgeFight.footLeash(mode),
                            redD = redD0, escapes = M.routeEscapes or 0,
                        })
                    end
                end
            elseif M.pinFailKey ~= scanKey and now - (M.routeNoneAt or -999) >= 30 then
                M.pinFailKey = scanKey
                M.routeNoneAt = now
                log(string.format("route exit none body=%.2f,%.2f pin=%s confined=%s blocked=%s press=%d n=%d point=%d leash=%d cand=%d fit=%d away=%d path=%d min=%d open=%d need=%.2f",
                    bxR, byR, pinKey, tostring(confined), blkKey ~= "" and blkKey or "none",
                    S.pressN or 0, S.n or 0, diag.point or 0, diag.leash or 0, diag.cand or 0,
                    diag.fit or 0, diag.away or 0, diag.path or 0, diag.min or 0, diag.open or 0,
                    diag.minNeed or 0))
                if SWMDevTrace ~= nil then
                    devTrace("melee.route_exit", {
                        kind = "none", body = traceUnitId(body), bodyX = bxR, bodyY = byR,
                        target = traceUnitId(t), d = d, pin = pinKey, blocked = blkKey,
                        confined = confined, via = surround and "surround" or "pin",
                        reason = "no_candidate", owner = "retreatTick",
                        pressN = S.pressN or 0, n = S.n or 0, crowded = S.crowded == true,
                        nearN = S.nearN or 0, otherNear = S.otherNear or 0,
                        sectorN = S.sectorN or 0, opposite = S.opposite or 0,
                        cx = S.cx, cy = S.cy, centerDist = S.centerDist, standD = S.standD,
                        octants = S ~= nil and S.ringOctants or nil,
                        maxGap = S ~= nil and S.ringMaxGap or nil,
                        point = diag.point or 0, leashOK = diag.leash or 0, cand = diag.cand or 0,
                        fit = diag.fit or 0, away = diag.away or 0, path = diag.path or 0,
                        min = diag.min or 0, open = diag.open or 0, need = diag.minNeed,
                        redD = redD0, leash = BridgeFight.footLeash(mode),
                    })
                end
            end
        end
    end
    if gx == nil then
        if now >= (M.cooldownLogAt or 0) then
            M.cooldownLogAt = now + 60
            vlog(string.format("retreat blocked reason=no goal d=%.2f", d))
        end
        if SWMDevTrace ~= nil and M.navBlockTick ~= (Bridge ~= nil and Bridge.tick or nil) then
            M.navBlockTick = Bridge ~= nil and Bridge.tick or nil
            devTrace("melee.nav_block", {
                reason = "no_goal", d = d, range = range, maxGap = maxGap, phase = M.phase,
                crowded = S ~= nil and S.crowded == true, n = S ~= nil and S.n or 0,
                pressN = S ~= nil and S.pressN or 0, nearN = S ~= nil and S.nearN or 0,
                otherNear = S ~= nil and S.otherNear or 0, sectorN = S ~= nil and S.sectorN or 0,
                centerDist = S ~= nil and S.centerDist or nil,
                bodyX = body:getX(), bodyY = body:getY(),
                targetX = t ~= nil and t:getX() or nil, targetY = t ~= nil and t:getY() or nil,
            })
        end
        return false
    end
    if how == "route" and forwardRoute then
        clearOwnedPose(body, bK0 == -1)
        pcall(function() BridgeMove.endFollowBump(body, "") end)
        pcall(function() BridgeMove.setCollide(body, true) end)
        local ran = false
        local runWhy = nil
        local runPu = nil
        local runClear = false
        if bK0 == -1 and type(BridgeMove.facingOff) == "function" and type(BridgeMove.pivotToward) == "function" then
            local off = BridgeMove.facingOff(body, gx, gy)
            if off == nil or off > 30 then
                pcall(function() BridgeMove.pivotToward(body, gx, gy, 360) end)
            end
        end
        BridgeMove.walkType = "Run"
        local okRun = pcall(function()
            ran = BridgeMove.goStraight(body, gx, gy, gz, true,
                function(b, x, y, zzz) return BridgeFight.footClear(b, x, y, zzz) end, false, true) == true
        end)
        if not okRun or not ran then
            runPu = BridgeMove.follow ~= nil and BridgeMove.follow.pathUntil or nil
            pcall(function() runClear = BridgeFight.footClear(body, gx, gy, gz) == true end)
            if not okRun then runWhy = "error"
            elseif not runClear then runWhy = "goal_not_footClear"
            else runWhy = "drive_false" end
            if M.pinRunKey ~= runWhy then
                M.pinRunKey = runWhy
                log(string.format("route exit run fail body=%.2f,%.2f goal=%.2f,%.2f why=%s pathUntil=%s clear=%s",
                    body:getX(), body:getY(), gx, gy, runWhy, tostring(runPu), tostring(runClear)))
                if SWMDevTrace ~= nil then
                    devTrace("melee.route_exit", {
                        kind = "run_fail", body = traceUnitId(body), bodyX = body:getX(), bodyY = body:getY(),
                        goalX = gx, goalY = gy, why = runWhy, pathUntil = runPu, clear = runClear,
                    })
                end
            end
            BridgeMove.walkType = "Walk"
            pcall(function() BridgeMove.goToward(body, gx, gy, gz, true) end)
        elseif M.pinRunKey ~= "run_ok" then
            M.pinRunKey = "run_ok"
            log(string.format("route exit run start body=%.2f,%.2f goal=%.2f,%.2f",
                body:getX(), body:getY(), gx, gy))
            if SWMDevTrace ~= nil then
                devTrace("melee.route_exit", {
                    kind = "run_start", body = traceUnitId(body), bodyX = body:getX(), bodyY = body:getY(),
                    goalX = gx, goalY = gy,
                })
            end
        end
        setMeleeStepRecord(t, gx, gy, gz, "route_forward", t:getX(), t:getY())
        BridgeMelee.publishFacade({
            state = "step",
            info = string.format("step route %.1f", math.sqrt((gx - body:getX()) ^ 2 + (gy - body:getY()) ^ 2)),
        })
        setPhase("retreat_move", "route exit")
        return true
    end
    local exitStep = (how == "exit" or how == "kitchen") and gx ~= nil
    local bump = BridgeFight.footBump(body)
    if exitStep then
        clearOwnedPose(body, false)
        pcall(function() BridgeMove.endFollowBump(body, "") end)
        pcall(function() BridgeMove.setCollide(body, true) end)
        if BridgeMove.doorAct ~= nil and type(BridgeMove.doorStep) == "function" then
            local doorBusy = false
            pcall(function() doorBusy = BridgeMove.doorStep(body) == true end)
            if doorBusy then
                setMeleeStepRecord(t, gx, gy, gz, how, t:getX(), t:getY())
                BridgeMelee.publishFacade({
                    state = "step",
                    info = string.format("step %s %.1f", tostring(how),
                        math.sqrt((gx - body:getX()) ^ 2 + (gy - body:getY()) ^ 2)),
                })
                setPhase("retreat_move", how == "route" and "route exit" or "standoff")
                return true
            end
        end
        local ran = false
        local okRun, errRun = pcall(function()
            ran = BridgeMove.goStraight(body, gx, gy, gz, true,
                function(b, x, y, zzz) return BridgeFight.footClear(b, x, y, zzz) end, false, true) == true
        end)
        if not okRun then logErrorOnce("exit step run", errRun) end
        if not okRun or not ran then
            local walked = false
            local okWalk, errWalk = pcall(function()
                walked = BridgeMove.goStraight(body, gx, gy, gz, false,
                    function(b, x, y, zzz) return BridgeFight.footClear(b, x, y, zzz) end, false, true) == true
            end)
            if not okWalk then logErrorOnce("exit step walk", errWalk) end
            if not walked then
                local okToward, errToward = pcall(function() BridgeMove.goToward(body, gx, gy, gz, true) end)
                if not okToward then logErrorOnce("exit step goToward", errToward) end
            end
        end
        BridgeMove.walkType = "Run"
    else
        local ok = BridgeMove.goStraight(body, gx, gy, gz, false,
            function(b, x, y, zzz) return BridgeFight.footClear(b, x, y, zzz) end,
            true, true)
        if not ok then
            pcall(function() BridgeMove.goToward(body, gx, gy, gz, true) end)
        end
        BridgeFight.setCombatPose(body, "melee_step", bump, true)
    end
    local fx, fy = t:getX(), t:getY()
    local mdx, mdy = gx - body:getX(), gy - body:getY()
    local mlen = math.sqrt(mdx * mdx + mdy * mdy)
    local faceChanged = M.retreatFaceT ~= t or M.retreatFaceGX ~= gx or M.retreatFaceGY ~= gy
        or M.retreatFaceFY ~= fy or M.retreatFaceWhy ~= how
    local faceX, faceY
    if exitStep then
        faceX, faceY = gx, gy
    elseif how ~= "exit" or mlen <= 0.001 then
        faceX, faceY = fx, fy
    else
        faceX, faceY = body:getX() - mdx, body:getY() - mdy
    end
    local off = faceOff(body, faceX, faceY)
    if faceChanged or off > 15 then
        local tick = Bridge ~= nil and Bridge.tick or nil
        if not (tick ~= nil and M.lastFaceTick == tick - 1 and off <= 30) then
            pcall(function() body:faceLocationF(faceX, faceY) end)
            if how == "exit" and mlen > 0.001 and BridgeMove ~= nil and type(BridgeMove.pivotToward) == "function" then
                pcall(function() BridgeMove.pivotToward(body, faceX, faceY, 360) end)
            end
            M.retreatFaceT, M.retreatFaceGX, M.retreatFaceGY, M.retreatFaceWhy = t, gx, gy, how
            M.retreatFaceFX, M.retreatFaceFY = fx, fy
            markFace(body, "retreat_face", faceX, faceY, t)
        end
    end
    if not exitStep then BridgeMove.walkType = "Walk" end
    setMeleeStepRecord(t, gx, gy, gz, how, fx, fy)
    BridgeMelee.publishFacade({
        state = "step",
        info = string.format("step %s %.1f", tostring(how), math.sqrt((gx - body:getX()) ^ 2 + (gy - body:getY()) ^ 2)),
    })
    if SWMDevTrace ~= nil then
        devTrace("melee.decision", {
            action = "retreat", target = traceUnitId(t), body = traceUnitId(body),
            d = d, range = range, want = want, gx = gx, gy = gy, how = how, maxGap = maxGap,
            time = now, targetState = tostring(t:getActionStateName()),
            bodyX = body:getX(), bodyY = body:getY(), targetX = t:getX(), targetY = t:getY(),
        })
    end
    setPhase("retreat_move", how == "route" and "route exit" or "standoff")
    return true
end

local SECOND_NODE = { AttackKnife = true, AttackKnifeFloor = true, AttackStomp = true, Attack1HFloor = true,
    Attack2HFloor = true, AttackS1Floor = true, AttackS1 = true, AttackS2 = true }

function BridgeMelee.beginSwing(body, t, opts)
    opts = opts or {}
    local now = Bridge.time or 0
    local anim = opts.anim
    local len = opts.len or 60
    local at = opts.at or 28
    pcall(function() BridgeMove.stopPath(body) end)
    clearOwnedPose(body, false)
    pcall(function()
        local st = body:getActionStateName()
        if st ~= "idle" then
            if opts.logState then vlog("swing from state " .. tostring(st) .. ": to idle first") end
            body:changeState(ZombieIdleState.instance())
        end
    end)
    pcall(function() body:faceLocationF(t:getX(), t:getY()) end)
    markFace(body, "swing_start", t:getX(), t:getY(), t)
    pcall(function() body:setVariable(HIT_VAR, false) end)
    pcall(function() body:setVariable("BumpAnimFinished", false) end)
    if opts.sound ~= nil then pcall(function() body:playSound(opts.sound) end) end
    if opts.voice ~= nil then pcall(function() BridgeSound.voiceAuto(body, opts.voice, 40) end) end
    BridgeMelee.setPose(body, anim, false)
    if Bridge.mp then
        pcall(function() sendClientCommand(BridgeData.owner(), "Bridge", "look", { a = anim }) end)
    end
    M.phase = "swing"
    M.engaged = true
    M.suspendReason = nil
    M.swingWasBwd = opts.swingWasBwd == true
    M.swingStartX, M.swingStartY = body:getX(), body:getY()
    M.swingMoveTicks = 0
    M.lastSwingNow = now
    M.hitAt = nil
    BridgeMelee.publishFacade({
        target = t,
        anim = anim,
        kind = opts.kind,
        state = "swing",
        swingStart = now,
        swingLen = len,
        attackAt = at,
        hit = false,
        swingStartX = M.swingStartX,
        swingStartY = M.swingStartY,
        info = opts.info,
        lastSwingAt = now,
        floorSwing = opts.floorSwing == true,
    })
    setPhase("swing", opts.reason)
    if SWMDevTrace ~= nil then
        devTrace("melee.swing_begin", {
            anim = anim, kind = opts.kind, len = len, at = at, reason = opts.reason,
            backwards = opts.swingWasBwd == true,
            target = traceUnitId(t), body = traceUnitId(body),
            bodyX = body:getX(), bodyY = body:getY(), targetX = t:getX(), targetY = t:getY(),
        })
    end
    return true
end

function BridgeMelee.startShove(body, t, anim)
    if body == nil or t == nil then return false end
    anim = anim or "Shove"
    local now = Bridge.time or 0
    if not BridgeMelee.shoveReady(now) then
        log(string.format("shove blocked cooldown %.1f ticks", (M.pub.shoveReadyAt or 0) - now))
        return false
    end
    local len, at = BridgeFight.swingTiming(anim)
    local ok = BridgeMelee.beginSwing(body, t, {
        anim = anim,
        kind = "shove",
        len = len,
        at = at,
        info = "shove " .. tostring(len) .. "f",
        reason = "shove",
        sound = (anim == "Shove" or anim == "NA_ShoveBwd") and "AttackShove" or nil,
        voice = "MeleeShove",
        floorSwing = false,
        swingWasBwd = anim == "NA_ShoveBwd",
    })
    if not ok then return false end
    if SWMDevTrace ~= nil then
        devTrace("melee.shove_start", {
            target = traceUnitId(t), body = traceUnitId(body), len = len, at = at,
            anim = tostring(anim), gap = dist(body, t),
            bodyX = body:getX(), bodyY = body:getY(), targetX = t:getX(), targetY = t:getY(),
        })
    end
    vlog(string.format("shove start len=%d anim=%s gap=%.2f", len, tostring(anim), dist(body, t)))
    return true
end

function BridgeMelee.gunShove(body, t)
    local SHOVE = BridgeFight.SHOVE or {}
    if SHOVE.ON ~= 1 then return false end
    if body == nil or t == nil then return false end
    if BridgeGunfight ~= nil and BridgeGunfight.gunShoveRetargetAt ~= nil then return false end
    if type(BridgeMelee.startShove) ~= "function" or type(BridgeMelee.shoveReady) ~= "function" then return false end
    if not BridgeMelee.shoveReady() then return false end
    local cls = BridgeFight.classifyTarget(t)
    if cls.kind ~= "standing" or not cls.shoveable then return false end
    local reach = BridgeFight.weaponReach(body)
    if dist(body, t) > reach.shoveGunReach then return false end
    if BridgeGunfight ~= nil then
        BridgeGunfight.target = nil
        BridgeGunfight.aimUntil = nil
        BridgeGunfight.nextShotAt = nil
        BridgeGunfight.plantRequired = false
        BridgeGunfight.moving = false
        BridgeGunfight.state = "idle"
        BridgeGunfight.gunShoveTarget = t
        BridgeGunfight.shovePreferred = t
    end
    local hand = nil
    pcall(function() hand = body:getPrimaryHandItem() end)
    local held = hand ~= nil and BridgeGunfight ~= nil and BridgeGunfight.gunItem ~= nil
        and hand == BridgeGunfight.gunItem
    local rifle = false
    if held and BridgeGunRules ~= nil then
        pcall(function() rifle = BridgeGunRules.kind(hand) ~= "Handgun" end)
    end
    local butt = BridgeFight.buttstrokeOn() and rifle
    local ok = BridgeMelee.startShove(body, t, butt and BridgeFight.BUTTSTROKE_ANIM or nil)
    if ok then
        if type(BridgeMelee.setGunShoveSwing) == "function" then BridgeMelee.setGunShoveSwing(true) end
        if BridgeGunfight ~= nil then
            BridgeGunfight.info = "shove"
            BridgeGunfight.gunShoveAt = Bridge.time
            BridgeGunfight.gunShoveRetargetAt = (Bridge.time or 0) + (BridgeFight.swingLen or 0)
            if Bridge.verbose and BridgeLog ~= nil and BridgeLog.on() then
                log(string.format("gun shove start d=%.2f retarget in %d", dist(body, t), BridgeFight.swingLen or 0))
            end
        end
    end
    return ok
end

local function swingBackStep(body, t, S)
    if body == nil or t == nil then return false end
    local bx, by, bz = body:getX(), body:getY(), body:getZ()
    local dx, dy = bx - t:getX(), by - t:getY()
    local len = math.sqrt(dx * dx + dy * dy)
    if len < 0.001 and S ~= nil and S.pushX ~= nil and S.pushY ~= nil then
        local pl = math.sqrt(S.pushX * S.pushX + S.pushY * S.pushY)
        if pl > 0.001 then
            dx, dy, len = S.pushX / pl, S.pushY / pl, 1
        end
    end
    if len < 0.001 then return false end
    dx, dy = dx / len, dy / len
    local clearFn = function(b, x, y, z) return BridgeFight.footClear(b, x, y, z) end
    local gx, gy = bx + dx * 0.9, by + dy * 0.9
    if not BridgeFight.footClear(body, gx, gy, bz) then
        gx, gy = bx + dx * 0.45, by + dy * 0.45
        if not BridgeFight.footClear(body, gx, gy, bz) then return false end
    end
    local ok = BridgeMove.goStraight(body, gx, gy, bz, false, clearFn, true)
    if not ok then return false end
    BridgeMove.walkType = "Walk"
    return true
end

local function swingTick(body, red, mode, S, now)
    BridgeWeapon.lastFight = now
    local P = M.pub
    local t = P.target
    if t ~= nil then faceSoft(body, t, "swing_tick", 8) end
    local targetAttackingNow = t ~= nil and enemyState(t) == "attack"
    local pressuredNow = targetAttackingNow or M.swingWasBwd
        or (S ~= nil and (S.crowded == true or ((S.pressN or 0) >= 2 and (S.n or 0) >= 2)))
    local animFinished = false
    pcall(function() animFinished = body:getVariableBoolean("BumpAnimFinished") == true end)
    local backStepActive = pressuredNow and not P.floorSwing and P.anim ~= "NA_ShoveBwd" and t ~= nil
    if backStepActive and not animFinished then
        local moved = swingBackStep(body, t, S)
        if moved then
            if BridgeFight ~= nil and type(BridgeFight.setCombatPose) == "function" then
                pcall(function() BridgeFight.setCombatPose(body, "melee", P.anim, false) end)
            end
            M.swingMoveTicks = (M.swingMoveTicks or 0) + 1
        end
    end
    sampleTarget(body, t, now)
    if M.lastSwingNow ~= nil and now - M.lastSwingNow > SWING_GAP_LOG then
        local gap = now - M.lastSwingNow
        local start = P.swingStart or now
        log(string.format("swing gap %d ticks age=%.2fs phase=%s state=%s",
            gap, (now - start) / 60, tostring(M.phase), tostring(P.state)))
        BridgeMelee.publishFacade({ swingStart = start + gap - 1 })
        P = M.pub
    end
    M.lastSwingNow = now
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
                BridgeMelee.publishFacade({
                    shoveStreak = streak,
                    shoveReadyAt = readyAt,
                })
            end
            BridgeMelee.publishFacade({ state = "idle" })
            M.lastSwingNow = nil
            M.hitAt = nil
            setPhase("recover", "no anim")
            return true
        end
    end
    if not P.hit and (mark or age >= attackAt) then
        BridgeMelee.publishFacade({ hit = true })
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
                BridgeMelee.publishFacade({
                    shoveStreak = streak,
                    shoveReadyAt = readyAt,
                    info = string.format("shove %d%s", res.count or 0, res.crit and " KD" or ""),
                })
                vlog(string.format("shove: %d target(s) crit=%s (%.0f%%) streak=%d",
                    res.count or 0, tostring(res.crit), res.chance or 0, streak))
                if SWMDevTrace ~= nil then
                    devTrace("melee.shove_result", {
                        target = traceUnitId(t), body = traceUnitId(body),
                        count = res.count or 0, hits = res.hits or 0, lethal = res.lethal == true,
                        crit = res.crit == true, chance = res.chance or 0, d = dist(body, t),
                        bodyX = body:getX(), bodyY = body:getY(), targetX = t:getX(), targetY = t:getY(),
                    })
                end
            end
        elseif t ~= nil and BridgeMelee.validTarget(t, body, red, mode) then
            local w = BridgeFight.weapon(body)
            local reach = BridgeFight.weaponReach(body, w)
            local cls = BridgeFight.classifyTarget(t)
            local ok, res, strengthXp = pcall(function() return BridgeFight.hitTarget(body, w, t, false, nil, reach, cls.kind) end)
            BridgeMelee.publishFacade({ info = ok and ("swing " .. tostring(res)) or ("hit error: " .. tostring(res)) })
            if SWMDevTrace ~= nil then
                devTrace("melee.hit_result", {
                    target = traceUnitId(t), body = traceUnitId(body), ok = ok == true,
                    result = tostring(res), d = dist(body, t), anim = M.pub.anim,
                    bodyX = body:getX(), bodyY = body:getY(), targetX = t:getX(), targetY = t:getY(),
                })
            end
            if not ok or res ~= "hit" then
                local st, crawl = "?", false
                pcall(function() st = tostring(t:getActionStateName()) crawl = t:isCrawling() end)
                vlog("swing " .. tostring(M.pub.info) .. " target state=" .. st .. " crawling=" .. tostring(crawl))
            else
                local extras = 0
                pcall(function() extras = BridgeFight.multiHit(body, w, t, reach, S) or 0 end)
                BridgeMelee.awardHitXP(body, w, (strengthXp == true) and (1 + extras) or 0)
            end
        else
            vlog("swing lost target before the hit")
        end
    end
    if M.pub.hit and BridgeMelee.playerFar(body, red, mode) then
        BridgeMelee.breakOff(body, "player far", "gave up mid-swing: player far", true)
        return false
    end
    if (age >= swingLen or (backStepActive and animFinished and P.hit)) and M.hitAt ~= now then
        local kind = M.pub.kind
        M.hitAt = nil
        M.lastSwingNow = nil
        BridgeMelee.publishFacade({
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
        local wasBwdEnd = M.swingWasBwd
        M.swingWasBwd = false
        if SWMDevTrace ~= nil then
            local sxw = M.swingStartX or body:getX()
            local syw = M.swingStartY or body:getY()
            local dxw, dyw = body:getX() - sxw, body:getY() - syw
            devTrace("melee.swing_end", {
                anim = tostring(M.pub.anim), kind = tostring(kind),
                hit = M.pub.hit == true, dx = dxw, dy = dyw,
                dist = math.sqrt(dxw * dxw + dyw * dyw),
                bump = tostring(body:getBumpType()), target = traceUnitId(t), body = traceUnitId(body),
                bodyX = body:getX(), bodyY = body:getY(),
                phase = M.phase, wasBwd = wasBwdEnd, moveTicks = M.swingMoveTicks or 0,
            })
        end
        M.swingMoveTicks = 0
        BridgeMelee.publishFacade({ state = "idle" })
        setPhase("recover", kind == "shove" and "shove" or "swing")
        return true
    end
    return true
end

function BridgeMelee.awardHitXP(body, item, strengthHits)
    if BridgeSkills == nil then return end
    if (strengthHits or 0) > 0 then
        pcall(function() BridgeSkills.add("Strength", strengthHits, "hit") end)
    end
    pcall(function()
        if BridgeSkills.categoryFor ~= nil then
            local cat = BridgeSkills.categoryFor(item)
            if cat ~= nil then
                BridgeSkills.add(cat, math.min((BridgeFight.lastRawDmg or 0) * 0.9, 3), "swing")
            end
        end
    end)
    pcall(function()
        if BridgeSkills.rollMaintenance ~= nil then
            local mxp = BridgeSkills.rollMaintenance(item)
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

local function startAttack(body, red, t, mode, item, range, d, S, now, closing)
    local cls = BridgeFight.classifyTarget(t)
    local prone = cls.floorAnim
    if BridgeFight.playerInArc(body, red, item) then pcall(function() BridgeCallout.inTheWay() end) end
    local crit, critChance, critMult = BridgeFight.critRoll(item)
    BridgeMelee.publishFacade({ swingCrit = crit, swingCritChance = critChance, swingCritMult = critMult, floorSwing = prone })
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
    if not prone then
        local targetAttackingNow = enemyState(t) == "attack"
        local heavyPressure = S ~= nil and (S.crowded == true or ((S.pressN or 0) >= 2 and (S.n or 0) >= 2))
        local estLen = tonumber(M.pub.swingLen) or 60
        local projected = d - (closing or 0) * estLen
        local ctxB = BridgeMelee.reachContext(range)
        if targetAttackingNow or heavyPressure or ((closing or 0) > 0 and projected < ctxB.retreatGap) then
            local back = BridgeFight.backAttackNode(anim)
            if back ~= nil then anim = back end
        end
    end
    local sfLen, sfAt, sfSpeed = BridgeFight.swingFrames(body, item, anim, crit)
    if sfSpeed ~= nil then pcall(function() body:setVariable("NotAloneCombatSpeed", sfSpeed) end) end
    if Bridge.verbose and S ~= nil and S.enemies ~= nil then
        local near = {}
        for i = 1, #S.enemies do
            local e = S.enemies[i]
            if e.z ~= nil and e.danger == true and e.downed ~= true and e.dSelf ~= nil and e.dSelf <= 1.6 then
                near[#near + 1] = string.format("%.2f:%s", e.dSelf, enemyState(e.z))
            end
        end
        local tst = "?"
        pcall(function() tst = tostring(t:getActionStateName()) end)
        vlog(string.format("attack near states: %s target=%.2f:%s", table.concat(near, ","), d, tst))
    end
    local isBwd = string.sub(anim, -3) == "Bwd"
    local ok = BridgeMelee.beginSwing(body, t, {
        anim = anim,
        kind = "hit",
        len = sfLen,
        at = sfAt,
        info = "swing " .. anim .. " " .. tostring(sfLen) .. "f",
        reason = "attack",
        sound = swingSound,
        voice = "MeleeAttack",
        floorSwing = prone,
        swingWasBwd = isBwd,
        logState = true,
    })
    if not ok then return false end
    if SWMDevTrace ~= nil then
        devTrace("melee.decision", {
            action = "attack", target = traceUnitId(t), body = traceUnitId(body),
            d = d, range = range, closing = closing, anim = anim, backwards = isBwd,
            targetState = tostring(t:getActionStateName()), phase = M.phase,
            bodyX = body:getX(), bodyY = body:getY(), targetX = t:getX(), targetY = t:getY(),
        })
    end
    vlog(string.format("swing start %s kind=hit back=%s gap=%.2f len=%d since=%.2fs range=%.2f dt=%.3f",
        tostring(anim), tostring(isBwd), d, sfLen,
        M.pub.lastSwingAt and (now - M.pub.lastSwingAt) / 60 or -1,
        range or -1, Bridge.dt or 1))
    return true
end

function BridgeMelee.tick(body, red, mode, S)
    if body == nil or red == nil or BridgeFight == nil then return false end
    if type(BridgeFight.attackAnims) ~= "function" then return false end
    mode = mode or BridgeMelee.mode()
    if S == nil and BridgeFight.combatSnapshot ~= nil then S = BridgeFight.combatSnapshot(body, red) end
    local now = Bridge.time or 0
    local P = M.pub
    local modeName = BridgeFight.guardOnly and "bodyguard"
        or (BridgeData ~= nil and BridgeData.combatOf ~= nil and BridgeData.combatOf(Bridge.store) or "?")
    if M.stairStep ~= nil and M.stairStep.mode == "down" then stairDownCheckBottom(body, now) end
    if M.phase == "swing" then return swingTick(body, red, mode, S, now) end
    stairTopUpdate(body, now)

    if SWMDevTrace ~= nil and BridgeFight.stepWhy == "escape" then
        local asnE = ""
        pcall(function() asnE = tostring(body:getActionStateName()) end)
        local sigE = asnE .. "|" .. tostring(M.phase) .. "|" .. tostring(BridgeMove.pendingClimb ~= nil)
        if M.escEntrySig ~= sigE then
            M.escEntrySig = sigE
            devTrace("melee.fence_escape", {
                kind = "tick", asn = asnE, phase = M.phase,
                pending = BridgeMove.pendingClimb ~= nil,
                bodyX = body:getX(), bodyY = body:getY(),
            })
        end
    end
    if BridgeFight.stepWhy == "escape" and BridgeFight.stepGoalX ~= nil then
        local gx, gy, gz = BridgeFight.stepGoalX, BridgeFight.stepGoalY, BridgeFight.stepGoalZ
        local edgeKind = nil
        if BridgeMove ~= nil and type(BridgeMove.edgeOnLine) == "function" then
            pcall(function() edgeKind = BridgeMove.edgeOnLine(body, gx, gy, gz, 2) end)
        end
        if edgeKind ~= "fence" then
            BridgeFight.clearStepRecord()
            M.escapePathAt, M.escapePathX, M.escapePathY = nil, nil, nil
            BridgeMelee.publishFacade({ state = "idle", info = "escape done" })
            log(string.format("escape done body=%.2f,%.2f goal=%.1f,%.1f", body:getX(), body:getY(), gx, gy))
            if SWMDevTrace ~= nil then
                M.escapeAsn = nil
                devTrace("melee.fence_escape", {
                    kind = "done", body = traceUnitId(body),
                    bodyX = body:getX(), bodyY = body:getY(), goalX = gx, goalY = gy, goalZ = gz,
                })
            end
            return true
        end
        local asn = ""
        pcall(function() asn = tostring(body:getActionStateName()) end)
        if SWMDevTrace ~= nil and M.escapeAsn ~= asn then
            local zlist = {}
            if S ~= nil and S.enemies ~= nil then
                for i = 1, #S.enemies do
                    local en = S.enemies[i]
                    if en.z ~= nil and en.downed ~= true and en.dSelf ~= nil and en.dSelf <= 3.0 then
                        local est = enemyState(en.z)
                        zlist[#zlist + 1] = string.format("%s@%.2f,%.2f:d=%.2f:%s",
                            tostring(traceUnitId(en.z)), en.x or en.z:getX(), en.y or en.z:getY(),
                            en.dSelf, est)
                    end
                end
            end
            devTrace("melee.fence_escape", {
                kind = "state", from = M.escapeAsn, asn = asn,
                body = traceUnitId(body), bodyX = body:getX(), bodyY = body:getY(),
                goalX = gx, goalY = gy, pending = BridgeMove.pendingClimb ~= nil,
                escapePathAt = M.escapePathAt, climbUntil = BridgeMove.climbUntil,
                zombies = zlist,
            })
            M.escapeAsn = asn
        end
        if BridgeMove.pendingClimb ~= nil then
            pcall(function() BridgeMove.climbStep(body) end)
            return true
        end
        if asn == "climbfence" then return true end
        if M.escapePathAt == nil then
            M.escapePathAt = now
            M.escapePathX, M.escapePathY = body:getX(), body:getY()
        elseif now - M.escapePathAt >= FLEE.STUCK then
            local moved = math.sqrt((body:getX() - (M.escapePathX or body:getX())) ^ 2
                + (body:getY() - (M.escapePathY or body:getY())) ^ 2)
            if moved < 0.4 then
                BridgeFight.clearStepRecord()
                M.escapePathAt, M.escapePathX, M.escapePathY = nil, nil, nil
                BridgeMelee.publishFacade({ state = "idle", info = "escape stalled" })
                log(string.format("escape stalled moved=%.2f body=%.2f,%.2f goal=%.1f,%.1f",
                    moved, body:getX(), body:getY(), gx, gy))
                if SWMDevTrace ~= nil then
                    M.escapeAsn = nil
                    devTrace("melee.fence_escape", {
                        kind = "stalled", asn = asn, moved = moved, body = traceUnitId(body),
                        bodyX = body:getX(), bodyY = body:getY(), goalX = gx, goalY = gy,
                    })
                end
                return true
            end
            M.escapePathAt = now
            M.escapePathX, M.escapePathY = body:getX(), body:getY()
        end
        if now >= (BridgeMove.climbUntil or 0) then
            BridgeFight.clearStepRecord()
            M.escapePathAt, M.escapePathX, M.escapePathY = nil, nil, nil
            BridgeMelee.publishFacade({ state = "idle", info = "escape ended" })
            log(string.format("escape ended no climb body=%.2f,%.2f goal=%.1f,%.1f", body:getX(), body:getY(), gx, gy))
            if SWMDevTrace ~= nil then
                M.escapeAsn = nil
                devTrace("melee.fence_escape", {
                    kind = "ended", asn = asn, body = traceUnitId(body),
                    bodyX = body:getX(), bodyY = body:getY(), goalX = gx, goalY = gy,
                })
            end
            return true
        end
        return true
    end

    local prev = P.target
    if prev == nil then
        M.pinEscapeHeld = false
        M.pinEscapeFollow = 0
        M.pinEscapeAllow = false
        M.pinConfinedPrev = false
    end
    local prevSameFloor = prev ~= nil and math.abs(prev:getZ() - body:getZ()) < 0.8
    local prevValid = prev ~= nil and prevSameFloor and BridgeMelee.validTarget(prev, body, red, mode)
    local T = selectThreat(body, red, mode, S)
    if T == nil and prevValid and M.threat ~= nil and M.threat.z == prev
            and math.abs(prev:getZ() - body:getZ()) < 0.8 then
        T = M.threat
    end
    if T == nil then
        M.threat = nil
        if M.stairTop ~= nil then pcall(function() BridgeMove.stopPath(body) end) end
        if S ~= nil and ((S.n or 0) >= 2 or M.exitGoal ~= nil) then
            local bsqN = nil
            local bKN = -1
            pcall(function() bsqN = body:getCurrentSquare() end)
            if bsqN ~= nil and BridgeDoors ~= nil and type(BridgeDoors.enclosureKey) == "function" then
                pcall(function() bKN = BridgeDoors.enclosureKey(bsqN) end)
            end
            if bKN ~= -1 then
                local nearE, nearED = nil, math.huge
                if S.enemies ~= nil then
                    for i = 1, #S.enemies do
                        local en = S.enemies[i]
                        if en.z ~= nil and en.danger == true and en.downed ~= true
                                and en.dSelf ~= nil and en.dSelf < nearED then
                            nearED = en.dSelf
                            nearE = en.z
                        end
                    end
                end
                if nearE ~= nil then
                    if M.exitGoal == nil and dist(body, nearE) > 1.6 then
                        local bxN, byN = body:getX(), body:getY()
                        local rxN, ryN = red:getX(), red:getY()
                        local vxN, vyN = rxN - bxN, ryN - byN
                        local pdN = math.sqrt(vxN * vxN + vyN * vyN)
                        if pdN > 1.2 then
                            local uxN, uyN = vxN / pdN, vyN / pdN
                            local stepN = math.min(1.0, pdN - 1.1)
                            local txN, tyN = bxN + uxN * stepN, byN + uyN * stepN
                            local zN = math.floor(body:getZ())
                            local cellN = getCell()
                            local tsqN = cellN ~= nil
                                and cellN:getGridSquare(math.floor(txN), math.floor(tyN), zN) or nil
                            local tKN = -1
                            if tsqN ~= nil then
                                pcall(function() tKN = BridgeDoors.enclosureKey(tsqN) end)
                            end
                            if tKN ~= -1 and BridgeFight.footClear(body, txN, tyN, zN) then
                                local movedN = false
                                local okMoveN, errMoveN = pcall(function()
                                    movedN = BridgeMove.goStraight(body, txN, tyN, zN, false,
                                        function(b, x, y, zzz) return BridgeFight.footClear(b, x, y, zzz) end,
                                        false, true) == true
                                end)
                                if not okMoveN then logErrorOnce("fallback step", errMoveN) end
                                if movedN then
                                    setMeleeStepRecord(nearE, txN, tyN, zN, "fallback", nearE:getX(), nearE:getY())
                                    BridgeMelee.publishFacade({ state = "step", info = "step fallback" })
                                    setPhase("retreat_move", "standoff")
                                    return true
                                end
                            end
                        end
                    end
                    local itemE = BridgeFight.weapon(body)
                    local rangeE = BridgeFight.weaponReach(body, itemE).range
                    local dE = dist(body, nearE)
                    local ctxE = BridgeMelee.reachContext(rangeE)
                    if retreatTick(body, red, nearE, mode, S, rangeE, dE, now, ctxE) then return true end
                end
                if M.exitGoal ~= nil then
                    BridgeFight.clearAimBump(body, "exit wait")
                    return false
                end
            end
        end
        if prev ~= nil or M.phase ~= "idle" or meleeStepActive() then
            BridgeMelee.resetCombat(body, "no target", "none")
            BridgeFight.clearAimBump(body, "no target")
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

    M.threat = T
    local t = T.z
    local picked = prev ~= t
    if picked then
        if prev ~= nil then
            vlog(string.format("target switched: d=%.2f (dred %.1f -> %.1f)",
                T.d or 0, dist(prev, red), dist(t, red)))
        else
            pcall(function()
                local foreign = BridgeData.foreign(t)
                if foreign or Bridge.verbose then
                    local banditNpc, banditHostile = BridgeData.bandit(t)
                    local line = string.format("target picked: hp=%.2f d=%.1f dred=%.1f state=%s foreign=%s hostile=%s",
                        t:getHealth(), dist(t, body), dist(t, red), tostring(t:getActionStateName()), tostring(foreign),
                        banditNpc and ("bandit " .. tostring(banditHostile)) or tostring(foreign and BridgeData.alifeHostile(t) or "-"))
                    if foreign then log(line) else vlog(line) end
                end
            end)
        end
        BridgeMelee.publishFacade({ target = t, info = "target picked", approachEnterAt = now })
        if M.phase == "approach" then setPhase("idle", "switch") end
        M.approachStuck = 0
    end
    if M.prevTarget ~= t then
        M.prevTarget = t
        M.prevTick = nil
        M.prevTX = nil
        M.prevTY = nil
    end

    local item = BridgeFight.weapon(body)
    local range = BridgeFight.weaponReach(body, item).range
    local d = dist(body, t)
    local cls = BridgeFight.classifyTarget(t)
    local targetDowned = cls.kind == "downed"
    local closing = sampleTarget(body, t, now)
    local ctx = BridgeMelee.reachContext(range)

    if picked then
        pcall(function() BridgeCallout.engage(t) end)
        if BridgeFight.isUnarmed(item) then pcall(function() BridgeCallout.unarmed() end) end
    end
    if d > mode.approach then
        if M.phase ~= "idle" or meleeStepActive() then
            BridgeMelee.resetCombat(body, "too far", "target too far, waiting")
            BridgeFight.clearAimBump(body, "too far")
        else
            BridgeMelee.publishFacade({ state = "idle", info = "target too far, waiting" }, { "target" })
            BridgeFight.clearAimBump(body, "too far")
            if M.engaged then log("suspend too far") end
            M.engaged = false
            M.suspendReason = "too far"
        end
        return false
    end

    M.engaged = true
    M.suspendReason = nil
    local threatGap = ctx.retreatGap
    if not targetDowned and cls.kind == "crawler" and CRAWLER_DAMAGE_REACH + 0.05 > threatGap then
        threatGap = CRAWLER_DAMAGE_REACH + 0.05
    end
    local approachGate = range + ctx.attackGap
    if not targetDowned and threatGap > approachGate then approachGate = threatGap end
    local walled = d <= range + ctx.attackGap and BridgeFight.wallBetween(body, t)
    local routeHold = false
    if BridgeRoute ~= nil and BridgeRoute.state ~= nil then
        local rdet = BridgeRoute.state.detour
        if rdet ~= nil and rdet.x ~= nil and rdet.expires ~= nil and now < rdet.expires
                and math.abs((rdet.z or body:getZ()) - body:getZ()) < 0.5 then
            routeHold = true
        end
    end
    local underAttack = false
    local attackerClose = false
    local otherThreatDist = math.huge
    if S ~= nil and S.enemies ~= nil then
        local bxT, byT = body:getX(), body:getY()
        for i = 1, #S.enemies do
            local en = S.enemies[i]
            local ez = en.z
            if ez ~= nil and en.danger == true and en.downed ~= true then
                local stz, proneNow = enemyState(ez)
                local exx, eyy = en.x or ez:getX(), en.y or ez:getY()
                local dd = math.sqrt((exx - bxT) ^ 2 + (eyy - byT) ^ 2)
                if ez ~= t and not proneNow and dd < otherThreatDist then otherThreatDist = dd end
                if stz == "attack" or stz == "staggerback" or (routeHold and stz == "lunge") then
                    local reachZ = ctx.retreatGap
                    if dd <= reachZ then underAttack = true end
                    if stz == "attack" and dd <= range + ctx.attackGap then attackerClose = true end
                end
            end
        end
    end
    local downedReach = M.pub.kind == "shove" and range or math.min(range, ctx.shoveCrowdRange)
    local downedGap = targetDowned and d > downedReach and otherThreatDist > 2.0 and not attackerClose
    if SWMDevTrace ~= nil and t ~= nil then
        local gzG = body:getZ()
        local bKG = -1
        if BridgeDoors ~= nil and type(BridgeDoors.enclosureKey) == "function" then
            local bsqG = body:getCurrentSquare()
            if bsqG ~= nil then pcall(function() bKG = BridgeDoors.enclosureKey(bsqG) end) end
        end
        local _, confinedG, pinG, blkKG, pinKG = pinProbe(body, t, gzG, bKG)
        local farG = d > approachGate or downedGap or walled
        local gateSig = tostring(blkKG) .. "|" .. tostring(confinedG) .. "|" .. tostring(pinKG)
            .. "|" .. tostring(farG) .. "|" .. tostring((S ~= nil and (S.pressN or 0) >= 1) or false)
            .. "|" .. tostring(BridgeFight.stepWhy)
        if M.pinGateSig ~= gateSig then
            M.pinGateSig = gateSig
            local rowsG, bestGX, bestGY, bestGG = nil, nil, nil, nil
            if (pinG ~= nil or confinedG or blkKG ~= "") and BridgeMove ~= nil
                    and type(BridgeMove.edgeBetween) == "function"
                    and type(BridgeMove.vaultSafe) == "function" then
                local bG, gG, rowsScan = scanFenceEscape(body, t, S, true)
                rowsG = rowsScan
                if bG ~= nil then bestGX, bestGY, bestGG = bG.x, bG.y, gG end
            end
            devTrace("melee.pin_gate", {
                body = traceUnitId(body), target = traceUnitId(t),
                bodyX = body:getX(), bodyY = body:getY(), targetX = t:getX(), targetY = t:getY(),
                d = d, approachGate = approachGate, gate = farG and "far" or "close",
                blocked = blkKG ~= "" and blkKG or "none", confined = confinedG == true, pin = pinKG,
                pressN = S ~= nil and S.pressN or 0, n = S ~= nil and S.n or 0,
                phase = M.phase, stepWhy = BridgeFight.stepWhy,
                fenceRows = rowsG, fenceBestX = bestGX, fenceBestY = bestGY, fenceBestGain = bestGG,
            })
        end
    end
    if d > approachGate or downedGap or walled then
        local gzE = body:getZ()
        local bKE = -1
        if BridgeDoors ~= nil and type(BridgeDoors.enclosureKey) == "function" then
            local bsqE = body:getCurrentSquare()
            if bsqE ~= nil then pcall(function() bKE = BridgeDoors.enclosureKey(bsqE) end) end
        end
        if M.exitGoal == nil and bKE == -1 and M.escapePathAt == nil and BridgeFight.stepWhy ~= "escape"
                and (M.fenceEarlyAt == nil or now >= M.fenceEarlyAt)
                and fenceCrowdN(S, FENCE_CROWD_RANGE) >= FENCE_CROWD_MIN then
            M.fenceEarlyAt = now + 5
            local _, confinedE, pinE = pinProbe(body, t, gzE, bKE)
            if confinedE or pinE ~= nil then
                if tryFenceEscape(body, t, S, now, true) then return true end
            end
        end
        if walled and underAttack then
            if retreatTick(body, red, t, mode, S, range, d, now, ctx) then return true end
        end
        local nearZ, nearD = nearestCloseEnemy(S, ctx.retreatGap + 0.6)
        if nearZ ~= nil and nearZ ~= t and nearD <= d - NEAR_MARGIN then
            if retreatTick(body, red, nearZ, mode, S, range, nearD, now, ctx) then return true end
        end
        if BridgeRoute ~= nil and BridgeRoute.state ~= nil then
            local rdet = BridgeRoute.state.detour
            if rdet ~= nil and rdet.x ~= nil and rdet.expires ~= nil and now < rdet.expires
                    and math.abs((rdet.z or body:getZ()) - body:getZ()) < 0.5 then
                if retreatTick(body, red, t, mode, S, range, d, now, ctx) then
                    local nd = BridgeRoute.state.detour
                    if nd ~= nil and nd.x ~= nil then return true end
                end
            end
        end
        if bKE == -1 and M.exitGoal == nil and M.escapePathAt == nil and BridgeFight.stepWhy ~= "escape"
                and surroundDanger(body, S, bKE) then
            if retreatTick(body, red, t, mode, S, range, d, now, ctx, true) then return true end
        end
        if meleeStepActive() then
            clearOwnedPose(body, false)
        end
        return approachTick(body, red, t, mode, item, range, d, modeName, now, S, ctx, closing)
    end

    local routeKeep = BridgeRoute ~= nil and BridgeRoute.state ~= nil and BridgeRoute.state.detour ~= nil
        and BridgeRoute.state.detour.x ~= nil and now < (BridgeRoute.state.detour.expires or 0)
        and math.abs((BridgeRoute.state.detour.z or body:getZ()) - body:getZ()) < 0.5
    if routeKeep and M.phase == "retreat_move" and BridgeFight.stepWhy == "route_forward"
            and retreatTick(body, red, t, mode, S, range, d, now, ctx) then
        return true
    end

    if M.phase == "approach" then setPhase("hold", "close") end
    local crossing = false
    do
        local stNow = enemyState(t)
        crossing = stNow == "climbfence" or stNow == "climbwindow"
    end
    if crossing and d > range + ctx.attackGap and not BridgeFight.reachable(body, t) then
    if not routeKeep then pcall(function() BridgeMove.stopPath(body) end) end
        BridgeMelee.publishFacade({ info = "target crossing edge" })
        return true
    end
    local ready = now >= (M.pub.attackReadyAt or 0)
    local selfDef = BridgeMeet ~= nil and type(BridgeMeet.selfDefense) == "function"
        and BridgeMeet.selfDefense() == true
    if selfDef then ctx = BridgeMelee.reachContext(range, true) end
    threatGap = ctx.retreatGap
    if not targetDowned and cls.kind == "crawler" and CRAWLER_DAMAGE_REACH + 0.05 > threatGap then
        threatGap = CRAWLER_DAMAGE_REACH + 0.05
    end

    local danger = T.danger == true and not targetDowned
    local backAttackOk = false
    if closing > 0 then
        local estLen = tonumber(M.pub.swingLen) or 60
        if d - closing * estLen < ctx.retreatGap then backAttackOk = true end
    end
    local pressing = danger and T.pressing == true
    local shoveable = danger and T.shoveable == true and T.npc ~= true
    local shoveBlocked = not BridgeMelee.shoveReady(now)
    local SHOVE = BridgeFight.SHOVE or {}
    local closeN = 0
    if S ~= nil and S.enemies ~= nil then
        for i = 1, #S.enemies do
            local e = S.enemies[i]
            if e.z ~= nil and e.danger == true and e.downed ~= true and e.dSelf ~= nil and e.dSelf <= 2.2 then
                closeN = closeN + 1
            end
        end
    end
    local crowdPress = S ~= nil and (S.crowded == true or closeN >= 2)
    local shoveBand = (pressing or crowdPress) and ctx.shoveCrowdRange or ctx.shoveTrigger
    local allowEmergency = (pressing or (S ~= nil and S.crowded == true)) and d <= ctx.shoveCrowdRange
    local shoveArc = nil
    if BridgeFight ~= nil and type(BridgeFight.weaponReach) == "function" then
        local okArc, gotArc = pcall(BridgeFight.weaponReach, body, item)
        if okArc and type(gotArc) == "table" then shoveArc = gotArc end
    end
    local shoveArcReach = (shoveArc ~= nil and tonumber(shoveArc.shoveReach)) or range
    local dotLim = (shoveArc ~= nil and tonumber(shoveArc.minAngle)) or (SHOVE.DOT or 0.5)
    local otherInsideReach = otherThreatDist <= shoveArcReach
    local otherThreatClose = otherThreatDist <= 2.0
    local otherUnsafe = false
    if otherInsideReach and S ~= nil and S.enemies ~= nil and t ~= nil then
        local bx, by = body:getX(), body:getY()
        local tdx, tdy = t:getX() - bx, t:getY() - by
        local tl = math.sqrt(tdx * tdx + tdy * tdy)
        if tl > 0.001 then
            tdx, tdy = tdx / tl, tdy / tl
            for i = 1, #S.enemies do
                local e = S.enemies[i]
                local ez = e.z
                if ez ~= nil and ez ~= t and e.danger == true and e.downed ~= true
                        and e.dSelf ~= nil and e.dSelf > 0.001 and e.dSelf <= shoveArcReach then
                    local _, proneNow = enemyState(ez)
                    if not proneNow then
                        local otherThreat = e.pressing == true
                        if not otherThreat then
                            local stO = enemyState(ez)
                            otherThreat = stO == "attack" or stO == "lunge" or stO == "staggerback"
                        end
                        if otherThreat then
                            local ex, ey = (ez:getX() - bx) / e.dSelf, (ez:getY() - by) / e.dSelf
                            if ex * tdx + ey * tdy < dotLim then otherUnsafe = true end
                        end
                    end
                end
            end
        end
    end
    local targetAttackState = false
    if t ~= nil then
        local _, _, attackNow = enemyState(t)
        targetAttackState = attackNow == true
    end
    local retreatActive = M.phase == "retreat_move" and BridgeFight.stepOwner == "melee"
        and BridgeFight.stepWhy ~= "route_forward" and BridgeFight.stepWhy ~= "escape"
    local attackReach = math.min(range, ctx.shoveCrowdRange)
    if crossing then otherThreatClose = otherThreatDist <= attackReach end
    local shoveOnly = BridgeMelee.testShoveOnly == true
    local attackerNow = (not shoveOnly) and ready and d <= attackReach and targetAttackState
    local strongPressure = danger and (targetAttackState or (S ~= nil and S.crowded == true) or closeN >= 2)
    local emergencyAttack = attackerNow or (strongPressure and backAttackOk)
    local canAttackNow = (not shoveOnly) and ready and d <= attackReach
        and ((not otherThreatClose and not attackerClose) or emergencyAttack)
    if retreatActive and not emergencyAttack then canAttackNow = false end
    local preferShove = danger and shoveable and targetAttackState
        and (closeN >= 2 or (S ~= nil and S.crowded == true))
    local preferAttack = (not shoveOnly) and not preferShove
        and ((M.pub.kind == "shove" and canAttackNow) or attackerNow)
    local exitE = M.exitGoal
    local exitPush = exitE ~= nil and exitE.kind == "exit"
        and ((exitE.reached ~= true)
            or (exitE.cornerClose == true and exitE.standX ~= nil and not exitE.standDone))
    if exitPush and not routeKeep and M.phase ~= "swing" then
        if retreatTick(body, red, t, mode, S, range, d, now, ctx) then return true end
    end
    if not routeKeep and M.phase ~= "swing" and (underAttack or targetAttackState or pressing) then
        if retreatTick(body, red, t, mode, S, range, d, now, ctx, true) then return true end
    end
    local pickedBack = picked and danger and not preferAttack and not otherUnsafe
        and d <= shoveBand and d <= range
    if pickedBack and M.phase ~= "retreat_move" then
        if retreatTick(body, red, t, mode, S, range, d, now, ctx) then return true end
    end
    if danger and SHOVE.ON == 1 and not shoveBlocked and shoveable and not crossing
            and (not retreatActive or targetAttackState or pressing or crowdPress)
            and (ready or allowEmergency) and d <= shoveBand and d <= range
            and not otherUnsafe and not preferAttack then
        if SWMDevTrace ~= nil then
            devTrace("melee.decision", {
                action = "shove_request", target = traceUnitId(t), body = traceUnitId(body),
                d = d, range = range, closing = closing, attackReady = ready,
                shoveReady = not shoveBlocked, shoveBand = shoveBand, allowEmergency = allowEmergency,
                preferAttack = preferAttack, closeN = closeN, pressing = pressing, shoveable = shoveable,
                crowded = S ~= nil and S.crowded == true, n = S ~= nil and S.n or 0,
                underAttack = underAttack, targetState = tostring(t:getActionStateName()),
                time = now, phase = M.phase, kind = M.pub.kind,
                bodyX = body:getX(), bodyY = body:getY(), targetX = t:getX(), targetY = t:getY(),
            })
        end
        local pressuredShove = pressing or underAttack or (S ~= nil and S.crowded == true)
            or M.phase == "retreat_move" or BridgeFight.stepOwner == "melee"
        return BridgeMelee.startShove(body, t, pressuredShove and "NA_ShoveBwd" or nil)
    end
    if SWMDevTrace ~= nil and danger and d <= range + ctx.attackGap
            and (d <= ctx.shoveCrowdRange or pressing or crowdPress) then
        local sreason = nil
        if SHOVE.ON ~= 1 then sreason = "off"
        elseif shoveBlocked then sreason = "cooldown"
        elseif not shoveable then sreason = "not_shoveable"
        elseif crossing then sreason = "crossing"
        elseif retreatActive and not (targetAttackState or pressing or crowdPress) then sreason = "retreat"
        elseif not (ready or allowEmergency) then sreason = "not_ready"
        elseif d > shoveBand or d > range then sreason = "band"
        elseif otherUnsafe then sreason = "other_unsafe"
        elseif preferAttack then sreason = "prefer_attack"
        end
        if sreason ~= nil then
            local ssig = tostring(sreason) .. "|" .. tostring(traceUnitId(t)) .. "|"
                .. tostring(M.phase) .. "|" .. tostring(M.pub.kind)
            if M.shoveBlockSig ~= ssig then
                M.shoveBlockSig = ssig
                devTrace("melee.shove_block", {
                    reason = sreason, target = traceUnitId(t), body = traceUnitId(body),
                    d = d, range = range, pressing = pressing, shoveable = shoveable,
                    crowdPress = crowdPress == true, otherUnsafe = otherUnsafe == true,
                    preferAttack = preferAttack == true, preferShove = preferShove == true,
                    shoveBlocked = shoveBlocked, ready = ready, allowEmergency = allowEmergency == true,
                    closeN = closeN, crowded = S ~= nil and S.crowded == true,
                    targetState = tostring(t:getActionStateName()), phase = M.phase, kind = M.pub.kind,
                    bodyX = body:getX(), bodyY = body:getY(),
                })
            end
        end
    end

    local inShoveBand = danger and d <= shoveBand
    local cannotShove = danger and not shoveable
    local crowdGap = danger and closeN >= 2 and d > range and d <= range + ctx.attackGap
        and (closing or 0) <= 0 and (pressing or targetAttackState)
    local defend = (not canAttackNow) and ((inShoveBand and (shoveBlocked or not ready
            or (cannotShove and (pressing or targetAttackState))))
        or (danger and not ready)
        or (danger and attackerClose)
        or crowdGap
        or (danger and otherUnsafe)
        or (retreatActive and not emergencyAttack))
    local tooClose = danger and d < threatGap
    if not tooClose and not defend then
        local aimIdle = BridgeFight.aimBumpFor(item, false)
        if aimIdle ~= nil then
            faceSoft(body, t, "aim_target", 10)
            if not BridgeFight.actionBusy() then BridgeFight.plantAimBump(body, aimIdle, false, d) end
        else
            BridgeFight.clearAimBump(body, "weapon")
        end
    end

    local defended = false
    if defend then
        defended = true
        if SWMDevTrace ~= nil then
            devTrace("melee.decision", {
                action = "retreat_request", reason = "defend", target = traceUnitId(t), body = traceUnitId(body),
                d = d, range = range, closing = closing, attackReady = ready, shoveBlocked = shoveBlocked,
                defend = defend, tooClose = tooClose, underAttack = underAttack, inShoveBand = inShoveBand,
                cannotShove = cannotShove, shoveable = shoveable, preferAttack = preferAttack, closeN = closeN,
                targetState = tostring(t:getActionStateName()), time = now, phase = M.phase,
                bodyX = body:getX(), bodyY = body:getY(), targetX = t:getX(), targetY = t:getY(),
            })
        end
        if retreatTick(body, red, t, mode, S, range, d, now, ctx) then return true end
    end
    if canAttackNow and not shoveOnly then
        if SWMDevTrace ~= nil then
            devTrace("melee.decision", {
                action = "attack_request", target = traceUnitId(t), body = traceUnitId(body),
                d = d, range = range, closing = closing, attackReady = ready, shoveBlocked = shoveBlocked,
                defend = defend, tooClose = tooClose, underAttack = underAttack, closeN = closeN,
                pressing = pressing, shoveable = shoveable, preferAttack = preferAttack,
                targetState = tostring(t:getActionStateName()), time = now, phase = M.phase, kind = M.pub.kind,
                bodyX = body:getX(), bodyY = body:getY(), targetX = t:getX(), targetY = t:getY(),
            })
        end
        clearOwnedPose(body, false)
        if M.phase == "retreat_move" then setPhase("hold", "standoff") end
        return startAttack(body, red, t, mode, item, range, d, S, now, closing)
    end
    if danger and d > attackReach and BridgeFight.reachable(body, t) then
        if not routeKeep then pcall(function() BridgeMove.stopPath(body) end) end
        return approachTick(body, red, t, mode, item, range, d, modeName, now, S, ctx, closing) == true
    end

    if not routeKeep then pcall(function() BridgeMove.stopPath(body) end) end
    clearOwnedPose(body, false)
    if M.phase == "retreat_move" then setPhase("hold", "standoff") end
    if M.phase ~= "recover" then setPhase("recover", "attack") end
    BridgeMelee.publishFacade({ state = "idle" })
    if SWMDevTrace ~= nil then
        devTrace("melee.decision", {
            action = "idle", target = traceUnitId(t), body = traceUnitId(body),
            d = d, range = range, closing = closing, attackReady = ready, shoveBlocked = shoveBlocked,
            defend = defend, tooClose = tooClose, underAttack = underAttack, closeN = closeN,
            pressing = pressing, shoveable = shoveable, preferAttack = preferAttack,
            targetState = tostring(t:getActionStateName()), time = now, phase = M.phase, kind = M.pub.kind,
            bodyX = body:getX(), bodyY = body:getY(), targetX = t:getX(), targetY = t:getY(),
        })
    end
    return true
end

local function logModeTransition(name, mode)
    if BridgeFight.loggedMode == name then return end
    BridgeFight.loggedMode = name
    log(string.format("combat mode: %s engageSelf=%.1f engageRed=%.1f targetMax=%.1f approach=%.1f leash=%.1f",
        tostring(name), mode.engageSelf or -1, mode.engageRed or -1, mode.targetMax or -1,
        mode.approach or -1, mode.leash or -1))
end

local function watchCrawlers(body, red)
    if not (Bridge.verbose and Bridge.every(60, 20)) then return end
    local ok, err = pcall(function()
        local S = BridgeFight.scan(body, red)
        if S == nil or S.enemies == nil then return end
        for i = 1, #S.enemies do
            local e = S.enemies[i]
            local z = e.z
            if z ~= nil and z ~= body and e.kind == "crawler" and e.dSelf < 4 then
                local stateName = enemyState(z)
                vlog(string.format("crawler d=%.2f dred=%.2f state=%s seen=%s target=%s fight=%s info=%s",
                    e.dSelf, e.dRed, stateName, tostring(BridgeFight.visible(z, red)),
                    tostring(BridgeFight.target == z), tostring(BridgeFight.state), tostring(BridgeFight.info)))
            end
        end
    end)
    if not ok then logErrorOnce("watchCrawlers", err) end
end

function BridgeMelee.update(body)
    if not BridgeFight.enabled then
        pcall(BridgeMelee.suspend, "disabled")
        BridgeFight.clearAimBump(body, "disabled")
        BridgeFight.rest(false)
        return false
    end
    local red = BridgeData.owner()
    if red == nil then
        pcall(BridgeMelee.suspend, "no owner")
        BridgeFight.clearAimBump(body, "no owner")
        return false
    end
    if SWMDevTrace ~= nil and BridgeFight.stepWhy == "escape" and body ~= nil then
        local asnU = ""
        pcall(function() asnU = tostring(body:getActionStateName()) end)
        local sigU = asnU .. "|" .. tostring(M.phase)
        if M.escUpdateSig ~= sigU then
            M.escUpdateSig = sigU
            devTrace("melee.fence_escape", {
                kind = "update", asn = asnU, phase = M.phase,
                state = BridgeFight.state, pubFlee = M.pub.flee == true,
                pending = BridgeMove.pendingClimb ~= nil,
            })
        end
    end

    if BridgeFight.stepOwner == "gun" and BridgeFight.stepBump ~= nil
            and (BridgeFight.state ~= "step" or BridgeFight.FOOTWORK_ON ~= true) then
        pcall(BridgeFight.footEnd, body)
    end

    if BridgeData.combatOf(Bridge.store) == "backup" then
        local okAssist, errAssist = pcall(BridgeFight.assistWindow, body, red)
        if not okAssist then logErrorOnce("BridgeFight.assistWindow", errAssist) end
    end

    local mode = BridgeMelee.mode()
    local modeName = BridgeFight.guardOnly and "bodyguard" or BridgeData.combatOf(Bridge.store)
    logModeTransition(modeName, mode)
    local S = nil
    if FLEE.ON and not mode.passive then
        S = BridgeFight.combatSnapshot(body, red)
        BridgeFight.pressN = S.pressN or 0
        BridgeFight.sectorN = S.sectorN or 0
        BridgeFight.opposite = S.opposite or 0
        BridgeFight.sectorNGun = S.sectorNGun or 0
        BridgeFight.oppositeGun = S.oppositeGun or 0
        BridgeFight.sectorNCrowd = S.sectorNCrowd or 0
        BridgeFight.oppositeCrowd = S.oppositeCrowd or 0
        if M.exitGoal ~= nil and not M.exitGoal.reached and M.exitGoal.bld ~= nil then
            local bsqR = nil
            local bKR = -1
            pcall(function() bsqR = body:getCurrentSquare() end)
            if bsqR ~= nil and BridgeDoors ~= nil and type(BridgeDoors.enclosureKey) == "function" then
                pcall(function() bKR = BridgeDoors.enclosureKey(bsqR) end)
            end
            if bKR ~= M.exitGoal.bld then
                M.exitGoal.reached = true
                local ctxR = indoorDiag.ctx(body, red)
                log(string.format("exit goal reached kind=%s key=%s cell=%s exitCell=%s",
                    tostring(M.exitGoal.kind), tostring(M.exitGoal.key), tostring(ctxR.cell),
                    tostring(M.exitGoal.outsideX) .. "," .. tostring(M.exitGoal.outsideY)))
                if SWMDevTrace ~= nil then
                    devTrace("melee.exit_reached", {
                        goal = M.exitGoal.key, goalKind = M.exitGoal.kind, bK = bKR,
                        bodyX = body:getX(), bodyY = body:getY(), cell = ctxR.cell,
                        room = ctxR.room, roomName = ctxR.roomName,
                    })
                end
            end
        end
        local gunMode = BridgeGunfight ~= nil and BridgeGunfight.isAssigned ~= nil
            and BridgeGunfight.isAssigned(body) and BridgeGunfight.stance ~= "melee"
        local sectors = gunMode and (S.sectorNGun or 0) or (S.sectorN or 0)
        local needSectors = gunMode and FLEE.GUN_ENTER_SECTORS or FLEE.ENTER_SECTORS
        if M.pub.target == nil and M.threat == nil and needSectors > 2 then needSectors = 2 end
        local panic = gunMode and (S.g2 or 0) >= 2 and (S.pressN or 0) >= 2
        if not mode.passive then
            if M.pub.flee then
                pcall(BridgeMelee.suspend, "flee")
                BridgeFight.clearAimBump(body, "flee")
                return BridgeMelee.fleeTick(body, red, mode, S, gunMode)
            end
            local reloadFlee = BridgeGunfight ~= nil and BridgeGunfight.reloadFlee == true
            if not BridgeFight.gunShoveSwing and not reloadFlee
                    and Bridge.time >= (M.fleeUntil or 0)
                    and (panic or (sectors >= needSectors
                        and (S.pressN or 0) >= FLEE.ENTER_PRESS)) then
                local ctxF = indoorDiag.ctx(body, red)
                local indoorBlocked = ctxF.bK ~= nil and ctxF.bK ~= -1
                if not indoorBlocked and M.exitGoal ~= nil and M.exitGoal.cornerClose == true then
                    indoorBlocked = true
                end
                if SWMDevTrace ~= nil then
                    devTrace("melee.flee_gate", {
                        needSectors = needSectors, sectors = sectors, pressN = S.pressN or 0,
                        target = M.pub.target ~= nil, threat = M.threat ~= nil,
                        gunMode = gunMode == true, panic = panic == true,
                        n = S.n or 0, nearN = S.nearN or 0, crowded = S.crowded == true,
                        bK = ctxF.bK, bld = ctxF.bld, room = ctxF.room, cell = ctxF.cell,
                        redK = ctxF.redK, redRoom = ctxF.redRoom, redCell = ctxF.redCell,
                        suppressed = indoorBlocked and "indoor" or nil,
                    })
                end
                if not indoorBlocked then
                    return BridgeMelee.fleeStart(body, red, mode, S, gunMode, sectors, panic)
                end
            end
        end
    end

    if BridgeAim ~= nil then
        BridgeAim.refresh(red)
        if BridgeAim.zone.on
            and (Bridge.mode ~= "follow"
                 or BridgeAim.inCone(body:getX(), body:getY(), body:getZ()))
            and BridgeAim.step(body, red) then
            pcall(BridgeMelee.suspend, "player aim")
            BridgeFight.clearAimBump(body, "player aim")
            return true
        end
    end
    local swinging = BridgeFight.state == "swing"
    if not swinging and BridgeGunfight ~= nil and BridgeGunfight.isAssigned ~= nil and BridgeGunfight.isAssigned(body) then
        local ok, busy = pcall(BridgeGunfight.update, body, S)
        if not ok then
            BridgeMelee.publishFacade({ info = "gun error: " .. tostring(busy) })
            Bridge.logError("gun", busy)
            BridgeFight.clearAimBump(body, "gun")
            return false
        end
        if busy == true then
            pcall(BridgeMelee.suspend, "gun")
            if BridgeFight.state ~= "step" then BridgeMelee.publishFacade({ state = "gun" }) end
            BridgeFight.clearAimBump(body, "gun")
            return true
        end
        if BridgeGunfight.canMelee ~= true and BridgeFight.state ~= "swing" then
            pcall(BridgeMelee.suspend, "gun")
            BridgeMelee.publishFacade({ state = "idle" })
            BridgeFight.clearAimBump(body, "gun")
            if BridgeFight.target == nil then BridgeFight.rest(false) end
            return false
        end
        if BridgeFight.state == "gun" then BridgeMelee.publishFacade({ state = "idle" }) end
    end
    watchCrawlers(body, red)

    if mode.passive then
        BridgeFight.handoffMelee(body, "passive", "none")
        BridgeFight.clearAimBump(body, "passive")
        BridgeFight.rest(false)
        return false
    end

    if BridgeFight.target == nil and BridgeFight.state ~= "swing" then BridgeFight.rest(false) end

    if BridgeMelee.playerFar(body, red, mode) and BridgeFight.state ~= "swing" then
        local gaveUpInfo = nil
        local callout = false
        if BridgeFight.target ~= nil then
            gaveUpInfo = "gave up: player far"
            callout = true
        end
        BridgeMelee.breakOff(body, "player far", gaveUpInfo, callout)
        BridgeFight.clearAimBump(body, "leash")
        return false
    end
    local t = BridgeFight.target

    local drawing = false
    if t ~= nil then
        pcall(BridgeWeapon.fight, body)
        local okDraw, drawNow = pcall(BridgeWeapon.busy)
        drawing = okDraw and drawNow == true
    end
    if drawing then
        local dt = BridgeFight.target
        if dt ~= nil then
            faceSoft(body, dt, "draw_target", 10)
            local drawItem = BridgeFight.weapon(body)
            local drawAim = BridgeFight.aimBumpFor(drawItem, false)
            if drawAim ~= nil then
                if not BridgeFight.actionBusy() then BridgeFight.plantAimBump(body, drawAim, false, dist(body, dt)) end
            else
                BridgeFight.clearAimBump(body, "weapon")
            end
            BridgeMelee.publishFacade({ info = "drawing weapon" })
        else
            BridgeFight.clearAimBump(body, "weapon")
        end
        pcall(BridgeMelee.suspend, "drawing")
        return true
    end
    local okM, active = pcall(BridgeMelee.tick, body, red, mode, S)
    if not okM then
        BridgeMelee.publishFacade({ info = "melee error: " .. tostring(active) })
        if Bridge.logError ~= nil then Bridge.logError("melee", active) end
        return false
    end
    return active == true
end

if BridgeFight ~= nil then BridgeFight.blacklist = BridgeMelee.blacklist end
BridgeMelee.publishFacade()

log("loaded")
