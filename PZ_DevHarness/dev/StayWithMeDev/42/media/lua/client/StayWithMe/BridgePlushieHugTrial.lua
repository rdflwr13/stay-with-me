BridgePlushieHugTrial = BridgePlushieHugTrial or {}
local Trial = BridgePlushieHugTrial

local TAG = "BRIDGE_PLUSHIE_HUG"
local SPAWN_TIMEOUT_MS = 15000
local TOTAL_TIMEOUT_MS = 90000
local SETTLE_MS = 700
local STEP_MS = 200
local SAMPLE_MS = 2000
local LOOP_END_MS = 5200

local Capture = nil
pcall(function() Capture = require "PZHarness/Capture" end)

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

local function addCheck(checks, name, pass, detail)
    checks[#checks + 1] = { name = name, pass = pass == true, detail = tostring(detail) }
    logLine(string.format("CHECK name=%s pass=%s detail=%s", name, pass and "true" or "false", tostring(detail)))
end

local function typeOf(item)
    local t = "nil"
    if item ~= nil then pcall(function() t = tostring(item:getFullType()) end) end
    return t
end

local function spokeMatches(text)
    local hit = nil
    for i = 1, 3 do
        local line = nil
        pcall(function() line = BridgeSpeech.getSay("HugPlushie" .. tostring(i)) end)
        if line ~= nil and line == text then hit = line end
    end
    return hit
end

local function buildInventoryMenu(item)
    local menu, err = nil, nil
    local ok, ret = pcall(function()
        return ISInventoryPaneContextMenu.createMenu(0, true, { item }, 100, 100, nil)
    end)
    if ok then menu = ret else err = tostring(ret) end
    if menu == nil then return nil, nil, nil, tostring(err or "menu not created") end
    local parentName = "Rin"
    pcall(function()
        if BridgeData ~= nil and BridgeData.DEFAULT_NAME ~= nil then parentName = BridgeData.DEFAULT_NAME end
    end)
    pcall(function()
        if Bridge ~= nil and type(Bridge.companionName) == "function" then parentName = Bridge.companionName() end
    end)
    local rinOpt = nil
    pcall(function() rinOpt = menu:getOptionFromName(parentName) end)
    if rinOpt == nil or rinOpt.subOption == nil then
        local names = {}
        for _, o in ipairs(menu.options or {}) do names[#names + 1] = tostring(o.name) end
        return menu, nil, nil, "no companion option " .. tostring(parentName) .. " names=" .. table.concat(names, "|")
    end
    local sub = nil
    pcall(function() sub = menu:getSubMenu(rinOpt.subOption) end)
    if sub == nil then return menu, rinOpt, nil, "no companion submenu" end
    return menu, rinOpt, sub, nil
end

local function findMenuOption(subMenu, name)
    if subMenu == nil then return nil end
    for _, o in ipairs(subMenu.options or {}) do
        if o.name == name then return o end
    end
    return nil
end

local function menuNames(subMenu)
    local names = {}
    if subMenu ~= nil then
        for _, o in ipairs(subMenu.options or {}) do names[#names + 1] = tostring(o.name) end
    end
    return table.concat(names, "|")
end

local function clickMenuOption(subMenu, option)
    if subMenu == nil or option == nil then return false, "missing menu or option" end
    if option.notAvailable == true or option.isDisabled == true then return false, "option disabled" end
    local idx = nil
    for i, o in ipairs(subMenu.options or {}) do
        if o == option then idx = i break end
    end
    if idx == nil then return false, "option not in submenu" end
    subMenu:setVisible(true)
    subMenu.mouseOver = idx
    local ok, err = pcall(function() subMenu:onMouseUp(0, 0) end)
    if not ok then return false, tostring(err) end
    return true, "clicked idx=" .. tostring(idx) .. " name=" .. tostring(option.name)
end

function Trial.run(done)
    local finished = false
    local onTick = nil
    local state = {
        startMs = getTimestampMs(), waitStart = getTimestampMs(), waitUntil = 0, phase = "prepare",
        checks = {}, spawnCall = nil, px = 0, py = 0, pz = 0,
        item = nil, model = nil, handItem = nil, playRes = "",
        startAt = 0, loopEndAt = 0, sawFinished = false, restartCount = 0, stableTicks = 0,
        cancelRes = "", sampleLogged = false, shotDone = false,
    }

    local function finish()
        if finished then return end
        finished = true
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
            setPhase("stage", SETTLE_MS)
            return
        end
        if now - state.waitStart > SPAWN_TIMEOUT_MS then
            fail("companion did not spawn; call=" .. tostring(state.spawnCall))
        end
    end

    handlers.stage = function()
        local body = Bridge.body
        local player = getSpecificPlayer(0)
        if body == nil or player == nil then fail("no body or player at stage") return end
        local item = nil
        pcall(function() item = player:getInventory():AddItem("Base.ToyBear") end)
        state.item = item
        addCheck(state.checks, "toybear_given", item ~= nil, "item=" .. typeOf(item))
        if item == nil then fail("Base.ToyBear unavailable") return end
        local clip = nil
        pcall(function() clip = BridgeAnim.plushieClip(item) end)
        addCheck(state.checks, "plushie_clip", clip == "HugTeddy", "clip=" .. tostring(clip))
        if clip ~= "HugTeddy" then fail("plushie clip not resolved") return end
        local model, worldModel = nil, nil
        pcall(function() model = item:getStaticModel() end)
        pcall(function() worldModel = item:getWorldStaticModel() end)
        local resolved = model
        if type(resolved) ~= "string" or resolved == "" then resolved = worldModel end
        state.model = resolved
        addCheck(state.checks, "toybear_model", type(resolved) == "string" and resolved ~= "",
            "static=" .. tostring(model) .. " world=" .. tostring(worldModel) .. " resolved=" .. tostring(resolved))
        local hand = nil
        pcall(function()
            hand = body:getInventory():AddItem("Base.Book")
            if hand ~= nil then
                body:setPrimaryHandItem(hand)
                body:setSecondaryHandItem(nil)
                body:resetModelNextFrame()
            end
        end)
        state.handItem = hand
        addCheck(state.checks, "companion_hand_prepared", hand ~= nil and body:getPrimaryHandItem() == hand,
            "hand=" .. typeOf(hand))
        if hand == nil then fail("companion hand item unavailable") return end
        logLine(string.format("STAGE player_x=%.1f item=%s model=%s hand=%s spawn_call=%s",
            state.px, typeOf(item), tostring(resolved), typeOf(hand), tostring(state.spawnCall)))
        setPhase("start_call", STEP_MS)
    end

    handlers.start_call = function()
        local menu, rinOpt, sub, buildErr = buildInventoryMenu(state.item)
        local hugName = getText("IGUI_NotAlone_MenuHugPlushie")
        local opt = findMenuOption(sub, hugName)
        addCheck(state.checks, "inventory_menu_built", menu ~= nil and sub ~= nil,
            "err=" .. tostring(buildErr) .. " companion_option=" .. tostring(rinOpt ~= nil and rinOpt.name or nil)
                .. " submenu_options=" .. menuNames(sub))
        addCheck(state.checks, "inventory_hug_option", opt ~= nil and opt.name == hugName,
            "option=" .. tostring(opt ~= nil and opt.name or nil) .. " expected=" .. tostring(hugName))
        if opt == nil then fail("Hug plushie option missing from Rin inventory submenu") return end
        addCheck(state.checks, "inventory_hug_enabled", opt.notAvailable ~= true and opt.isDisabled ~= true,
            "notAvailable=" .. tostring(opt.notAvailable) .. " isDisabled=" .. tostring(opt.isDisabled)
                .. " onSelect_is_play=" .. tostring(opt.onSelect == BridgeAnim.playPlushie))
        local okClick, clickInfo = clickMenuOption(sub, opt)
        state.playRes = tostring(clickInfo)
        state.startAt = getTimestampMs()
        state.loopEndAt = state.startAt + LOOP_END_MS
        local active = BridgeTask.active == true and BridgeTask.kind == "anim"
        addCheck(state.checks, "inventory_hug_click_started", okClick and active,
            "click=" .. tostring(clickInfo) .. " active=" .. tostring(BridgeTask.active)
                .. " kind=" .. tostring(BridgeTask.kind) .. " solo=" .. tostring(BridgeTask.hugSolo))
        if not (okClick and active) then fail("inventory Hug plushie click did not start hug: " .. tostring(clickInfo)) return end
        setPhase("start_check", STEP_MS)
    end

    handlers.start_check = function()
        local solo = BridgeTask.active == true and BridgeTask.kind == "anim" and BridgeTask.hugSolo == true
        addCheck(state.checks, "solo_hug_armed", solo,
            "active=" .. tostring(BridgeTask.active) .. " kind=" .. tostring(BridgeTask.kind)
                .. " solo=" .. tostring(BridgeTask.hugSolo) .. " item=" .. tostring(BridgeTask.hugPlushieItem == state.item))
        if not solo then fail("solo hug not armed after inventory click") return end
        setPhase("sample", SAMPLE_MS)
    end

    handlers.sample = function()
        local body = Bridge.body
        if body == nil then fail("no body at sample") return end
        local bt, asn = "?", "?"
        pcall(function() bt = tostring(body:getBumpType()) end)
        pcall(function() asn = tostring(body:getActionStateName()) end)
        local sec, secType, ws = nil, "nil", "?"
        pcall(function() sec = body:getSecondaryHandItem() end)
        secType = typeOf(sec)
        if sec ~= nil then pcall(function() ws = tostring(sec:getWeaponSprite()) end) end
        local spoke = nil
        pcall(function() spoke = spokeMatches(Bridge.lastSpokeText) end)
        addCheck(state.checks, "bump_type", bt == "NAHugTeddy", "bump=" .. bt)
        addCheck(state.checks, "action_state", asn == "bumped", "asn=" .. asn)
        addCheck(state.checks, "prop_type", secType == "Bridge.FluidProp", "secondary=" .. secType)
        addCheck(state.checks, "prop_model", ws == state.model and type(state.model) == "string" and state.model ~= "",
            "weapon_sprite=" .. tostring(ws) .. " item_model=" .. tostring(state.model))
        addCheck(state.checks, "start_line", spoke ~= nil,
            "last_spoke=" .. tostring(Bridge.lastSpokeText) .. " matched=" .. tostring(spoke))
        logLine(string.format("SAMPLE ph=%s bump=%s asn=%s secondary=%s weapon_sprite=%s spoke=%s",
            "plushiehug", bt, asn, secType, tostring(ws), tostring(spoke)))
        if Capture ~= nil and not state.shotDone then
            state.shotDone = true
            local mark = (PZHarness ~= nil and PZHarness.run ~= nil and PZHarness.run.mark) or TAG
            local okShot, shotErr = pcall(Capture.screenshot, mark, "plushiehug")
            logLine("SHOT name=plushiehug ok=" .. tostring(okShot) .. " err=" .. tostring(shotErr))
        end
        setPhase("loop_check", 0)
    end

    handlers.loop_check = function(now)
        local body = Bridge.body
        if body == nil then fail("no body at loop_check") return end
        local bt, asn = "?", "?"
        local fin = false
        pcall(function() bt = tostring(body:getBumpType()) end)
        pcall(function() asn = tostring(body:getActionStateName()) end)
        pcall(function() fin = body:getVariableBoolean("BumpAnimFinished") == true end)
        if fin then state.sawFinished = true end
        if state.sawFinished and not fin and asn == "bumped" and bt == "NAHugTeddy" then
            state.sawFinished = false
            state.restartCount = state.restartCount + 1
        end
        if bt == "NAHugTeddy" and asn == "bumped" then
            state.stableTicks = state.stableTicks + 1
        else
            state.stableTicks = 0
        end
        if now < state.loopEndAt then return end
        local loopPass = bt == "NAHugTeddy" and asn == "bumped"
            and (state.restartCount >= 1 or state.stableTicks >= 120)
        addCheck(state.checks, "loop_cycle", loopPass,
            string.format("elapsed_ms=%d bump=%s asn=%s restarts=%d stable_ticks=%d",
                now - state.startAt, bt, asn, state.restartCount, state.stableTicks))
        setPhase("cancel_call", 0)
    end

    handlers.cancel_call = function()
        local active = BridgeTask.active == true and BridgeTask.kind == "anim" and BridgeTask.hugSolo == true
        addCheck(state.checks, "solo_active_before_cancel", active,
            "active=" .. tostring(BridgeTask.active) .. " kind=" .. tostring(BridgeTask.kind)
                .. " solo=" .. tostring(BridgeTask.hugSolo))
        if not active then fail("solo hug not active before inventory stop click") return end
        local menu, rinOpt, sub, buildErr = buildInventoryMenu(state.item)
        local stopName = getText("IGUI_NotAlone_MenuStopHugPlushie")
        local opt = findMenuOption(sub, stopName)
        addCheck(state.checks, "inventory_stop_option", opt ~= nil and opt.name == stopName,
            "err=" .. tostring(buildErr) .. " option=" .. tostring(opt ~= nil and opt.name or nil)
                .. " expected=" .. tostring(stopName) .. " submenu_options=" .. menuNames(sub))
        if opt == nil then fail("Stop hugging option missing from Rin inventory submenu") return end
        addCheck(state.checks, "inventory_stop_enabled", opt.notAvailable ~= true and opt.isDisabled ~= true,
            "notAvailable=" .. tostring(opt.notAvailable) .. " isDisabled=" .. tostring(opt.isDisabled)
                .. " onSelect_is_stop=" .. tostring(opt.onSelect == BridgeAnim.stopPlushie))
        local okClick, clickInfo = clickMenuOption(sub, opt)
        state.cancelRes = tostring(clickInfo)
        logLine("CANCEL inventory_click=" .. state.cancelRes)
        setPhase("cancel_check", STEP_MS)
    end

    handlers.cancel_check = function()
        local body = Bridge.body
        if body == nil then fail("no body at cancel_check") return end
        local active = BridgeTask.active == true
        addCheck(state.checks, "task_inactive", not active,
            "active=" .. tostring(BridgeTask.active) .. " cancel=" .. tostring(state.cancelRes))
        local sec, secType = nil, "nil"
        pcall(function() sec = body:getSecondaryHandItem() end)
        secType = typeOf(sec)
        addCheck(state.checks, "prop_removed", sec == nil or secType ~= "Bridge.FluidProp",
            "secondary=" .. secType)
        local main = nil
        pcall(function() main = body:getPrimaryHandItem() end)
        addCheck(state.checks, "hands_restored", main == state.handItem and typeOf(main) == typeOf(state.handItem) and main ~= nil,
            "primary=" .. typeOf(main) .. " expected=" .. typeOf(state.handItem))
        local bt = "?"
        pcall(function() bt = tostring(body:getBumpType()) end)
        addCheck(state.checks, "bump_cleared", bt ~= "NAHugTeddy", "bump=" .. bt)
        addCheck(state.checks, "hug_fields_cleared", BridgeTask.hugSolo == nil and BridgeTask.hugPlushieItem == nil
            and BridgeTask.hugVariant == nil,
            "solo=" .. tostring(BridgeTask.hugSolo) .. " item=" .. tostring(BridgeTask.hugPlushieItem)
                .. " variant=" .. tostring(BridgeTask.hugVariant))
        setPhase("line_check", STEP_MS)
    end

    handlers.line_check = function()
        local female, male, after = nil, nil, nil
        local prev = Bridge.store.gender
        pcall(function() female = BridgeSpeech.getSay("HugPlushie1") end)
        Bridge.store.gender = "male"
        pcall(function() male = BridgeSpeech.getSay("HugPlushie1") end)
        Bridge.store.gender = prev
        pcall(function() after = BridgeSpeech.getSay("HugPlushie1") end)
        local differ = type(female) == "string" and type(male) == "string" and female ~= ""
            and male ~= "" and female ~= male
        addCheck(state.checks, "lines_male_female_differ", differ,
            "female=" .. tostring(female) .. " male=" .. tostring(male))
        addCheck(state.checks, "lines_gender_restored", after == female,
            "restored=" .. tostring(after) .. " expected=" .. tostring(female))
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

    if Bridge == nil or BridgeTask == nil or BridgeAnim == nil or BridgeInventory == nil then
        logLine("RESULT verdict=SKIP reason=bridge_modules_not_loaded")
        if done ~= nil then done() end
        return
    end
    if Bridge.store == nil then
        logLine("RESULT verdict=SKIP reason=no_store")
        if done ~= nil then done() end
        return
    end
    local plushOk = hasMod("HugThePlushie") and type(HugThePlushie_PlushieHugAnims) == "table"
        and type(HugThePlushie_PlushieHugAnims.get) == "function"
        and type(PLUSHIE_HUG_ANIMATIONS) == "table"
        and type(BridgeAnim.plushieClip) == "function"
    if not plushOk then
        logLine("RESULT verdict=SKIP reason=plushie_mod_not_loaded")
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
    pcall(function() Bridge.setMode("follow") end)
    logLine(string.format("STAGE player=%.1f,%.1f,%.0f plushie_mod=active", state.px, state.py, state.pz))
    state.startMs = getTimestampMs()
    state.waitStart = state.startMs
    Events.OnTick.Add(onTick)
end

return BridgePlushieHugTrial
