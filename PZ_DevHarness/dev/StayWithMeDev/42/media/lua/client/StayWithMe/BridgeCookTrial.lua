BridgeCookTrial = BridgeCookTrial or {}
local Trial = BridgeCookTrial

local TAG = "BRIDGE_COOK"
local SPAWN_TIMEOUT_MS = 15000
local DEFAULT_SCENARIO_TIMEOUT_MS = 90000
local TOTAL_TIMEOUT_MS = 1200000
local STEP_MS = 300

local RAW_TYPES = {
    "Base.Steak", "Base.PorkChop", "Base.Chicken", "Base.MuttonChop", "Base.Beef",
    "Base.Sausage", "Base.FishFillet", "Base.Bacon", "Base.HamSlice", "Base.VenisonSteak",
    "Base.LambChop", "Base.WholeChicken", "Base.TurkeyLeg",
}
local TINDER_TYPES = {
    "Base.Book", "Base.Paperback", "Base.Magazine", "Base.Newspaper", "Base.Twigs",
    "Base.TreeBranch", "Base.TreeBranch2", "Base.WoodenStick", "Base.Plank", "Base.Log",
    "Base.Charcoal", "Base.RippedSheets",
}
local METAL_TYPES = {
    "Base.TinCanEmpty", "Base.MetalSaucepan", "Base.FryingPan", "Base.Pot",
    "Base.TinOpener", "Base.MetalBar", "Base.IronBar", "Base.Saucepan",
}

local function logLine(text)
    print(TAG .. " " .. tostring(text))
end

local function addCheck(checks, name, pass, detail)
    checks[#checks + 1] = { name = name, pass = pass == true, detail = tostring(detail) }
    logLine(string.format("CHECK name=%s pass=%s detail=%s", name, pass and "true" or "false", tostring(detail)))
end

local function typeOf(item)
    local t = "nil"
    if item ~= nil then pcall(function() t = tostring(item:getFullType()) end) end
    return t
end

local function sayText(key)
    local text = nil
    pcall(function() text = BridgeSpeech.getSay(key) end)
    if text == nil then
        pcall(function() text = getText("IGUI_NotAlone_Say_" .. tostring(key)) end)
    end
    return text
end

local function spokeKey(key)
    local want = sayText(key)
    if want == nil then return false end
    return Bridge ~= nil and Bridge.lastSpokeText == want
end

local function ownedByBody(body, item)
    if body == nil or item == nil then return false end
    local ok = false
    pcall(function()
        local c = item:getContainer()
        ok = c ~= nil and (c == body:getInventory() or c:getOutermostContainer() == body:getInventory())
    end)
    return ok
end

local function markItems()
    if Bridge ~= nil and type(Bridge.itemsChanged) == "function" then pcall(Bridge.itemsChanged) end
end

local function clearInv(body)
    local inv = nil
    pcall(function() inv = body:getInventory() end)
    if inv == nil then return end
    local list = {}
    pcall(function()
        local items = inv:getItems()
        for i = 0, items:size() - 1 do
            local it = items:get(i)
            if it ~= nil then list[#list + 1] = it end
        end
    end)
    for i = 1, #list do
        pcall(function() inv:Remove(list[i]) end)
    end
end

local function invIds(body)
    local ids = {}
    pcall(function()
        local items = body:getInventory():getItems()
        for i = 0, items:size() - 1 do
            local it = items:get(i)
            if it ~= nil then ids[it:getID()] = true end
        end
    end)
    return ids
end

local function findNewItem(body, before)
    local found = nil
    pcall(function()
        local items = body:getInventory():getItems()
        for i = 0, items:size() - 1 do
            local it = items:get(i)
            if it ~= nil and before[it:getID()] ~= true then found = it break end
        end
    end)
    return found
end

local function chooseStageSquare()
    local p = getSpecificPlayer(0)
    if p == nil then return nil end
    local px, py, pz = math.floor(p:getX()), math.floor(p:getY()), math.floor(p:getZ())
    local best, bestD = nil, nil
    for r = 0, 5 do
        for dx = -r, r do
            for dy = -r, r do
                if best == nil then
                    local sq = nil
                    pcall(function() sq = getCell():getGridSquare(px + dx, py + dy, pz) end)
                    if sq ~= nil then
                        local okRoom, okPower = false, false
                        pcall(function() okRoom = sq:getRoom() ~= nil end)
                        pcall(function() okPower = sq:hasGridPower() == true end)
                        if okRoom and okPower then
                            local occupied = false
                            pcall(function()
                                local objs = sq:getObjects()
                                for i = 0, objs:size() - 1 do
                                    local o = objs:get(i)
                                    if o ~= nil and (instanceof(o, "IsoStove") or instanceof(o, "IsoBarbecue") or instanceof(o, "IsoFireplace")) then
                                        occupied = true
                                        break
                                    end
                                end
                            end)
                            if not occupied then
                                local d = dx * dx + dy * dy
                                if bestD == nil or d < bestD then best, bestD = sq, d end
                            end
                        end
                    end
                end
            end
        end
    end
    return best
end

local function teleportBodyNear(body, sq)
    if body == nil or sq == nil then return end
    local dirs = { { 1, 0 }, { 0, 1 }, { -1, 0 }, { 0, -1 } }
    for i = 1, #dirs do
        local ns = nil
        pcall(function() ns = getCell():getGridSquare(sq:getX() + dirs[i][1], sq:getY() + dirs[i][2], sq:getZ()) end)
        if ns ~= nil then
            local free = false
            pcall(function() free = ns:isFree(true) == true end)
            if free then
                pcall(function()
                    body:setX(ns:getX() + 0.5)
                    body:setY(ns:getY() + 0.5)
                    body:setZ(ns:getZ())
                    body:setSquare(ns)
                end)
                pcall(function() BridgeMove.stopPath(body) end)
                pcall(function() BridgeRoute.reset() end)
                return
            end
        end
    end
end

local function stripNearbyAppliances(state)
    local stage = state.stage
    if stage == nil then return 0 end
    local sx, sy, sz = stage:getX(), stage:getY(), stage:getZ()
    local stageB = nil
    pcall(function() stageB = stage:getBuilding() end)
    local remove = {}
    local R = 16
    for dx = -R, R do
        for dy = -R, R do
            if dx * dx + dy * dy <= R * R then
                local sq = nil
                pcall(function() sq = getCell():getGridSquare(sx + dx, sy + dy, sz) end)
                if sq ~= nil then
                    local sameB = true
                    if stageB ~= nil then
                        local sb = nil
                        pcall(function() sb = sq:getBuilding() end)
                        sameB = (sb == stageB)
                    end
                    if sameB then
                        local objs = nil
                        pcall(function() objs = sq:getObjects() end)
                        if objs ~= nil then
                            for i = 0, objs:size() - 1 do
                                local o = nil
                                pcall(function() o = objs:get(i) end)
                                if o ~= nil and (instanceof(o, "IsoStove") or instanceof(o, "IsoBarbecue") or instanceof(o, "IsoFireplace")) then
                                    remove[#remove + 1] = { sq = sq, obj = o }
                                end
                            end
                        end
                    end
                end
            end
        end
    end
    local n = 0
    for i = 1, #remove do
        local ok = pcall(function() remove[i].sq:RemoveTileObject(remove[i].obj, false) end)
        if ok then n = n + 1 end
    end
    return n
end

local function makeAppliance(ctx, kind)
    local sq = ctx.stage
    if sq == nil then return nil end
    local sprite = nil
    if kind == "stove" then sprite = getSprite("appliances_cooking_01_0")
    elseif kind == "microwave" then sprite = getSprite("appliances_cooking_01_24")
    elseif kind == "bbq" then sprite = getSprite("appliances_cooking_01_35")
    elseif kind == "fireplace" then sprite = getSprite("fixtures_fireplaces_01_0") end
    if sprite == nil then return nil end
    local obj = nil
    pcall(function()
        if kind == "stove" or kind == "microwave" then
            obj = IsoStove.new(getCell(), sq, sprite)
        elseif kind == "bbq" then
            obj = IsoBarbecue.new(getCell(), sq, sprite)
        elseif kind == "fireplace" then
            obj = IsoFireplace.new(getCell(), sq, sprite)
        end
    end)
    if obj == nil then return nil end
    pcall(function() sq:AddTileObject(obj) end)
    ctx.objs[#ctx.objs + 1] = { sq = sq, obj = obj }
    return obj
end

local function removeAppliances(ctx)
    for i = #ctx.objs, 1, -1 do
        local e = ctx.objs[i]
        if e ~= nil and e.sq ~= nil and e.obj ~= nil then
            local ok, err = pcall(function() e.sq:RemoveTileObject(e.obj, false) end)
            if not ok then
                logLine("DEBUG remove appliance error: " .. tostring(err))
            end
        end
        ctx.objs[i] = nil
    end
end

local function resetBody(ctx)
    local body = Bridge.body
    if body == nil then return end
    pcall(function() BridgeTask.cancel("trial") end)
    BridgeTask.cook = nil
    clearInv(body)
    markItems()
    teleportBodyNear(body, ctx.stage)
    pcall(function() BridgeMove.stopPath(body) end)
    pcall(function() BridgeRoute.reset() end)
end

local function giveFirst(body, types, pred)
    for i = 1, #types do
        local it = nil
        pcall(function() it = body:getInventory():AddItem(types[i]) end)
        if it ~= nil then
            local ok = pred == nil
            if pred ~= nil then
                local good = false
                pcall(function() good = pred(it) == true end)
                ok = good
            end
            if ok then
                markItems()
                return it, types[i]
            end
            pcall(function() body:getInventory():Remove(it) end)
            markItems()
        end
    end
    return nil, nil
end

local function rawPredicate(item)
    local ok = false
    pcall(function()
        local mtc = tonumber(item:getMinutesToCook()) or 0
        local mtb = tonumber(item:getMinutesToBurn()) or 0
        ok = item:IsFood() == true
            and item:isCookable() == true
            and item:isCooked() ~= true
            and item:isBurnt() ~= true
            and mtc > 0 and mtb > mtc + 0.6
            and (tonumber(item:getOffAgeMax()) or 1000000000) < 1000000000
    end)
    return ok
end

local function cookedPredicate(item)
    local ok = false
    pcall(function()
        ok = item:isCookable() == true and (tonumber(item:getMinutesToCook()) or 0) > 0
    end)
    return ok
end

local function tinderPredicate(item)
    local ok = false
    pcall(function() ok = ISCampingMenu ~= nil and ISCampingMenu.isValidTinder(item) == true end)
    return ok
end

local function metalPredicate(item)
    local ok = false
    pcall(function()
        local mv = tonumber(item:getMetalValue()) or 0
        ok = mv > 0
    end)
    return ok
end

local function giveRaw(ctx, pred)
    local item, typ = giveFirst(Bridge.body, RAW_TYPES, function(it)
        return (pred == nil or pred(it)) and rawPredicate(it)
    end)
    ctx.rawType = typ
    return item
end

local function startCook(item)
    return BridgeTask.start("cook", { { item = item } })
end

local function scenarioDoneForJob(ctx, s)
    return not BridgeTask.active
end

local function buildCookMenu(item)
    local menu = nil
    pcall(function() menu = ISInventoryPaneContextMenu.createMenu(0, true, { item }, 100, 100, nil) end)
    local rinOpt = nil
    if menu ~= nil then pcall(function() rinOpt = menu:getOptionFromName("Rin") end) end
    if rinOpt == nil and menu ~= nil then
        pcall(function()
            if BridgeData ~= nil and BridgeData.DEFAULT_NAME ~= nil then
                rinOpt = menu:getOptionFromName(BridgeData.DEFAULT_NAME)
            end
        end)
    end
    if rinOpt == nil and menu ~= nil then
        pcall(function() rinOpt = menu:getOptionFromName(Bridge.companionName()) end)
    end
    local sub = nil
    if menu ~= nil and rinOpt ~= nil then pcall(function() sub = menu:getSubMenu(rinOpt.subOption) end) end
    local opt = nil
    if sub ~= nil then
        local cookName, reheatName = getText("IGUI_NotAlone_MenuCook"), getText("IGUI_NotAlone_MenuReheat")
        for _, o in ipairs(sub.options or {}) do
            if o.name == cookName or o.name == reheatName then opt = o break end
        end
    end
    return menu, sub, opt, rinOpt
end

local function clickOption(sub, opt)
    if sub == nil or opt == nil then return false, "missing" end
    if opt.notAvailable == true or opt.isDisabled == true then return false, "disabled" end
    local idx = nil
    for i, o in ipairs(sub.options or {}) do
        if o == opt then idx = i break end
    end
    if idx == nil then return false, "not in submenu" end
    local ok, err = pcall(function()
        sub:setVisible(true)
        sub.mouseOver = idx
        sub:onMouseUp(0, 0)
    end)
    if not ok then return false, tostring(err) end
    return true, "clicked idx=" .. tostring(idx)
end

local function buildScenarios(ctx, checks)
    local S = {}

    S[#S + 1] = {
        name = "menu", timeout = 30000,
        setup = function(s)
            s.stove = makeAppliance(ctx, "stove")
            local item = giveRaw(ctx)
            s.item = item
            s.staged = item ~= nil
        end,
        act = function(s)
            if s.item == nil then return end
            local menu, sub, opt, rinOpt = buildCookMenu(s.item)
            s.menu, s.sub, s.opt, s.rinOpt = menu, sub, opt, rinOpt
            s.click = nil
            local ok, info = clickOption(sub, opt)
            if ok then s.click = info end
        end,
        done = function(s) return true end,
        verify = function(s)
            addCheck(checks, "menu_cook_option", s.opt ~= nil and s.opt.name == getText("IGUI_NotAlone_MenuCook"),
                "option=" .. tostring(s.opt ~= nil and s.opt.name or nil))
            addCheck(checks, "menu_cook_enabled", s.opt ~= nil and s.opt.notAvailable ~= true and s.opt.isDisabled ~= true
                and s.opt.onSelect == BridgeInventory.cookOnHer,
                "notAvailable=" .. tostring(s.opt ~= nil and s.opt.notAvailable or nil)
                    .. " onSelect_cook=" .. tostring(s.opt ~= nil and s.opt.onSelect == BridgeInventory.cookOnHer))
            addCheck(checks, "menu_click_starts_cook", s.click ~= nil and BridgeTask.active == true and BridgeTask.kind == "cook",
                "click=" .. tostring(s.click) .. " active=" .. tostring(BridgeTask.active) .. " kind=" .. tostring(BridgeTask.kind))
        end,
    }

    S[#S + 1] = {
        name = "busy_menu", timeout = 30000,
        setup = function(s)
            s.stove = makeAppliance(ctx, "stove")
            s.itemA = giveRaw(ctx)
            s.itemB = giveRaw(ctx)
            s.opt = nil
        end,
        act = function(s)
            if s.itemA == nil then return end
            startCook(s.itemA)
            if s.itemB ~= nil then
                local _, sub, opt = buildCookMenu(s.itemB)
                s.sub, s.opt = sub, opt
            end
        end,
        done = function(s) return true end,
        verify = function(s)
            local tip = nil
            if s.opt ~= nil and s.opt.toolTip ~= nil then
                pcall(function() tip = s.opt.toolTip.description end)
            end
            local busyText = getText("IGUI_NotAlone_Say_Busy")
            addCheck(checks, "busy_menu_cook_disabled", s.opt ~= nil and s.opt.notAvailable == true,
                "opt=" .. tostring(s.opt ~= nil) .. " notAvailable=" .. tostring(s.opt ~= nil and s.opt.notAvailable or nil))
            addCheck(checks, "busy_menu_tooltip", tip ~= nil and tip == busyText,
                "tip=" .. tostring(tip) .. " expected=" .. tostring(busyText))
        end,
    }

    S[#S + 1] = {
        name = "in_stove", timeout = 120000,
        setup = function(s)
            s.stove = makeAppliance(ctx, "stove")
            s.item = giveRaw(ctx)
            s.itemId = s.item ~= nil and s.item:getID() or nil
            s.inContFirst = false
            s.leftMid = false
            s.phaseFirst = nil
            if s.item ~= nil and s.stove ~= nil then
                local mtc = 10
                pcall(function() mtc = tonumber(s.item:getMinutesToCook()) or 10 end)
                pcall(function() s.item:setCookingTime(math.max(0, mtc - 0.5)) end)
                local cont = nil
                pcall(function() cont = s.stove:getContainer() end)
                if cont ~= nil then
                    pcall(function() Bridge.body:getInventory():Remove(s.item) end)
                    pcall(function() cont:AddItem(s.item) end)
                    pcall(function() cont:addItemsToProcessItems() end)
                end
                pcall(function()
                    s.stove:setMaxTemperature(200)
                    s.stove:setActivated(true)
                end)
            end
        end,
        act = function(s)
            if s.item == nil or BridgeTask.active == true then return end
            BridgeInventory.cookOnHer(s.item)
        end,
        tick = function(s)
            local cont = nil
            pcall(function() cont = s.stove:getContainer() end)
            local C = BridgeTask.cook
            if C ~= nil and C.phase ~= nil then
                if s.phaseFirst == nil then s.phaseFirst = C.phase end
                if C.phase == "cook" and cont ~= nil then
                    local there = false
                    pcall(function() there = cont:getItemById(s.itemId) ~= nil end)
                    if there then s.inContFirst = true end
                end
                if C.phase ~= "take" and C.phase ~= "cook" and C.phase ~= "place" then
                    if ownedByBody(Bridge.body, s.item) then s.leftMid = true end
                end
            end
        end,
        done = function(s) return s.started == true and not BridgeTask.active end,
        act2 = function(s) s.started = true end,
        verify = function(s)
            local cooked, off, own = false, false, false
            if s.item ~= nil then pcall(function() cooked = s.item:isCooked() == true end) end
            if s.stove ~= nil then pcall(function() off = s.stove:Activated() ~= true end) end
            own = ownedByBody(Bridge.body, s.item)
            local firstOk = s.phaseFirst == "walk" or s.phaseFirst == "ignite" or s.phaseFirst == "place"
                or s.phaseFirst == "cook"
            addCheck(checks, "resume_started_in_appliance", firstOk and s.inContFirst == true,
                "phaseFirst=" .. tostring(s.phaseFirst) .. " inCont=" .. tostring(s.inContFirst))
            addCheck(checks, "resume_item_stayed", s.inContFirst == true and s.leftMid ~= true,
                "inCont=" .. tostring(s.inContFirst) .. " leftMid=" .. tostring(s.leftMid))
            addCheck(checks, "resume_cooked", cooked, "cooked=" .. tostring(cooked))
            addCheck(checks, "resume_stove_off", off, "off=" .. tostring(off))
            addCheck(checks, "resume_item_returned", own, "owned=" .. tostring(own))
        end,
    }

    S[#S + 1] = {
        name = "detect", timeout = 30000,
        setup = function(s)
            s.stove = makeAppliance(ctx, "stove")
            s.item = giveRaw(ctx)
            s.found, s.kind, s.powered = false, nil, false
        end,
        act = function(s)
            if s.stove ~= nil and s.item ~= nil then startCook(s.item) end
        end,
        tick = function(s)
            local C = BridgeTask.cook
            if C ~= nil and C.source ~= nil and s.found ~= true then
                s.found = true
                s.kind = C.source.kind
                local p = nil
                pcall(function() p = C.source.obj:getContainer():isPowered() == true end)
                s.powered = p == true
                pcall(function() BridgeTask.cancel("trial detect") end)
            end
        end,
        done = function(s)
            if s.found then return true end
            if s.item == nil or s.stove == nil then return true end
            return not BridgeTask.active and BridgeTask.kind == nil and BridgeTask.cook == nil and s.started == true
        end,
        act2 = function(s) s.started = true end,
        verify = function(s)
            addCheck(checks, "source_found", s.found == true, "found=" .. tostring(s.found))
            addCheck(checks, "source_is_stove", s.kind == "stove", "kind=" .. tostring(s.kind))
            addCheck(checks, "source_powered", s.powered == true, "powered=" .. tostring(s.powered))
        end,
    }

    S[#S + 1] = {
        name = "nopower", timeout = 30000,
        setup = function(s)
            s.stove = makeAppliance(ctx, "stove")
            if s.stove ~= nil then pcall(function() s.stove:setBroken(true) end) end
            s.item = giveRaw(ctx)
            s.bx, s.by = Bridge.body:getX(), Bridge.body:getY()
            s.startRes = nil
        end,
        act = function(s)
            if s.item ~= nil then s.startRes = startCook(s.item) end
        end,
        done = function(s)
            return s.started == true and not BridgeTask.active
        end,
        act2 = function(s) s.started = true end,
        verify = function(s)
            local moved = false
            pcall(function()
                local dx, dy = Bridge.body:getX() - (s.bx or 0), Bridge.body:getY() - (s.by or 0)
                moved = (dx * dx + dy * dy) > 0.04
            end)
            addCheck(checks, "nopower_refused", s.startRes ~= nil and not BridgeTask.active and spokeKey("CookNoPower"),
                "start=" .. tostring(s.startRes) .. " active=" .. tostring(BridgeTask.active)
                    .. " spoke=" .. tostring(Bridge.lastSpokeText))
            addCheck(checks, "nopower_no_walk", not moved, string.format("dx=%.2f dy=%.2f",
                (Bridge.body:getX() - (s.bx or 0)), (Bridge.body:getY() - (s.by or 0))))
        end,
    }

    S[#S + 1] = {
        name = "raw_cook", timeout = 120000,
        setup = function(s)
            s.stove = makeAppliance(ctx, "stove")
            s.item = giveRaw(ctx)
            if s.item ~= nil then
                local mtc = 10
                pcall(function() mtc = tonumber(s.item:getMinutesToCook()) or 10 end)
                pcall(function() s.item:setCookingTime(math.max(0, mtc - 0.5)) end)
            end
            s.itemId = s.item ~= nil and s.item:getID() or nil
            s.sawActivated, s.sawTemp, s.sawInStove = false, false, false
            s.xpBefore = 0
            pcall(function() s.xpBefore = BridgeSkills.get("Cooking") end)
            s.doneBefore = BridgeTask.doneCount or 0
        end,
        act = function(s)
            if s.item ~= nil and s.stove ~= nil then startCook(s.item) end
        end,
        tick = function(s)
            if s.stove == nil then return end
            local on, temp, inStove = false, 1.0, false
            pcall(function() on = s.stove:Activated() == true end)
            pcall(function() temp = tonumber(s.stove:getContainer():getTemperature()) or 1.0 end)
            pcall(function() inStove = s.stove:getContainer():getItemById(s.itemId) ~= nil end)
            if on then s.sawActivated = true end
            if temp > 1.6 then s.sawTemp = true end
            if inStove then s.sawInStove = true end
        end,
        done = function(s) return scenarioDoneForJob(ctx, s) end,
        verify = function(s)
            local cooked, burnt, off, own = false, true, false, false
            if s.item ~= nil then pcall(function() cooked = s.item:isCooked() == true end) end
            if s.item ~= nil then pcall(function() burnt = s.item:isBurnt() == true end) end
            if s.stove ~= nil then pcall(function() off = s.stove:Activated() ~= true end) end
            own = ownedByBody(Bridge.body, s.item)
            local xpAfter = 0
            pcall(function() xpAfter = BridgeSkills.get("Cooking") end)
            addCheck(checks, "stove_activated", s.sawActivated, "saw=" .. tostring(s.sawActivated))
            addCheck(checks, "temp_above_1_6", s.sawTemp, "saw=" .. tostring(s.sawTemp))
            addCheck(checks, "item_in_stove", s.sawInStove, "saw=" .. tostring(s.sawInStove))
            addCheck(checks, "item_cooked", cooked, "cooked=" .. tostring(cooked) .. " item=" .. typeOf(s.item))
            addCheck(checks, "not_burnt", not burnt, "burnt=" .. tostring(burnt))
            addCheck(checks, "stove_off_after", off, "off=" .. tostring(off))
            addCheck(checks, "item_back_in_inventory", own, "owned=" .. tostring(own))
            addCheck(checks, "done_count_inc", (BridgeTask.doneCount or 0) > s.doneBefore,
                "before=" .. tostring(s.doneBefore) .. " after=" .. tostring(BridgeTask.doneCount))
            addCheck(checks, "xp_gained", xpAfter > s.xpBefore, string.format("%.1f -> %.1f", s.xpBefore, xpAfter))
        end,
    }

    S[#S + 1] = {
        name = "reheat", timeout = 90000,
        setup = function(s)
            s.stove = makeAppliance(ctx, "stove")
            s.item = giveRaw(ctx, function() return true end)
            if s.item ~= nil then
                pcall(function() s.item:setCooked(true) end)
                pcall(function() s.item:setHeat(1.0) end)
            end
            s.itemId = s.item ~= nil and s.item:getID() or nil
        end,
        act = function(s)
            if s.item ~= nil and s.stove ~= nil then startCook(s.item) end
        end,
        done = function(s) return scenarioDoneForJob(ctx, s) end,
        verify = function(s)
            local heat, burnt, off, own = 1.0, true, false, false
            if s.item ~= nil then pcall(function() heat = tonumber(s.item:getHeat()) or 1.0 end) end
            if s.item ~= nil then pcall(function() burnt = s.item:isBurnt() == true end) end
            if s.stove ~= nil then pcall(function() off = s.stove:Activated() ~= true end) end
            own = ownedByBody(Bridge.body, s.item)
            addCheck(checks, "reheat_heat_above_1_3", heat > 1.3, string.format("heat=%.3f", heat))
            addCheck(checks, "reheat_not_burnt", not burnt, "burnt=" .. tostring(burnt))
            addCheck(checks, "reheat_stove_off", off, "off=" .. tostring(off))
            addCheck(checks, "reheat_item_returned", own, "owned=" .. tostring(own))
        end,
    }

    S[#S + 1] = {
        name = "frozen", timeout = 240000,
        setup = function(s)
            s.stove = makeAppliance(ctx, "stove")
            s.item = giveRaw(ctx, function(it)
                local ok = false
                pcall(function() ok = it:canBeFrozen() == true end)
                return ok
            end)
            if s.item ~= nil then
                local mtc = 10
                pcall(function() mtc = tonumber(s.item:getMinutesToCook()) or 10 end)
                pcall(function() s.item:setCookingTime(math.max(0, mtc - 0.5)) end)
                pcall(function() s.item:setFreezingTime(100) end)
                pcall(function() s.item:setFrozen(true) end)
            end
            s.itemId = s.item ~= nil and s.item:getID() or nil
            s.sawFrozen = false
            local offAge = -1
            if s.item ~= nil then pcall(function() offAge = tonumber(s.item:getOffAgeMax()) or -1 end) end
            logLine("CHECK name=frozen_item_offAge pass=" .. tostring(offAge >= 0 and offAge < 1000000000)
                .. " detail=offAge=" .. tostring(offAge))
        end,
        act = function(s)
            if s.item ~= nil and s.stove ~= nil then startCook(s.item) end
        end,
        tick = function(s)
            if s.item ~= nil and s.sawFrozen ~= true then
                local frozen = false
                pcall(function() frozen = s.item:isFrozen() == true end)
                if frozen then s.sawFrozen = true end
            end
            if s.item ~= nil and s.stove ~= nil and s.itemId ~= nil
                    and BridgeTask.cook ~= nil and BridgeTask.cook.phase == "cook" then
                local inCont = false
                pcall(function() inCont = s.stove:getContainer():getItemById(s.itemId) ~= nil end)
                if inCont then pcall(function() s.item:updateAge(false) end) end
            end
            local nowMs = getTimestampMs()
            if s.lastLog == nil or nowMs - s.lastLog > 3000 then
                s.lastLog = nowMs
                local age, mult, ft, frozen, phase, temp = -1, -1, -1, false, "-", -1
                pcall(function() age = getGameTime():getWorldAgeHours() end)
                pcall(function() mult = getGameTime():getTrueMultiplier() end)
                if s.item ~= nil then
                    pcall(function() ft = s.item:getFreezingTime() end)
                    pcall(function() frozen = s.item:isFrozen() == true end)
                end
                pcall(function() phase = BridgeTask.cook and BridgeTask.cook.phase or "-" end)
                if s.stove ~= nil then pcall(function() temp = s.stove:getContainer():getTemperature() end) end
                local proc = false
                if s.item ~= nil then
                    pcall(function() proc = getCell():getProcessItems():contains(s.item) end)
                end
                logLine(string.format("FROZEN PROGRESS t=%d age=%.4f mult=%.2f ft=%.2f frozen=%s phase=%s temp=%.2f proc=%s",
                    nowMs - ctx.scenStartMs, age, mult, ft, tostring(frozen), tostring(phase), temp, tostring(proc)))
            end
        end,
        done = function(s) return scenarioDoneForJob(ctx, s) end,
        verify = function(s)
            local frozen, cooked, burnt = true, false, true
            if s.item ~= nil then pcall(function() frozen = s.item:isFrozen() == true end) end
            if s.item ~= nil then pcall(function() cooked = s.item:isCooked() == true end) end
            if s.item ~= nil then pcall(function() burnt = s.item:isBurnt() == true end) end
            addCheck(checks, "frozen_waits_for_thaw", s.sawFrozen == true, "saw=" .. tostring(s.sawFrozen))
            addCheck(checks, "frozen_thawed", not frozen, "frozen=" .. tostring(frozen))
            addCheck(checks, "frozen_then_cooked", cooked, "cooked=" .. tostring(cooked))
            addCheck(checks, "frozen_not_burnt", not burnt, "burnt=" .. tostring(burnt))
        end,
    }

    S[#S + 1] = {
        name = "burn", timeout = 120000,
        setup = function(s)
            s.stove = makeAppliance(ctx, "stove")
            s.item = giveRaw(ctx)
            if s.item ~= nil then
                local mtb = 10
                pcall(function() mtb = tonumber(s.item:getMinutesToBurn()) or 10 end)
                pcall(function() s.item:setCookingTime(math.max(0, mtb - 0.1)) end)
            end
            s.itemId = s.item ~= nil and s.item:getID() or nil
        end,
        act = function(s)
            if s.item ~= nil and s.stove ~= nil then startCook(s.item) end
        end,
        done = function(s) return scenarioDoneForJob(ctx, s) end,
        verify = function(s)
            local burnt, off, own = false, false, false
            if s.item ~= nil then pcall(function() burnt = s.item:isBurnt() == true end) end
            if s.stove ~= nil then pcall(function() off = s.stove:Activated() ~= true end) end
            own = ownedByBody(Bridge.body, s.item)
            addCheck(checks, "burn_detected", burnt, "burnt=" .. tostring(burnt))
            addCheck(checks, "burn_job_stops", not BridgeTask.active and spokeKey("CookBurnt"),
                "active=" .. tostring(BridgeTask.active) .. " spoke=" .. tostring(Bridge.lastSpokeText))
            addCheck(checks, "burn_stove_off", off, "off=" .. tostring(off))
            addCheck(checks, "burn_item_returned", own, "owned=" .. tostring(own))
        end,
    }

    S[#S + 1] = {
        name = "bbq", timeout = 120000,
        setup = function(s)
            s.bbq = makeAppliance(ctx, "bbq")
            if s.bbq ~= nil then pcall(function() s.bbq:setFuelAmount(60) end) end
            s.item = giveRaw(ctx)
            local lighter = nil
            pcall(function() lighter = Bridge.body:getInventory():AddItem("Base.Lighter") end)
            if lighter ~= nil then pcall(function() lighter:setCurrentUses(10) end) end
            s.starter = lighter
            s.starterUses = 0
            if lighter ~= nil then pcall(function() s.starterUses = lighter:getCurrentUses() end) end
            s.tinder = giveFirst(Bridge.body, TINDER_TYPES, tinderPredicate)
            if s.tinder == nil then
                addCheck(checks, "tinder_item_missing", false, "no valid tinder type among candidates")
            end
            s.sawLit = false
        end,
        act = function(s)
            if s.item ~= nil and s.bbq ~= nil then startCook(s.item) end
        end,
        tick = function(s)
            if s.bbq ~= nil and s.sawLit ~= true then
                local lit = false
                pcall(function() lit = s.bbq:isLit() == true end)
                if lit then s.sawLit = true end
            end
        end,
        done = function(s) return scenarioDoneForJob(ctx, s) end,
        verify = function(s)
            local lit, cooked, own = false, false, false
            if s.bbq ~= nil then pcall(function() lit = s.bbq:isLit() == true end) end
            if s.item ~= nil then pcall(function() cooked = s.item:isCooked() == true end) end
            own = ownedByBody(Bridge.body, s.item)
            local used = false
            if s.starter ~= nil then
                local nowUses = s.starter:getCurrentUses()
                used = nowUses < (s.starterUses or 0)
            end
            local consumed = s.tinder ~= nil and not ownedByBody(Bridge.body, s.tinder)
            addCheck(checks, "bbq_ignited", s.sawLit == true, "sawLit=" .. tostring(s.sawLit))
            addCheck(checks, "bbq_cooked", cooked and own, "cooked=" .. tostring(cooked) .. " owned=" .. tostring(own))
            addCheck(checks, "bbq_extinguished", not lit, "lit=" .. tostring(lit))
            addCheck(checks, "starter_used", used, "before=" .. tostring(s.starterUses) .. " after="
                .. tostring(s.starter ~= nil and s.starter:getCurrentUses() or -1))
            addCheck(checks, "tinder_consumed", consumed, "tinder=" .. typeOf(s.tinder))
        end,
    }

    S[#S + 1] = {
        name = "fireplace", timeout = 120000,
        setup = function(s)
            s.fireplace = makeAppliance(ctx, "fireplace")
            if s.fireplace ~= nil then pcall(function() s.fireplace:setFuelAmount(60) end) end
            s.item = giveRaw(ctx)
            local lighter = nil
            pcall(function() lighter = Bridge.body:getInventory():AddItem("Base.Lighter") end)
            if lighter ~= nil then pcall(function() lighter:setCurrentUses(10) end) end
            s.starter = lighter
            s.tinder = giveFirst(Bridge.body, TINDER_TYPES, tinderPredicate)
            if s.tinder == nil then
                addCheck(checks, "tinder_item_missing", false, "fireplace: no valid tinder type among candidates")
            end
            s.sawLit = false
        end,
        act = function(s)
            if s.item ~= nil and s.fireplace ~= nil then startCook(s.item) end
        end,
        tick = function(s)
            if s.fireplace ~= nil and s.sawLit ~= true then
                local lit = false
                pcall(function() lit = s.fireplace:isLit() == true end)
                if lit then s.sawLit = true end
            end
        end,
        done = function(s) return scenarioDoneForJob(ctx, s) end,
        verify = function(s)
            local lit, cooked = false, false
            if s.fireplace ~= nil then pcall(function() lit = s.fireplace:isLit() == true end) end
            if s.item ~= nil then pcall(function() cooked = s.item:isCooked() == true end) end
            addCheck(checks, "fireplace_ignited", s.sawLit == true, "sawLit=" .. tostring(s.sawLit))
            addCheck(checks, "fireplace_cooked", cooked and ownedByBody(Bridge.body, s.item),
                "cooked=" .. tostring(cooked))
            addCheck(checks, "fireplace_extinguished", not lit, "lit=" .. tostring(lit))
        end,
    }

    S[#S + 1] = {
        name = "bbq_nofuel", timeout = 30000,
        setup = function(s)
            s.bbq = makeAppliance(ctx, "bbq")
            if s.bbq ~= nil then pcall(function() s.bbq:setFuelAmount(0) end) end
            s.item = giveRaw(ctx)
            s.bx, s.by = Bridge.body:getX(), Bridge.body:getY()
        end,
        act = function(s)
            if s.item ~= nil and s.bbq ~= nil then startCook(s.item) end
        end,
        done = function(s) return s.started == true and not BridgeTask.active end,
        act2 = function(s) s.started = true end,
        verify = function(s)
            local moved = false
            pcall(function()
                local dx, dy = Bridge.body:getX() - (s.bx or 0), Bridge.body:getY() - (s.by or 0)
                moved = (dx * dx + dy * dy) > 0.04
            end)
            local refused = not BridgeTask.active and (spokeKey("CookNoFuel") or spokeKey("CookNoStarter"))
            addCheck(checks, "bbq_nofuel_refused", refused and not moved,
                "active=" .. tostring(BridgeTask.active) .. " moved=" .. tostring(moved)
                    .. " spoke=" .. tostring(Bridge.lastSpokeText))
        end,
    }

    S[#S + 1] = {
        name = "microwave", timeout = 120000,
        setup = function(s)
            s.mw = makeAppliance(ctx, "microwave")
            s.item = giveRaw(ctx)
            if s.item ~= nil then
                local mtc = 10
                pcall(function() mtc = tonumber(s.item:getMinutesToCook()) or 10 end)
                pcall(function() s.item:setCookingTime(math.max(0, mtc - 0.5)) end)
            end
            s.selected = nil
            s.sawInStove = false
            s.itemId = s.item ~= nil and s.item:getID() or nil
        end,
        act = function(s)
            if s.item ~= nil and s.mw ~= nil then startCook(s.item) end
        end,
        tick = function(s)
            local C = BridgeTask.cook
            if C ~= nil and C.source ~= nil and s.selected == nil then s.selected = C.source.kind end
            if s.mw ~= nil and s.sawInStove ~= true then
                local there = false
                pcall(function() there = s.mw:getContainer():getItemById(s.itemId) ~= nil end)
                if there then s.sawInStove = true end
            end
        end,
        done = function(s) return scenarioDoneForJob(ctx, s) end,
        verify = function(s)
            local cooked, off = false, false
            if s.item ~= nil then pcall(function() cooked = s.item:isCooked() == true end) end
            if s.mw ~= nil then pcall(function() off = s.mw:Activated() ~= true end) end
            addCheck(checks, "microwave_selected", s.selected == "microwave", "selected=" .. tostring(s.selected))
            addCheck(checks, "microwave_cooked", cooked and s.sawInStove, "cooked=" .. tostring(cooked)
                .. " inStove=" .. tostring(s.sawInStove))
            addCheck(checks, "microwave_off", off, "off=" .. tostring(off))
        end,
    }

    S[#S + 1] = {
        name = "microwave_metal", timeout = 30000,
        setup = function(s)
            s.mw = makeAppliance(ctx, "microwave")
            s.item = giveRaw(ctx)
            s.metal = giveFirst(Bridge.body, METAL_TYPES, metalPredicate)
            if s.metal ~= nil and s.mw ~= nil then
                local cont = nil
                pcall(function() cont = s.mw:getContainer() end)
                if cont ~= nil then
                    local inv = s.metal:getContainer()
                    pcall(function() if inv ~= nil then inv:Remove(s.metal) end end)
                    pcall(function() cont:AddItem(s.metal) end)
                    pcall(function() cont:addItemsToProcessItems() end)
                end
            end
            s.bx, s.by = Bridge.body:getX(), Bridge.body:getY()
        end,
        act = function(s)
            if s.metal ~= nil then
                addCheck(checks, "metal_item_found", true, "metal=" .. typeOf(s.metal))
            else
                addCheck(checks, "metal_item_found", false, "no metal item type found")
                addCheck(checks, "metal_item_missing", false, "no metal item available for microwave test")
                return
            end
            if s.item ~= nil and s.mw ~= nil then startCook(s.item) end
        end,
        done = function(s)
            if s.metal == nil then return true end
            return s.started == true and not BridgeTask.active
        end,
        act2 = function(s) s.started = true end,
        verify = function(s)
            if s.metal == nil then
                addCheck(checks, "microwave_metal_refused", false, "metal item missing")
                return
            end
            local refused = not BridgeTask.active and (spokeKey("CookNoHeat") or spokeKey("CookNoPower"))
            addCheck(checks, "microwave_metal_refused", refused,
                "active=" .. tostring(BridgeTask.active) .. " spoke=" .. tostring(Bridge.lastSpokeText))
        end,
    }

    S[#S + 1] = {
        name = "canopen", timeout = 60000,
        setup = function(s)
            local opener = nil
            pcall(function() opener = Bridge.body:getInventory():AddItem("Base.TinOpener") end)
            local can = nil
            pcall(function() can = Bridge.body:getInventory():AddItem("Base.TinnedBeans") end)
            s.opener = opener
            s.can = can
            s.cookStartRes = nil
            s.before = nil
            s.output = nil
            s.spikeConstruct = false
            s.spikeOffers = false
            s.sawOpenAnim = false
            s.openAnimBump = nil
            s.sawOpenSound = false
            s.soundBefore = 0
            if BridgeSound ~= nil and type(BridgeSound.history) == "table" then
                s.soundBefore = #BridgeSound.history
            end
            if opener ~= nil and can ~= nil then
                pcall(function()
                    local mode = CraftMode.Handcraft
                    local data = CraftRecipeData.new(mode, false, true, false, true)
                    s.spikeConstruct = data ~= nil
                end)
                pcall(function()
                    local recipe = BridgeCooking.recipeFor("OpenCannedFood")
                    if recipe ~= nil then
                        local data = BridgeCooking.buildCanData(Bridge.body, recipe, can, opener)
                        s.spikeOffers = data ~= nil
                    end
                end)
            end
        end,
        act = function(s)
            if s.opener ~= nil and s.can ~= nil then
                s.before = invIds(Bridge.body)
                s.cookStartRes = startCook(s.can)
            end
        end,
        tick = function(s)
            local C = BridgeTask.cook
            if C ~= nil and C.phase == "open_anim" and s.sawOpenAnim ~= true then
                local bump = nil
                pcall(function() bump = tostring(Bridge.body:getBumpType()) end)
                if bump == "NA_OpenTinCan" then
                    s.sawOpenAnim = true
                    s.openAnimBump = bump
                end
            end
            if BridgeSound ~= nil and type(BridgeSound.history) == "table" then
                for i = (s.soundBefore or 0) + 1, #BridgeSound.history do
                    if BridgeSound.history[i] == "OpenCannedFoodWithCanOpener" then s.sawOpenSound = true end
                end
            end
            if not s.sawOpenAnim then
                local bump = nil
                pcall(function() bump = tostring(Bridge.body:getBumpType()) end)
                if bump == "NA_OpenTinCan" then
                    s.sawOpenAnim = true
                    s.openAnimBump = bump
                end
            end
        end,
        done = function(s) return s.started == true and not BridgeTask.active end,
        act2 = function(s) s.started = true end,
        verify = function(s)
            local canGone = s.can ~= nil and not ownedByBody(Bridge.body, s.can)
            local openerKept = s.opener ~= nil and ownedByBody(Bridge.body, s.opener)
            local out = nil
            if s.before ~= nil then out = findNewItem(Bridge.body, s.before) end
            s.output = out
            local outOwned = out ~= nil and ownedByBody(Bridge.body, out)
            local bumpNow = nil
            pcall(function() bumpNow = tostring(Bridge.body:getBumpType()) end)
            s.sawOpenSound = false
            if BridgeSound ~= nil and type(BridgeSound.history) == "table" then
                for i = (s.soundBefore or 0) + 1, #BridgeSound.history do
                    if BridgeSound.history[i] == "OpenCannedFoodWithCanOpener" then s.sawOpenSound = true end
                end
            end
            addCheck(checks, "canopen_spike_construct", s.spikeConstruct == true, "construct=" .. tostring(s.spikeConstruct))
            addCheck(checks, "canopen_spike_offers", s.spikeOffers == true, "offers=" .. tostring(s.spikeOffers))
            addCheck(checks, "canopen_consume_create_ok", canGone and outOwned,
                "start=" .. tostring(s.cookStartRes) .. " canGone=" .. tostring(canGone) .. " output=" .. typeOf(out))
            addCheck(checks, "canopen_consumed_can", canGone, "can=" .. typeOf(s.can) .. " gone=" .. tostring(canGone))
            addCheck(checks, "canopen_output_in_inventory", outOwned, "output=" .. typeOf(out))
            addCheck(checks, "canopen_opener_kept", openerKept, "opener=" .. typeOf(s.opener)
                .. " kept=" .. tostring(openerKept))
            addCheck(checks, "canopen_anim_played", s.sawOpenAnim == true,
                "saw=" .. tostring(s.sawOpenAnim) .. " bump=" .. tostring(s.openAnimBump))
            addCheck(checks, "canopen_anim_cleared", bumpNow ~= "NA_OpenTinCan", "bump=" .. tostring(bumpNow))
            addCheck(checks, "canopen_sound_played", s.sawOpenSound == true,
                "saw=" .. tostring(s.sawOpenSound))
        end,
    }

    S[#S + 1] = {
        name = "can_noopener", timeout = 30000,
        setup = function(s)
            local can = nil
            pcall(function() can = Bridge.body:getInventory():AddItem("Base.TinnedBeans") end)
            s.can = can
            s.startRes = nil
        end,
        act = function(s)
            if s.can ~= nil then s.startRes = startCook(s.can) end
        end,
        done = function(s) return true end,
        verify = function(s)
            local refused = s.startRes == "unavailable" and not BridgeTask.active and spokeKey("CookNoCanOpener")
            addCheck(checks, "can_noopener_refused", refused, "start=" .. tostring(s.startRes)
                .. " active=" .. tostring(BridgeTask.active) .. " spoke=" .. tostring(Bridge.lastSpokeText))
        end,
    }

    S[#S + 1] = {
        name = "skill_mirror", timeout = 30000,
        setup = function(s)
            s.before = 0
            pcall(function() s.before = BridgeSkills.get("Cooking") end)
        end,
        act = function(s)
            local ok = false
            pcall(function()
                BridgeSkills.add("Cooking", 60, "cooktrial", true, true)
                ok = true
            end)
            s.ok = ok
        end,
        done = function(s) return true end,
        verify = function(s)
            local stored, lvl, perkLvl = 0, 0, -1
            pcall(function() stored = BridgeSkills.get("Cooking") end)
            pcall(function() lvl = BridgeSkills.level("Cooking") end)
            pcall(function() perkLvl = Bridge.body:getPerkLevel(Perks.Cooking) end)
            addCheck(checks, "skill_stored", s.ok == true and stored > (s.before or 0) and lvl >= 1,
                string.format("before=%.1f stored=%.1f lvl=%d", s.before or 0, stored, lvl))
            addCheck(checks, "engine_perk_level_matches", perkLvl == lvl, "perk=" .. tostring(perkLvl) .. " lvl=" .. tostring(lvl))
        end,
    }

    S[#S + 1] = {
        name = "cancel_cleanup", timeout = 90000,
        setup = function(s)
            s.stove = makeAppliance(ctx, "stove")
            s.item = giveRaw(ctx)
            s.itemId = s.item ~= nil and s.item:getID() or nil
            s.cancelled = false
        end,
        act = function(s)
            if s.item ~= nil and s.stove ~= nil then startCook(s.item) end
        end,
        tick = function(s)
            local C = BridgeTask.cook
            if C ~= nil and C.phase == "cook" and s.cancelled ~= true then
                s.cancelled = true
                pcall(function() BridgeTask.cancel("trial cancel") end)
            end
        end,
        done = function(s)
            return s.started == true and not BridgeTask.active
        end,
        act2 = function(s) s.started = true end,
        verify = function(s)
            local off, own = false, false
            if s.stove ~= nil then pcall(function() off = s.stove:Activated() ~= true end) end
            own = ownedByBody(Bridge.body, s.item)
            addCheck(checks, "cancel_stove_off", off, "cancelled=" .. tostring(s.cancelled) .. " off=" .. tostring(off))
            addCheck(checks, "cancel_item_returned", own, "owned=" .. tostring(own))
            addCheck(checks, "cancel_state_cleared", BridgeTask.cook == nil, "cook=" .. tostring(BridgeTask.cook))
        end,
    }

    S[#S + 1] = {
        name = "mp_result_sim", timeout = 20000,
        setup = function(s)
            BridgeTask.cook = {
                pending = { id = 77, action = "place", itemId = 5, at = Bridge.time },
                itemId = 5,
                seq = 77,
            }
        end,
        act = function(s)
            pcall(function()
                BridgeTask.cookResult({ id = 77, action = "place", ok = true, itemId = 5 })
            end)
            local C = BridgeTask.cook
            s.applied = C ~= nil and C.pending == nil and C.lastResult ~= nil and C.lastResult.ok == true
            pcall(function()
                BridgeTask.cookResult({ id = 77, action = "place", ok = false, why = "late" })
            end)
            s.duplicateIgnored = C ~= nil and C.lastResult ~= nil and C.lastResult.ok == true
        end,
        done = function(s) return true end,
        verify = function(s)
            addCheck(checks, "result_applied", s.applied == true, "applied=" .. tostring(s.applied))
            addCheck(checks, "result_duplicate_ignored", s.duplicateIgnored == true,
                "duplicateIgnored=" .. tostring(s.duplicateIgnored))
        end,
    }

    return S
end

function Trial.run(done)
    local finished = false
    local onTick = nil
    local savedMultiplier = nil
    local state = {
        startMs = getTimestampMs(), phase = "prepare", waitStart = getTimestampMs(), waitUntil = 0,
        checks = {}, px = 0, py = 0, pz = 0, stage = nil, objs = {}, idx = 0, scenStartMs = 0,
        scenarios = nil, body = nil,
    }

    local function restoreSpeed()
        if savedMultiplier ~= nil then
            pcall(function() getGameTime():setMultiplier(savedMultiplier) end)
            savedMultiplier = nil
        end
    end

    local function finish()
        if finished then return end
        finished = true
        restoreSpeed()
        if onTick ~= nil then Events.OnTick.Remove(onTick) end
        local failed, passed = 0, 0
        for _, c in ipairs(state.checks) do
            if c.pass then passed = passed + 1 else failed = failed + 1 end
        end
        logLine(string.format("RESULT verdict=%s checks=%d passed=%d failed=%d elapsed_ms=%d",
            failed == 0 and "PASS" or "FAIL", #state.checks, passed, failed,
            getTimestampMs() - state.startMs))
        if done ~= nil then done() end
    end

    local function fail(reason)
        addCheck(state.checks, "scenario_completed", false, tostring(reason))
        finish()
    end

    local function mainTick()
        if finished then return end
        local now = getTimestampMs()
        if now - state.startMs > TOTAL_TIMEOUT_MS then
            fail("timeout after " .. tostring(TOTAL_TIMEOUT_MS) .. " ms at scenario "
                .. tostring(state.scenarios and state.scenarios[state.idx] and state.scenarios[state.idx].name or state.phase))
            return
        end
        if now < state.waitUntil then return end
        local ok, err = pcall(function()
            if state.phase == "prepare" then
                local b = Bridge.body
                if not (Bridge.alive() and b ~= nil) then
                    pcall(function() Bridge.spawnZombie(state.px + 1, state.py, state.pz) end)
                    state.phase = "wait_spawn"
                    state.waitStart = now
                    state.waitUntil = now + STEP_MS
                    return
                end
                state.stage = chooseStageSquare()
                local room, power = false, false
                if state.stage ~= nil then
                    pcall(function() room = state.stage:getRoom() ~= nil end)
                    pcall(function() power = state.stage:hasGridPower() == true end)
                end
                addCheck(state.checks, "indoor_powered_square", state.stage ~= nil and room and power,
                    "x=" .. tostring(state.stage ~= nil and state.stage:getX() or -1)
                        .. " y=" .. tostring(state.stage ~= nil and state.stage:getY() or -1)
                        .. " room=" .. tostring(room) .. " power=" .. tostring(power))
                if state.stage == nil then
                    fail("no indoor powered square near player for staging")
                    return
                end
                local stripped = stripNearbyAppliances(state)
                logLine("STAGE stripped_map_appliances=" .. tostring(stripped))
                state.scenarios = buildScenarios(state, state.checks)
                state.idx = 1
                state.phase = "next"
            elseif state.phase == "wait_spawn" then
                if Bridge.alive() and Bridge.body ~= nil then
                    state.phase = "prepare"
                elseif now - state.waitStart > SPAWN_TIMEOUT_MS then
                    fail("companion did not spawn")
                end
            elseif state.phase == "next" then
                local sc = state.scenarios[state.idx]
                if sc == nil then
                    finish()
                    return
                end
                addCheck(state.checks, "scenario_" .. tostring(sc.name) .. "_started", true, sc.name)
                pcall(function() removeAppliances(state) end)
                pcall(function() resetBody(state) end)
                markItems()
                Bridge.lastSpokeText = nil
                state.scenStartMs = now
                local okS, errS = pcall(sc.setup or function() end, sc)
                if not okS then
                    addCheck(state.checks, "scenario_" .. tostring(sc.name) .. "_setup_error", false, tostring(errS))
                end
                markItems()
                state.settleStart = now
                state.phase = "settle"
                state.waitUntil = now
            elseif state.phase == "settle" then
                if (now - (state.settleStart or now)) < 300 then
                    state.waitUntil = now + 30
                    return
                end
                local sc = state.scenarios[state.idx]
                if sc == nil then
                    state.phase = "next"
                    return
                end
                local body = Bridge.body
                if body ~= nil then
                    local bx, by = nil, nil
                    pcall(function() bx, by = body:getX(), body:getY() end)
                    sc.bx, sc.by = bx, by
                end
                local okA, errA = pcall(sc.act or function() end, sc)
                if not okA then
                    addCheck(state.checks, "scenario_" .. tostring(sc.name) .. "_act_error", false, tostring(errA))
                end
                markItems()
                if sc.act2 ~= nil then pcall(sc.act2, sc) end
                state.phase = "run"
                state.waitUntil = now
            elseif state.phase == "run" then
                local sc = state.scenarios[state.idx]
                if sc == nil then
                    state.phase = "next"
                    return
                end
                if sc.tick ~= nil then pcall(sc.tick, sc) end
                local doneOk, isDone = pcall(sc.done or function() return true end, sc)
                if not doneOk then
                    addCheck(state.checks, "scenario_" .. tostring(sc.name) .. "_done_error", false, tostring(isDone))
                    isDone = true
                end
                if not isDone and (now - state.scenStartMs) > (sc.timeout or DEFAULT_SCENARIO_TIMEOUT_MS) then
                    addCheck(state.checks, "scenario_" .. tostring(sc.name) .. "_timeout", false,
                        "timeout ms=" .. tostring(sc.timeout or DEFAULT_SCENARIO_TIMEOUT_MS)
                            .. " kind=" .. tostring(BridgeTask.kind) .. " phase="
                            .. tostring(BridgeTask.cook and BridgeTask.cook.phase or "-"))
                    isDone = true
                end
                if isDone then
                    logLine(string.format("SCENARIO name=%s ms=%d", tostring(sc.name), now - state.scenStartMs))
                    pcall(sc.verify or function() end, sc)
                    pcall(function() BridgeTask.cancel("trial cleanup") end)
                    BridgeTask.cook = nil
                    markItems()
                    if sc.cleanup ~= nil then pcall(sc.cleanup, sc) end
                    state.idx = state.idx + 1
                    state.phase = "next"
                    state.waitUntil = now
                end
            end
        end)
        if not ok then
            fail("main tick error at phase " .. tostring(state.phase) .. ": " .. tostring(err))
        end
    end

    if Bridge == nil or BridgeTask == nil or BridgeCooking == nil or BridgeSkills == nil or BridgeInventory == nil then
        logLine("RESULT verdict=SKIP reason=bridge_modules_not_loaded")
        if done ~= nil then done() end
        return
    end
    if Bridge.store == nil then
        logLine("RESULT verdict=SKIP reason=no_store")
        if done ~= nil then done() end
        return
    end
    local p = getSpecificPlayer(0)
    if p == nil then
        logLine("RESULT verdict=SKIP reason=no_player")
        if done ~= nil then done() end
        return
    end
    pcall(function() p:setGodMod(true) end)
    pcall(function() p:setInvisible(true) end)
    pcall(function() p:setZombiesDontAttack(true) end)
    if BridgePregame ~= nil then BridgePregame.gaveUp = true end
    if BridgeNews ~= nil then BridgeNews.DELAY_TICKS = 0 BridgeNews.timer = 0 end
    if BridgeWarn ~= nil then
        if type(BridgeWarn.shown) == "table" then BridgeWarn.shown.zombie = true end
        BridgeWarn.queue = {}
    end
    Bridge.store.pregameState = "applied"
    Bridge.store.zombieWarned = true
    Bridge.store.want = true
    state.px, state.py, state.pz = p:getX(), p:getY(), p:getZ()
    pcall(function() Bridge.run("0 call") end)
    pcall(function() Bridge.setMode("follow") end)
    pcall(function()
        savedMultiplier = tonumber(getGameTime():getTrueMultiplier()) or 1
        getGameTime():setMultiplier(20)
    end)
    logLine(string.format("STAGE player=%.1f,%.1f,%.0f fastforward=%s", state.px, state.py, state.pz,
        tostring(savedMultiplier ~= nil)))
    state.startMs = getTimestampMs()
    state.waitStart = state.startMs
    onTick = function() mainTick() end
    Events.OnTick.Add(onTick)
end

return BridgeCookTrial
