BridgeReadTrial = BridgeReadTrial or {}
local Trial = BridgeReadTrial

local TAG = "BRIDGE_READ_TRACK"
local SPAWN_TIMEOUT_MS = 15000
local TOTAL_TIMEOUT_MS = 120000
local STEP_MS = 200
local FF_STEP = 0.25
local MAX_FF_TICKS = 60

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

local function readKeyOf(item)
    local k = nil
    pcall(function() k = BridgeSkills.readKey(item) end)
    return k
end

local function infoOf(item)
    local info = nil
    pcall(function() info = BridgeSkills.readInfo(item) end)
    return info
end

local function pagesOf(item)
    local pages = 0
    pcall(function() pages = tonumber(item:getNumberOfPages()) or 0 end)
    return pages
end

local function itemReadPages(item)
    local read = -1
    pcall(function() read = tonumber(item:getAlreadyReadPages()) or -1 end)
    return read
end

local function entryOf(rkey)
    local rec = Bridge.store
    if rec == nil or rkey == nil then return nil end
    local books = BridgeData.booksReadOf(rec)
    if books == nil then return nil end
    return books[rkey]
end

local function clearStore(rkey, skillKey)
    local rec = Bridge.store
    if rec == nil then return end
    if rkey ~= nil then
        local books = BridgeData.booksReadOf(rec)
        if books ~= nil then books[rkey] = nil end
    end
    if skillKey ~= nil then
        local bx = BridgeData.bookXpOf(rec)
        if bx ~= nil then bx[skillKey] = nil end
    end
    if BridgeSkills ~= nil then BridgeSkills.dirty = true end
end

-- Mirrors what vanilla ISReadABook.update/perform write for the player: the item field and the
-- player's per-character readBooks record.
local function simulatePlayerRead(player, item)
    local pages = pagesOf(item)
    local full = nil
    pcall(function() full = item:getFullType() end)
    pcall(function() item:setAlreadyReadPages(pages) end)
    if full ~= nil then pcall(function() player:setAlreadyReadPages(full, pages) end) end
    pcall(function() if Bridge ~= nil and type(Bridge.itemsChanged) == "function" then Bridge.itemsChanged() end end)
    return pages
end

-- List literature item script full names, split into skill-book and other-literature candidates.
local function findBookTypes()
    local manager = nil
    pcall(function() manager = getScriptManager() end)
    if manager == nil then return {}, {}, "no script manager" end
    local all = nil
    pcall(function() all = manager:getAllItems() end)
    if all == nil then return {}, {}, "getAllItems nil" end
    local skillList, litList, seen = {}, {}, {}
    for i = 0, all:size() - 1 do
        local script = all:get(i)
        if script ~= nil then
            local full = nil
            pcall(function() full = script:getFullName() end)
            if type(full) == "string" and full ~= "" and not seen[full] then
                local litOk = false
                pcall(function() litOk = script:isItemType(ItemType.LITERATURE) == true end)
                if litOk then
                    seen[full] = true
                    local trained, cat = nil, nil
                    pcall(function() trained = script:getSkillTrained() end)
                    pcall(function() cat = script:getDisplayCategory() end)
                    if type(trained) == "string" and trained ~= "" then
                        if #skillList < 200 then skillList[#skillList + 1] = full end
                    elseif cat == "Literature" and #litList < 200 then
                        litList[#litList + 1] = full
                    end
                end
            end
        end
    end
    return skillList, litList, nil
end

function Trial.run(done)
    local finished = false
    local onTick = nil
    local savedFindChair = nil
    local state = {
        startMs = getTimestampMs(), waitStart = 0, waitUntil = 0, phase = "prepare",
        checks = {}, skill = nil, lit = nil, player = nil,
        pSkill = nil, rSkill = nil, pLit = nil, rLit = nil,
        rkeySkill = nil, rkeyLit = nil, skillKey = nil,
        skillPages = 0, litPages = 0, skillMult = 1, skillMax = 0,
        ffTicks = 0, ffMarked = false, taskRes = "", ffLogged = false,
        px = 0, py = 0, pz = 0, spawnCall = nil,
    }

    local function restoreStub()
        if savedFindChair ~= nil then
            BridgeTask.readFindChair = savedFindChair
            savedFindChair = nil
        end
    end

    local function finish()
        if finished then return end
        finished = true
        restoreStub()
        if onTick ~= nil then Events.OnTick.Remove(onTick) end
        local failed, passed = 0, 0
        for _, c in ipairs(state.checks) do
            if c.pass then passed = passed + 1 else failed = failed + 1 end
        end
        logLine(string.format("RESULT verdict=%s checks=%d passed=%d failed=%d phase=%s elapsed_ms=%d",
            failed == 0 and "PASS" or "FAIL", #state.checks, passed, failed, tostring(state.phase),
            getTimestampMs() - state.startMs))
        if done ~= nil then done() end
    end

    local function fail(reason)
        addCheck(state.checks, "scenario_completed", false, tostring(reason))
        finish()
    end

    local function setPhase(name, waitMs)
        state.phase = name
        state.waitStart = getTimestampMs()
        state.waitUntil = state.waitStart + (waitMs or 0)
    end

    local function startRinRead(item)
        state.ffTicks = 0
        state.ffMarked = false
        state.ffLogged = false
        if savedFindChair == nil and type(BridgeTask.readFindChair) == "function" then
            savedFindChair = BridgeTask.readFindChair
            BridgeTask.readFindChair = function() return nil end
        end
        local ok, res = pcall(function() return BridgeTask.start("read", { { item = item } }, nil, nil) end)
        state.taskRes = ok and tostring(res) or ("error " .. tostring(res))
        logLine("RIN_START item=" .. typeOf(item) .. " result=" .. state.taskRes)
        return ok and res ~= "busy" and res ~= "no body" and res ~= "no targets" and res ~= "unknown job"
            and res ~= "disabled" and res ~= "not drivable"
    end

    local handlers = {}

    handlers.prepare = function()
        local b = Bridge.body
        if Bridge.alive() and b ~= nil then
            pcall(function() Bridge.hideBody(b, true) end)
            pcall(function() Bridge.despawn(true) end)
        end
        Bridge.store.bodyId = nil
        Bridge.store.onlineId = nil
        Bridge.store.saved = 1
        local ok, res = pcall(function() return Bridge.spawnZombie(state.px + 1, state.py, state.pz) end)
        state.spawnCall = ok and tostring(res) or ("error " .. tostring(res))
        setPhase("wait_spawn", STEP_MS)
    end

    handlers.wait_spawn = function(now)
        if Bridge.alive() and Bridge.body ~= nil then
            pcall(function()
                Bridge.hiddenSince = nil
                Bridge.hideBody(Bridge.body, false)
            end)
            setPhase("find", STEP_MS)
            return
        end
        if now - state.waitStart > SPAWN_TIMEOUT_MS then
            fail("companion did not spawn; call=" .. tostring(state.spawnCall))
        end
    end

    handlers.find = function()
        local player, body = state.player, Bridge.body
        if player == nil or body == nil then fail("no player or body") return end
        local skillList, litList, findErr = findBookTypes()
        local inv = player:getInventory()
        local pSkill, skillSpec = nil, nil
        for _, full in ipairs(skillList) do
            local it = inv:AddItem(full)
            if it ~= nil then
                local info = infoOf(it)
                if info ~= nil and info.key ~= nil and info.kind ~= "lit" and info.status == "ok"
                        and pagesOf(it) > 0 then
                    pSkill = it
                    skillSpec = { full = full, info = info }
                    break
                end
                pcall(function() inv:Remove(it) end)
            end
        end
        local litPick = nil
        for _, full in ipairs(litList) do
            if litPick ~= nil and litPick.short then break end
            local it = inv:AddItem(full)
            if it ~= nil then
                local info = infoOf(it)
                if info ~= nil and info.kind == "lit" then
                    local isShort = BridgeSkills.isShort(info)
                    if litPick == nil then
                        litPick = { item = it, spec = { full = full, info = info }, short = isShort }
                    elseif isShort and not litPick.short then
                        pcall(function() inv:Remove(litPick.item) end)
                        litPick = { item = it, spec = { full = full, info = info }, short = true }
                    else
                        pcall(function() inv:Remove(it) end)
                    end
                else
                    pcall(function() inv:Remove(it) end)
                end
            end
        end
        addCheck(state.checks, "skill_book_type_found", skillSpec ~= nil,
            "type=" .. tostring(skillSpec ~= nil and skillSpec.full or nil) .. " err=" .. tostring(findErr)
                .. " scanned=" .. tostring(#skillList))
        addCheck(state.checks, "lit_book_type_found", litPick ~= nil,
            "type=" .. tostring(litPick ~= nil and litPick.spec.full or nil) .. " scanned=" .. tostring(#litList))
        if skillSpec == nil or litPick == nil then fail("book types unavailable") return end
        state.skill, state.lit = skillSpec, litPick.spec
        state.pSkill = pSkill
        state.pLit = litPick.item
        state.rSkill = body:getInventory():AddItem(skillSpec.full)
        state.rLit = body:getInventory():AddItem(litPick.spec.full)
        -- B42 non-skill literature keeps NumberOfPages = -1 (dynamic pages); SWM's read task
        -- forces 1 page. Give both copies a fixed 10-page count so milestone progress is testable.
        if state.pLit ~= nil and state.rLit ~= nil and (pagesOf(state.pLit) < 1 or pagesOf(state.rLit) < 1) then
            for _, it in ipairs({ state.pLit, state.rLit }) do
                if type(it.setNumberOfPages) == "function" then pcall(function() it:setNumberOfPages(10) end) end
            end
            logLine("PAGES staging lit pages=" .. tostring(pagesOf(state.pLit)) .. "/" .. tostring(pagesOf(state.rLit)))
        end
        addCheck(state.checks, "items_added",
            state.pSkill ~= nil and state.rSkill ~= nil and state.pLit ~= nil and state.rLit ~= nil,
            "pSkill=" .. typeOf(state.pSkill) .. " rSkill=" .. typeOf(state.rSkill)
                .. " pLit=" .. typeOf(state.pLit) .. " rLit=" .. typeOf(state.rLit))
        if state.pSkill == nil or state.rSkill == nil or state.pLit == nil or state.rLit == nil then
            fail("AddItem failed") return
        end
        state.rkeySkill = readKeyOf(state.rSkill)
        state.rkeyLit = readKeyOf(state.rLit)
        local infoSkill = infoOf(state.rSkill)
        state.skillKey = infoSkill ~= nil and infoSkill.key or nil
        state.skillPages = pagesOf(state.rSkill)
        state.litPages = pagesOf(state.rLit)
        state.skillMult = infoSkill ~= nil and tonumber(infoSkill.mult) or 1
        state.skillMax = infoSkill ~= nil and tonumber(infoSkill.maxLevel) or 0
        clearStore(state.rkeySkill, state.skillKey)
        clearStore(state.rkeyLit, nil)
        local infoPSkill = infoOf(state.pSkill)
        local infoPLit = infoOf(state.pLit)
        addCheck(state.checks, "baseline_skill_ok",
            infoPSkill ~= nil and infoPSkill.key ~= nil and infoPSkill.status == "ok" and infoPSkill.read == 0,
            "key=" .. tostring(state.skillKey) .. " rkey=" .. tostring(state.rkeySkill)
                .. " status=" .. tostring(infoPSkill ~= nil and infoPSkill.status or nil)
                .. " read=" .. tostring(infoPSkill ~= nil and infoPSkill.read or nil)
                .. " pages=" .. tostring(state.skillPages) .. " mult=" .. tostring(state.skillMult)
                .. " max=" .. tostring(state.skillMax))
        addCheck(state.checks, "baseline_lit_ok",
            infoPLit ~= nil and infoPLit.status == "ok" and infoPLit.read == 0,
            "rkey=" .. tostring(state.rkeyLit) .. " status=" .. tostring(infoPLit ~= nil and infoPLit.status or nil)
                .. " read=" .. tostring(infoPLit ~= nil and infoPLit.read or nil)
                .. " pages=" .. tostring(state.litPages))
        logLine("STAGE item_skill=" .. tostring(skillSpec.full) .. " pages_skill=" .. tostring(state.skillPages)
            .. " item_lit=" .. tostring(litPick.spec.full) .. " pages_lit=" .. tostring(state.litPages))
        setPhase("player_read_skill", STEP_MS)
    end

    handlers.player_read_skill = function()
        local pages = simulatePlayerRead(state.player, state.pSkill)
        local info = infoOf(state.pSkill)
        local e = entryOf(state.rkeySkill)
        addCheck(state.checks, "player_read_skill_item_marked", itemReadPages(state.pSkill) == pages,
            "item_pages_read=" .. tostring(itemReadPages(state.pSkill)) .. " pages=" .. tostring(pages))
        addCheck(state.checks, "player_read_skill_not_rin_pages",
            info ~= nil and info.read == 0 and e == nil,
            "rin_read=" .. tostring(info ~= nil and info.read or nil)
                .. " store_entry=" .. tostring(e ~= nil))
        addCheck(state.checks, "player_read_skill_not_rin_done",
            info ~= nil and info.status ~= "read",
            "status=" .. tostring(info ~= nil and info.status or nil))
        setPhase("rin_start_skill", STEP_MS)
    end

    handlers.rin_start_skill = function()
        local okStart = startRinRead(state.rSkill)
        addCheck(state.checks, "rin_skill_read_started", okStart, "result=" .. tostring(state.taskRes))
        if not okStart then fail("Rin read task refused skill book: " .. tostring(state.taskRes)) return end
        setPhase("rin_ff_skill", STEP_MS)
    end

    handlers.rin_ff_skill = function(now)
        if BridgeTask.active == true and BridgeTask.kind == "read" then
            if BridgeTask.readPhase == "read" then
                if not state.ffMarked then
                    state.ffMarked = true
                    addCheck(state.checks, "rin_skill_readkey_is_book_key",
                        BridgeTask.readKey == state.rkeySkill and BridgeTask.readKey ~= state.skillKey,
                        "readKey=" .. tostring(BridgeTask.readKey) .. " rkey=" .. tostring(state.rkeySkill)
                            .. " skillKey=" .. tostring(state.skillKey))
                end
                state.ffTicks = state.ffTicks + 1
                if not state.ffLogged then
                    state.ffLogged = true
                    logLine("FF start kind=skill span_h=" .. tostring(BridgeTask.readSpanH)
                        .. " pages=" .. tostring(state.skillPages))
                end
                BridgeTask.readStartH = (tonumber(BridgeTask.readStartH) or 0)
                    - (tonumber(BridgeTask.readSpanH) or 1) * FF_STEP
                if state.ffTicks > MAX_FF_TICKS then
                    fail("fast-forward did not finish skill read in " .. tostring(MAX_FF_TICKS) .. " ticks")
                end
                return
            end
            if now - state.waitStart > 15000 then
                fail("Rin skill read stuck in phase " .. tostring(BridgeTask.readPhase))
            end
            return
        end
        setPhase("check_skill", STEP_MS)
    end

    handlers.check_skill = function()
        local pages = state.skillPages
        local e = entryOf(state.rkeySkill)
        local info = infoOf(state.rSkill)
        local bx = BridgeData.bookXpOf(Bridge.store)
        local be = state.skillKey ~= nil and bx[state.skillKey] or nil
        addCheck(state.checks, "rin_skill_entry_done",
            e ~= nil and e.done == true and (tonumber(e.p) or 0) >= pages,
            "entry=" .. tostring(e ~= nil and (tostring(e.p) .. "/done=" .. tostring(e.done)) or "nil")
                .. " pages=" .. tostring(pages) .. " ff_ticks=" .. tostring(state.ffTicks))
        addCheck(state.checks, "rin_skill_info_read",
            info ~= nil and info.status == "read" and info.read == pages,
            "status=" .. tostring(info ~= nil and info.status or nil)
                .. " read=" .. tostring(info ~= nil and info.read or nil) .. " pages=" .. tostring(pages))
        addCheck(state.checks, "rin_skill_item_field_untouched",
            itemReadPages(state.rSkill) == 0 and itemReadPages(state.pSkill) == pages,
            "rin_item_pages=" .. tostring(itemReadPages(state.rSkill))
                .. " player_item_pages=" .. tostring(itemReadPages(state.pSkill))
                .. " player_pages=" .. tostring(pages))
        addCheck(state.checks, "rin_skill_multiplier_applied",
            be ~= nil and math.abs((tonumber(be.m) or 0) - state.skillMult) < 0.0001
                and (tonumber(be.max) or -1) == state.skillMax,
            "bookXp=" .. tostring(be ~= nil and (tostring(be.m) .. "/" .. tostring(be.max)) or "nil")
                .. " expected_m=" .. tostring(state.skillMult) .. " expected_max=" .. tostring(state.skillMax))
        setPhase("player_read_lit", STEP_MS)
    end

    handlers.player_read_lit = function()
        local pages = simulatePlayerRead(state.player, state.pLit)
        local info = infoOf(state.pLit)
        local e = entryOf(state.rkeyLit)
        addCheck(state.checks, "player_read_lit_item_marked", itemReadPages(state.pLit) == pages,
            "item_pages_read=" .. tostring(itemReadPages(state.pLit)) .. " pages=" .. tostring(pages))
        addCheck(state.checks, "player_read_lit_not_rin_pages",
            info ~= nil and info.read == 0 and e == nil,
            "rin_read=" .. tostring(info ~= nil and info.read or nil)
                .. " store_entry=" .. tostring(e ~= nil))
        addCheck(state.checks, "player_read_lit_not_rin_done",
            info ~= nil and info.status ~= "read",
            "status=" .. tostring(info ~= nil and info.status or nil))
        setPhase("rin_start_lit", STEP_MS)
    end

    handlers.rin_start_lit = function()
        local okStart = startRinRead(state.rLit)
        addCheck(state.checks, "rin_lit_read_started", okStart, "result=" .. tostring(state.taskRes))
        if not okStart then fail("Rin read task refused lit book: " .. tostring(state.taskRes)) return end
        setPhase("rin_ff_lit", STEP_MS)
    end

    handlers.rin_ff_lit = function(now)
        if BridgeTask.active == true and BridgeTask.kind == "read" then
            if BridgeTask.readPhase == "read" then
                if not state.ffMarked then
                    state.ffMarked = true
                    addCheck(state.checks, "rin_lit_readkey_matches",
                        BridgeTask.readKey == state.rkeyLit,
                        "readKey=" .. tostring(BridgeTask.readKey) .. " rkey=" .. tostring(state.rkeyLit))
                end
                state.ffTicks = state.ffTicks + 1
                if not state.ffLogged then
                    state.ffLogged = true
                    logLine("FF start kind=lit span_h=" .. tostring(BridgeTask.readSpanH)
                        .. " pages=" .. tostring(state.litPages))
                end
                BridgeTask.readStartH = (tonumber(BridgeTask.readStartH) or 0)
                    - (tonumber(BridgeTask.readSpanH) or 1) * FF_STEP
                if state.ffTicks > MAX_FF_TICKS then
                    fail("fast-forward did not finish lit read in " .. tostring(MAX_FF_TICKS) .. " ticks")
                end
                return
            end
            if now - state.waitStart > 15000 then
                fail("Rin lit read stuck in phase " .. tostring(BridgeTask.readPhase))
            end
            return
        end
        setPhase("check_lit", STEP_MS)
    end

    handlers.check_lit = function()
        local pages = state.litPages
        local e = entryOf(state.rkeyLit)
        local info = infoOf(state.rLit)
        addCheck(state.checks, "rin_lit_entry_done",
            e ~= nil and e.done == true and (tonumber(e.p) or 0) >= pages,
            "entry=" .. tostring(e ~= nil and (tostring(e.p) .. "/done=" .. tostring(e.done)) or "nil")
                .. " pages=" .. tostring(pages) .. " ff_ticks=" .. tostring(state.ffTicks))
        addCheck(state.checks, "rin_lit_info_read",
            info ~= nil and info.status == "read" and info.read == pages,
            "status=" .. tostring(info ~= nil and info.status or nil)
                .. " read=" .. tostring(info ~= nil and info.read or nil) .. " pages=" .. tostring(pages))
        addCheck(state.checks, "rin_lit_item_field_untouched",
            itemReadPages(state.rLit) == 0 and itemReadPages(state.pLit) == pages,
            "rin_item_pages=" .. tostring(itemReadPages(state.rLit))
                .. " player_item_pages=" .. tostring(itemReadPages(state.pLit))
                .. " player_pages=" .. tostring(pages))
        setPhase("legacy_seed", STEP_MS)
    end

    handlers.legacy_seed = function()
        local body = Bridge.body
        local legacy = nil
        pcall(function() legacy = body:getInventory():AddItem(state.skill.full) end)
        clearStore(state.rkeySkill, state.skillKey)
        local bx = BridgeData.bookXpOf(Bridge.store)
        bx[state.skillKey] = { m = state.skillMult, max = state.skillMax }
        local info = legacy ~= nil and infoOf(legacy) or nil
        local e = entryOf(state.rkeySkill)
        addCheck(state.checks, "legacy_item_unread_and_seed_done",
            legacy ~= nil and itemReadPages(legacy) == 0 and info ~= nil and info.status == "read"
                and info.read == state.skillPages,
            "item_pages=" .. tostring(legacy ~= nil and itemReadPages(legacy) or nil)
                .. " status=" .. tostring(info ~= nil and info.status or nil)
                .. " read=" .. tostring(info ~= nil and info.read or nil)
                .. " pages=" .. tostring(state.skillPages))
        addCheck(state.checks, "legacy_seed_entry_persisted",
            e ~= nil and e.done == true and (tonumber(e.p) or 0) >= state.skillPages,
            "entry=" .. tostring(e ~= nil and (tostring(e.p) .. "/done=" .. tostring(e.done)) or "nil"))
        clearStore(state.rkeySkill, state.skillKey)
        clearStore(state.rkeyLit, nil)
        setPhase("finish", STEP_MS)
    end

    handlers.finish = function()
        finish()
    end

    onTick = function()
        if finished then return end
        local now = getTimestampMs()
        if now - state.startMs > TOTAL_TIMEOUT_MS then
            fail("timeout after " .. tostring(TOTAL_TIMEOUT_MS) .. " ms in phase " .. tostring(state.phase))
            return
        end
        if now < state.waitUntil then return end
        local handler = handlers[state.phase]
        if handler == nil then
            fail("unknown phase " .. tostring(state.phase))
            return
        end
        local ok, err = pcall(handler, now)
        if not ok then
            fail("phase " .. tostring(state.phase) .. " error: " .. tostring(err))
        end
    end

    if Bridge == nil or BridgeTask == nil or BridgeSkills == nil or BridgeData == nil then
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
    state.player = p
    pcall(function() p:setGodMod(true) end)
    pcall(function() p:setInvisible(true) end)
    pcall(function() p:setZombiesDontAttack(true) end)
    pcall(function() getGameTime():setTimeOfDay(12) end)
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
    pcall(function() if Bridge.setMode ~= nil then Bridge.setMode("follow") end end)
    logLine(string.format("STAGE player=%.1f,%.1f,%.0f noon_ok=1", state.px, state.py, state.pz))
    state.startMs = getTimestampMs()
    state.waitStart = state.startMs
    state.waitUntil = state.startMs + STEP_MS
    Events.OnTick.Add(onTick)
end

return BridgeReadTrial
