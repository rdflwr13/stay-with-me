local T = BridgeTask
local U = T.U
local K = T.K
local C = BridgeCooking

T.COOK_ENABLED = 1
T.COOK_REACH = 1.45
T.COOK_REHEAT_HEAT = 1.4
T.COOK_PENDING_TICKS = 20 * K.SECOND
T.COOK_SCAN_RADIUS = 12
T.COOK_XP_COOK = 10
T.COOK_XP_REHEAT = 1
T.COOK_XP_CAN = 3
T.COOK_OPEN_ANIM = "NA_OpenTinCan"
T.COOK_OPEN_TICKS = 80
T.COOK_OPEN_SOUND = "OpenCannedFoodWithCanOpener"
T.COOK_SAY_COOLDOWN = 30 * K.SECOND
T.COOK_WORK_SAY_COOLDOWN = 25 * K.SECOND
T.COOK_WORK_SAY_CHANCE = 30

local REACH = T.COOK_REACH
local RUN_PENDING = T.COOK_PENDING_TICKS
local SCAN_R = T.COOK_SCAN_RADIUS
local REHEAT_HEAT = T.COOK_REHEAT_HEAT

local function cookMP()
    return Bridge ~= nil and Bridge.mp == true
end

function BridgeTask.cookSay(event, cooldown, slot)
    local said = false
    pcall(function()
        said = BridgeMoments ~= nil and type(BridgeMoments.say) == "function"
            and BridgeMoments.say(event, cooldown or T.COOK_SAY_COOLDOWN, true, slot or event) == true
    end)
    return said
end

local function itemFood(it)
    local v = false
    pcall(function() v = it:IsFood() == true end)
    return v
end

local function itemCookable(it)
    local v = false
    pcall(function() v = it:isCookable() == true end)
    return v
end

local function itemCooked(it)
    local v = false
    pcall(function() v = it:isCooked() == true end)
    return v
end

local function itemBurnt(it)
    local v = false
    pcall(function() v = it:isBurnt() == true end)
    return v
end

local function itemRotten(it)
    local v = false
    pcall(function()
        v = BridgeSocial ~= nil and type(BridgeSocial.itemRotten) == "function"
            and BridgeSocial.itemRotten(it) == true
    end)
    return v
end

local function itemFrozen(it)
    local v = false
    pcall(function() v = it:isFrozen() == true end)
    return v
end

local function itemHeat(it)
    local h = 1.0
    pcall(function() h = tonumber(it:getHeat()) or 1.0 end)
    return h
end

local function itemId(it)
    local id = nil
    pcall(function() id = it:getID() end)
    return id
end

local function itemType(it)
    local t = nil
    pcall(function() t = it:getType() end)
    return t
end

local function itemFullType(it)
    local t = nil
    pcall(function() t = it:getFullType() end)
    return t
end

local function itemName(it)
    local n = nil
    pcall(function() n = it:getName() end)
    return tostring(n or "?")
end

local function itemMinutesToCook(it)
    local v = 10
    pcall(function() v = tonumber(it:getMinutesToCook()) or 10 end)
    return v
end

local function invItems(body)
    local list = nil
    if BridgeInventoryScan ~= nil and type(BridgeInventoryScan.items) == "function" then
        pcall(function() list = BridgeInventoryScan.items(body) end)
    end
    if type(list) ~= "table" then list = {} end
    return list
end

local function containerItems(cont)
    local out = {}
    if cont == nil then return out end
    pcall(function()
        local items = cont:getItems()
        if items == nil then return end
        for i = 0, items:size() - 1 do
            local it = items:get(i)
            if it ~= nil then out[#out + 1] = it end
        end
    end)
    return out
end

function BridgeTask.cookFindOpener(body)
    if body == nil then return nil end
    local list = invItems(body)
    for i = 1, #list do
        if C.isOpener(list[i]) then return list[i] end
    end
    return nil
end

function BridgeTask.cookHomeOpener()
    local target = nil
    if BridgeDeposit == nil or type(BridgeDeposit.homeTargets) ~= "function" then return nil end
    local targets = nil
    pcall(function() targets = BridgeDeposit.homeTargets() end)
    if type(targets) ~= "table" then return nil end
    for ti = 1, #targets do
        local t = targets[ti]
        local cont = (t ~= nil) and t.cont or nil
        if cont ~= nil then
            local items = containerItems(cont)
            for i = 1, #items do
                if C.isOpener(items[i]) then
                    return { item = items[i], cont = cont, x = t.x, y = t.y, z = t.z }
                end
            end
        end
    end
    return target
end

function BridgeTask.cookReheat(item)
    if item == nil then return false end
    if not itemFood(item) then return false end
    if itemRotten(item) then return false end
    if itemBurnt(item) then return false end
    if not itemCookable(item) or not itemCooked(item) then return false end
    return itemHeat(item) < REHEAT_HEAT
end

function BridgeTask.cookRefusal(item, body)
    if item == nil then return "CookNotFood" end
    if itemRotten(item) then return "CookRotten" end
    body = body or Bridge.body
    local name = C.canRecipeFor(item)
    if name ~= nil then
        if Bridge ~= nil and Bridge.mp == true and C.canRestricted(name) then return "CookCantOpen" end
        if BridgeTask.cookFindOpener(body) ~= nil then return nil end
        if BridgeTask.cookHomeOpener() ~= nil then return nil end
        return "CookNoCanOpener"
    end
    if not itemFood(item) then return "CookNotFood" end
    if itemBurnt(item) then return "CookBurnt" end
    local cookable = itemCookable(item)
    local cooked = itemCooked(item)
    if cooked and cookable then
        if itemHeat(item) >= REHEAT_HEAT then return "CookNotNeeded" end
        return nil
    end
    if cooked and not cookable then return "CookNotNeeded" end
    if cookable and not cooked then return nil end
    return "CookNotNeeded"
end

function BridgeTask.cookPick(body)
    if body == nil then return nil end
    local list = invItems(body)
    local raw, reheat, can = nil, nil, nil
    for i = 1, #list do
        local it = list[i]
        if it ~= nil and BridgeTask.cookRefusal(it, body) == nil then
            if C.canRecipeFor(it) ~= nil then
                if can == nil then can = { item = it } end
            elseif itemCookable(it) and not itemCooked(it) and not itemBurnt(it) then
                if raw == nil then raw = { item = it } end
            elseif BridgeTask.cookReheat(it) then
                if reheat == nil then reheat = { item = it } end
            end
        end
    end
    if raw ~= nil then return raw end
    if reheat ~= nil then return reheat end
    return can
end

function BridgeTask.cookStarter(body)
    local list = invItems(body)
    for i = 1, #list do
        local it = list[i]
        local ok = false
        pcall(function()
            local t = it:getType()
            ok = (t == "Lighter" or t == "Matches" or it:hasTag(ItemTag.START_FIRE) == true)
                and it:getCurrentUses() > 0
        end)
        if ok then return it end
    end
    return nil
end

function BridgeTask.cookTinder(body, exclude)
    if ISCampingMenu == nil then return nil end
    local list = invItems(body)
    for i = 1, #list do
        local it = list[i]
        if it ~= exclude then
            local ok = false
            pcall(function() ok = ISCampingMenu.isValidTinder(it) == true end)
            if ok then return it end
        end
    end
    return nil
end

function BridgeTask.cookPetrol(body)
    if ISCampingMenu == nil then return nil end
    local list = invItems(body)
    for i = 1, #list do
        local it = list[i]
        local ok = false
        pcall(function() ok = ISCampingMenu.isPetrol(it) == true end)
        if ok then return it end
    end
    return nil
end

function BridgeTask.cookFuelItem(body, exclude)
    if ISCampingMenu == nil then return nil end
    local list = invItems(body)
    for i = 1, #list do
        local it = list[i]
        if it ~= exclude then
            local ok = false
            pcall(function() ok = ISCampingMenu.isValidFuel(it) == true end)
            if ok then return it end
        end
    end
    return nil
end

function BridgeTask.cookPropaneTank(body, exclude)
    local list = invItems(body)
    for i = 1, #list do
        local it = list[i]
        if it ~= exclude and itemType(it) == "PropaneTank" then return it end
    end
    return nil
end

function BridgeTask.cookIgnitionPlan(body, obj)
    if obj == nil then return nil, "CookNoHeat" end
    local lit = false
    pcall(function() lit = obj:isLit() == true end)
    if lit then return { lit = true }, nil end
    local hasFuel = false
    pcall(function() hasFuel = obj:hasFuel() == true end)
    local propane = false
    pcall(function() propane = obj:isPropaneBBQ() == true end)
    local plan = { starter = nil, tinder = nil, petrol = nil, fuelItem = nil, tank = nil,
        tinderFuels = false, propane = propane }
    if not hasFuel then
        if propane then
            local tank = BridgeTask.cookPropaneTank(body, nil)
            if tank == nil then return nil, "CookNoFuel" end
            plan.tank = tank
        else
            local tinder = BridgeTask.cookTinder(body, nil)
            if tinder ~= nil then
                plan.tinder = tinder
                plan.tinderFuels = true
            else
                local fuelItem = BridgeTask.cookFuelItem(body, nil)
                if fuelItem == nil then return nil, "CookNoFuel" end
                plan.fuelItem = fuelItem
            end
        end
    end
    local starter = BridgeTask.cookStarter(body)
    if starter == nil then return nil, "CookNoStarter" end
    plan.starter = starter
    if plan.tinder == nil then plan.tinder = BridgeTask.cookTinder(body, starter) end
    if plan.fuelItem ~= nil and plan.fuelItem == plan.tinder then plan.tinder = nil end
    local petrol = BridgeTask.cookPetrol(body)
    if plan.fuelItem ~= nil and plan.fuelItem == petrol then petrol = nil end
    plan.petrol = petrol
    if plan.tinder == nil and plan.petrol == nil then return nil, "CookNoStarter" end
    return plan, nil
end

local function microHasMetal(cont)
    local items = containerItems(cont)
    for i = 1, #items do
        local metal = false
        pcall(function()
            metal = items[i]:getMetalValue() > 0 or items[i]:hasTag(ItemTag.HAS_METAL) == true
        end)
        if metal then return true end
    end
    return false
end

local function objectKind(o)
    local k = nil
    pcall(function() k = C.objectKind(o) end)
    return k
end

local function evalStoveSource(body, entry, item, hasRegular)
    local obj, kind = entry.obj, entry.kind
    local cont = nil
    pcall(function() cont = obj:getContainer() end)
    if cont == nil then return nil, "CookNoHeat" end
    local powered = false
    pcall(function() powered = cont:isPowered() == true end)
    if not powered then return nil, "CookNoPower" end
    local broken = false
    pcall(function() broken = obj:isBroken() == true end)
    if broken then return nil, "CookNoPower" end
    if kind == "microwave" then
        if microHasMetal(cont) then return nil, "CookNoHeat" end
        local bad = false
        pcall(function() bad = item ~= nil and item:isBadInMicrowave() == true end)
        if bad and hasRegular then return nil, "CookNoHeat" end
    end
    return { obj = obj, x = entry.x, y = entry.y, z = entry.z, kind = kind, key = entry.key }, nil
end

local function evalFlameSource(body, entry)
    local obj, kind = entry.obj, entry.kind
    local lit = false
    pcall(function() lit = obj:isLit() == true end)
    if lit then
        return { obj = obj, x = entry.x, y = entry.y, z = entry.z, kind = kind, key = entry.key }, nil
    end
    local plan, why = BridgeTask.cookIgnitionPlan(body, obj)
    if plan == nil then return nil, why or "CookNoStarter" end
    return { obj = obj, x = entry.x, y = entry.y, z = entry.z, kind = kind, key = entry.key, plan = plan }, nil
end

local function sortByDist(list)
    table.sort(list, function(a, b) return (a.d or 0) < (b.d or 0) end)
end

function BridgeTask.cookSources(body, item)
    local bx, by, bz = nil, nil, nil
    pcall(function() bx, by, bz = body:getX(), body:getY(), body:getZ() end)
    if bx == nil then return {}, "CookNoHeat" end
    local cx, cy, cz = math.floor(bx), math.floor(by), math.floor(bz)
    local bodyB = nil
    pcall(function()
        local sq = getCell():getGridSquare(cx, cy, cz)
        if sq ~= nil then bodyB = sq:getBuilding() end
    end)
    local groups = { stove = {}, microwave = {}, bbq = {}, fireplace = {} }
    for dx = -SCAN_R, SCAN_R do
        for dy = -SCAN_R, SCAN_R do
            if dx * dx + dy * dy <= SCAN_R * SCAN_R then
                local sq = nil
                pcall(function() sq = getCell():getGridSquare(cx + dx, cy + dy, cz) end)
                if sq ~= nil then
                    local sameB = true
                    if bodyB ~= nil then
                        local sb = nil
                        pcall(function() sb = sq:getBuilding() end)
                        sameB = (sb == bodyB)
                    end
                    if sameB then
                        local objs = nil
                        pcall(function() objs = sq:getObjects() end)
                        if objs ~= nil then
                            for i = 0, objs:size() - 1 do
                                local o = nil
                                pcall(function() o = objs:get(i) end)
                                if o ~= nil then
                                    local kind = nil
                                    pcall(function() kind = objectKind(o) end)
                                    if kind ~= nil then
                                        local sx, sy, sz = sq:getX(), sq:getY(), sq:getZ()
                                        groups[kind][#groups[kind] + 1] = {
                                            obj = o, kind = kind, x = sx, y = sy, z = sz,
                                            d = dx * dx + dy * dy,
                                            key = tostring(sx) .. "," .. tostring(sy) .. "," .. tostring(sz) .. ":" .. kind,
                                        }
                                    end
                                end
                            end
                        end
                    end
                end
            end
        end
    end
    for _, g in pairs(groups) do sortByDist(g) end
    local reasons = {}
    local function note(why) if why ~= nil then reasons[why] = true end end
    local best, bestWhy = nil, nil
    local hasRegular = false
    for i = 1, #groups.stove do
        local src, why = evalStoveSource(body, groups.stove[i], item, true)
        if src ~= nil then best = src hasRegular = true break end
        note(why)
    end
    if best == nil then
        for i = 1, #groups.microwave do
            local src, why = evalStoveSource(body, groups.microwave[i], item, hasRegular)
            if src ~= nil then best = src break end
            note(why)
        end
    end
    if best == nil then
        for i = 1, #groups.bbq do
            local src, why = evalFlameSource(body, groups.bbq[i])
            if src ~= nil then best = src break end
            note(why)
        end
    end
    if best == nil then
        for i = 1, #groups.fireplace do
            local src, why = evalFlameSource(body, groups.fireplace[i])
            if src ~= nil then best = src break end
            note(why)
        end
    end
    if reasons.CookNoPower then bestWhy = "CookNoPower"
    elseif reasons.CookNoFuel then bestWhy = "CookNoFuel"
    elseif reasons.CookNoStarter then bestWhy = "CookNoStarter"
    elseif best == nil then bestWhy = "CookNoHeat" end
    local out = {}
    if best ~= nil then out[1] = best end
    return out, bestWhy
end

local function cookFetchTarget(body, item)
    if body == nil or item == nil then return nil end
    if U.ownedByBody(body, item) then return nil end
    local cont = nil
    pcall(function() cont = item:getContainer() end)
    if cont == nil then return nil end
    if BridgeWorkSelect == nil or type(BridgeWorkSelect.lootTargetForContainer) ~= "function" then return nil end
    local target = nil
    pcall(function() target = BridgeWorkSelect.lootTargetForContainer(cont, { item }) end)
    return target
end

local function cookFindOwned(body, id, typ)
    local found = nil
    if id ~= nil then found = C.invItemById(body, id) end
    if found ~= nil then return found end
    local list = invItems(body)
    for i = 1, #list do
        local it = list[i]
        if typ ~= nil and itemFullType(it) == typ then return it end
    end
    return found
end

local function cookRequest(body, action, args)
    local K2 = T.cook
    if K2 == nil then return false end
    K2.seq = (K2.seq or 0) + 1
    local id = K2.seq
    local send = { id = id, action = action, itemId = K2.itemId,
        x = K2.source and K2.source.x or nil, y = K2.source and K2.source.y or nil,
        z = K2.source and K2.source.z or nil }
    if args ~= nil then
        for k, v in pairs(args) do send[k] = v end
    end
    local ok = false
    pcall(function()
        sendClientCommand(BridgeData.owner(), "Bridge", "cook", send)
        ok = true
    end)
    if ok then
        K2.pending = { id = id, action = action, itemId = K2.itemId, at = Bridge.time }
        K2.lastResult = nil
    end
    return ok
end

local function cookPendingWait(C, outcomeKey)
    if C.pending == nil then return false end
    local now = Bridge.time or 0
    if now - (C.pending.at or now) > RUN_PENDING then
        C.pending = nil
        Bridge.speak("CookTimeout")
        return true
    end
    return false
end

local function cookAdvanceToSource(body, C2)
    C2.needOpener = false
    C2.phase = "source"
    return true
end

local function cookAfterOpen(body, C2)
    local item = C2.item
    if item == nil then
        Bridge.speak("CookCantOpen")
        return BridgeTask.finish()
    end
    if itemBurnt(item) then
        Bridge.speak("CookBurnt")
        return BridgeTask.finish()
    end
    if itemCookable(item) and not itemCooked(item) then
        C2.mode = "raw"
        C2.xp = T.COOK_XP_COOK
        return cookAdvanceToSource(body, C2)
    end
    if itemCookable(item) and itemCooked(item) then
        if itemHeat(item) >= REHEAT_HEAT then
            BridgeTask.doneCount = (BridgeTask.doneCount or 0) + 1
            pcall(function() BridgeSkills.add("Cooking", T.COOK_XP_CAN, "cook") end)
            T.cookDoneKey = "CookOpened"
            return BridgeTask.finish()
        end
        C2.mode = "reheat"
        C2.xp = T.COOK_XP_REHEAT
        return cookAdvanceToSource(body, C2)
    end
    BridgeTask.doneCount = (BridgeTask.doneCount or 0) + 1
    pcall(function() BridgeSkills.add("Cooking", T.COOK_XP_CAN, "cook") end)
    T.cookDoneKey = "CookOpened"
    return BridgeTask.finish()
end

local function cookUpdatePrepare(body, C2)
    if C2.want == nil then
        local pick = BridgeTask.cookPick(body)
        if pick ~= nil then C2.want = pick.item end
    end
    local item = C2.item or C2.want
    if item == nil then
        Bridge.speak("CookNotFood")
        return BridgeTask.finish()
    end
    C2.item = item
    C2.itemId = itemId(item)
    local why = BridgeTask.cookRefusal(item, body)
    if why ~= nil then
        Bridge.speak(why)
        return BridgeTask.finish()
    end
    local canName = C.canRecipeFor(item)
    C2.needOpener = canName ~= nil
    C2.canName = canName
    C2.needThaw = itemFrozen(item)
    if C2.needOpener then
        C2.mode = "open"
        C2.xp = T.COOK_XP_COOK
    elseif itemCookable(item) and itemCooked(item) then
        C2.mode = "reheat"
        C2.xp = T.COOK_XP_REHEAT
    else
        C2.mode = "raw"
        C2.xp = T.COOK_XP_COOK
    end
    if C2.appliance ~= nil and C2.needOpener ~= true then
        local obj = C2.appliance
        local kind = nil
        pcall(function() kind = C.objectKind(obj) end)
        local cont = nil
        pcall(function() cont = obj:getContainer() end)
        local inCont = nil
        if cont ~= nil then pcall(function() inCont = cont:getItemById(C2.itemId) end) end
        if kind ~= nil and inCont ~= nil then
            local x, y, z = nil, nil, nil
            pcall(function()
                local sq = obj:getSquare()
                if sq ~= nil then x, y, z = sq:getX(), sq:getY(), sq:getZ() end
            end)
            if x == nil then pcall(function() x, y, z = obj:getX(), obj:getY(), obj:getZ() end) end
            if x ~= nil then
                C2.item = inCont
                C2.source = { obj = obj, x = x, y = y, z = z, kind = kind,
                    key = tostring(x) .. "," .. tostring(y) .. "," .. tostring(z) .. ":" .. kind }
                C2.turnedOn = false
                C2.phase = "walk"
                U.log("cook: resuming item in appliance kind=" .. tostring(kind))
                return true
            end
        end
    end
    if not U.ownedByBody(body, item) then
        local target = cookFetchTarget(body, item)
        if target == nil then
            Bridge.speak(C2.needOpener and "CookNoCanOpener" or "CookNoPath")
            return BridgeTask.finish()
        end
        C2.fetchWhat = "item"
        C2.fetchItem = item
        C2.fetchTarget = target
        C2.fetchTries = 0
        C2.phase = "fetch"
        return true
    end
    if C2.needOpener then
        local opener = BridgeTask.cookFindOpener(body)
        if opener == nil then
            local home = BridgeTask.cookHomeOpener()
            if home == nil then
                Bridge.speak("CookNoCanOpener")
                return BridgeTask.finish()
            end
            local target = nil
            pcall(function() target = BridgeWorkSelect.lootTargetForContainer(home.cont, { home.item }) end)
            if target == nil then
                Bridge.speak("CookNoCanOpener")
                return BridgeTask.finish()
            end
            C2.fetchWhat = "opener"
            C2.fetchItem = home.item
            C2.fetchTarget = target
            C2.fetchTries = 0
            C2.phase = "fetch"
            return true
        end
        C2.opener = opener
        C2.openerItemId = itemId(opener)
        C2.openSince = nil
        C2.phase = "open_anim"
        return true
    end
    C2.phase = "source"
    return true
end

local function cookFetchFail(C2, body, item)
    if C2.fetchWhat == "opener" then
        Bridge.speak("CookNoCanOpener")
    else
        Bridge.speak("CookNoPath")
    end
    return BridgeTask.finish()
end

local function cookUpdateFetch(body, C2)
    local item = C2.fetchItem
    local target = C2.fetchTarget
    if item == nil or target == nil then
        C2.phase = "prepare"
        return true
    end
    if U.ownedByBody(body, item) then
        if C2.fetchWhat == "opener" then
            C2.opener = item
            C2.openerItemId = itemId(item)
        end
        C2.fetchItem, C2.fetchTarget = nil, nil
        C2.phase = "prepare"
        return true
    end
    local present = false
    pcall(function() present = target.cont ~= nil and target.cont:contains(item) end)
    if not present then
        U.log("cook: fetch item gone from source")
        return cookFetchFail(C2, body, item)
    end
    local walk = BridgeTask.walkTo(body, target, BridgeTask.LOOT_RANGE, true)
    if walk == "unreachable" then
        U.log("cook: fetch source unreachable")
        return cookFetchFail(C2, body, item)
    end
    if walk ~= "arrived" then
        BridgeTask.info = "cook: fetching"
        return true
    end
    pcall(function() BridgeMove.stopPath(body) end)
    if BridgeTask.lootPending ~= nil then
        local here = false
        pcall(function() here = target.cont:contains(BridgeTask.lootPending) end)
        if here then
            if (Bridge.time - (BridgeTask.lootPendingAt or Bridge.time)) < BridgeTask.LOOT_TRANSFER_WAIT then
                BridgeTask.info = "cook: taking item"
                return true
            end
            pcall(BridgeTask.lootAbortAct)
        end
        BridgeTask.lootPending, BridgeTask.lootPendingAt = nil, nil
        BridgeTask.lootAct, BridgeTask.lootSrc = nil, nil
    end
    if U.ownedByBody(body, item) then
        C2.fetchItem, C2.fetchTarget = nil, nil
        C2.phase = "prepare"
        return true
    end
    C2.fetchTries = (C2.fetchTries or 0) + 1
    if C2.fetchTries > 2 then
        U.log("cook: fetch take failed")
        return cookFetchFail(C2, body, item)
    end
    local dest = nil
    pcall(function() dest = BridgeInventory.overflowDest(body, BridgeData.owner(), item, nil) end)
    if dest == nil then
        U.log("cook: no room for item")
        return cookFetchFail(C2, body, item)
    end
    if BridgeTask.lootTake(body, target, item, dest) then
        BridgeTask.lootPending = item
        BridgeTask.lootPendingAt = Bridge.time
        BridgeTask.info = "cook: taking item"
        return true
    end
    U.log("cook: fetch take failed")
    return cookFetchFail(C2, body, item)
end

local function cookUpdateOpenAnim(body, C2)
    if C2.openSince == nil then
        C2.openSince = Bridge.time or 0
        pcall(function() body:setVariable("BumpAnimFinished", false) end)
        pcall(function() body:setBumpType(T.COOK_OPEN_ANIM) end)
        pcall(function()
            if BridgeSound ~= nil and type(BridgeSound.sfx) == "function" then
                BridgeSound.sfx(body, T.COOK_OPEN_SOUND)
            end
        end)
        BridgeTask.info = "opening can"
        return true
    end
    pcall(function()
        if tostring(body:getBumpType()) ~= T.COOK_OPEN_ANIM then body:setBumpType(T.COOK_OPEN_ANIM) end
    end)
    local elapsed = ((Bridge.time or 0) - C2.openSince) * U.ffMult()
    if elapsed >= T.COOK_OPEN_TICKS then
        pcall(function()
            if tostring(body:getBumpType()) == T.COOK_OPEN_ANIM then body:setBumpType("") end
        end)
        C2.openSince = nil
        C2.phase = "opener"
        return true
    end
    BridgeTask.info = "opening can"
    return true
end

local function cookUpdateOpener(body, C2)
    local item = C2.item
    if item == nil then
        Bridge.speak("CookNoPath")
        return BridgeTask.finish()
    end
    if C.canRecipeFor(item) == nil then
        C2.needOpener = false
        return cookAfterOpen(body, C2)
    end
    if C2.pending ~= nil then
        if cookPendingWait(C2) then return BridgeTask.finish() end
        return true
    end
    if C2.lastResult ~= nil then
        local res = C2.lastResult
        C2.lastResult = nil
        if not res.ok then
            Bridge.speak(res.why ~= nil and res.why or "CookCantOpen")
            return BridgeTask.finish()
        end
        local nItem = cookFindOwned(body, C2.itemId, C2.resultItemType)
        if nItem ~= nil then
            C2.item = nItem
            C2.itemId = itemId(nItem)
        end
        C2.opened = true
        return cookAfterOpen(body, C2)
    end
    local opener = BridgeTask.cookFindOpener(body)
    if opener == nil then
        Bridge.speak("CookNoCanOpener")
        return BridgeTask.finish()
    end
    C2.opener = opener
    C2.openerItemId = itemId(opener)
    if cookMP() then
        if not cookRequest(body, "openCan", { openerItemId = itemId(opener) }) then
            Bridge.speak("CookCantOpen")
            return BridgeTask.finish()
        end
        return true
    end
    local newItem = C.openCan(body, item, opener)
    if newItem == nil then
        Bridge.speak("CookCantOpen")
        return BridgeTask.finish()
    end
    C2.item = newItem
    C2.itemId = itemId(newItem)
    C2.opened = true
    U.log("cook: opened can -> " .. itemName(newItem) .. " id=" .. tostring(C2.itemId))
    return cookAfterOpen(body, C2)
end

local function cookUpdateSource(body, C2)
    if C2.cands == nil then
        C2.cands, C2.candWhy = BridgeTask.cookSources(body, C2.item)
        C2.candIdx = 0
        C2.tried = {}
    end
    local pick = nil
    for i = (C2.candIdx or 0) + 1, #C2.cands do
        local src = C2.cands[i]
        if C2.tried[src.key] ~= true then
            C2.candIdx = i
            pick = src
            break
        end
    end
    if pick == nil then
        local why = "CookNoPath"
        if (C2.candIdx or 0) == 0 then why = C2.candWhy or "CookNoHeat" end
        Bridge.speak(why)
        return BridgeTask.finish()
    end
    C2.source = pick
    C2.turnedOn = false
    C2.cands = nil
    C2.phase = "walk"
    return true
end

local function cookUpdateWalk(body, C2)
    local src = C2.source
    if src == nil then
        C2.phase = "source"
        return true
    end
    local walk = BridgeTask.walkTo(body, { x = src.x, y = src.y, z = src.z }, REACH, true)
    if walk == "unreachable" then
        if C2.tried ~= nil and src.key ~= nil then C2.tried[src.key] = true end
        C2.source = nil
        C2.phase = "source"
        return true
    end
    if walk ~= "arrived" then
        BridgeTask.info = "cook: walking"
        return true
    end
    pcall(function() BridgeMove.stopPath(body) end)
    pcall(function() body:faceThisObject(src.obj) end)
    C2.phase = "ignite"
    return true
end

local function cookHeatArgs(C2)
    local src = C2.source
    local args = { kind = src.kind }
    if src.kind == "stove" then
        args.maxTemp = 200
    elseif src.kind == "microwave" then
        args.maxTemp = 100
        args.timer = 3600
    elseif src.plan ~= nil then
        local p = src.plan
        args.starterId = p.starter ~= nil and itemId(p.starter) or nil
        args.tinderId = p.tinder ~= nil and itemId(p.tinder) or nil
        args.petrolId = p.petrol ~= nil and itemId(p.petrol) or nil
        args.fuelItemId = p.fuelItem ~= nil and itemId(p.fuelItem) or nil
        args.tankId = p.tank ~= nil and itemId(p.tank) or nil
        args.tinderFuels = p.tinderFuels == true
    end
    return args
end

local function cookUpdateIgnite(body, C2)
    local src = C2.source
    if src == nil or src.obj == nil then return BridgeTask.finish() end
    local obj, kind = src.obj, src.kind
    if C2.pending ~= nil then
        if cookPendingWait(C2) then return BridgeTask.finish() end
        return true
    end
    if C2.lastResult ~= nil then
        local res = C2.lastResult
        C2.lastResult = nil
        if not res.ok then
            Bridge.speak(res.why ~= nil and res.why or "CookNoStarter")
            return BridgeTask.finish()
        end
        C2.turnedOn = true
        C2.phase = "place"
        return true
    end
    local on = false
    if kind == "stove" or kind == "microwave" then
        pcall(function() on = obj:Activated() == true end)
    else
        pcall(function() on = obj:isLit() == true end)
    end
    if on then
        C2.turnedOn = true
        C2.phase = "place"
        return true
    end
    if cookMP() then
        if not cookRequest(body, "heat", cookHeatArgs(C2)) then
            Bridge.speak("CookNoHeat")
            return BridgeTask.finish()
        end
        return true
    end
    local ok, why = C.applyHeat(body, obj, kind, src.plan or {})
    if not ok then
        Bridge.speak(why or "CookNoStarter")
        return BridgeTask.finish()
    end
    C2.turnedOn = true
    C2.phase = "place"
    return true
end

local function cookSnapshotContainer(C2, cont)
    C2.containerIds = {}
    pcall(function()
        local items = cont:getItems()
        for i = 0, items:size() - 1 do
            local it = items:get(i)
            if it ~= nil then C2.containerIds[it:getID()] = true end
        end
    end)
end

local function cookUpdatePlace(body, C2)
    local src = C2.source
    if src == nil or src.obj == nil then return BridgeTask.finish() end
    local obj = src.obj
    local cont = nil
    pcall(function() cont = obj:getContainer() end)
    if cont == nil then
        Bridge.speak("CookNoHeat")
        return BridgeTask.finish()
    end
    local item = C2.item
    if item == nil then return BridgeTask.finish() end
    if C2.pending ~= nil then
        if cookPendingWait(C2) then return BridgeTask.finish() end
        return true
    end
    if C2.lastResult ~= nil then
        local res = C2.lastResult
        C2.lastResult = nil
        if not res.ok then
            Bridge.speak(res.why ~= nil and res.why or "CookNoPath")
            return BridgeTask.finish()
        end
        C2.placedAt = Bridge.time
        C2.phase = "cook"
        return true
    end
    local inCont = nil
    pcall(function() inCont = cont:getItemById(C2.itemId) end)
    if inCont ~= nil then
        C2.item = inCont
        C2.placedAt = Bridge.time
        C2.phase = "cook"
        return true
    end
    if not U.ownedByBody(body, item) then
        local alt = cookFindOwned(body, C2.itemId, nil)
        if alt == nil then
            Bridge.speak("CookNoPath")
            return BridgeTask.finish()
        end
        C2.item = alt
        item = alt
    end
    cookSnapshotContainer(C2, cont)
    pcall(function() body:faceThisObject(obj) end)
    if cookMP() then
        if not cookRequest(body, "place", {}) then
            Bridge.speak("CookNoPath")
            return BridgeTask.finish()
        end
        return true
    end
    if not C.placeItem(body, obj, item) then
        Bridge.speak("CookNoPath")
        return BridgeTask.finish()
    end
    C2.placedAt = Bridge.time
    C2.phase = "cook"
    C2.deadline = nil
    return true
end

local function cookFindReplacement(C2, cont)
    local snapshot = C2.containerIds or {}
    local found = nil
    pcall(function()
        local items = cont:getItems()
        for i = 0, items:size() - 1 do
            local it = items:get(i)
            if it ~= nil and snapshot[it:getID()] ~= true then found = it break end
        end
    end)
    return found
end

local function cookDeadline(N2, item, mode)
    if N2.deadline ~= nil then return N2.deadline end
    local mins = 10
    if mode == "raw" then mins = itemMinutesToCook(item) end
    mins = math.max(60, (tonumber(mins) or 10) * 2 + 5)
    N2.deadline = (Bridge.time or 0) + mins * K.MINUTE * U.ffMult()
    return N2.deadline
end

local function cookUpdateCook(body, C2)
    local src = C2.source
    if src == nil or src.obj == nil then return BridgeTask.finish() end
    local obj = src.obj
    local cont = nil
    pcall(function() cont = obj:getContainer() end)
    if cont == nil then return BridgeTask.finish() end
    pcall(function() body:faceThisObject(obj) end)
    local item = nil
    pcall(function() item = cont:getItemById(C2.itemId) end)
    if item == nil then
        local nItem = cookFindReplacement(C2, cont)
        if nItem ~= nil then
            U.log("cook: replaceOnCooked id " .. tostring(C2.itemId) .. " -> " .. tostring(itemId(nItem)) .. " " .. itemName(nItem))
            C2.item = nItem
            C2.itemId = itemId(nItem)
            C2.replaced = true
            C2.outcome = (C2.mode == "reheat") and "reheat" or "raw"
            C2.phase = "take"
            return true
        end
        U.log("cook: item missing from appliance id=" .. tostring(C2.itemId))
        return BridgeTask.finish()
    end
    C2.item = item
    if C2.replaced then
        C2.outcome = (C2.mode == "reheat") and "reheat" or "raw"
        C2.phase = "take"
        return true
    end
    if itemBurnt(item) then
        C2.outcome = "burnt"
        C2.phase = "take"
        return true
    end
    if itemFrozen(item) then
        if C2.thawLogged ~= true then
            C2.thawLogged = true
            C2.sawFrozen = true
            U.log("cook: waiting for thaw")
            T.cookSay("EvThawing", 30 * K.SECOND, "CookThaw")
        end
    elseif C2.sawFrozen == true and C2.thawed ~= true then
        C2.thawed = true
        U.log("cook: thawed")
    end
    local sayNow = Bridge.time or 0
    if C2.heatSaid ~= true then
        C2.heatSaid = true
        T.cookSay("EvCooking", T.COOK_SAY_COOLDOWN, "CookHeat")
    end
    if (sayNow - (C2.workSayCheck or 0)) >= K.SECOND then
        C2.workSayCheck = sayNow
        if (sayNow - (C2.workSayAt or -99999)) >= T.COOK_WORK_SAY_COOLDOWN
                and ZombRand(100) < T.COOK_WORK_SAY_CHANCE then
            if T.cookSay("EvCookingWork", T.COOK_WORK_SAY_COOLDOWN, "CookWork") then
                C2.workSayAt = sayNow
            end
        end
    end
    if C2.turnedOn and (src.kind == "stove" or src.kind == "microwave") then
        local on = true
        pcall(function() on = obj:Activated() == true end)
        if not on then
            Bridge.speak("CookNoPower")
            return BridgeTask.finish()
        end
    end
    local now = Bridge.time or 0
    local deadline = cookDeadline(C2, item, C2.mode)
    if now > deadline then
        C2.outcome = "timeout"
        C2.phase = "take"
        return true
    end
    if C2.mode == "reheat" then
        if itemCooked(item) and not itemBurnt(item) and itemHeat(item) >= REHEAT_HEAT then
            C2.outcome = "reheat"
            C2.phase = "take"
            return true
        end
    else
        if itemCooked(item) then
            C2.outcome = "raw"
            C2.phase = "take"
            return true
        end
    end
    BridgeTask.info = "cooking"
    return true
end

local function cookUpdateTake(body, C2)
    local src = C2.source
    if src == nil or src.obj == nil then return BridgeTask.finish() end
    local obj = src.obj
    local cont = nil
    pcall(function() cont = obj:getContainer() end)
    local now = Bridge.time or 0
    if C2.pending ~= nil then
        if now - (C2.pending.at or now) > RUN_PENDING then
            C2.pending = nil
            Bridge.speak("CookTimeout")
            return BridgeTask.finish()
        end
        return true
    end
    if C2.lastResult ~= nil then
        local res = C2.lastResult
        C2.lastResult = nil
        if res.action == "off" then
            C2.offDone = true
        elseif res.action == "take" then
            if not res.ok then
                Bridge.speak(res.why ~= nil and res.why or "CookNoPath")
                return BridgeTask.finish()
            end
            C2.takenOk = true
        elseif not res.ok then
            Bridge.speak(res.why ~= nil and res.why or "CookNoPath")
            return BridgeTask.finish()
        end
    end
    if C2.turnedOn and C2.offDone ~= true then
        local off = true
        if src.kind == "stove" or src.kind == "microwave" then
            pcall(function() off = obj:Activated() == false end)
        else
            pcall(function() off = obj:isLit() == false end)
        end
        if not off then
            if cookMP() then
                if not cookRequest(body, "off", {}) then
                    Bridge.speak("CookTimeout")
                    return BridgeTask.finish()
                end
                return true
            end
            C.turnOff(obj, src.kind)
        end
        C2.turnedOn = false
        C2.offDone = true
    end
    local item = nil
    if cont ~= nil then pcall(function() item = cont:getItemById(C2.itemId) end) end
    if item == nil and C2.item ~= nil and U.ownedByBody(body, C2.item) then item = C2.item end
    if item == nil then item = cookFindOwned(body, C2.itemId, nil) end
    if item == nil then
        Bridge.speak("CookNoPath")
        return BridgeTask.finish()
    end
    if not U.ownedByBody(body, item) then
        if cookMP() and C2.takenOk ~= true then
            if not cookRequest(body, "take", {}) then
                Bridge.speak("CookNoPath")
                return BridgeTask.finish()
            end
            return true
        end
        if not C.takeItem(body, obj, item) then
            Bridge.speak("CookNoPath")
            return BridgeTask.finish()
        end
        item = cookFindOwned(body, C2.itemId, nil) or item
        C2.item = item
    end
    local outcome = C2.outcome
    if outcome == "burnt" then
        Bridge.speak("CookBurnt")
        return BridgeTask.finish()
    end
    if outcome == "timeout" then
        Bridge.speak("CookTimeout")
        return BridgeTask.finish()
    end
    local xp = C2.xp or T.COOK_XP_COOK
    if outcome == "reheat" then xp = T.COOK_XP_REHEAT end
    BridgeTask.doneCount = (BridgeTask.doneCount or 0) + 1
    pcall(function() BridgeSkills.add("Cooking", xp, "cook") end)
    return BridgeTask.finish()
end

local function cookLeave(body)
    local C2 = T.cook
    if C2 == nil then return end
    if body ~= nil then
        pcall(function()
            if tostring(body:getBumpType()) == T.COOK_OPEN_ANIM then body:setBumpType("") end
        end)
        pcall(function() body:getEmitter():stopSoundByName(T.COOK_OPEN_SOUND) end)
    end
    local src = C2.source
    local obj = src and src.obj or nil
    if C2.turnedOn and obj ~= nil then
        if cookMP() then
            pcall(function()
                sendClientCommand(BridgeData.owner(), "Bridge", "cook",
                    { id = 0, action = "off", x = src.x, y = src.y, z = src.z, itemId = C2.itemId })
            end)
        else
            pcall(function() C.turnOff(obj, src.kind) end)
        end
        C2.turnedOn = false
    end
    if body ~= nil and obj ~= nil and C2.itemId ~= nil then
        local cont = nil
        pcall(function() cont = obj:getContainer() end)
        local it = nil
        if cont ~= nil then pcall(function() it = cont:getItemById(C2.itemId) end) end
        if it ~= nil then
            if cookMP() then
                pcall(function()
                    sendClientCommand(BridgeData.owner(), "Bridge", "cook",
                        { id = 0, action = "take", x = src.x, y = src.y, z = src.z, itemId = C2.itemId })
                end)
            else
                pcall(function() C.takeItem(body, obj, it) end)
            end
        end
    end
    if BridgeTask.lootPending ~= nil then
        pcall(BridgeTask.lootAbortAct)
        BridgeTask.lootPending, BridgeTask.lootPendingAt = nil, nil
        BridgeTask.lootAct, BridgeTask.lootSrc = nil, nil
    end
    T.cook = nil
end

local function cookKindsUpdate(body)
    if BridgeMove ~= nil then BridgeMove.forcedWalk = "Walk" end
    if T.COOK_ENABLED ~= 1 then return BridgeTask.finish() end
    local C2 = T.cook
    if C2 == nil or body == nil then return BridgeTask.finish() end
    local phase = C2.phase or "prepare"
    C2.phase = phase
    if phase == "prepare" then return cookUpdatePrepare(body, C2) end
    if phase == "fetch" then return cookUpdateFetch(body, C2) end
    if phase == "open_anim" then return cookUpdateOpenAnim(body, C2) end
    if phase == "opener" then return cookUpdateOpener(body, C2) end
    if phase == "source" then return cookUpdateSource(body, C2) end
    if phase == "walk" then return cookUpdateWalk(body, C2) end
    if phase == "ignite" then return cookUpdateIgnite(body, C2) end
    if phase == "place" then return cookUpdatePlace(body, C2) end
    if phase == "cook" then return cookUpdateCook(body, C2) end
    if phase == "take" then return cookUpdateTake(body, C2) end
    return BridgeTask.finish()
end

BridgeTask.kinds.cook = {
    unavailableSpeech = "CookNotFood",
    available = function(body, scope, opts)
        if T.COOK_ENABLED ~= 1 then return false end
        if opts ~= nil and opts.item ~= nil then
            return BridgeTask.cookRefusal(opts.item, body) == nil
        end
        return BridgeTask.cookPick(body) ~= nil
    end,
    missing = function(body)
        if BridgeTask.cookPick(body) == nil then return "cookItem" end
        return nil
    end,
    update = function(body) return cookKindsUpdate(body) end,
    leave = function(body) cookLeave(body) end,
}

function BridgeTask.cookResult(args)
    local C2 = T.cook
    if C2 == nil or args == nil then return end
    local pending = C2.pending
    if pending == nil then return end
    if tostring(args.id) ~= tostring(pending.id) then return end
    C2.pending = nil
    C2.lastResult = {
        ok = args.ok == true,
        why = args.why,
        itemId = args.itemId,
        itemType = args.itemType,
        action = pending.action,
    }
    if args.ok == true then
        if args.itemId ~= nil then C2.itemId = args.itemId end
        if args.itemType ~= nil then C2.resultItemType = args.itemType end
        if args.actorId ~= nil then C2.actorId = args.actorId end
    end
end

return BridgeTask.kinds.cook
