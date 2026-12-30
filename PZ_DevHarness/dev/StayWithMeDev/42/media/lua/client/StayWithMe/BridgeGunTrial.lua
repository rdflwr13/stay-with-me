BridgeGunTrial = BridgeGunTrial or {}
local Trial = BridgeGunTrial

-- Dev-only harness mode (--guntrial): gives the companion a CJ's Armory (CJGuns) pistol, loaded
-- magazines and loose 9mm ammo, assigns it as her primary gun, then checks that the idle reload
-- (insert a loaded magazine) and magazine care (fill a spare magazine from loose ammo) complete
-- with no Lua errors and no zombies. Requires Gunworks (SWMG) and CJGunAttachments through
-- SWM_EXTRA_MODS. Nothing here touches production behavior.

local TAG = "BRIDGE_GUN_TRIAL"
local GUN_TYPE = "CJGuns.P38"
local MAG_TYPE = "CJGuns.P38Mag"
local AMMO_TYPE = "Base.Bullets9mm"
local MAG_CAP = 8
local LOADED_MAGS = 2
local LOOSE_STACKS = 8 -- Base.Bullets9mm is a 5-round stack; 8 stacks = 40 rounds
local PLAYER_X, PLAYER_Y, PLAYER_Z = 10817, 10148, 0
local BRIDGE_X, BRIDGE_Y = 10821, 10148
local SPAWN_TIMEOUT_MS = 15000
local SETTLE_MS = 750
local RELOAD_TIMEOUT_MS = 30000
local MAGCARE_TIMEOUT_MS = 30000
local TOTAL_TIMEOUT_MS = 120000

local function logLine(text)
    print(TAG .. " " .. tostring(text))
end

local function addCheck(checks, name, pass, detail)
    checks[#checks + 1] = { name = name, pass = pass == true, detail = tostring(detail) }
    logLine(string.format("CHECK name=%s pass=%s detail=%s", name, pass and "true" or "false", tostring(detail)))
end

local function protectPlayer(p)
    if p == nil then return end
    pcall(function() p:setGodMod(true) end)
    pcall(function() p:setInvisible(true) end)
    pcall(function() p:setZombiesDontAttack(true) end)
end

local function itemExists(fullType)
    local found = false
    pcall(function() found = ScriptManager.instance:getItem(fullType) ~= nil end)
    return found
end

local function bodyItems(b)
    if BridgeInventoryScan ~= nil and type(BridgeInventoryScan.items) == "function" then
        local ok, list = pcall(BridgeInventoryScan.items, b)
        if ok and type(list) == "table" then return list end
    end
    return {}
end

local function itemFullType(item)
    local full = nil
    pcall(function() full = item:getFullType() end)
    return full
end

local function countLoose(b, fullType)
    local total = 0
    for _, it in ipairs(bodyItems(b)) do
        if itemFullType(it) == fullType then
            total = total + (tonumber(BridgeGunRules.itemCount(it)) or 0)
        end
    end
    return total
end

local function countMags(b, fullType)
    local total, loaded, rounds = 0, 0, 0
    for _, it in ipairs(bodyItems(b)) do
        if itemFullType(it) == fullType then
            total = total + 1
            local r = tonumber(BridgeGunRules.roundsOf(it)) or 0
            rounds = rounds + r
            if r > 0 then loaded = loaded + 1 end
        end
    end
    return total, loaded, rounds
end

local function addItem(b, fullType)
    local item = nil
    pcall(function() item = b:getInventory():AddItem(fullType) end)
    return item
end

local function roundCount(item)
    if item == nil then return 0 end
    local ok, n = pcall(BridgeGunRules.roundsOf, item)
    return ok and (tonumber(n) or 0) or 0
end

local function gunInfoText()
    if BridgeGunfight == nil then return "no BridgeGunfight" end
    return string.format("state=%s info=%s rounds=%s reloadStage=%s magCareStage=%s suspended=%s",
        tostring(BridgeGunfight.state), tostring(BridgeGunfight.info), tostring(BridgeGunfight.rounds),
        tostring(BridgeGunfight.reloadStage), tostring(BridgeGunfight.magCareStage), tostring(BridgeGunfight.suspended))
end

function Trial.run(done)
    local finished = false
    local onTick = nil
    local state = {
        startMs = getTimestampMs(), phase = "setup", waitStart = getTimestampMs(), waitUntil = 0,
        checks = {}, gunId = nil, careMagId = nil, reloadStages = {}, sawReload = false, sawMagCare = false,
        before = {}, afterReload = {}, beforeCare = {}, afterCare = {},
        gunExists = itemExists(GUN_TYPE), magExists = itemExists(MAG_TYPE), ammoExists = itemExists(AMMO_TYPE),
    }

    local function finish(verdict, reason)
        if finished then return end
        finished = true
        if onTick ~= nil then Events.OnTick.Remove(onTick) end
        local passed, failed, failedNames = 0, 0, {}
        for _, c in ipairs(state.checks) do
            if c.pass then passed = passed + 1 else failed = failed + 1 failedNames[#failedNames + 1] = c.name end
        end
        if Bridge ~= nil and type(Bridge.diagLines) == "function" then
            local ok, lines = pcall(Bridge.diagLines)
            if ok and type(lines) == "table" and #lines > 0 then
                logLine("DIAG " .. table.concat(lines, " "))
            end
        end
        local tail = ""
        if reason ~= nil then tail = tail .. " reason=" .. tostring(reason) end
        if #failedNames > 0 then tail = tail .. " failed=" .. table.concat(failedNames, ",") end
        logLine(string.format("RESULT verdict=%s checks=%d passed=%d failed=%d phase=%s elapsed_ms=%d%s",
            verdict, #state.checks, passed, failed, tostring(state.phase), getTimestampMs() - state.startMs, tail))
        if done ~= nil then done() end
    end

    local function setPhase(name, waitMs)
        state.phase = name
        state.waitStart = getTimestampMs()
        state.waitUntil = state.waitStart + (waitMs or 0)
    end

    local handlers = {}

    handlers.setup = function()
        local p = getSpecificPlayer(0)
        if p == nil then finish("FAIL", "no_player") return end
        local gunworks, cj = false, false
        pcall(function() gunworks = getActivatedMods():contains("SWMG") == true end)
        pcall(function() cj = getActivatedMods():contains("CJGunAttachments") == true end)
        logLine(string.format("STAGE mods gunworks=%s cj_armory=%s gun=%s mag=%s ammo=%s",
            tostring(gunworks), tostring(cj), tostring(state.gunExists), tostring(state.magExists), tostring(state.ammoExists)))
        if not (gunworks and state.gunExists and state.magExists and state.ammoExists) then
            logLine("STAGE hint=SWM_EXTRA_MODS must include Gunworks_gang_framework and CJGunAttachments")
            finish("FAIL", "cj_armory_missing")
            return
        end
        protectPlayer(p)
        pcall(function() PZHarness.Fixtures.teleportToMiddle(p, PLAYER_X, PLAYER_Y, PLAYER_Z) end)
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
        pcall(function() Bridge.setMode("follow") end)
        local okCall, callRes = pcall(function() return Bridge.spawnZombie(BRIDGE_X, BRIDGE_Y, PLAYER_Z) end)
        logLine(string.format("STAGE setup player=%d,%d,%d bridge=%d,%d spawn=%s",
            PLAYER_X, PLAYER_Y, PLAYER_Z, BRIDGE_X, BRIDGE_Y, okCall and tostring(callRes) or ("error " .. tostring(callRes))))
        setPhase("wait_body", 100)
    end

    handlers.wait_body = function(now)
        local alive = false
        pcall(function() alive = Bridge.alive() == true end)
        local body = Bridge.body
        local square = nil
        if body ~= nil then pcall(function() square = body:getCurrentSquare() end) end
        if alive and body ~= nil and square ~= nil then
            setPhase("settle", SETTLE_MS)
            return
        end
        if now - state.waitStart > SPAWN_TIMEOUT_MS then
            finish("FAIL", "companion_missing")
        end
    end

    handlers.settle = function()
        setPhase("stage", 0)
    end

    handlers.stage = function()
        local body = Bridge.body
        if body == nil then finish("FAIL", "no_body") return end
        if BridgeGunfight ~= nil and BridgeGunfight.assignedId ~= nil then
            pcall(function() BridgeGunfight.unassign(body, "guntrial stage") end)
        end
        local setRes, combRes, verboseRes = "", "", ""
        pcall(function() setRes = tostring(Bridge.run("0 guns use on reserve free melee off reload on mags off")) end)
        pcall(function() combRes = tostring(Bridge.run("0 combat bodyguard")) end)
        pcall(function() verboseRes = tostring(Bridge.run("0 verbose on")) end)
        logLine("SETTINGS result=" .. setRes .. " combat=" .. combRes .. " verbose=" .. verboseRes)
        if BridgeGunfight ~= nil then BridgeGunfight.magCareAt = nil end

        local gun = addItem(body, GUN_TYPE)
        if gun == nil then finish("FAIL", "gun_add_failed") return end
        BridgeGunRules.setRounds(gun, 0, false)
        state.gunId = gun:getID()
        for _ = 1, LOADED_MAGS do
            local mag = addItem(body, MAG_TYPE)
            if mag ~= nil then BridgeGunRules.setRounds(mag, MAG_CAP, false) end
        end
        local probe = "none"
        for _ = 1, LOOSE_STACKS do
            local ammo = addItem(body, AMMO_TYPE)
            if ammo ~= nil and probe == "none" then
                local c, u, m = -1, -1, -1
                pcall(function() c = ammo:getCount() end)
                pcall(function() u = ammo:getCurrentUses() end)
                pcall(function() m = ammo:getMaxUses() end)
                probe = string.format("count=%s uses=%s maxUses=%s", tostring(c), tostring(u), tostring(m))
            end
        end
        if Bridge ~= nil and type(Bridge.itemsChanged) == "function" then Bridge.itemsChanged() end
        pcall(BridgeGunRules.bumpItems)

        local total, loaded, rounds = countMags(body, MAG_TYPE)
        local loose = countLoose(body, AMMO_TYPE)
        state.before = { mags = total, loaded = loaded, magRounds = rounds, loose = loose }
        logLine(string.format("STAGE gun=%s gun_id=%s mags=%d loaded_mags=%d loose=%d ammo=%s",
            GUN_TYPE, tostring(state.gunId), total, loaded, loose, AMMO_TYPE))
        logLine("AMMO_PROBE " .. probe)
        if loaded < LOADED_MAGS or loose < MAG_CAP then
            finish("FAIL", "stage_items_missing")
            return
        end
        setPhase("assign", 0)
    end

    handlers.assign = function()
        local body = Bridge.body
        local gun = nil
        if state.gunId ~= nil then pcall(function() gun = BridgeGunRules.findItemById(body, state.gunId) end) end
        if gun == nil then finish("FAIL", "gun_missing_after_stage") return end
        local res = ""
        pcall(function() res = tostring(Bridge.run("0 gun " .. GUN_TYPE)) end)
        logLine("ASSIGN result=" .. res .. " " .. gunInfoText())
        if BridgeGunfight == nil or BridgeGunfight.assignedId ~= gun:getID() then
            finish("FAIL", "assign_failed")
            return
        end
        local desc = BridgeGunfight.gun
        if type(desc) == "table" then
            logLine(string.format(
                "GUN fullType=%s family=%s magazineType=%s maxAmmo=%d magazineTypes=%d ammoTypeKey=%s ammoFamily=%s dmg=%s-%s hit=%s range=%s",
                tostring(desc.fullType), tostring(desc.reloadFamily), tostring(desc.magazineType),
                tonumber(desc.maxAmmo) or 0, type(desc.magazineTypes) == "table" and #desc.magazineTypes or 0,
                tostring(desc.ammoTypeKey), tostring(desc.ammoFamily),
                tostring(desc.minDamage), tostring(desc.maxDamage), tostring(desc.hitChance), tostring(desc.range)))
        end
        state.reloadStages = {}
        state.sawReload = false
        setPhase("wait_reload", 0)
    end

    handlers.wait_reload = function(now)
        local stage = BridgeGunfight ~= nil and BridgeGunfight.reloadStage or nil
        if stage ~= nil then
            state.sawReload = true
            local seen = state.reloadStages
            if seen[#seen] ~= stage then seen[#seen + 1] = stage end
        end
        local gun = BridgeGunfight ~= nil and BridgeGunfight.gunItem or nil
        local rounds = roundCount(gun)
        if state.sawReload and stage == nil and rounds > 0 then
            logLine(string.format("RELOAD_DONE rounds=%d stages=%s %s",
                rounds, table.concat(state.reloadStages, ","), gunInfoText()))
            setPhase("verify_reload", 0)
            return
        end
        if now - state.waitStart > RELOAD_TIMEOUT_MS then
            logLine(string.format("RELOAD_TIMEOUT saw=%s rounds=%d %s", tostring(state.sawReload), rounds, gunInfoText()))
            finish("FAIL", "reload_timeout")
        end
    end

    handlers.verify_reload = function()
        local body = Bridge.body
        local checks = state.checks
        local gun = nil
        if state.gunId ~= nil then pcall(function() gun = BridgeGunRules.findItemById(body, state.gunId) end) end
        local assigned = BridgeGunfight ~= nil and gun ~= nil and BridgeGunfight.assignedId == gun:getID()
        addCheck(checks, "assigned_primary_gun", assigned == true,
            "assignedId=" .. tostring(BridgeGunfight ~= nil and BridgeGunfight.assignedId or "nil"))
        local hand = nil
        pcall(function() hand = body:getPrimaryHandItem() end)
        addCheck(checks, "gun_in_primary_hand", gun ~= nil and hand == gun,
            "hand=" .. tostring(hand ~= nil and itemFullType(hand) or "none"))
        addCheck(checks, "reload_seen", state.sawReload == true,
            "stages=" .. table.concat(state.reloadStages, ","))
        local rounds = roundCount(gun)
        addCheck(checks, "reload_rounds", rounds == MAG_CAP,
            "rounds=" .. tostring(rounds) .. " expected=" .. tostring(MAG_CAP))
        local clip = false
        if gun ~= nil then pcall(function() clip = gun:isContainsClip() == true end) end
        addCheck(checks, "gun_contains_clip", clip, "containsClip=" .. tostring(clip))
        local magType = nil
        if gun ~= nil then pcall(function() magType = gun:getMagazineType() end) end
        addCheck(checks, "gun_magazine_type", magType == MAG_TYPE, "magazineType=" .. tostring(magType))
        local total, loaded, magRounds = countMags(body, MAG_TYPE)
        local beforeLoaded = tonumber(state.before.loaded) or 0
        addCheck(checks, "loaded_mag_consumed", loaded == beforeLoaded - 1,
            string.format("loaded_before=%d loaded_after=%d mags=%d", beforeLoaded, loaded, total))
        state.afterReload = { mags = total, loaded = loaded, magRounds = magRounds, gunRounds = rounds }
        logLine(string.format("RELOAD_STATS gunRounds=%d mags=%d loadedMags=%d magRounds=%d",
            rounds, total, loaded, magRounds))
        setPhase("stage_magcare", 0)
    end

    handlers.stage_magcare = function()
        local body = Bridge.body
        local mag = addItem(body, MAG_TYPE)
        if mag == nil then finish("FAIL", "mag_add_failed") return end
        BridgeGunRules.setRounds(mag, 0, false)
        state.careMagId = mag:getID()
        if Bridge ~= nil and type(Bridge.itemsChanged) == "function" then Bridge.itemsChanged() end
        local total, loaded, magRounds = countMags(body, MAG_TYPE)
        local loose = countLoose(body, AMMO_TYPE)
        state.beforeCare = { mags = total, loaded = loaded, magRounds = magRounds, loose = loose }
        local res = ""
        pcall(function() res = tostring(Bridge.run("0 guns mags on reload on melee off reserve free use on")) end)
        if BridgeGunfight ~= nil then BridgeGunfight.magCareAt = nil end
        logLine(string.format("STAGE_MAGCARE result=%s empty_mag_id=%s mags=%d loaded=%d loose=%d",
            res, tostring(state.careMagId), total, loaded, loose))
        state.sawMagCare = false
        setPhase("wait_magcare", 0)
    end

    handlers.wait_magcare = function(now)
        local stage = BridgeGunfight ~= nil and BridgeGunfight.magCareStage or nil
        if stage ~= nil then state.sawMagCare = true end
        local body = Bridge.body
        local mag = nil
        if state.careMagId ~= nil then pcall(function() mag = BridgeGunRules.findItemById(body, state.careMagId) end) end
        local rounds = roundCount(mag)
        if state.sawMagCare and stage == nil then
            logLine(string.format("MAGCARE_DONE rounds=%d cap=%d %s", rounds, MAG_CAP, gunInfoText()))
            setPhase("verify", 0)
            return
        end
        if now - state.waitStart > MAGCARE_TIMEOUT_MS then
            logLine(string.format("MAGCARE_TIMEOUT saw=%s rounds=%d %s",
                tostring(state.sawMagCare), rounds, gunInfoText()))
            finish("FAIL", "magcare_timeout")
        end
    end

    handlers.verify = function()
        local body = Bridge.body
        local checks = state.checks
        local mag = nil
        if state.careMagId ~= nil then pcall(function() mag = BridgeGunRules.findItemById(body, state.careMagId) end) end
        local rounds = roundCount(mag)
        addCheck(checks, "mag_care_seen", state.sawMagCare == true, "sawMagCare=" .. tostring(state.sawMagCare))
        addCheck(checks, "mag_care_filled", mag ~= nil and rounds == MAG_CAP,
            "rounds=" .. tostring(rounds) .. " expected=" .. tostring(MAG_CAP))
        local looseAfter = countLoose(body, AMMO_TYPE)
        local looseBefore = tonumber(state.beforeCare.loose) or 0
        addCheck(checks, "mag_care_loose_used", looseBefore - looseAfter == MAG_CAP,
            string.format("loose_before=%d loose_after=%d delta=%d expected=%d",
                looseBefore, looseAfter, looseBefore - looseAfter, MAG_CAP))
        local alive, dead = false, true
        if body ~= nil then
            pcall(function() alive = Bridge.alive() == true end)
            pcall(function() dead = body:isDead() == true end)
        end
        addCheck(checks, "companion_alive", alive and not dead,
            string.format("alive=%s dead=%s", tostring(alive), tostring(dead)))
        local gun = nil
        if state.gunId ~= nil then pcall(function() gun = BridgeGunRules.findItemById(body, state.gunId) end) end
        local assigned = BridgeGunfight ~= nil and gun ~= nil and BridgeGunfight.assignedId == gun:getID()
        addCheck(checks, "gun_still_assigned", assigned == true,
            "assignedId=" .. tostring(BridgeGunfight ~= nil and BridgeGunfight.assignedId or "nil"))
        local total, loaded, magRounds = countMags(body, MAG_TYPE)
        state.afterCare = { mags = total, loaded = loaded, magRounds = magRounds, loose = looseAfter }
        logLine(string.format("FINAL mags=%d loaded=%d magRounds=%d loose=%d", total, loaded, magRounds, looseAfter))
        local failed = false
        for _, c in ipairs(checks) do if not c.pass then failed = true break end end
        if failed then finish("FAIL", "checks_failed") else finish("PASS") end
    end

    onTick = function()
        if finished then return end
        local now = getTimestampMs()
        if now - state.startMs > TOTAL_TIMEOUT_MS then
            logLine(string.format("TIMEOUT phase=%s %s", tostring(state.phase), gunInfoText()))
            finish("FAIL", "timeout_" .. tostring(state.phase))
            return
        end
        if state.waitUntil ~= nil and now < state.waitUntil then return end
        local handler = handlers[state.phase]
        if handler == nil then finish("FAIL", "unknown_phase_" .. tostring(state.phase)) return end
        local ok, err = pcall(handler, now)
        if not ok then
            logLine("PHASE_ERROR phase=" .. tostring(state.phase) .. " err=" .. tostring(err))
            finish("FAIL", "phase_error_" .. tostring(state.phase))
        end
    end

    if Bridge == nil or type(Bridge.setMode) ~= "function" or type(Bridge.spawnZombie) ~= "function"
            or BridgeGunRules == nil or BridgeGunfight == nil then
        logLine("RESULT verdict=FAIL reason=bridge_missing")
        if done ~= nil then done() end
        return
    end
    Events.OnTick.Add(onTick)
end

return BridgeGunTrial
