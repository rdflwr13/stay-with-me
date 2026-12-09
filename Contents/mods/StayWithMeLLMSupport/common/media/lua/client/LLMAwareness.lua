LLMAwareness = LLMAwareness or {}

LLMAwareness.HEADER =
    "[AWARENESS]\n" ..
    "Facts you know right now. This supersedes all earlier awareness. Use them; never recite numbers, coordinates, or lists. " ..
    "A tile is about one metre."

LLMAwareness.LEGEND = "(c) = container. (L) = locked. (U) = unlocked. (B) = barricaded. (O) = open. (C) = closed. Do not mention anything not listed here."

LLMAwareness.lastBlock = nil
LLMAwareness.lastAt = 0

local MAX_ITEMS = 48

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
            if type(t) == "number" then temp = string.format("%.0f°C", t) end

            local rain = tonumber(c:getRainIntensity()) or 0
            local wind = tonumber(c:getWindIntensity()) or 0
            local fog = tonumber(c:getFogIntensity()) or 0

            local wparts = {}
            if c:isRaining() and rain > 0 then
                if rain > 0.6 then wparts[#wparts + 1] = "heavy rain"
                elseif rain > 0.25 then wparts[#wparts + 1] = "rain"
                else wparts[#wparts + 1] = "light rain" end
            end
            if c:isSnowing() then wparts[#wparts + 1] = "snow" end
            if fog > 0.5 then wparts[#wparts + 1] = "thick fog"
            elseif fog > 0.25 then wparts[#wparts + 1] = "fog" end
            if wind > 0.6 then wparts[#wparts + 1] = "strong wind" end
            if #wparts > 0 then weather = table.concat(wparts, ", ") end
        end
    end)

    local out = string.format("Day %s, %02d:%02d (%s), %s", tostring(day), hour, min, phase, season)
    if temp then out = out .. ", " .. temp end
    if weather then out = out .. ", " .. weather end
    return "TIME\n- " .. out .. "."
end

local function townText(sq)
    if sq == nil or BridgeCallout == nil then return nil end
    local x, y = nil, nil
    pcall(function() x, y = sq:getX(), sq:getY() end)
    if x == nil or y == nil then return nil end
    if type(BridgeCallout.cityAt) == "function" then
        local box = nil
        pcall(function() box = BridgeCallout.cityAt(x, y) end)
        if box ~= nil and box.label ~= nil then return tostring(box.label) end
    end
    if type(BridgeCallout.nearestCity) == "function" then
        local box, d = nil, nil
        pcall(function() box, d = BridgeCallout.nearestCity(x, y) end)
        if box ~= nil then
            local td = tonumber(d) or 0
            local label = tostring(box.label or "a town")
            if td < 400 then return string.format("%s is %s", label, fmtShort(td)) end
            return "far from " .. label
        end
    end
    return nil
end

local function hasWord(text, word)
    local t = string.gsub(text, "_", " ")
    local padded = " " .. t .. " "
    if string.find(padded, " " .. word .. " ", 1, true) ~= nil then return true end
    if string.find(padded, " " .. word .. "s ", 1, true) ~= nil then return true end
    if string.find(padded, " " .. word .. "es ", 1, true) ~= nil then return true end
    return false
end

local function objectCategory(name)
    local n = string.lower(tostring(name or ""))
    if hasWord(n, "door") then return "Doors" end
    if hasWord(n, "window") then return "Windows" end
    if hasWord(n, "lamp") or hasWord(n, "light") or hasWord(n, "streetlight") then
        return "Lights"
    end
    if hasWord(n, "fence") or hasWord(n, "wall") or hasWord(n, "gate")
            or hasWord(n, "barricade") then
        return "Barriers"
    end
    if hasWord(n, "hedge") or hasWord(n, "bush") then
        return "Hedges"
    end
    if hasWord(n, "bin") or hasWord(n, "box") or hasWord(n, "mail")
            or hasWord(n, "dumpster") or hasWord(n, "crate") or hasWord(n, "barrel")
            or string.find(n, "(c)", 1, true) then
        return "Containers"
    end
    if hasWord(n, "tree") or hasWord(n, "holly") or hasWord(n, "plant")
            or hasWord(n, "flower") or hasWord(n, "grass") then
        return "Plants"
    end
    return "Misc"
end

local function placeLine(body, red, loot)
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
        return "PLACE\n- In " .. vname .. (seat and (" seat " .. tostring(seat)) or "")
            .. ", " .. fmtDist(d) .. " from the player."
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

    local loc = {}
    if outside then
        loc[#loc + 1] = "outdoors"
        if d ~= nil and d.terrain ~= nil then
            local terrain = tostring(d.terrain)
            if terrain == "street" then terrain = "a street" end
            loc[#loc + 1] = "on " .. terrain
        end
    elseif room ~= nil then
        local rname = d and d.name or nil
        if rname then
            loc[#loc + 1] = "in the " .. rname
        else
            loc[#loc + 1] = "in an unnamed room"
        end
        if d ~= nil and d.w ~= nil and d.h ~= nil then
            loc[#loc + 1] = tostring(d.w) .. "x" .. tostring(d.h) .. " tiles"
        end
        if d ~= nil and d.area ~= nil then
            loc[#loc + 1] = "(" .. tostring(d.area) .. " tiles)"
        end
        if building then loc[#loc + 1] = "inside a building" end
    else
        loc[#loc + 1] = "sheltered"
    end

    pcall(function()
        if BridgeHome ~= nil and type(BridgeHome.contains) == "function"
                and type(BridgeHome.get) == "function" and BridgeHome.get() ~= nil then
            local x, y, bz = body:getX(), body:getY(), body:getZ()
            loc[#loc + 1] = BridgeHome.contains(x, y, bz) and "at home" or "not home"
        end
    end)

    pcall(function()
        if BridgeCallout ~= nil and type(BridgeCallout.resolvePlace) == "function" then
            local poi = BridgeCallout.resolvePlace(sq)
            if poi ~= nil and poi.name ~= nil then
                loc[#loc + 1] = "near " .. tostring(poi.name)
            end
        end
    end)

    local town = townText(sq)

    if outside ~= true then
        pcall(function()
            local hasPower = sq:hasGridPower() == true
            loc[#loc + 1] = hasPower and "electricity here" or "no electricity here"
        end)
    end

    local bullets = {}
    local locLine = table.concat(loc, ", ")
    if town ~= nil then locLine = town .. ", " .. locLine end
    bullets[#bullets + 1] = locLine .. "."
    local pd = dist(body, red)
    if type(pd) == "number" then
        bullets[#bullets + 1] = string.format("%.0f m from the player.", pd)
    end

    if room ~= nil and not outside and d ~= nil then
        local bits = {}
        if d.tv then bits[#bits + 1] = "TV playing" end
        if d.radio then bits[#bits + 1] = "radio playing" end
        if d.exits ~= nil then bits[#bits + 1] = tostring(d.exits) .. " exits" end
        if #bits > 0 then bullets[#bullets + 1] = "Room: " .. table.concat(bits, "; ") .. "." end
    end

    if d ~= nil then
        local near = {}

        if d.water ~= nil and d.water.kind ~= nil then
            near[#near + 1] = string.format("%s %s", d.water.kind, fmtShort(d.water.d))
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

        if #near > 0 then
            bullets[#bullets + 1] = "Nearby: " .. table.concat(near, "; ") .. "."
        end
    end

    if d ~= nil and d.objects ~= nil and #d.objects > 0 then
        local groups = {}
        for i = 1, #d.objects do
            local o = d.objects[i]
            local cat = objectCategory(o.name)
            if groups[cat] == nil then groups[cat] = {} end
            local where = o.d < 1 and "here" or (fmtShort(o.d) .. " " .. tostring(o.dir))
            groups[cat][#groups[cat] + 1] = tostring(o.name) .. " " .. where
        end
        local lines = {}
        local order = { "Doors", "Windows", "Barriers", "Hedges", "Containers", "Lights", "Plants", "Misc" }
        for i = 1, #order do
            local cat = order[i]
            local list = groups[cat]
            if list ~= nil and #list > 0 then
                lines[#lines + 1] = cat .. ": " .. table.concat(list, "; ") .. "."
            end
        end
        bullets[#bullets + 1] = "Objects:\n  " .. table.concat(lines, "\n  ")
    end

    if loot ~= nil and #loot > 0 then
        local counts, order = {}, {}
        for i = 1, #loot do
            local kind = tostring(loot[i].kind or "object")
            if kind ~= "body" and kind ~= "obj" then
                if counts[kind] == nil then counts[kind] = 0 order[#order + 1] = kind end
                counts[kind] = counts[kind] + 1
            end
        end
        if #order > 0 then
            local labels = { obj = "containers", veh = "vehicle trunks", world = "floor piles" }
            local bits = {}
            for i = 1, #order do
                local k = order[i]
                bits[#bits + 1] = tostring(counts[k]) .. " " .. (labels[k] or k)
            end
            bullets[#bullets + 1] = "Nearby loot: " .. table.concat(bits, ", ") .. "."
        end
    end

    return "PLACE\n" .. LLMAwareness.LEGEND .. "\n- " .. table.concat(bullets, "\n- ")
end

local function playerLine(red)
    if red == nil then return nil end
    local parts = {}

    local hp = nil
    pcall(function() hp = red:getBodyDamage():getOverallBodyHealth() end)
    if type(hp) == "number" then parts[#parts + 1] = "Health: " .. string.format("%.0f%%", hp) end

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
        parts[#parts + 1] = "Hands: empty"
    end

    local aiming = false
    pcall(function() aiming = red:isAiming() == true end)
    if aiming then parts[#parts + 1] = "aiming" end

    local attacking, h2h = false, false
    pcall(function() attacking = red:isAttacking() == true end)
    pcall(function() h2h = red:isDoHandToHandAttack() == true end)
    if h2h then
        parts[#parts + 1] = "melee attacking"
    elseif attacking then
        parts[#parts + 1] = "attacking"
    end

    local asn = nil
    pcall(function() asn = red:getActionStateName() end)
    if asn == "reload" or asn == "reloading" then parts[#parts + 1] = "reloading" end

    if #parts == 0 then return nil end
    return "PLAYER\n- " .. table.concat(parts, ", ") .. "."
end

local function modeText(mode)
    if mode == "follow" then return "following the player" end
    if mode == "rest" then return "resting" end
    if mode == "wait" then return "waiting" end
    if mode == "home" then return "at home" end
    if type(mode) == "string" and mode ~= "" then return tostring(mode) end
    return nil
end

local function actionText(asn)
    if asn == nil or asn == "" or asn == "idle" or asn == "bumped" then return nil end
    if asn == "walktoward" or asn == "pathfind" then return "walking" end
    if asn == "onground" then return "on the ground" end
    if asn == "sitonground" then return "sitting on the ground" end
    return tostring(asn)
end

local function moodText(info)
    if type(info) ~= "string" or info == "" or info == "none" then return nil end
    local tier, why = string.match(info, "^(%S+)%s+(.*)$")
    if tier == nil then return info end
    local label = tier
    if tier == "Close" then label = "very close"
    elseif tier == "Near" then label = "close"
    elseif tier == "Far" then label = "distant" end
    if why == nil or why == "" then return label end
    if why == "ok" then why = "calm" end
    return why .. ", " .. label
end

local function weaponText(body)
    local hand = nil
    pcall(function() hand = body:getPrimaryHandItem() end)
    if hand == nil then return "none" end
    local nm = nil
    pcall(function() nm = hand:getName() end)
    if type(nm) ~= "string" or nm == "" then return nil end
    local bits = { nm }
    pcall(function()
        if BridgeGunfight ~= nil and BridgeGunfight.assignedId ~= nil then
            if BridgeGunfight.drawn == true then bits[#bits + 1] = "drawn" end
            if BridgeGunfight.reloadStage ~= nil then bits[#bits + 1] = "reloading" end
            if type(BridgeGunfight.rounds) == "number" then bits[#bits + 1] = tostring(BridgeGunfight.rounds) .. " rounds" end
        end
    end)
    return table.concat(bits, ", ")
end

local function selfLine(body)
    if body == nil then return nil end
    local bullets = {}

    local activity = {}
    pcall(function()
        local mode = modeText(Bridge.mode)
        if mode then activity[#activity + 1] = mode end
    end)
    pcall(function()
        if BridgeTask ~= nil and BridgeTask.active then
            local k = BridgeTask.kind or "job"
            local ph = BridgeTask.phase
            activity[#activity + 1] = "working: " .. tostring(k) .. (ph and (" (" .. tostring(ph) .. ")") or "")
        end
    end)
    local moved = false
    pcall(function()
        if BridgeMove ~= nil and (BridgeMove.pathing or BridgeMove.moving) then
            activity[#activity + 1] = "walking"
            moved = true
        end
    end)
    local act = nil
    pcall(function() act = body:getActionStateName() end)
    local action = actionText(act)
    if action ~= nil and not (moved and action == "walking") then
        activity[#activity + 1] = action
    end
    pcall(function()
        if Bridge ~= nil and (tonumber(Bridge.stuckCount) or 0) > 0 then
            activity[#activity + 1] = "stuck"
        end
    end)
    if #activity > 0 then
        local text = table.concat(activity, ", ")
        text = text:sub(1, 1):upper() .. text:sub(2)
        bullets[#bullets + 1] = text .. "."
    end

    pcall(function()
        if BridgeMood ~= nil and BridgeMood.info and BridgeMood.info ~= "none" then
            local mood = moodText(BridgeMood.info)
            if mood then bullets[#bullets + 1] = "Mood: " .. mood .. "." end
        end
    end)

    pcall(function()
        if BridgeExercise ~= nil and type(BridgeExercise.fatigue) == "function" then
            local f = BridgeExercise.fatigue()
            if type(f) == "number" and f >= 0.5 then bullets[#bullets + 1] = "Tired." end
        end
    end)

    local weapon = weaponText(body)
    if weapon ~= nil then bullets[#bullets + 1] = "Weapon: " .. weapon .. "." end

    pcall(function()
        if BridgeTorch ~= nil and type(BridgeTorch.darkHere) == "function" then
            local dark, inside, lvl, ext, why = BridgeTorch.darkHere(body)
            if dark == true then
                bullets[#bullets + 1] = "Light: in the dark."
            elseif dark == false and why ~= "daylight" then
                if type(why) == "string" and string.find(why, "foreignLight", 1, true) ~= nil then
                    bullets[#bullets + 1] = "Light: lit by another light."
                elseif why == "vehicleLight" then
                    bullets[#bullets + 1] = "Light: lit by headlights."
                elseif why == "roomLight" then
                    bullets[#bullets + 1] = "Light: room light on."
                else
                    bullets[#bullets + 1] = "Light: lit."
                end
            end
        end
    end)

    pcall(function()
        if BridgeTorch ~= nil and type(BridgeTorch.info) == "string" then
            local info = BridgeTorch.info
            if info == "on" then bullets[#bullets + 1] = "Torch: on."
            elseif info == "empty" then bullets[#bullets + 1] = "Torch: dead."
            elseif info == "reloaded" then bullets[#bullets + 1] = "Torch: reloaded." end
        end
    end)

    if #bullets == 0 then return nil end
    return "YOU\n- " .. table.concat(bullets, "\n- ")
end

local HIDDEN_GEAR = {
    ["Base.F_Muscle"] = true,
    ["Base.SlopFace_Vivian"] = true,
    ["TransmogDE.Hide_Everything"] = true,
}

local function itemVisible(it)
    if it == nil then return false end
    local hidden = false
    pcall(function() hidden = it:isHidden() == true end)
    if hidden then return false end

    if BridgeTransmog ~= nil and type(BridgeTransmog.isDerivedItem) == "function" then
        local derived = false
        pcall(function() derived = BridgeTransmog.isDerivedItem(it) == true end)
        if derived then return false end
    end

    local ft, t = nil, nil
    pcall(function() ft = it:getFullType() end)
    pcall(function() t = it:getType() end)
    if (ft ~= nil and HIDDEN_GEAR[ft]) or (t ~= nil and HIDDEN_GEAR[t]) then return false end

    local cat = nil
    pcall(function() cat = it:getDisplayCategory() end)
    if cat == "Appearance" or cat == "Body" or cat == "Memento" then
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
    local skip = {}
    pcall(function()
        local p = body:getPrimaryHandItem()
        local s = body:getSecondaryHandItem()
        if p ~= nil then skip[p] = true end
        if s ~= nil then skip[s] = true end
    end)
    local list = nil
    pcall(function() list = BridgeInventoryScan.items(body, { excludeWorn = true, skip = skip }) end)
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

    local pack = "Pack: " .. (bits[1] and table.concat(bits, ", ") or "nothing")
    if #order > MAX_ITEMS then pack = pack .. ", and " .. tostring(#order - MAX_ITEMS) .. " more kinds" end
    local load = "Load: " .. tostring(total) .. " items"
    if type(weight) == "number" then load = load .. ", " .. string.format("%.1f", weight) .. " weight" end
    return pack, load
end

local function equippedLine(body)
    if body == nil then return nil end
    local worn = nil
    pcall(function() worn = body:getWornItems() end)
    if worn == nil then return nil end
    local names, seen = {}, {}
    local n = worn:size()
    for i = 0, n - 1 do
        local it = nil
        pcall(function() it = worn:getItemByIndex(i) end)
        if it ~= nil and itemVisible(it) then
            local nm = itemLabel(it)
            if nm and not seen[nm] then seen[nm] = true names[#names + 1] = nm end
        end
    end
    if #names == 0 then return nil end
    return "Worn: " .. table.concat(names, ", ")
end

local function gearSection(body)
    local worn = equippedLine(body)
    local pack, load = inventoryLine(body)
    local bullets = {}
    if worn then bullets[#bullets + 1] = "- " .. worn .. "." end
    if pack then bullets[#bullets + 1] = "- " .. pack .. "." end
    if load then bullets[#bullets + 1] = "- " .. load .. "." end
    if #bullets == 0 then return nil end
    return "YOUR GEAR\n" .. table.concat(bullets, "\n")
end

local function nearbyLoot(body)
    if body == nil or BridgeWorkSelect == nil then return nil end
    if type(BridgeWorkSelect.lootTargets) ~= "function" then return nil end
    local sq = nil
    pcall(function() sq = body:getCurrentSquare() end)
    if sq == nil then return nil end
    local x, y, z = nil, nil, nil
    pcall(function() x, y, z = sq:getX(), sq:getY(), sq:getZ() end)
    if x == nil or y == nil then return nil end
    local list = nil
    pcall(function()
        list = BridgeWorkSelect.lootTargets({ x1 = x - 6, y1 = y - 6, x2 = x + 6, y2 = y + 6, z = math.floor(z or 0) }, 20)
    end)
    return list
end

local function identityLine(red, body)
    local pn = playerName(red)
    return "IDENTITY\n- The player is " .. pn .. ".\n- You are the player's companion."
end

local function combatText()
    local state, target = nil, nil
    pcall(function()
        if BridgeFight ~= nil then
            state = BridgeFight.state
            target = BridgeFight.target
        end
    end)
    if state == "gun" then return "gunfight" end
    if state == "swing" then return "melee attack" end
    if state == "step" or state == "approach" then return "closing on a target" end
    if target ~= nil then return "target engaged" end
    return nil
end

local function threatLine(body, red, deadBodies)
    if body == nil or red == nil then return nil end
    local frame = nil
    pcall(function()
        if BridgeScan ~= nil and type(BridgeScan.frame) == "function" then
            frame = BridgeScan.frame(body, red)
        end
    end)
    if frame == nil then return nil end

    local n20, onHim = 0, 0
    pcall(function() n20 = frame:count(20, "player") end)
    pcall(function() onHim = frame:onPlayer() end)

    local extra = {}
    if onHim > 0 then extra[#extra + 1] = tostring(onHim) .. " on the player" end
    if n20 >= 8 then extra[#extra + 1] = "a horde" end
    local fight = combatText()
    if fight ~= nil then extra[#extra + 1] = fight end
    local dead = tonumber(deadBodies) or 0
    if dead > 0 then extra[#extra + 1] = tostring(dead) .. " dead zombies nearby" end

    local bullet = tostring(n20) .. " zombies within 20 m"
    if #extra > 0 then bullet = bullet .. "; " .. table.concat(extra, ", ") end

    local kills = nil
    pcall(function()
        if BridgeKills ~= nil and type(BridgeKills.count) == "function" then
            kills = BridgeKills.count()
        end
    end)

    local line = "THREATS\n- " .. bullet .. "."
    if type(kills) == "number" then line = line .. "\n- Kills: " .. tostring(kills) .. "." end
    return line
end

local DROP_ORDER = { "self", "gear", "player", "place" }

local function joinBlock(entries, keep)
    local kept = {}
    for i = 1, #entries do
        if keep == nil or keep[i] then kept[#kept + 1] = entries[i].text end
    end
    return LLMAwareness.HEADER .. "\n\n" .. table.concat(kept, "\n\n")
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

    local loot = nearbyLoot(body)
    local deadBodies = 0
    if loot ~= nil then
        for i = 1, #loot do
            if loot[i].kind == "body" then deadBodies = deadBodies + 1 end
        end
    end

    add("identity", identityLine(red, body))
    add("time", timeLine())
    add("place", placeLine(body, red, loot))
    add("player", playerLine(red))
    add("self", selfLine(body))
    add("gear", gearSection(body))
    add("threat", threatLine(body, red, deadBodies))

    if #entries == 0 then return nil end

    local block = joinBlock(entries, nil)
    block = LLMAwareness.fit(block, entries)
    LLMAwareness.lastBlock = block
    LLMAwareness.lastAt = nowMs()
    return block
end
