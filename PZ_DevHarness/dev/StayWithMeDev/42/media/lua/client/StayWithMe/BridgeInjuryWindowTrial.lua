BridgeInjuryWindowTrial = BridgeInjuryWindowTrial or {}
local Trial = BridgeInjuryWindowTrial

local TAG = "BRIDGE_INJURY_WINDOW"
local PLAYER = { x = 10817, y = 10148, z = 0 }
local BRIDGE = { x = 10818.5, y = 10148.5, z = 0 }
local FAR = { x = 10814, y = 10148, z = 0 }
local SPAWN_TIMEOUT_MS = 15000
local TOTAL_TIMEOUT_MS = 240000
local ACTION_START_TIMEOUT_MS = 5000
local ACTION_DONE_TIMEOUT_MS = 30000
local SELFTREAT_TIMEOUT_MS = 90000

local FIXTURE_TYPES = {
    ["Base.Bandage"] = true, ["Base.AlcoholWipes"] = true, ["Base.Tweezers"] = true,
    ["Base.Needle"] = true, ["Base.Thread"] = true,
}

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

local function companionBody()
    if Bridge == nil or type(Bridge.alive) ~= "function" then return nil end
    local alive = false
    pcall(function() alive = Bridge.alive() == true end)
    if not alive then return nil end
    return Bridge.body
end

local function pinBody(body)
    if body == nil then return end
    pcall(function()
        body:setX(BRIDGE.x)
        body:setY(BRIDGE.y)
        body:setZ(PLAYER.z)
        body:setLastX(BRIDGE.x)
        body:setLastY(BRIDGE.y)
        body:setLastZ(PLAYER.z)
    end)
end

local function keepStage(state)
    local body = state.body
    if body == nil then return end
    local moved = false
    pcall(function()
        moved = math.abs(body:getX() - BRIDGE.x) > 0.05 or math.abs(body:getY() - BRIDGE.y) > 0.05
    end)
    if moved then pinBody(body) end
end

local function clearFixtureItems(body)
    if body == nil then return end
    pcall(function()
        local inv = body:getInventory()
        local items = inv:getItems()
        for i = items:size() - 1, 0, -1 do
            local it = items:get(i)
            local ft = nil
            pcall(function() ft = it:getFullType() end)
            if ft ~= nil and FIXTURE_TYPES[ft] then inv:Remove(it) end
        end
    end)
end

local function addFixtureItem(body, fullType)
    pcall(function() body:getInventory():AddItem(fullType) end)
end

local function countItem(body, fullType)
    local n = 0
    if body == nil then return 0 end
    pcall(function()
        local items = body:getInventory():getItems()
        for i = 0, items:size() - 1 do
            local it = items:get(i)
            local ft = nil
            pcall(function() ft = it:getFullType() end)
            if ft == fullType then n = n + 1 end
        end
    end)
    return n
end

local function worldObjects(body)
    local out = {}
    local function addSquare(sq)
        if sq == nil then return end
        local objs = nil
        pcall(function() objs = sq:getObjects() end)
        if objs ~= nil then
            for i = 0, objs:size() - 1 do
                local o = objs:get(i)
                if o ~= nil then out[#out + 1] = o end
            end
        end
        local floor = nil
        pcall(function() floor = sq:getFloor() end)
        if floor ~= nil then out[#out + 1] = floor end
    end
    local bodySq = nil
    if body ~= nil then pcall(function() bodySq = body:getCurrentSquare() or body:getSquare() end) end
    addSquare(bodySq)
    local p = getSpecificPlayer(0)
    local playerSq = nil
    if p ~= nil then pcall(function() playerSq = p:getCurrentSquare() or p:getSquare() end) end
    if playerSq ~= nil and playerSq ~= bodySq then addSquare(playerSq) end
    return out
end

local function menuNames(menu)
    local names = {}
    if menu ~= nil then
        for _, o in ipairs(menu.options or {}) do names[#names + 1] = tostring(o.name) end
    end
    return table.concat(names, "|")
end

local function findOptionByPrefix(menu, prefix)
    if menu == nil or prefix == nil then return nil, nil end
    for i, o in ipairs(menu.options or {}) do
        local name = tostring(o.name or "")
        if string.sub(name, 1, #prefix) == prefix then return o, i end
    end
    return nil, nil
end

local function clickMenuOption(menu, option, index)
    if menu == nil or option == nil then return false, "missing menu or option" end
    if option.notAvailable == true or option.isDisabled == true then return false, "option disabled" end
    local idx = index
    if idx == nil then
        for i, o in ipairs(menu.options or {}) do
            if o == option then idx = i break end
        end
    end
    if idx == nil then return false, "option not in menu" end
    menu:setVisible(true)
    menu.mouseOver = idx
    local ok, err = pcall(function() menu:onMouseUp(0, 0) end)
    if not ok then return false, tostring(err) end
    return true, "clicked idx=" .. tostring(idx) .. " name=" .. tostring(option.name)
end

local function snapshotRowsSig(rows)
    local out = {}
    for _, row in ipairs(rows or {}) do
        local keys = {}
        for _, ln in ipairs(row.lines or {}) do keys[#keys + 1] = tostring(ln.key) end
        out[#out + 1] = tostring(row.partIndex) .. ":" .. tostring(row.key) .. ":" .. table.concat(keys, "+")
    end
    return table.concat(out, "|")
end

local function findRow(rows, key)
    for _, row in ipairs(rows or {}) do
        if row.key == key then return row end
    end
    return nil
end

local function rowHasLine(row, key)
    if row == nil then return false end
    for _, ln in ipairs(row.lines or {}) do
        if ln.key == key then return true end
    end
    return false
end

local function windowVisible(win)
    if win == nil then return false end
    local vis = false
    pcall(function() vis = win:getIsVisible() == true end)
    return vis
end

local function windowTitleText(win)
    local t = nil
    if win ~= nil then
        pcall(function() t = win.title end)
        if t == nil then pcall(function() t = win.getTitle and win:getTitle() end) end
    end
    return t ~= nil and tostring(t) or ""
end

local function reportResult(finish, state)
    local failed = 0
    for _, c in ipairs(state.checks) do if not c.pass then failed = failed + 1 end end
    finish(failed == 0 and "PASS" or "FAIL", failed > 0 and "checks_failed" or nil)
end

local tickRun

function Trial.run(done)
    local finished = false
    local onTick = nil
    local state = {
        startMs = getTimestampMs(), waitStart = getTimestampMs(), waitUntil = 0, ticks = 0,
        phase = "setup", checks = {}, sub = nil, subUntil = 0, phaseMark = 0,
    }
    local function finish(verdict, reason)
        if finished then return end
        finished = true
        if onTick ~= nil then Events.OnTick.Remove(onTick) end
        -- cleanup
        SWMZombieTargetTest = nil
        pcall(function() if Bridge ~= nil and type(Bridge.setOption) == "function" then
            Bridge.setOption("autoHeal", state.prevAutoHeal == true)
        end end)
        pcall(function() if BridgeUIScale ~= nil and state.prevScaleReq ~= nil then
            BridgeUIScale.set(state.prevScaleReq)
        end end)
        pcall(function() if state.prevSpeed ~= nil and UIManager ~= nil then
            UIManager.getSpeedControls():SetCurrentGameSpeed(state.prevSpeed)
        end end)
        pcall(function() if BridgeHeal ~= nil and type(BridgeHeal.selfStop) == "function" then
            BridgeHeal.selfStop("harness cleanup")
        end end)
        pcall(function() if BridgeHeal ~= nil then BridgeHeal.playerTreatActive = false end end)
        pcall(function() if BridgeHealth ~= nil and type(BridgeHealth.close) == "function" then BridgeHealth.close() end end)
        pcall(function() if state.context ~= nil then state.context:closeAll() end end)
        pcall(function()
            if CompanionInjury ~= nil and type(CompanionInjury.testInjure) == "function" then
                CompanionInjury.testInjure("ForeArm_L", "CLEAN")
                CompanionInjury.testInjure("Head", "CLEAN")
                CompanionInjury.testInjure("UpperLeg_R", "CLEAN")
            end
        end)
        pcall(function()
            if Bridge ~= nil and Bridge.body ~= nil then
                local bd = Bridge.body:getBodyDamage()
                if bd ~= nil then bd:RestoreToFullHealth() end
                Bridge.body:setBumpType("")
            end
        end)
        pcall(function() clearFixtureItems(getSpecificPlayer(0)) end)
        pcall(function() if Bridge ~= nil and Bridge.body ~= nil then clearFixtureItems(Bridge.body) end end)
        local passed, failed, failedNames = 0, 0, {}
        for _, c in ipairs(state.checks) do
            if c.pass then passed = passed + 1 else failed = failed + 1 failedNames[#failedNames + 1] = c.name end
        end
        local tail = ""
        if reason ~= nil then tail = tail .. " reason=" .. tostring(reason) end
        if #failedNames > 0 then tail = tail .. " failed=" .. table.concat(failedNames, ",") end
        logLine(string.format("RESULT verdict=%s checks=%d passed=%d failed=%d phase=%s elapsed_ms=%d%s",
            verdict, #state.checks, passed, failed, tostring(state.phase),
            getTimestampMs() - state.startMs, tail))
        if done ~= nil then done() end
    end
    local function setPhase(name, waitMs)
        local now = getTimestampMs()
        state.phase = name
        state.waitStart = now
        state.waitUntil = now + (waitMs or 0)
        state.phaseMark = now
    end
    local api = {
        finish = finish, state = state, setPhase = setPhase, log = logLine,
        addCheck = function(name, pass, detail) addCheck(state.checks, name, pass, detail) end,
    }
    local handlers = {}
    handlers.setup = function()
        if rawget(_G, "CompanionInjury") == nil then
            local pkg = rawget(_G, "swmzombietarget")
            if type(pkg) == "table" and type(pkg.CompanionInjury) == "table" then
                CompanionInjury = pkg.CompanionInjury
            end
        end
        if Bridge == nil or BridgeHeal == nil then
            logLine(string.format("SETUP_FAIL bridge=%s bridgeHeal=%s companionInjury=%s",
                tostring(type(Bridge)), tostring(type(BridgeHeal)), tostring(type(CompanionInjury))))
            finish("FAIL", "plugin_or_bridge_missing")
            return
        end
        if BridgeHealth == nil then pcall(function() require "ui/BridgeHealth" end) end
        if BridgeHealth == nil then finish("FAIL", "bridgehealth_missing") return end
        local p = getSpecificPlayer(0)
        if p == nil then finish("FAIL", "no_player") return end
        protectPlayer(p)
        pcall(function() PZHarness.Fixtures.teleportToMiddle(p, PLAYER.x, PLAYER.y, PLAYER.z) end)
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
        state.prevAutoHeal = BridgeData.optionOf(Bridge.store, "autoHeal")
        pcall(function() Bridge.setOption("autoHeal", false) end)
        if BridgeUIScale ~= nil then
            state.prevScaleReq = BridgeUIScale.requested()
        end
        pcall(function() state.prevSpeed = UIManager.getSpeedControls():getCurrentGameSpeed() end)
        pcall(function() UIManager.getSpeedControls():SetCurrentGameSpeed(1) end)
        pcall(function() Bridge.setMode("follow") end)
        local okCall, callRes = pcall(function() return Bridge.spawnZombie(10818, 10148, 0) end)
        logLine(string.format("STAGE setup mode=injurywindow pinned_player=%d,%d pinned_companion=%.2f,%.2f spawn=%s",
            PLAYER.x, PLAYER.y, BRIDGE.x, BRIDGE.y, okCall and tostring(callRes) or ("error " .. tostring(callRes))))
        setPhase("wait_body", 100)
    end
    handlers.wait_body = function(now)
        local body = companionBody()
        local square = nil
        if body ~= nil then pcall(function() square = body:getCurrentSquare() end) end
        if body ~= nil and square ~= nil then
            setPhase("settle", 750)
            return
        end
        if now - state.waitStart > SPAWN_TIMEOUT_MS then finish("FAIL", "companion_missing") end
    end
    handlers.settle = function()
        setPhase("stage", 0)
    end
    handlers.stage = function()
        local body = companionBody()
        if body == nil then finish("FAIL", "no_body") return end
        pinBody(body)
        state.body = body
        local bd = nil
        pcall(function() bd = body:getBodyDamage() end)
        local pluginOk = type(CompanionInjury) == "table" and type(BridgeHeal.companionInjuryOn) == "function"
            and BridgeHeal.companionInjuryOn() == true and bd ~= nil
        api.addCheck("plugin_present", pluginOk,
            string.format("companionInjury=%s injuryOn=%s bodyDamage=%s", tostring(type(CompanionInjury)),
                tostring(BridgeHeal.companionInjuryOn ~= nil and BridgeHeal.companionInjuryOn()), tostring(bd ~= nil)))
        setPhase("run", 0)
    end
    handlers.run = function(now)
        return tickRun(state, now, api)
    end
    onTick = function()
        if finished then return end
        state.ticks = state.ticks + 1
        local now = getTimestampMs()
        if now - state.startMs > TOTAL_TIMEOUT_MS then
            finish("FAIL", "timeout_" .. tostring(state.phase))
            return
        end
        if state.waitUntil ~= nil and now < state.waitUntil then return end
        local handler = handlers[state.phase]
        if handler == nil then finish("FAIL", "unknown_phase_" .. tostring(state.phase)) return end
        local ok, err = pcall(handler, now)
        if not ok then finish("FAIL", "phase_error_" .. tostring(state.phase) .. "_" .. tostring(err)) end
    end
    Events.OnTick.Add(onTick)
end

local function subWait(state, ticks)
    state.subUntil = state.ticks + (ticks or 0)
end

local function advance(state, sub)
    state.sub = sub
    state.phaseMark = getTimestampMs()
end

tickRun = function(state, now, api)
    keepStage(state)
    local sub = state.sub
    if sub == nil then
        sub = "menu"
        state.sub = sub
    end
    if state.subUntil ~= nil and state.ticks < state.subUntil then return end

    if sub == "menu" then
        local objs = worldObjects(state.body)
        local ctx = nil
        local ok, ret = pcall(function()
            return ISWorldObjectContextMenu.createMenu(0, objs, getPlayerScreenLeft(0) + 120, getPlayerScreenTop(0) + 120)
        end)
        if ok and type(ret) == "table" then ctx = ret end
        if ctx == nil and ok and ret ~= true and state.menuTries == nil then state.menuTries = 0 end
        if ctx == nil and state.menuTries ~= nil and state.menuTries < 10 then
            state.menuTries = state.menuTries + 1
            subWait(state, 2)
            return
        end
        state.context = ctx
        local compName = ""
        pcall(function() compName = Bridge.companionName() end)
        local compOpt, sub, menuOk = nil, nil, false
        if ctx ~= nil then
            pcall(function() compOpt = ctx:getOptionFromName(compName) end)
            if compOpt ~= nil and compOpt.subOption ~= nil then
                pcall(function() sub = ctx:getSubMenu(compOpt.subOption) end)
            end
            menuOk = compOpt ~= nil and sub ~= nil
        end
        api.addCheck("world_menu_companion_option", ctx ~= nil and menuOk,
            string.format("menu=%s companion=%s submenu=%s names=%s", tostring(ctx ~= nil), tostring(compOpt ~= nil),
                tostring(sub ~= nil), ctx ~= nil and menuNames(ctx) or "nil"))
        local opt, idx = nil, nil
        local want = getText("IGUI_NotAlone_CheckHealth")
        if sub ~= nil then opt, idx = findOptionByPrefix(sub, want) end
        local optOk = opt ~= nil and opt.notAvailable ~= true and opt.isDisabled ~= true
        api.addCheck("menu_check_health_option", optOk,
            string.format("option=%s notAvailable=%s isDisabled=%s submenu=%s", tostring(opt ~= nil),
                tostring(opt ~= nil and opt.notAvailable), tostring(opt ~= nil and opt.isDisabled),
                sub ~= nil and menuNames(sub) or "nil"))
        local clickOk, clickInfo = false, "no option"
        if optOk then clickOk, clickInfo = clickMenuOption(sub, opt, idx) end
        if clickOk then
            api.log("CLICK check_health " .. tostring(clickInfo))
        end
        if ctx ~= nil then pcall(function() ctx:closeAll() end) end
        local win = BridgeHealth.window
        local vis = false
        if win ~= nil then pcall(function() vis = win:getIsVisible() == true end) end
        local expectTitle = getText("IGUI_health_playerHealth", compName)
        local title = windowTitleText(win)
        local openOk = clickOk and win ~= nil and vis and title == expectTitle
        api.addCheck("menu_click_opens_window", openOk,
            string.format("click=%s window=%s visible=%s title=%s expected=%s", tostring(clickOk), tostring(win ~= nil),
                tostring(vis), title, expectTitle))
        state.window = win
        state.panel = BridgeHealth.panel
        subWait(state, 2)
        advance(state, "single")
        return
    end

    if sub == "single" then
        local w1 = BridgeHealth.window
        pcall(function() BridgeHealth.open() end)
        local w2 = BridgeHealth.window
        local vis2 = windowVisible(w2)
        local w1Hidden = w1 ~= nil and w1 ~= w2 and not windowVisible(w1)
        local singleOk = w1 ~= nil and w2 ~= nil and w2 ~= w1 and vis2 and w1Hidden and BridgeHealth.panel == w2.panel
        api.addCheck("window_single_instance", singleOk,
            string.format("replaced=%s same=%s visible=%s oldHidden=%s panelBound=%s", tostring(w2 ~= nil),
                tostring(w2 ~= nil and w2 ~= w1), tostring(vis2), tostring(w1Hidden),
                tostring(w2 ~= nil and BridgeHealth.panel == w2.panel)))
        state.window = BridgeHealth.window
        state.panel = BridgeHealth.panel
        pcall(function() state.body:getBodyDamage():RestoreToFullHealth() end)
        subWait(state, 20)
        advance(state, "clean")
        return
    end

    if sub == "clean" then
        local snap = BridgeHealth.snapshot()
        local panelRows = BridgeHealth.panel ~= nil and BridgeHealth.panel.rows or nil
        local ok = snap.clean == true and #snap.rows == 0 and snap.statusKey == "IGUI_health_ok"
            and panelRows ~= nil and #panelRows == 0
        api.addCheck("clean_view", ok,
            string.format("clean=%s rows=%d status=%s panel_rows=%s", tostring(snap.clean), #snap.rows,
                tostring(snap.statusKey), panelRows ~= nil and tostring(#panelRows) or "nil"))
        SWMZombieTargetTest = { defendChance = 0 }
        local r1ok, r1 = pcall(function() return CompanionInjury.testInjure("ForeArm_L", "SCRATCH") end)
        local r2ok, r2 = pcall(function() return CompanionInjury.testInjure("Head", "BITE") end)
        local s1 = r1ok and tostring(r1) or ("error " .. tostring(r1))
        local s2 = r2ok and tostring(r2) or ("error " .. tostring(r2))
        state.fixtureOk = string.find(s1, "ok", 1, true) == 1 and string.find(s2, "ok", 1, true) == 1
        state.fixtureDetail = "scratch=" .. s1 .. " bite=" .. s2
        subWait(state, 20)
        advance(state, "wounds")
        return
    end

    if sub == "wounds" then
        api.addCheck("fixture_injected", state.fixtureOk == true, tostring(state.fixtureDetail))
        local snap = BridgeHealth.snapshot()
        local rowCount = #snap.rows
        local r1, r2 = snap.rows[1], snap.rows[2]
        local orderOk = rowCount == 2 and r1 ~= nil and r1.partIndex == 2 and r1.key == "ForeArm_L"
            and r2 ~= nil and r2.partIndex == 8 and r2.key == "Head"
        local linesOk = rowHasLine(r1, "IGUI_health_Scratched")
            and rowHasLine(r2, "IGUI_health_Bitten") and rowHasLine(r2, "IGUI_health_Bleeding")
        local statusOk = snap.statusKey == "IGUI_health_Wounded"
        api.addCheck("wound_rows", orderOk and linesOk and statusOk,
            string.format("rows=%d order=%s->%s linesForeArm=%s linesHead=%s status=%s",
                rowCount, tostring(r1 ~= nil and r1.key), tostring(r2 ~= nil and r2.key),
                tostring(rowHasLine(r1, "IGUI_health_Scratched")),
                tostring(rowHasLine(r2, "IGUI_health_Bitten") and rowHasLine(r2, "IGUI_health_Bleeding")),
                tostring(snap.statusKey)))
        state.snapWounds = snap
        if BridgeHealth.panel ~= nil then BridgeHealth.panel.dirty = true end
        subWait(state, 20)
        advance(state, "wounds_view")
        return
    end

    if sub == "wounds_view" then
        local snap = BridgeHealth.snapshot()
        local panelRows = BridgeHealth.panel ~= nil and BridgeHealth.panel.rows or {}
        local sigSnap = snapshotRowsSig(snap.rows)
        local sigPanel = snapshotRowsSig(panelRows)
        api.addCheck("panel_rows_match", sigSnap == sigPanel and #panelRows == 2,
            string.format("snap=%d panel=%d sig_snap=%s sig_panel=%s", #snap.rows, #panelRows, sigSnap, sigPanel))
        local ts = BridgeHealth.textureStatus or {}
        local panel = BridgeHealth.panel
        local bs = panel ~= nil and panel.baseSprite or nil
        local ov = panel ~= nil and panel.overlays or {}
        local ov0 = ov[1]
        api.addCheck("texture_base", ts.base == true,
            string.format("base=%s overlay=%d missing=%d base_sprite=%s overlay0=%s",
                tostring(ts.base), tonumber(ts.overlays) or 0,
                type(ts.missing) == "table" and #ts.missing or 0,
                bs ~= nil and string.format("%dx%d@%d,%d", bs.w, bs.h, bs.ox, bs.oy) or "nil",
                ov0 ~= nil and string.format("%dx%d@%d,%d", ov0.w, ov0.h, ov0.ox, ov0.oy) or "nil"))
        -- range block: move player far
        local p = getSpecificPlayer(0)
        if p ~= nil then pcall(function() PZHarness.Fixtures.teleportToMiddle(p, FAR.x, FAR.y, FAR.z) end) end
        subWait(state, 2)
        advance(state, "range_far")
        return
    end

    if sub == "range_far" then
        local snap = BridgeHealth.snapshot()
        local menu = nil
        pcall(function() menu = BridgeHealth.buildPartMenu(2, 200, 200) end)
        local farOk = snap.inRange == false and snap.blocked == true and menu == nil
        api.addCheck("range_block_far", farOk,
            string.format("inRange=%s blocked=%s menu=%s", tostring(snap.inRange), tostring(snap.blocked),
                tostring(menu ~= nil)))
        local p = getSpecificPlayer(0)
        if p ~= nil then pcall(function() PZHarness.Fixtures.teleportToMiddle(p, PLAYER.x, PLAYER.y, PLAYER.z) end) end
        pinBody(state.body)
        subWait(state, 20)
        advance(state, "range_back")
        return
    end

    if sub == "range_back" then
        local snap = BridgeHealth.snapshot()
        if BridgeHealth.panel ~= nil then BridgeHealth.panel.dirty = true end
        local backOk = snap.inRange == true and snap.blocked == false and #snap.rows == 2
        api.addCheck("range_block", backOk,
            string.format("inRange=%s blocked=%s rows=%d panel_dirty=true", tostring(snap.inRange),
                tostring(snap.blocked), #snap.rows))
        -- player treatment setup
        local p = getSpecificPlayer(0)
        clearFixtureItems(p)
        addFixtureItem(p, "Base.Bandage")
        addFixtureItem(p, "Base.AlcoholWipes")
        pcall(function() if Bridge.itemsChanged ~= nil then Bridge.itemsChanged() end end)
        state.bandageBefore = countItem(p, "Base.Bandage")
        state.xpBefore = 0
        pcall(function() state.xpBefore = p:getXp():getXP(Perks.Doctor) end)
        local ctx = nil
        pcall(function() ctx = BridgeHealth.buildPartMenu(2, 200, 200) end)
        state.context = ctx
        local disinfectPrefix = getText("ContextMenu_Disinfect")
        local bandagePrefix = getText("ContextMenu_Bandage")
        local disOpt, disIdx = findOptionByPrefix(ctx, disinfectPrefix)
        local banOpt, banIdx = findOptionByPrefix(ctx, bandagePrefix)
        local disOk = disOpt ~= nil and tostring(disOpt.name):find("Alcohol Wipes", 1, true) ~= nil
            and disOpt.notAvailable ~= true and disOpt.isDisabled ~= true
        local banOk = banOpt ~= nil and banOpt.notAvailable ~= true and banOpt.isDisabled ~= true
        api.addCheck("player_menu_options", ctx ~= nil and disOk and banOk,
            string.format("ctx=%s disinfect=%s(%s) bandage=%s(%s) names=%s", tostring(ctx ~= nil),
                tostring(disOpt ~= nil), disOpt ~= nil and tostring(disOpt.name) or "nil",
                tostring(banOpt ~= nil), banOpt ~= nil and tostring(banOpt.name) or "nil",
                ctx ~= nil and menuNames(ctx) or "nil"))
        state.xpStart = 0
        state.sub = "ptreat_click_pending"
        state.banOpt, state.banIdx = banOpt, banIdx
        state.phaseMark = now
        subWait(state, 1)
        return
    end

    if sub == "ptreat_click_pending" then
        local ctx = state.context
        local okClick, info = false, "no bandage option"
        if state.banOpt ~= nil then okClick, info = clickMenuOption(ctx, state.banOpt, state.banIdx) end
        state.clickInfo = tostring(info)
        if not okClick then
            api.addCheck("player_treat_starts", false, "click failed: " .. tostring(info))
            reportResult(api.finish, state)
            return
        end
        state.ptreatStarted = false
        advance(state, "ptreat_start")
        return
    end

    if sub == "ptreat_start" then
        local active = BridgeHeal.playerTreatActive == true
        local selfActive = BridgeHeal.self ~= nil and BridgeHeal.self.active == true
        if active then
            local actionOk = BridgeHealth.isTreating()
            local ok = active and not selfActive and actionOk
            api.addCheck("player_treat_starts", ok,
                string.format("playerTreatActive=%s selfActive=%s isTreating=%s click=%s",
                    tostring(active), tostring(selfActive), tostring(BridgeHealth.isTreating()),
                    tostring(state.clickInfo)))
            advance(state, "ptreat_done")
            return
        end
        if now - state.phaseMark > ACTION_START_TIMEOUT_MS then
            api.addCheck("player_treat_starts", false,
                string.format("timeout waiting for player action click=%s", tostring(state.clickInfo)))
            reportResult(api.finish, state)
        end
        return
    end

    if sub == "ptreat_done" then
        local active = BridgeHeal.playerTreatActive == true
        if active then
            if now - state.phaseMark > ACTION_DONE_TIMEOUT_MS then
                api.addCheck("player_treat_applied", false, "timeout waiting for player action to finish")
                reportResult(api.finish, state)
            end
            return
        end
        state.ptreatDoneTick = state.ticks
        subWait(state, 20)
        advance(state, "ptreat_verify")
        return
    end

    if sub == "ptreat_verify" then
        local p = getSpecificPlayer(0)
        local bandaged = false
        local wounds = BridgeHeal.scan(state.body) or {}
        for _, w in ipairs(wounds) do
            if w.key == "ForeArm_L" and w.bandaged == true then bandaged = true end
        end
        local bandAfter = countItem(p, "Base.Bandage")
        local xpAfter = 0
        pcall(function() xpAfter = p:getXp():getXP(Perks.Doctor) end)
        local snap = BridgeHealth.snapshot()
        local row = findRow(snap.rows, "ForeArm_L")
        local lineOk = rowHasLine(row, "IGUI_health_Bandaged")
        local countOk = state.bandageBefore ~= nil and bandAfter == state.bandageBefore - 1
        local xpOk = xpAfter > (state.xpBefore or 0)
        api.addCheck("player_treat_applied", bandaged and countOk and lineOk,
            string.format("bandaged=%s bandageCount=%s->%s xp=%.3f->%.3f lineBandaged=%s rows=%d",
                tostring(bandaged), tostring(state.bandageBefore), tostring(bandAfter),
                tonumber(state.xpBefore) or 0, tonumber(xpAfter) or 0, tostring(lineOk), #snap.rows))
        api.addCheck("player_treat_xp", xpOk,
            string.format("xp=%.3f->%.3f expected_increase=true", tonumber(state.xpBefore) or 0, tonumber(xpAfter) or 0))
        -- self auto blocked during player treat
        pcall(function() Bridge.setOption("autoHeal", true) end)
        if BridgeHeal.self ~= nil then BridgeHeal.self.quietSince = (Bridge.time or 0) - 1000 end
        addFixtureItem(p, "Base.Bandage")
        pcall(function() if Bridge.itemsChanged ~= nil then Bridge.itemsChanged() end end)
        local ctx = nil
        pcall(function() ctx = BridgeHealth.buildPartMenu(8, 200, 200) end)
        state.context = ctx
        local banPrefix = getText("ContextMenu_Bandage")
        local banOpt, banIdx = findOptionByPrefix(ctx, banPrefix)
        local okClick, info = false, "no bandage option for Head"
        if banOpt ~= nil then okClick, info = clickMenuOption(ctx, banOpt, banIdx) end
        state.autoClickInfo = tostring(info)
        state.autoClickOk = okClick
        state.selfStarted = false
        advance(state, "self_auto_start")
        return
    end

    if sub == "self_auto_start" then
        if BridgeHeal.self ~= nil and BridgeHeal.self.active == true then state.selfStarted = true end
        local active = BridgeHeal.playerTreatActive == true
        if not active then
            if not state.autoClickOk then
                api.addCheck("self_auto_blocked_during_player_treat", false,
                    "head click failed: " .. tostring(state.autoClickInfo))
                reportResult(api.finish, state)
                return
            end
            if now - state.phaseMark > ACTION_START_TIMEOUT_MS then
                api.addCheck("self_auto_blocked_during_player_treat", false,
                    "timeout waiting for head player action click=" .. tostring(state.autoClickInfo))
                reportResult(api.finish, state)
                return
            end
            return
        end
        state.autoActiveAtStart = true
        state.autoSampleEnd = state.ticks + 30
        advance(state, "self_auto_sample")
        return
    end

    if sub == "self_auto_sample" then
        if BridgeHeal.self ~= nil and BridgeHeal.self.active == true then state.selfStarted = true end
        if state.ticks < state.autoSampleEnd then return end
        local ok = state.autoActiveAtStart == true and state.selfStarted ~= true
        api.addCheck("self_auto_blocked_during_player_treat", ok,
            string.format("playerTreatActiveAtStart=%s selfActiveSeen=%s samples=30 autoHeal=true quietSince=old",
                tostring(state.autoActiveAtStart), tostring(state.selfStarted)))
        advance(state, "head_done")
        return
    end

    if sub == "head_done" then
        if BridgeHeal.playerTreatActive == true then
            if now - state.phaseMark > ACTION_DONE_TIMEOUT_MS then
                api.addCheck("head_treat_done", false, "timeout waiting for head player action")
                reportResult(api.finish, state)
            end
            return
        end
        pcall(function() Bridge.setOption("autoHeal", false) end)
        subWait(state, 20)
        advance(state, "self_button_prep")
        return
    end

    if sub == "self_button_prep" then
        local p = getSpecificPlayer(0)
        local body = state.body
        pcall(function() clearFixtureItems(p) end)
        pcall(function() clearFixtureItems(body) end)
        for _ = 1, 2 do addFixtureItem(body, "Base.Bandage") end
        for _ = 1, 2 do addFixtureItem(body, "Base.AlcoholWipes") end
        pcall(function() if Bridge.itemsChanged ~= nil then Bridge.itemsChanged() end end)
        SWMZombieTargetTest = { defendChance = 0 }
        local okInj, res = pcall(function() return CompanionInjury.testInjure("UpperLeg_R", "LACERATION") end)
        local injText = okInj and tostring(res) or ("error " .. tostring(res))
        state.selfInjOk = okInj and string.find(injText, "ok", 1, true) == 1
        api.log("SELF_TREAT inject=" .. injText)
        subWait(state, 20)
        advance(state, "self_button_click")
        return
    end

    if sub == "self_button_click" then
        local panel = BridgeHealth.panel
        if panel ~= nil then panel.dirty = true end
        -- wait one more refresh tick
        if state.selfClickAt == nil then
            state.selfClickAt = state.ticks
            subWait(state, 15)
            return
        end
        local btn = panel ~= nil and panel.treatBtn or nil
        local enabled = btn ~= nil and btn.enable == true
        if btn ~= nil then pcall(function() btn:forceClick() end) end
        local selfActive = BridgeHeal.self ~= nil and BridgeHeal.self.active == true
        local playerActive = BridgeHeal.playerTreatActive == true
        api.addCheck("self_treat_button", state.selfInjOk == true and enabled and selfActive and not playerActive,
            string.format("inject=%s buttonEnabled=%s selfActive=%s playerTreatActive=%s", tostring(state.selfInjOk),
                tostring(enabled), tostring(selfActive), tostring(playerActive)))
        advance(state, "self_treat_done")
        state.phaseMark = getTimestampMs()
        return
    end

    if sub == "self_treat_done" then
        local active = BridgeHeal.self ~= nil and BridgeHeal.self.active == true
        if active then
            if now - state.phaseMark > SELFTREAT_TIMEOUT_MS then
                api.addCheck("self_treat_done", false, "timeout waiting for self treatment")
                reportResult(api.finish, state)
            end
            return
        end
        state.selfDoneMs = now - state.phaseMark
        subWait(state, 20)
        advance(state, "self_treat_verify")
        return
    end

    if sub == "self_treat_verify" then
        if BridgeHealth.panel ~= nil then BridgeHealth.panel.dirty = true end
        local snap = BridgeHealth.snapshot()
        local row = findRow(snap.rows, "UpperLeg_R")
        local lineOk = rowHasLine(row, "IGUI_health_Bandaged")
        local bandaged = false
        for _, w in ipairs(BridgeHeal.scan(state.body) or {}) do
            if w.key == "UpperLeg_R" and w.bandaged == true then bandaged = true end
        end
        local btn = BridgeHealth.panel ~= nil and BridgeHealth.panel.treatBtn or nil
        local enabled = btn ~= nil and btn.enable == true
        api.addCheck("self_treat_result", bandaged and lineOk and enabled,
            string.format("bandaged=%s snapshotLine=%s buttonEnabled=%s elapsed_ms=%s rows=%d", tostring(bandaged),
                tostring(lineOk), tostring(enabled), tostring(state.selfDoneMs), #snap.rows))
        state.scaleW0 = BridgeHealth.window ~= nil and BridgeHealth.window:getWidth() or -1
        state.scaleReq0 = BridgeUIScale.requested()
        local eff0 = BridgeHealth.scale()
        local other = 2
        if math.abs(eff0 - 2) < 0.01 then other = 1.0 end
        state.scaleOther = other
        pcall(function() BridgeUIScale.set(other) end)
        subWait(state, 20)
        advance(state, "scale_check")
        return
    end

    if sub == "scale_check" then
        local eff = BridgeHealth.scale()
        local expectW = math.floor(420 * eff + 0.5)
        local w = BridgeHealth.window ~= nil and BridgeHealth.window:getWidth() or -1
        local snap = BridgeHealth.snapshot()
        local panel = BridgeHealth.panel
        local panelRows = panel ~= nil and panel.rows or {}
        local panelOk = panel ~= nil and #panelRows == #snap.rows
            and snapshotRowsSig(panelRows) == snapshotRowsSig(snap.rows)
        api.addCheck("scale_rebuild", w == expectW and w ~= state.scaleW0 and panelOk,
            string.format("width=%d->%d expected=%d eff=%.3f other=%s panel_rows=%d snap_rows=%d", state.scaleW0, w,
                expectW, eff, tostring(state.scaleOther), #panelRows, #snap.rows))
        pcall(function() BridgeUIScale.set(state.scaleReq0 or 0) end)
        subWait(state, 20)
        advance(state, "scale_restore")
        return
    end

    if sub == "scale_restore" then
        local w = BridgeHealth.window ~= nil and BridgeHealth.window:getWidth() or -1
        api.addCheck("scale_restored", w == state.scaleW0,
            string.format("width=%d restored=%d req=%s", w, state.scaleW0, tostring(state.scaleReq0)))
        local snapBefore = BridgeHealth.snapshot()
        local rowsBefore = #snapBefore.rows
        if BridgeHealth.window ~= nil then pcall(function() BridgeHealth.window:close() end) end
        local closed = BridgeHealth.window == nil
        pcall(function() BridgeHealth.open() end)
        local win = BridgeHealth.window
        local vis = false
        if win ~= nil then pcall(function() vis = win:getIsVisible() == true end) end
        local snap = BridgeHealth.snapshot()
        local ok = closed and win ~= nil and vis and #snap.rows == rowsBefore
        api.addCheck("window_close_reopen", ok,
            string.format("closed=%s reopened=%s visible=%s rows=%d->%d", tostring(closed), tostring(win ~= nil),
                tostring(vis), rowsBefore, #snap.rows))
        local wantLabel = getText("IGUI_NotAlone_CheckHealth")
        local radialOn, radialNames = false, {}
        local radialCallOk = pcall(function()
            if BridgeRadial ~= nil and type(BridgeRadial.topEntries) == "function" then
                for _, e in ipairs(BridgeRadial.topEntries(0) or {}) do
                    radialNames[#radialNames + 1] = tostring(e.label)
                    if e.label == wantLabel then radialOn = true end
                end
            end
        end)
        api.addCheck("radial_check_health", radialCallOk and radialOn,
            "label=" .. tostring(wantLabel) .. " entries=" .. table.concat(radialNames, "|"))
        if BridgeHealth.window ~= nil then pcall(function() BridgeHealth.close() end) end
        local savedGlobal = rawget(_G, "CompanionInjury")
        local pkg = rawget(_G, "swmzombietarget")
        local savedPkg = nil
        if type(pkg) == "table" then savedPkg = pkg.CompanionInjury end
        rawset(_G, "CompanionInjury", nil)
        if type(pkg) == "table" then pcall(function() pkg.CompanionInjury = nil end) end
        local enabledOff = BridgeHealth.enabled() == true
        local injOff = BridgeHeal.companionInjuryOn() == true
        pcall(function() BridgeHealth.open() end)
        local openWin = BridgeHealth.window ~= nil
        local snapOff = BridgeHealth.snapshot()
        local foundOff = false
        local radialOffCall = pcall(function()
            if BridgeRadial ~= nil and type(BridgeRadial.topEntries) == "function" then
                for _, e in ipairs(BridgeRadial.topEntries(0) or {}) do
                    if e.label == wantLabel then foundOff = true end
                end
            end
        end)
        rawset(_G, "CompanionInjury", savedGlobal)
        if type(pkg) == "table" then pcall(function() pkg.CompanionInjury = savedPkg end) end
        local gateOk = (not enabledOff) and (not injOff) and (not openWin) and snapOff.enabled == false
            and #snapOff.rows == 0 and radialOffCall and not foundOff
        api.addCheck("plugin_gate", gateOk,
            string.format("enabled=%s injuryOn=%s open=%s snapEnabled=%s rows=%d radialOffCall=%s radialCheckHealth=%s",
                tostring(enabledOff), tostring(injOff), tostring(openWin), tostring(snapOff.enabled),
                #snapOff.rows, tostring(radialOffCall), tostring(foundOff)))
        api.addCheck("no_lua_error", true, "completed without phase error")
        reportResult(api.finish, state)
        return
    end
end

return BridgeInjuryWindowTrial
