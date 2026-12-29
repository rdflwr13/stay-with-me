BridgeTrial = BridgeTrial or {}
local Trial = BridgeTrial
local Stage = require "PZHarness/StageLots"

local FIGHT_MS = 60000

-- Keep the real player out of the fight: immortal, invisible (ghost mode), and ignored by zombie attacks.
local function protectPlayer(p)
    if p == nil then return end
    p:setGodMod(true)
    p:setInvisible(true)
    p:setZombiesDontAttack(true)
end

local function diagMap()
    local out = {}
    if Bridge == nil or type(Bridge.diagLines) ~= "function" then return out end
    local ok, lines = pcall(Bridge.diagLines)
    if not ok or type(lines) ~= "table" then return out end
    for _, line in ipairs(lines) do
        local k, v = string.match(tostring(line), "^([^=]+)=(.*)$")
        if k ~= nil then out[k] = v end
    end
    return out
end

local TRACE_FILE = "trial-trace.txt"
local SCENARIO_FILE = "trial-scenario.txt"
local ARENA_LIMIT = 6.5
-- Pre-declared obstacle-navigation and smoothness thresholds (dev diagnostics only).
local NAV_RULES = {
    minTravel = 4.0,
    minSquares = 5,
    minMaxArenaDist = 2.5,
    minNavEvents = 1,
    minInterleaved = 1,
}
local SMOOTH_RULES = {
    windowMs = 5000,
    maxApproachRetreatFlips = 2,
    maxAimStepFlips = 4,
    maxFacingPerTick = 3,
    maxFacingStreak = 2,
    maxDirReversals = 6,
    maxPhaseChanges = 30,
    maxBumpChanges = 30,
}
local traceActive = false
local traceWriter = nil
local traceSeq = 0
local DET_SEED = 12345
local rngSaved = nil
local rngState = DET_SEED
local rngCalls = 0
local rngFirst = {}
local activeCounters = nil
local worldCacheTick = nil
local worldCacheBody = nil
local worldCacheVal = nil
local scenario = { seed = DET_SEED, crit = "lcg", spots = "tri", traceEvery = 5, multiHit = false, shoveOnly = false }
local savedMultiHit = { set = false, value = nil }

local function setSandboxMultiHit(value)
    if SandboxVars ~= nil then pcall(function() SandboxVars.MultiHitZombies = value end) end
    pcall(function()
        local opts = getSandboxOptions()
        if opts ~= nil then
            local option = opts:getOptionByName("MultiHitZombies")
            local cfg = option ~= nil and option:asConfigOption() or nil
            if cfg ~= nil then cfg:setValueFromObject(value) end
        end
    end)
end

local function applyScenarioSandbox()
    if not scenario.multiHit or savedMultiHit.set then return end
    savedMultiHit.set = true
    if SandboxVars ~= nil then savedMultiHit.value = SandboxVars.MultiHitZombies end
    setSandboxMultiHit(true)
end

local function restoreScenarioSandbox()
    if not savedMultiHit.set then return end
    local prev = savedMultiHit.value
    if prev == nil then prev = false end
    setSandboxMultiHit(prev)
    savedMultiHit.set = false
end

local function loadScenarioConfig(obstacles)
    scenario = { seed = DET_SEED, crit = "lcg", spots = "tri", traceEvery = 5, multiHit = obstacles == true, shoveOnly = false }
    local ok, reader = pcall(function() return getModStorage():reader(SCENARIO_FILE) end)
    if not ok or reader == nil then return end
    if type(reader.readLine) ~= "function" then return end
    while true do
        local okLine, line = pcall(function() return reader:readLine() end)
        if not okLine or line == nil then break end
        local k, v = string.match(tostring(line), "^%s*([%w_]+)%s*=%s*(.-)%s*$")
        if k ~= nil then
            if k == "seed" then scenario.seed = tonumber(v) or DET_SEED
            elseif k == "crit" then scenario.crit = tostring(v)
            elseif k == "spots" then scenario.spots = tostring(v)
            elseif k == "trace_every" then scenario.traceEvery = math.max(1, math.floor(tonumber(v) or 5))
            elseif k == "multihit" then
                local s = tostring(v):lower()
                scenario.multiHit = (s == "1" or s == "on" or s == "true" or s == "yes")
            elseif k == "shove_only" or k == "shoveonly" then
                local s = tostring(v):lower()
                scenario.shoveOnly = (s == "1" or s == "on" or s == "true" or s == "yes")
            end
        end
    end
    if type(reader.close) == "function" then reader:close() end
end

local function jsonStr(value)
    local s = tostring(value)
    s = s:gsub("\\", "\\\\"):gsub('"', '\\"'):gsub("\n", "\\n"):gsub("\r", "\\r"):gsub("\t", "\\t")
    return '"' .. s .. '"'
end

local function jsonEncode(value)
    local kind = type(value)
    if value == nil then return "null" end
    if kind == "boolean" then return value and "true" or "false" end
    if kind == "number" then
        if value ~= value or value == math.huge or value == -math.huge then return "null" end
        if math.floor(value) == value and math.abs(value) < 1e15 then return string.format("%d", value) end
        return string.format("%.4f", value)
    end
    if kind == "string" then return jsonStr(value) end
    if kind == "table" then
        local count = #value
        if count > 0 then
            local items = {}
            for i = 1, count do items[i] = jsonEncode(value[i]) end
            return "[" .. table.concat(items, ",") .. "]"
        end
        local keys = {}
        for key in pairs(value) do
            if type(key) == "string" and value[key] ~= nil then keys[#keys + 1] = key end
        end
        table.sort(keys)
        local items = {}
        for i = 1, #keys do
            items[i] = jsonStr(keys[i]) .. ":" .. jsonEncode(value[keys[i]])
        end
        return "{" .. table.concat(items, ",") .. "}"
    end
    return jsonStr(kind)
end

local function traceEmit(channel, fields)
    if not traceActive or traceWriter == nil then return end
    traceSeq = traceSeq + 1
    local parts = { '{"seq":' .. traceSeq .. ',"event":' .. jsonStr(channel) }
    if type(fields) == "table" then
        local keys = {}
        for key in pairs(fields) do
            if type(key) == "string" and fields[key] ~= nil then keys[#keys + 1] = key end
        end
        table.sort(keys)
        for i = 1, #keys do
            local key = keys[i]
            parts[#parts + 1] = "," .. jsonStr(key) .. ":" .. jsonEncode(fields[key])
        end
    end
    parts[#parts + 1] = "}"
    pcall(function() traceWriter:write(table.concat(parts) .. "\n") end)
end

local function startTrace()
    traceActive = false
    traceWriter = nil
    traceSeq = 0
    SWMDevTrace = nil
    local ok, writer = pcall(function() return getModStorage():writer(TRACE_FILE) end)
    if ok and writer ~= nil then
        traceWriter = writer
        traceActive = true
        SWMDevTrace = function(channel, fields)
            if channel == nil then return end
            local c = activeCounters
            if c ~= nil then
                c.eventsThisTick = (c.eventsThisTick or 0) + 1
                if c.eventsThisTick > (c.maxEventsPerTick or 0) then
                    c.maxEventsPerTick = c.eventsThisTick
                end
                if type(fields) == "table" then
                    if channel == "melee.facing" or channel == "move.face" or channel == "move.pivot" then
                        local tick = Bridge ~= nil and Bridge.tick or nil
                        if tick ~= nil then
                            if c.faceTick ~= tick then
                                if c.faceTick ~= nil and tick == c.faceTick + 1 then
                                    c.faceStreak = (c.faceStreak or 0) + 1
                                else
                                    c.faceStreak = 1
                                end
                                c.faceTick = tick
                                c.faceThisTick = 0
                                if c.faceStreak > (c.faceMaxStreak or 0) then c.faceMaxStreak = c.faceStreak end
                            end
                            c.faceThisTick = (c.faceThisTick or 0) + 1
                            c.faceWrites = (c.faceWrites or 0) + 1
                            if c.faceThisTick > (c.faceMaxPerTick or 0) then c.faceMaxPerTick = c.faceThisTick end
                        end
                    elseif channel == "melee.shove_start" then
                        c.shoveStarts = (c.shoveStarts or 0) + 1
                    elseif channel == "melee.shove_result" then
                        c.shoveHits = (c.shoveHits or 0) + 1
                        local n = tonumber(fields.count) or 0
                        if n > (c.shoveTargetsMax or 0) then c.shoveTargetsMax = n end
                    elseif channel == "melee.hit_result" then
                        if fields.ok == true and fields.result == "hit" then
                            c.hits = (c.hits or 0) + 1
                        end
                    elseif channel == "melee.decision" then
                        local act = fields.action
                        if act == "attack" then
                            c.swingStarts = (c.swingStarts or 0) + 1
                        elseif act == "attack_request" then
                            c.attackRequests = (c.attackRequests or 0) + 1
                        elseif act == "shove_request" then
                            c.shoveRequests = (c.shoveRequests or 0) + 1
                        elseif act == "retreat" or act == "retreat_request" then
                            c.retreats = (c.retreats or 0) + 1
                        end
                        if act == "retreat" then
                            c.retreatDecisions = (c.retreatDecisions or 0) + 1
                        end
                        if fields.target ~= nil then
                            if c.lastTarget ~= nil and c.lastTarget ~= fields.target then
                                c.targetSwitches = (c.targetSwitches or 0) + 1
                            end
                            c.lastTarget = fields.target
                        end
                        local nowT = tonumber(fields.time)
                        if nowT == nil and Bridge ~= nil then nowT = tonumber(Bridge.time) or 0 end
                        if c.lastAction == "retreat" and (act == "attack_request" or act == "attack") then
                            if c.lastActionTime ~= nil and nowT ~= nil and nowT - c.lastActionTime <= 12 then
                                c.flips = (c.flips or 0) + 1
                            end
                        end
                        if act == "retreat" then
                            c.retreatStreak = (c.retreatStreak or 0) + 1
                            if c.retreatStreak > (c.maxRetreatStreak or 0) then
                                c.maxRetreatStreak = c.retreatStreak
                            end
                        elseif act == "attack" or act == "idle" or act == "approach" then
                            c.retreatStreak = 0
                        end
                        if act ~= "approach" then
                            c.lastAction = act
                            c.lastActionTime = nowT
                        end
                    end
                end
            end
            traceEmit(channel, fields)
        end
        traceEmit("trial.trace_start", { file = TRACE_FILE })
    end
end

local function stopTrace(fields)
    if traceActive then traceEmit("trial.end", fields or {}) end
    if traceWriter ~= nil then pcall(function() traceWriter:close() end) end
    traceWriter = nil
    traceActive = false
    SWMDevTrace = nil
    activeCounters = nil
end

local function traceId(obj)
    if obj == nil then return nil end
    local id = nil
    pcall(function() id = obj:getID() end)
    if id == nil then id = tostring(obj) end
    return id
end

local function nextDetRandom()
    rngState = (rngState * 48271) % 2147483647
    if rngState <= 0 then rngState = 1 end
    if #rngFirst < 8 then rngFirst[#rngFirst + 1] = tostring(rngState) end
    return rngState / 2147483647
end

local function detWholeRange(a, b)
    local lo, hi = math.floor(a), math.floor(b)
    if hi <= lo then return lo end
    local n = hi - lo
    return lo + (math.floor(nextDetRandom() * n) % n)
end

local function startDeterministicRng()
    if rngSaved ~= nil then return end
    rngState = scenario.seed or DET_SEED
    rngCalls = 0
    rngFirst = {}
    rngSaved = { rand = ZombRand, between = ZombRandBetween, float = ZombRandFloat }
    ZombRand = function(a, b)
        rngCalls = rngCalls + 1
        if scenario.crit == "always" then
            if b == nil then return 0 end
            return math.floor(a)
        elseif scenario.crit == "never" then
            if b == nil then
                local n = math.floor(tonumber(a) or 0)
                if n <= 0 then return 0 end
                return n - 1
            end
            local lo, hi = math.floor(a), math.floor(b)
            return hi > lo and (hi - 1) or lo
        end
        if b == nil then
            if a == nil or a == 0 then return 0 end
            local n = math.floor(a)
            if n <= 0 then return 0 end
            return math.floor(nextDetRandom() * n) % n
        end
        return detWholeRange(a, b)
    end
    ZombRandBetween = function(a, b)
        rngCalls = rngCalls + 1
        if scenario.crit == "always" then return math.floor(a) end
        if scenario.crit == "never" then
            local lo, hi = math.floor(a), math.floor(b)
            return hi > lo and (hi - 1) or lo
        end
        return detWholeRange(a, b)
    end
    ZombRandFloat = function(a, b)
        rngCalls = rngCalls + 1
        if a == nil then return 0 end
        if scenario.crit == "always" then return a end
        if scenario.crit == "never" then return b == nil and a or b end
        if b == nil then return nextDetRandom() * a end
        if b == a then return a end
        return a + nextDetRandom() * (b - a)
    end
end

local function stopDeterministicRng()
    if rngSaved == nil then return end
    ZombRand = rngSaved.rand
    ZombRandBetween = rngSaved.between
    ZombRandFloat = rngSaved.float
    rngSaved = nil
end

local function placeZombie(z, x, y, zz, body)
    if z == nil then return end
    if type(z.setX) == "function" then z:setX(x) end
    if type(z.setY) == "function" then z:setY(y) end
    if type(z.setZ) == "function" then z:setZ(zz) end
    if type(z.setLastX) == "function" then z:setLastX(x) end
    if type(z.setLastY) == "function" then z:setLastY(y) end
    if type(z.setLastZ) == "function" then z:setLastZ(zz) end
    if type(z.getPathFindBehavior2) == "function" then
        local pf = z:getPathFindBehavior2()
        if pf ~= nil then
            if type(pf.cancel) == "function" then pf:cancel() end
            if type(pf.reset) == "function" then pf:reset() end
        end
    end
    if type(z.setPath2) == "function" then z:setPath2(nil) end
    if type(z.changeState) == "function" and ZombieIdleState ~= nil then
        z:changeState(ZombieIdleState.instance())
    end
    if body ~= nil and type(z.faceLocationF) == "function" then
        z:faceLocationF(body:getX(), body:getY())
    end
end

local function stageZombieInfo(z)
    local x, y, zz, sp, st, tid = nil, nil, nil, "?", "?", "none"
    pcall(function()
        x, y, zz = z:getX(), z:getY(), z:getZ()
        sp = tostring(z:getSpeedType())
        st = tostring(z:getActionStateName())
        local tar = z:getTarget()
        if tar ~= nil then tid = tostring(traceId(tar)) end
    end)
    return string.format("%s:%.2f,%.2f,%.0f:%s:%s:target=%s",
        tostring(traceId(z)), tonumber(x) or -1, tonumber(y) or -1, tonumber(zz) or 0,
        tostring(sp), tostring(st), tostring(tid))
end

local roomAreaMemo = {}

local function roomNameOf(sq)
    if sq == nil then return nil end
    local r = nil
    pcall(function() r = sq:getRoom() end)
    if r == nil then return nil end
    local n = nil
    pcall(function() n = r:getName() end)
    return n
end

local function openingBrief(d)
    if d == nil then return nil end
    local out = { key = d.key, kind = d.kind }
    local state = tostring(d.kind or "?")
    if d.inside ~= nil then
        local ix, iy = -1, -1
        pcall(function() ix, iy = d.inside:getX(), d.inside:getY() end)
        out.inside = string.format("%d,%d", ix, iy)
        if BridgeDoors ~= nil and type(BridgeDoors.roomLabel) == "function" then
            pcall(function() out.roomIn = BridgeDoors.roomLabel(d.inside:getRoom()) end)
        end
        out.roomInName = roomNameOf(d.inside)
    end
    if d.outside ~= nil then
        local ox, oy = -1, -1
        pcall(function() ox, oy = d.outside:getX(), d.outside:getY() end)
        out.outside = string.format("%d,%d", ox, oy)
        if BridgeDoors ~= nil and type(BridgeDoors.roomLabel) == "function" then
            pcall(function() out.roomOut = BridgeDoors.roomLabel(d.outside:getRoom()) end)
        end
        out.roomOutName = roomNameOf(d.outside)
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

local function exteriorBrief(building, z)
    local list = {}
    if building == nil or BridgeDoors == nil or type(BridgeDoors.exteriorOpenings) ~= "function" then
        return list
    end
    local ok, opens = pcall(BridgeDoors.exteriorOpenings, building, z)
    if not ok or opens == nil then return list end
    for i = 1, #opens do
        local b = openingBrief(opens[i])
        if b ~= nil then list[#list + 1] = b end
    end
    return list
end

local function roomAreasBrief(building, z, bx, by)
    if building == nil then return {} end
    local id = nil
    pcall(function() id = building:getID() end)
    local key = tostring(id) .. "@" .. tostring(z)
    if roomAreaMemo[key] ~= nil then return roomAreaMemo[key] end
    local area = {}
    local cell = getCell()
    if cell == nil then return area end
    local x1, y1, x2, y2 = math.floor(bx) - 14, math.floor(by) - 14, math.floor(bx) + 14, math.floor(by) + 14
    pcall(function()
        local def = building:getDef()
        if def ~= nil then
            local dx1, dy1, dx2, dy2 = def:getX() - 1, def:getY() - 1, def:getX2() + 1, def:getY2() + 1
            if (dx2 - dx1 + 1) * (dy2 - dy1 + 1) <= 3600 then
                x1, y1, x2, y2 = dx1, dy1, dx2, dy2
            end
        end
    end)
    local seen, order = {}, {}
    for x = x1, x2 do
        for y = y1, y2 do
            local s = cell:getGridSquare(x, y, z)
            if s ~= nil then
                local r = nil
                pcall(function() r = s:getRoom() end)
                if r ~= nil then
                    local label = nil
                    if BridgeDoors ~= nil and type(BridgeDoors.roomLabel) == "function" then
                        pcall(function() label = BridgeDoors.roomLabel(r) end)
                    end
                    if label == nil or label == "" then label = tostring(r) end
                    local rname = nil
                    pcall(function() rname = r:getName() end)
                    local recKey = tostring(label) .. "|" .. tostring(rname)
                    local rec = seen[recKey]
                    if rec == nil then
                        rec = { room = label, name = rname, x1 = x, y1 = y, x2 = x, y2 = y, n = 1 }
                        seen[recKey] = rec
                        order[#order + 1] = rec
                    else
                        if x < rec.x1 then rec.x1 = x end
                        if y < rec.y1 then rec.y1 = y end
                        if x > rec.x2 then rec.x2 = x end
                        if y > rec.y2 then rec.y2 = y end
                        rec.n = rec.n + 1
                    end
                end
            end
        end
    end
    roomAreaMemo[key] = order
    return order
end

local function worldSnapshot(body)
    if body == nil then return nil end
    local tick = Bridge ~= nil and Bridge.tick or nil
    if worldCacheVal ~= nil and worldCacheTick == tick and worldCacheBody == body then
        return worldCacheVal
    end
    local out = {}
    local function safe(fn, default)
        local ok, v = pcall(fn)
        if ok then return v end
        return default
    end
    pcall(function()
        local bx, by, bz = body:getX(), body:getY(), body:getZ()
        out.bodyX, out.bodyY, out.bodyZ = bx, by, bz
        out.bodySquare = { x = math.floor(bx), y = math.floor(by), z = math.floor(bz) }
        out.facing = safe(function() return tonumber(body:getDirectionAngle()) end, nil)
        out.collided = safe(function() return body:isCollided() == true end, false)
        out.collidedFrame = safe(function() return body:isCollidedThisFrame() == true end, false)
        out.collidedDoor = safe(function() return body:isCollidedWithDoor() == true end, false)
        out.bump = safe(function() return tostring(body:getBumpType()) end, "?")
        out.actionState = safe(function() return tostring(body:getActionStateName()) end, "?")
        out.moving = safe(function() return body:isMoving() == true end, false)
        local sq = safe(function() return body:getCurrentSquare() end, nil)
        if sq ~= nil then
            out.squareFree = safe(function() return sq:isFree(false) == true end, nil)
            if BridgeDoors ~= nil and type(BridgeDoors.enclosureKey) == "function" then
                out.enclosure = safe(function() return BridgeDoors.enclosureKey(sq) end, nil)
            end
            if BridgeDoors ~= nil and type(BridgeDoors.buildingId) == "function" then
                out.building = safe(function() return BridgeDoors.buildingId(sq) end, nil)
            end
            if BridgeDoors ~= nil and type(BridgeDoors.roomLabel) == "function" then
                out.room = safe(function() return BridgeDoors.roomLabel(sq:getRoom()) end, nil)
            end
            out.roomName = roomNameOf(sq)
            if BridgeDoors ~= nil and type(BridgeDoors.buildingOf) == "function" then
                local bldObj = safe(function() return BridgeDoors.buildingOf(sq) end, nil)
                if bldObj ~= nil then
                    out.exteriorOpenings = exteriorBrief(bldObj, math.floor(bz))
                    out.roomAreas = roomAreasBrief(bldObj, math.floor(bz), bx, by)
                    out.buildingBounds = safe(function()
                        local def = bldObj:getDef()
                        if def == nil then return nil end
                        return { x = def:getX(), y = def:getY(), x2 = def:getX2(), y2 = def:getY2() }
                    end, nil)
                end
            end
        end
        local cell = getCell()
        local tx, ty, tz = math.floor(bx), math.floor(by), math.floor(bz)
        local nearby = {}
        local blockedSquares = {}
        for gx = tx - 2, tx + 2 do
            for gy = ty - 2, ty + 2 do
                if #nearby < 24 then
                    local ns = cell:getGridSquare(gx, gy, tz)
                    if ns ~= nil then
                        local free = safe(function() return ns:isFree(false) == true end, false)
                        local blockedFrom = false
                        if sq ~= nil and ns ~= sq then
                            blockedFrom = safe(function() return sq:isBlockedTo(ns) == true end, false)
                        end
                        if not free then
                            blockedSquares[#blockedSquares + 1] = string.format("%d,%d", gx, gy)
                        end
                        if not free or blockedFrom then
                            local list = {}
                            local objs = safe(function() return ns:getObjects() end, nil)
                            if objs ~= nil then
                                for oi = 0, objs:size() - 1 do
                                    if #list < 6 then
                                        local o = objs:get(oi)
                                        if o ~= nil then
                                            local typename = "?"
                                            pcall(function() typename = tostring(o:getType()) end)
                                            local flags = {}
                                            if BridgeDoors ~= nil and type(BridgeDoors.isDoor) == "function"
                                                    and safe(function() return BridgeDoors.isDoor(o) == true end, false) then
                                                flags[#flags + 1] = "door"
                                            end
                                            if safe(function() return instanceof(o, "IsoWindow") == true end, false) then
                                                flags[#flags + 1] = "window"
                                            end
                                            if safe(function() return o:isHoppable() == true end, false) then
                                                flags[#flags + 1] = "hoppable"
                                            end
                                            local props = safe(function() return o:getProperties() end, nil)
                                            if props ~= nil then
                                                if props:get("FenceTypeLow") ~= nil then flags[#flags + 1] = "fenceLow" end
                                                if props:get("FenceTypeHigh") ~= nil then flags[#flags + 1] = "fenceHigh" end
                                            end
                                            if #flags == 0 then flags[#flags + 1] = "solid" end
                                            list[#list + 1] = typename .. ":" .. table.concat(flags, "+")
                                        end
                                    end
                                end
                            end
                            nearby[#nearby + 1] = { x = gx, y = gy, free = free, blockedFrom = blockedFrom,
                                objs = table.concat(list, "|") }
                        end
                    end
                end
            end
        end
        out.nearby = nearby
        out.blockedSquares = table.concat(blockedSquares, ";")
        local blockedFromList = {}
        for gi = 1, #nearby do
            if nearby[gi].blockedFrom == true then
                blockedFromList[#blockedFromList + 1] = string.format("%d,%d", nearby[gi].x, nearby[gi].y)
            end
        end
        out.blockedFromSquares = table.concat(blockedFromList, ";")
        local probes = {}
        local dirs = { { 0, -1, "N" }, { 1, -1, "NE" }, { 1, 0, "E" }, { 1, 1, "SE" },
            { 0, 1, "S" }, { -1, 1, "SW" }, { -1, 0, "W" }, { -1, -1, "NW" } }
        for _, d in ipairs(dirs) do
            local partsL, partsF = {}, {}
            local ux, uy = d[1] * 0.70710678, d[2] * 0.70710678
            for _, r in ipairs({ 0.9, 1.2, 1.6 }) do
                local px, py = bx + ux * r, by + uy * r
                local lc = false
                if BridgeMove ~= nil and type(BridgeMove.lineClear) == "function" then
                    lc = safe(function() return BridgeMove.lineClear(body, px, py, bz) == true end, false)
                end
                local fc = false
                if BridgeFight ~= nil and type(BridgeFight.footClear) == "function" then
                    fc = safe(function() return BridgeFight.footClear(body, px, py, bz) == true end, false)
                end
                partsL[#partsL + 1] = lc and "1" or "0"
                partsF[#partsF + 1] = fc and "1" or "0"
            end
            probes[d[3]] = table.concat(partsL, "") .. "/" .. table.concat(partsF, "")
        end
        out.probes = probes
        local card14 = {}
        local cardDirs = { { 1, 0, "E" }, { -1, 0, "W" }, { 0, 1, "S" }, { 0, -1, "N" } }
        for _, cd in ipairs(cardDirs) do
            local lc = false
            if BridgeMove ~= nil and type(BridgeMove.lineClear) == "function" then
                lc = safe(function() return BridgeMove.lineClear(body, bx + cd[1] * 1.4, by + cd[2] * 1.4, bz) == true end, false)
            end
            card14[cd[3]] = lc and 1 or 0
        end
        out.cardinal14 = card14
        local tgt = nil
        if BridgeFight ~= nil then
            tgt = BridgeFight.stepTarget or BridgeFight.target
        end
        if tgt ~= nil then
            out.targetPos = { id = traceId(tgt), x = safe(function() return tgt:getX() end, nil),
                y = safe(function() return tgt:getY() end, nil) }
        end
        local red = nil
        if BridgeData ~= nil and type(BridgeData.owner) == "function" then red = safe(function() return BridgeData.owner() end, nil) end
        if red ~= nil then
            local rsq = safe(function() return red:getCurrentSquare() end, nil)
            local pl = { x = safe(function() return red:getX() end, nil), y = safe(function() return red:getY() end, nil),
                z = safe(function() return red:getZ() end, nil) }
            if rsq ~= nil then
                pl.cell = string.format("%d,%d", rsq:getX(), rsq:getY())
                if BridgeDoors ~= nil and type(BridgeDoors.enclosureKey) == "function" then
                    pl.enclosure = safe(function() return BridgeDoors.enclosureKey(rsq) end, nil)
                end
                if BridgeDoors ~= nil and type(BridgeDoors.buildingId) == "function" then
                    pl.building = safe(function() return BridgeDoors.buildingId(rsq) end, nil)
                end
                if BridgeDoors ~= nil and type(BridgeDoors.roomLabel) == "function" then
                    pl.room = safe(function() return BridgeDoors.roomLabel(rsq:getRoom()) end, nil)
                end
                pl.roomName = roomNameOf(rsq)
            end
            out.player = pl
        end
        local S = nil
        if BridgeFight ~= nil and type(BridgeFight.scan) == "function" then
            S = safe(function() return BridgeFight.scan(body, red) end, nil)
        end
        if S ~= nil then
            out.snapshot = { n = S.n, pressN = S.pressN, nearN = S.nearN, otherNear = S.otherNear,
                sectorN = S.sectorN, opposite = S.opposite, crowded = S.crowded == true,
                cx = S.cx, cy = S.cy, centerDist = S.centerDist, pushX = S.pushX, pushY = S.pushY, standD = S.standD }
        end
        if BridgeMove ~= nil then
            out.move = { pathing = BridgeMove.pathing == true, steering = BridgeMove.steering == true,
                moving = BridgeMove.moving == true, obstacle = BridgeMove.obstacle,
                pathResult = BridgeMove.pathResult,
                pathUntil = BridgeMove.follow ~= nil and BridgeMove.follow.pathUntil or nil,
                pathKind = BridgeMove.follow ~= nil and BridgeMove.follow.kind or nil,
                stuck = BridgeMove.follow ~= nil and BridgeMove.follow.stuck or nil,
                goal = BridgeMove.goal ~= nil and { x = BridgeMove.goal.x, y = BridgeMove.goal.y } or nil,
                openingWay = BridgeMove.openingWay ~= nil and {
                    key = BridgeMove.openingWay.key, phase = BridgeMove.openingWay.phase,
                    arrived = BridgeMove.openingWay.arrived == true,
                    x = BridgeMove.openingWay.x, y = BridgeMove.openingWay.y } or nil }
            if out.move.openingWay ~= nil then
                local ow = BridgeMove.openingWay
                out.move.openingWay.bld = ow.bld
                out.move.openingWay.kind = ow.kind
                out.move.openingWay.interior = ow.interior == true
                if ow.far ~= nil then
                    out.move.openingWay.farX = safe(function() return ow.far:getX() end, nil)
                    out.move.openingWay.farY = safe(function() return ow.far:getY() end, nil)
                    out.move.openingWay.farZ = safe(function() return ow.far:getZ() end, nil)
                end
            end
        end
        local routeState = BridgeRoute ~= nil and BridgeRoute.state or nil
        if routeState ~= nil and routeState.detour ~= nil then
            local det = routeState.detour
            out.routeDetour = { x = det.x, y = det.y, z = det.z, expires = det.expires }
        end
        out.step = { owner = BridgeFight ~= nil and BridgeFight.stepOwner or nil,
            why = BridgeFight ~= nil and BridgeFight.stepWhy or nil,
            goalX = BridgeFight ~= nil and BridgeFight.stepGoalX or nil,
            goalY = BridgeFight ~= nil and BridgeFight.stepGoalY or nil,
            target = BridgeFight ~= nil and traceId(BridgeFight.stepTarget) or nil }
    end)
    worldCacheTick, worldCacheBody, worldCacheVal = tick, body, out
    return out
end

local function traceSnapshot(channel, body, state, extra)
    if not traceActive then return end
    local fields = { tag = state.tag, fightTicks = state.fightTicks }
    if type(extra) == "table" then
        for key, value in pairs(extra) do fields[key] = value end
    end
    local bodyX, bodyY = nil, nil
    if body ~= nil then
        local bx, by, bz, asn, hp, primary = nil, nil, nil, "?", nil, "none"
        pcall(function()
            bx, by, bz = body:getX(), body:getY(), body:getZ()
            asn = tostring(body:getActionStateName())
            hp = body:getHealth()
            local item = body:getPrimaryHandItem()
            if item ~= nil then primary = tostring(item:getFullType()) end
        end)
        bodyX, bodyY = bx, by
        local targetId = nil
        if BridgeFight ~= nil and BridgeFight.target ~= nil then targetId = traceId(BridgeFight.target) end
        local stepTargetId = nil
        if BridgeFight ~= nil and BridgeFight.stepTarget ~= nil then stepTargetId = traceId(BridgeFight.stepTarget) end
        local bump = "?"
        pcall(function() bump = tostring(body:getBumpType()) end)
        local pub = BridgeMelee ~= nil and BridgeMelee.s ~= nil and BridgeMelee.s.pub or nil
        fields.companion = {
            id = traceId(body), x = bx, y = by, z = bz, state = asn, health = hp, primary = primary,
            bump = bump,
            target = targetId,
            phase = BridgeMelee ~= nil and BridgeMelee.s ~= nil and BridgeMelee.s.phase or nil,
            fightState = BridgeFight ~= nil and BridgeFight.state or nil,
            stepOwner = BridgeFight ~= nil and BridgeFight.stepOwner or nil,
            stepWhy = BridgeFight ~= nil and BridgeFight.stepWhy or nil,
            stepGoalX = BridgeFight ~= nil and BridgeFight.stepGoalX or nil,
            stepGoalY = BridgeFight ~= nil and BridgeFight.stepGoalY or nil,
            stepGoalZ = BridgeFight ~= nil and BridgeFight.stepGoalZ or nil,
            stepTarget = stepTargetId,
            steering = BridgeMove ~= nil and BridgeMove.steering == true or false,
            pathing = BridgeMove ~= nil and BridgeMove.pathing == true or false,
            moving = BridgeMove ~= nil and BridgeMove.moving == true or false,
            anim = pub ~= nil and pub.anim or nil,
            kind = pub ~= nil and pub.kind or nil,
            info = pub ~= nil and pub.info or nil,
        }
    end
    local zs = {}
    for i, z in ipairs(state.zombies or {}) do
        local zx, zy, zz, zst, zhp = nil, nil, nil, "?", nil
        local targetId = nil
        local targeting = false
        local zb = "?"
        local zfx, zfy = nil, nil
        pcall(function()
            zx, zy, zz = z:getX(), z:getY(), z:getZ()
            zst = tostring(z:getActionStateName())
            zhp = z:getHealth()
            local target = z:getTarget()
            targetId = traceId(target)
            targeting = target == body
        end)
        pcall(function() zb = tostring(z:getBumpType()) end)
        pcall(function() zfx = tonumber(z:getForwardDirectionX()) end)
        pcall(function() zfy = tonumber(z:getForwardDirectionY()) end)
        local dSelf = nil
        if type(zx) == "number" and type(zy) == "number" and type(bodyX) == "number" and type(bodyY) == "number" then
            dSelf = math.sqrt((zx - bodyX) ^ 2 + (zy - bodyY) ^ 2)
        end
        zs[i] = {
            index = i, id = traceId(z), x = zx, y = zy, z = zz, state = zst,
            health = zhp, target = targetId, targetingHer = targeting,
            bump = zb, dSelf = dSelf, fx = zfx, fy = zfy,
        }
    end
    fields.zombies = zs
    if (channel == "trial.tick" or channel == "trial.first_hit") and body ~= nil then
        fields.world = worldSnapshot(body)
    end
    traceEmit(channel, fields)
end

local function companionBody()
    if Bridge == nil or type(Bridge.alive) ~= "function" then return nil end
    local alive = false
    pcall(function() alive = Bridge.alive() == true end)
    if not alive then return nil end
    return Bridge.body
end

local function countAlive(list)
    local n = 0
    for _, z in ipairs(list or {}) do
        local alive = false
        local okAny = false
        local okD, dead = pcall(function() return z:isDead() end)
        if okD then
            okAny = true
            if dead == true then alive = false end
        end
        local okH, hp = pcall(function() return z:getHealth() end)
        if okH then
            okAny = true
            if type(hp) == "number" and hp <= 0 then alive = false end
        end
        local okK, kd = pcall(function() return z:isOnKillDone() end)
        if okK then
            okAny = true
            if kd == true then alive = false end
        end
        local okA, al = pcall(function() return z:isAlive() end)
        if okA then
            okAny = true
            if al == false then alive = false end
        end
        if okAny then
            local gone = (okD and dead == true) or (okH and type(hp) == "number" and hp <= 0)
                or (okK and kd == true) or (okA and al == false)
            if not gone then alive = true end
        end
        if alive then n = n + 1 end
    end
    return n
end

local function countTargeting(list, body)
    if body == nil then return 0 end
    local n = 0
    for _, z in ipairs(list or {}) do
        local t = nil
        pcall(function() t = z:getTarget() end)
        if t == body then n = n + 1 end
    end
    return n
end

local ARENA_SIZE = 9
local ARENA_CLEARANCE = 2

local function findArena(player)
    local lot = Stage.findLot(player, ARENA_SIZE, ARENA_SIZE, { clearance = ARENA_CLEARANCE, free = true })
    if lot == nil then return nil end
    return lot.x + math.floor(lot.w / 2), lot.y + math.floor(lot.h / 2)
end

local PINNED = {
    trial = { bridge = { 10821, 10148 }, player = { 10817, 10148 } },
    defense = { bridge = { 10821, 10148 }, player = { 10821, 10148 } },
    defenseback = { bridge = { 10821, 10148 }, player = { 10825, 10148 } },
    contact = { bridge = { 10817, 10148 }, player = { 10825, 10148 }, zombies = { 10821, 10148 } },
    indoor = { bridge = { 5720, 5725 }, player = { 5721, 5722 }, zombies = { 5720, 5730 } },
    wall = { bridge = { 6512, 5249 }, player = { 6508, 5247 }, zombies = { 6512, 5253 } },
    fence = { bridge = { 6393, 5504 }, player = { 6391, 5508 }, zombies = { 6388, 5502 } },
    fence2 = { bridge = { 6419, 5507 }, player = { 6418, 5506 }, zombies = { 6416, 5507 } },
    cornered = { bridge = { 6077, 5261 }, player = { 6071, 5258 }, zombies = { 6074, 5256 } },
    corneredonewall = { bridge = { 6434, 5412 }, player = { 6427, 5414 }, zombies = { 6435, 5417 } },
    cornered2 = { bridge = { 6402, 5500 }, player = { 6398, 5501 }, zombies = { 6402, 5503 } },
    indoorcornered = { bridge = { 6511, 5262 }, player = { 6511, 5260 }, zombies = { 6514, 5265 } },
    indoorcornered2 = { bridge = { 6520, 5270 }, player = { 6515, 5264 }, zombies = { 6517, 5268 } },
    indoorcornered3 = { bridge = { 6511, 5259 }, player = { 6511, 5262 }, zombies = { 6516, 5260 } },
    indoorcornered45 = { bridge = { 6519, 5259 }, player = { 6511, 5260 }, zombies = { 6516, 5262 } },
    indoorpinned = { bridge = { 6514, 5264 }, player = { 6511, 5260 }, zombies = { 6514, 5267 } },
    indoorpinned2 = { bridge = { 6520, 5261 }, player = { 6517, 5260 }, zombies = { 6519, 5262 } },
    indoorstairsbottom = { bridge = { 6430, 5304 }, player = { 6428, 5305 }, zombies = { 6431, 5302 } },
    stairsdown = { bridge = { 6426, 5304 }, player = { 6425, 5304 }, zombieGroups = { { 6427, 5308, 3 }, { 6425, 5301, 3 } } },
    surrounded = { bridge = { 11238, 6751 }, player = { 11228, 6755 }, zombieGroups = { { 11228, 6751, 1 }, { 11233, 6744, 1 }, { 11241, 6752, 1 }, { 11234, 6758, 2 } } },
    boxedin = { bridge = { 6466, 5209 }, player = { 6466, 5205 }, zombies = { 6472, 5209 } },
    obstacles = { bridge = { 6481, 5210 }, player = { 6480, 5204 }, zombies = { 6485, 5210 } },
    obstacles2 = { bridge = { 11736, 6931 }, player = { 11731, 6929 }, zombies = { 11740, 6932 } },
}

local SPOTS = {
    [3] = { { 0, -2 }, { 2, 0 }, { 0, 2 } },
    [5] = { { 0, -2 }, { 2, -2 }, { 2, 0 }, { 2, 2 }, { 0, 2 } },
}

local function trialSpots(count)
    if count == 3 then
        if scenario.spots == "front" then return { { 2, -1 }, { 2, 0 }, { 2, 1 } } end
        if scenario.spots == "line" then return { { 2, 0 }, { 3, 0 }, { 4, 0 } } end
        if scenario.spots == "pincer" then return { { 2, 0 }, { -2, 0 }, { 0, 2 } } end
    end
    return SPOTS[count] or SPOTS[3]
end

local function scenarioLabel()
    local label = string.format("seed=%d crit=%s spots=%s trace_every=%d",
        scenario.seed or DET_SEED, tostring(scenario.crit), tostring(scenario.spots), scenario.traceEvery or 5)
    if scenario.multiHit then label = label .. " multihit=1" end
    if scenario.shoveOnly then label = label .. " shove_only=1" end
    return label
end

local function buildChecks(state)
    local c = state.counters or {}
    local spawned = state.spawned or 0
    local alive = state.endAlive or -1
    local spawnedDead = math.max(0, spawned - (alive >= 0 and alive or 0))
    return {
        { "all_zombies_dead", alive == 0, string.format("zombies_alive=%d", alive) },
        { "spawned_dead_count", spawned > 0 and spawnedDead == spawned,
            string.format("spawned_dead=%d/%d", spawnedDead, spawned) },
        { "companion_alive", state.endBody == true, "companion_alive=" .. tostring(state.endBody == true) },
        { "first_hit_none", state.firstHitAt == nil,
            "first_hit=" .. tostring(state.firstHitAt ~= nil and string.format("%.2f", state.firstHitAt) or "none") },
        { "shove_start", (c.shoveStarts or 0) >= 1, "shove_starts=" .. tostring(c.shoveStarts or 0) },
        { "shove_hit", (c.shoveHits or 0) >= 1, "shove_hits=" .. tostring(c.shoveHits or 0) },
        { "swing_start", (c.swingStarts or 0) >= 1, "swing_starts=" .. tostring(c.swingStarts or 0) },
        { "melee_hit", (c.hits or 0) >= 1, "hits=" .. tostring(c.hits or 0) },
        { "retreat", (c.retreats or 0) >= 1, "retreats=" .. tostring(c.retreats or 0) },
        { "targeting", (state.targetingMax or 0) >= 1, "targeting_her_max=" .. tostring(state.targetingMax or 0) },
        { "arena_inside", (state.maxArenaDist or 0) <= ARENA_LIMIT,
            string.format("max_arena_dist=%.2f limit=%.1f", state.maxArenaDist or 0, ARENA_LIMIT) },
        { "no_retreat_flip", (c.flips or 0) <= 2, "flips=" .. tostring(c.flips or 0) },
        { "target_stability", (c.targetSwitches or 0) <= math.max(2, (c.swingStarts or 0) * 2),
            "target_switches=" .. tostring(c.targetSwitches or 0) .. " swings=" .. tostring(c.swingStarts or 0) },
        { "trace_burst", (c.maxEventsPerTick or 0) <= 20, "max_events_per_tick=" .. tostring(c.maxEventsPerTick or 0) },
    }
end

local function buildDevChecks(state)
    if not state.obstacles then return {} end
    local nav = state.nav or {}
    local sp = state.smooth or {}
    local c = state.counters or {}
    local faceMax = c.faceMaxPerTick or 0
    local faceStreak = c.faceMaxStreak or 0
    return {
        { "nav_travel", (nav.travel or 0) >= NAV_RULES.minTravel,
            string.format("travel=%.2f min=%.1f", nav.travel or 0, NAV_RULES.minTravel) },
        { "nav_squares", (nav.squareCount or 0) >= NAV_RULES.minSquares,
            string.format("squares=%d min=%d", nav.squareCount or 0, NAV_RULES.minSquares) },
        { "nav_arena_radius", (state.maxArenaDist or 0) >= NAV_RULES.minMaxArenaDist,
            string.format("max_arena_dist=%.2f min=%.1f", state.maxArenaDist or 0, NAV_RULES.minMaxArenaDist) },
        { "nav_route_event", (nav.navEvents or 0) >= NAV_RULES.minNavEvents,
            string.format("nav_events=%d min=%d route_ticks=%d path_ticks=%d steer_ticks=%d obstacle_ticks=%d",
                nav.navEvents or 0, NAV_RULES.minNavEvents, nav.routeTicks or 0, nav.pathTicks or 0,
                nav.steerTicks or 0, nav.obstacleTicks or 0) },
        { "nav_interleaved", (nav.interleaved or 0) >= NAV_RULES.minInterleaved,
            string.format("interleaved=%d min=%d", nav.interleaved or 0, NAV_RULES.minInterleaved) },
        { "smooth_approach_retreat_flips", (sp.approachRetreatFlips or 0) <= SMOOTH_RULES.maxApproachRetreatFlips,
            string.format("flips=%d max=%d", sp.approachRetreatFlips or 0, SMOOTH_RULES.maxApproachRetreatFlips) },
        { "smooth_aim_step_flips", (sp.aimStepFlips or 0) <= SMOOTH_RULES.maxAimStepFlips,
            string.format("flips=%d max=%d", sp.aimStepFlips or 0, SMOOTH_RULES.maxAimStepFlips) },
        { "smooth_facing_per_tick", faceMax <= SMOOTH_RULES.maxFacingPerTick,
            string.format("max_per_tick=%d max=%d", faceMax, SMOOTH_RULES.maxFacingPerTick) },
        { "smooth_facing_streak", faceStreak <= SMOOTH_RULES.maxFacingStreak,
            string.format("max_streak=%d max=%d writes=%d", faceStreak, SMOOTH_RULES.maxFacingStreak, c.faceWrites or 0) },
        { "smooth_dir_reversals", (sp.dirReversals5 or 0) <= SMOOTH_RULES.maxDirReversals,
            string.format("reversals_5s=%d max=%d", sp.dirReversals5 or 0, SMOOTH_RULES.maxDirReversals) },
        { "smooth_phase_changes", (sp.phaseChanges5 or 0) <= SMOOTH_RULES.maxPhaseChanges,
            string.format("phase_changes_5s=%d max=%d total=%d", sp.phaseChanges5 or 0, SMOOTH_RULES.maxPhaseChanges, sp.phaseChanges or 0) },
        { "smooth_bump_changes", (sp.bumpChanges5 or 0) <= SMOOTH_RULES.maxBumpChanges,
            string.format("bump_changes_5s=%d max=%d total=%d", sp.bumpChanges5 or 0, SMOOTH_RULES.maxBumpChanges, sp.bumpChanges or 0) },
    }
end

function Trial.run(done, count, wall, indoor, fence, cornered, obstacles, obstacles2, corneredOneWall, boxedIn, cornered2, indoorCornered, indoorCornered2, indoorCornered3, indoorCornered45, fence2, indoorPinned, indoorPinned2, indoorStairsBottom, stairsDown, surrounded)
    count = count or 3
    local obstacleMode = obstacles == true or obstacles2 == true
    local tag = surrounded and "BRIDGE_1V5_SURROUNDED" or stairsDown and "BRIDGE_1V3_STAIRS_DOWN" or indoorStairsBottom and "BRIDGE_1V3_INDOOR_STAIRS_BOTTOM" or indoorPinned2 and "BRIDGE_1V3_INDOOR_PINNED2" or indoorPinned and "BRIDGE_1V3_INDOOR_PINNED" or fence2 and "BRIDGE_1V3_FENCE2" or indoorCornered45 and "BRIDGE_1V3_INDOOR_CORNERED45" or indoorCornered3 and "BRIDGE_1V3_INDOOR_CORNERED3" or indoorCornered2 and "BRIDGE_1V3_INDOOR_CORNERED2" or indoorCornered and "BRIDGE_1V3_INDOOR_CORNERED" or cornered2 and "BRIDGE_1V3_CORNERED2" or boxedIn and "BRIDGE_1V3_BOXEDIN" or corneredOneWall and "BRIDGE_1V3_CORNERED_ONEWALL" or fence and "BRIDGE_1V3_FENCE" or (indoor and "BRIDGE_1V3_INDOOR" or (wall and "BRIDGE_1V3_WALL" or (cornered and "BRIDGE_1V3_CORNERED" or (obstacles2 and "BRIDGE_1V3_OBSTACLES2" or (obstacles and "BRIDGE_1V3_OBSTACLES" or (count == 5 and "BRIDGE_1V5" or "BRIDGE_1V3"))))))
    local finished = false
    local state = { zombies = {}, targetingMax = 0, samples = 0, count = count, tag = tag, wall = wall == true, indoor = indoor == true, fence = fence == true, cornered = cornered == true, corneredOneWall = corneredOneWall == true, boxedIn = boxedIn == true, cornered2 = cornered2 == true, indoorCornered = indoorCornered == true, indoorCornered2 = indoorCornered2 == true, indoorCornered3 = indoorCornered3 == true, indoorCornered45 = indoorCornered45 == true, fence2 = fence2 == true, indoorPinned = indoorPinned == true, indoorPinned2 = indoorPinned2 == true, indoorStairsBottom = indoorStairsBottom == true, stairsDown = stairsDown == true, surrounded = surrounded == true, obstacles = obstacleMode, obstacles2 = obstacles2 == true,
        counters = { eventsThisTick = 0, maxEventsPerTick = 0, shoveStarts = 0, shoveHits = 0, shoveTargetsMax = 0,
            shoveRequests = 0, swingStarts = 0, attackRequests = 0, hits = 0, retreats = 0, retreatDecisions = 0,
            targetSwitches = 0, flips = 0, retreatStreak = 0, maxRetreatStreak = 0,
            faceWrites = 0, faceTick = nil, faceThisTick = 0, faceMaxPerTick = 0, faceStreak = 0, faceMaxStreak = 0 },
        nav = { travel = 0, squareCount = 0, navEvents = 0, interleaved = 0, routeTicks = 0, pathTicks = 0,
            steerTicks = 0, obstacleTicks = 0, combatStarts = 0, movedSinceCombat = 0, maxFacingPerTick = 0 },
        navSeen = {}, navPrev = {},
        smooth = { phaseChanges = 0, phaseChanges5 = 0, bumpChanges = 0, bumpChanges5 = 0, aimStepFlips = 0,
            dirReversals5 = 0, approachRetreatFlips = 0, maxFacingPerTick = 0, maxFacingStreak = 0 },
        smoothPrev = {},
        zprevState = {}, bprevState = nil, tickCount = 0, maxArenaDist = 0,
        dtMin = nil, dtMax = nil, dtSum = 0, dtN = 0, ffTicks = 0 }
    local phase = "spawn"
    local onTick

    local function finish()
        if finished then return end
        finished = true
        if onTick ~= nil then Events.OnTick.Remove(onTick) end
        for _, z in ipairs(state.zombies) do
            pcall(function() z:removeFromWorld() end)
        end
        stopTrace({
            tag = state.tag,
            reason = tostring(state.endReason or "not finished"),
            spawned = state.spawned or 0,
            zombies_alive = state.endAlive or -1,
            spawned_dead = math.max(0, (state.spawned or 0) - (state.endAlive or 0)),
            companion_alive = state.endBody == true,
            first_hit = tostring(state.firstHitAt or "none"),
            bridge_pos = tostring(state.bridgePos or "none"),
            bridge_at_spot = state.bridgeAtSpot == true,
            targeting_her_max = state.targetingMax or 0,
            weapon_added = tostring(state.weaponAdded or "none"),
            combat = tostring(state.combatRes or "?"),
            call = tostring(state.callRes or "?"),
            deterministic = 1,
            seed = DET_SEED,
            rng_calls = rngCalls,
            rng_first = table.concat(rngFirst, ","),
            scenario = scenarioLabel(),
            arena_limit = ARENA_LIMIT,
            max_arena_dist = state.maxArenaDist or 0,
            dt_min = state.dtMin,
            dt_max = state.dtMax,
            dt_avg = state.dtN > 0 and (state.dtSum / state.dtN) or nil,
            ff_ticks = state.ffTicks or 0,
            max_events_per_tick = state.counters and state.counters.maxEventsPerTick or 0,
            multihit = SandboxVars ~= nil and SandboxVars.MultiHitZombies == true or false,
            nav = state.nav,
            smooth = state.smooth,
            face_writes = state.counters and state.counters.faceWrites or 0,
            face_max_per_tick = state.counters and state.counters.faceMaxPerTick or 0,
            face_max_streak = state.counters and state.counters.faceMaxStreak or 0,
        })
        stopDeterministicRng()
        restoreScenarioSandbox()
        if BridgeMelee ~= nil then BridgeMelee.testShoveOnly = false end
        done()
    end

    local function report()
        local d = diagMap()
        local seconds = 0
        if state.fightStart ~= nil then
            seconds = ((state.endMs or getTimestampMs()) - state.fightStart) / 1000
        end
        local kills = (tonumber(d.kills) or 0) - (state.killsBefore or 0)
        local spawnedDead = (state.spawned or 0) - (state.endAlive or 0)
        if spawnedDead < 0 then spawnedDead = 0 end
        print(string.format(
            "%s RESULT arena=%s,%s spawned=%d zombies_alive=%d companion_alive=%s reason=%s seconds=%.1f targeting_her_max=%d kills_by_companion=%d spawned_dead=%d weapon=%s combat=%s call=%s bridge_pos=%s bridge_at_spot=%s first_hit=%s",
            state.tag, tostring(state.ax), tostring(state.ay), state.spawned or 0, state.endAlive or 0,
            tostring(state.endBody == true), tostring(state.endReason or "not finished"), seconds,
            state.targetingMax or 0, kills, spawnedDead, tostring(state.weaponAdded or "none"),
            tostring(state.combatRes or "?"), tostring(state.callRes or "?"),
            tostring(state.bridgePos or "none"), tostring(state.bridgeAtSpot),
            state.firstHitAt ~= nil and string.format("%.2f", state.firstHitAt) or "none"))
        print(string.format(
            "%s DIAG body_health=%s body_state=%s hands=%s fight=%s fight_target=%s fight_fatigue=%s fight_combat=%s kills=%s",
            state.tag, tostring(d.body_health or "?"), tostring(d.body_state or "?"), tostring(d.body_hands or "?"),
            tostring(d.fight or "?"), tostring(d.fight_target or "?"), tostring(d.fight_fatigue or "?"),
            tostring(d.fight_combat or "?"), tostring(d.kills or "?")))
        local checks = buildChecks(state)
        for _, c in ipairs(checks) do
            print(string.format("%s CHECK name=%s pass=%s detail=%s", state.tag, c[1],
                c[2] and "true" or "false", tostring(c[3])))
        end
        if state.obstacles then
            for _, c in ipairs(buildDevChecks(state)) do
                print(string.format("%s DEVCHECK name=%s pass=%s detail=%s", state.tag, c[1],
                    c[2] and "true" or "false", tostring(c[3])))
            end
        end
    end

    local function stageAndFight()
        local body = companionBody()
        if body == nil then
            state.endReason = "companion gone before staging"
            report()
            finish()
            return
        end
        state.tpRes = tostring(Bridge.run(string.format("0 tp %.1f %.1f %d", state.ax + 0.5, state.ay + 0.5, state.pz)))
        if type(body.setX) == "function" and type(body.setY) == "function" then
            body:setX(state.ax + 0.5)
            body:setY(state.ay + 0.5)
            if type(body.setZ) == "function" then body:setZ(state.pz) end
            if type(body.setLastX) == "function" then body:setLastX(state.ax + 0.5) end
            if type(body.setLastY) == "function" then body:setLastY(state.ay + 0.5) end
            if type(body.setLastZ) == "function" then body:setLastZ(state.pz) end
        end
        local okPos, bx, by, bz = pcall(function() return body:getX(), body:getY(), body:getZ() end)
        if okPos and type(bx) == "number" and type(by) == "number" then
            state.bridgePos = string.format("%.2f,%.2f,%.0f", bx, by, tonumber(bz) or state.pz)
            state.bridgeAtSpot = math.abs(bx - (state.ax + 0.5)) <= 0.75 and math.abs(by - (state.ay + 0.5)) <= 0.75
        else
            state.bridgePos = "unknown"
            state.bridgeAtSpot = false
        end
        if state.bridgeAtSpot ~= true then
            state.endReason = string.format("companion not at bridge location: %s tp=%s", tostring(state.bridgePos), state.tpRes)
            report()
            finish()
            return
        end
        local okW, w = pcall(instanceItem, "Base.BaseballBat")
        if okW and w ~= nil then
            local inv = body:getInventory()
            if inv ~= nil then
                inv:AddItem(w)
                state.weaponAdded = tostring(w:getFullType())
            end
        end
        state.combatRes = tostring(Bridge.run("0 combat aggressive"))
        state.verboseRes = tostring(Bridge.run("0 verbose on"))
        pcall(function()
            if BridgeMove ~= nil and type(BridgeMove.stopPath) == "function" then BridgeMove.stopPath(body) end
        end)
        pcall(function()
            if BridgeRoute ~= nil and type(BridgeRoute.reset) == "function" then BridgeRoute.reset() end
        end)
        pcall(function()
            if BridgeMelee ~= nil and type(BridgeMelee.resetCombat) == "function" then
                BridgeMelee.resetCombat(body, "trial stage", "none")
            end
        end)
        pcall(function()
            if BridgeFight ~= nil and type(BridgeFight.clearStepRecord) == "function" then
                BridgeFight.clearStepRecord()
            end
        end)
        pcall(function()
            local bd = body:getBodyDamage()
            if bd ~= nil and type(bd.RestoreToFullHealth) == "function" then bd:RestoreToFullHealth() end
        end)
        pcall(function() body:getStats():set(CharacterStat.ENDURANCE, 1.0) end)
        if state.zg ~= nil then
            for _, group in ipairs(state.zg) do
                local ok, list = pcall(addZombiesInOutfit, group[1], group[2], state.pz, group[3], "Naked", 0,
                    false, false, false, false, false, false, 1)
                if ok and list ~= nil then
                    for i = 0, list:size() - 1 do
                        table.insert(state.zombies, list:get(i))
                    end
                end
            end
        elseif state.zx ~= nil then
            local ok, list = pcall(addZombiesInOutfit, state.zx, state.zy, state.pz, count, "Naked", 0,
                false, false, false, false, false, false, 1)
            if ok and list ~= nil then
                for i = 0, list:size() - 1 do
                    table.insert(state.zombies, list:get(i))
                end
            end
        else
            local spots = trialSpots(count)
            for _, s in ipairs(spots) do
                local ok, list = pcall(addZombiesInOutfit, state.ax + s[1], state.ay + s[2], state.pz, 1, "Naked", 0,
                    false, false, false, false, false, false, 1)
                if ok and list ~= nil and list:size() > 0 then
                    table.insert(state.zombies, list:get(0))
                end
            end
        end
        if state.zx == nil and state.zg == nil then
            local spots = trialSpots(count)
            for i = 1, #state.zombies do
                if spots[i] ~= nil then
                    placeZombie(state.zombies[i], state.ax + spots[i][1] + 0.5, state.ay + spots[i][2] + 0.5,
                        state.pz, body)
                end
            end
        end
        state.spawned = #state.zombies
        local speeds = {}
        for _, z in ipairs(state.zombies) do
            local ok, st = pcall(function() return z:getSpeedType() end)
            speeds[#speeds + 1] = ok and tostring(st) or "?"
        end
        print(state.tag .. " SPEEDS " .. table.concat(speeds, ","))
        local stageZ = {}
        for _, z in ipairs(state.zombies) do
            stageZ[#stageZ + 1] = stageZombieInfo(z)
        end
        local stageBody = "?"
        pcall(function()
            stageBody = string.format("%s:%.2f,%.2f,%.0f", tostring(traceId(body)), body:getX(), body:getY(), body:getZ())
        end)
        local stageHands, stageCond, stageEndur = "none", "?", "?"
        pcall(function()
            local item = body:getPrimaryHandItem()
            if item ~= nil then
                stageHands = tostring(item:getFullType())
                stageCond = tostring(item:getCondition())
            end
            stageEndur = tostring(body:getStats():get(CharacterStat.ENDURANCE))
        end)
        local stagePx, stagePy = -1, -1
        pcall(function()
            local pg = getSpecificPlayer(0)
            if pg ~= nil then stagePx, stagePy = pg:getX(), pg:getY() end
        end)
        print(string.format(
            "%s STAGE deterministic=1 %s arena=%d,%d pinned=%s player=%.2f,%.2f body=%s hands=%s cond=%s endur=%s weapon_added=%s zombies=%s",
            state.tag, scenarioLabel(), state.ax, state.ay, tostring(PINNED.trial ~= nil and state.zx == nil),
            stagePx, stagePy, stageBody, stageHands, stageCond, stageEndur,
            tostring(state.weaponAdded), table.concat(stageZ, ";")))
        local d = diagMap()
        state.killsBefore = tonumber(d.kills) or 0
        state.fightStart = getTimestampMs()
        local okH, startHealth = pcall(function() return body:getHealth() end)
        state.startHealth = okH and tonumber(startHealth) or nil
        state.lastSample = 0
        state.everAlive = true
        traceSnapshot("trial.stage", body, state, {
            spawned = state.spawned,
            speeds = table.concat(speeds, ","),
            bridge_pos = state.bridgePos,
            bridge_at_spot = state.bridgeAtSpot == true,
            weapon_added = state.weaponAdded,
            combat = state.combatRes,
            call = state.callRes,
            deterministic = 1,
            seed = DET_SEED,
            stage_body = stageBody,
            stage_zombies = table.concat(stageZ, ";"),
            stage_hands = stageHands,
            stage_condition = stageCond,
            stage_endurance = stageEndur,
            scenario = scenarioLabel(),
            multihit = SandboxVars ~= nil and SandboxVars.MultiHitZombies == true or false,
        })
        phase = "fight"
    end

    onTick = function()
        if finished then return end
        local now = getTimestampMs()
        if phase == "spawn" then
            if companionBody() ~= nil then
                stageAndFight()
            elseif now - state.startMs > 15000 then
                state.endReason = "companion did not spawn within 15 s"
                report()
                finish()
            end
            return
        end
        if phase ~= "fight" then return end
        local body = companionBody()
        state.tickCount = (state.tickCount or 0) + 1
        state.counters.eventsThisTick = 0
        local dtNow = nil
        if Bridge ~= nil and type(Bridge.dt) == "number" then
            dtNow = Bridge.dt
            if state.dtMin == nil or dtNow < state.dtMin then state.dtMin = dtNow end
            if state.dtMax == nil or dtNow > state.dtMax then state.dtMax = dtNow end
            state.dtSum = state.dtSum + dtNow
            state.dtN = state.dtN + 1
        end
        local ffActive = false
        if BridgeFastForward ~= nil and type(BridgeFastForward.active) == "function" then
            local okFF, isFF = pcall(BridgeFastForward.active)
            ffActive = okFF and isFF == true
        end
        if ffActive then state.ffTicks = (state.ffTicks or 0) + 1 end
        if body ~= nil then
            local bx0, by0 = nil, nil
            pcall(function() bx0, by0 = body:getX(), body:getY() end)
            if type(bx0) == "number" and type(by0) == "number" then
                local adx, ady = bx0 - (state.ax + 0.5), by0 - (state.ay + 0.5)
                local ad = math.sqrt(adx * adx + ady * ady)
                if ad > (state.maxArenaDist or 0) then state.maxArenaDist = ad end
                local basn = nil
                pcall(function() basn = tostring(body:getActionStateName()) end)
                if basn ~= nil and state.bprevState ~= nil and state.bprevState ~= basn then
                    traceEmit("trial.bstate", {
                        from = state.bprevState, to = basn, tick = state.tickCount,
                        seconds = (now - state.fightStart) / 1000,
                        phase = BridgeMelee ~= nil and BridgeMelee.s ~= nil and BridgeMelee.s.phase or nil,
                        fightState = BridgeFight ~= nil and BridgeFight.state or nil,
                        stepWhy = BridgeFight ~= nil and BridgeFight.stepWhy or nil,
                        bodyX = bx0, bodyY = by0,
                    })
                end
                if basn ~= nil then state.bprevState = basn end
            end
        end
        for i, z in ipairs(state.zombies) do
            local zst = nil
            pcall(function() zst = tostring(z:getActionStateName()) end)
            if zst ~= nil then
                local prevZ = state.zprevState[i]
                if prevZ ~= nil and prevZ ~= zst then
                    traceEmit("trial.zstate", {
                        index = i, zombie = traceId(z), from = prevZ, to = zst, tick = state.tickCount,
                        seconds = (now - state.fightStart) / 1000,
                        phase = BridgeMelee ~= nil and BridgeMelee.s ~= nil and BridgeMelee.s.phase or nil,
                        fightState = BridgeFight ~= nil and BridgeFight.state or nil,
                        stepWhy = BridgeFight ~= nil and BridgeFight.stepWhy or nil,
                    })
                end
                state.zprevState[i] = zst
            end
        end
        local alive = countAlive(state.zombies)
        local tg = countTargeting(state.zombies, body)
        if tg > state.targetingMax then state.targetingMax = tg end
        if body ~= nil then
            local mx, my = nil, nil
            pcall(function() mx, my = body:getX(), body:getY() end)
            if type(mx) == "number" and type(my) == "number" then
                local nav = state.nav
                local navPrev = state.navPrev
                if alive > 0 then
                    if navPrev.x ~= nil and navPrev.y ~= nil then
                        local mdx, mdy = mx - navPrev.x, my - navPrev.y
                        local md = math.sqrt(mdx * mdx + mdy * mdy)
                        if md > 0.0005 and md < 3.0 then
                            nav.travel = nav.travel + md
                            nav.movedSinceCombat = (nav.movedSinceCombat or 0) + md
                        end
                    end
                    local sqKey = math.floor(mx) .. "," .. math.floor(my)
                    if not state.navSeen[sqKey] then
                        state.navSeen[sqKey] = true
                        nav.squareCount = nav.squareCount + 1
                    end
                    local pathing = BridgeMove ~= nil and BridgeMove.pathing == true
                    local steering = BridgeMove ~= nil and BridgeMove.steering == true
                    local stepWhy = BridgeFight ~= nil and BridgeFight.stepWhy or nil
                    local obstacle = BridgeMove ~= nil and BridgeMove.obstacle or nil
                    if obstacle == "none" then obstacle = nil end
                    if pathing then nav.pathTicks = nav.pathTicks + 1 end
                    if steering then nav.steerTicks = nav.steerTicks + 1 end
                    local routeWhy = stepWhy == "exit" or stepWhy == "route" or stepWhy == "route_forward"
                        or stepWhy == "around" or stepWhy == "escape"
                    if routeWhy then nav.routeTicks = nav.routeTicks + 1 end
                    if obstacle ~= nil then nav.obstacleTicks = nav.obstacleTicks + 1 end
                    local navActive = pathing or steering or routeWhy
                    if navActive and navPrev.active ~= true then nav.navEvents = nav.navEvents + 1 end
                    navPrev.active = navActive
                    if obstacle ~= nil and obstacle ~= navPrev.obstacle then nav.navEvents = nav.navEvents + 1 end
                    navPrev.obstacle = obstacle
                    local totalCombat = (state.counters.shoveStarts or 0) + (state.counters.swingStarts or 0)
                    local lastCombat = navPrev.combatStarts or 0
                    if totalCombat > lastCombat then
                        for _ = lastCombat + 1, totalCombat do
                            if (nav.movedSinceCombat or 0) >= 0.35 then
                                nav.interleaved = nav.interleaved + 1
                            end
                        end
                        nav.movedSinceCombat = 0
                        navPrev.combatStarts = totalCombat
                    end
                end
                navPrev.x, navPrev.y = mx, my
                local sp = state.smooth
                local spr = state.smoothPrev
                local inWindow = state.fightStart ~= nil and (now - state.fightStart) <= SMOOTH_RULES.windowMs
                local phase = BridgeMelee ~= nil and BridgeMelee.s ~= nil and tostring(BridgeMelee.s.phase) or nil
                if phase ~= nil and phase ~= spr.phase then
                    if spr.phase ~= nil then
                        sp.phaseChanges = sp.phaseChanges + 1
                        if inWindow then sp.phaseChanges5 = sp.phaseChanges5 + 1 end
                        if (spr.phase == "approach" and phase == "retreat_move")
                                or (spr.phase == "retreat_move" and phase == "approach") then
                            sp.approachRetreatFlips = sp.approachRetreatFlips + 1
                        end
                    end
                    spr.phase = phase
                end
                local bump = ""
                pcall(function() bump = tostring(body:getBumpType()) end)
                if bump ~= spr.bump then
                    if spr.bump ~= nil then
                        sp.bumpChanges = sp.bumpChanges + 1
                        if inWindow then sp.bumpChanges5 = sp.bumpChanges5 + 1 end
                    end
                    local bcat = nil
                    if string.sub(bump, 1, 6) == "NA_Aim" then bcat = "aim"
                    elseif string.sub(bump, 1, 11) == "NA_Backstep" then bcat = "backstep" end
                    if bcat ~= nil and spr.bcat ~= nil and bcat ~= spr.bcat then
                        sp.aimStepFlips = sp.aimStepFlips + 1
                    end
                    if bcat ~= nil then spr.bcat = bcat end
                    spr.bump = bump
                end
                if inWindow and spr.mx ~= nil and spr.my ~= nil then
                    local pdx, pdy = mx - spr.mx, my - spr.my
                    local ml = math.sqrt(pdx * pdx + pdy * pdy)
                    if ml >= 0.005 then
                        local ux, uy = pdx / ml, pdy / ml
                        if spr.ux ~= nil and (state.tickCount - (spr.dirTick or 0)) <= 4 then
                            if ux * spr.ux + uy * spr.uy < -0.25 then
                                sp.dirReversals5 = sp.dirReversals5 + 1
                            end
                        end
                        spr.ux, spr.uy = ux, uy
                        spr.dirTick = state.tickCount
                    end
                end
                spr.mx, spr.my = mx, my
                sp.maxFacingPerTick = state.counters.faceMaxPerTick or 0
                sp.maxFacingStreak = state.counters.faceMaxStreak or 0
                nav.maxFacingPerTick = state.counters.faceMaxPerTick or 0
            end
        end
        if body ~= nil and state.firstHitAt == nil then
            local hit = false
            local okA, asn = pcall(function() return tostring(body:getActionStateName()) end)
            if okA and (asn == "hitreaction" or asn == "staggerback" or asn == "knockdown"
                    or asn == "falldown" or asn == "onground" or asn == "getup") then
                hit = true
            end
            local okH, hp = pcall(function() return body:getHealth() end)
            if okH and type(hp) == "number" and state.startHealth ~= nil and hp < state.startHealth - 0.0001 then
                hit = true
            end
            if hit then state.firstHitAt = (now - state.fightStart) / 1000 end
            if hit then
                traceSnapshot("trial.first_hit", body, state, {
                    first_hit = state.firstHitAt,
                    seconds = (now - state.fightStart) / 1000,
                    zombies_alive = alive,
                    targeting_her = tg,
                    diag = diagMap(),
                })
            end
        end
        if now - state.lastSample >= 1000 then
            state.lastSample = now
            state.samples = state.samples + 1
            local d = diagMap()
            print(string.format(
                "%s SAMPLE t=%.0fs companion=%s zombies_alive=%d targeting_her=%d kills=%s fight=%s fight_target=%s body_state=%s hands=%s body_health=%s",
                state.tag, (now - state.fightStart) / 1000, body ~= nil and "alive" or "gone", alive, tg,
                tostring(d.kills or "?"), tostring(d.fight or "?"), tostring(d.fight_target or "?"),
                tostring(d.body_state or "?"), tostring(d.body_hands or "?"), tostring(d.body_health or "?")))
            traceSnapshot("trial.sample", body, state, {
                sample = state.samples,
                seconds = (now - state.fightStart) / 1000,
                zombies_alive = alive,
                targeting_her = tg,
                diag = d,
            })
        end
        if (state.tickCount % (scenario.traceEvery or 5)) == 0 then
            traceSnapshot("trial.tick", body, state, {
                tick = state.tickCount,
                seconds = (now - state.fightStart) / 1000,
                dt = dtNow,
                ff = ffActive,
                zombies_alive = alive,
                targeting_her = tg,
            })
        end
        if state.firstHitAt ~= nil or now - state.fightStart >= FIGHT_MS or alive == 0 or body == nil then
            state.endMs = now
            state.endAlive = alive
            state.endBody = body ~= nil
            if body == nil then
                state.endReason = "companion gone"
            elseif state.firstHitAt ~= nil then
                state.endReason = "companion hit"
            elseif alive == 0 then
                state.endReason = "all zombies dead"
            else
                state.endReason = "time up"
            end
            report()
            finish()
        end
    end

    state.startMs = getTimestampMs()
    if Bridge == nil then
        state.endReason = "Bridge not loaded"
        report()
        done()
        return
    end
    local p = getSpecificPlayer(0)
    protectPlayer(p)
    local pz = math.floor(p:getZ())
    local pinned = surrounded and PINNED.surrounded or stairsDown and PINNED.stairsdown or indoorStairsBottom and PINNED.indoorstairsbottom or indoorPinned2 and PINNED.indoorpinned2 or indoorPinned and PINNED.indoorpinned or fence2 and PINNED.fence2 or indoorCornered45 and PINNED.indoorcornered45 or indoorCornered3 and PINNED.indoorcornered3 or indoorCornered2 and PINNED.indoorcornered2 or indoorCornered and PINNED.indoorcornered or cornered2 and PINNED.cornered2 or boxedIn and PINNED.boxedin or corneredOneWall and PINNED.corneredonewall or fence and PINNED.fence or (indoor and PINNED.indoor or (wall and PINNED.wall or (cornered and PINNED.cornered or (obstacles2 and PINNED.obstacles2 or (obstacles and PINNED.obstacles or PINNED.trial)))))
    if pinned ~= nil then
        state.ax, state.ay = pinned.bridge[1], pinned.bridge[2]
        state.px, state.py = pinned.player[1], pinned.player[2]
        if pinned.zombies ~= nil then
            state.zx, state.zy = pinned.zombies[1], pinned.zombies[2]
        end
        if pinned.zombieGroups ~= nil then
            state.zg = pinned.zombieGroups
        end
    else
        state.ax, state.ay = findArena(p)
    end
    state.pz = pz
    if state.ax == nil then
        state.endReason = "no open lot near the player"
        report()
        done()
        return
    end
    PZHarness.Fixtures.teleportToMiddle(p, state.px or (state.ax - 4), state.py or state.ay, pz)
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
    if Bridge.store ~= nil then Bridge.store.want = true end
    loadScenarioConfig(obstacleMode)
    applyScenarioSandbox()
    if BridgeMelee ~= nil then BridgeMelee.testShoveOnly = scenario.shoveOnly == true end
    startTrace()
    activeCounters = state.counters
    startDeterministicRng()
    traceEmit("trial.start", {
        tag = state.tag, arena = tostring(state.ax) .. "," .. tostring(state.ay),
        pz = state.pz, count = count, playerX = p:getX(), playerY = p:getY(), playerZ = p:getZ(),
        seed = scenario.seed or DET_SEED, scenario = scenarioLabel(),
        multihit = SandboxVars ~= nil and SandboxVars.MultiHitZombies == true or false,
    })
    Bridge.setMode("follow")
    state.callRes = tostring(Bridge.spawnZombie(state.ax, state.ay, state.pz))
    Events.OnTick.Add(onTick)
end

function Trial.runContact(done)
    local TAG = "BRIDGE_1V3_CONTACT"
    local MOVE_MS = 4000
    local HOLD_MS = 4000
    local SPAWN_TIMEOUT_MS = 15000
    local HIT_DIST = 1.0
    local finished = false
    local onTick
    local state = {
        tag = TAG, zombies = {}, zPrev = {}, zOut = {}, zInitHealth = {},
        attackStarts = 0, farAttackTicks = 0, maxAttackDist = 0,
        hits = 0, inContactHits = 0, outOfRangeHits = 0,
        travel = 0, swingTicks = 0, zHealthDropped = false,
        holdContactSeen = false, phase = "spawn",
        startMs = getTimestampMs(), sampleMs = 0,
    }

    local function log(text)
        print(TAG .. " " .. tostring(text))
    end

    local function fmtNum(v)
        if type(v) == "number" then return string.format("%.2f", v) end
        return tostring(v)
    end

    local function aliveOf(z)
        local alive = true
        pcall(function()
            if z:isDead() then alive = false end
        end)
        return alive
    end

    local function nearestZombieDist(body)
        local nd, nz = nil, nil
        for _, z in ipairs(state.zombies) do
            if aliveOf(z) then
                local d = nil
                pcall(function() d = z:DistTo(body) end)
                if type(d) == "number" and (nd == nil or d < nd) then nd, nz = d, z end
            end
        end
        return nd, nz
    end

    local function report()
        local checks = {
            { "passive_mode", state.combatMode == "stayback" and state.passiveMode == true,
                "combat=" .. tostring(state.combatMode) .. " passive=" .. tostring(state.passiveMode) },
            { "companion_moved", (state.travel or 0) >= 4.0,
                string.format("travel=%.2f min=4.0", state.travel or 0) },
            { "zombie_attack_started", (state.attackStarts or 0) >= 1,
                "attack_starts=" .. tostring(state.attackStarts or 0) },
            { "far_attack_seen", (state.farAttackTicks or 0) >= 1,
                string.format("far_attack_ticks=%d max_attack_dist=%.2f", state.farAttackTicks or 0,
                    state.maxAttackDist or 0) },
            { "no_out_of_range_hit", (state.outOfRangeHits or 0) == 0,
                string.format("out_of_range_hits=%d in_contact_hits=%d hits=%d",
                    state.outOfRangeHits or 0, state.inContactHits or 0, state.hits or 0) },
            { "no_companion_attacks", (state.swingTicks or 0) == 0 and state.zHealthDropped ~= true,
                "swing_ticks=" .. tostring(state.swingTicks or 0) .. " zombie_health_dropped="
                    .. tostring(state.zHealthDropped == true) },
            { "contact_attack_seen", state.holdContactSeen == true,
                "hold_contact_attack=" .. tostring(state.holdContactSeen == true) },
        }
        local failed, passed = 0, 0
        for _, c in ipairs(checks) do
            if c[2] then passed = passed + 1 else failed = failed + 1 end
        end
        print(string.format(
            "%s RESULT verdict=%s spawned=%d alive=%d passive=%s combat=%s travel=%.2f attack_starts=%d far_attack_ticks=%d max_attack_dist=%.2f hits=%d in_contact_hits=%d out_of_range_hits=%d hold_contact=%s seconds=%.1f reason=%s",
            TAG, failed == 0 and "PASS" or "FAIL", state.spawned or 0, countAlive(state.zombies),
            tostring(state.passiveMode == true), tostring(state.combatMode),
            state.travel or 0, state.attackStarts or 0, state.farAttackTicks or 0,
            state.maxAttackDist or 0, state.hits or 0, state.inContactHits or 0,
            state.outOfRangeHits or 0, tostring(state.holdContactSeen == true),
            (getTimestampMs() - state.startMs) / 1000, tostring(state.endReason or "not finished")))
        for _, c in ipairs(checks) do
            print(string.format("%s CHECK name=%s pass=%s detail=%s", TAG, c[1],
                c[2] and "true" or "false", tostring(c[3])))
        end
        print(string.format("%s RESULT-CHECKS passed=%d failed=%d total=%d", TAG, passed, failed, #checks))
    end

    local function finish()
        if finished then return end
        finished = true
        if onTick ~= nil then Events.OnTick.Remove(onTick) end
        for _, z in ipairs(state.zombies) do
            pcall(function() z:removeFromWorld() end)
        end
        if BridgeMelee ~= nil then BridgeMelee.testShoveOnly = false end
        if done ~= nil then done() end
    end

    local function beginHold(now)
        state.phase = "hold"
        state.holdStartMs = now
        local body = companionBody()
        local placed = 0
        if body ~= nil then
            local bx, by = nil, nil
            pcall(function() bx, by = body:getX(), body:getY() end)
            if type(bx) == "number" and type(by) == "number" then
                local p = getSpecificPlayer(0)
                if p ~= nil then
                    protectPlayer(p)
                    PZHarness.Fixtures.teleportToMiddle(p, math.floor(bx), math.floor(by), state.pz)
                end
                local around = { { -0.5, 0.0 }, { 0.0, 0.5 }, { 0.0, -0.5 } }
                for i, z in ipairs(state.zombies) do
                    if aliveOf(z) then
                        local off = around[(placed % #around) + 1]
                        placeZombie(z, bx + off[1], by + off[2], state.pz, body)
                        placed = placed + 1
                    end
                end
            end
        end
        log(string.format("CONTACT phase=hold_start t=%.2f travel=%.2f attack_starts=%d far_attack_ticks=%d zombies_repositioned=%d",
            (now - (state.moveStartMs or now)) / 1000, state.travel or 0,
            state.attackStarts or 0, state.farAttackTicks or 0, placed))
    end

    local function stage()
        local body = companionBody()
        if body == nil then
            state.endReason = "companion gone before staging"
            report()
            finish()
            return
        end
        local pinned = PINNED.contact
        state.wx, state.wy = pinned.bridge[1], pinned.bridge[2]
        state.ex, state.ey = pinned.player[1], pinned.player[2]
        state.mx, state.my = pinned.zombies[1], pinned.zombies[2]
        local p = getSpecificPlayer(0)
        if p ~= nil then
            protectPlayer(p)
            PZHarness.Fixtures.teleportToMiddle(p, state.ex, state.ey, state.pz)
        end
        pcall(function()
            body:setX(state.wx + 0.5)
            body:setY(state.wy + 0.5)
            body:setZ(state.pz)
            body:setLastX(state.wx + 0.5)
            body:setLastY(state.wy + 0.5)
            body:setLastZ(state.pz)
        end)
        state.combatRes = tostring(Bridge.run("0 combat stayback"))
        state.verboseRes = tostring(Bridge.run("0 verbose on"))
        pcall(function() if BridgeMove ~= nil and type(BridgeMove.stopPath) == "function" then BridgeMove.stopPath(body) end end)
        pcall(function() if BridgeRoute ~= nil and type(BridgeRoute.reset) == "function" then BridgeRoute.reset() end end)
        pcall(function()
            if BridgeMelee ~= nil and type(BridgeMelee.resetCombat) == "function" then
                BridgeMelee.resetCombat(body, "contact stage", "none")
            end
        end)
        pcall(function()
            if BridgeFight ~= nil and type(BridgeFight.clearStepRecord) == "function" then
                BridgeFight.clearStepRecord()
            end
        end)
        pcall(function() body:getStats():set(CharacterStat.ENDURANCE, 1.0) end)
        if BridgeData ~= nil and type(BridgeData.combatOf) == "function" then
            state.combatMode = tostring(BridgeData.combatOf(Bridge.store))
        else
            state.combatMode = "?"
        end
        local okMode, mode = pcall(function() return BridgeFight.mode() end)
        state.passiveMode = okMode and type(mode) == "table" and mode.passive == true
        local bodyX, bodyY = state.wx + 0.5, state.wy + 0.5
        local offsets = { { 3.0, 1.2 }, { 4.0, 1.4 }, { 5.0, 1.2 } }
        for i, off in ipairs(offsets) do
            local zx, zy = bodyX + off[1], bodyY + off[2]
            local ok, list = pcall(addZombiesInOutfit, math.floor(zx), math.floor(zy), state.pz, 1, "Naked", 0,
                false, false, false, false, false, false, 1)
            if ok and list ~= nil and list:size() > 0 then
                local z = list:get(0)
                placeZombie(z, zx, zy, state.pz, body)
                state.zombies[#state.zombies + 1] = z
                local hp = nil
                pcall(function() hp = z:getHealth() end)
                state.zInitHealth[#state.zombies] = hp
            end
        end
        state.spawned = #state.zombies
        if state.spawned == 0 then
            state.endReason = "no zombies spawned"
            report()
            finish()
            return
        end
        local zombieInfo = {}
        for _, z in ipairs(state.zombies) do zombieInfo[#zombieInfo + 1] = stageZombieInfo(z) end
        local bx, by = -1, -1
        pcall(function() bx, by = body:getX(), body:getY() end)
        local ppx, ppy = state.ex + 0.5, state.ey + 0.5
        if p ~= nil then pcall(function() ppx, ppy = p:getX(), p:getY() end) end
        log(string.format("STAGE body=%.2f,%.2f,%.0f player=%.2f,%.2f,%.0f zombies=%s",
            bx, by, state.pz, ppx, ppy, state.pz, table.concat(zombieInfo, ";")))
        log(string.format("CONTACT phase=move_start t=0.00 combat=%s passive=%s laneW=%d,%d laneE=%d,%d",
            tostring(state.combatMode), tostring(state.passiveMode), state.wx, state.wy, state.ex, state.ey))
        state.moveStartMs = getTimestampMs()
        state.lastSampleMs = 0
        state.phase = "move"
    end

    onTick = function()
        if finished then return end
        local now = getTimestampMs()
        if state.phase == "spawn" then
            if companionBody() ~= nil then
                stage()
            elseif now - state.startMs > SPAWN_TIMEOUT_MS then
                state.endReason = "companion did not spawn within 15 s"
                report()
                finish()
            end
            return
        end
        local body = companionBody()
        if body == nil then
            state.endReason = "companion gone"
            report()
            finish()
            return
        end
        local bx, by = nil, nil
        pcall(function() bx, by = body:getX(), body:getY() end)
        if type(bx) ~= "number" or type(by) ~= "number" then return end
        if state.prevX ~= nil and state.prevY ~= nil then
            local mdx, mdy = bx - state.prevX, by - state.prevY
            local md = math.sqrt(mdx * mdx + mdy * mdy)
            if md > 0.0005 and md < 2.0 then state.travel = (state.travel or 0) + md end
        end
        state.prevX, state.prevY = bx, by

        if state.phase == "move" then
            if now - state.moveStartMs >= MOVE_MS then beginHold(now) end
        elseif state.phase == "hold" then
            if now - state.holdStartMs >= HOLD_MS then
                state.endReason = "complete"
                report()
                finish()
                return
            end
        end

        local hr = nil
        pcall(function() hr = body:getHitReaction() end)
        hr = hr ~= nil and tostring(hr) or ""
        local basn = nil
        pcall(function() basn = tostring(body:getActionStateName()) end)
        local hrActive = hr ~= "" or basn == "hitreaction"
        local newHit = hrActive and (state.prevHrActive ~= true or hr ~= (state.prevHr or ""))
        if newHit then
            local att = nil
            pcall(function() att = body:getAttackedBy() end)
            local attDist = nil
            if att ~= nil and att ~= body then
                pcall(function() attDist = att:DistTo(body) end)
            end
            local near = nearestZombieDist(body)
            local attackMin, attacker = nil, nil
            for _, z in ipairs(state.zombies) do
                if aliveOf(z) then
                    local zs, zd = nil, nil
                    pcall(function() zs = tostring(z:getActionStateName()) end)
                    if zs == "attack" or zs == "attack-network" then
                        pcall(function() zd = z:DistTo(body) end)
                        if type(zd) == "number" and (attackMin == nil or zd < attackMin) then
                            attackMin, attacker = zd, z
                        end
                    end
                end
            end
            local checkDist = attackMin
            if checkDist == nil then checkDist = near end
            if type(attDist) == "number" and (checkDist == nil or attDist > checkDist) then
                checkDist = attDist
            end
            local outRange = type(checkDist) == "number" and checkDist > HIT_DIST
            state.hits = (state.hits or 0) + 1
            if outRange then
                state.outOfRangeHits = (state.outOfRangeHits or 0) + 1
            else
                state.inContactHits = (state.inContactHits or 0) + 1
            end
            log(string.format(
                "CONTACT HIT t=%.2f phase=%s reaction=%s body_state=%s attacker=%s att_dist=%s attack_z=%s attack_dist=%s nearest=%s out_of_range=%s",
                (now - (state.moveStartMs or now)) / 1000, state.phase, hr, tostring(basn),
                tostring(traceId(att)), fmtNum(attDist), tostring(traceId(attacker)), fmtNum(attackMin),
                fmtNum(near), tostring(outRange)))
        end
        state.prevHrActive = hrActive
        state.prevHr = hr

        local fs = BridgeFight ~= nil and tostring(BridgeFight.state) or "?"
        if fs == "swing" then state.swingTicks = (state.swingTicks or 0) + 1 end

        for i, z in ipairs(state.zombies) do
            local alive = aliveOf(z)
            local zst, dist, targ = nil, nil, nil
            pcall(function() zst = tostring(z:getActionStateName()) end)
            pcall(function() dist = z:DistTo(body) end)
            pcall(function() targ = z:getTarget() end)
            local aout = nil
            pcall(function() aout = tostring(z:getVariableString("AttackOutcome")) end)
            if state.zOut[i] ~= aout then
                log(string.format("CONTACT zout t=%.2f zombie=%s state=%s outcome=%s dist=%s",
                    (now - (state.moveStartMs or now)) / 1000, tostring(traceId(z)),
                    tostring(zst), tostring(aout), fmtNum(dist)))
                state.zOut[i] = aout
            end
            local attacking = zst == "attack" or zst == "attack-network"
            local prev = state.zPrev[i]
            local prevAttacking = prev == "attack" or prev == "attack-network"
            if alive and attacking and not prevAttacking then
                state.attackStarts = (state.attackStarts or 0) + 1
                log(string.format("CONTACT attack_start n=%d t=%.2f zombie=%s state=%s dist=%s targeting=%s",
                    state.attackStarts, (now - (state.moveStartMs or now)) / 1000, tostring(traceId(z)),
                    tostring(zst), fmtNum(dist), tostring(targ == body)))
            end
            if alive and attacking and type(dist) == "number" then
                if dist > HIT_DIST then
                    state.farAttackTicks = (state.farAttackTicks or 0) + 1
                    if dist > (state.maxAttackDist or 0) then state.maxAttackDist = dist end
                end
                if state.phase == "hold" and dist <= HIT_DIST then state.holdContactSeen = true end
            end
            if alive then
                local hp = nil
                pcall(function() hp = z:getHealth() end)
                local initHp = state.zInitHealth[i]
                if type(hp) == "number" and type(initHp) == "number" and hp < initHp - 0.0001 then
                    state.zHealthDropped = true
                end
            end
            state.zPrev[i] = zst
        end

        if now - (state.lastSampleMs or 0) >= 1000 then
            state.lastSampleMs = now
            local alive = countAlive(state.zombies)
            local tg = countTargeting(state.zombies, body)
            local walkType = BridgeMove ~= nil and tostring(BridgeMove.walkType) or "?"
            log(string.format(
                "CONTACT SAMPLE t=%.1f phase=%s body=%.2f,%.2f walk=%s fight_state=%s fight_target=%s alive=%d targeting=%d attack_starts=%d far_ticks=%d hits=%d out_range=%d hold_contact=%s",
                (now - (state.moveStartMs or now)) / 1000, state.phase, bx, by, walkType, fs,
                tostring(BridgeFight ~= nil and BridgeFight.target ~= nil),
                alive, tg, state.attackStarts or 0, state.farAttackTicks or 0, state.hits or 0,
                state.outOfRangeHits or 0, tostring(state.holdContactSeen == true)))
        end
        if countAlive(state.zombies) == 0 then
            state.endReason = "no zombies alive"
            report()
            finish()
        end
    end

    if Bridge == nil then
        state.endReason = "Bridge not loaded"
        report()
        if done ~= nil then done() end
        return
    end
    local p = getSpecificPlayer(0)
    if p == nil then
        state.endReason = "no player"
        report()
        if done ~= nil then done() end
        return
    end
    protectPlayer(p)
    state.pz = math.floor(p:getZ())
    local pinned = PINNED.contact
    state.wx, state.wy = pinned.bridge[1], pinned.bridge[2]
    state.ex, state.ey = pinned.player[1], pinned.player[2]
    state.mx, state.my = pinned.zombies[1], pinned.zombies[2]
    PZHarness.Fixtures.teleportToMiddle(p, state.ex, state.ey, state.pz)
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
    if Bridge.store ~= nil then Bridge.store.want = true end
    Bridge.setMode("follow")
    state.callRes = tostring(Bridge.spawnZombie(state.wx, state.wy, state.pz))
    state.startMs = getTimestampMs()
    Events.OnTick.Add(onTick)
end

function Trial.runDefense(done, selection)
    local TAG = "BRIDGE_1V1_DEFENSE"
    local defenseMs = 120000
    local chanceOverride = 100
    local backMode = false
    local sel = selection ~= nil and tostring(selection):match("^%s*(.-)%s*$") or ""
    if sel ~= "" then
        local parts = {}
        for part in sel:gmatch("[^:]+") do parts[#parts + 1] = part end
        local chancePart, secondsPart, modePart = parts[1], parts[2], parts[3]
        if chancePart == "off" then
            chanceOverride = nil
        else
            local parsed = tonumber(chancePart)
            if parsed ~= nil then chanceOverride = parsed end
        end
        if secondsPart == "back" then
            backMode = true
            secondsPart = nil
        end
        if modePart == "back" then backMode = true end
        local seconds = tonumber(secondsPart)
        if seconds ~= nil and seconds > 0 then defenseMs = math.floor(seconds * 1000) end
    end
    local SPAWN_TIMEOUT_MS = 15000
    local HIT_DIST = 1.0
    local POST_GAP = 0.65
    local BACK_POST_GAP = 0.45
    local MAX_SUCCESSES = backMode and 1 or 3
    local SUCCESS_SETTLE_MS = backMode and 2000 or 0
    local finished = false
    local onTick
    local state = {
        tag = TAG, zombies = {}, spawned = 0, attackStarts = 0, attacksCompleted = 0,
        frontAttacks = 0, successCount = 0, targetingTicks = 0, swingTicks = 0,
        positionResets = 0, zHealthDropped = false, phase = "spawn",
        chanceOverride = chanceOverride, attackerHitReactionSeen = false,
        attackerStaggerBackSeen = false, companionHitReactionSeen = false,
        backMode = backMode, playerGap = 0.55, backTicks = 0, backTravel = 0,
        backAttacks = 0, guardWhileBack = 0, guardBackAtAttack = false,
        startMs = getTimestampMs(), lastSampleMs = 0,
    }

    local function log(text)
        print(TAG .. " " .. tostring(text))
    end

    local function fmtNum(v)
        if type(v) == "number" then return string.format("%.2f", v) end
        return tostring(v)
    end

    local function aliveOf(z)
        local alive = true
        pcall(function()
            if z:isDead() then alive = false end
        end)
        return alive
    end

    local function report()
        local checks = {
            { "defense_chance_setup", state.chanceOverride == nil or state.overrideSet == true,
                "test_chance=" .. tostring(state.chanceOverride == nil and "production" or state.chanceOverride) },
            { "passive_mode", state.combatMode == "stayback" and state.passiveMode == true,
                "combat=" .. tostring(state.combatMode) .. " passive=" .. tostring(state.passiveMode) },
            { "one_zombie_spawned", (state.spawned or 0) == 1, "spawned=" .. tostring(state.spawned or 0) },
            { "zombie_targeting", (state.targetingTicks or 0) > 0,
                "targeting_ticks=" .. tostring(state.targetingTicks or 0) },
            { "attack_started", (state.attackStarts or 0) >= 1,
                "attack_starts=" .. tostring(state.attackStarts or 0) },
            { "front_attack", (state.frontAttacks or 0) >= 1,
                "front_attacks=" .. tostring(state.frontAttacks or 0) },
            { "defense_success_seen", (state.successCount or 0) >= 1 or state.chanceOverride ~= 100,
                "defense_successes=" .. tostring(state.successCount or 0)
                    .. " required=" .. tostring(state.chanceOverride == 100) },
            { "attacker_hitreaction_seen",
                (state.successCount or 0) == 0 or state.attackerHitReactionSeen == true,
                "seen=" .. tostring(state.attackerHitReactionSeen == true) },
            { "no_attacker_staggerback", state.attackerStaggerBackSeen ~= true,
                "seen=" .. tostring(state.attackerStaggerBackSeen == true) },
            { "companion_hitreaction_seen",
                (state.successCount or 0) == 0 or state.companionHitReactionSeen == true,
                "seen=" .. tostring(state.companionHitReactionSeen == true) },
            { "no_companion_attacks",
                (state.swingTicks or 0) == 0 and state.zHealthDropped ~= true,
                "swing_ticks=" .. tostring(state.swingTicks or 0) .. " zombie_health_dropped="
                    .. tostring(state.zHealthDropped == true) },
        }
        if state.backMode then
            checks[#checks + 1] = { "backstep_started",
                (state.backTicks or 0) > 0 and (state.backTravel or 0) >= 0.5,
                string.format("back_ticks=%d travel=%.2f", state.backTicks or 0, state.backTravel or 0) }
            checks[#checks + 1] = { "attack_while_backward", (state.backAttacks or 0) >= 1,
                "back_attacks=" .. tostring(state.backAttacks or 0) }
            checks[#checks + 1] = { "guard_while_backward",
                (state.guardWhileBack or 0) >= 1 or state.chanceOverride ~= 100,
                "guard_while_back=" .. tostring(state.guardWhileBack or 0)
                    .. " required=" .. tostring(state.chanceOverride == 100) }
        end
        local failed, passed = 0, 0
        for _, c in ipairs(checks) do
            if c[2] then passed = passed + 1 else failed = failed + 1 end
        end
        log(string.format(
            "RESULT verdict=%s spawned=%d alive=%d passive=%s combat=%s test_chance=%s attack_starts=%d attacks_completed=%d defense_successes=%d front_attacks=%d targeting_ticks=%d swings=%d position_resets=%d zombie_health_dropped=%s attacker_hitreaction=%s attacker_staggerback=%s companion_hitreaction=%s back_mode=%s back_ticks=%d back_travel=%.2f back_attacks=%d guard_while_back=%d seconds=%.1f reason=%s",
            failed == 0 and "PASS" or "FAIL", state.spawned or 0, countAlive(state.zombies),
            tostring(state.passiveMode == true), tostring(state.combatMode),
            tostring(state.chanceOverride == nil and "production" or state.chanceOverride),
            state.attackStarts or 0, state.attacksCompleted or 0, state.successCount or 0,
            state.frontAttacks or 0, state.targetingTicks or 0, state.swingTicks or 0,
            state.positionResets or 0, tostring(state.zHealthDropped == true),
            tostring(state.attackerHitReactionSeen == true), tostring(state.attackerStaggerBackSeen == true),
            tostring(state.companionHitReactionSeen == true), tostring(state.backMode == true),
            state.backTicks or 0, state.backTravel or 0, state.backAttacks or 0, state.guardWhileBack or 0,
            (getTimestampMs() - state.startMs) / 1000, tostring(state.endReason or "not finished")))
        for _, c in ipairs(checks) do
            log(string.format("CHECK name=%s pass=%s detail=%s", c[1],
                c[2] and "true" or "false", tostring(c[3])))
        end
        log(string.format("RESULT-CHECKS passed=%d failed=%d total=%d", passed, failed, #checks))
    end

    local function finish()
        if finished then return end
        finished = true
        if onTick ~= nil then Events.OnTick.Remove(onTick) end
        for _, z in ipairs(state.zombies) do
            pcall(function() z:removeFromWorld() end)
        end
        SWMZombieTargetTest = nil
        if state.backMode and BridgeMove ~= nil then
            if state.oldSteerMode ~= nil then BridgeMove.steerMode = state.oldSteerMode end
            BridgeMove.backActive = false
            if Bridge.body ~= nil then
                pcall(function() Bridge.body:setBumpType("") end)
                pcall(function() Bridge.body:setAnimatingBackwards(false) end)
            end
        end
        if BridgeMelee ~= nil then BridgeMelee.testShoveOnly = false end
        if done ~= nil then done() end
    end

    local function stage()
        local body = companionBody()
        if body == nil then
            state.endReason = "companion gone before staging"
            report()
            finish()
            return
        end
        local pinned = state.backMode and PINNED.defenseback or PINNED.defense
        state.ax, state.ay = pinned.bridge[1], pinned.bridge[2]
        state.px, state.py = pinned.player[1], pinned.player[2]
        local p = getSpecificPlayer(0)
        if p ~= nil then protectPlayer(p) end
        local bx, by = state.ax + 0.5, state.ay + 0.5
        pcall(function()
            body:setX(bx)
            body:setY(by)
            body:setZ(state.pz)
            body:setLastX(bx)
            body:setLastY(by)
            body:setLastZ(state.pz)
        end)
        state.bx, state.by = bx, by
        state.lastCx = bx
        if p ~= nil then
            pcall(function() PZHarness.Fixtures.teleportToMiddle(p, state.px, state.py, state.pz) end)
        end
        state.combatRes = tostring(Bridge.run("0 combat stayback"))
        state.verboseRes = tostring(Bridge.run("0 verbose on"))
        pcall(function() if BridgeMove ~= nil and type(BridgeMove.stopPath) == "function" then BridgeMove.stopPath(body) end end)
        pcall(function() if BridgeRoute ~= nil and type(BridgeRoute.reset) == "function" then BridgeRoute.reset() end end)
        pcall(function()
            if BridgeMelee ~= nil and type(BridgeMelee.resetCombat) == "function" then
                BridgeMelee.resetCombat(body, "defense stage", "none")
            end
        end)
        pcall(function()
            if BridgeFight ~= nil and type(BridgeFight.clearStepRecord) == "function" then
                BridgeFight.clearStepRecord()
            end
        end)
        pcall(function() body:getStats():set(CharacterStat.ENDURANCE, 1.0) end)
        if BridgeData ~= nil and type(BridgeData.combatOf) == "function" then
            state.combatMode = tostring(BridgeData.combatOf(Bridge.store))
        else
            state.combatMode = "?"
        end
        local okMode, mode = pcall(function() return BridgeFight.mode() end)
        state.passiveMode = okMode and type(mode) == "table" and mode.passive == true
        if state.chanceOverride ~= nil then
            SWMZombieTargetTest = { defendChance = state.chanceOverride }
            state.overrideSet = true
        end
        if state.backMode and BridgeMove ~= nil then
            state.oldSteerMode = BridgeMove.steerMode
            BridgeMove.steerMode = false
            BridgeMove.backActive = true
            state.backGoalX = bx - 6.0
            state.backGoalY = by
        end
        local zx, zy = bx + (state.backMode and BACK_POST_GAP or POST_GAP), by
        local ok, list = pcall(addZombiesInOutfit, math.floor(zx), math.floor(zy), state.pz, 1, "Naked", 0,
            false, false, false, false, false, false, 1)
        local z = nil
        if ok and list ~= nil and list:size() > 0 then z = list:get(0) end
        if z == nil then
            state.endReason = "no zombie spawned"
            report()
            finish()
            return
        end
        placeZombie(z, zx, zy, state.pz, body)
        state.zombies[1] = z
        state.spawned = 1
        state.zx, state.zy = zx, zy
        pcall(function() state.zInitHealth = z:getHealth() end)
        local hand, endur, pp = "none", "?", "?"
        pcall(function()
            local item = body:getPrimaryHandItem()
            if item ~= nil then hand = tostring(item:getFullType()) end
            endur = tostring(body:getStats():get(CharacterStat.ENDURANCE))
            pp = string.format("%.2f,%.2f", p:getX(), p:getY())
        end)
        log(string.format(
            "STAGE tag=%s arena=%d,%d body=%.2f,%.2f,%.0f player=%s hand=%s endur=%s combat=%s passive=%s back_mode=%s test_chance=%s zombie=%s at=%.2f,%.2f",
            TAG, state.ax, state.ay, bx, by, state.pz, pp, hand, endur,
            tostring(state.combatMode), tostring(state.passiveMode), tostring(state.backMode == true),
            tostring(state.chanceOverride == nil and "production" or state.chanceOverride),
            tostring(traceId(z)), zx, zy))
        state.fightStart = getTimestampMs()
        state.phase = "fight"
    end

    onTick = function()
        if finished then return end
        local now = getTimestampMs()
        if state.phase == "spawn" then
            if companionBody() ~= nil then
                stage()
            elseif now - state.startMs > SPAWN_TIMEOUT_MS then
                state.endReason = "companion did not spawn within 15 s"
                report()
                finish()
            end
            return
        end
        local body = companionBody()
        if body == nil then
            state.endReason = "companion gone"
            report()
            finish()
            return
        end
        local z = state.zombies[1]
        if z == nil then
            state.endReason = "zombie missing"
            report()
            finish()
            return
        end
        local zAlive = aliveOf(z)
        local bx, by = state.bx, state.by
        local cx, cy = nil, nil
        pcall(function() cx, cy = body:getX(), body:getY() end)
        local p = getSpecificPlayer(0)
        if state.backMode then
            if BridgeMove ~= nil then
                pcall(function()
                    BridgeMove.walkType = "Walk"
                    BridgeMove.steerMode = false
                    BridgeMove.backActive = true
                    if type(BridgeMove.goStraight) == "function" then
                        BridgeMove.goStraight(body, state.backGoalX, state.backGoalY, state.pz, false, nil, true)
                    end
                end)
            end
            pcall(function() body:setBumpType("FollowWalkBwd") end)
            pcall(function() body:setAnimatingBackwards(true) end)
            if type(cx) == "number" and type(cy) == "number" then
                local movingBack, bmp = false, ""
                pcall(function() movingBack = body:isAnimatingBackwards() == true end)
                pcall(function() bmp = tostring(body:getBumpType() or "") end)
                if movingBack or bmp == "FollowWalkBwd" then
                    state.backTicks = (state.backTicks or 0) + 1
                    if state.lastCx ~= nil then
                        local dx = math.abs(cx - state.lastCx)
                        if dx < 2.0 then state.backTravel = (state.backTravel or 0) + dx end
                    end
                end
                state.lastCx = cx
            end
            bx, by = (type(cx) == "number" and cx or bx), (type(cy) == "number" and cy or by)
        else
            if type(cx) == "number" and type(cy) == "number"
                and (math.abs(cx - bx) > 0.02 or math.abs(cy - by) > 0.02) then
                state.positionResets = (state.positionResets or 0) + 1
                pcall(function()
                    body:setX(bx)
                    body:setY(by)
                    body:setZ(state.pz)
                    body:setLastX(bx)
                    body:setLastY(by)
                    body:setLastZ(state.pz)
                end)
            end
            pcall(function()
                if BridgeMove ~= nil and type(BridgeMove.stopPath) == "function" then BridgeMove.stopPath(body) end
            end)
        end
        if zAlive then
            pcall(function() body:faceLocationF(z:getX(), z:getY()) end)
            local zstBefore = nil
            pcall(function() zstBefore = tostring(z:getActionStateName()) end)
            local active = zstBefore == "attack" or zstBefore == "attack-network"
                or zstBefore == "hitreaction" or zstBefore == "staggerback" or zstBefore == "lunge"
            if not active and not state.backMode then
                local zxNow, zyNow = nil, nil
                pcall(function() zxNow, zyNow = z:getX(), z:getY() end)
                local postX, postY, tol = state.zx, state.zy, 0.02
                local offPost = type(zxNow) == "number"
                    and (math.abs(zxNow - postX) > tol or math.abs(zyNow - postY) > tol)
                if offPost or zstBefore ~= "idle" then
                    placeZombie(z, postX, postY, state.pz, body)
                else
                    pcall(function() z:faceLocationF(body:getX(), body:getY()) end)
                end
            end
        end
        local zst, dist, dz, side, surrounding, targ = "?", nil, nil, "?", nil, false
        if zAlive then
            pcall(function() zst = tostring(z:getActionStateName()) end)
            pcall(function() dist = z:DistTo(body) end)
            pcall(function() dz = math.abs(z:getZ() - body:getZ()) end)
            pcall(function() side = tostring(body:testDotSide(z)) end)
            pcall(function() surrounding = body:getSurroundingAttackingZombies() end)
            pcall(function() targ = z:getTarget() == body end)
        end
        local bumpNow, backNow = "", false
        if type(cx) == "number" then
            pcall(function()
                bumpNow = tostring(body:getBumpType() or "")
                backNow = body:isAnimatingBackwards() == true
            end)
        end
        local attacking = zst == "attack" or zst == "attack-network"
        if attacking and state.prevAttacking ~= true then
            state.attackStarts = (state.attackStarts or 0) + 1
            if side == "FRONT" then state.frontAttacks = (state.frontAttacks or 0) + 1 end
            if state.backMode then
                state.guardBackAtAttack = (bumpNow == "FollowWalkBwd" or backNow)
                if state.guardBackAtAttack then state.backAttacks = (state.backAttacks or 0) + 1 end
            end
            log(string.format(
                "ATTACK_START n=%d t=%.2f dist=%s dz=%s side=%s surrounding=%s target=%s state=%s bump=%s backwards=%s",
                state.attackStarts, (now - (state.fightStart or now)) / 1000,
                fmtNum(dist), fmtNum(dz), tostring(side), tostring(surrounding), tostring(targ), tostring(zst),
                tostring(bumpNow), tostring(backNow)))
        end
        if not attacking and state.prevAttacking == true then
            state.attacksCompleted = (state.attacksCompleted or 0) + 1
        end
        state.prevAttacking = attacking
        local zhr, chr, zout = "", "", ""
        if zAlive then
            pcall(function() zhr = tostring(z:getHitReaction() or "") end)
            pcall(function() chr = tostring(body:getHitReaction() or "") end)
            pcall(function() zout = tostring(z:getVariableString("AttackOutcome") or "") end)
        end
        local defended = zhr == "BiteDefended" or chr == "BiteDefended"
        if defended and state.prevDefended ~= true then
            state.successCount = (state.successCount or 0) + 1
            state.lastSuccessMs = now
            if state.backMode and state.guardBackAtAttack == true then
                state.guardWhileBack = (state.guardWhileBack or 0) + 1
            end
            log(string.format(
                "DEFENSE_SUCCESS n=%d t=%.2f attacks=%d dist=%s side=%s surrounding=%s zombie_hr=%s companion_hr=%s zstate=%s bump=%s backwards=%s guard_back=%s",
                state.successCount, (now - (state.fightStart or now)) / 1000, state.attackStarts or 0,
                fmtNum(dist), tostring(side), tostring(surrounding), zhr, chr, tostring(zst),
                tostring(bumpNow), tostring(backNow), tostring(state.guardBackAtAttack == true)))
        end
        state.prevDefended = defended
        if chr == "BiteDefended" then state.companionHitReactionSeen = true end
        if zst == "hitreaction" and zhr == "BiteDefended" then
            state.attackerHitReactionSeen = true
        end
        if zst == "staggerback" and (state.successCount or 0) > 0 then
            state.attackerStaggerBackSeen = true
        end
        if targ then state.targetingTicks = (state.targetingTicks or 0) + 1 end
        if BridgeFight ~= nil and tostring(BridgeFight.state) == "swing" then
            state.swingTicks = (state.swingTicks or 0) + 1
        end
        if zAlive then
            local hp = nil
            pcall(function() hp = z:getHealth() end)
            if type(hp) == "number" and type(state.zInitHealth) == "number" and hp < state.zInitHealth - 0.0001 then
                state.zHealthDropped = true
            end
        end
        if state.phase == "fight" and now - (state.lastSampleMs or 0) >= 1000 then
            state.lastSampleMs = now
            log(string.format(
                "DEFENSE SAMPLE t=%.1f body=%.2f,%.2f dist=%s dz=%s side=%s surrounding=%s target=%s zstate=%s zhr=%s chr=%s bump=%s backwards=%s attacks=%d completed=%d successes=%d back_ticks=%d back_travel=%.2f back_attacks=%d guard_while_back=%d swings=%d target_ticks=%d",
                (now - (state.fightStart or now)) / 1000, bx, by, fmtNum(dist), fmtNum(dz),
                tostring(side), tostring(surrounding), tostring(targ), tostring(zst),
                tostring(zhr), tostring(chr), tostring(bumpNow), tostring(backNow),
                state.attackStarts or 0, state.attacksCompleted or 0,
                state.successCount or 0, state.backTicks or 0, state.backTravel or 0,
                state.backAttacks or 0, state.guardWhileBack or 0,
                state.swingTicks or 0, state.targetingTicks or 0))
        end
        if state.successCount >= MAX_SUCCESSES
            and now - (state.lastSuccessMs or now) >= SUCCESS_SETTLE_MS then
            state.endReason = "defense success limit"
            report()
            finish()
            return
        end
        if not zAlive then
            state.endReason = "zombie dead"
            report()
            finish()
            return
        end
        if now - (state.fightStart or now) >= defenseMs then
            state.endReason = "timeout"
            report()
            finish()
        end
    end

    if Bridge == nil then
        log("RESULT verdict=FAIL reason=Bridge not loaded")
        if done ~= nil then done() end
        return
    end
    local p = getSpecificPlayer(0)
    if p == nil then
        log("RESULT verdict=FAIL reason=no player")
        if done ~= nil then done() end
        return
    end
    protectPlayer(p)
    state.pz = math.floor(p:getZ())
    local pinned = PINNED.defense
    state.ax, state.ay = pinned.bridge[1], pinned.bridge[2]
    state.px, state.py = pinned.player[1], pinned.player[2]
    PZHarness.Fixtures.teleportToMiddle(p, state.px, state.py, state.pz)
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
    if Bridge.store ~= nil then Bridge.store.want = true end
    Bridge.setMode("follow")
    state.callRes = tostring(Bridge.spawnZombie(state.ax, state.ay, state.pz))
    state.startMs = getTimestampMs()
    Events.OnTick.Add(onTick)
end

return BridgeTrial
