BridgeTombFitTrial = BridgeTombFitTrial or {}
local Trial = BridgeTombFitTrial

-- Dev-only harness mode (--tombfit): with Size Matters and Tomb's Body loaded, does a fresh
-- companion get a deterministic neutral Tomb profile instead of a captured random Size Matters
-- zombie build or cleared VSM_BodyModel, and does an explicit Original model survive a respawn?
-- Also dresses her with vanilla clothing and takes a screenshot for the visual clipping check.
-- Nothing here touches the published Bridge mod: all calls go through its public Lua API.

local TAG = "BRIDGE_TOMB_FIT"
local SPAWN_TIMEOUT_MS = 15000
local TOTAL_TIMEOUT_MS = 90000
local SETTLE_MS = 700
local STEP_MS = 200

local Capture = nil
pcall(function() Capture = require "PZHarness/Capture" end)

local OUTFIT_ROUNDS = {
    { id = "vanilla", items = { "Base.Tshirt_WhiteTINT", "Base.Shirt_FormalWhite", "Base.Jacket_Black",
        "Base.Trousers", "Base.Trousers_DefaultTEXTURE" } },
    { id = "frockin_cotton_dress", items = { "Base.Cotton_LongDress" } },
    { id = "frockin_leather_dress", items = { "Base.Leather_LongDress_LS" } },
    { id = "vge", items = { "VGE.Shirt_TacticalBlue", "VGE.Jacket_FBI", "VGE.Trousers_TacticalGray" } },
    { id = "tombwardrobe", items = { "TombAlternative.Turtleneck", "TombAlternative.LeatherPantsTight" } },
    { id = "tombwardrobe_boots_off", muscle = 0,
        items = { "TombAlternative.Turtleneck", "TombAlternative.LeatherPantsTight", "TombAlternative.Shoes_Regular_Boot" } },
    { id = "tombwardrobe_boots_fit", muscle = 1,
        items = { "TombAlternative.Turtleneck", "TombAlternative.LeatherPantsTight", "TombAlternative.Shoes_Regular_Boot" } },
    { id = "tombwardrobe_boots_muscular", muscle = 2,
        items = { "TombAlternative.Turtleneck", "TombAlternative.LeatherPantsTight", "TombAlternative.Shoes_Regular_Boot" } },
    { id = "goth_thigh_direct", muscle = 0,
        items = { "TombAlternative.Turtleneck", "TombAlternative.LeatherPantsTight", "TombAlternative.Shoes_Goth_Thigh" } },
    { id = "goth_thigh_transmog", muscle = 0, transmogFrom = "Base.Shoes_CowboyBoots_Black",
        transmogTo = "TombAlternative.Shoes_Goth_Thigh",
        items = { "TombAlternative.Turtleneck", "TombAlternative.LeatherPantsTight", "Base.Shoes_CowboyBoots_Black" } },
    { id = "open_hoodie", items = { "Base.HoodieDOWN_WhiteTINTOPEN", "Base.Trousers_DefaultTEXTURE" } },
    { id = "vanilla_hoodie", items = { "Base.HoodieDOWN_WhiteTINT", "Base.Trousers_DefaultTEXTURE" } },
}

local function logLine(text)
    print(TAG .. " " .. tostring(text))
end

local function modList()
    local out = {}
    local ok = pcall(function()
        local mods = getActivatedMods()
        if mods == nil then return end
        if type(mods) == "table" then
            for _, id in ipairs(mods) do out[#out + 1] = tostring(id) end
        elseif type(mods.size) == "function" and type(mods.get) == "function" then
            for i = 0, mods:size() - 1 do out[#out + 1] = tostring(mods:get(i)) end
        end
    end)
    if not ok then return out end
    return out
end

local function hasMod(id)
    for _, raw in ipairs(modList()) do
        local name = tostring(raw):gsub("^[\\/]+", "")
        if name == id or name:match("[\\/]" .. id .. "$") then return true end
    end
    return false
end

local function tombActive()
    return hasMod("TombBody") or hasMod("TombBodyCompat")
end

local function modelInfo(b)
    local info = { script = "?", skin = "?", female = "?" }
    if b == nil then return info end
    pcall(function()
        local hv = b:getHumanVisual()
        if hv == nil then return end
        pcall(function() info.skin = tostring(hv:getSkinTexture()) end)
        pcall(function() info.female = tostring(hv:isFemale()) end)
        pcall(function()
            local ms = hv:getModelScript()
            if ms ~= nil then info.script = tostring(ms:getName()) end
        end)
    end)
    return info
end

local function addCheck(checks, name, pass, detail)
    checks[#checks + 1] = { name = name, pass = pass == true, detail = tostring(detail) }
    logLine(string.format("CHECK name=%s pass=%s detail=%s", name, pass and "true" or "false", tostring(detail)))
end

local function summary(profile)
    if type(profile) ~= "table" then return "nil" end
    return string.format("model=%s height=%s shape=%s muscle=%s", tostring(profile.bodyModel),
        tostring(profile.height), tostring(profile.shape), tostring(profile.muscle))
end

local function expectedProfile(wantModel)
    local neutral = BridgeSizeMatterCompat.neutralProfile()
    if neutral == nil then return nil end
    local copy = BridgeSizeMatterCompat.copyProfile(neutral)
    if copy == nil then return nil end
    copy.bodyModel = wantModel
    return BridgeSizeMatterCompat.cleanProfile(copy)
end

local function wornState(b)
    local out = { n = 0, types = {}, sig = "none", legs = false, top = false }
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
                out.n = out.n + 1
                out.types[t] = true
                rows[#rows + 1] = loc .. "|" .. t
                local low = string.lower(loc)
                if string.find(low, "leg", 1, true) or string.find(low, "pant", 1, true)
                        or string.find(low, "trouser", 1, true) then
                    out.legs = true
                end
                if string.find(low, "torso", 1, true) or string.find(low, "jacket", 1, true)
                        or string.find(low, "shirt", 1, true) then
                    out.top = true
                end
            end
        end
    end)
    table.sort(rows)
    out.sig = table.concat(rows, ";")
    return out
end

local function wornItemOfType(b, fullType)
    local found = nil
    if b == nil or type(fullType) ~= "string" then return nil end
    pcall(function()
        local worn = b:getWornItems()
        for i = 0, worn:size() - 1 do
            local it = worn:getItemByIndex(i)
            if it ~= nil and tostring(it:getFullType()) == fullType then
                found = it
                break
            end
        end
    end)
    return found
end

local function visualTypes(b)
    local types, n = {}, 0
    pcall(function()
        local visuals = b:getItemVisuals()
        for i = 0, visuals:size() - 1 do
            local iv = visuals:get(i)
            if iv ~= nil then
                local t = nil
                pcall(function() t = tostring(iv:getItemType()) end)
                if t ~= nil and t ~= "" then
                    types[t] = true
                    n = n + 1
                end
            end
        end
    end)
    return types, n
end

local function checkProfile(state, label, wantModel)
    local compat = BridgeSizeMatterCompat
    local body = Bridge.body
    local profile = compat.profileOf(Bridge.store)
    local captured = body ~= nil and compat.captureProfile(body) or nil
    local expected = expectedProfile(wantModel)
    addCheck(state.checks, label .. "_profile_present", profile ~= nil, summary(profile))
    addCheck(state.checks, label .. "_neutral", profile ~= nil and expected ~= nil
        and compat.sameProfile(profile, expected), summary(profile) .. " expected " .. summary(expected))
    addCheck(state.checks, label .. "_model", profile ~= nil and profile.bodyModel == wantModel,
        string.format("got=%s want=%s", tostring(profile ~= nil and profile.bodyModel or nil), tostring(wantModel)))
    addCheck(state.checks, label .. "_body_profile", captured ~= nil and profile ~= nil
        and compat.sameProfile(captured, profile), "captured=" .. summary(captured) .. " record=" .. summary(profile))
    local md = {}
    pcall(function() md = body:getModData() end)
    addCheck(state.checks, label .. "_moddata_model", md.VSM_BodyModel == wantModel,
        "VSM_BodyModel=" .. tostring(md.VSM_BodyModel))
    addCheck(state.checks, label .. "_managed", md.VSM_CompanionManaged == true,
        "VSM_CompanionManaged=" .. tostring(md.VSM_CompanionManaged))
    local tokens = md.VSM_MorphZombieToken == nil and md.VSM_ProfessionMorphToken == nil
        and md.VSM_MorphProfession == nil and md.VSM_ALifeBody_v1 == nil
    addCheck(state.checks, label .. "_tokens_cleared", tokens,
        string.format("zombie=%s profession=%s assignment=%s alife=%s",
            tostring(md.VSM_MorphZombieToken), tostring(md.VSM_ProfessionMorphToken),
            tostring(md.VSM_MorphProfession), tostring(md.VSM_ALifeBody_v1)))
    local script = "?"
    pcall(function()
        local ms = body:getHumanVisual():getModelScript()
        if ms ~= nil then script = tostring(ms:getName()) end
    end)
    logLine(string.format("SAMPLE %s body=%s profile=%s model_script=%s", label,
        tostring(body:isFemale()), summary(profile), script))
    return profile
end

local function equipOn(state, round, whoLabel, b)
    local equipped = 0
    if b == nil then return 0 end
    pcall(function()
        local worn = b:getWornItems()
        for i = worn:size() - 1, 0, -1 do
            local it = worn:getItemByIndex(i)
            if it ~= nil then pcall(function() b:removeWornItem(it) end) end
        end
    end)
    for _, fullType in ipairs(round.items or {}) do
        local item = nil
        pcall(function() item = b:getInventory():AddItem(fullType) end)
        if item == nil then
            logLine("SKIP outfit who=" .. whoLabel .. " round=" .. round.id .. " type=" .. fullType .. " reason=item_unavailable")
        else
            if string.find(fullType, "WhiteTINT", 1, true) then
                pcall(function() item:getVisual():setTint(ImmutableColor.new(1, 1, 1)) end)
                pcall(function() item:synchWithVisual() end)
            end
            local okPut, put = pcall(function() return BridgeInventory.putOn(b, item) == true end)
            if okPut and put then
                equipped = equipped + 1
                logLine("EQUIP who=" .. whoLabel .. " round=" .. round.id .. " type=" .. fullType
                    .. " slot=" .. tostring(item:getBodyLocation()))
            else
                logLine("SKIP outfit who=" .. whoLabel .. " round=" .. round.id .. " type=" .. fullType
                    .. " reason=puton_failed err=" .. tostring(put))
                pcall(function() b:getInventory():Remove(item) end)
            end
        end
    end
    pcall(function() BridgeInventory.applyWorn(b) end)
    pcall(function() b:resetModelNextFrame() end)
    return equipped
end

local function equipOutfit(state, round)
    local equipped = equipOn(state, round, "companion", Bridge.body)
    if state.comparePlayer then
        equipOn(state, round, "player", getSpecificPlayer(0))
    end
    return equipped
end

function Trial.run(done)
    local finished = false
    local onTick = nil
    local state = {
        startMs = getTimestampMs(), waitStart = getTimestampMs(), waitUntil = 0, phase = "prepare",
        checks = {}, equipped = 0, roundIndex = 0, roundId = "", spawnCall = nil, respawnCall = nil,
        px = 0, py = 0, pz = 0, x = 0, y = 0, z = 0,
    }

    local function finish()
        if finished then return end
        finished = true
        if onTick ~= nil then Events.OnTick.Remove(onTick) end
        local failed, passed = 0, 0
        for _, c in ipairs(state.checks) do
            if c.pass then passed = passed + 1 else failed = failed + 1 end
        end
        logLine(string.format("RESULT verdict=%s checks=%d passed=%d failed=%d phase=%s matched=%d elapsed_ms=%d",
            failed == 0 and "PASS" or "FAIL", #state.checks, passed, failed, tostring(state.phase),
            state.matched or 0, getTimestampMs() - state.startMs))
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

    local handlers = {}

    handlers.prepare = function()
        local b = Bridge.body
        if Bridge.alive() and b ~= nil then
            pcall(function() Bridge.hideBody(b, true) end)
            pcall(function() Bridge.despawn(true) end)
        end
        pcall(function()
            local app = BridgeData.appearanceOf(Bridge.store)
            if type(app) == "table" then app.vsmBody = nil end
        end)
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
            setPhase("check_spawn", SETTLE_MS)
            return
        end
        if now - state.waitStart > SPAWN_TIMEOUT_MS then
            fail("companion did not spawn; call=" .. tostring(state.spawnCall))
        end
    end

    handlers.check_spawn = function()
        local body = Bridge.body
        if body == nil then fail("no body at check_spawn") return end
        if state.sizeMode then
            local want = BridgeSizeMatterCompat.bodyModelsAvailable() and "tomb" or "original"
            local profile = checkProfile(state, "fresh", want)
            logLine(string.format("STAGE fresh spawn_call=%s body=%s profile=%s model_script_diag_only",
                tostring(state.spawnCall), tostring(body:isFemale()), summary(profile)))
        else
            local player = getSpecificPlayer(0)
            local pm, bm = modelInfo(player), modelInfo(body)
            local wantScript = body:isFemale() and "FemaleBody" or "MaleBody"
            addCheck(state.checks, "tombonly_model_script", bm.script == wantScript,
                string.format("body=%s want=%s player=%s", bm.script, wantScript, pm.script))
            logLine(string.format("TOMBONLY player_script=%s body_script=%s player_female=%s body_female=%s player_skin=%s body_skin=%s size_active=false",
                pm.script, bm.script, pm.female, bm.female, pm.skin, bm.skin))
            logLine(string.format("STAGE fresh spawn_call=%s body=%s size_matters=false",
                tostring(state.spawnCall), tostring(body:isFemale())))
        end
        setPhase("equip", 0)
    end

    handlers.equip = function()
        local body = Bridge.body
        if body == nil then fail("no body at equip") return end
        local round = OUTFIT_ROUNDS[state.roundIndex + 1]
        if round == nil then fail("no outfit round") return end
        state.roundId = round.id
        local level = tonumber(round.muscle) or 0
        local okSet, setRes = pcall(function() return Bridge.setMuscle(level) end)
        logLine("STAGE muscle round=" .. round.id .. " level=" .. tostring(level)
            .. " ok=" .. tostring(okSet) .. " result=" .. tostring(setRes))
        setPhase("equip_apply", SETTLE_MS)
    end

    handlers.equip_apply = function()
        local body = Bridge.body
        if body == nil then fail("no body at equip_apply") return end
        local round = OUTFIT_ROUNDS[state.roundIndex + 1]
        if round == nil then fail("no outfit round at equip_apply") return end
        state.equipped = equipOutfit(state, round)
        if round.transmogFrom ~= nil and round.transmogTo ~= nil then
            local item = wornItemOfType(body, round.transmogFrom)
            local okT, resT = pcall(function()
                return BridgeTransmog ~= nil and BridgeTransmog.request ~= nil
                    and BridgeTransmog.request("transmogrify", item, { target = round.transmogTo })
            end)
            logLine("STAGE transmog round=" .. round.id .. " from=" .. tostring(round.transmogFrom)
                .. " to=" .. tostring(round.transmogTo) .. " item=" .. tostring(item ~= nil)
                .. " ok=" .. tostring(okT) .. " result=" .. tostring(resT))
        end
        pcall(function() BridgeInventory.addCustomVisuals(body, Bridge.store) end)
        logLine("STAGE outfit round=" .. round.id .. " equipped=" .. tostring(state.equipped))
        setPhase("equip_check", 400)
    end

    handlers.equip_check = function()
        local body = Bridge.body
        if body == nil then fail("no body at equip_check") return end
        local worn = wornState(body)
        local visuals, visualN = visualTypes(body)
        local missing = {}
        for t in pairs(worn.types) do
            if visuals[t] ~= true then missing[#missing + 1] = t end
        end
        table.sort(missing)
        addCheck(state.checks, state.roundId .. "_worn", state.equipped >= 1 and worn.n >= 1,
            string.format("equipped=%d worn=%d legs=%s top=%s sig=%s",
                state.equipped, worn.n, tostring(worn.legs), tostring(worn.top), worn.sig))
        addCheck(state.checks, state.roundId .. "_visuals", #missing == 0 and visualN >= worn.n,
            string.format("visuals=%d worn=%d missing=%s", visualN, worn.n,
                #missing > 0 and table.concat(missing, ",") or "none"))
        if state.roundIndex == 0 then
            pcall(function()
                for _ = 1, 6 do getCore():doZoomScroll(0, -1) end
            end)
        end
        setPhase("shot", 500)
    end

    handlers.shot = function()
        local mark = (PZHarness ~= nil and PZHarness.run ~= nil and PZHarness.run.mark) or TAG
        local shotName = "tombfit_" .. state.roundId
        if Capture ~= nil then
            local okShot, shotErr = pcall(Capture.screenshot, mark, shotName)
            logLine("SHOT name=" .. shotName .. " ok=" .. tostring(okShot) .. " err=" .. tostring(shotErr))
        end
        state.roundIndex = state.roundIndex + 1
        if OUTFIT_ROUNDS[state.roundIndex + 1] ~= nil then
            setPhase("equip", STEP_MS)
            return
        end
        if state.sizeMode then
            setPhase("original_set", STEP_MS)
        else
            state.matched = 1
            finish()
        end
    end

    handlers.original_set = function()
        local body = Bridge.body
        if body == nil then fail("no body at original_set") return end
        local current = BridgeSizeMatterCompat.profileOf(Bridge.store)
        if current == nil then fail("no profile before original_set") return end
        local changed = BridgeSizeMatterCompat.withField(current, "bodyModel", "original")
        local okSet, setRes = pcall(function() return Bridge.setVsmBody(changed) end)
        logLine("SET original ok=" .. tostring(okSet) .. " result=" .. tostring(setRes))
        setPhase("original_check", SETTLE_MS)
    end

    handlers.original_check = function()
        local body = Bridge.body
        if body == nil then fail("no body at original_check") return end
        local profile = checkProfile(state, "explicit_original", "original")
        logLine("STAGE explicit_original profile=" .. summary(profile))
        pcall(function() Bridge.hideBody(body, true) end)
        state.x, state.y, state.z = state.px + 1, state.py, state.pz
        pcall(function() state.x, state.y, state.z = body:getX(), body:getY(), body:getZ() end)
        pcall(function() Bridge.despawn(true) end)
        Bridge.store.bodyId = nil
        Bridge.store.onlineId = nil
        setPhase("respawn_call", STEP_MS)
    end

    handlers.respawn_call = function()
        pcall(function() Bridge.parked = false end)
        local ok, res = pcall(function() return Bridge.spawnZombie(state.x, state.y, state.z) end)
        state.respawnCall = ok and tostring(res) or ("error " .. tostring(res))
        setPhase("respawn_wait", STEP_MS)
    end

    handlers.respawn_wait = function(now)
        if Bridge.alive() and Bridge.body ~= nil then
            pcall(function()
                Bridge.hiddenSince = nil
                Bridge.hideBody(Bridge.body, false)
            end)
            setPhase("respawn_check", SETTLE_MS)
            return
        end
        if now - state.waitStart > SPAWN_TIMEOUT_MS then
            fail("companion did not respawn; call=" .. tostring(state.respawnCall))
        end
    end

    handlers.respawn_check = function()
        local body = Bridge.body
        if body == nil then fail("no body at respawn_check") return end
        local profile = checkProfile(state, "respawn", "original")
        logLine(string.format("STAGE respawn spawn_call=%s profile=%s", tostring(state.respawnCall), summary(profile)))
        setPhase("restore_tomb", STEP_MS)
    end

    handlers.restore_tomb = function()
        local current = BridgeSizeMatterCompat.profileOf(Bridge.store)
        if current == nil then fail("no profile at restore_tomb") return end
        local changed = BridgeSizeMatterCompat.withField(current, "bodyModel", "tomb")
        local okSet, setRes = pcall(function() return Bridge.setVsmBody(changed) end)
        logLine("SET tomb ok=" .. tostring(okSet) .. " result=" .. tostring(setRes))
        setPhase("final_check", SETTLE_MS)
    end

    handlers.final_check = function()
        local body = Bridge.body
        if body == nil then fail("no body at final_check") return end
        local profile = checkProfile(state, "restored_tomb", "tomb")
        logLine("STAGE final profile=" .. summary(profile))
        state.matched = 1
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
    local sizeOk = BridgeSizeMatterCompat ~= nil
        and type(BridgeSizeMatterCompat.available) == "function"
        and BridgeSizeMatterCompat.available() == true
    state.sizeMode = sizeOk
    state.comparePlayer = not sizeOk
    if sizeOk then
        if type(BridgeSizeMatterCompat.bodyModelsAvailable) ~= "function"
                or BridgeSizeMatterCompat.bodyModelsAvailable() ~= true then
            logLine("RESULT verdict=SKIP reason=tomb_body_unavailable")
            if done ~= nil then done() end
            return
        end
    elseif not tombActive() then
        logLine("RESULT verdict=SKIP reason=tomb_or_size_matters_unavailable")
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
    if state.comparePlayer then
        pcall(function() p:setFemale(true) end)
        pcall(function() p:getDescriptor():setFemale(true) end)
        pcall(function() p:getHumanVisual():setSkinTextureName("FemaleBody01") end)
        pcall(function() p:resetModel() end)
        logLine("TOMBONLY compare_player=true player_set_female=true")
    end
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
    pcall(function() Bridge.setMode("follow") end)
    logLine(string.format("STAGE player=%.1f,%.1f,%.0f expect_model=%s", state.px, state.py, state.pz,
        BridgeSizeMatterCompat.bodyModelsAvailable() and "tomb" or "original"))
    state.startMs = getTimestampMs()
    state.waitStart = state.startMs
    Events.OnTick.Add(onTick)
end

return BridgeTombFitTrial
