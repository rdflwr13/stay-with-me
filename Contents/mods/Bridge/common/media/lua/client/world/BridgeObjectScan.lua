BridgeObjectScan = BridgeObjectScan or {}
local S = BridgeObjectScan

S.RADIUS = 8
S.MAX_OBJECTS = 20
S.TTL_MS = 120000

local function dirName(dx, dy)
    if dx == 0 and dy == 0 then return "here" end
    local ax, ay = math.abs(dx), math.abs(dy)
    if ax > ay * 2 then return dx > 0 and "E" or "W" end
    if ay > ax * 2 then return dy > 0 and "S" or "N" end
    if dx > 0 and dy > 0 then return "SE" end
    if dx > 0 and dy < 0 then return "NE" end
    if dx < 0 and dy > 0 then return "SW" end
    return "NW"
end

local function plural(name)
    local base, state = string.match(name, "^(.-)%s+(%(%a%))$")
    if base == nil then base, state = name, nil end
    if base == "Bushes" then return name end
    local p = base
    if string.sub(p, -1) == "s" then p = p
    elseif string.sub(p, -1) == "h" or string.sub(p, -1) == "x" then p = p .. "es"
    else p = p .. "s" end
    if state ~= nil then return p .. " " .. state end
    return p
end

local function stableKey(obj, isDoor)
    if obj == nil then return nil end
    if isDoor and BridgeDoors ~= nil and type(BridgeDoors.key) == "function" then
        local k = nil
        pcall(function() k = BridgeDoors.key(obj) end)
        if type(k) == "string" and k ~= "?" then return "d|" .. k end
    end
    local x, y, z, idx, north, sprite, name = nil, nil, nil, nil, nil, nil, nil
    if obj.getSquare ~= nil then
        pcall(function()
            local sq = obj:getSquare()
            if sq ~= nil then x, y, z = sq:getX(), sq:getY(), sq:getZ() end
        end)
    end
    if obj.getObjectIndex ~= nil then
        pcall(function() idx = obj:getObjectIndex() end)
    end
    pcall(function() name = obj:getObjectName() end)
    if name == nil then pcall(function() name = obj:getTileName() end) end
    local isWin = false
    if type(instanceof) == "function" then
        pcall(function() isWin = instanceof(obj, "IsoWindow") == true end)
    end
    if (isDoor or isWin) and obj.getNorth ~= nil then
        pcall(function() north = obj:getNorth() end)
    end
    if obj.getSprite ~= nil then
        pcall(function()
            local s = obj:getSprite()
            if s ~= nil and s.getName ~= nil then sprite = s:getName() end
        end)
    end
    if x == nil then return nil end
    return "o|" .. x .. "," .. y .. "," .. z .. ":" .. tostring(idx) .. ":" .. tostring(north) .. ":" .. tostring(sprite) .. ":" .. tostring(name)
end

local function labelFor(obj)
    if obj == nil then return nil end
    local real = nil
    if BridgeAreaScan ~= nil and type(BridgeAreaScan.wordFor) == "function" then
        pcall(function() real = BridgeAreaScan.wordFor(obj) end)
    end
    if type(real) ~= "string" then return nil end
    real = string.gsub(real, "_", " ")
    real = string.gsub(real, "%s+", " ")
    real = string.gsub(real, "^%s+", "")
    real = string.gsub(real, "%s+$", "")
    real = string.gsub(real, "^(%d+)(%u)", "%1 %2")
    if real == "" or string.sub(real, 1, 3) == "Iso" then return nil end
    return real
end

function BridgeObjectScan.snapshot(body, sq, z, radius, scope)
    if sq == nil or BridgeWorkSelect == nil then return nil end
    if type(BridgeWorkSelect.objectChunk) ~= "function" then return nil end
    local x, y = nil, nil
    pcall(function() x, y = sq:getX(), sq:getY() end)
    if x == nil or y == nil then return nil end

    local rect = nil
    local room = nil
    local rid = nil
    if scope == "room" then
        pcall(function() room = sq:getRoom() end)
        if room == nil then return nil end
        local def = nil
        pcall(function() def = room:getRoomDef() end)
        if def == nil then return nil end
        local x1, y1, x2, y2 = nil, nil, nil, nil
        pcall(function()
            x1, y1, x2, y2 = def:getX(), def:getY(), def:getX2(), def:getY2()
        end)
        if x1 == nil or y1 == nil or x2 == nil or y2 == nil then return nil end
        rect = { x1 = x1, y1 = y1, x2 = x2 - 1, y2 = y2 - 1, z = math.floor(tonumber(z) or 0) }
        pcall(function() rid = sq:getRoomIDString() end)
    else
        local r = tonumber(radius) or S.RADIUS
        rect = { x1 = x - r, y1 = y - r, x2 = x + r, y2 = y + r, z = math.floor(tonumber(z) or 0) }
    end

    local list = nil
    pcall(function() list = BridgeWorkSelect.objectChunk(rect, S.TTL_MS) end)
    if list == nil then return nil end

    local out = {}
    for i = 1, #list do
        local rec = list[i]
        local keep = false
        if scope == "room" then
            local r = nil
            pcall(function() r = rec.sq:getRoom() end)
            if r == room then
                keep = true
            elseif rid ~= nil then
                local rrid = nil
                pcall(function() rrid = rec.sq:getRoomIDString() end)
                keep = rrid == rid
            end
        else
            local room = nil
            pcall(function() room = rec.sq:getRoom() end)
            keep = room == nil
            if not keep then
                local lists = { rec.objects, rec.special, rec.world }
                for li = 1, #lists do
                    local list = lists[li]
                    if list ~= nil then
                        for j = 1, #list do
                            local o = list[j]
                            if o ~= nil then
                                local isDoor = false
                                if BridgeDoors ~= nil and type(BridgeDoors.isDoor) == "function" then
                                    pcall(function() isDoor = BridgeDoors.isDoor(o) == true end)
                                end
                                local isWin = false
                                if type(instanceof) == "function" then
                                    pcall(function() isWin = instanceof(o, "IsoWindow") == true end)
                                end
                                if isDoor or isWin then keep = true break end
                            end
                        end
                    end
                    if keep then break end
                end
            end
        end
        if keep then out[#out + 1] = rec end
    end
    return out
end

function BridgeObjectScan.objectsNear(body, sq, z, radius, scope, snap)
    if sq == nil then return nil end
    local x, y = nil, nil
    pcall(function() x, y = sq:getX(), sq:getY() end)
    if x == nil or y == nil then return nil end
    if snap == nil then snap = BridgeObjectScan.snapshot(body, sq, z, radius, scope) end
    if snap == nil then return nil end

    local best, order, seen = {}, {}, {}
    local function addEntry(name, ox, oy, key, container)
        if name == nil or key == nil or seen[key] then return end
        seen[key] = true
        local dx, dy = ox - x, oy - y
        local d = math.sqrt(dx * dx + dy * dy)
        local dir = dirName(dx, dy)
        local gkey = name .. "|" .. dir
        local rec = best[gkey]
        if rec == nil then
            rec = { name = name, d = d, dir = dir, count = 1, container = container == true }
            best[gkey] = rec
            order[#order + 1] = rec
        else
            rec.count = rec.count + 1
            if d < rec.d then rec.d = d end
            if container then rec.container = true end
        end
    end

    local function add(obj, ox, oy)
        if obj == nil then return end
        local isDoor = false
        if BridgeDoors ~= nil and type(BridgeDoors.isDoor) == "function" then
            pcall(function() isDoor = BridgeDoors.isDoor(obj) == true end)
        end
        local isWin = false
        if type(instanceof) == "function" then
            pcall(function() isWin = instanceof(obj, "IsoWindow") == true end)
        end
        local key = stableKey(obj, isDoor)
        if key == nil then return end
        local name = labelFor(obj)
        if name == nil then return end
        local state = nil
        if isDoor then
            local barricaded, locked, open = false, false, false
            pcall(function() barricaded = obj:isBarricaded() == true end)
            pcall(function() locked = obj:isLocked() == true end)
            pcall(function() open = obj:IsOpen() == true end)
            if barricaded then state = "(B)"
            elseif locked then state = "(L)"
            elseif open then state = "(O)"
            else state = "(U)" end
        elseif isWin then
            local barricaded, open = false, false
            pcall(function() barricaded = obj:isBarricaded() == true end)
            pcall(function() open = obj:IsOpen() == true end)
            if barricaded then state = "(B)"
            elseif open then state = "(O)"
            else state = "(C)" end
        end
        if state ~= nil then name = name .. " " .. state end
        local container = false
        if obj.getContainerCount ~= nil then
            pcall(function() container = (tonumber(obj:getContainerCount()) or 0) > 0 end)
        end
        addEntry(name, ox, oy, key, container)
    end

    local plants = BridgePlants ~= nil and type(BridgePlants.objectHasFlag) == "function" and IsoFlagType ~= nil

    for i = 1, #snap do
        local rec = snap[i]
        if rec.tree ~= nil then add(rec.tree, rec.x, rec.y) end
        local lists = { rec.objects, rec.special, rec.world }
        for li = 1, #lists do
            local list = lists[li]
            if list ~= nil then
                for j = 1, #list do
                    local o = list[j]
                    if o ~= nil then
                        local bush, grass = false, false
                        if plants then
                            pcall(function() bush = BridgePlants.objectHasFlag(o, IsoFlagType.canBeCut) == true end)
                            pcall(function() grass = BridgePlants.objectHasFlag(o, IsoFlagType.canBeRemoved) == true end)
                        end
                        if bush or not grass then add(o, rec.x, rec.y) end
                    end
                end
            end
        end
        if rec.winNorth ~= nil then add(rec.winNorth, rec.x, rec.y) end
        if rec.winSouth ~= nil then add(rec.winSouth, rec.x, rec.y) end
    end

    local byKey = {}
    for i = 1, #snap do
        local rec = snap[i]
        local rz = rec.z or z
        byKey[rec.x .. "," .. rec.y .. "," .. rz] = rec
    end

    local function hasHedge(rec)
        if rec == nil or not plants then return false end
        local lists = { rec.objects, rec.special, rec.world }
        for li = 1, #lists do
            local list = lists[li]
            if list ~= nil then
                for i = 1, #list do
                    local o = list[i]
                    if o ~= nil and BridgePlants.objectHasFlag(o, IsoFlagType.canBeCut) then return true end
                end
            end
        end
        return false
    end

    local function tallHoppable(rec, north)
        if rec == nil or IsoFlagType == nil then return false end
        local lists = { rec.objects, rec.special, rec.world }
        for li = 1, #lists do
            local list = lists[li]
            if list ~= nil then
                for i = 1, #list do
                    local o = list[i]
                    if o ~= nil and o.isTallHoppable ~= nil then
                        local tall = false
                        pcall(function() tall = o:isTallHoppable() == true end)
                        if tall then
                            local props = nil
                            pcall(function() props = o:getProperties() end)
                            if props ~= nil then
                                local n, wf = false, false
                                pcall(function() n = props:has(IsoFlagType.TallHoppableN) end)
                                pcall(function() wf = props:has(IsoFlagType.TallHoppableW) end)
                                if (north and n) or (not north and wf) then return true end
                            end
                        end
                    end
                end
            end
        end
        return false
    end

    local function edgeKey(a, b)
        local ax, ay = a.x, a.y
        local bx, by = b.x, b.y
        if ax > bx or (ax == bx and ay > by) then ax, ay, bx, by = bx, by, ax, ay end
        return "e|" .. ax .. "," .. ay .. "|" .. bx .. "," .. by
    end

    local function checkEdge(a, b)
        if a == nil or b == nil then return end
        local north = (a.x == b.x)
        local owner = nil
        if north then
            owner = (a.y > b.y) and a or b
        else
            owner = (a.x > b.x) and a or b
        end
        local low = false
        pcall(function() low = a.sq:isHoppableTo(b.sq) == true end)
        local tall = tallHoppable(owner, north)
        if not low and not tall then return end
        if hasHedge(a) or hasHedge(b) then return end
        local ox = (a.x + b.x) / 2
        local oy = (a.y + b.y) / 2
        addEntry("Fence", ox, oy, edgeKey(a, b), false)
    end

    for i = 1, #snap do
        local rec = snap[i]
        local rz = rec.z or z
        local n = byKey[rec.x .. "," .. (rec.y - 1) .. "," .. rz]
        local e = byKey[(rec.x + 1) .. "," .. rec.y .. "," .. rz]
        checkEdge(rec, n)
        checkEdge(rec, e)
    end

    table.sort(order, function(a, b) return a.d < b.d end)
    local out = {}
    for i = 1, math.min(S.MAX_OBJECTS, #order) do
        local rec = order[i]
        local name = rec.name
        if rec.count > 1 then name = tostring(rec.count) .. " " .. plural(rec.name) end
        if rec.container then name = name .. " (c)" end
        out[#out + 1] = { name = name, d = rec.d, dir = rec.dir }
    end
    if #out == 0 then return nil end
    return out
end
