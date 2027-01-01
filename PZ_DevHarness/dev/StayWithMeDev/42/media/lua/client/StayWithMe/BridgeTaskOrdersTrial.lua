-- Dev-only harness mode (--taskorders): deterministic checks for jobhere/takeoff commands,
-- fixed autoclose/weapon/gun/read tokens, home chore orders (chores do) and their refusal
-- speech. No LLM/provider required. Pinned fixture site around 5721,5722,0 (Muldraugh house);
-- all staged world changes are cleaned up on both pass and fail.
BridgeTaskOrdersTrial = BridgeTaskOrdersTrial or {}
local Trial = BridgeTaskOrdersTrial

local TAG = "BRIDGE_TASK_ORDERS"
local PX, PY, PZ = 5721, 5722, 0
local BX, BY = 5720, 5725
local EMPTY_P = { 5718, 5717 }
local TREE_P = { 5717, 5714 }
local PLANT_P = { 5725, 5718 }
local BUSH_P = { 5723, 5728 }
local CLEAN_P = { 5722, 5721 }
local HOME = { x = 5720, y = 5721, z = 0, w = 4, h = 4 }
local HOME_SUPPLY = { x = 5719, y = 5721, z = 0, w = 5, h = 4 }
local HOME_HOUSE = { x = 5715, y = 5721, z = 0, w = 10, h = 8 }
local HOME_BIG = { x = 5713, y = 5708, z = 0, w = 14, h = 26 }
local CORPSE_SPOT = { 5727, 5722, 0, 1, 1 }
local SPAWN_TIMEOUT_MS = 15000
local SCAN_TIMEOUT_MS = 30000
local TOTAL_TIMEOUT_MS = 180000

local CLOTHES = {
    { slot = "hat", full = "Base.Hat_BaseballCap" },
    { slot = "outer", full = "Base.Jacket_Black" },
    { slot = "top", full = "Base.Tshirt_WhiteTINT" },
    { slot = "legs", full = "Base.Trousers" },
    { slot = "shoes", full = "Base.Shoes_TrainerTINT" },
    { slot = "gloves", full = "Base.Gloves_LeatherGloves" },
    { slot = "face", full = "Base.Hat_RagBandanaMask" },
    { slot = "neck", full = "Base.Scarf_White" },
    { slot = "full", full = "Base.Boilersuit" },
}

local JOB_KINDS = { "cleanUp", "clearPlants", "chopTree", "moveCorpses", "openDoors", "closeDoors",
    "openWindows", "closeWindows", "openCurtains", "closeCurtains", "lightsOn", "lightsOff" }

local function logLine(text) print(TAG .. " " .. tostring(text)) end

local function addCheck(state, name, pass, detail)
    state.checks[#state.checks + 1] = { name = name, pass = pass == true }
    logLine(string.format("CHECK name=%s pass=%s detail=%s", tostring(name), pass and "true" or "false", tostring(detail)))
end

local function sayText(key)
    local text = nil
    pcall(function()
        if type(BridgeSpeech) == "table" and type(BridgeSpeech.getSay) == "function" then
            text = BridgeSpeech.getSay(key)
        end
    end)
    if type(text) ~= "string" then return nil end
    return text
end

local function startAction(state)
    state.spoken = {}
    Bridge.lastSpokeText = nil
end

local function speechCount(state, key)
    local t1 = sayText(key)
    if t1 == nil then return 0 end
    local t2 = sayText(key .. "2")
    if t2 == key .. "2" then t2 = nil end
    local n = 0
    for i = 1, #state.spoken do
        local t = state.spoken[i]
        if t == t1 or (t2 ~= nil and t == t2) then n = n + 1 end
    end
    return n
end

local function spokenAny(state, keys)
    for i = 1, #keys do
        if speechCount(state, keys[i]) > 0 then return true, keys[i] end
    end
    return false, nil
end

local function spokenText(state)
    if state.spoken == nil or #state.spoken == 0 then return "" end
    return table.concat(state.spoken, " | ")
end

local function runCmd(text)
    local ok, res = pcall(function() return Bridge.run("0 " .. text) end)
    if not ok then return "error: " .. tostring(res) end
    return tostring(res)
end

local function getBody()
    if Bridge ~= nil and type(Bridge.alive) == "function" then
        local alive = false
        pcall(function() alive = Bridge.alive() == true end)
        if alive then return Bridge.body end
    end
    return nil
end

local function protectPlayer(p)
    if p == nil then return end
    pcall(function() p:setGodMod(true) end)
    pcall(function() p:setInvisible(true) end)
    pcall(function() p:setZombiesDontAttack(true) end)
end

local function teleportPlayer(state, pos, z)
    if state.player == nil or pos == nil then return end
    local zz = z or PZ
    pcall(function() PZHarness.Fixtures.teleportToMiddle(state.player, pos[1], pos[2], zz) end)
    pcall(function()
        state.player:setCurrentSquareFromPosition(pos[1] + 0.5, pos[2] + 0.5, zz)
    end)
end

local function findObj(x, y, z, cls)
    local sq = getCell():getGridSquare(x, y, z)
    if sq == nil then return nil end
    local found = nil
    local function scan(list)
        if found ~= nil or list == nil then return end
        for i = 0, list:size() - 1 do
            local o = list:get(i)
            if o ~= nil and instanceof(o, cls) then found = o return end
        end
    end
    pcall(function() scan(sq:getObjects()) end)
    pcall(function() scan(sq:getSpecialObjects()) end)
    pcall(function() scan(sq:getWorldObjects()) end)
    return found
end

local function addInvItem(state, body, fullType)
    local item = nil
    pcall(function() item = body:getInventory():AddItem(fullType) end)
    if item ~= nil then
        state.addedItems[#state.addedItems + 1] = item
        if type(Bridge.itemsChanged) == "function" then pcall(Bridge.itemsChanged) end
    end
    return item
end

local function removeInvItem(state, item)
    if item == nil then return end
    pcall(function()
        local c = item:getContainer()
        if c ~= nil then c:Remove(item) end
    end)
    if type(Bridge.itemsChanged) == "function" then pcall(Bridge.itemsChanged) end
end

local function addClothing(state, body, fullType)
    local item = nil
    pcall(function() item = body:getInventory():AddItem(fullType) end)
    if item == nil then return nil end
    local loc = nil
    pcall(function() loc = item:getBodyLocation() end)
    if loc ~= nil then pcall(function() body:setWornItem(loc, item, false) end) end
    state.addedItems[#state.addedItems + 1] = item
    return item
end

local function clearWorn(body)
    if body == nil then return end
    pcall(function()
        local worn = body:getWornItems()
        if worn == nil then return end
        for i = worn:size() - 1, 0, -1 do
            local item = worn:getItemByIndex(i)
            if item ~= nil then pcall(function() body:removeWornItem(item) end) end
        end
    end)
end

local function stageAsh(x, y, z)
    local sq = getCell():getGridSquare(x, y, z)
    if sq == nil then return false end
    local ok = pcall(function() sq:addAshes() end)
    if BridgeWorkSelect ~= nil and type(BridgeWorkSelect.clearChunks) == "function" then
        pcall(BridgeWorkSelect.clearChunks)
    end
    return ok
end

local function clearAsh(x, y, z)
    local sq = getCell():getGridSquare(x, y, z)
    if sq == nil then return end
    local doomed = {}
    pcall(function()
        local objs = sq:getObjects()
        for i = 0, objs:size() - 1 do
            local o = objs:get(i)
            if o ~= nil then
                local name = nil
                pcall(function() name = o:getSprite():getName() end)
                if type(name) == "string" and string.find(name, "floors_burnt_01", 1, true) ~= nil then
                    doomed[#doomed + 1] = o
                end
            end
        end
    end)
    for i = 1, #doomed do
        local o = doomed[i]
        pcall(function() triggerEvent("OnObjectAboutToBeRemoved", o) end)
        pcall(function() sq:RemoveTileObject(o) end)
        pcall(function() sq:getObjects():remove(o) end)
        pcall(function() o:removeFromWorld() end)
    end
    if #doomed > 0 then
        pcall(function() sq:RecalcProperties() end)
        pcall(function() sq:RecalcAllWithNeighbours(true) end)
    end
    if BridgeWorkSelect ~= nil and type(BridgeWorkSelect.clearChunks) == "function" then
        pcall(BridgeWorkSelect.clearChunks)
    end
end

local function stageCorpse(state, x, y, z)
    local sq = getCell():getGridSquare(x, y, z)
    if sq == nil then return nil end
    local body = nil
    local ok = pcall(function() body = createRandomDeadBody(sq, 0) end)
    if not ok or body == nil then return nil end
    state.corpses[#state.corpses + 1] = { sq = sq, body = body }
    return body
end

local function clearCorpses(state)
    for i = 1, #state.corpses do
        local rec = state.corpses[i]
        pcall(function() rec.sq:removeCorpse(rec.body, false) end)
    end
    state.corpses = {}
end

local function setDoorOpen(door, want)
    if door == nil then return false end
    local cur = false
    pcall(function() cur = door:IsOpen() == true end)
    if cur ~= want then pcall(function() door:ToggleDoorSilent() end) end
    local now = nil
    pcall(function() now = door:IsOpen() == true end)
    return now == want
end

local function setWindowOpen(state, win, want)
    if win == nil then return false end
    local cur = false
    pcall(function() cur = win:IsOpen() == true end)
    if cur ~= want then pcall(function() win:ToggleWindow(state.player) end) end
    local now = nil
    pcall(function() now = win:IsOpen() == true end)
    return now == want
end

local function setCurtainOpen(curtain, want)
    if curtain == nil then return false end
    local cur = nil
    pcall(function() cur = curtain:IsOpen() == true end)
    if cur ~= want then pcall(function() curtain:ToggleDoorSilent() end) end
    local now = nil
    pcall(function() now = curtain:IsOpen() == true end)
    return now == want
end

local function stripTools(state, body)
    local finders = { "findAxe", "findCleanStainItem", "findAshTool", "findCutTool" }
    for i = 1, #finders do
        local name = finders[i]
        if type(BridgeTask[name]) == "function" then
            for _ = 1, 20 do
                local item = nil
                pcall(function() item = BridgeTask[name](body) end)
                if item == nil then break end
                state.stripped[#state.stripped + 1] = item
                removeInvItem(state, item)
            end
        end
    end
end

local function pinBody(x, y, z)
    local b = getBody()
    if b == nil then return end
    pcall(function()
        b:setX(x + 0.5)
        b:setY(y + 0.5)
        b:setZ(z)
        b:setLastX(x + 0.5)
        b:setLastY(y + 0.5)
        b:setLastZ(z)
        b:setCurrentSquareFromPosition(x + 0.5, y + 0.5, z)
    end)
end

local function invalidateHomeCache()
    if BridgeHomeCache ~= nil and type(BridgeHomeCache.invalidate) == "function" then
        pcall(BridgeHomeCache.invalidate, "test")
    end
    if BridgeWorkSelect ~= nil and type(BridgeWorkSelect.clearChunks) == "function" then
        pcall(BridgeWorkSelect.clearChunks)
    end
end

local function findLootContainer(rect, z)
    local list = nil
    pcall(function()
        list = BridgeWorkSelect.lootTargets({
            x1 = rect.x, y1 = rect.y, x2 = rect.x + rect.w - 1, y2 = rect.y + rect.h - 1, z = z or rect.z or 0,
        }, 80)
    end)
    for i = 1, #(list or {}) do
        local t = list[i]
        if t ~= nil and t.cont ~= nil then return t.cont, t end
    end
    return nil, nil
end

local function containerAdd(state, cont, fullType)
    if cont == nil then return nil end
    local item = nil
    pcall(function() item = cont:AddItem(fullType) end)
    if item ~= nil then
        state.containerItems[#state.containerItems + 1] = item
        invalidateHomeCache()
        if type(Bridge.itemsChanged) == "function" then pcall(Bridge.itemsChanged) end
    end
    return item
end

local function containerRemove(state, item)
    if item == nil then return end
    pcall(function()
        local c = item:getContainer()
        if c ~= nil then c:Remove(item) end
    end)
    invalidateHomeCache()
    if type(Bridge.itemsChanged) == "function" then pcall(Bridge.itemsChanged) end
end

local function containerHasType(cont, typeName)
    local has = false
    if cont == nil then return false end
    pcall(function()
        local items = cont:getItems()
        for i = 0, items:size() - 1 do
            local it = items:get(i)
            if it ~= nil then
                local ty = nil
                pcall(function() ty = it:getType() end)
                if ty == typeName then has = true return end
            end
        end
    end)
    return has
end

local function choresScanReadyAll()
    local armed = false
    pcall(function() armed = BridgeChores.isArmed() == true end)
    local text = ""
    pcall(function() text = tostring(BridgeChores.debugText()) end)
    local needIds = {
        animals = true, troughs = true, tend = true, harvest = true, clean = true, yard = true,
        chop = true, closeWindows = true, closeCurtains = true, corpses = true,
    }
    local checked = 0
    for line in string.gmatch(text, "[^\n]+") do
        local id = string.match(line, "^(%w+) ")
        if id ~= nil and needIds[id] == true then
            local on = string.match(line, "on=(%a+)")
            local kind = string.match(line, "kind=(%S+)")
            if on == "true" and kind ~= nil and kind ~= "-" then
                checked = checked + 1
                if string.find(line, "scan=ready", 1, true) == nil then
                    return false, text
                end
            end
        end
    end
    return armed and checked > 0, text
end

local function stashHomeTools(state)
    if state.stashedHomeItems ~= nil then return end
    state.stashedHomeItems = {}
    local rect = { x1 = HOME_BIG.x, y1 = HOME_BIG.y, x2 = HOME_BIG.x + HOME_BIG.w - 1,
        y2 = HOME_BIG.y + HOME_BIG.h - 1, z = HOME_BIG.z }
    local targets = nil
    pcall(function() targets = BridgeWorkSelect.lootTargets(rect, 80) end)
    local ids = { "axe", "cutTool", "ashTool", "cleanImplement" }
    local seen = {}
    for i = 1, #(targets or {}) do
        local cont = targets[i].cont
        if cont ~= nil and not seen[cont] then
            seen[cont] = true
            local items = nil
            pcall(function() items = cont:getItems() end)
            if items ~= nil then
                local doomed = {}
                for j = 0, items:size() - 1 do
                    local it = items:get(j)
                    if it ~= nil then
                        local match = false
                        for k = 1, #ids do
                            local need = BridgeFetch.BY_ID[ids[k]]
                            local m = false
                            if need ~= nil and need.matches ~= nil then
                                pcall(function() m = need.matches(it) == true end)
                            end
                            if m then match = true break end
                        end
                        if match then doomed[#doomed + 1] = it end
                    end
                end
                for j = 1, #doomed do
                    local it = doomed[j]
                    local ok = false
                    pcall(function()
                        cont:Remove(it)
                        ok = it:getContainer() == nil
                    end)
                    if ok then
                        state.stashedHomeItems[#state.stashedHomeItems + 1] = { item = it, cont = cont }
                    end
                end
            end
        end
    end
    invalidateHomeCache()
end

local function supplyWithdrawSuite(state)
    local b = getBody()
    if b == nil then return end
    if BridgeTask ~= nil and BridgeTask.active == true then pcall(function() BridgeTask.cancel("test") end) end
    runCmd("mode follow")
    runCmd(string.format("home set %d %d %d %d %d", HOME_SUPPLY.x, HOME_SUPPLY.y, HOME_SUPPLY.z, HOME_SUPPLY.w, HOME_SUPPLY.h))
    invalidateHomeCache()
    pinBody(5720, 5722, PZ)
    stripTools(state, b)
    stashHomeTools(state)
    local cont, rec = findLootContainer(HOME_SUPPLY, PZ)
    state.supplyCont = cont
    local recDetail = "none"
    if rec ~= nil then recDetail = string.format("%d,%d", rec.x, rec.y) end
    addCheck(state, "home_supply_container_found", cont ~= nil, "at=" .. recDetail)
    if cont == nil then return end
    local available = false
    pcall(function() available = BridgeFetch.available() == true end)
    addCheck(state, "home_supply_available", available, "available=" .. tostring(available))

    -- jobhere chopTree without any axe anywhere: existing missing-axe refusal
    teleportPlayer(state, TREE_P)
    stripTools(state, b)
    startAction(state)
    local noAxe = runCmd("jobhere chopTree")
    addCheck(state, "jobhere_chop_no_home_supply",
        noAxe == "unavailable" and speechCount(state, "JobNoAxe") == 1 and #state.spoken == 1
            and not (BridgeTask ~= nil and BridgeTask.active == true),
        string.format("res=%s spoken=%s", noAxe, spokenText(state)))

    -- jobhere cleanUp: Broom from home container
    teleportPlayer(state, EMPTY_P)
    stripTools(state, b)
    stageAsh(EMPTY_P[1], EMPTY_P[2], PZ)
    local broom = containerAdd(state, cont, "Base.Broom")
    local foundBroom = nil
    pcall(function() foundBroom = BridgeFetch.findItem("ashTool") end)
    local heldBefore = false
    pcall(function() heldBefore = BridgeTask.findAshTool(b) ~= nil end)
    startAction(state)
    local cleanRes = runCmd("jobhere cleanUp")
    local heldAfter = false
    pcall(function() heldAfter = BridgeTask.findAshTool(b) ~= nil end)
    local movedBroom = broom ~= nil and broom:getContainer() ~= cont
    local activeClean = BridgeTask ~= nil and BridgeTask.active == true and BridgeTask.kind == "cleanUp"
    addCheck(state, "jobhere_clean_home_withdraw",
        cleanRes == "started" and activeClean and foundBroom ~= nil and not heldBefore and heldAfter and movedBroom,
        string.format("res=%s kind=%s found=%s held=%s->%s moved=%s", cleanRes,
            tostring(BridgeTask ~= nil and BridgeTask.kind), tostring(foundBroom ~= nil),
            tostring(heldBefore), tostring(heldAfter), tostring(movedBroom)))
    if BridgeTask ~= nil and BridgeTask.active == true then pcall(function() BridgeTask.cancel("test") end) end
    containerRemove(state, broom)
    clearAsh(EMPTY_P[1], EMPTY_P[2], PZ)

    -- jobhere chopTree: Axe from home container
    teleportPlayer(state, TREE_P)
    stripTools(state, b)
    local axe = containerAdd(state, cont, "Base.Axe")
    local foundAxe = nil
    pcall(function() foundAxe = BridgeFetch.findItem("axe") end)
    startAction(state)
    local chopRes = runCmd("jobhere chopTree")
    local heldAxe = false
    pcall(function() heldAxe = BridgeTask.findAxe(b) ~= nil end)
    local movedAxe = axe ~= nil and axe:getContainer() ~= cont
    local activeChop = BridgeTask ~= nil and BridgeTask.active == true and BridgeTask.kind == "chopTree"
    addCheck(state, "jobhere_chop_home_withdraw",
        chopRes == "started" and activeChop and foundAxe ~= nil and heldAxe and movedAxe,
        string.format("res=%s kind=%s found=%s held=%s moved=%s", chopRes,
            tostring(BridgeTask ~= nil and BridgeTask.kind), tostring(foundAxe ~= nil),
            tostring(heldAxe), tostring(movedAxe)))
    if BridgeTask ~= nil and BridgeTask.active == true then pcall(function() BridgeTask.cancel("test") end) end
    containerRemove(state, axe)

    -- jobhere clearPlants: cut tool (Axe) from home container
    teleportPlayer(state, BUSH_P)
    stripTools(state, b)
    local axe2 = containerAdd(state, cont, "Base.Axe")
    startAction(state)
    local plantRes = runCmd("jobhere clearPlants")
    local heldCut = false
    pcall(function() heldCut = BridgeTask.findCutTool(b) ~= nil end)
    local movedAxe2 = axe2 ~= nil and axe2:getContainer() ~= cont
    local activePlant = BridgeTask ~= nil and BridgeTask.active == true and BridgeTask.kind == "clearPlants"
    addCheck(state, "jobhere_clearPlants_home_withdraw",
        plantRes == "started" and activePlant and heldCut and movedAxe2,
        string.format("res=%s kind=%s cut=%s moved=%s spoken=%s", plantRes,
            tostring(BridgeTask ~= nil and BridgeTask.kind), tostring(heldCut), tostring(movedAxe2),
            spokenText(state)))
    if BridgeTask ~= nil and BridgeTask.active == true then pcall(function() BridgeTask.cancel("test") end) end
    containerRemove(state, axe2)
    clearCorpses(state)
    runCmd("corpsespot clear")
end

local function houseDefRect(x, y, z)
    local sq = getCell():getGridSquare(x, y, z)
    if sq == nil then return nil end
    local b = nil
    pcall(function() b = sq:getBuilding() end)
    local def = nil
    if b ~= nil then pcall(function() def = b:getDef() end) end
    if def == nil then return nil end
    local rect = { z = z }
    pcall(function()
        rect.x = tonumber(def:getX())
        rect.y = tonumber(def:getY())
        rect.w = tonumber(def:getW())
        rect.h = tonumber(def:getH())
        rect.minZ = tonumber(def:getMinLevel())
        rect.maxZ = tonumber(def:getMaxLevel())
        rect.id = tostring(def:getIDString())
    end)
    if rect.x == nil or rect.y == nil or rect.w == nil or rect.h == nil then return nil end
    return rect
end

local function homeHouseSuite(state)
    local b = getBody()
    if b == nil then return end
    if BridgeTask ~= nil and BridgeTask.active == true then pcall(function() BridgeTask.cancel("test") end) end
    -- Draw the home grid over the actual house building footprint (BuildingDef bounds).
    local rect = houseDefRect(PX, PY, PZ)
    local rectOk = rect ~= nil and rect.x ~= nil and rect.w ~= nil and rect.w >= 4 and rect.h >= 4
        and rect.w <= 50 and rect.h <= 50
    addCheck(state, "home_grid_house_def", rectOk, rect ~= nil and string.format(
        "def=%s,%s %sx%s levels=%s..%s id=%s", tostring(rect.x), tostring(rect.y), tostring(rect.w),
        tostring(rect.h), tostring(rect.minZ), tostring(rect.maxZ), tostring(rect.id)) or "no building def at 5721,5722")
    if not rectOk then return end
    local setRes = runCmd(string.format("home set %d %d %d %d %d", rect.x, rect.y, rect.z, rect.w, rect.h))
    invalidateHomeCache()
    local h = nil
    pcall(function() h = BridgeHome.get() end)
    local bld = h ~= nil and h.bld or nil
    local rectMatch = h ~= nil and h.x == rect.x and h.y == rect.y and h.w == rect.w and h.h == rect.h
    local bldMatch = bld ~= nil and (rect.id == nil or tostring(bld) == tostring(rect.id))
    local anchorOk = false
    pcall(function() anchorOk = BridgeHome.anchor(PZ) ~= nil end)
    local containsHouse = false
    pcall(function() containsHouse = BridgeHome.contains(5722, 5721, PZ) == true end)
    pinBody(5720, 5722, PZ)
    local companionInside = false
    pcall(function()
        companionInside = BridgeHome.contains(math.floor(b:getX()), math.floor(b:getY()), math.floor(b:getZ()), 0) == true
    end)
    local setOk = type(setRes) == "string" and string.sub(setRes, 1, 8) == "home set"
        and string.find(setRes, "failed", 1, true) == nil
    addCheck(state, "home_grid_house_set", setOk and rectMatch,
        string.format("res=%s home=%s,%s %sx%s want=%s,%s %sx%s", setRes, tostring(h and h.x), tostring(h and h.y),
            tostring(h and h.w), tostring(h and h.h), rect.x, rect.y, rect.w, rect.h))
    addCheck(state, "home_grid_house_bld", bldMatch, "bld=" .. tostring(bld) .. " def_id=" .. tostring(rect.id))
    addCheck(state, "home_grid_house_anchor", anchorOk, "anchor=" .. tostring(anchorOk))
    addCheck(state, "home_grid_house_contains", containsHouse, "contains_house_square=" .. tostring(containsHouse))
    addCheck(state, "home_grid_house_companion_inside", companionInside, "companion_inside_home=" .. tostring(companionInside))

    teleportPlayer(state, { PX, PY })
    local houseRect = { x = rect.x, y = rect.y, z = rect.z, w = rect.w, h = rect.h }
    local cont, rec = findLootContainer(houseRect, PZ)
    local recDetail = "none"
    if rec ~= nil then recDetail = string.format("%d,%d", rec.x, rec.y) end
    addCheck(state, "home_house_container_found", cont ~= nil, "at=" .. recDetail)
    if cont == nil then return end

    -- user path: at the house inside the home grid, in follow mode, "clean the house"
    stripTools(state, b)
    clearAsh(CLEAN_P[1], CLEAN_P[2], PZ)
    clearAsh(EMPTY_P[1], EMPTY_P[2], PZ)
    stageAsh(CLEAN_P[1], CLEAN_P[2], PZ)
    local broom = containerAdd(state, cont, "Base.Broom")
    local bleach = addInvItem(state, b, "Base.Bleach")
    runCmd("mode follow")
    pcall(function() BridgeChores.debugReset("all") end)
    startAction(state)
    local res = runCmd("chores do clean")
    local active = BridgeTask ~= nil and BridgeTask.active == true and BridgeTask.kind == "cleanUp"
    local modeHome = Bridge.mode == "home"
    local moved = broom ~= nil and broom:getContainer() ~= cont
    addCheck(state, "chores_clean_house_follow_at_home",
        res == "started" and active and modeHome and BridgeTask.chore == false and moved
            and speechCount(state, "NotHome") == 0,
        string.format("res=%s active=%s kind=%s mode=%s chore=%s moved=%s spoken=%s", res, tostring(active),
            tostring(BridgeTask ~= nil and BridgeTask.kind), tostring(Bridge.mode),
            tostring(BridgeTask ~= nil and BridgeTask.chore), tostring(moved), spokenText(state)))
    if BridgeTask ~= nil and BridgeTask.active == true then pcall(function() BridgeChores.debugCancel() end) end
    pcall(function() BridgeChores.debugReset("all") end)
    containerRemove(state, broom)
    removeInvItem(state, bleach)
    clearAsh(CLEAN_P[1], CLEAN_P[2], PZ)

    -- every home-chore order at the house from follow mode must not answer NotHome
    local badOrders, orderDetails = {}, {}
    local homeOrders = { "clean", "yard", "chop", "closeWindows", "closeCurtains", "corpses", "next" }
    for i = 1, #homeOrders do
        local id = homeOrders[i]
        if BridgeTask ~= nil and BridgeTask.active == true then pcall(function() BridgeTask.cancel("test") end) end
        pcall(function() BridgeChores.debugCancel() end)
        pcall(function() BridgeChores.debugReset("all") end)
        pinBody(5720, 5722, PZ)
        runCmd("mode follow")
        startAction(state)
        local orderRes = runCmd("chores do " .. id)
        local saidNotHome = speechCount(state, "NotHome") > 0
        if orderRes == "not home" or saidNotHome then
            badOrders[#badOrders + 1] = id
            orderDetails[#orderDetails + 1] = id .. "=" .. tostring(orderRes) .. "/" .. spokenText(state)
        end
        if BridgeTask ~= nil and BridgeTask.active == true then pcall(function() BridgeTask.cancel("test") end) end
        pcall(function() BridgeChores.debugCancel() end)
        pcall(function() BridgeChores.debugReset("all") end)
    end
    addCheck(state, "house_home_orders_no_not_home", #badOrders == 0,
        #badOrders == 0 and "all " .. #homeOrders .. " orders accepted at home"
            or ("bad=" .. table.concat(orderDetails, "; ")))

    -- order when she is actually outside the home grid still refuses NotHome
    pinBody(5732, 5722, PZ)
    runCmd("mode follow")
    startAction(state)
    local outRes = runCmd("chores do clean")
    local stayedFollow = Bridge.mode == "follow"
    local activeOut = BridgeTask ~= nil and BridgeTask.active == true
    addCheck(state, "chores_clean_house_outside_home_refusal",
        outRes == "not home" and speechCount(state, "NotHome") == 1 and #state.spoken == 1
            and stayedFollow and not activeOut,
        string.format("res=%s mode=%s active=%s spoken=%s", outRes, tostring(Bridge.mode),
            tostring(activeOut), spokenText(state)))
    pinBody(5720, 5722, PZ)
    runCmd("mode follow")
end

local function homeTokenSuite(state)
    local b = getBody()
    if b == nil then return end
    if BridgeTask ~= nil and BridgeTask.active == true then pcall(function() BridgeTask.cancel("test") end) end
    runCmd("mode home")
    runCmd(string.format("home set %d %d %d %d %d", HOME_BIG.x, HOME_BIG.y, HOME_BIG.z, HOME_BIG.w, HOME_BIG.h))
    invalidateHomeCache()
    pinBody(5720, 5722, PZ)
    pcall(function() BridgeChores.debugReset("all") end)
    local cont, rec = findLootContainer(HOME_BIG, PZ)
    state.bigCont = cont
    local recDetail = "none"
    if rec ~= nil then recDetail = string.format("%d,%d", rec.x, rec.y) end
    addCheck(state, "home_big_container_found", cont ~= nil, "at=" .. recDetail)
    if cont == nil then return end

    -- chores do clean with Broom in home container (+ a cleaner for any house stains)
    teleportPlayer(state, EMPTY_P)
    stripTools(state, b)
    clearAsh(EMPTY_P[1], EMPTY_P[2], PZ)
    stageAsh(EMPTY_P[1], EMPTY_P[2], PZ)
    local broom = containerAdd(state, cont, "Base.Broom")
    local bleach = addInvItem(state, b, "Base.Bleach")
    pcall(function() BridgeChores.debugReset("all") end)
    startAction(state)
    local cleanRes = runCmd("chores do clean")
    local activeClean = BridgeTask ~= nil and BridgeTask.active == true and BridgeTask.kind == "cleanUp"
    local movedBroom = broom ~= nil and broom:getContainer() ~= cont
    addCheck(state, "chores_do_clean_home_withdraw",
        cleanRes == "started" and activeClean and BridgeTask.chore == false and movedBroom,
        string.format("res=%s kind=%s chore=%s moved=%s spoken=%s", cleanRes,
            tostring(BridgeTask ~= nil and BridgeTask.kind), tostring(BridgeTask ~= nil and BridgeTask.chore),
            tostring(movedBroom), spokenText(state)))
    if BridgeTask ~= nil and BridgeTask.active == true then BridgeChores.debugCancel() end
    pcall(function() BridgeChores.debugReset("all") end)
    containerRemove(state, broom)
    removeInvItem(state, bleach)
    clearAsh(EMPTY_P[1], EMPTY_P[2], PZ)

    -- chores do yard: Axe from home container
    runCmd("chores on yard")
    stripTools(state, b)
    local axe = containerAdd(state, cont, "Base.Axe")
    pcall(function() BridgeChores.debugReset("all") end)
    startAction(state)
    local yardRes = runCmd("chores do yard")
    local activeYard = BridgeTask ~= nil and BridgeTask.active == true and BridgeTask.kind == "clearPlants"
    local movedAxe = axe ~= nil and axe:getContainer() ~= cont
    addCheck(state, "chores_do_yard_home_withdraw",
        yardRes == "started" and activeYard and BridgeTask.chore == false and movedAxe,
        string.format("res=%s kind=%s chore=%s moved=%s spoken=%s", yardRes,
            tostring(BridgeTask ~= nil and BridgeTask.kind), tostring(BridgeTask ~= nil and BridgeTask.chore),
            tostring(movedAxe), spokenText(state)))
    if BridgeTask ~= nil and BridgeTask.active == true then BridgeChores.debugCancel() end
    pcall(function() BridgeChores.debugReset("all") end)
    containerRemove(state, axe)
    runCmd("chores " .. (state.origYard and "on" or "off") .. " yard")

    -- chores do chop: Axe from home container
    runCmd("chores on chop")
    stripTools(state, b)
    local axe2 = containerAdd(state, cont, "Base.Axe")
    pcall(function() BridgeChores.debugReset("all") end)
    startAction(state)
    local chopRes = runCmd("chores do chop")
    local activeChop = BridgeTask ~= nil and BridgeTask.active == true and BridgeTask.kind == "chopTree"
    local movedAxe2 = axe2 ~= nil and axe2:getContainer() ~= cont
    addCheck(state, "chores_do_chop_home_withdraw",
        chopRes == "started" and activeChop and BridgeTask.chore == false and movedAxe2,
        string.format("res=%s kind=%s chore=%s moved=%s spoken=%s", chopRes,
            tostring(BridgeTask ~= nil and BridgeTask.kind), tostring(BridgeTask ~= nil and BridgeTask.chore),
            tostring(movedAxe2), spokenText(state)))
    if BridgeTask ~= nil and BridgeTask.active == true then BridgeChores.debugCancel() end
    pcall(function() BridgeChores.debugReset("all") end)
    containerRemove(state, axe2)
    runCmd("chores " .. (state.origChop and "on" or "off") .. " chop")

    -- chores do closeWindows (open window inside home rect)
    setWindowOpen(state, state.window, true)
    pcall(function() BridgeChores.debugReset("all") end)
    startAction(state)
    local winRes = runCmd("chores do closeWindows")
    local activeWin = BridgeTask ~= nil and BridgeTask.active == true and BridgeTask.kind == "closeWindows"
    addCheck(state, "chores_do_closeWindows_home",
        winRes == "started" and activeWin and BridgeTask.chore == false,
        string.format("res=%s kind=%s chore=%s spoken=%s", winRes,
            tostring(BridgeTask ~= nil and BridgeTask.kind), tostring(BridgeTask ~= nil and BridgeTask.chore),
            spokenText(state)))
    if BridgeTask ~= nil and BridgeTask.active == true then BridgeChores.debugCancel() end
    pcall(function() BridgeChores.debugReset("all") end)
    setWindowOpen(state, state.window, false)

    -- chores do closeCurtains (toggle option on; open curtain inside home rect)
    runCmd("chores on closeCurtains")
    setCurtainOpen(state.curtainA, true)
    pcall(function() BridgeChores.debugReset("all") end)
    startAction(state)
    local curRes = runCmd("chores do closeCurtains")
    local activeCur = BridgeTask ~= nil and BridgeTask.active == true and BridgeTask.kind == "closeCurtains"
    addCheck(state, "chores_do_closeCurtains_home",
        curRes == "started" and activeCur and BridgeTask.chore == false,
        string.format("res=%s kind=%s chore=%s spoken=%s", curRes,
            tostring(BridgeTask ~= nil and BridgeTask.kind), tostring(BridgeTask ~= nil and BridgeTask.chore),
            spokenText(state)))
    if BridgeTask ~= nil and BridgeTask.active == true then BridgeChores.debugCancel() end
    pcall(function() BridgeChores.debugReset("all") end)
    runCmd("chores off closeCurtains")

    -- chores do corpses (body inside big home; corpse spot outside home and > search margin)
    stageCorpse(state, 5722, 5722, PZ)
    runCmd(string.format("corpsespot set %d %d %d %d %d", CORPSE_SPOT[1], CORPSE_SPOT[2], CORPSE_SPOT[3],
        CORPSE_SPOT[4], CORPSE_SPOT[5]))
    pcall(function() BridgeChores.debugReset("all") end)
    startAction(state)
    local corpRes = runCmd("chores do corpses")
    local activeCorp = BridgeTask ~= nil and BridgeTask.active == true and BridgeTask.kind == "moveCorpses"
    addCheck(state, "chores_do_corpses_home_big",
        corpRes == "started" and activeCorp and BridgeTask.chore == false,
        string.format("res=%s kind=%s chore=%s spoken=%s", corpRes,
            tostring(BridgeTask ~= nil and BridgeTask.kind), tostring(BridgeTask ~= nil and BridgeTask.chore),
            spokenText(state)))
    if BridgeTask ~= nil and BridgeTask.active == true then BridgeChores.debugCancel() end
    pcall(function() BridgeChores.debugReset("all") end)
    clearCorpses(state)
    runCmd("corpsespot clear")

    -- Stage for chores do next: ash in home + Broom in container + cleaner in inventory
    clearAsh(EMPTY_P[1], EMPTY_P[2], PZ)
    stageAsh(EMPTY_P[1], EMPTY_P[2], PZ)
    stripTools(state, b)
    state.nextBroom = containerAdd(state, cont, "Base.Broom")
    state.nextBleach = addInvItem(state, b, "Base.Bleach")
    pcall(function() BridgeChores.debugReset("all") end)
    pcall(function() BridgeChores.debugRescan("all") end)
    pcall(function() BridgeChores.debugCancel() end)
end

local function homeNextSuite(state)
    local b = getBody()
    startAction(state)
    local res = runCmd("chores do next")
    local kind = BridgeTask ~= nil and BridgeTask.kind or nil
    local active = BridgeTask ~= nil and BridgeTask.active == true
    local moved = state.nextBroom ~= nil and state.nextBroom:getContainer() ~= state.bigCont
    addCheck(state, "chores_do_next_home_withdraw",
        res == "started" and active and kind == "cleanUp" and moved,
        string.format("res=%s kind=%s moved=%s spoken=%s", res, tostring(kind), tostring(moved), spokenText(state)))
    if active then BridgeChores.debugCancel() end
    pcall(function() BridgeChores.debugReset("all") end)
    containerRemove(state, state.nextBroom)
    removeInvItem(state, state.nextBleach)
    clearAsh(EMPTY_P[1], EMPTY_P[2], PZ)
end

local function takeoffSuite(state)
    local b = getBody()
    local stagedItems = {}
    local function clearStage()
        pcall(function() b:setPrimaryHandItem(nil) end)
        clearWorn(b)
        for i = 1, #stagedItems do removeInvItem(state, stagedItems[i]) end
        stagedItems = {}
        state.testBat = nil
    end
    local function isWorn(it)
        local eq = false
        pcall(function() eq = b:isEquippedClothing(it) == true end)
        return eq
    end
    local function stageOne(fullType)
        clearStage()
        local item = addClothing(state, b, fullType)
        if item ~= nil then stagedItems[#stagedItems + 1] = item end
        local bat = addInvItem(state, b, "Base.BaseballBat")
        if bat ~= nil then
            stagedItems[#stagedItems + 1] = bat
            pcall(function() b:setPrimaryHandItem(bat) end)
        end
        state.testBat = bat
        return item
    end
    local stageOk = true
    for i = 1, #CLOTHES do
        local it = stageOne(CLOTHES[i].full)
        if it == nil or not isWorn(it) then stageOk = false end
    end
    addCheck(state, "takeoff_stage_items", stageOk, "types=" .. tostring(#CLOTHES))

    for s = 1, #CLOTHES do
        local slot = CLOTHES[s].slot
        local item = stageOne(CLOTHES[s].full)
        local wornBefore = item ~= nil and isWorn(item)
        startAction(state)
        local res = runCmd("takeoff " .. slot)
        local wornAfter = item ~= nil and isWorn(item)
        local batOk = false
        pcall(function() batOk = b:getPrimaryHandItem() == state.testBat end)
        local expected = "takeoff " .. slot .. ": 1 removed"
        local unequipN = speechCount(state, "Unequip")
        addCheck(state, "takeoff_" .. slot,
            wornBefore and res == expected and not wornAfter and batOk and unequipN == 1,
            string.format("res=%s worn_before=%s worn_after=%s bat=%s unequip=%d spoken=%s",
                res, tostring(wornBefore), tostring(wornAfter), tostring(batOk), unequipN, spokenText(state)))
    end

    -- non-matching clothing stays when one slot is removed
    local pairOk = false
    local pairDetail = ""
    local controls = { "Base.Shoes_TrainerTINT", "Base.Gloves_LeatherGloves", "Base.Scarf_White" }
    for i = 1, #controls do
        clearStage()
        local control = addClothing(state, b, controls[i])
        if control ~= nil then stagedItems[#stagedItems + 1] = control end
        local hat = addClothing(state, b, "Base.Hat_BaseballCap")
        if hat ~= nil then stagedItems[#stagedItems + 1] = hat end
        if control ~= nil and hat ~= nil and isWorn(control) and isWorn(hat) then
            startAction(state)
            local res = runCmd("takeoff hat")
            local controlStill = isWorn(control)
            pairOk = res == "takeoff hat: 1 removed" and not isWorn(hat) and controlStill
                and speechCount(state, "Unequip") == 1
            pairDetail = string.format("control=%s res=%s control_still=%s unequip=%d", controls[i], res,
                tostring(controlStill), speechCount(state, "Unequip"))
            break
        end
        pairDetail = "no compatible control with " .. tostring(controls[i])
    end
    addCheck(state, "takeoff_non_matching_untouched", pairOk, pairDetail)

    -- takeoff all: stage every type, count what actually stays worn (location-group exclusivity)
    clearStage()
    local staged = {}
    for i = 1, #CLOTHES do
        local it = addClothing(state, b, CLOTHES[i].full)
        if it ~= nil then
            staged[#staged + 1] = it
            stagedItems[#stagedItems + 1] = it
        end
    end
    local bat = addInvItem(state, b, "Base.BaseballBat")
    if bat ~= nil then
        stagedItems[#stagedItems + 1] = bat
        pcall(function() b:setPrimaryHandItem(bat) end)
    end
    state.testBat = bat
    local wornN = 0
    for i = 1, #staged do if isWorn(staged[i]) then wornN = wornN + 1 end end
    startAction(state)
    local resAll = runCmd("takeoff all")
    local left = 0
    for i = 1, #staged do if isWorn(staged[i]) then left = left + 1 end end
    local batAfter = false
    pcall(function() batAfter = b:getPrimaryHandItem() == state.testBat end)
    local unequipAll = speechCount(state, "Unequip")
    addCheck(state, "takeoff_all",
        wornN >= 2 and resAll == "takeoff all: " .. tostring(wornN) .. " removed" and left == 0 and batAfter
            and unequipAll == wornN,
        string.format("res=%s worn=%d left=%d bat=%s unequip=%d staged=%d", resAll, wornN, left,
            tostring(batAfter), unequipAll, #staged))

    startAction(state)
    local resEmpty = runCmd("takeoff hat")
    addCheck(state, "takeoff_empty_slot",
        resEmpty == "takeoff hat: nothing worn" and speechCount(state, "NothingWorn") == 1 and #state.spoken == 1,
        string.format("res=%s spoken=%s", resEmpty, spokenText(state)))

    startAction(state)
    local resUnknown = runCmd("takeoff unknown")
    local usage = "usage: " .. tostring(BridgeOrders.USAGE.takeoff)
    addCheck(state, "takeoff_unknown_slot",
        resUnknown == usage and #state.spoken == 0,
        string.format("res=%s usage=%s spoken=%d", resUnknown, usage, #state.spoken))
    clearStage()
end

local function fixedSuite(state)
    local b = getBody()
    local origFollow = state.origDoorModes.follow
    local origWork = state.origDoorModes.work
    local cases = {
        { "follow", "off" }, { "follow", "opened" }, { "follow", "all" },
        { "work", "off" }, { "work", "opened" }, { "work", "all" },
    }
    for i = 1, #cases do
        local which, mode = cases[i][1], cases[i][2]
        startAction(state)
        local res = runCmd("autoclose " .. which .. " " .. mode)
        local stored = nil
        if which == "follow" then stored = BridgeData.followDoorModeOf(Bridge.store)
        else stored = BridgeData.workDoorModeOf(Bridge.store) end
        local prevFollow = Bridge.follow
        Bridge.follow = (which == "follow")
        local dc = nil
        pcall(function() dc = BridgeMove.doorCloseMode() end)
        Bridge.follow = prevFollow
        addCheck(state, "autoclose_" .. which .. "_" .. mode,
            stored == mode and dc == mode and #state.spoken == 0,
            string.format("res=%s stored=%s doorCloseMode=%s spoken=%d", res, tostring(stored),
                tostring(dc), #state.spoken))
    end

    -- weapon off: nothing assigned then staged assignment
    if BridgeWeapon ~= nil and type(BridgeWeapon.assigned) == "function" then
        local cur = nil
        pcall(function() cur = BridgeWeapon.assigned(b) end)
        if cur ~= nil then runCmd("weapon off") end
        startAction(state)
        local noneRes = runCmd("weapon off")
        addCheck(state, "weapon_off_none", string.find(noneRes, "nothing assigned", 1, true) ~= nil and #state.spoken == 0,
            string.format("res=%s spoken=%d", noneRes, #state.spoken))
        local bat = addInvItem(state, b, "Base.BaseballBat")
        local assignRes = runCmd("weapon Base.BaseballBat")
        local assignedOk = false
        pcall(function() assignedOk = BridgeWeapon.assigned(b) ~= nil end)
        startAction(state)
        local offRes = runCmd("weapon off")
        local cleared = false
        pcall(function() cleared = BridgeWeapon.assigned(b) == nil end)
        addCheck(state, "weapon_off_assigned",
            assignedOk and cleared and #state.spoken == 0 and string.find(offRes, "weapon off: ", 1, true) ~= nil,
            string.format("assign=%s assigned=%s off=%s cleared=%s spoken=%d", assignRes, tostring(assignedOk),
                offRes, tostring(cleared), #state.spoken))
        removeInvItem(state, bat)
    end

    if BridgeGunfight ~= nil and type(BridgeGunfight.unassign) == "function" then
        startAction(state)
        local noneRes = runCmd("gun off")
        addCheck(state, "gun_off_none", string.find(noneRes, "gun off: ", 1, true) ~= nil and #state.spoken == 0,
            string.format("res=%s spoken=%d", noneRes, #state.spoken))
        local gun = addInvItem(state, b, "Base.Pistol")
        local assignRes = runCmd("gun Base.Pistol")
        local assignedOk = false
        pcall(function() assignedOk = BridgeGunfight.assignedItem(b) ~= nil end)
        startAction(state)
        local offRes = runCmd("gun off")
        local cleared = false
        pcall(function() cleared = BridgeGunfight.assignedItem(b) == nil end)
        addCheck(state, "gun_off_assigned",
            assignedOk and cleared and #state.spoken == 0 and string.find(offRes, "gun off: ", 1, true) ~= nil,
            string.format("assign=%s assigned=%s off=%s cleared=%s spoken=%d", assignRes, tostring(assignedOk),
                offRes, tostring(cleared), #state.spoken))
        removeInvItem(state, gun)
    end

    startAction(state)
    local readRes = runCmd("read stop")
    addCheck(state, "read_stop_result", readRes == "read stop: not reading" and #state.spoken == 0,
        string.format("res=%s spoken=%d", readRes, #state.spoken))
end

local function jobhereEmptyAndUsage(state)
    teleportPlayer(state, EMPTY_P)
    startAction(state)
    local u1 = runCmd("jobhere unknown")
    local u2 = runCmd("jobhere lootArea")
    local usage = "usage: " .. tostring(BridgeOrders.USAGE.jobhere)
    addCheck(state, "jobhere_usage", u1 == usage and u2 == usage and #state.spoken == 0
        and not (BridgeTask ~= nil and BridgeTask.active == true),
        string.format("u1=%s u2=%s spoken=%d", u1, u2, #state.spoken))

    for i = 1, #JOB_KINDS do
        local kind = JOB_KINDS[i]
        local def = BridgeWorkSelect.kinds[kind]
        startAction(state)
        local res = runCmd("jobhere " .. kind)
        local n = def ~= nil and speechCount(state, def.noneSay) or 0
        local active = BridgeTask ~= nil and BridgeTask.active == true
        if active then pcall(function() BridgeTask.cancel("test") end) end
        addCheck(state, "jobhere_empty_" .. kind,
            res == "no targets" and n == 1 and #state.spoken == 1 and not active,
            string.format("res=%s noneSay=%s count=%d spoken=%d", res,
                tostring(def ~= nil and def.noneSay), n, #state.spoken))
    end

    -- over-cap: 41 dead bodies on the EMPTY square exceed MAX_CORPSES (40)
    for _ = 1, 41 do stageCorpse(state, EMPTY_P[1], EMPTY_P[2], PZ) end
    startAction(state)
    local capRes = runCmd("jobhere moveCorpses")
    addCheck(state, "jobhere_too_big",
        capRes == "too big" and speechCount(state, "JobTooBig") == 1
            and not (BridgeTask ~= nil and BridgeTask.active == true),
        string.format("res=%s spoken=%s", capRes, spokenText(state)))
    clearCorpses(state)

    -- disabled kind refusal
    local prevEnabled = BridgeTask.CLEANING_ENABLED
    BridgeTask.CLEANING_ENABLED = 0
    startAction(state)
    local disRes = runCmd("jobhere cleanUp")
    BridgeTask.CLEANING_ENABLED = prevEnabled
    addCheck(state, "jobhere_disabled",
        disRes == "disabled" and speechCount(state, "NotAvailable") == 1
            and not (BridgeTask ~= nil and BridgeTask.active == true),
        string.format("res=%s spoken=%s", disRes, spokenText(state)))
end

local function jobhereHouseTests(state)
    local b = getBody()
    -- cleanUp positive at CLEAN_P (box excludes the natural stain at 5719,5720)
    teleportPlayer(state, CLEAN_P)
    stageAsh(CLEAN_P[1], CLEAN_P[2], PZ)
    local broom = addInvItem(state, b, "Base.Broom")
    startAction(state)
    local cleanRes = runCmd("jobhere cleanUp")
    local activeClean = BridgeTask ~= nil and BridgeTask.active == true and BridgeTask.kind == "cleanUp"
    addCheck(state, "jobhere_start_cleanUp", cleanRes == "started" and activeClean,
        string.format("res=%s active=%s kind=%s spoken=%s", cleanRes, tostring(BridgeTask ~= nil and BridgeTask.active == true),
            tostring(BridgeTask ~= nil and BridgeTask.kind), spokenText(state)))
    -- busy: another jobhere while cleanUp runs
    startAction(state)
    local busyRes = runCmd("jobhere lightsOff")
    local stillClean = BridgeTask ~= nil and BridgeTask.active == true and BridgeTask.kind == "cleanUp"
    addCheck(state, "jobhere_busy",
        busyRes == "busy" and speechCount(state, "Busy") == 1 and stillClean,
        string.format("res=%s spoken=%s still_clean=%s", busyRes, spokenText(state), tostring(stillClean)))
    if BridgeTask ~= nil and BridgeTask.active == true then pcall(function() BridgeTask.cancel("test") end) end
    removeInvItem(state, broom)
    clearAsh(CLEAN_P[1], CLEAN_P[2], PZ)

    -- cleanUp without tool: existing missing-supply speech, no task
    teleportPlayer(state, CLEAN_P)
    stageAsh(CLEAN_P[1], CLEAN_P[2], PZ)
    startAction(state)
    local missRes = runCmd("jobhere cleanUp")
    local missSpoke = #state.spoken >= 1 and spokenText(state) ~= ""
    addCheck(state, "jobhere_cleanUp_missing_tool",
        missRes == "unavailable" and missSpoke and #state.spoken == 1
            and not (BridgeTask ~= nil and BridgeTask.active == true),
        string.format("res=%s spoken=%s", missRes, spokenText(state)))
    clearAsh(CLEAN_P[1], CLEAN_P[2], PZ)

    -- chopTree without axe -> JobNoAxe
    teleportPlayer(state, TREE_P)
    startAction(state)
    local chopMiss = runCmd("jobhere chopTree")
    addCheck(state, "jobhere_chop_missing_axe",
        chopMiss == "unavailable" and speechCount(state, "JobNoAxe") == 1 and #state.spoken == 1
            and not (BridgeTask ~= nil and BridgeTask.active == true),
        string.format("res=%s spoken=%s", chopMiss, spokenText(state)))

    -- chopTree positive with axe
    local axe = addInvItem(state, b, "Base.Axe")
    startAction(state)
    local chopRes = runCmd("jobhere chopTree")
    local chopOk = BridgeTask ~= nil and BridgeTask.active == true and BridgeTask.kind == "chopTree"
    addCheck(state, "jobhere_start_chopTree", chopRes == "started" and chopOk,
        string.format("res=%s active=%s kind=%s", chopRes, tostring(BridgeTask ~= nil and BridgeTask.active == true),
            tostring(BridgeTask ~= nil and BridgeTask.kind)))
    if BridgeTask ~= nil and BridgeTask.active == true then pcall(function() BridgeTask.cancel("test") end) end

    -- clearPlants bush without cut tool -> JobNeedCutTool (or partial grass speech)
    teleportPlayer(state, BUSH_P)
    removeInvItem(state, axe)
    startAction(state)
    local bushMiss = runCmd("jobhere clearPlants")
    local okBush = (bushMiss == "unavailable" and #state.spoken == 1
            and (speechCount(state, "JobNeedCutTool") == 1 or speechCount(state, "JobNoSupplies") == 1))
        or (bushMiss == "started" and BridgeTask ~= nil and BridgeTask.active == true
            and (speechCount(state, "JobNeedCutTool") == 1 or speechCount(state, "JobStartNeedCutTool") == 1))
    addCheck(state, "jobhere_clearPlants_missing_tool", okBush,
        string.format("res=%s spoken=%s", bushMiss, spokenText(state)))
    if BridgeTask ~= nil and BridgeTask.active == true then pcall(function() BridgeTask.cancel("test") end) end

    -- clearPlants positive at PLANT_P with axe
    axe = addInvItem(state, b, "Base.Axe")
    teleportPlayer(state, PLANT_P)
    startAction(state)
    local plantRes = runCmd("jobhere clearPlants")
    local plantOk = BridgeTask ~= nil and BridgeTask.active == true and BridgeTask.kind == "clearPlants"
    addCheck(state, "jobhere_start_clearPlants", plantRes == "started" and plantOk,
        string.format("res=%s active=%s kind=%s", plantRes, tostring(BridgeTask ~= nil and BridgeTask.active == true),
            tostring(BridgeTask ~= nil and BridgeTask.kind)))
    if BridgeTask ~= nil and BridgeTask.active == true then pcall(function() BridgeTask.cancel("test") end) end
    removeInvItem(state, axe)

    -- moveCorpses without spot -> NoCorpsePile; with spot -> start
    teleportPlayer(state, { PX, PY })
    runCmd("corpsespot clear")
    stageCorpse(state, 5722, 5722, PZ)
    startAction(state)
    local noPileRes = runCmd("jobhere moveCorpses")
    addCheck(state, "jobhere_moveCorpses_no_pile",
        noPileRes == "no corpse pile" and speechCount(state, "NoCorpsePile") == 1 and #state.spoken == 1
            and not (BridgeTask ~= nil and BridgeTask.active == true),
        string.format("res=%s spoken=%s", noPileRes, spokenText(state)))
    runCmd(string.format("corpsespot set %d %d %d %d %d", CORPSE_SPOT[1], CORPSE_SPOT[2], CORPSE_SPOT[3],
        CORPSE_SPOT[4], CORPSE_SPOT[5]))
    startAction(state)
    local corpseRes = runCmd("jobhere moveCorpses")
    local corpseOk = BridgeTask ~= nil and BridgeTask.active == true and BridgeTask.kind == "moveCorpses"
    addCheck(state, "jobhere_start_moveCorpses", corpseRes == "started" and corpseOk,
        string.format("res=%s active=%s kind=%s", corpseRes, tostring(BridgeTask ~= nil and BridgeTask.active == true),
            tostring(BridgeTask ~= nil and BridgeTask.kind)))
    if BridgeTask ~= nil and BridgeTask.active == true then pcall(function() BridgeTask.cancel("test") end) end

    -- doors / windows / curtains / lights positive starts at house player position
    teleportPlayer(state, { PX, PY })
    local door, win = state.door, state.window
    local curtainA, curtainB = state.curtainA, state.curtainB

    setDoorOpen(door, false)
    if door ~= nil then
        pcall(function() door:setLocked(false) end)
        pcall(function() door:setLockedByKey(false) end)
    end
    startAction(state)
    local odRes = runCmd("jobhere openDoors")
    addCheck(state, "jobhere_start_openDoors",
        odRes == "started" and BridgeTask ~= nil and BridgeTask.active == true and BridgeTask.kind == "openDoors",
        string.format("res=%s spoken=%s kind=%s", odRes, spokenText(state), tostring(BridgeTask ~= nil and BridgeTask.kind)))
    if BridgeTask ~= nil and BridgeTask.active == true then pcall(function() BridgeTask.cancel("test") end) end

    setDoorOpen(door, true)
    startAction(state)
    local cdRes = runCmd("jobhere closeDoors")
    addCheck(state, "jobhere_start_closeDoors",
        cdRes == "started" and BridgeTask ~= nil and BridgeTask.active == true and BridgeTask.kind == "closeDoors",
        string.format("res=%s spoken=%s kind=%s", cdRes, spokenText(state), tostring(BridgeTask ~= nil and BridgeTask.kind)))
    if BridgeTask ~= nil and BridgeTask.active == true then pcall(function() BridgeTask.cancel("test") end) end
    setDoorOpen(door, false)

    setWindowOpen(state, win, false)
    startAction(state)
    local owRes = runCmd("jobhere openWindows")
    addCheck(state, "jobhere_start_openWindows",
        owRes == "started" and BridgeTask ~= nil and BridgeTask.active == true and BridgeTask.kind == "openWindows",
        string.format("res=%s spoken=%s kind=%s", owRes, spokenText(state), tostring(BridgeTask ~= nil and BridgeTask.kind)))
    if BridgeTask ~= nil and BridgeTask.active == true then pcall(function() BridgeTask.cancel("test") end) end

    setWindowOpen(state, win, true)
    startAction(state)
    local cwRes = runCmd("jobhere closeWindows")
    addCheck(state, "jobhere_start_closeWindows",
        cwRes == "started" and BridgeTask ~= nil and BridgeTask.active == true and BridgeTask.kind == "closeWindows",
        string.format("res=%s spoken=%s kind=%s", cwRes, spokenText(state), tostring(BridgeTask ~= nil and BridgeTask.kind)))
    if BridgeTask ~= nil and BridgeTask.active == true then pcall(function() BridgeTask.cancel("test") end) end
    setWindowOpen(state, win, false)

    setCurtainOpen(curtainA, true)
    setCurtainOpen(curtainB, true)
    startAction(state)
    local ccRes = runCmd("jobhere closeCurtains")
    addCheck(state, "jobhere_start_closeCurtains",
        ccRes == "started" and BridgeTask ~= nil and BridgeTask.active == true and BridgeTask.kind == "closeCurtains",
        string.format("res=%s spoken=%s kind=%s", ccRes, spokenText(state), tostring(BridgeTask ~= nil and BridgeTask.kind)))
    if BridgeTask ~= nil and BridgeTask.active == true then pcall(function() BridgeTask.cancel("test") end) end

    setCurtainOpen(curtainA, false)
    setCurtainOpen(curtainB, false)
    startAction(state)
    local ocRes = runCmd("jobhere openCurtains")
    addCheck(state, "jobhere_start_openCurtains",
        ocRes == "started" and BridgeTask ~= nil and BridgeTask.active == true and BridgeTask.kind == "openCurtains",
        string.format("res=%s spoken=%s kind=%s", ocRes, spokenText(state), tostring(BridgeTask ~= nil and BridgeTask.kind)))
    if BridgeTask ~= nil and BridgeTask.active == true then pcall(function() BridgeTask.cancel("test") end) end

    local box = { x1 = PX - 2, y1 = PY - 2, x2 = PX + 2, y2 = PY + 2, z = PZ }
    if state.lightOffObj ~= nil then pcall(function() state.lightOffObj:setActivated(true) end) end
    local nOn, nOff = 0, 0
    pcall(function() nOn = #BridgeWorkSelect.lightsIn(box, "open") end)
    pcall(function() nOff = #BridgeWorkSelect.lightsIn(box, "close") end)

    startAction(state)
    local loRes = runCmd("jobhere lightsOff")
    addCheck(state, "jobhere_start_lightsOff",
        loRes == "started" and BridgeTask ~= nil and BridgeTask.active == true and BridgeTask.kind == "lightsOff",
        string.format("res=%s spoken=%s kind=%s nOn=%d nOff=%d", loRes, spokenText(state),
            tostring(BridgeTask ~= nil and BridgeTask.kind), nOn, nOff))
    if BridgeTask ~= nil and BridgeTask.active == true then pcall(function() BridgeTask.cancel("test") end) end

    if state.lightOnObj ~= nil then pcall(function() state.lightOnObj:setActivated(false) end) end
    nOn, nOff = 0, 0
    pcall(function() nOn = #BridgeWorkSelect.lightsIn(box, "open") end)
    pcall(function() nOff = #BridgeWorkSelect.lightsIn(box, "close") end)
    startAction(state)
    local liRes = runCmd("jobhere lightsOn")
    addCheck(state, "jobhere_start_lightsOn",
        liRes == "started" and BridgeTask ~= nil and BridgeTask.active == true and BridgeTask.kind == "lightsOn",
        string.format("res=%s spoken=%s kind=%s nOn=%d nOff=%d", liRes, spokenText(state),
            tostring(BridgeTask ~= nil and BridgeTask.kind), nOn, nOff))
    if BridgeTask ~= nil and BridgeTask.active == true then pcall(function() BridgeTask.cancel("test") end) end

    -- locked door refusal (only if locking the fixture door actually blocks preflight)
    if door ~= nil then
        local wasLocked = nil
        pcall(function() wasLocked = door:isLocked() end)
        pcall(function() door:setLocked(true) end)
        startAction(state)
        local lockRes = runCmd("jobhere openDoors")
        local lockedSpoke = speechCount(state, "JobDoorLocked") == 1
        local taskActive = BridgeTask ~= nil and BridgeTask.active == true
        if taskActive then pcall(function() BridgeTask.cancel("test") end) end
        pcall(function() door:setLocked(wasLocked == true) end)
        local lockedOk = (lockRes == "started" and taskActive)
            or (lockRes == "unavailable" and not taskActive and lockedSpoke)
        addCheck(state, "jobhere_door_locked", lockedOk,
            string.format("res=%s spoken=%s locked_spoke=%s applicable=%s", lockRes, spokenText(state),
                tostring(lockedSpoke), tostring(lockRes == "unavailable")))
    end
end

local function choresPreHome(state)
    runCmd("mode follow")
    startAction(state)
    local res = runCmd("chores do clean")
    addCheck(state, "chores_do_not_home",
        res == "not home" and speechCount(state, "NotHome") == 1 and #state.spoken == 1
            and not (BridgeTask ~= nil and BridgeTask.active == true),
        string.format("res=%s spoken=%s", res, spokenText(state)))
end

local function setupHomeForScan(state)
    local b = getBody()
    runCmd(string.format("home set %d %d %d %d %d", HOME.x, HOME.y, HOME.z, HOME.w, HOME.h))
    stageAsh(CLEAN_P[1], CLEAN_P[2], PZ)
    state.broom = addInvItem(state, b, "Base.Broom")
    runCmd("mode home")
    -- keep the automatic chore decision from racing the explicit "chores do" checks
    pcall(function() BridgeChores.debugCancel() end)
end

local function scanReady(state)
    local armed = false
    pcall(function() armed = BridgeChores.isArmed() == true end)
    local line = ""
    pcall(function() line = tostring(BridgeChores.debugLine("clean")) end)
    return armed and string.find(line, "scan=ready", 1, true) ~= nil, line
end

local function choresSuite1(state)
    local b = getBody()
    if BridgeTask ~= nil and BridgeTask.active == true then pcall(function() BridgeTask.cancel("test") end) end
    -- no targets in home rect (no ash, no natural stains in HOME rect)
    clearAsh(CLEAN_P[1], CLEAN_P[2], PZ)
    startAction(state)
    local noRes = runCmd("chores do clean")
    addCheck(state, "chores_do_no_targets",
        noRes == "no targets" and speechCount(state, "JobNoStains") == 1 and #state.spoken == 1
            and not (BridgeTask ~= nil and BridgeTask.active == true),
        string.format("res=%s spoken=%s", noRes, spokenText(state)))

    -- corpses without corpse pile
    runCmd("corpsespot clear")
    stageCorpse(state, 5722, 5722, PZ)
    startAction(state)
    local npRes = runCmd("chores do corpses")
    addCheck(state, "chores_do_corpses_no_pile",
        npRes == "no corpse pile" and speechCount(state, "NoCorpsePile") == 1 and #state.spoken == 1
            and not (BridgeTask ~= nil and BridgeTask.active == true),
        string.format("res=%s spoken=%s", npRes, spokenText(state)))

    -- corpses with spot -> starts moveCorpses
    runCmd(string.format("corpsespot set %d %d %d %d %d", CORPSE_SPOT[1], CORPSE_SPOT[2], CORPSE_SPOT[3],
        CORPSE_SPOT[4], CORPSE_SPOT[5]))
    startAction(state)
    local cRes = runCmd("chores do corpses")
    local cActive = BridgeTask ~= nil and BridgeTask.active == true and BridgeTask.kind == "moveCorpses"
        and BridgeTask.chore == false
    addCheck(state, "chores_do_corpses_start", cRes == "started" and cActive,
        string.format("res=%s active=%s kind=%s chore=%s", cRes, tostring(BridgeTask ~= nil and BridgeTask.active == true),
            tostring(BridgeTask ~= nil and BridgeTask.kind), tostring(BridgeTask ~= nil and BridgeTask.chore)))
    if BridgeTask ~= nil and BridgeTask.active == true then BridgeChores.debugCancel() end
    BridgeChores.debugReset("corpses")
    clearCorpses(state)
    runCmd("corpsespot clear")

    -- clean positive with ash + broom, chore=false, quiet=false
    stageAsh(CLEAN_P[1], CLEAN_P[2], PZ)
    startAction(state)
    local startRes = runCmd("chores do clean")
    local startOk = BridgeTask ~= nil and BridgeTask.active == true and BridgeTask.kind == "cleanUp"
        and BridgeTask.chore == false
    local startSpoke = #state.spoken >= 1
    addCheck(state, "chores_do_clean_start",
        startRes == "started" and startOk and startSpoke,
        string.format("res=%s active=%s kind=%s chore=%s spoken=%s", startRes,
            tostring(BridgeTask ~= nil and BridgeTask.active == true), tostring(BridgeTask ~= nil and BridgeTask.kind),
            tostring(BridgeTask ~= nil and BridgeTask.chore), spokenText(state)))
    local jobBefore = BridgeTask ~= nil and BridgeTask.jobId or nil

    -- already doing while running
    startAction(state)
    local dupRes = runCmd("chores do clean")
    local stillSame = BridgeTask ~= nil and BridgeTask.active == true and BridgeTask.kind == "cleanUp"
        and BridgeTask.jobId == jobBefore
    addCheck(state, "chores_do_already_doing",
        dupRes == "already running" and speechCount(state, "AlreadyDoing") == 1 and #state.spoken == 1 and stillSame,
        string.format("res=%s spoken=%s same=%s", dupRes, spokenText(state), tostring(stillSame)))

    -- cancel via debugCancel: records manual-stop cooldown side effect
    local cancelRes = nil
    pcall(function() cancelRes = BridgeChores.debugCancel() end)
    local cdLeft = 0
    pcall(function() cdLeft = tonumber(BridgeChores.cooldownLeft("clean")) or 0 end)
    local running = nil
    pcall(function() running = BridgeChores.isRunning() == true end)
    addCheck(state, "chores_cancel_cooldown_side_effect",
        cancelRes == "cancelled" and running == false and cdLeft > 0,
        string.format("res=%s running=%s cooldown_h=%.2f", tostring(cancelRes), tostring(running), cdLeft))
    BridgeChores.debugReset("clean")
    if BridgeTask ~= nil and BridgeTask.active == true then pcall(function() BridgeTask.cancel("test") end) end

    -- missing tool: remove broom, ash staged
    clearAsh(CLEAN_P[1], CLEAN_P[2], PZ)
    stageAsh(CLEAN_P[1], CLEAN_P[2], PZ)
    removeInvItem(state, state.broom)
    startAction(state)
    local missRes = runCmd("chores do clean")
    addCheck(state, "chores_do_clean_missing_tool",
        missRes == "unavailable" and #state.spoken == 1 and spokenText(state) ~= ""
            and not (BridgeTask ~= nil and BridgeTask.active == true),
        string.format("res=%s spoken=%s", missRes, spokenText(state)))
    state.broom = addInvItem(state, b, "Base.Broom")

    -- chore disabled -> NotAvailable
    runCmd("chores off clean")
    startAction(state)
    local disRes = runCmd("chores do clean")
    runCmd("chores on clean")
    addCheck(state, "chores_do_disabled",
        disRes == "chore off" and speechCount(state, "NotAvailable") == 1 and #state.spoken == 1
            and not (BridgeTask ~= nil and BridgeTask.active == true),
        string.format("res=%s spoken=%s", disRes, spokenText(state)))

    -- chores do next while scan not ready -> Busy
    pcall(function() BridgeChores.debugRescan("all") end)
    startAction(state)
    local scanRes = runCmd("chores do next")
    addCheck(state, "chores_do_next_scanning",
        scanRes == "scanning" and speechCount(state, "Busy") == 1 and #state.spoken == 1
            and not (BridgeTask ~= nil and BridgeTask.active == true),
        string.format("res=%s spoken=%s", scanRes, spokenText(state)))
    -- keep ash staged for the scan-ready wait; reset failures/cooldowns and hold auto decisions
    if BridgeTask ~= nil and BridgeTask.active == true then pcall(function() BridgeTask.cancel("test") end) end
    BridgeChores.debugReset("all")
    pcall(function() BridgeChores.debugCancel() end)
end

local function choresSuite2(state)
    -- scan is ready again; clean is a candidate (ash + broom)
    clearAsh(CLEAN_P[1], CLEAN_P[2], PZ)
    stageAsh(CLEAN_P[1], CLEAN_P[2], PZ)
    BridgeChores.debugReset("all")
    local preLine = ""
    pcall(function() preLine = tostring(BridgeChores.debugLine("clean")) end)
    logLine("STAGE pre_next " .. preLine .. " mode=" .. tostring(Bridge.mode)
        .. " status=" .. tostring(BridgeChores.statusText()))
    startAction(state)
    local nextRes = runCmd("chores do next")
    local ok = BridgeTask ~= nil and BridgeTask.active == true and BridgeTask.kind == "cleanUp"
    addCheck(state, "chores_do_next_start", nextRes == "started" and ok,
        string.format("res=%s active=%s kind=%s spoken=%s", nextRes,
            tostring(BridgeTask ~= nil and BridgeTask.active == true), tostring(BridgeTask ~= nil and BridgeTask.kind),
            spokenText(state)))
    if BridgeTask ~= nil and BridgeTask.active == true then BridgeChores.debugCancel() end
    BridgeChores.debugReset("all")

    clearAsh(CLEAN_P[1], CLEAN_P[2], PZ)
    pcall(function() BridgeChores.debugRescan("all") end)
    pcall(function() BridgeChores.debugCancel() end)
end

local function choresSuite3(state)
    startAction(state)
    local noneRes = runCmd("chores do next")
    addCheck(state, "chores_do_next_nothing_to_do",
        noneRes == "no candidates" and speechCount(state, "NothingToDo") == 1 and #state.spoken == 1
            and not (BridgeTask ~= nil and BridgeTask.active == true),
        string.format("res=%s spoken=%s", noneRes, spokenText(state)))
end

local function cleanup(state)
    if state.cleaned then return end
    state.cleaned = true
    if BridgeTask ~= nil and BridgeTask.active == true then pcall(function() BridgeTask.cancel("test") end) end
    if BridgeChores ~= nil then
        pcall(function() BridgeChores.debugCancel() end)
        pcall(function() BridgeChores.debugReset("all") end)
    end
    clearCorpses(state)
    clearAsh(CLEAN_P[1], CLEAN_P[2], PZ)
    clearAsh(PX, PY, PZ)
    clearAsh(EMPTY_P[1], EMPTY_P[2], PZ)
    runCmd("corpsespot clear")
    runCmd("chores on clean")
    if state.origCloseCurtains ~= nil then
        runCmd("chores " .. (state.origCloseCurtains and "on" or "off") .. " closeCurtains")
    end
    if state.origYard ~= nil then
        runCmd("chores " .. (state.origYard and "on" or "off") .. " yard")
    end
    if state.origChop ~= nil then
        runCmd("chores " .. (state.origChop and "on" or "off") .. " chop")
    end
    runCmd("home clear")
    runCmd("mode follow")
    for i = 1, #state.addedItems do removeInvItem(state, state.addedItems[i]) end
    state.addedItems = {}
    if state.containerItems ~= nil then
        for i = 1, #state.containerItems do containerRemove(state, state.containerItems[i]) end
        state.containerItems = {}
    end
    if state.stashedHomeItems ~= nil then
        for i = 1, #state.stashedHomeItems do
            local rec = state.stashedHomeItems[i]
            if rec.item ~= nil and rec.cont ~= nil then
                pcall(function() rec.cont:AddItem(rec.item) end)
            end
        end
        state.stashedHomeItems = {}
        invalidateHomeCache()
    end
    local b = getBody()
    if state.stripped ~= nil then
        for i = 1, #state.stripped do
            local it = state.stripped[i]
            if it ~= nil and b ~= nil then
                local c = nil
                pcall(function() c = it:getContainer() end)
                if c == nil then pcall(function() b:getInventory():AddItem(it) end) end
            end
        end
    end
    if b ~= nil then
        clearWorn(b)
        for i = 1, #state.origWorn do
            local rec = state.origWorn[i]
            if rec.item ~= nil then
                local loc = rec.loc
                if loc == nil then pcall(function() loc = rec.item:getBodyLocation() end) end
                if loc ~= nil then pcall(function() b:setWornItem(loc, rec.item, false) end) end
            end
        end
        pcall(function() b:setPrimaryHandItem(state.origPrimary) end)
        pcall(function() b:setSecondaryHandItem(state.origSecondary) end)
    end
    if state.door ~= nil and state.doorOrig ~= nil then setDoorOpen(state.door, state.doorOrig) end
    if state.door ~= nil then
        if state.doorLockedOrig ~= nil then
            pcall(function() state.door:setLocked(state.doorLockedOrig == true) end)
        end
        if state.doorLockedByKeyOrig ~= nil then
            pcall(function() state.door:setLockedByKey(state.doorLockedByKeyOrig == true) end)
        end
    end
    if state.window ~= nil and state.windowOrig ~= nil then setWindowOpen(state, state.window, state.windowOrig) end
    if state.curtainA ~= nil and state.curtainAOrig ~= nil then setCurtainOpen(state.curtainA, state.curtainAOrig) end
    if state.curtainB ~= nil and state.curtainBOrig ~= nil then setCurtainOpen(state.curtainB, state.curtainBOrig) end
    if state.lightOnObj ~= nil and state.lightOnOrig ~= nil then
        pcall(function() state.lightOnObj:setActivated(state.lightOnOrig) end)
    end
    if state.lightOffObj ~= nil and state.lightOffOrig ~= nil then
        pcall(function() state.lightOffObj:setActivated(state.lightOffOrig) end)
    end
    if state.origDoorModes ~= nil then
        runCmd("autoclose follow " .. tostring(state.origDoorModes.follow))
        runCmd("autoclose work " .. tostring(state.origDoorModes.work))
    end
    if state.origHome ~= nil then
        runCmd(string.format("home set %d %d %d %d %d", state.origHome.x, state.origHome.y,
            tonumber(state.origHome.z) or 0, state.origHome.w, state.origHome.h))
    end
    if state.origSpot ~= nil then
        runCmd(string.format("corpsespot set %d %d %d %d %d", state.origSpot.x, state.origSpot.y,
            tonumber(state.origSpot.z) or 0, tonumber(state.origSpot.w) or 1, tonumber(state.origSpot.h) or 1))
    end
    if state.origMode ~= nil and Bridge.setMode ~= nil then pcall(function() Bridge.setMode(state.origMode) end) end
    if state.hadHook ~= nil then
        if state.hadHook then Bridge.speechHook = state.oldHook else Bridge.speechHook = nil end
    end
end

local function finish(state, done)
    if state.finished then return end
    state.finished = true
    if state.onTick ~= nil then Events.OnTick.Remove(state.onTick) end
    local passed, failed, failNames = 0, 0, {}
    for i = 1, #state.checks do
        local c = state.checks[i]
        if c.pass then passed = passed + 1 else
            failed = failed + 1
            failNames[#failNames + 1] = tostring(c.name)
        end
    end
    local verdict = failed == 0 and "PASS" or "FAIL"
    local tail = ""
    if failed > 0 then tail = " failed=" .. table.concat(failNames, ",") end
    logLine(string.format("RESULT verdict=%s checks=%d passed=%d failed=%d phase=%s elapsed_ms=%d%s",
        verdict, #state.checks, passed, failed, tostring(state.phase),
        getTimestampMs() - state.startMs, tail))
    if done ~= nil then done() end
end

function Trial.run(done)
    local checks = {}
    local state = {
        startMs = getTimestampMs(), phase = "boot", waitStart = getTimestampMs(), waitUntil = 0,
        checks = checks, spoken = {}, addedItems = {}, containerItems = {}, stripped = {}, corpses = {},
        origWorn = {}, origDoorModes = nil, finished = false,
    }
    state.onTick = function()
        if state.finished then return end
        local now = getTimestampMs()
        if now - state.startMs > TOTAL_TIMEOUT_MS then
            addCheck(state, "scenario_timeout", false, "phase=" .. tostring(state.phase))
            cleanup(state)
            finish(state, done)
            return
        end
        if now < state.waitUntil then return end
        local ok, err = pcall(function()
            if state.phase == "boot" then
                if Bridge == nil or BridgeWorkSelect == nil or BridgeOrders == nil or BridgeChores == nil then return end
                local p = getSpecificPlayer(0)
                if p == nil then return end
                state.player = p
                protectPlayer(p)
                if BridgePregame ~= nil then BridgePregame.gaveUp = true end
                if BridgeNews ~= nil then BridgeNews.DELAY_TICKS = 0 BridgeNews.timer = 0 end
                if BridgeWarn ~= nil then
                    if type(BridgeWarn.shown) == "table" then BridgeWarn.shown.zombie = true end
                    BridgeWarn.queue = {}
                end
                if type(Bridge.store) == "table" then
                    Bridge.store.pregameState = "applied"
                    Bridge.store.zombieWarned = true
                    Bridge.store.want = true
                end
                pcall(function() PZHarness.Fixtures.teleportToMiddle(p, PX, PY, PZ) end)
                pcall(function() Bridge.setMode("follow") end)
                local callRes = runCmd("call")
                logLine(string.format("STAGE setup player=%d,%d,%d call=%s", PX, PY, PZ, tostring(callRes)))
                state.phase = "wait_body"
                state.waitStart = now
                state.waitUntil = now + 100
            elseif state.phase == "wait_body" then
                local b = getBody()
                local sq = nil
                if b ~= nil then pcall(function() sq = b:getCurrentSquare() end) end
                if b ~= nil and sq ~= nil then
                    state.body = b
                    Bridge.quietLines = false
                    Bridge.muteLines = false
                    Bridge.speakGraceUntil = 0
                    pcall(function() Bridge.run("0 quiet off") end)
                    pcall(function() b:getStats():set(CharacterStat.ENDURANCE, 1.0) end)
                    state.origMode = Bridge.mode
                    state.origHome = BridgeHome ~= nil and BridgeHome.get() or nil
                    state.origSpot = BridgeData.corpseSpotOf(Bridge.store)
                    state.origPrimary = b:getPrimaryHandItem()
                    state.origSecondary = b:getSecondaryHandItem()
                    pcall(function()
                        local worn = b:getWornItems()
                        for i = 0, worn:size() - 1 do
                            local it = worn:getItemByIndex(i)
                            if it ~= nil then
                                local loc = nil
                                pcall(function() loc = it:getBodyLocation() end)
                                state.origWorn[#state.origWorn + 1] = { item = it, loc = loc }
                            end
                        end
                    end)
                    state.door = findObj(5720, 5721, PZ, "IsoDoor")
                    state.window = findObj(5722, 5721, PZ, "IsoWindow")
                    state.curtainA = findObj(5722, 5721, PZ, "IsoCurtain")
                    state.curtainB = findObj(5723, 5722, PZ, "IsoCurtain")
                    state.lightOnObj = findObj(5721, 5721, PZ, "IsoLightSwitch")
                    state.lightOffObj = findObj(5721, 5720, PZ, "IsoLightSwitch")
                    if state.door ~= nil then
                        pcall(function() state.doorOrig = state.door:IsOpen() == true end)
                        pcall(function() state.doorLockedOrig = state.door:isLocked() == true end)
                        pcall(function() state.doorLockedByKeyOrig = state.door:isLockedByKey() == true end)
                    end
                    if state.window ~= nil then pcall(function() state.windowOrig = state.window:IsOpen() == true end) end
                    if state.curtainA ~= nil then pcall(function() state.curtainAOrig = state.curtainA:IsOpen() == true end) end
                    if state.curtainB ~= nil then pcall(function() state.curtainBOrig = state.curtainB:IsOpen() == true end) end
                    if state.lightOnObj ~= nil then pcall(function() state.lightOnOrig = state.lightOnObj:isActivated() == true end) end
                    if state.lightOffObj ~= nil then pcall(function() state.lightOffOrig = state.lightOffObj:isActivated() == true end) end
                    state.origDoorModes = {
                        follow = BridgeData.followDoorModeOf(Bridge.store),
                        work = BridgeData.workDoorModeOf(Bridge.store),
                    }
                    state.hadHook = Bridge.speechHook ~= nil
                    state.oldHook = Bridge.speechHook
                    Bridge.speechHook = function(kind, text)
                        if kind == "line" or (type(kind) == "string" and string.match(kind, "^%u") ~= nil) then
                            state.spoken[#state.spoken + 1] = tostring(text)
                        end
                    end
                    -- make sure required fixtures exist
                    addCheck(state, "fixture_door", state.door ~= nil, "door=5720,5721")
                    addCheck(state, "fixture_window", state.window ~= nil, "window=5722,5721")
                    addCheck(state, "fixture_curtains", state.curtainA ~= nil and state.curtainB ~= nil,
                        "curtains=" .. tostring(state.curtainA ~= nil) .. "," .. tostring(state.curtainB ~= nil))
                    addCheck(state, "fixture_lights", state.lightOnObj ~= nil and state.lightOffObj ~= nil,
                        "lights=" .. tostring(state.lightOnObj ~= nil) .. "," .. tostring(state.lightOffObj ~= nil))
                    stripTools(state, b)
                    pcall(function()
                        state.origCloseCurtains = BridgeData.choreOn(Bridge.store, "closeCurtains") == true
                        state.origYard = BridgeData.choreOn(Bridge.store, "yard") == true
                        state.origChop = BridgeData.choreOn(Bridge.store, "chop") == true
                    end)
                    teleportPlayer(state, { PX, PY })
                    state.phase = "suites"
                    state.waitUntil = now + 200
                    return
                end
                if now - state.waitStart > SPAWN_TIMEOUT_MS then
                    addCheck(state, "setup_body", false, "alive body did not appear; call=" .. tostring(state.callRes))
                    cleanup(state)
                    finish(state, done)
                end
            elseif state.phase == "suites" then
                local b = getBody()
                if b == nil then error("no body in suites") end
                takeoffSuite(state)
                fixedSuite(state)
                jobhereEmptyAndUsage(state)
                jobhereHouseTests(state)
                choresPreHome(state)
                setupHomeForScan(state)
                state.scanStart = now
                state.phase = "wait_scan"
            elseif state.phase == "wait_scan" or state.phase == "wait_scan2" or state.phase == "wait_scan3" then
                local ready, line = scanReady(state)
                if ready then
                    logLine("STAGE scan_ready phase=" .. state.phase .. " detail=" .. tostring(line))
                    pcall(function() BridgeChores.debugCancel() end)
                    if state.phase == "wait_scan" then
                        addCheck(state, "chores_scan_ready", true, line)
                        state.phase = "chores1"
                    elseif state.phase == "wait_scan2" then
                        state.phase = "chores2"
                    else
                        state.phase = "chores3"
                    end
                elseif now - state.scanStart > SCAN_TIMEOUT_MS then
                    addCheck(state, "chores_scan_ready_" .. state.phase, false, tostring(line))
                    cleanup(state)
                    finish(state, done)
                end
            elseif state.phase == "chores1" then
                choresSuite1(state)
                pcall(function() BridgeChores.debugRescan("all") end)
                if BridgeWorkSelect ~= nil and type(BridgeWorkSelect.clearChunks) == "function" then
                    pcall(BridgeWorkSelect.clearChunks)
                end
                pcall(function() BridgeChores.debugCancel() end)
                state.scanStart = now
                state.phase = "wait_scan2"
            elseif state.phase == "chores2" then
                choresSuite2(state)
                state.scanStart = now
                state.phase = "wait_scan3"
            elseif state.phase == "chores3" then
                choresSuite3(state)
                supplyWithdrawSuite(state)
                homeHouseSuite(state)
                homeTokenSuite(state)
                state.scanStart = now
                state.phase = "wait_scan4"
            elseif state.phase == "wait_scan4" then
                local ready, text = choresScanReadyAll()
                if ready then
                    logLine("STAGE scan_ready phase=wait_scan4")
                    pcall(function() BridgeChores.debugCancel() end)
                    state.phase = "chores4"
                elseif now - state.scanStart > SCAN_TIMEOUT_MS * 2 then
                    addCheck(state, "chores_scan_ready_wait_scan4", false, tostring(text))
                    cleanup(state)
                    finish(state, done)
                end
            elseif state.phase == "chores4" then
                homeNextSuite(state)
                cleanup(state)
                finish(state, done)
            end
        end)
        if not ok then
            addCheck(state, "scenario_error", false, tostring(err))
            cleanup(state)
            finish(state, done)
        end
    end
    Events.OnTick.Add(state.onTick)
end

return BridgeTaskOrdersTrial
