BridgeCooking = BridgeCooking or {}

BridgeCooking.REHEAT_HEAT = 1.4
BridgeCooking.XP_COOK = 10
BridgeCooking.XP_REHEAT = 1
BridgeCooking.XP_CAN = 3

BridgeCooking.CAN_RECIPES = {
    "OpenCannedFood",
    "OpenCannedFood2",
    "OpenWaterRationCan",
    "OpenUnlabeledCan",
    "OpenDentedUnlabeledCan",
}

BridgeCooking.CAN_BY_TYPE = {
    TinnedBeans = "OpenCannedFood",
    CannedBolognese = "OpenCannedFood",
    CannedCarrots2 = "OpenCannedFood",
    CannedChili = "OpenCannedFood",
    CannedCorn = "OpenCannedFood",
    CannedFruitCocktail = "OpenCannedFood",
    CannedFruitBeverage = "OpenCannedFood",
    CannedMilk = "OpenCannedFood",
    CannedMushroomSoup = "OpenCannedFood",
    CannedPeaches = "OpenCannedFood",
    CannedPeas = "OpenCannedFood",
    CannedPineapple = "OpenCannedFood",
    CannedPotato2 = "OpenCannedFood",
    TinnedSoup = "OpenCannedFood",
    CannedTomato2 = "OpenCannedFood",
    TunaTin = "OpenCannedFood",
    Dogfood = "OpenCannedFood",
    CannedCornedBeef = "OpenCannedFood2",
    CannedSardines = "OpenCannedFood2",
    WaterRationCan = "OpenWaterRationCan",
    MysteryCan = "OpenUnlabeledCan",
    DentedCan = "OpenDentedUnlabeledCan",
}

BridgeCooking.MP_RESTRICTED = {
    OpenUnlabeledCan = true,
    OpenDentedUnlabeledCan = true,
}

function BridgeCooking.changed()
    if Bridge ~= nil and type(Bridge.itemsChanged) == "function" then pcall(Bridge.itemsChanged) end
end

function BridgeCooking.canRecipeFor(item)
    if item == nil then return nil end
    local t = nil
    pcall(function() t = item:getType() end)
    if t == nil then return nil end
    return BridgeCooking.CAN_BY_TYPE[t]
end

function BridgeCooking.canRestricted(name)
    return name ~= nil and BridgeCooking.MP_RESTRICTED[name] == true
end

function BridgeCooking.isOpener(item)
    if item == nil then return false end
    local ok = false
    pcall(function() ok = item:hasTag(ItemTag.CAN_OPENER) == true end)
    return ok
end

function BridgeCooking.scriptManager()
    local m = nil
    pcall(function() m = ScriptManager.instance end)
    if m == nil then pcall(function() m = getScriptManager() end) end
    return m
end

function BridgeCooking.recipeFor(name)
    if name == nil then return nil end
    local m = BridgeCooking.scriptManager()
    if m == nil then return nil end
    local r = nil
    pcall(function() r = m:getCraftRecipe(name) end)
    return r
end

function BridgeCooking.buildCanData(body, recipe, item, opener)
    local mode = nil
    pcall(function() mode = CraftMode.Handcraft end)
    if mode == nil then return nil end
    local data = nil
    pcall(function() data = CraftRecipeData.new(mode, false, true, false, true) end)
    if data == nil then return nil end
    pcall(function() data:setCharacter(body) end)
    pcall(function() data:setRecipe(recipe) end)
    local inputs = nil
    pcall(function() inputs = recipe:getInputs() end)
    if inputs == nil then return nil end
    local n = 0
    pcall(function() n = inputs:size() end)
    for i = 0, n - 1 do
        local inp = nil
        pcall(function() inp = inputs:get(i) end)
        if inp ~= nil then
            if opener ~= nil then pcall(function() data:offerInputItem(inp, opener) end) end
            pcall(function() data:offerInputItem(inp, item) end)
        end
    end
    local ok = false
    pcall(function() ok = data:areAllInputItemsSatisfied() == true end)
    if not ok then return nil end
    return data
end

function BridgeCooking.openCan(body, item, opener)
    if body == nil or item == nil then return nil, "noitem" end
    local client = false
    pcall(function() client = isClient() == true end)
    if client then return nil, "client" end
    local name = BridgeCooking.canRecipeFor(item)
    if name == nil then return nil, "norecipe" end
    if Bridge ~= nil and Bridge.mp == true and BridgeCooking.canRestricted(name) then
        return nil, "restricted"
    end
    local recipe = BridgeCooking.recipeFor(name)
    if recipe == nil then return nil, "norecipe" end
    local data = BridgeCooking.buildCanData(body, recipe, item, opener)
    if data == nil then return nil, "nooffers" end
    local ok = false
    pcall(function() ok = data:canConsumeInputs(nil) == true end)
    if not ok then return nil, "canconsume" end
    local consumed = false
    pcall(function() consumed = data:consumeInputs(nil) == true end)
    if not consumed then return nil, "consume" end
    local created = false
    pcall(function() created = data:createOutputs(nil, body) == true end)
    if not created then return nil, "output" end
    local inv = nil
    pcall(function() inv = body:getInventory() end)
    if inv == nil then return nil, "noinv" end
    local made = nil
    pcall(function() made = data:getAllCreatedItems() end)
    local moved = {}
    if made ~= nil then
        local n = 0
        pcall(function() n = made:size() end)
        for i = 0, n - 1 do
            local ci = nil
            pcall(function() ci = made:get(i) end)
            if ci ~= nil then
                local c = nil
                pcall(function() c = ci:getContainer() end)
                if c ~= inv then
                    if c ~= nil then pcall(function() c:Remove(ci) end) end
                    pcall(function() inv:AddItem(ci) end)
                end
                moved[#moved + 1] = ci
            end
        end
    end
    local snapshot = {}
    pcall(function()
        local list = inv:getItems()
        for i = 0, list:size() - 1 do
            local it = list:get(i)
            if it ~= nil then snapshot[it:getID()] = true end
        end
    end)
    pcall(function() data:luaCallOnCreate(body) end)
    pcall(function() data:processDestroyAndUsedItems(body) end)
    local result = nil
    for i = 1, #moved do
        local it = moved[i]
        local owned = false
        pcall(function()
            local c = it:getContainer()
            owned = c ~= nil and (c == inv or c:getOutermostContainer() == inv)
        end)
        if owned then result = it break end
    end
    if result == nil then
        pcall(function()
            local list = inv:getItems()
            for i = 0, list:size() - 1 do
                local it = list:get(i)
                if it ~= nil and snapshot[it:getID()] ~= true then result = it break end
            end
        end)
    end
    if result == nil then return nil, "noresult" end
    pcall(function()
        if sendAddItemToContainer ~= nil then sendAddItemToContainer(inv, result) end
    end)
    pcall(function()
        if sendRemoveItemFromContainer ~= nil then sendRemoveItemFromContainer(inv, item) end
    end)
    BridgeCooking.changed()
    return result, nil
end

function BridgeCooking.objectKind(o)
    if o == nil then return nil end
    if instanceof(o, "IsoStove") then
        local cont = nil
        pcall(function() cont = o:getContainer() end)
        if cont == nil then return nil end
        local micro = false
        pcall(function() micro = cont:isMicrowave() == true end)
        return micro and "microwave" or "stove"
    end
    if instanceof(o, "IsoBarbecue") then return "bbq" end
    if instanceof(o, "IsoFireplace") then return "fireplace" end
    return nil
end

function BridgeCooking.invItemById(body, id)
    if body == nil or id == nil then return nil end
    local found = nil
    pcall(function()
        local inv = body:getInventory()
        if inv ~= nil then found = inv:getItemById(id) end
    end)
    return found
end

function BridgeCooking.removeItemFromBody(body, item)
    if body == nil or item == nil then return end
    local inv = nil
    pcall(function() inv = body:getInventory() end)
    if inv == nil then return end
    pcall(function()
        local c = item:getContainer()
        if c ~= nil and c ~= inv then c:Remove(item) end
    end)
    pcall(function() inv:Remove(item) end)
    pcall(function()
        if sendRemoveItemFromContainer ~= nil then sendRemoveItemFromContainer(inv, item) end
    end)
    BridgeCooking.changed()
end

function BridgeCooking.useFuelItem(body, item)
    if item == nil then return end
    local drainable, single = false, false
    pcall(function()
        drainable = item:IsDrainable() == true
        single = item:hasTag(ItemTag.IS_FIRE_FUEL_SINGLE_USE) == true
    end)
    if drainable and not single then
        pcall(function() item:Use(false, false, true) end)
        pcall(function() item:syncItemFields() end)
    else
        BridgeCooking.removeItemFromBody(body, item)
    end
end

function BridgeCooking.syncObject(obj)
    if obj == nil then return end
    pcall(function() obj:sendObjectChange(IsoObjectChange.STATE) end)
end

function BridgeCooking.turnOff(obj, kind)
    if obj == nil then return false end
    local ok = false
    if kind == "stove" or kind == "microwave" then
        pcall(function()
            obj:setActivated(false)
            ok = obj:Activated() == false
        end)
    else
        pcall(function()
            obj:extinguish()
            ok = obj:isLit() == false
        end)
    end
    BridgeCooking.syncObject(obj)
    return ok
end

function BridgeCooking.applyHeat(body, obj, kind, plan)
    if obj == nil then return false, "CookNoHeat" end
    plan = plan or {}
    if kind == "stove" or kind == "microwave" then
        local target = 200
        if kind == "microwave" then target = 100 end
        local cur = 0
        pcall(function() cur = tonumber(obj:getMaxTemperature()) or 0 end)
        if cur < target then pcall(function() obj:setMaxTemperature(target) end) end
        if kind == "microwave" then pcall(function() obj:setTimer(3600) end) end
        pcall(function() obj:setActivated(true) end)
        local cont = nil
        pcall(function() cont = obj:getContainer() end)
        if cont ~= nil then pcall(function() cont:addItemsToProcessItems() end) end
        local on = false
        pcall(function() on = obj:Activated() == true end)
        if not on then return false, "CookNoPower" end
        BridgeCooking.syncObject(obj)
        return true, nil
    end
    local lit = false
    pcall(function() lit = obj:isLit() == true end)
    if lit then return true, nil end
    if plan.starter == nil then return false, "CookNoStarter" end
    local litMethod = false
    if plan.tank ~= nil then
        pcall(function() obj:setPropaneTank(plan.tank) end)
        BridgeCooking.removeItemFromBody(body, plan.tank)
        plan.tank = nil
    elseif plan.tinderFuels == true and plan.tinder ~= nil then
        local amt = 0
        pcall(function() amt = tonumber(ISCampingMenu.getFuelDurationForItem(plan.tinder)) or 0 end)
        if amt > 0 then pcall(function() obj:addFuel(amt) end) end
        BridgeCooking.removeItemFromBody(body, plan.tinder)
        plan.tinder = nil
        litMethod = true
    elseif plan.fuelItem ~= nil then
        local amt = 0
        pcall(function() amt = tonumber(ISCampingMenu.getFuelDurationForItem(plan.fuelItem)) or 0 end)
        if amt > 0 then pcall(function() obj:addFuel(amt) end) end
        BridgeCooking.useFuelItem(body, plan.fuelItem)
        plan.fuelItem = nil
    end
    if not litMethod then
        if plan.tinder ~= nil then
            local amt = 0
            pcall(function() amt = tonumber(ISCampingMenu.getFuelDurationForItem(plan.tinder)) or 0 end)
            if amt > 0 then pcall(function() obj:addFuel(amt) end) end
            BridgeCooking.removeItemFromBody(body, plan.tinder)
            litMethod = true
        elseif plan.petrol ~= nil then
            pcall(function()
                local fc = plan.petrol:getFluidContainer()
                if fc ~= nil then
                    local need = tonumber(ZomboidGlobals.LightFromPetrolAmount) or 0.1
                    fc:adjustAmount(math.max(0, fc:getAmount() - need))
                    plan.petrol:syncItemFields()
                end
            end)
            litMethod = true
        end
    end
    if plan.starter ~= nil then
        pcall(function() plan.starter:UseAndSync() end)
    end
    local hasFuel = false
    pcall(function() hasFuel = obj:hasFuel() == true end)
    if litMethod and hasFuel then pcall(function() obj:turnOn() end) end
    BridgeCooking.syncObject(obj)
    local on = false
    pcall(function() on = obj:isLit() == true end)
    if not on then
        if not hasFuel then return false, "CookNoFuel" end
        return false, "CookNoStarter"
    end
    return true, nil
end

function BridgeCooking.placeItem(body, obj, item)
    if body == nil or obj == nil or item == nil then return false end
    local cont = nil
    pcall(function() cont = obj:getContainer() end)
    if cont == nil then return false end
    local inv = nil
    pcall(function() inv = body:getInventory() end)
    if inv == nil then return false end
    local ok = false
    pcall(function()
        inv:Remove(item)
        local added = cont:AddItem(item)
        ok = added ~= nil
    end)
    pcall(function() cont:addItemsToProcessItems() end)
    pcall(function() item:addToProcessItems() end)
    pcall(function()
        if ok and sendRemoveItemFromContainer ~= nil then sendRemoveItemFromContainer(inv, item) end
    end)
    local there = false
    pcall(function() there = cont:getItemById(item:getID()) ~= nil or cont:contains(item) end)
    if not there then return false end
    pcall(function()
        if sendAddItemToContainer ~= nil then sendAddItemToContainer(cont, item) end
    end)
    BridgeCooking.changed()
    return true
end

function BridgeCooking.takeItem(body, obj, item)
    if body == nil or obj == nil or item == nil then return false end
    local cont = nil
    pcall(function() cont = obj:getContainer() end)
    if cont == nil then return false end
    local inv = nil
    pcall(function() inv = body:getInventory() end)
    if inv == nil then return false end
    pcall(function() cont:Remove(item) end)
    pcall(function() item:removeFromProcessItems() end)
    local added = nil
    pcall(function() added = inv:AddItem(item) end)
    pcall(function()
        if added ~= nil and sendAddItemToContainer ~= nil then sendAddItemToContainer(inv, added) end
    end)
    pcall(function()
        if sendRemoveItemFromContainer ~= nil then sendRemoveItemFromContainer(cont, item) end
    end)
    local owned = false
    pcall(function()
        local c = item:getContainer()
        owned = c ~= nil and (c == inv or c:getOutermostContainer() == inv)
    end)
    BridgeCooking.changed()
    return owned
end

return BridgeCooking
