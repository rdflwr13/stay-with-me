BridgeObjectScan = BridgeObjectScan or {}
local S = BridgeObjectScan

S.RADIUS = 8
S.MAX_OBJECTS = 20
S.CONTAINER_RADIUS = 4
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

local function singular(name)
    local base, state = string.match(name, "^(.-)%s+(%(%a%))$")
    if base == nil then base, state = name, nil end
    local s = base
    if string.sub(s, -3) == "ves" then
        s = string.sub(s, 1, -4) .. "f"
    elseif string.sub(s, -3) == "ies" then
        s = string.sub(s, 1, -4) .. "y"
    elseif string.sub(s, -2) == "es" then
        s = string.sub(s, 1, -3)
    elseif string.sub(s, -1) == "s" then
        s = string.sub(s, 1, -2)
    end
    if state ~= nil then return s .. " " .. state end
    return s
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

local LABEL_FIX = {
    ["fancy black leather"] = "Sofa",
}

local function propsOf(obj)
    if obj == nil or type(obj.getSprite) ~= "function" then return nil end
    local s = nil
    pcall(function() s = obj:getSprite() end)
    if s == nil or type(s.getProperties) ~= "function" then return nil end
    local props = nil
    pcall(function() props = s:getProperties() end)
    return props
end

local function hasFlag(props, flag)
    if props == nil or flag == nil or type(props.has) ~= "function" then return false end
    local ok, v = pcall(function() return props:has(flag) == true end)
    return ok and v == true
end

local function isClass(obj, class)
    if type(instanceof) ~= "function" then return false end
    local ok, v = pcall(function() return instanceof(obj, class) == true end)
    return ok and v == true
end

local function isLightObject(obj)
    if obj == nil then return false end
    if isClass(obj, "IsoLightSwitch") then return true end
    local light = false
    if type(obj.getLightSource) == "function" then
        pcall(function() light = obj:getLightSource() ~= nil end)
    end
    if light then return true end
    local props = propsOf(obj)
    return hasFlag(props, "lightswitch")
        or hasFlag(props, IsoFlagType and IsoFlagType.HasLightOnSprite)
        or hasFlag(props, IsoFlagType and IsoFlagType.unlit)
end

local function nameOf(obj)
    if obj == nil then return nil end
    local name = nil
    if type(obj.getObjectName) == "function" then
        pcall(function() name = obj:getObjectName() end)
    end
    if type(name) ~= "string" or name == "" or name == "IsoObject" then
        if type(obj.getTileName) == "function" then
            pcall(function() name = obj:getTileName() end)
        end
    end
    if type(name) ~= "string" or name == "" or name == "IsoObject" then
        if type(obj.getSprite) == "function" then
            local s = nil
            pcall(function() s = obj:getSprite() end)
            if s ~= nil and type(s.getName) == "function" then
                pcall(function() name = s:getName() end)
            end
        end
    end
    return name
end

local function classify(obj, name, isDoor, isWin, containerCount, wallBody, wallDecor, water)
    local props = propsOf(obj)
    local tree = isClass(obj, "IsoTree")
    local generator = isClass(obj, "IsoGenerator")
    local fuelPump = false
    local piped = false
    if type(obj.hasProperty) == "function" then
        pcall(function() fuelPump = obj:hasProperty("fuelAmount") == true end)
    end
    if type(obj.getPipedFuelAmount) == "function" then
        pcall(function() piped = (tonumber(obj:getPipedFuelAmount()) or 0) > 0 end)
    end
    if not fuelPump then fuelPump = piped end
    local light = false
    if type(obj.getLightSource) == "function" then
        pcall(function() light = obj:getLightSource() ~= nil end)
    end
    local lightSwitch = isClass(obj, "IsoLightSwitch")
    local moveable = hasFlag(props, "IsMoveAble") or hasFlag(props, IsoFlagType and IsoFlagType.pushable)
    local tableFlag = hasFlag(props, "IsTable") or hasFlag(props, "IsTableTop")
    local bed = hasFlag(props, IsoFlagType and IsoFlagType.bed)
    local tableDir = hasFlag(props, IsoFlagType and IsoFlagType.tableN)
        or hasFlag(props, IsoFlagType and IsoFlagType.tableS)
        or hasFlag(props, IsoFlagType and IsoFlagType.tableE)
        or hasFlag(props, IsoFlagType and IsoFlagType.tableW)
    local shelfDir = hasFlag(props, IsoFlagType and IsoFlagType.shelfN)
        or hasFlag(props, IsoFlagType and IsoFlagType.shelfS)
        or hasFlag(props, IsoFlagType and IsoFlagType.shelfE)
        or hasFlag(props, IsoFlagType and IsoFlagType.shelfW)
    local waterFlag = water == true
        or hasFlag(props, IsoFlagType and IsoFlagType.water)
        or hasFlag(props, IsoFlagType and IsoFlagType.waterPiped)
        or hasFlag(props, "IsWaterCollector")
    local lightFlag = lightSwitch
        or hasFlag(props, "lightswitch")
        or light
        or hasFlag(props, IsoFlagType and IsoFlagType.HasLightOnSprite)
        or hasFlag(props, IsoFlagType and IsoFlagType.unlit)
    local plant = hasFlag(props, IsoFlagType and IsoFlagType.canBeCut)
        or hasFlag(props, IsoFlagType and IsoFlagType.vegitation)
    local n = string.lower(tostring(name or ""))
    local appliance = string.find(n, "fridge", 1, true) ~= nil
        or string.find(n, "refrigerator", 1, true) ~= nil
        or string.find(n, "stove", 1, true) ~= nil
        or string.find(n, "oven", 1, true) ~= nil
        or string.find(n, "microwave", 1, true) ~= nil
        or string.find(n, "washer", 1, true) ~= nil
        or string.find(n, "dryer", 1, true) ~= nil
        or string.find(n, "dishwasher", 1, true) ~= nil
        or string.find(n, "freezer", 1, true) ~= nil
        or string.find(n, "conditioner", 1, true) ~= nil
    if tree then return "Trees" end
    if isDoor then return "Doors" end
    if isWin then return "Windows" end
    if wallBody then return "Walls" end
    if wallDecor then return "WallDecor" end
    if fuelPump and (containerCount == 0 or piped) then return "Fuel" end
    if generator then return "Power" end
    if waterFlag then return "Water" end
    if appliance then return "Appliances" end
    if tableFlag or bed or tableDir or shelfDir then return "Furniture" end
    if lightFlag then return "Lights" end
    if plant then return "Plants" end
    if containerCount > 0 then return "Containers" end
    if moveable then return "Loose objects" end
    return nil
end

local function stateFor(obj, category, containerCount)
    if category == "Power" then
        local on, fuel, maxFuel = false, 0, 0
        if type(obj.isActivated) == "function" then
            pcall(function() on = obj:isActivated() == true end)
        end
        if type(obj.getFuel) == "function" then
            pcall(function() fuel = tonumber(obj:getFuel()) or 0 end)
        end
        if type(obj.getMaxFuel) == "function" then
            pcall(function() maxFuel = tonumber(obj:getMaxFuel()) or 0 end)
        end
        if maxFuel > 0 then return (on and "on" or "off") .. ", fuel " .. fuel .. "/" .. maxFuel end
        return on and "on" or "off"
    end
    if category == "Fuel" then
        local amt = 0
        if type(obj.getPipedFuelAmount) == "function" then
            pcall(function() amt = tonumber(obj:getPipedFuelAmount()) or 0 end)
        end
        if amt > 0 then return "fuel " .. amt end
    end
    if category == "Lights" then
        local on = false
        if type(obj.isActivated) == "function" then
            pcall(function() on = obj:isActivated() == true end)
        end
        return on and "on" or "off"
    end
    if category == "Containers" and (containerCount or 0) > 0 then
        local parts = {}
        if type(obj.getContainerByIndex) == "function" then
            for k = 0, containerCount - 1 do
                local c = nil
                pcall(function() c = obj:getContainerByIndex(k) end)
                if c ~= nil and type(c.getFluidContainer) == "function" then
                    local fc = nil
                    pcall(function() fc = c:getFluidContainer() end)
                    if fc ~= nil then
                        local amount, capacity, fluid = 0, 0, nil
                        if type(fc.getAmount) == "function" then
                            pcall(function() amount = tonumber(fc:getAmount()) or 0 end)
                        end
                        if type(fc.getCapacity) == "function" then
                            pcall(function() capacity = tonumber(fc:getCapacity()) or 0 end)
                        end
                        if type(fc.getFluidType) == "function" then
                            pcall(function() fluid = fc:getFluidType() end)
                        end
                        if capacity > 0 then
                            parts[#parts + 1] = tostring(fluid or "fluid") .. " " .. amount .. "/" .. capacity
                        end
                    end
                end
            end
        end
        if #parts > 0 then return table.concat(parts, ", ") end
    end
    return nil
end

local function labelFor(obj, outside)
    if obj == nil then return nil end
    local fuelPump = false
    local piped = false
    if type(obj.hasProperty) == "function" then
        pcall(function() fuelPump = obj:hasProperty("fuelAmount") == true end)
    end
    if type(obj.getPipedFuelAmount) == "function" then
        pcall(function() piped = (tonumber(obj:getPipedFuelAmount()) or 0) > 0 end)
    end
    if not fuelPump then fuelPump = piped end
    local containerCount = 0
    if type(obj.getContainerCount) == "function" then
        pcall(function() containerCount = tonumber(obj:getContainerCount()) or 0 end)
    end
    if fuelPump and (containerCount == 0 or piped) then return "Gas Pump" end
    local isGenerator = false
    if type(instanceof) == "function" then
        pcall(function() isGenerator = instanceof(obj, "IsoGenerator") == true end)
    end
    if isGenerator then return "Generator" end
    local real = nil
    if BridgeAreaScan ~= nil and type(BridgeAreaScan.wordFor) == "function" then
        pcall(function() real = BridgeAreaScan.wordFor(obj) end)
    end
    if type(real) == "string" then
        real = string.gsub(real, "_", " ")
        real = string.gsub(real, "%s+", " ")
        real = string.gsub(real, "^%s+", "")
        real = string.gsub(real, "%s+$", "")
        real = string.gsub(real, "^(%d+)(%u)", "%1 %2")
        if string.find(string.lower(real), "mirror", 1, true) then return "Mirror" end
        local fix = LABEL_FIX[string.lower(real)]
        if fix ~= nil then return fix end
        if real ~= "" and string.sub(real, 1, 3) ~= "Iso" then return real end
    end
    local isDoor = false
    if BridgeDoors ~= nil and type(BridgeDoors.isDoor) == "function" then
        pcall(function() isDoor = BridgeDoors.isDoor(obj) == true end)
    end
    if isDoor then return "Door" end
    local isWin = false
    if type(instanceof) == "function" then
        pcall(function() isWin = instanceof(obj, "IsoWindow") == true end)
    end
    if isWin then return "Window" end
    local isTree = false
    if type(instanceof) == "function" then
        pcall(function() isTree = instanceof(obj, "IsoTree") == true end)
    end
    if isTree then return "Tree" end
    if isLightObject(obj) then
        return outside and "Streetlight" or "Light"
    end
    return nil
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
        rect = { x1 = x1 - 1, y1 = y1 - 1, x2 = x2, y2 = y2, z = math.floor(tonumber(z) or 0) }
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
            if not keep then
                local lists = { rec.objects, rec.special, rec.world, rec.staticMoving }
                for li = 1, #lists do
                    local list = lists[li]
                    if list ~= nil then
                        for j = 1, #list do
                            local o = list[j]
                            if o ~= nil then
                                local wall = false
                                pcall(function() wall = o:isWall() == true end)
                                local isDoor = false
                                if BridgeDoors ~= nil and type(BridgeDoors.isDoor) == "function" then
                                    pcall(function() isDoor = BridgeDoors.isDoor(o) == true end)
                                end
                                local isWin = false
                                if type(instanceof) == "function" then
                                    pcall(function() isWin = instanceof(o, "IsoWindow") == true end)
                                end
                                if wall or isDoor or isWin then keep = true break end
                            end
                        end
                    end
                    if keep then break end
                end
            end
        else
            local room = nil
            pcall(function() room = rec.sq:getRoom() end)
            keep = room == nil
            if not keep then
                local lists = { rec.objects, rec.special, rec.world, rec.staticMoving }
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
        if keep then
            local roomName = nil
            pcall(function()
                local r = rec.sq:getRoom()
                if r ~= nil then roomName = r:getName() end
                if roomName == nil or roomName == "" then roomName = rec.sq:getRoomIDString() end
            end)
            rec.room = roomName
            out[#out + 1] = rec
        end
    end
    return out
end

function BridgeObjectScan.scanNear(body, sq, z, radius, scope, snap, opts)
    if sq == nil then return nil end
    opts = opts or {}
    local maxObjects = tonumber(opts.max) or S.MAX_OBJECTS
    local maxGroups = tonumber(opts.maxGroups) or 6
    local maxItems = tonumber(opts.maxItems) or 8
    local x, y = nil, nil
    pcall(function() x, y = sq:getX(), sq:getY() end)
    if x == nil or y == nil then return nil end
    if snap == nil then snap = BridgeObjectScan.snapshot(body, sq, z, radius, scope) end
    if snap == nil then return nil end

    local best, order, seen = {}, {}, {}
    local cbest, corder = {}, {}

    local function addObject(name, key, ox, oy, room, container, wallBody, wallDecor, water, fullType, category, state)
        if name == nil or key == nil then return end
        local skey = key .. "|" .. tostring(room or "")
        if seen[skey] then return end
        seen[skey] = true
        local dx, dy = ox - x, oy - y
        local d = math.sqrt(dx * dx + dy * dy)
        local dir = dirName(dx, dy)
        local gkey = name .. "|" .. dir .. "|" .. tostring(room or "") .. "|" .. tostring(category or "") .. "|" .. tostring(state or "")
        local rec = best[gkey]
        if rec == nil then
            rec = { name = name, d = d, dir = dir, count = 1, container = container == true, room = room, wallBody = wallBody == true, wallDecor = wallDecor == true, water = water == true, fullType = fullType, category = category, state = state }
            best[gkey] = rec
            order[#order + 1] = rec
        else
            rec.count = rec.count + 1
            if d < rec.d then rec.d = d end
            if container then rec.container = true end
            if wallBody then rec.wallBody = true end
            if wallDecor then rec.wallDecor = true end
            if water then rec.water = true end
            if rec.fullType == nil then rec.fullType = fullType end
            if rec.category == nil then rec.category = category end
            if rec.state == nil then rec.state = state end
        end
    end

    local function fluidState(c)
        if c == nil or type(c.getFluidContainer) ~= "function" then return nil end
        local fc = nil
        pcall(function() fc = c:getFluidContainer() end)
        if fc == nil then return nil end
        local amount, capacity, fluid = 0, 0, nil
        if type(fc.getAmount) == "function" then
            pcall(function() amount = tonumber(fc:getAmount()) or 0 end)
        end
        if type(fc.getCapacity) == "function" then
            pcall(function() capacity = tonumber(fc:getCapacity()) or 0 end)
        end
        if type(fc.getFluidType) == "function" then
            pcall(function() fluid = fc:getFluidType() end)
        end
        if capacity <= 0 then return nil end
        return tostring(fluid or "fluid") .. " " .. amount .. "/" .. capacity
    end

    local function addContainer(name, ox, oy, room, obj, n)
        local dx, dy = ox - x, oy - y
        local d = math.sqrt(dx * dx + dy * dy)
        if d > S.CONTAINER_RADIUS then return end
        local dir = dirName(dx, dy)
        local gkey = name .. "|" .. dir .. "|" .. tostring(room or "")
        local g = cbest[gkey]
        if g == nil then
            g = { name = name, dir = dir, d = d, count = 0, items = {}, itemMap = {}, room = room }
            cbest[gkey] = g
            corder[#corder + 1] = g
        end
        g.count = g.count + 1
        if d < g.d then g.d = d end
        for k = 0, n - 1 do
            local c = nil
            if type(obj.getContainerByIndex) == "function" then
                pcall(function() c = obj:getContainerByIndex(k) end)
            end
            if c ~= nil then
                local fs = fluidState(c)
                if fs ~= nil then g.state = fs end
                local items = nil
                pcall(function() items = c:getItems() end)
                if items ~= nil then
                    local m = 0
                    pcall(function() m = items:size() end)
                    for i = 0, m - 1 do
                        local it = nil
                        pcall(function() it = items:get(i) end)
                        if it ~= nil then
                            local iname = nil
                            pcall(function() iname = it:getName() end)
                            if type(iname) == "string" and iname ~= "" then
                                local rotten = false
                                pcall(function() rotten = it:IsRotten() == true end)
                                local cnt = 1
                                pcall(function() cnt = tonumber(it:getCount()) or 1 end)
                                local ikey = iname .. (rotten and "|R" or "|F")
                                local rec = g.itemMap[ikey]
                                if rec == nil then
                                    rec = { name = iname, rotten = rotten, count = 0 }
                                    g.itemMap[ikey] = rec
                                    g.items[#g.items + 1] = rec
                                end
                                rec.count = rec.count + cnt
                            end
                        end
                    end
                end
            end
        end
    end

    local fbest, forder = {}, {}
    local function addFloorItem(name, ox, oy, room, surface)
        if name == nil then return end
        local dx, dy = ox - x, oy - y
        local d = math.sqrt(dx * dx + dy * dy)
        local dir = dirName(dx, dy)
        local gkey = name .. "|" .. tostring(room or "") .. "|" .. (surface and "s" or "f")
        local rec = fbest[gkey]
        if rec == nil then
            rec = { name = name, d = d, dir = dir, count = 1, room = room, surface = surface == true }
            fbest[gkey] = rec
            forder[#forder + 1] = rec
        else
            rec.count = rec.count + 1
            if d < rec.d then rec.d = d end
        end
    end

    local function visit(obj, ox, oy, rec)
        if obj == nil then return end
        local floor = false
        pcall(function() floor = obj:isFloor() == true end)
        if floor then return end
        local isWorldItem = false
        if type(instanceof) == "function" then
            pcall(function() isWorldItem = instanceof(obj, "IsoWorldInventoryObject") == true end)
        end
        if isWorldItem then
            local item = nil
            pcall(function() item = obj:getItem() end)
            local itemName = nil
            local fullType = nil
            if item ~= nil then
                pcall(function() itemName = item:getDisplayName() end)
                if type(itemName) ~= "string" or itemName == "" then
                    pcall(function() itemName = item:getName() end)
                end
                pcall(function() fullType = item:getFullType() end)
            end
            if type(itemName) == "string" and itemName ~= "" then
                if opts.los and body ~= nil then
                    local see = false
                    pcall(function() see = body:CanSee(obj) == true end)
                    if not see then return end
                end
                local ft = string.lower(tostring(fullType or ""))
                local isFurniture = string.find(ft, "sofa", 1, true) or string.find(ft, "chair", 1, true)
                    or string.find(ft, "table", 1, true) or string.find(ft, "bed", 1, true)
                    or string.find(ft, "shelf", 1, true) or string.find(ft, "cabinet", 1, true)
                    or string.find(ft, "dresser", 1, true) or string.find(ft, "stool", 1, true)
                    or string.find(ft, "bench", 1, true) or string.find(ft, "wardrobe", 1, true)
                    or string.find(ft, "drawer", 1, true)
                local isAppliance = string.find(ft, "fridge", 1, true) or string.find(ft, "stove", 1, true)
                    or string.find(ft, "oven", 1, true) or string.find(ft, "microwave", 1, true)
                    or string.find(ft, "washer", 1, true) or string.find(ft, "dryer", 1, true)
                local isDecor = string.find(ft, "mirror", 1, true) or string.find(ft, "painting", 1, true)
                    or string.find(ft, "poster", 1, true) or string.find(ft, "clock", 1, true)
                local isPlant = string.find(ft, "plant", 1, true) or string.find(ft, "pansies", 1, true)
                    or string.find(ft, "flower", 1, true)
                local offZ = 0
                pcall(function() offZ = tonumber(obj:getOffZ()) or 0 end)
                local surface = offZ > 0.1
                local category = nil
                if isFurniture then category = "Furniture"
                elseif isAppliance then category = "Appliances"
                elseif isDecor then category = "Decor"
                elseif isPlant then category = "Plants" end
                if category ~= nil then
                    addObject(itemName, "w|" .. tostring(fullType or "") .. "|" .. itemName, ox, oy, rec.room, false, false, false, false, fullType, category, nil)
                else
                    addFloorItem(itemName, ox, oy, rec.room, surface)
                end
            end
            return
        end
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
        local name = labelFor(obj, rec.room == nil)
        if name == nil then return end
        local state = nil
        if isDoor then
            local destroyed, barricaded, locked, open, obstructed, hoppable = false, false, false, false, false, false
            pcall(function() destroyed = obj:isDestroyed() == true end)
            pcall(function() barricaded = obj:isBarricaded() == true end)
            pcall(function()
                if BridgeDoors ~= nil and type(BridgeDoors.isLockedAny) == "function" then
                    locked = BridgeDoors.isLockedAny(obj) == true
                else
                    locked = obj:isLocked() == true
                end
            end)
            pcall(function() open = obj:IsOpen() == true end)
            pcall(function() obstructed = obj:isObstructed() == true end)
            pcall(function() hoppable = obj:isHoppable() == true end)
            if destroyed then state = "(D)"
            elseif barricaded then state = "(B)"
            elseif locked then state = "(L)"
            elseif open then state = "(O)"
            elseif obstructed then state = "(X)"
            elseif hoppable then state = "(H)"
            else state = "(U)" end
        elseif isWin then
            local smashed, barricaded, open, locked, canOpen = false, false, false, false, true
            pcall(function() smashed = obj:isSmashed() == true end)
            pcall(function() barricaded = obj:isBarricaded() == true end)
            pcall(function() open = obj:IsOpen() == true end)
            pcall(function() locked = obj:isLocked() == true end)
            pcall(function() canOpen = obj:canOpen() == true end)
            if smashed then state = "(S)"
            elseif barricaded then state = "(B)"
            elseif open then state = "(O)"
            elseif locked then state = "(L)"
            elseif not canOpen then state = "(F)"
            else state = "(C)" end
        end
        if state ~= nil then name = name .. " " .. state end
        local containerCount = 0
        if obj.getContainerCount ~= nil then
            pcall(function() containerCount = tonumber(obj:getContainerCount()) or 0 end)
        end
        local wallBody = false
        pcall(function() wallBody = obj:isWall() == true end)
        local wallDecor = false
        pcall(function() wallDecor = obj:hasProperty("WallOverlay") == true end)
        local water = false
        pcall(function() water = obj:hasWater() == true end)
        if opts.los and body ~= nil then
            local see = false
            pcall(function() see = body:CanSee(obj) == true end)
            if not see then return end
        end
        local room = rec.room
        local category = classify(obj, name, isDoor, isWin, containerCount, wallBody, wallDecor, water)
        local state = stateFor(obj, category, containerCount)
        if not opts.skipObjects then
            addObject(name, key, ox, oy, room, containerCount > 0, wallBody, wallDecor, water, nil, category, state)
        end
        if containerCount > 0 and not opts.skipContainers then
            addContainer(name, ox, oy, room, obj, containerCount)
        end
    end

    local byKey = {}
    for i = 1, #snap do
        local rec = snap[i]
        local rz = rec.z or z
        byKey[rec.x .. "," .. rec.y .. "," .. rz] = rec
    end

    local plants = BridgePlants ~= nil and type(BridgePlants.objectHasFlag) == "function" and IsoFlagType ~= nil

    local function hasHedge(rec)
        if rec == nil or not plants then return false end
        local lists = { rec.objects, rec.special, rec.world, rec.staticMoving }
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
        local lists = { rec.objects, rec.special, rec.world, rec.staticMoving }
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
        if not opts.skipObjects then
            addObject("Fence", edgeKey(a, b), ox, oy, owner.room, false, false, false, false, nil, "Barriers", nil)
        end
    end

    for i = 1, #snap do
        local rec = snap[i]
        if rec.tree ~= nil then visit(rec.tree, rec.x, rec.y, rec) end
        local lists = { rec.objects, rec.special, rec.world, rec.staticMoving }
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
                        if bush or not grass or isLightObject(o) then visit(o, rec.x, rec.y, rec) end
                    end
                end
            end
        end
        if rec.winNorth ~= nil then visit(rec.winNorth, rec.x, rec.y, rec) end
        if rec.winSouth ~= nil then visit(rec.winSouth, rec.x, rec.y, rec) end
        local rz = rec.z or z
        checkEdge(rec, byKey[rec.x .. "," .. (rec.y - 1) .. "," .. rz])
        checkEdge(rec, byKey[(rec.x + 1) .. "," .. rec.y .. "," .. rz])
    end

    local cell = nil
    pcall(function() cell = getCell() end)
    if cell == nil then pcall(function() cell = sq:getCell() end) end
    if cell ~= nil and type(cell.getLamppostPositions) == "function" then
        local stack = nil
        pcall(function() stack = cell:getLamppostPositions() end)
        if stack ~= nil then
            local radiusSq = radius * radius
            for i = 0, stack:size() - 1 do
                local light = stack:get(i)
                if light ~= nil then
                    local lx, ly = nil, nil
                    pcall(function() lx, ly = light:getX(), light:getY() end)
                    if lx ~= nil and ly ~= nil then
                        local dx, dy = lx - x, ly - y
                        if dx * dx + dy * dy <= radiusSq then
                            local switches = nil
                            pcall(function() switches = light:getSwitches() end)
                            local switch = nil
                            if switches ~= nil and not switches:isEmpty() then
                                pcall(function() switch = switches:get(0) end)
                            end
                            if switch ~= nil and isClass(switch, "IsoLightSwitch") then
                                local props = propsOf(switch)
                                if hasFlag(props, "streetlight") then
                                    local key = stableKey(switch, false)
                                    if key ~= nil then
                                        local room = nil
                                        pcall(function()
                                            local s = switch:getSquare()
                                            if s ~= nil then
                                                local r = s:getRoom()
                                                if r ~= nil then room = r:getName() end
                                            end
                                        end)
                                        local on = false
                                        pcall(function() on = switch:isActivated() == true end)
                                        local state = on and "on" or "off"
                                        if not opts.skipObjects then
                                            addObject("Streetlight", key, lx, ly, room, false, false, false, false, nil, "Lights", state)
                                        end
                                    end
                                end
                            end
                        end
                    end
                end
            end
        end
    end

    local hereGroups = {}
    local kept = {}
    for i = 1, #order do
        local rec = order[i]
        if rec.dir == "here" then
            hereGroups[#hereGroups + 1] = rec
        else
            kept[#kept + 1] = rec
        end
    end
    if #hereGroups > 0 then
        for h = 1, #hereGroups do
            local hg = hereGroups[h]
            local bestRec = nil
            for i = 1, #kept do
                local rec = kept[i]
                if rec.name == hg.name and (bestRec == nil or rec.d < bestRec.d) then
                    bestRec = rec
                end
            end
            if bestRec ~= nil then
                bestRec.count = bestRec.count + hg.count
                if hg.container then bestRec.container = true end
            else
                kept[#kept + 1] = hg
            end
        end
        order = kept
    end

    table.sort(order, function(a, b) return a.d < b.d end)
    local objects = nil
    if maxObjects > 0 then
        objects = {}
        for i = 1, math.min(maxObjects, #order) do
            local rec = order[i]
            local name = rec.name
            if rec.count > 1 then name = tostring(rec.count) .. " " .. plural(rec.name) end
            if rec.container then name = name .. " (c)" end
            objects[#objects + 1] = { name = name, d = rec.d, dir = rec.dir, room = rec.room, wallBody = rec.wallBody, wallDecor = rec.wallDecor, water = rec.water, fullType = rec.fullType, category = rec.category, state = rec.state }
        end
        if #objects == 0 then objects = nil end
    end

    table.sort(corder, function(a, b) return a.d < b.d end)
    local containers = nil
    for i = 1, math.min(maxGroups, #corder) do
        local g = corder[i]
        table.sort(g.items, function(a, b)
            if a.name == b.name then return a.rotten and not b.rotten end
            return a.name < b.name
        end)
        local items = {}
        for j = 1, math.min(maxItems, #g.items) do
            local it = g.items[j]
            items[#items + 1] = { name = it.name, rotten = it.rotten, count = it.count }
        end
        if #items > 0 then
            local name = g.name
            if g.count == 1 then name = singular(g.name) end
            if containers == nil then containers = {} end
            containers[#containers + 1] = { name = name, dir = g.dir, d = g.d, count = g.count, items = items, room = g.room, state = g.state }
        end
    end

    table.sort(forder, function(a, b) return a.d < b.d end)
    local floor = nil
    for i = 1, #forder do
        local rec = forder[i]
        if floor == nil then floor = {} end
        floor[#floor + 1] = { name = rec.name, d = rec.d, dir = rec.dir, count = rec.count, room = rec.room, surface = rec.surface }
    end

    return { objects = objects, containers = containers, floor = floor }
end
