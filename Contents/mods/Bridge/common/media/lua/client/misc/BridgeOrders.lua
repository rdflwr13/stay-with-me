-- Bridge commands for orders that used to exist only in the game menus:
-- weapons and gun rules, taking things back, furniture, windows, fuel, food, closeness.
-- Every command goes through the same functions as the menu entry, so the menu's own checks apply.

BridgeOrders = BridgeOrders or {}
BridgeOrders.PUMP_RADIUS = 12
BridgeOrders.GENERATOR_RADIUS = 12

BridgeOrders.USAGE = {
    bond = "bond <friendship -2..2> [romance -2..2]",
    affection = "affection [list | <id>]",
    weapon = "weapon <Type> | weapon off",
    gun = "gun <Type> | gun off",
    guns = "guns [use on|off] [reserve free|conserve|emergency] [melee on|off] [reload on|off] [mags on|off]",
    unwear = "unwear <Type>",
    takeoff = "takeoff <slot>",
    giveback = "giveback <Type> [count]",
    jobhere = "jobhere <kind>",
    torch = "torch off|auto",
    distance = "distance close|far <tiles>",
    autoclose = "autoclose follow|work off|opened|all",
    seat = "seat <x> <y> [z] [with]",
    bed = "bed <x> <y> [z] [with]",
    getup = "getup",
    smash = "smash <x> <y> [z]",
    eat = "eat [Type]",
    cook = "cook [Type]",
    smoke = "smoke",
    fuel = "fuel",
    generator = "generator",
    store = "store",
}

local function owner()
    local p = nil
    pcall(function() p = BridgeData.owner() end)
    return p
end

local function body()
    if Bridge == nil or Bridge.alive == nil or not Bridge.alive() then return nil end
    return Bridge.body
end

local function usage(cmd)
    return "usage: " .. BridgeOrders.USAGE[cmd]
end

local function matches(item, wanted)
    local ok, yes = pcall(function() return item:getFullType() == wanted or item:getType() == wanted end)
    return ok and yes == true
end

local function herItems(b)
    local list = nil
    if BridgeInventoryScan ~= nil and type(BridgeInventoryScan.items) == "function" then
        pcall(function() list = BridgeInventoryScan.items(b) end)
    end
    if type(list) ~= "table" then return {} end
    return list
end

local function herItem(b, wanted)
    for _, it in ipairs(herItems(b)) do
        if matches(it, wanted) then return it end
    end
    return nil
end

local function playerItem(p, wanted)
    local found = nil
    pcall(function()
        local items = p:getInventory():getItems()
        for i = 0, items:size() - 1 do
            local it = items:get(i)
            if it ~= nil and matches(it, wanted) and not p:isEquipped(it) and not p:isEquippedClothing(it) then
                found = it
                return
            end
        end
    end)
    return found
end

local function squareAt(x, y, z)
    local sq = nil
    pcall(function() sq = getCell():getGridSquare(x, y, z) end)
    return sq
end

local function tile(parts)
    local x, y = tonumber(parts[3]), tonumber(parts[4])
    if x == nil or y == nil then return nil end
    local z = tonumber(parts[5])
    local with = parts[5] == "with" or parts[6] == "with"
    if z == nil then
        z = 0
        pcall(function() z = Bridge.body:getZ() end)
    end
    return math.floor(x), math.floor(y), math.floor(z), with
end

local function objectOn(sq, test)
    local found = nil
    pcall(function()
        local objs = sq:getObjects()
        for i = 0, objs:size() - 1 do
            local o = objs:get(i)
            local yes = false
            if o ~= nil then pcall(function() yes = test(o) == true end) end
            if yes then
                found = o
                return
            end
        end
    end)
    return found
end

local function nearest(radius, test)
    local p = owner()
    if p == nil then return nil end
    local best, bestD, bestSq = nil, nil, nil
    pcall(function()
        local px, py, pz = math.floor(p:getX()), math.floor(p:getY()), math.floor(p:getZ())
        for dx = -radius, radius do
            for dy = -radius, radius do
                local d = dx * dx + dy * dy
                if bestD == nil or d < bestD then
                    local sq = squareAt(px + dx, py + dy, pz)
                    if sq ~= nil then
                        local o = objectOn(sq, test)
                        if o ~= nil then best, bestD, bestSq = o, d, sq end
                    end
                end
            end
        end
    end)
    return best, bestSq
end

local function onOff(v)
    if v == "on" then return true end
    if v == "off" then return false end
    return nil
end


-- Friendship and romance from talking through an agent. Same limits as the built-in chat:
-- two points at most per call, and the daily caps from the sandbox settings.
function BridgeOrders.bond(parts)
    local df = tonumber(parts[3])
    if df == nil then return usage("bond") end
    if BridgeSocial == nil or type(BridgeSocial.llmAward) ~= "function" then return "bond: not loaded" end
    local dr = tonumber(parts[4]) or 0
    if body() == nil and Bridge.parked ~= true then return "bond: no companion" end
    local ok, res = pcall(BridgeSocial.llmAward, df, dr)
    if not ok then return "bond failed: " .. tostring(res) end
    if res ~= true then return "bond: no relationship yet" end
    return "bond ok, " .. tostring(BridgeSocial.relCommand("show"))
end


local function closeness()
    local out = {}
    for _, get in ipairs({ "menuGreetingOptions", "menuAffectionOptions" }) do
        local list = nil
        if BridgeSocial ~= nil and type(BridgeSocial[get]) == "function" then
            pcall(function() list = BridgeSocial[get]() end)
        end
        for _, entry in ipairs(list or {}) do
            if entry.id ~= nil then out[#out + 1] = entry end
        end
    end
    return out
end

function BridgeOrders.affection(parts)
    if body() == nil then return "affection: no body" end
    local list = closeness()
    if #list == 0 then return "affection: not available right now" end
    local id = parts[3]
    if id == nil or id == "list" then
        local out = {}
        for _, e in ipairs(list) do
            local state = "ready"
            if e.locked then state = "locked" elseif e.blocked ~= nil then state = "not now" end
            out[#out + 1] = e.id .. "=" .. state
        end
        return "affection: " .. table.concat(out, ", ")
    end
    for _, e in ipairs(list) do
        if string.lower(e.id) == string.lower(id) then
            if e.locked then return "affection " .. e.id .. ": locked, the relationship is not there yet" end
            if e.blocked ~= nil then return "affection " .. e.id .. ": not now (" .. tostring(e.blocked) .. ")" end
            return "affection " .. e.id .. ": " .. tostring(BridgeSocial.talk(e.id))
        end
    end
    return "affection: no such action, see affection list"
end


local function assign(cmd, parts, mode)
    local b, p = body(), owner()
    if b == nil or p == nil then return cmd .. ": no body" end
    local wanted = parts[3]
    if wanted == nil then return usage(cmd) end
    if wanted == "off" then
        if mode == "gun" then
            return cmd .. " off: " .. tostring(BridgeGunfight ~= nil and BridgeGunfight.unassign(b, "bridge") == true)
        end
        local cur = BridgeWeapon ~= nil and BridgeWeapon.assigned(b) or nil
        if cur == nil then return cmd .. ": nothing assigned" end
        return cmd .. " off: " .. tostring(BridgeWeapon.unassign(b, cur) == true)
    end
    local item = herItem(b, wanted) or playerItem(p, wanted)
    if item == nil then return cmd .. ": no " .. wanted .. " with her or in the player's main inventory" end
    local fits = false
    pcall(function()
        if mode == "gun" then fits = BridgeInventory.isGun(item) == true else fits = BridgeWeapon.isMelee(item) == true end
    end)
    if not fits then return cmd .. ": " .. wanted .. (mode == "gun" and " is not a gun" or " is not a melee weapon") end
    local ok, res = pcall(BridgeInventory.assignOnHer, p, item, mode)
    if not ok then return cmd .. " failed: " .. tostring(res) end
    return cmd .. ": " .. (res == false and "refused " or "assigned ") .. wanted
end

function BridgeOrders.weapon(parts) return assign("weapon", parts, "melee") end
function BridgeOrders.gun(parts) return assign("gun", parts, "gun") end


function BridgeOrders.guns(parts)
    local i, done = 3, {}
    while parts[i] ~= nil do
        local key, value = parts[i], parts[i + 1]
        local flag = onOff(value)
        if key == "use" and flag ~= nil then
            done[#done + 1] = Bridge.setGunUse(flag and "always" or "off")
        elseif key == "reserve" and value ~= nil then
            done[#done + 1] = Bridge.setAmmoReserve(value)
        elseif key == "melee" and flag ~= nil then
            done[#done + 1] = Bridge.setOption("gunMelee", flag)
        elseif key == "reload" and flag ~= nil then
            done[#done + 1] = Bridge.setOption("gunReloadIdle", flag)
        elseif key == "mags" and flag ~= nil then
            done[#done + 1] = Bridge.setOption("gunMagCare", flag)
        else
            return usage("guns")
        end
        i = i + 2
    end
    if #done > 0 then
        pcall(function() BridgeGunfight.clearManualEjectHold() end)
        return "guns: " .. table.concat(done, " ")
    end
    local st = Bridge.store
    local function opt(key) return tostring(BridgeData.optionOf(st, key)) end
    return "guns: use=" .. tostring(st ~= nil and st.gunUse or BridgeData.DEFAULT_GUN_USE)
        .. " reserve=" .. tostring(st ~= nil and st.ammoReserve or BridgeData.DEFAULT_AMMO_RESERVE)
        .. " melee=" .. opt("gunMelee") .. " reload=" .. opt("gunReloadIdle") .. " mags=" .. opt("gunMagCare")
end


function BridgeOrders.unwear(parts)
    local b = body()
    if b == nil then return "unwear: no body" end
    if parts[3] == nil then return usage("unwear") end
    local item = nil
    for _, it in ipairs(herItems(b)) do
        local worn = false
        pcall(function() worn = b:isEquippedClothing(it) == true end)
        if worn and matches(it, parts[3]) then item = it break end
    end
    if item == nil then return "unwear: she is not wearing " .. parts[3] end
    local ok, err = pcall(BridgeInventory.unwear, b, item)
    if not ok then return "unwear failed: " .. tostring(err) end
    return "unwear: " .. parts[3]
end


BridgeOrders.SLOTS = {
    hat = { "HAT", "FULL_HAT", "JACKET_HAT", "JACKET_HAT_BULKY", "SWEATER_HAT" },
    outer = { "JACKET", "JACKET_BULKY", "JACKET_DOWN", "JACKET_SUIT" },
    top = { "SHIRT", "SHORT_SLEEVE_SHIRT", "TSHIRT", "TANK_TOP", "SWEATER", "JERSEY", "TORSO1",
        "FULL_TOP", "TORSO_EXTRA", "TORSO_EXTRA_VEST", "TORSO_EXTRA_VEST_BULLET" },
    legs = { "PANTS", "PANTS_SKINNY", "PANTS_EXTRA", "SHORT_PANTS", "SHORTS_SHORT", "SKIRT", "LONG_SKIRT",
        "LEGS1", "LEGS5", "TORSO1LEGS1" },
    shoes = { "SHOES", "SOCKS" },
    gloves = { "HANDS", "HANDS_LEFT", "HANDS_RIGHT" },
    face = { "EYES", "LEFT_EYE", "RIGHT_EYE", "MASK", "MASK_EYES", "MASK_FULL", "NOSE" },
    neck = { "NECK", "SCARF", "NECKLACE", "NECKLACE_LONG", "GORGET" },
    full = { "FULL_SUIT", "FULL_SUIT_HEAD", "FULL_SUIT_HEAD_SCBA", "FULL_ROBE", "DRESS", "LONG_DRESS",
        "BOILERSUIT", "SCBA", "BODY_COSTUME" },
    all = {},
}

function BridgeOrders.takeoff(parts)
    local slot = parts[3]
    if slot == nil or BridgeOrders.SLOTS[slot] == nil then return usage("takeoff") end
    local b = body()
    if b == nil then return "takeoff: no body" end
    if BridgeInventory == nil or type(BridgeInventory.unwear) ~= "function" then
        return "takeoff: not loaded"
    end
    local snapshot = {}
    pcall(function()
        local worn = b:getWornItems()
        if worn == nil then return end
        for i = 0, worn:size() - 1 do
            local it = worn:getItemByIndex(i)
            if it ~= nil then snapshot[#snapshot + 1] = it end
        end
    end)
    local wanted = nil
    if slot ~= "all" then
        wanted = {}
        local names = BridgeOrders.SLOTS[slot]
        for i = 1, #names do
            local loc = nil
            pcall(function() loc = ItemBodyLocation[names[i]] end)
            if loc ~= nil then wanted[#wanted + 1] = loc end
        end
    end
    local selected = {}
    for i = 1, #snapshot do
        local it = snapshot[i]
        local clothing = false
        pcall(function() clothing = b:isEquippedClothing(it) == true end)
        if clothing then
            local match = slot == "all"
            if not match and wanted ~= nil then
                local loc = nil
                pcall(function() loc = it:getBodyLocation() end)
                if loc ~= nil then
                    for j = 1, #wanted do
                        if loc == wanted[j] then
                            match = true
                            break
                        end
                    end
                end
            end
            if match then selected[#selected + 1] = it end
        end
    end
    if #selected == 0 then
        if Bridge ~= nil and type(Bridge.speak) == "function" then pcall(Bridge.speak, "NothingWorn") end
        return "takeoff " .. tostring(slot) .. ": nothing worn"
    end
    for i = 1, #selected do
        pcall(BridgeInventory.unwear, b, selected[i])
    end
    return "takeoff " .. tostring(slot) .. ": " .. tostring(#selected) .. " removed"
end


function BridgeOrders.jobhere(parts)
    local kind = parts[3]
    if kind == nil or BridgeWorkSelect == nil or type(BridgeWorkSelect.AUTO_KINDS) ~= "table"
            or BridgeWorkSelect.AUTO_KINDS[kind] == nil then
        return usage("jobhere")
    end
    return BridgeWorkSelect.startHere(kind)
end


function BridgeOrders.giveback(parts)
    local b, p = body(), owner()
    if b == nil or p == nil then return "giveback: no body" end
    if parts[3] == nil then return usage("giveback") end
    local limit = math.max(1, math.floor(tonumber(parts[4]) or 1))
    local queued = 0
    for _, it in ipairs(herItems(b)) do
        if queued >= limit then break end
        local busy = false
        pcall(function() busy = b:isEquippedClothing(it) == true or b:getPrimaryHandItem() == it end)
        if not busy and matches(it, parts[3]) then
            local ok = pcall(function()
                ISTimedActionQueue.add(ISInventoryTransferAction:new(p, it, it:getContainer(), p:getInventory()))
            end)
            if ok then queued = queued + 1 end
        end
    end
    if queued == 0 then return "giveback: no free " .. parts[3] .. " with her" end
    return "giveback: queued " .. queued .. " " .. parts[3]
end


function BridgeOrders.torch(parts)
    if parts[3] == nil then return usage("torch") end
    if BridgeData.cleanTorchMode(parts[3]) == nil then return usage("torch") end
    return Bridge.setTorchMode(parts[3])
end

function BridgeOrders.distance(parts)
    if (parts[3] ~= "close" and parts[3] ~= "far") or tonumber(parts[4]) == nil then return usage("distance") end
    return Bridge.setFollowDist(parts[3], tonumber(parts[4]))
end

function BridgeOrders.autoclose(parts)
    if (parts[3] ~= "follow" and parts[3] ~= "work") or BridgeData.cleanDoorMode(parts[4]) == nil then
        return usage("autoclose")
    end
    return Bridge.setDoorMode(parts[3], parts[4])
end


local function furniture(cmd, parts, kind, isIt, info)
    local b = body()
    if b == nil then return cmd .. ": no body" end
    local x, y, z, with = tile(parts)
    if x == nil then return usage(cmd) end
    local sq = squareAt(x, y, z)
    if sq == nil then return cmd .. ": that tile is not loaded" end
    local obj = objectOn(sq, isIt)
    if obj == nil then return cmd .. ": nothing to use there" end
    local taken = false
    pcall(function() taken = BridgeTask.seatTaken({ obj = obj }, b) == true end)
    if taken and not with then return cmd .. ": taken" end
    local target = { obj = obj, x = x, y = y, z = z }
    if with then
        local red = owner()
        local there = false
        pcall(function() there = (kind == "sit" and red:isSittingOnFurniture() or kind == "lay" and red:isOnBed()) == true end)
        local both = nil
        pcall(function() both = info(b, obj) end)
        if both == nil or both.count < (there and 1 or 2) then return cmd .. ": no room for two" end
        target.together = true
        target.waitPlayer = false
        target.playerAfter = not there
    end
    return cmd .. ": " .. tostring(BridgeTask.start(kind, { target }))
end

function BridgeOrders.seat(parts)
    if BridgeTask == nil then return "seat: not loaded" end
    return furniture("seat", parts, "sit", BridgeTask.seatIsSeat, BridgeTask.seatTogetherInfo)
end

function BridgeOrders.bed(parts)
    if BridgeTask == nil then return "bed: not loaded" end
    return furniture("bed", parts, "lay", BridgeTask.layTarget, BridgeTask.bedTogetherInfo)
end

function BridgeOrders.getup()
    if BridgeTask == nil or body() == nil then return "getup: no body" end
    if BridgeTask.active and BridgeTask.kind == "lay" then
        BridgeTask.layStandUp()
        return "getup: from bed"
    end
    if BridgeTask.active and BridgeTask.kind == "sit" then
        BridgeTask.sitStandUp()
        return "getup: from seat"
    end
    return "getup: she is not sitting or lying"
end


function BridgeOrders.smash(parts)
    if body() == nil or BridgeTask == nil then return "smash: no body" end
    local x, y, z = tile(parts)
    if x == nil then return usage("smash") end
    local sq = squareAt(x, y, z)
    if sq == nil then return "smash: that tile is not loaded" end
    local window = objectOn(sq, function(o) return instanceof(o, "IsoWindow") end)
    if window == nil then return "smash: no window there" end
    local target = { obj = window, x = x, y = y, z = z }
    pcall(function() target.north = window:getNorth() == true end)
    if BridgeTask.resolveSmashWindow(target) == nil then return "smash: open, broken or barricaded" end
    return "smash: " .. tostring(BridgeTask.start("smashWindow", { target }))
end


function BridgeOrders.eat(parts)
    local b = body()
    if b == nil or BridgeTask == nil then return "eat: no body" end
    if BridgeTask.active then return "eat: busy" end
    if parts[3] == nil then
        local pick = BridgeTask.eatPick(b)
        if pick == nil then
            Bridge.speak("EatNoFood")
            return "eat: she has nothing to eat"
        end
        return "eat: " .. tostring(BridgeTask.start("eat", { pick }))
    end
    local item = herItem(b, parts[3])
    if item == nil then return "eat: no " .. parts[3] .. " with her" end
    local why = BridgeTask.eatRefusal(item)
    if why ~= nil then
        Bridge.speak(why)
        return "eat: refused (" .. tostring(why) .. ")"
    end
    return "eat: " .. tostring(BridgeTask.start("eat", { { item = item } }))
end

function BridgeOrders.cook(parts)
    local b = body()
    if b == nil or BridgeTask == nil then return "cook: no body" end
    if BridgeTask.COOK_ENABLED ~= 1 then return "cook: disabled" end
    if BridgeTask.active then return "cook: busy" end
    if parts[3] == nil then
        local pick = BridgeTask.cookPick(b)
        if pick == nil then
            Bridge.speak("CookNotFood")
            return "cook: she has nothing to cook"
        end
        return "cook: " .. tostring(BridgeTask.start("cook", { pick }))
    end
    local item = herItem(b, parts[3])
    if item == nil then return "cook: no " .. parts[3] .. " with her" end
    local why = BridgeTask.cookRefusal(item, b)
    if why ~= nil then
        Bridge.speak(why)
        return "cook: refused (" .. tostring(why) .. ")"
    end
    return "cook: " .. tostring(BridgeTask.start("cook", { { item = item } }))
end

function BridgeOrders.smoke()
    local b = body()
    if b == nil or BridgeTask == nil then return "smoke: no body" end
    if BridgeTask.active then return "smoke: busy" end
    local pick = BridgeTask.smokePick(b)
    if pick == nil then
        Bridge.speak("SmokeNoCigarette")
        return "smoke: she has no cigarettes"
    end
    return "smoke: " .. tostring(BridgeTask.start("smoke", { pick }))
end


function BridgeOrders.fuel()
    local b = body()
    if b == nil or BridgeTask == nil or BridgeWash == nil then return "fuel: no body" end
    if BridgeTask.active then return "fuel: busy" end
    local cans = BridgeWash.fillables(b, Fluid.Petrol)
    if cans == nil or #cans == 0 then return "fuel: she has no container to fill" end
    local pump, sq = nearest(BridgeOrders.PUMP_RADIUS, BridgeWash.isFuelSource)
    if pump == nil then return "fuel: no pump within " .. BridgeOrders.PUMP_RADIUS .. " tiles" end
    if not BridgeWash.fuelPower(sq) then return "fuel: the pump has no power" end
    if BridgeWash.fuelUnits(pump) <= 0 then return "fuel: the pump is dry" end
    return "fuel: " .. tostring(BridgeTask.start("fillWater", { { x = sq:getX(), y = sq:getY(), z = sq:getZ() } }, nil,
        { sink = pump, source = BridgeWash.fuelSource(pump), items = cans }))
end

function BridgeOrders.generator()
    local b = body()
    if b == nil or BridgeTask == nil then return "generator: no body" end
    if BridgeTask.active then return "generator: busy" end
    local can = nil
    for _, it in ipairs(herItems(b)) do
        local full = false
        pcall(function()
            local fc = it:getFluidContainer()
            full = fc ~= nil and fc:contains(Fluid.Petrol) == true and fc:getAmount() > 0
        end)
        if full then can = it break end
    end
    if can == nil then return "generator: she carries no petrol" end
    local gen, sq = nearest(BridgeOrders.GENERATOR_RADIUS, function(o) return instanceof(o, "IsoGenerator") end)
    if gen == nil then return "generator: none within " .. BridgeOrders.GENERATOR_RADIUS .. " tiles" end
    local pct = 0
    pcall(function() pct = tonumber(gen:getFuelPercentage()) or 0 end)
    if pct >= 100 then return "generator: already full" end
    return "generator: " .. tostring(BridgeTask.start("refuelGenerator",
        { { x = sq:getX(), y = sq:getY(), z = sq:getZ() } }, nil, { generator = gen, item = can }))
end

function BridgeOrders.store()
    if body() == nil then return "store: no body" end
    if BridgeDeposit == nil or type(BridgeDeposit.startHome) ~= "function" then return "store: not loaded" end
    return "store: " .. tostring(BridgeDeposit.startHome())
end


function BridgeOrders.handles(cmd)
    return BridgeOrders.USAGE[cmd] ~= nil
end

function BridgeOrders.run(cmd, parts)
    local ok, res = pcall(BridgeOrders[cmd], parts)
    if ok then return res end
    return cmd .. " failed: " .. tostring(res)
end
