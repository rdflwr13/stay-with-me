LLMAwareness = LLMAwareness or {}

LLMAwareness.HEADER =
    "[AWARENESS]\n" ..
    "Facts you know right now. Use them; never recite numbers, coordinates, or lists. " ..
    "A tile is about one metre. Do not mention anything not listed here."

LLMAwareness.lastBlock = nil
LLMAwareness.lastAt = 0

local MAX_ITEMS = 12

local function nowMs()
    local f = getTimestampMs
    if type(f) ~= "function" then return 0 end
    local t = f()
    if type(t) == "number" then return t end
    return 0
end

local function playerBody()
    local red, body = nil, nil
    pcall(function() red = getPlayer() end)
    if red == nil then pcall(function() red = getSpecificPlayer(0) end) end
    pcall(function() body = Bridge.body end)
    if body ~= nil then
        local alive = false
        pcall(function() alive = Bridge.alive() == true end)
        if not alive then body = nil end
    end
    return red, body
end

local function playerName(red)
    local n = nil
    pcall(function() n = red:getDisplayName() end)
    if type(n) ~= "string" or n == "" then n = "the player" end
    return n
end

local function dist(a, b)
    if a == nil or b == nil then return nil end
    local dx, dy = 0, 0
    pcall(function() dx, dy = a:getX() - b:getX(), a:getY() - b:getY() end)
    return math.sqrt(dx * dx + dy * dy)
end

local function band(d)
    if type(d) ~= "number" then return nil end
    if d < 2 then return "right beside you" end
    if d < 5 then return "a few steps away" end
    if d < 15 then return "across the yard" end
    if d < 100 then return "down the road" end
    return "far off"
end

local function fmtDist(d)
    if type(d) ~= "number" then return "some distance" end
    local b = band(d)
    if b ~= nil then return string.format("%.0f m (%s)", d, b) end
    return string.format("%.0f m", d)
end

local function fmtShort(d)
    if type(d) ~= "number" then return "nearby" end
    if d < 1 then return "underfoot" end
    return string.format("%.0f m", d)
end

local function timeLine()
    local gt = nil
    pcall(function() gt = getGameTime() end)
    if gt == nil then return nil end

    local day, hour, min = 0, 0, 0
    pcall(function() day = gt:getDay() end)
    pcall(function() hour = gt:getHour() end)
    pcall(function() min = gt:getMinutes() end)

    local phase = "day"
    pcall(function()
        if gt:isNight() then phase = "night" end
    end)
    if phase ~= "night" then
        pcall(function()
            local tod = gt:getTimeOfDay()
            local s = getClimateManager():getSeason()
            local dawn, dusk = s:getDawn(), s:getDusk()
            if tod < dawn + 1 then phase = "dawn"
            elseif tod > dusk - 1 then phase = "dusk" end
        end)
    end

    local season = "summer"
    pcall(function()
        local m = gt:getMonth()
        if m <= 1 or m == 11 then season = "winter"
        elseif m <= 4 then season = "spring"
        elseif m <= 7 then season = "summer"
        else season = "autumn" end
    end)

    local temp, weather = nil, nil
    pcall(function()
        local c = getClimateManager()
        if c ~= nil then
            local t = c:getTemperature()
            if type(t) == "number" then temp = string.format("%.0fC", t) end

            local rain = tonumber(c:getRainIntensity()) or 0
            local wind = tonumber(c:getWindIntensity()) or 0
            local fog = tonumber(c:getFogIntensity()) or 0

            if c:isRaining() and rain > 0 then
                if rain > 0.6 then weather = "heavy rain"
                elseif rain > 0.25 then weather = "rain"
                else weather = "light rain" end
            elseif c:isSnowing() then
                weather = "snow"
            elseif fog > 0.5 then
                weather = "thick fog"
            elseif fog > 0.25 then
                weather = "fog"
            end

            if wind > 0.6 then
                weather = weather and (weather .. ", strong wind") or "strong wind"
            end
        end
    end)

    local parts = {
        "Day " .. tostring(day),
        string.format("%02d:%02d", hour, min),
        phase, season,
    }
    if temp then parts[#parts + 1] = temp end
    if weather then parts[#parts + 1] = weather end
    return table.concat(parts, ", ") .. "."
end

local function placeLine(body, red)
    local sq = nil
    pcall(function() sq = body:getCurrentSquare() end)
    if sq == nil then return nil end

    local z = 0
    pcall(function() z = math.floor(body:getZ()) end)

    local veh = nil
    pcall(function() veh = body:getVehicle() end)
    if veh ~= nil then
        local vname = "a vehicle"
        pcall(function() vname = veh:getScript():getName() end)
        local seat = nil
        pcall(function() seat = BridgeCar.seat end)
        local d = dist(body, red)
        return "You: in " .. vname .. (seat and (" seat " .. tostring(seat)) or "")
            .. ", " .. fmtDist(d) .. " from " .. playerName(red) .. "."
    end

    local outside = false
    pcall(function() outside = sq:isOutside() == true end)

    local room, building = nil, false
    pcall(function() room = sq:getRoom() end)
    pcall(function() building = sq:getBuilding() ~= nil end)

    local d = nil
    if BridgeAreaScan ~= nil and type(BridgeAreaScan.area) == "function" then
        pcall(function() d = BridgeAreaScan.area(body, sq, z, red) end)
    end

    local parts = {}
    if outside then
        parts[#parts + 1] = "outdoors"
        if d ~= nil and d.terrain ~= nil then parts[#parts + 1] = "on " .. tostring(d.terrain) end
    elseif room ~= nil then
        local rname = d and d.name or nil
        if rname then
            parts[#parts + 1] = "in the " .. rname
        else
            parts[#parts + 1] = "in an unnamed room"
        end
        if d ~= nil and d.area ~= nil then
            parts[#parts + 1] = "(" .. tostring(d.area) .. " tiles)"
        end
        if building then parts[#parts + 1] = "inside a building" end
    else
        parts[#parts + 1] = "sheltered"
    end

    pcall(function()
        if BridgeHome ~= nil and type(BridgeHome.contains) == "function" then
            local x, y, bz = body:getX(), body:getY(), body:getZ()
            parts[#parts + 1] = BridgeHome.contains(x, y, bz) and "at home" or "not home"
        end
    end)

    pcall(function()
        if BridgeCallout ~= nil and type(BridgeCallout.resolvePlace) == "function" then
            local poi = BridgeCallout.resolvePlace(sq)
            if poi ~= nil and poi.name ~= nil then
                parts[#parts + 1] = "near " .. tostring(poi.name)
            end
        end
    end)

    if d ~= nil and d.town ~= nil and d.town.label ~= nil then
        local td = tonumber(d.town.d) or 0
        if td < 400 then
            parts[#parts + 1] = string.format("%s is %s", tostring(d.town.label), fmtShort(td))
        else
            parts[#parts + 1] = "far from " .. tostring(d.town.label)
        end
    end

    if outside ~= true then
        pcall(function()
            local hasPower = sq:haveElectricity() == true
            parts[#parts + 1] = hasPower and "electricity here" or "no electricity here"
        end)
    end

    parts[#parts + 1] = fmtDist(dist(body, red)) .. " from " .. playerName(red)

    local line = "You: " .. table.concat(parts, ", ") .. "."

    if room ~= nil and not outside and d ~= nil then
        local bits = {}
        if d.words ~= nil and #d.words > 0 then
            bits[#bits + 1] = table.concat(d.words, ", ")
        end
        if d.tv then bits[#bits + 1] = "TV playing" end
        if d.radio then bits[#bits + 1] = "radio playing" end
        if d.exits ~= nil then bits[#bits + 1] = tostring(d.exits) .. " exits" end
        if #bits > 0 then line = line .. " Room: " .. table.concat(bits, "; ") .. "." end
    end

    if d ~= nil then
        local near = {}

        if d.water ~= nil and d.water.kind ~= nil then
            near[#near + 1] = string.format("%s %s", d.water.kind, fmtShort(d.water.d))
        end

        if d.trees ~= nil and d.trees.count > 0 then
            local t = d.trees.count == 1 and "a tree" or (tostring(d.trees.count) .. " trees")
            if d.trees.near ~= nil and d.trees.near < 3 then t = t .. " close by" end
            near[#near + 1] = t
        end

        if d.plants ~= nil and #d.plants > 0 then
            near[#near + 1] = table.concat(d.plants, " and ")
        end

        if d.vehicles ~= nil then
            for i = 1, #d.vehicles do
                local v = d.vehicles[i]
                local bits = { "Vehicle: " .. tostring(v.name) }
                if v.mine then bits[#bits + 1] = "yours" end
                if v.condition ~= nil then
                    if v.condition >= 90 then bits[#bits + 1] = "good condition"
                    elseif v.condition >= 60 then bits[#bits + 1] = "worn"
                    elseif v.condition >= 30 then bits[#bits + 1] = "damaged"
                    else bits[#bits + 1] = "barely running" end
                end
                if v.drivable == false then bits[#bits + 1] = "engine not working" end
                if v.fuel ~= nil then
                    if v.fuel < 0.05 then bits[#bits + 1] = "out of fuel"
                    elseif v.fuel < 0.25 then bits[#bits + 1] = "low fuel" end
                end
                near[#near + 1] = table.concat(bits, ", ") .. ", " .. fmtShort(v.d)
            end
        end

        if d.animals ~= nil then
            for i = 1, #d.animals do
                near[#near + 1] = string.format("%s %s", d.animals[i].name, fmtShort(d.animals[i].d))
            end
        end

        if #near > 0 then line = line .. " Nearby: " .. table.concat(near, "; ") .. "." end
    end

    return line
end

local function playerLine(red)
    if red == nil then return nil end
    local parts = {}

    local hp = nil
    pcall(function() hp = red:getBodyDamage():getOverallBodyHealth() end)
    if type(hp) == "number" then parts[#parts + 1] = "health " .. string.format("%.0f", hp) end

    local wounds = nil
    pcall(function()
        if BridgeHeal ~= nil and type(BridgeHeal.scan) == "function" then
            local w = BridgeHeal.scan(red)
            if w ~= nil and #w > 0 then wounds = BridgeHeal.describe(w) end
        end
    end)
    if wounds ~= nil and wounds ~= "clean" then parts[#parts + 1] = wounds end

    local stats = nil
    pcall(function() stats = red:getStats() end)
    if stats ~= nil then
        local function stat(name, label, hi)
            local v = nil
            pcall(function() v = stats:get(CharacterStat[name]) end)
            if type(v) == "number" and v >= hi then
                parts[#parts + 1] = label
                return true
            end
            return false
        end
        stat("PANIC", "panicking", 30)
        stat("PAIN", "in pain", 20)
        stat("STRESS", "stressed", 0.4)
        stat("HUNGER", "hungry", 0.4)
        stat("THIRST", "thirsty", 0.4)
        stat("FATIGUE", "tired", 0.5)
        if not stat("WETNESS", "soaked", 60) then
            stat("WETNESS", "damp", 25)
        end
    end

    local running = false
    pcall(function() running = red:isRunning() == true end)
    if running then parts[#parts + 1] = "running" end

    local inCar = false
    pcall(function() inCar = red:getVehicle() ~= nil end)
    if inCar then parts[#parts + 1] = "driving" end

    local hand = nil
    pcall(function() hand = red:getPrimaryHandItem() end)
    if hand ~= nil then
        local nm = nil
        pcall(function() nm = hand:getName() end)
        if nm then parts[#parts + 1] = "holding " .. tostring(nm) end
    else
        parts[#parts + 1] = "empty hands"
    end

    if #parts == 0 then return nil end
    return playerName(red) .. ": " .. table.concat(parts, ", ") .. "."
end

local function selfLine(body)
    if body == nil then return nil end
    local parts = {}

    pcall(function() if Bridge.mode then parts[#parts + 1] = tostring(Bridge.mode) end end)

    pcall(function()
        if BridgeTask ~= nil and BridgeTask.active then
            local k = BridgeTask.kind or "job"
            local ph = BridgeTask.phase
            parts[#parts + 1] = ph and (k .. " " .. tostring(ph)) or tostring(k)
        end
    end)

    local act = nil
    pcall(function() act = body:getActionStateName() end)
    if act ~= nil and act ~= "" then parts[#parts + 1] = tostring(act) end

    pcall(function()
        if BridgeMove ~= nil then
            if BridgeMove.pathing then parts[#parts + 1] = "pathing" end
            if BridgeMove.moving then parts[#parts + 1] = "moving" end
        end
        if Bridge ~= nil and (tonumber(Bridge.stuckCount) or 0) > 0 then
            parts[#parts + 1] = "stuck"
        end
    end)

    local hand = nil
    pcall(function() hand = body:getPrimaryHandItem() end)
    if hand ~= nil then
        local nm = nil
        pcall(function() nm = hand:getName() end)
        if nm then parts[#parts + 1] = "holding " .. tostring(nm) end
    end

    pcall(function()
        if BridgeMood ~= nil and BridgeMood.info and BridgeMood.info ~= "none" then
            parts[#parts + 1] = "mood " .. tostring(BridgeMood.info)
        end
    end)

    pcall(function()
        if BridgeExercise ~= nil and type(BridgeExercise.fatigue) == "function" then
            local f = BridgeExercise.fatigue()
            if type(f) == "number" and f >= 0.5 then parts[#parts + 1] = "tired" end
        end
    end)

    pcall(function()
        if BridgeTorch ~= nil and type(BridgeTorch.darkHere) == "function" then
            local dark, inside, lvl, ext, why = BridgeTorch.darkHere(body)
            if dark == true then
                parts[#parts + 1] = "in the dark"
            elseif dark == false then
                if why == "daylight" then
                    parts[#parts + 1] = "daylight"
                elseif type(why) == "string" and string.find(why, "foreignLight", 1, true) ~= nil then
                    parts[#parts + 1] = "lit by another light"
                elseif why == "vehicleLight" then
                    parts[#parts + 1] = "lit by headlights"
                elseif why == "roomLight" then
                    parts[#parts + 1] = "room light on"
                else
                    parts[#parts + 1] = "lit"
                end
            end
        end
    end)

    pcall(function()
        if BridgeTorch ~= nil and type(BridgeTorch.info) == "string" then
            local info = BridgeTorch.info
            if info == "on" then parts[#parts + 1] = "torch on"
            elseif info == "empty" then parts[#parts + 1] = "torch dead"
            elseif info == "reloaded" then parts[#parts + 1] = "torch reloaded" end
        end
    end)

    if #parts == 0 then return nil end
    return "You: " .. table.concat(parts, ", ") .. "."
end

local function itemVisible(it)
    local hidden = false
    pcall(function() hidden = it:isHidden() == true end)
    if hidden then return false end

    local makeup = nil
    pcall(function() makeup = it:getMakeUpType() end)
    if type(makeup) == "string" and makeup ~= "" then return false end

    local cat = nil
    pcall(function() cat = it:getDisplayCategory() end)
    if cat == "MakeUp" or cat == "Appearance" or cat == "Body" or cat == "Memento" then
        return false
    end

    return true
end

local function itemLabel(it)
    local nm = nil
    pcall(function() nm = it:getName() end)
    if type(nm) ~= "string" or nm == "" then
        pcall(function() nm = it:getDisplayName() end)
    end
    if type(nm) == "string" and nm ~= "" then return nm end

    local t = nil
    pcall(function() t = it:getType() end)
    if type(t) == "string" and t ~= "" then
        local short = string.match(t, "%.([^%.]+)$") or t
        return string.gsub(short, "_", " ")
    end
    return nil
end

local function inventoryLine(body)
    if body == nil then return nil end
    if BridgeInventoryScan == nil or type(BridgeInventoryScan.items) ~= "function" then return nil end

    local counts, names, order = {}, {}, {}
    local total = 0
    local list = nil
    pcall(function() list = BridgeInventoryScan.items(body, { excludeWorn = true }) end)
    if list == nil then return nil end

    for i = 1, #list do
        local it = list[i]
        if it ~= nil and itemVisible(it) then
            local t = nil
            pcall(function() t = it:getType() end)
            if t ~= nil then
                if counts[t] == nil then
                    counts[t] = 0
                    names[t] = itemLabel(it) or t
                    order[#order + 1] = t
                end
                counts[t] = counts[t] + 1
                total = total + 1
            end
        end
    end

    table.sort(order, function(a, b)
        if counts[a] ~= counts[b] then return counts[a] > counts[b] end
        return tostring(names[a]) < tostring(names[b])
    end)

    local bits = {}
    for i = 1, math.min(MAX_ITEMS, #order) do
        local t = order[i]
        bits[#bits + 1] = tostring(counts[t]) .. "x " .. tostring(names[t])
    end

    local weight = nil
    pcall(function() weight = body:getInventory():getContentsWeight() end)

    local line = "Carrying: " .. (bits[1] and table.concat(bits, ", ") or "nothing")
    line = line .. ". " .. tostring(total) .. " items"
    if type(weight) == "number" then line = line .. ", " .. string.format("%.1f", weight) .. " weight" end
    return line .. "."
end

local function threatLine(body, red)
    if body == nil or red == nil then return nil end
    local frame = nil
    pcall(function()
        if BridgeScan ~= nil and type(BridgeScan.frame) == "function" then
            frame = BridgeScan.frame(body, red)
        end
    end)
    if frame == nil then return nil end

    local n8, n20, seen, onHim = 0, 0, 0, 0
    pcall(function() n8 = frame:count(8, "player") end)
    pcall(function() n20 = frame:count(20, "player") end)
    pcall(function() seen = frame:seen(20, "player") end)
    pcall(function() onHim = frame:onPlayer() end)

    local parts = {
        tostring(n8) .. " within 8 m",
        tostring(n20) .. " within 20 m",
        tostring(seen) .. " in " .. playerName(red) .. "'s sight",
    }
    if onHim > 0 then parts[#parts + 1] = tostring(onHim) .. " on " .. playerName(red) end
    if n20 >= 8 then parts[#parts + 1] = "a horde" end

    local fight = nil
    pcall(function()
        if BridgeFight ~= nil and (BridgeFight.state ~= "idle" or BridgeFight.target ~= nil) then
            fight = "fighting"
        end
    end)
    parts[#parts + 1] = fight or "no fight"

    local corpses = 0
    pcall(function()
        local downed = frame:downed()
        if downed ~= nil then corpses = math.min(8, #downed) end
    end)
    if corpses > 0 then parts[#parts + 1] = tostring(corpses) .. " bodies down" end

    local kills = nil
    pcall(function()
        if BridgeKills ~= nil and type(BridgeKills.count) == "function" then
            kills = BridgeKills.count()
        end
    end)

    local line = "Zombies: " .. table.concat(parts, ", ") .. "."
    if type(kills) == "number" then line = line .. " Kills: " .. tostring(kills) .. "." end
    return line
end

local DROP_ORDER = { "inventory", "self", "player", "place" }

local function joinBlock(entries, keep)
    local kept = {}
    for i = 1, #entries do
        if keep == nil or keep[i] then kept[#kept + 1] = entries[i].text end
    end
    return LLMAwareness.HEADER .. "\n" .. table.concat(kept, "\n")
end

function LLMAwareness.fit(block, entries)
    local cap = LLMConfig.awarenessChars()
    if #block <= cap then return block end

    local keep = {}
    for i = 1, #entries do keep[i] = true end

    for d = 1, #DROP_ORDER do
        if #block <= cap then break end
        local key = DROP_ORDER[d]
        local dropped = false
        for i = 1, #entries do
            if keep[i] and entries[i].key == key then
                keep[i] = false
                dropped = true
            end
        end
        if dropped then block = joinBlock(entries, keep) end
    end

    if #block > cap then block = string.sub(block, 1, cap) end
    return block
end

function LLMAwareness.build()
    if LLMConfig.get("awareness") ~= true then return nil end

    local red, body = playerBody()
    if red == nil or body == nil then return nil end

    local entries = {}
    local function add(key, s)
        if type(s) == "string" and s ~= "" then entries[#entries + 1] = { key = key, text = s } end
    end

    add("time", timeLine())
    add("place", placeLine(body, red))
    add("player", playerLine(red))
    add("self", selfLine(body))
    add("inventory", inventoryLine(body))
    add("threat", threatLine(body, red))

    if #entries == 0 then return nil end

    local block = joinBlock(entries, nil)
    block = LLMAwareness.fit(block, entries)
    LLMAwareness.lastBlock = block
    LLMAwareness.lastAt = nowMs()
    return block
end
