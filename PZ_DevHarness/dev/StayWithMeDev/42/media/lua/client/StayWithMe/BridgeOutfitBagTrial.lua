BridgeOutfitBagTrial = BridgeOutfitBagTrial or {}
local Trial = BridgeOutfitBagTrial

-- Dev-only harness mode (--outfitbag): does the vehicle-exit outfit round trip duplicate
-- worn items when the companion wears bags? It drives the real owners the car enter/exit
-- path uses on the companion:
--   Bridge.saveOutfitForRebuild -> BridgeParked rebuild/save -> Bridge.despawn(true) ->
--   Bridge.spawnZombie (Bridge.dress -> BridgeInventory.restore)
-- Per cycle it records:
--   - duplicate rec.w records resolving to the same worn slot in the decoded md.items list
--     (the precondition the report's BridgeInventory.restore cause needs), and
--   - per-type item counts (inventory + nested bags), worn slot map, worn-bag contents,
--     and snapshot record count before vs after the respawn.
-- The positive control appends a clone of a worn record to the saved list and asserts the
-- next restore grows that item's count, proving the check can see the claimed failure mode.
-- Nothing here touches the published Bridge mod: all calls go through its public Lua API.

local TAG = "BRIDGE_OUTFIT_BAG"
local CYCLES = 3
local SPAWN_TIMEOUT_MS = 15000
local TOTAL_TIMEOUT_MS = 180000
local STEP_DELAY_MS = 120
local SETTLE_MS = 180

-- Modded 2DimensionWardrobe bags are tried when the mod is loaded; vanilla bags are always
-- available as controls. Bag definitions checked in 108600/3497748766: 2dw_lopearbackpack is
-- ItemType=Container, ClothingItem set, CanBeEquipped=Back, no BodyLocation; the two extra
-- 2D Wardrobe entries use custom twd:style* locations if present. Only the arms whose item
-- script resolves are run; missing arms are reported as SKIP.
local BAG_ARMS = {
    { id = "2dw_lopearbackpack", type = "Base.2dw_lopearbackpack" },
    { id = "2dw_reapenforcearmourbow", type = "Base.2dw_reapenforcearmourbow" },
    { id = "2dw_classicsailorbag", type = "Base.2dw_classicsailorbag" },
    { id = "vanilla_BigHikingBag", type = "Base.Bag_BigHikingBag" },
}
local BAG_CONTENTS = { "Base.Axe", "Base.Axe", "Base.Hammer", "Base.Hammer",
                       "Base.Screwdriver", "Base.Apple", "Base.Bandage" }

local slotCache = {}

local function logLine(text)
    print(TAG .. " " .. tostring(text))
end

local function addCheck(checks, name, pass, detail)
    checks[#checks + 1] = { name = name, pass = pass == true, detail = tostring(detail) }
    logLine(string.format("CHECK name=%s pass=%s detail=%s", name, pass and "true" or "false", tostring(detail)))
end

local collectCounts
collectCounts = function(inv, counts, depth)
    if inv == nil or depth > 4 then return 0 end
    local n = 0
    local items = nil
    pcall(function() items = inv:getItems() end)
    if items == nil then return 0 end
    for i = 0, items:size() - 1 do
        local it = items:get(i)
        if it ~= nil then
            local t = nil
            pcall(function() t = tostring(it:getFullType()) end)
            if t ~= nil then
                counts[t] = (counts[t] or 0) + 1
                n = n + 1
            end
            local isBag = false
            pcall(function() isBag = instanceof(it, "InventoryContainer") == true end)
            if isBag then
                local inner = nil
                pcall(function() inner = it:getInventory() end)
                if inner ~= nil then n = n + collectCounts(inner, counts, depth + 1) end
            end
        end
    end
    return n
end

local function itemCounts(b)
    local counts = {}
    local total = 0
    pcall(function() total = collectCounts(b:getInventory(), counts, 0) end)
    return counts, total
end

local function wornBagCounts(b)
    local counts = {}
    local total = 0
    pcall(function()
        local worn = b:getWornItems()
        for i = 0, worn:size() - 1 do
            local it = worn:getItemByIndex(i)
            local isBag = false
            if it ~= nil then pcall(function() isBag = it:IsInventoryContainer() == true end) end
            if isBag then
                local inner = nil
                pcall(function() inner = it:getInventory() end)
                if inner ~= nil then total = total + collectCounts(inner, counts, 1) end
            end
        end
    end)
    return counts, total
end

local function wornSig(b)
    local rows = {}
    pcall(function()
        local worn = b:getWornItems()
        for i = 0, worn:size() - 1 do
            local w = worn:get(i)
            local it = w ~= nil and w:getItem() or nil
            if it ~= nil then
                local loc, t = "?", "?"
                pcall(function() loc = tostring(w:getLocation()) end)
                pcall(function() t = tostring(it:getFullType()) end)
                rows[#rows + 1] = loc .. "|" .. t
            end
        end
    end)
    table.sort(rows)
    return table.concat(rows, ";"), #rows
end

local function slotOfType(t)
    local cached = slotCache[t]
    if cached ~= nil then return cached end
    local info = { key = nil, loc = nil, ok = false }
    local item = nil
    pcall(function() item = instanceItem(t) end)
    if item ~= nil then
        local loc = nil
        pcall(function() if item:IsClothing() then loc = item:getBodyLocation() end end)
        if loc == nil then pcall(function() loc = item:canBeEquipped() end) end
        if loc ~= nil then
            local key = nil
            pcall(function() key = tostring(loc) end)
            if key ~= nil and key ~= "" then
                info.loc = loc
                info.key = key
                info.ok = true
            end
        end
    end
    slotCache[t] = info
    return info
end

local function isMultiSlot(b, info)
    if info == nil or info.loc == nil then return false end
    local multi = false
    pcall(function()
        local worn = b:getWornItems()
        local group = worn:getBodyLocationGroup()
        multi = group:isMultiItem(info.loc) == true
    end)
    return multi
end

-- Same slot rule as BridgeInventory.putOn: getBodyLocation() when IsClothing(), else canBeEquipped().
-- Records sharing a non-multi resolved slot are the duplicate the report describes.
local function duplicateWornRecords(b, list)
    local seen, dups = {}, {}
    local wornN = 0
    for i, rec in ipairs(list or {}) do
        if type(rec) == "table" and rec.p == nil and rec.w and rec.t ~= nil then
            wornN = wornN + 1
            local info = slotOfType(tostring(rec.t))
            if info.ok and not isMultiSlot(b, info) then
                local first = seen[info.key]
                if first ~= nil then
                    dups[#dups + 1] = string.format("%s#%d dup of %s#%d slot=%s",
                        tostring(rec.t), i, tostring(first.t), first.i, info.key)
                else
                    seen[info.key] = { t = rec.t, i = i }
                end
            end
        end
    end
    return dups, wornN
end

local function countsDiff(a, b)
    local parts = {}
    local grew = false
    local keys = {}
    for k in pairs(a or {}) do keys[k] = true end
    for k in pairs(b or {}) do keys[k] = true end
    local sorted = {}
    for k in pairs(keys) do sorted[#sorted + 1] = k end
    table.sort(sorted)
    for _, k in ipairs(sorted) do
        local av, bv = (a and a[k]) or 0, (b and b[k]) or 0
        if av ~= bv then
            parts[#parts + 1] = string.format("%s:%d->%d", k, av, bv)
            if bv > av then grew = true end
        end
    end
    return table.concat(parts, ","), grew
end

local function measure(b)
    local counts, total = itemCounts(b)
    local bagCounts, bagTotal = wornBagCounts(b)
    local sig, wornN = wornSig(b)
    local recN = 0
    pcall(function() recN = #BridgeInventory.snapshot(b) end)
    return { counts = counts, total = total, bagCounts = bagCounts, bagTotal = bagTotal,
             wornSig = sig, wornN = wornN, recN = recN }
end

local function decodeStore()
    local text, list = nil, {}
    pcall(function()
        text = BridgeItems.get(Bridge.store)
        if type(text) == "string" and text ~= "" then list = BridgeItems.decode(text) end
    end)
    return list, text
end

local function availableArms()
    local out = {}
    for _, arm in ipairs(BAG_ARMS) do
        local item = nil
        pcall(function() item = instanceItem(arm.type) end)
        if item ~= nil then
            out[#out + 1] = arm
        else
            logLine("SKIP arm=" .. arm.id .. " reason=item_unavailable type=" .. arm.type)
        end
    end
    return out
end

function Trial.run(done)
    local finished = false
    local onTick = nil
    local state = {
        startMs = getTimestampMs(), phase = "spawn", waitUntil = 0,
        checks = {}, arms = {}, armIdx = 0, cycle = 0, arm = nil, base = nil,
        control = nil, controlDone = false, stagedAny = false,
        px = 0, py = 0, pz = 0, lastX = 0, lastY = 0, lastZ = 0,
        armsRun = 0, cyclesRun = 0,
    }

    local function finish()
        if finished then return end
        finished = true
        if onTick ~= nil then Events.OnTick.Remove(onTick) end
        local failed, passed = 0, 0
        for _, c in ipairs(state.checks) do
            if c.pass then passed = passed + 1 else failed = failed + 1 end
        end
        logLine(string.format("RESULT verdict=%s checks=%d passed=%d failed=%d arms=%d cycles=%d elapsed_ms=%d",
            failed == 0 and "PASS" or "FAIL", #state.checks, passed, failed,
            state.armsRun, state.cyclesRun, getTimestampMs() - state.startMs))
        if done ~= nil then done() end
    end

    local function fail(reason)
        addCheck(state.checks, "scenario_completed", false, tostring(reason))
        finish()
    end

    local function cleanTestBag()
        local b = Bridge.body
        local arm = state.arm
        if b == nil or arm == nil then return end
        pcall(function()
            local worn = b:getWornItems()
            for i = worn:size() - 1, 0, -1 do
                local it = worn:getItemByIndex(i)
                if it ~= nil and it:getFullType() == arm.type then b:removeWornItem(it) end
            end
            local inv = b:getInventory()
            local items = inv:getItems()
            for i = items:size() - 1, 0, -1 do
                local it = items:get(i)
                if it ~= nil and it:getFullType() == arm.type then inv:Remove(it) end
            end
        end)
    end

    onTick = function()
        if finished then return end
        local now = getTimestampMs()
        if now - state.startMs > TOTAL_TIMEOUT_MS then
            fail("timeout after " .. tostring(TOTAL_TIMEOUT_MS) .. " ms in phase " .. tostring(state.phase))
            return
        end
        if now < state.waitUntil then return end

        if state.phase == "spawn" then
            if Bridge.alive() and Bridge.body ~= nil then
                state.phase = "stage_arm"
            elseif now - state.startMs > SPAWN_TIMEOUT_MS then
                fail("companion did not spawn within " .. tostring(SPAWN_TIMEOUT_MS) .. " ms; spawn=" .. tostring(state.callRes))
            end
            return
        end

        if state.phase == "stage_arm" then
            cleanTestBag()
            local arm = state.arms[state.armIdx + 1]
            if arm == nil then
                if state.stagedAny and not state.controlDone then
                    state.controlDone = true
                    state.phase = "control_setup"
                else
                    if not state.stagedAny then
                        addCheck(state.checks, "arm_available", false, "no bag item type available")
                    end
                    finish()
                end
                return
            end
            state.armIdx = state.armIdx + 1
            local b = Bridge.body
            if b == nil then fail("no body in stage_arm"); return end
            local inv = b:getInventory()
            local bag = nil
            pcall(function() bag = inv:AddItem(arm.type) end)
            if bag == nil then
                logLine("SKIP arm=" .. arm.id .. " reason=add_item_nil type=" .. arm.type)
                return
            end
            local okPut, bound = pcall(function() return BridgeInventory.putOn(b, bag) == true end)
            if not okPut or not bound then
                pcall(function() inv:Remove(bag) end)
                logLine("SKIP arm=" .. arm.id .. " reason=puton_failed err=" .. tostring(bound))
                return
            end
            local binv = nil
            pcall(function() binv = bag:getInventory() end)
            local added, okAdded = {}, 0
            if binv ~= nil then
                for _, ct in ipairs(BAG_CONTENTS) do
                    local c = nil
                    pcall(function() c = binv:AddItem(ct) end)
                    if c ~= nil then
                        okAdded = okAdded + 1
                        added[#added + 1] = ct
                    end
                end
            end
            state.arm = { id = arm.id, type = arm.type, added = okAdded }
            state.cycle = 0
            state.armsRun = state.armsRun + 1
            state.stagedAny = true
            logLine(string.format("STAGE arm=%s bag=%s worn=true contents_added=%d contents=%s",
                arm.id, arm.type, okAdded, table.concat(added, ",")))
            state.waitUntil = now + STEP_DELAY_MS
            state.phase = "arm_base"
            return
        end

        if state.phase == "arm_base" then
            local b = Bridge.body
            if b == nil then fail("no body at arm baseline"); return end
            local base = measure(b)
            local wornHasBag = false
            pcall(function()
                local worn = b:getWornItems()
                for i = 0, worn:size() - 1 do
                    local it = worn:getItemByIndex(i)
                    if it ~= nil and it:getFullType() == state.arm.type then wornHasBag = true end
                end
            end)
            state.base = base
            addCheck(state.checks, "arm_" .. state.arm.id .. "_staged", wornHasBag and base.total > 0,
                string.format("bag_worn=%s total=%d worn=%d bag_items=%d records=%d",
                    tostring(wornHasBag), base.total, base.wornN, base.bagTotal, base.recN))
            if not wornHasBag then finish(); return end
            state.cycle = 1
            state.waitUntil = now + STEP_DELAY_MS
            state.phase = "cycle_save"
            return
        end

        if state.phase == "cycle_save" then
            local b = Bridge.body
            if b == nil then fail("no body before cycle save"); return end
            local okSave, saved, snap = pcall(function() return Bridge.saveOutfitForRebuild() end)
            local list, text = decodeStore()
            local dups, wornN = duplicateWornRecords(b, list)
            local pfx = string.format("cycle_%d_%s_", state.cycle, state.arm.id)
            addCheck(state.checks, pfx .. "snapshot_ok", okSave and saved == true and type(text) == "string" and text ~= "",
                string.format("saved=%s records=%d worn_recs=%d truncated=%s", tostring(saved), #list, wornN,
                    tostring(BridgeItems.truncated == true)))
            addCheck(state.checks, pfx .. "saved_no_dup", #dups == 0,
                string.format("dups=%d %s", #dups, table.concat(dups, ";")))
            state.waitUntil = now + STEP_DELAY_MS
            state.phase = "cycle_parked"
            return
        end

        if state.phase == "cycle_parked" then
            local b = Bridge.body
            if b == nil then fail("no body before parked step"); return end
            local okPark, parkErr = pcall(function()
                if BridgeParked == nil or type(BridgeParked.enter) ~= "function" then error("BridgeParked missing") end
                BridgeParked.enter(nil, "outfitbag dev test")
                BridgeParked.save()
            end)
            local list, text = decodeStore()
            local dups, wornN = duplicateWornRecords(b, list)
            local okExit, exitErr = pcall(function() BridgeParked.exit("outfitbag dev test") end)
            local pfx = string.format("cycle_%d_%s_", state.cycle, state.arm.id)
            addCheck(state.checks, pfx .. "parked_ok", okPark and okExit and type(text) == "string" and text ~= "",
                string.format("enter=%s exit=%s records=%d worn_recs=%d err=%s", tostring(okPark), tostring(okExit),
                    #list, wornN, tostring(parkErr or exitErr)))
            addCheck(state.checks, pfx .. "parked_no_dup", #dups == 0,
                string.format("dups=%d %s", #dups, table.concat(dups, ";")))
            state.waitUntil = now + STEP_DELAY_MS
            state.phase = "cycle_despawn"
            return
        end

        if state.phase == "cycle_despawn" then
            local b = Bridge.body
            if b == nil then fail("no body before despawn"); return end
            state.lastX, state.lastY, state.lastZ = state.px + 1, state.py, state.pz
            pcall(function() state.lastX, state.lastY, state.lastZ = b:getX(), b:getY(), b:getZ() end)
            pcall(function() Bridge.hideBody(b, true) end)
            local okD, errD = pcall(function() Bridge.despawn(true) end)
            if not okD or Bridge.alive() then
                fail("despawn failed err=" .. tostring(errD) .. " alive=" .. tostring(Bridge.alive()))
                return
            end
            state.waitUntil = now + STEP_DELAY_MS
            state.phase = "cycle_spawn"
            return
        end

        if state.phase == "cycle_spawn" then
            pcall(function() Bridge.parked = false end)
            local res = "?"
            local okS, errS = pcall(function() res = Bridge.spawnZombie(state.lastX, state.lastY, state.lastZ) end)
            if not okS or not Bridge.alive() or Bridge.body == nil then
                fail("respawn failed ok=" .. tostring(okS) .. " res=" .. tostring(res) .. " err=" .. tostring(errS))
                return
            end
            pcall(function()
                Bridge.hiddenSince = nil
                Bridge.hideBody(Bridge.body, false)
            end)
            state.waitUntil = now + SETTLE_MS
            state.phase = "cycle_check"
            return
        end

        if state.phase == "cycle_check" then
            local b = Bridge.body
            if b == nil then fail("no body at cycle check"); return end
            local after = measure(b)
            local base = state.base
            local pfx = string.format("cycle_%d_%s_", state.cycle, state.arm.id)
            local countDiff, grew = countsDiff(base.counts, after.counts)
            addCheck(state.checks, pfx .. "counts_equal", countDiff == "",
                string.format("total=%d base_total=%d diff=%s", after.total, base.total,
                    countDiff ~= "" and countDiff or "none"))
            addCheck(state.checks, pfx .. "no_type_increase", not grew,
                string.format("grew=%s diff=%s", tostring(grew), countDiff ~= "" and countDiff or "none"))
            addCheck(state.checks, pfx .. "worn_slots_equal",
                base.wornSig == after.wornSig and base.wornN == after.wornN,
                string.format("worn=%d base=%d base_sig=%s after_sig=%s",
                    after.wornN, base.wornN, base.wornSig, after.wornSig))
            local bagDiff = countsDiff(base.bagCounts, after.bagCounts)
            addCheck(state.checks, pfx .. "bag_contents_equal", bagDiff == "",
                string.format("bag_items=%d base=%d diff=%s", after.bagTotal, base.bagTotal,
                    bagDiff ~= "" and bagDiff or "none"))
            addCheck(state.checks, pfx .. "record_count_equal", after.recN == base.recN,
                string.format("records=%d base=%d", after.recN, base.recN))
            logLine(string.format("CYCLE arm=%s n=%d total=%d base_total=%d worn=%d bag_items=%d records=%d diff=%s",
                state.arm.id, state.cycle, after.total, base.total, after.wornN, after.bagTotal,
                after.recN, countDiff ~= "" and countDiff or "none"))
            state.cyclesRun = state.cyclesRun + 1
            if state.cycle >= CYCLES then
                state.phase = "arm_done"
            else
                state.cycle = state.cycle + 1
                state.waitUntil = now + STEP_DELAY_MS
                state.phase = "cycle_save"
            end
            return
        end

        if state.phase == "arm_done" then
            cleanTestBag()
            state.arm = nil
            state.phase = "stage_arm"
            state.waitUntil = now + STEP_DELAY_MS
            return
        end

        if state.phase == "control_setup" then
            local b = Bridge.body
            if b == nil then fail("no body in control_setup"); return end
            pcall(function() Bridge.hideBody(b, true) end)
            -- clean snapshot of the current (bag-removed) body, no duplicate worn records
            local okSave, saved = pcall(function() return Bridge.saveOutfitForRebuild() end)
            local list, text = decodeStore()
            local cbase = measure(b)
            local cand = nil
            for i, rec in ipairs(list) do
                if type(rec) == "table" and rec.p == nil and rec.w and rec.t ~= nil then
                    local info = slotOfType(tostring(rec.t))
                    if info.ok and not isMultiSlot(b, info) then cand = i break end
                end
            end
            pcall(function() Bridge.hideBody(b, false) end)
            if not okSave or saved ~= true or type(text) ~= "string" or text == "" or cand == nil then
                logLine("SKIP control reason=" .. (cand == nil and "no_worn_record" or "clean_snapshot_failed"))
                finish()
                return
            end
            local cleanText = text
            local clone = {}
            for k, v in pairs(list[cand]) do clone[k] = v end
            list[#list + 1] = clone
            local info = slotOfType(tostring(clone.t))
            local encoded = nil
            pcall(function() encoded = BridgeItems.encode(list) end)
            if encoded == nil then
                logLine("SKIP control reason=encode_failed")
                finish()
                return
            end
            state.control = {
                cleanText = cleanText,
                type = tostring(clone.t),
                slot = info.key,
                expect = (cbase.counts[tostring(clone.t)] or 0),
            }
            pcall(function()
                BridgeItems.set(Bridge.store, encoded)
                Bridge.store.saved = 1
            end)
            local dups = duplicateWornRecords(b, list)
            addCheck(state.checks, "control_injected_detected", #dups > 0,
                string.format("injected=%s slot=%s expect_base=%d dups=%d %s",
                    state.control.type, tostring(state.control.slot), state.control.expect,
                    #dups, table.concat(dups, ";")))
            state.waitUntil = now + STEP_DELAY_MS
            state.phase = "control_despawn"
            return
        end

        if state.phase == "control_despawn" then
            local b = Bridge.body
            if b == nil then fail("control: no body"); return end
            state.lastX, state.lastY, state.lastZ = state.px + 1, state.py, state.pz
            pcall(function() state.lastX, state.lastY, state.lastZ = b:getX(), b:getY(), b:getZ() end)
            pcall(function() Bridge.hideBody(b, true) end)
            local okD, errD = pcall(function() Bridge.despawn(true) end)
            if not okD or Bridge.alive() then
                fail("control despawn failed: " .. tostring(errD))
                return
            end
            state.waitUntil = now + STEP_DELAY_MS
            state.phase = "control_spawn"
            return
        end

        if state.phase == "control_spawn" then
            pcall(function() Bridge.parked = false end)
            local res = "?"
            local okS, errS = pcall(function() res = Bridge.spawnZombie(state.lastX, state.lastY, state.lastZ) end)
            if not okS or Bridge.body == nil then
                fail("control respawn failed res=" .. tostring(res) .. " err=" .. tostring(errS))
                return
            end
            pcall(function()
                Bridge.hiddenSince = nil
                Bridge.hideBody(Bridge.body, false)
            end)
            state.waitUntil = now + SETTLE_MS
            state.phase = "control_check"
            return
        end

        if state.phase == "control_check" then
            local b = Bridge.body
            if b == nil then fail("control: no body at check"); return end
            local after = measure(b)
            local t = state.control.type
            local n = after.counts[t] or 0
            local baseN = state.control.expect or 0
            addCheck(state.checks, "control_restore_deduped", n == baseN,
                string.format("type=%s base=%d after=%d grew=%d expected_growth=0", t, baseN, n, n - baseN))
            pcall(function()
                BridgeItems.set(Bridge.store, state.control.cleanText)
                Bridge.store.saved = 1
            end)
            pcall(function() Bridge.despawn(true) end)
            state.waitUntil = now + STEP_DELAY_MS
            state.phase = "control_repair_spawn"
            return
        end

        if state.phase == "control_repair_spawn" then
            pcall(function() Bridge.parked = false end)
            local res = "?"
            pcall(function() res = Bridge.spawnZombie(state.lastX, state.lastY, state.lastZ) end)
            if Bridge.body ~= nil then
                pcall(function()
                    Bridge.hiddenSince = nil
                    Bridge.hideBody(Bridge.body, false)
                end)
            end
            state.waitUntil = now + SETTLE_MS
            state.phase = "control_repair_check"
            return
        end

        if state.phase == "control_repair_check" then
            local b = Bridge.body
            if b == nil then fail("control: no body after repair"); return end
            local after = measure(b)
            local t = state.control.type
            local n = after.counts[t] or 0
            local baseN = state.control.expect or 0
            addCheck(state.checks, "control_repaired", n == baseN,
                string.format("type=%s base=%d after=%d", t, baseN, n))
            finish()
            return
        end
    end

    if Bridge == nil or BridgeInventory == nil or BridgeItems == nil then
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
    if type(Bridge.store) == "table" then
        Bridge.store.pregameState = "applied"
        Bridge.store.zombieWarned = true
        Bridge.store.want = true
    end
    state.px, state.py, state.pz = p:getX(), p:getY(), p:getZ()
    state.arms = availableArms()
    if #state.arms == 0 then
        addCheck(state.checks, "arm_available", false, "no bag item type available (" .. tostring(#BAG_ARMS) .. " candidates)")
    end
    pcall(function() Bridge.setMode("follow") end)
    if Bridge.alive() then
        state.callRes = "already alive"
    else
        local okS, res = pcall(function() return Bridge.spawnZombie(state.px + 1, state.py, state.pz) end)
        state.callRes = okS and tostring(res) or ("error " .. tostring(res))
    end
    logLine(string.format("STAGE spawn_call=%s player=%.1f,%.1f,%.0f arms=%d",
        tostring(state.callRes), state.px, state.py, state.pz, #state.arms))
    state.startMs = getTimestampMs()
    Events.OnTick.Add(onTick)
end

return BridgeOutfitBagTrial
