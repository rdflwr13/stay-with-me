BridgeLLMTrial = BridgeLLMTrial or {}
local Trial = BridgeLLMTrial

-- Dev-only harness mode (--llmorders): deterministic catalog/prompt/parser checks, dispatch of
-- every LLMOrders token through the real Bridge command path, and live LLM probes that prove an
-- ordinary owner chat line can trigger one order through LLMAgent. Requires StayWithMeLLMSupport:
-- dev/run-debug-client.sh loads it and seeds the player's ModOptions into the cache for this mode.
local TAG = "BRIDGE_LLM_ORDERS"
local PLAYER_X, PLAYER_Y, PLAYER_Z = 10817, 10148, 0
local BRIDGE_X, BRIDGE_Y = 10821, 10148
-- --llmorders runs inside the pinned Muldraugh house fixture so home-grid checks use a real house.
local ORDERS_X, ORDERS_Y, ORDERS_Z = 5721, 5722, 0
local ORDERS_BX, ORDERS_BY = 5720, 5722
local SPAWN_TIMEOUT_MS = 15000
local ENABLE_TIMEOUT_MS = 20000
local DISPATCH_TIMEOUT_MS = 8000
local COOLDOWN_TIMEOUT_MS = 8000
local LIVE_MARGIN_MS = 8000
local LIVE_SETTLE_MS = 3000
local LIVE_ATTEMPTS = 2
local TOTAL_TIMEOUT_MS = 480000
local ERROR_SPEECH = "Something's wrong with my voice. Check the LLM settings."

local PROBES = {
    { name = "wait", text = "Wait here.", baseline = "follow", expect = "wait" },
    { name = "follow", text = "Follow me.", baseline = "wait", expect = "follow" },
    { name = "rest", text = "Rest for a bit.", baseline = "wait", expect = "rest" },
}

local FORBIDDEN = { ": unknown", "usage:", "test build only", "not in multiplayer", "not loaded", " failed:" }

local COOLDOWN_TOKENS = {
    { token = "eat", key = "CooldownEat" },
    { token = "smoke", key = "CooldownSmoke" },
    { token = "exercise", key = "CooldownExercise" },
}

local LIVE_TAG = "BRIDGE_LLM_LIVE"
local activeTag = TAG

local EXPECTED_TOTAL = 86
local NEW_TOKEN_CMDS = {
    doors_follow_off = "autoclose follow off", doors_follow_opened = "autoclose follow opened",
    doors_follow_all = "autoclose follow all", doors_work_off = "autoclose work off",
    doors_work_opened = "autoclose work opened", doors_work_all = "autoclose work all",
    weapon_off = "weapon off", gun_off = "gun off", read_stop = "read stop",
    take_off_hat = "takeoff hat", take_off_outer = "takeoff outer", take_off_top = "takeoff top",
    take_off_legs = "takeoff legs", take_off_shoes = "takeoff shoes", take_off_gloves = "takeoff gloves",
    take_off_face = "takeoff face", take_off_neck = "takeoff neck", take_off_full = "takeoff full",
    take_off_all = "takeoff all",
    clean = "jobhere cleanUp", clear_plants = "jobhere clearPlants", chop = "jobhere chopTree",
    move_corpses = "jobhere moveCorpses", open_doors = "jobhere openDoors", close_doors = "jobhere closeDoors",
    open_windows = "jobhere openWindows", close_windows = "jobhere closeWindows",
    open_curtains = "jobhere openCurtains", close_curtains = "jobhere closeCurtains",
    lights_on = "jobhere lightsOn", lights_off = "jobhere lightsOff",
    clean_house = "chores do clean", tidy_yard = "chores do yard", chop_home = "chores do chop",
    close_windows_home = "chores do closeWindows", close_curtains_home = "chores do closeCurtains",
    move_corpses_home = "chores do corpses", do_chores = "chores do next",
}
local NEW_GROUPS = { "Doors", "Gear/reading", "Clothing", "Jobs here", "Home chores" }

local function houseDefRectAt(x, y, z)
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
        rect.id = tostring(def:getIDString())
    end)
    if rect.x == nil or rect.y == nil or rect.w == nil or rect.h == nil then return nil end
    return rect
end

local function logLine(text)
    print(activeTag .. " " .. tostring(text))
end

local function short(text, maxLen)
    local s = string.gsub(tostring(text or ""), "[\r\n]+", " ")
    maxLen = maxLen or 90
    if #s > maxLen then s = string.sub(s, 1, maxLen) .. "..." end
    return s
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

local function llmLoaded()
    if type(LLMOrders) ~= "table" or type(LLMConfig) ~= "table"
        or type(LLMAgent) ~= "table" or type(LLMBridge) ~= "table" then
        return false, "missing module"
    end
    for _, fn in ipairs({ "block", "take", "strip", "execute", "isOwner", "commandFor" }) do
        if type(LLMOrders[fn]) ~= "function" then return false, "LLMOrders." .. fn end
    end
    return true, "loaded"
end

local function ownerName()
    local name = nil
    pcall(function()
        local p = BridgeData.owner()
        if p ~= nil then name = p:getDisplayName() end
    end)
    if type(name) ~= "string" or name == "" then return nil end
    return name
end

local function forbiddenReason(res)
    local s = tostring(res or "")
    local lower = string.lower(s)
    if string.sub(lower, 1, 6) == "error:" then return "lua_error" end
    for i = 1, #FORBIDDEN do
        if string.find(lower, FORBIDDEN[i], 1, true) then return FORBIDDEN[i] end
    end
    return nil
end

local function firstWord(cmd)
    return string.match(tostring(cmd or ""), "^%S+") or ""
end

local function preflightStep(state)
    local checks = state.checks
    local loaded, why = llmLoaded()
    addCheck(checks, "llmsupport_loaded", loaded, why)
    if not loaded then return false end
    local enabled = false
    pcall(function() enabled = LLMConfig.get("enabled") == true end)
    addCheck(checks, "llm_enabled", enabled, "enabled=" .. tostring(enabled))
    local provider, model = nil, nil
    pcall(function() provider = LLMConfig.get("provider") end)
    pcall(function() model = LLMConfig.get("model") end)
    local providerOk = provider ~= nil and tostring(provider) ~= ""
    local modelOk = type(model) == "string" and model ~= ""
    addCheck(checks, "llm_provider_model", providerOk and modelOk,
        "provider=" .. tostring(provider) .. " model=" .. tostring(model))
    local api = nil
    local okClass, apiClass = pcall(LLMConfig.class)
    if okClass then api = apiClass end
    local hasApi = type(api) == "table"
        and (type(api.requestMessages) == "function" or type(api.request) == "function")
    addCheck(checks, "llm_api", hasApi, "class=" .. (api ~= nil and "present" or "missing"))
    local offIndex = nil
    for i, row in ipairs(LLMConfig.TTS_LINES or {}) do
        if row.id == "off" then offIndex = i break end
    end
    if offIndex ~= nil then
        pcall(function()
            local opts = PZAPI.ModOptions:getOptions(LLMConfig.MOD_ID)
            if opts ~= nil and type(opts.getOption) == "function" then
                local opt = opts:getOption("ttsLines")
                if opt ~= nil and type(opt.setValue) == "function" then opt:setValue(offIndex) end
            end
        end)
    end
    pcall(LLMConfig.refresh)
    local tts = nil
    pcall(function() tts = LLMConfig.ttsLines() end)
    addCheck(checks, "tts_off", tts == "off", "ttsLines=" .. tostring(tts))
    return true
end

local function catalogChecks(checks)
    local safe = (Bridge.CFG or {}).SAFE_COMMANDS or {}
    local defs = LLMOrders.DEFS or {}
    local mapOk, allowedOk, hintOk = true, true, true
    local missing, offenders, hintBad = {}, {}, {}
    local byToken, groups, carryGroup = {}, {}, nil
    for i = 1, #defs do
        local def = defs[i]
        byToken[def.token] = def
        if def.group ~= nil then carryGroup = def.group end
        if carryGroup ~= nil then groups[carryGroup] = true end
        local got = LLMOrders.commandFor(def.token)
        if got ~= def.cmd then mapOk = false missing[#missing + 1] = tostring(def.token) end
        if type(def.hint) ~= "string" or def.hint == "" or type(carryGroup) ~= "string" or carryGroup == "" then
            hintOk = false hintBad[#hintBad + 1] = tostring(def.token)
        end
        local word = firstWord(def.cmd)
        if safe[word] ~= true then allowedOk = false offenders[#offenders + 1] = word end
    end
    addCheck(checks, "catalog_size", #defs > 0, "tokens=" .. #defs)
    addCheck(checks, "catalog_count", #defs == EXPECTED_TOTAL, "tokens=" .. #defs .. " expected=" .. EXPECTED_TOTAL)
    addCheck(checks, "catalog_map", mapOk,
        mapOk and ("all " .. #defs .. " tokens map") or ("bad=" .. table.concat(missing, ",")))
    addCheck(checks, "catalog_hints", hintOk,
        hintOk and "all tokens have group and hint" or ("bad=" .. table.concat(hintBad, ",")))
    local newBad = {}
    for token, cmd in pairs(NEW_TOKEN_CMDS) do
        local def = byToken[token]
        if def == nil or def.cmd ~= cmd or LLMOrders.commandFor(token) ~= cmd then newBad[#newBad + 1] = token end
    end
    addCheck(checks, "catalog_new_tokens", #newBad == 0,
        #newBad == 0 and "all new tokens map" or ("bad=" .. table.concat(newBad, ",")))
    local newGroupBad = {}
    for i = 1, #NEW_GROUPS do
        if not groups[NEW_GROUPS[i]] then newGroupBad[#newGroupBad + 1] = NEW_GROUPS[i] end
    end
    addCheck(checks, "catalog_new_groups", #newGroupBad == 0,
        #newGroupBad == 0 and table.concat(NEW_GROUPS, ",") or ("missing=" .. table.concat(newGroupBad, ",")))
    addCheck(checks, "catalog_safe_allowed", allowedOk,
        allowedOk and "all first words in SAFE_COMMANDS" or ("blocked=" .. table.concat(offenders, ",")))
    addCheck(checks, "safe_car", safe["car"] == true, "Bridge.CFG.SAFE_COMMANDS.car=" .. tostring(safe["car"]))
    addCheck(checks, "safe_new_commands", safe["jobhere"] == true and safe["takeoff"] == true,
        "jobhere=" .. tostring(safe["jobhere"]) .. " takeoff=" .. tostring(safe["takeoff"]))
end

local function promptChecks(checks)
    local defs = LLMOrders.DEFS or {}
    local block = nil
    pcall(function() block = LLMOrders.block() end)
    if type(block) ~= "string" then block = "" end
    local missingTok, dupTok, seen = {}, {}, {}
    for i = 1, #defs do
        local token = defs[i].token
        if string.find(block, token .. " (", 1, true) == nil then
            missingTok[#missingTok + 1] = token
        end
        if seen[token] then dupTok[#dupTok + 1] = token end
        seen[token] = true
    end
    local syntaxOk = string.find(block, "<<ORDER", 1, true) ~= nil
    addCheck(checks, "prompt_block", syntaxOk and #missingTok == 0,
        "syntax=" .. tostring(syntaxOk) .. " tokens=" .. #defs
        .. (#missingTok > 0 and (" missing=" .. table.concat(missingTok, ",")) or ""))
    addCheck(checks, "prompt_no_dup_tokens", #dupTok == 0,
        #dupTok == 0 and "unique tokens=" .. #defs or ("dup=" .. table.concat(dupTok, ",")))
    local groupBad = {}
    for i = 1, #NEW_GROUPS do
        if string.find(block, NEW_GROUPS[i] .. ":", 1, true) == nil then
            groupBad[#groupBad + 1] = NEW_GROUPS[i]
        end
    end
    local nilGroups = string.find(block, "nil:", 1, true) ~= nil
    addCheck(checks, "prompt_groups", #groupBad == 0 and not nilGroups,
        (#groupBad == 0 and table.concat(NEW_GROUPS, ",") or ("missing=" .. table.concat(groupBad, ",")))
        .. " nil_groups=" .. tostring(nilGroups))
    local examplesOk = string.find(block, "Take off your hat.", 1, true) ~= nil
        and string.find(block, "<<ORDER take_off_hat>>", 1, true) ~= nil
        and string.find(block, "<<ORDER clean>>", 1, true) ~= nil
        and string.find(block, "<<ORDER clean_house>>", 1, true) ~= nil
    addCheck(checks, "prompt_examples", examplesOk, "hat_clean_house=" .. tostring(examplesOk))
    local refusalOk = string.find(block, "refused out loud", 1, true) ~= nil
        and string.find(block, "never claim the task is finished", 1, true) ~= nil
    addCheck(checks, "prompt_refusal_rule", refusalOk, "rule=" .. tostring(refusalOk))
    local scopeOk = string.find(block, "around the player", 1, true) ~= nil
        and string.find(block, "at home", 1, true) ~= nil
    addCheck(checks, "prompt_scope_hints", scopeOk, "player_and_home=" .. tostring(scopeOk))
end

local function parserChecks(checks)
    local t, tok
    t, tok = LLMOrders.take("Wait here. <<ORDER wait>>")
    addCheck(checks, "parser_suffix", t == "Wait here." and tok == "wait",
        "text=" .. short(t, 60) .. " token=" .. tostring(tok))
    t, tok = LLMOrders.take("Sure. << order  FOLLOW >>")
    addCheck(checks, "parser_case_ws", t == "Sure." and tok == "follow",
        "text=" .. short(t, 60) .. " token=" .. tostring(tok))
    t, tok = LLMOrders.take("Hm. <<ORDER dance>>")
    addCheck(checks, "parser_unknown", t == "Hm." and tok == nil,
        "text=" .. short(t, 60) .. " token=" .. tostring(tok))
    t, tok = LLMOrders.take("Hm. <<ORDER wait")
    addCheck(checks, "parser_malformed", tok == nil and t == "Hm. <<ORDER wait",
        "text=" .. short(t, 60) .. " token=" .. tostring(tok))
    t, tok = LLMOrders.take("One. <<ORDER sit>> Two. <<ORDER wait>>")
    addCheck(checks, "parser_multi", t == "One. Two." and tok == "sit",
        "text=" .. short(t, 60) .. " token=" .. tostring(tok))
    t, tok = LLMOrders.take("<<ORDER nope>> <<ORDER rest>>")
    addCheck(checks, "parser_multi_first_valid", t == "" and tok == "rest",
        "text=" .. short(t, 60) .. " token=" .. tostring(tok))
    local stripped, tok2 = LLMOrders.strip("Fine. <<ORDER wait>>")
    addCheck(checks, "parser_strip_no_token", stripped == "Fine." and tok2 == nil,
        "text=" .. short(stripped, 60) .. " token=" .. tostring(tok2))
    local plainText = "I like <<this>> and <that>."
    t, tok = LLMOrders.take(plainText)
    local plain = LLMOrders.strip(plainText)
    addCheck(checks, "parser_angle_text", t == plainText and tok == nil and plain == plainText,
        "text=" .. short(t, 60) .. " token=" .. tostring(tok))
end

local function ownerChecks(checks)
    local name = ownerName()
    local accept = name ~= nil and LLMOrders.isOwner(name) == true
    addCheck(checks, "owner_accept", accept, "name=" .. tostring(name or "<none>"))
    local reject = LLMOrders.isOwner("Definitely Not The Owner") == false
        and LLMOrders.isOwner("") == false and LLMOrders.isOwner(nil) == false
    addCheck(checks, "owner_reject", reject, "other=false")
end

local function deterministicChecks(checks)
    catalogChecks(checks)
    promptChecks(checks)
    parserChecks(checks)
    ownerChecks(checks)
end

local function storeField(st, key)
    if st == nil then return nil end
    return st[key]
end

local function stateCheck(token)
    local st = Bridge.store
    local function cmp(label, actual, want)
        return label .. "=" .. tostring(actual) .. " want=" .. tostring(want), actual == want
    end
    local doorTok = {
        doors_follow_off = { "follow", "off" }, doors_follow_opened = { "follow", "opened" },
        doors_follow_all = { "follow", "all" }, doors_work_off = { "work", "off" },
        doors_work_opened = { "work", "opened" }, doors_work_all = { "work", "all" },
    }
    if doorTok[token] ~= nil then
        local which, mode = doorTok[token][1], doorTok[token][2]
        local actual = nil
        if which == "follow" then actual = BridgeData.followDoorModeOf(st)
        else actual = BridgeData.workDoorModeOf(st) end
        return cmp("Bridge.store." .. which .. "DoorMode", actual, mode)
    end
    if token == "weapon_off" then
        local assigned = BridgeWeapon ~= nil and type(BridgeWeapon.assigned) == "function"
            and BridgeWeapon.assigned(Bridge.body) or nil
        return cmp("weapon.assigned", assigned ~= nil, false)
    end
    if token == "gun_off" then
        local assigned = BridgeGunfight ~= nil and type(BridgeGunfight.assignedItem) == "function"
            and BridgeGunfight.assignedItem(Bridge.body) or nil
        return cmp("gun.assigned", assigned ~= nil, false)
    end
    if token == "read_stop" then
        local reading = BridgeTask ~= nil and BridgeTask.active == true and BridgeTask.kind == "read"
        return cmp("task.reading", reading, false)
    end
    if token == "follow" then return cmp("Bridge.mode", Bridge.mode, "follow") end
    if token == "wait" then return cmp("Bridge.mode", Bridge.mode, "wait") end
    if token == "rest" then return cmp("Bridge.mode", Bridge.mode, "rest") end
    if token == "sit" then return cmp("Bridge.pose", Bridge.pose and Bridge.pose.anim or "none", "Sit") end
    if token == "sleep" then return cmp("Bridge.pose", Bridge.pose and Bridge.pose.anim or "none", "Sleep") end
    if token == "stand" then return cmp("Bridge.pose", Bridge.pose ~= nil and (Bridge.pose.anim or "?") or "none", "none") end
    if token == "behind" then return cmp("Bridge.store.keep", storeField(st, "keep"), "behind") end
    if token == "close" then return cmp("Bridge.store.far", storeField(st, "far"), false) end
    if token == "space" then return cmp("Bridge.store.far", storeField(st, "far"), true) end
    if token == "torch_off" then return cmp("Bridge.store.torch", storeField(st, "torch"), "off") end
    if token == "torch_auto" then return cmp("Bridge.store.torch", storeField(st, "torch"), "auto") end
    local combat = { bodyguard = true, escort = true, aggressive = true, backup = true, stayback = true }
    if combat[token] then return cmp("Bridge.store.combat", storeField(st, "combat"), token) end
    if token == "gun_use_on" then return cmp("Bridge.store.gunUse", storeField(st, "gunUse"), "always") end
    if token == "gun_use_off" then return cmp("Bridge.store.gunUse", storeField(st, "gunUse"), "off") end
    if token == "ammo_free" then return cmp("Bridge.store.ammoReserve", storeField(st, "ammoReserve"), "free") end
    if token == "ammo_conserve" then return cmp("Bridge.store.ammoReserve", storeField(st, "ammoReserve"), "conserve") end
    if token == "ammo_emergency" then return cmp("Bridge.store.ammoReserve", storeField(st, "ammoReserve"), "emergency") end
    local gunOpt = {
        melee_on = { "gunMelee", true }, melee_off = { "gunMelee", false },
        reload_on = { "gunReloadIdle", true }, reload_off = { "gunReloadIdle", false },
        mags_on = { "gunMagCare", true }, mags_off = { "gunMagCare", false },
    }
    local g = gunOpt[token]
    if g ~= nil then return cmp("Bridge.store." .. g[1], storeField(st, g[1]), g[2]) end
    return nil
end

local function dispatchStep(state, now)
    local d = state.dispatch
    local checks = state.checks
    local defs = LLMOrders.DEFS or {}
    if d.num ~= nil then
        local res = nil
        pcall(function() res = LLMBridge.readResult(d.num) end)
        if res == nil then
            if now - d.sentAt > DISPATCH_TIMEOUT_MS then
                addCheck(checks, "dispatch_" .. tostring(d.token), false,
                    "cmd=" .. tostring(d.cmd) .. " missing_result#" .. tostring(d.num))
                d.num = nil
                d.idx = d.idx + 1
            end
            return false
        end
        local bad = forbiddenReason(res)
        local ok = bad == nil
        logLine(string.format("STAGE dispatch token=%s cmd=%s num=%s ok=%s result=%s",
            tostring(d.token), tostring(d.cmd), tostring(d.num), tostring(ok), short(res, 120)))
        addCheck(checks, "dispatch_" .. tostring(d.token), ok,
            "cmd=" .. tostring(d.cmd) .. (bad ~= nil and (" blocked=" .. tostring(bad)) or "")
            .. " result=" .. short(res, 90))
        if ok then
            local detail, haveState = stateCheck(d.token)
            if detail ~= nil then
                addCheck(checks, "state_" .. tostring(d.token), haveState, detail .. " result=" .. short(res, 60))
            end
        end
        d.num = nil
        d.idx = d.idx + 1
        return false
    end
    local def = defs[d.idx]
    if def == nil then return true end
    d.token = def.token
    d.cmd = nil
    local num, cmd = nil, nil
    pcall(function() num, cmd = LLMOrders.execute(def.token) end)
    d.cmd = cmd or LLMOrders.commandFor(def.token) or def.cmd
    d.sentAt = now
    if num == nil then
        addCheck(checks, "dispatch_" .. tostring(d.token), false,
            "cmd=" .. tostring(d.cmd) .. " no_command_number")
        d.idx = d.idx + 1
        return false
    end
    d.num = num
    return false
end

local function liveTimeoutMs()
    local timeout = 30
    pcall(function() timeout = tonumber(LLMConfig.get("timeout")) or 30 end)
    if timeout <= 0 then timeout = 30 end
    return timeout * 1000 + LIVE_MARGIN_MS
end

local function cleanSpoke(text)
    if type(text) ~= "string" or text == "" then return false end
    if text == ERROR_SPEECH then return false end
    if string.find(text, "<<ORDER", 1, true) ~= nil then return false end
    return true
end

local function liveAttemptFailed(state, probe, now, status)
    local L = state.live
    logLine(string.format("LIVE probe=%s attempt=%d status=fail_%s mode=%s elapsed_ms=%d",
        probe.name, L.attempt, tostring(status), tostring(Bridge.mode), now - L.sentAt))
    if L.attempt < LIVE_ATTEMPTS then
        L.attempt = L.attempt + 1
        L.armed = false
        return "running"
    end
    addCheck(state.checks, "probe_" .. probe.name, false,
        "attempts=" .. tostring(L.attempt) .. " last=" .. tostring(status))
    state.probeFails[#state.probeFails + 1] = probe.name
    L.idx = L.idx + 1
    L.attempt = 1
    L.armed = false
    return "running"
end

local function liveStep(state, now)
    local L = state.live
    local probe = PROBES[L.idx]
    if probe == nil then return "done" end
    if LLMAgent.on ~= true then return "agent_stopped" end
    if L.armed ~= true then
        if LLMAgent.pending ~= nil then return "running" end
        local name = state.ownerName
        if name == nil then return "no_owner" end
        local tts = nil
        pcall(function() tts = LLMConfig.ttsLines() end)
        pcall(function() Bridge.setMode(probe.baseline) end)
        local spoke0 = nil
        pcall(function() spoke0 = Bridge.lastSpokeText end)
        L.armed = true
        L.count0 = tonumber(LLMAgent.count) or 0
        L.spokeBefore = spoke0
        L.sentAt = now
        L.respondedAt = nil
        local okSend = false
        pcall(function() okSend = BridgeChat.appendMessage(name, probe.text) == true end)
        logLine(string.format("LIVE probe=%s attempt=%d baseline=%s mode=%s sent=%s tts=%s text=%s",
            probe.name, L.attempt, probe.baseline, tostring(Bridge.mode), tostring(okSend), tostring(tts),
            short(probe.text, 40)))
        if not okSend then return liveAttemptFailed(state, probe, now, "send_failed") end
        return "running"
    end
    local count = tonumber(LLMAgent.count) or 0
    local mode = Bridge.mode
    if count > L.count0 and mode == probe.expect then
        local spoke = nil
        pcall(function() spoke = Bridge.lastSpokeText end)
        state.spokeLast = spoke
        local clean = cleanSpoke(spoke)
        if clean then state.spokeOk = true end
        logLine(string.format("LIVE probe=%s attempt=%d status=ok mode=%s elapsed_ms=%d spoke=%s",
            probe.name, L.attempt, tostring(mode), now - L.sentAt, short(spoke, 60)))
        addCheck(state.checks, "probe_" .. probe.name, true,
            "attempts=" .. tostring(L.attempt) .. " mode=" .. tostring(mode)
            .. " clean_spoke=" .. tostring(clean))
        L.idx = L.idx + 1
        L.attempt = 1
        L.armed = false
        return "running"
    end
    if count > L.count0 and LLMAgent.pending == nil then
        if L.respondedAt == nil then L.respondedAt = now end
        if now - L.respondedAt > LIVE_SETTLE_MS then
            return liveAttemptFailed(state, probe, now,
                "mode=" .. tostring(mode) .. " want=" .. probe.expect)
        end
        return "running"
    end
    if now - L.sentAt > liveTimeoutMs() then
        return liveAttemptFailed(state, probe, now, "timeout")
    end
    return "running"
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

local function sayMatches(spoke, base)
    if type(spoke) ~= "string" or type(base) ~= "string" then return false end
    if spoke == sayText(base) then return true end
    return spoke == sayText(base .. "2")
end

local function cooldownLeftOf(st, fn)
    local v = nil
    pcall(function() if type(fn) == "function" then v = tonumber(fn(st)) end end)
    return v or 0
end

local function cooldownSet(checks)
    pcall(function() BridgeTask.setEatCooldown(Bridge.store, 3) end)
    pcall(function() BridgeTask.setSmokeCooldown(Bridge.store, 3) end)
    pcall(function() BridgeShower.setCooldown(Bridge.store, 24) end)
    pcall(function() BridgeShower.setBathCooldown(Bridge.store, 24) end)
    pcall(function() BridgeExercise.setCooldown(Bridge.store, 24) end)
    local st = Bridge.store
    local sh = cooldownLeftOf(st, BridgeShower.cooldownLeft)
    local ba = cooldownLeftOf(st, BridgeShower.bathCooldownLeft)
    local ex = cooldownLeftOf(st, BridgeExercise.cooldownLeft)
    local ea = cooldownLeftOf(st, BridgeTask.eatCooldownLeft)
    local sm = cooldownLeftOf(st, BridgeTask.smokeCooldownLeft)
    addCheck(checks, "cooldown_set", sh > 0 and ba > 0 and ex > 0 and ea > 0 and sm > 0,
        string.format("shower=%.1f bath=%.1f exercise=%.1f eat=%.1f smoke=%.1f", sh, ba, ex, ea, sm))
end

local function setAwarenessMode(index)
    local okSet = false
    pcall(function()
        local opts = PZAPI.ModOptions:getOptions(LLMConfig.MOD_ID)
        if opts ~= nil and type(opts.getOption) == "function" then
            local opt = opts:getOption("awarenessMode")
            if opt ~= nil and type(opt.setValue) == "function" then
                opt:setValue(index)
                okSet = true
            end
        end
    end)
    pcall(LLMConfig.refresh)
    return okSet
end

local function cooldownPromptCheck(checks)
    local orig = tonumber(LLMConfig.get("awarenessMode")) or 6
    local need = { "shower (", "bath (", "exercise (", "eat (", "smoke (" }
    local function missingIn(text)
        local missing = {}
        for i = 1, #need do
            if string.find(text, need[i], 1, true) == nil then missing[#missing + 1] = need[i] end
        end
        return missing
    end
    local okOn = setAwarenessMode(6)
    local blockA = nil
    pcall(function() blockA = LLMAwareness.build() end)
    blockA = type(blockA) == "string" and blockA or ""
    local missA = missingIn(blockA)
    local hasNotYet = string.find(blockA, "Not yet:", 1, true) ~= nil
    local ordersBlock = nil
    pcall(function() ordersBlock = LLMOrders.block() end)
    ordersBlock = type(ordersBlock) == "string" and ordersBlock or ""
    local noDup = string.find(ordersBlock, "Not available yet", 1, true) == nil
    addCheck(checks, "awareness_cooldown", okOn and hasNotYet and #missA == 0 and noDup,
        "set=" .. tostring(okOn) .. " not_yet=" .. tostring(hasNotYet)
        .. (#missA > 0 and (" missing=" .. table.concat(missA, ",")) or "") .. " no_dup=" .. tostring(noDup))
    local okOff = setAwarenessMode(1)
    local blockOffAwareness = nil
    pcall(function() blockOffAwareness = LLMAwareness.build() end)
    local ordersOff = nil
    pcall(function() ordersOff = LLMOrders.block() end)
    ordersOff = type(ordersOff) == "string" and ordersOff or ""
    local missOff = missingIn(ordersOff)
    local hasRuleOff = string.find(ordersOff, "Not available yet", 1, true) ~= nil
    addCheck(checks, "orders_cooldown_awareness_off", okOff and blockOffAwareness == nil and hasRuleOff and #missOff == 0,
        "set=" .. tostring(okOff) .. " awareness_block=" .. tostring(blockOffAwareness ~= nil)
        .. " rule=" .. tostring(hasRuleOff) .. (#missOff > 0 and (" missing=" .. table.concat(missOff, ",")) or ""))
    setAwarenessMode(orig)
    local restored = false
    pcall(function() restored = LLMAwareness.enabled() == true end)
    addCheck(checks, "awareness_restored", restored, "mode=" .. tostring(orig))
end

local function awarenessJobsCheck(checks)
    local origMode = Bridge ~= nil and Bridge.mode or nil
    local origAware = tonumber(LLMConfig.get("awarenessMode")) or 6
    local origHome = BridgeHome ~= nil and BridgeHome.get() or nil
    local origSpot = BridgeData ~= nil and BridgeData.corpseSpotOf(Bridge.store) or nil
    local function has(text, needle)
        return type(text) == "string" and string.find(text, needle, 1, true) ~= nil
    end
    local okOn = setAwarenessMode(6)
    local body = nil
    pcall(function() body = Bridge.body end)
    local origX, origY, origZ = nil, nil, nil
    if body ~= nil then
        pcall(function() origX, origY, origZ = body:getX(), body:getY(), body:getZ() end)
    end
    local function moveBody(x, y, z)
        if body == nil then return end
        pcall(function()
            local sq = getCell():getGridSquare(x, y, z)
            if sq == nil then return end
            body:setX(x + 0.5)
            body:setY(y + 0.5)
            body:setZ(z)
            body:setLastX(x + 0.5)
            body:setLastY(y + 0.5)
            body:setLastZ(z)
            body:setCurrentSquareFromPosition(x + 0.5, y + 0.5, z)
        end)
    end
    local house = houseDefRectAt(5721, 5722, 0)
    local houseOk = house ~= nil and house.w >= 4 and house.h >= 4 and house.w <= 50 and house.h <= 50
    local function setHouseHome()
        if not houseOk then return end
        pcall(function()
            Bridge.run(string.format("0 home set %d %d %d %d %d", house.x, house.y, 0, house.w, house.h))
        end)
    end
    -- inside the house on the house home grid while following: no home-chore reason
    if houseOk then setHouseHome() end
    moveBody(5720, 5722, 0)
    pcall(function() Bridge.run("0 corpsespot clear") end)
    pcall(function() Bridge.setMode("follow") end)
    local availA = nil
    pcall(function() availA = LLMAwareness.availabilityLine() end)
    local blockA = nil
    pcall(function() blockA = LLMAwareness.build() end)
    local ordersA = nil
    pcall(function() ordersA = LLMOrders.block() end)
    local atHomeOk = has(availA, "move corpses (no corpse pile)") and not has(availA, "home chores (")
    local notYetA = has(blockA, "Not yet:") and has(blockA, "move corpses (no corpse pile)")
        and not has(blockA, "home chores (")
    local noFallbackA = not has(ordersA, "Not available yet")
    addCheck(checks, "awareness_jobs_at_home_follow", okOn and houseOk and atHomeOk and notYetA and noFallbackA,
        "house=" .. tostring(houseOk) .. " set=" .. tostring(okOn) .. " avail=" .. tostring(availA)
        .. " status=" .. tostring(notYetA) .. " no_fallback=" .. tostring(noFallbackA))
    -- companion outside the house home grid while following: both reasons appear
    moveBody(5722, 5716, 0)
    pcall(function() Bridge.run("0 corpsespot clear") end)
    pcall(function() Bridge.setMode("follow") end)
    local availN = nil
    pcall(function() availN = LLMAwareness.availabilityLine() end)
    local blockN = nil
    pcall(function() blockN = LLMAwareness.build() end)
    local reasonsN = has(availN, "move corpses (no corpse pile)") and has(availN, "home chores (not at home)")
    local notYetN = has(blockN, "Not yet:") and has(blockN, "move corpses (no corpse pile)")
        and has(blockN, "home chores (not at home)")
    addCheck(checks, "awareness_jobs_not_at_home", houseOk and reasonsN and notYetN,
        "avail=" .. tostring(availN) .. " status=" .. tostring(notYetN))
    -- companion inside house home grid, mode home, corpse spot set -> reasons disappear
    moveBody(5720, 5722, 0)
    if houseOk then setHouseHome() end
    pcall(function() Bridge.run("0 corpsespot set 10820 10148 0 1 1") end)
    pcall(function() Bridge.setMode("home") end)
    local availB = nil
    pcall(function() availB = LLMAwareness.availabilityLine() end)
    local goneB = not has(availB, "move corpses (no corpse pile)") and not has(availB, "home chores (")
        and not has(availB, "home chores (not at home)") and not has(availB, "home chores (no home)")
    addCheck(checks, "awareness_jobs_cleared", houseOk and goneB, "avail=" .. tostring(availB))
    -- awareness off, companion outside house home grid: fallback carries both and the no-tag guard
    moveBody(5722, 5716, 0)
    pcall(function() Bridge.run("0 corpsespot clear") end)
    if houseOk then setHouseHome() end
    pcall(function() Bridge.setMode("follow") end)
    local okOff = setAwarenessMode(1)
    local ordersOff = nil
    pcall(function() ordersOff = LLMOrders.block() end)
    local blockOffAware = nil
    pcall(function() blockOffAware = LLMAwareness.build() end)
    local fallbackOk = has(ordersOff, "Not available yet:")
        and has(ordersOff, "move corpses (no corpse pile)") and has(ordersOff, "home chores (not at home)")
        and has(ordersOff, "do not add an <<ORDER ...>> tag")
    addCheck(checks, "awareness_jobs_off_fallback",
        okOff and houseOk and blockOffAware == nil and fallbackOk and not has(ordersOff, "Not yet:"),
        "set=" .. tostring(okOff) .. " awareness_block=" .. tostring(blockOffAware == nil)
        .. " fallback=" .. tostring(fallbackOk))
    if body ~= nil and origX ~= nil then moveBody(math.floor(origX), math.floor(origY), math.floor(origZ)) end
    -- restore awareness, home, spot, mode
    setAwarenessMode(origAware)
    pcall(function()
        if origHome ~= nil then
            Bridge.run(string.format("0 home set %d %d %d %d %d", origHome.x, origHome.y,
                tonumber(origHome.z) or 0, origHome.w, origHome.h))
        else
            Bridge.run("0 home clear")
        end
    end)
    pcall(function()
        if origSpot ~= nil then
            Bridge.run(string.format("0 corpsespot set %d %d %d %d %d", origSpot.x, origSpot.y,
                tonumber(origSpot.z) or 0, tonumber(origSpot.w) or 1, tonumber(origSpot.h) or 1))
        else
            Bridge.run("0 corpsespot clear")
        end
    end)
    if origMode ~= nil then pcall(function() Bridge.setMode(origMode) end) end
end

local function giveCooldownItems(state)
    local body = Bridge.body
    if body == nil then return end
    local apple, cig = nil, nil
    pcall(function() apple = body:getInventory():AddItem("Base.Apple") end)
    pcall(function() cig = body:getInventory():AddItem("Base.CigaretteSingle") end)
    if type(Bridge.itemsChanged) == "function" then pcall(Bridge.itemsChanged) end
    state.cooldownItems = { apple = apple, cig = cig }
end

local function removeCooldownItem(item)
    if item == nil then return end
    pcall(function()
        local c = item:getContainer()
        if c ~= nil then c:Remove(item) end
    end)
end

local function cooldownStep(state, now)
    local C = state.cooldown
    local checks = state.checks
    if C.step == "tokens" then
        if C.num ~= nil then
            local res = nil
            pcall(function() res = LLMBridge.readResult(C.num) end)
            if res == nil then
                if now - C.sentAt > COOLDOWN_TIMEOUT_MS then
                    addCheck(checks, "cooldown_" .. C.token, false,
                        "cmd=" .. tostring(C.cmd) .. " missing_result#" .. tostring(C.num))
                    C.num = nil
                    C.idx = C.idx + 1
                end
                return false
            end
            local spoke = nil
            pcall(function() spoke = Bridge.lastSpokeText end)
            local want = sayText(C.key)
            local resOk = string.find(string.lower(tostring(res)), "cooldown", 1, true) ~= nil
            local spokeOk = sayMatches(spoke, C.key)
            addCheck(checks, "cooldown_" .. C.token, resOk and spokeOk,
                string.format("cmd=%s result=%s spoke=%s want=%s", tostring(C.cmd), short(res, 50),
                    short(spoke, 50), short(want, 50)))
            C.num = nil
            C.idx = C.idx + 1
            return false
        end
        local def = COOLDOWN_TOKENS[C.idx]
        if def == nil then
            C.step = "owners"
            return false
        end
        C.token, C.key = def.token, def.key
        local num, cmd = nil, nil
        pcall(function() num, cmd = LLMOrders.execute(def.token) end)
        C.cmd = cmd or LLMOrders.commandFor(def.token) or def.token
        C.sentAt = now
        if num == nil then
            addCheck(checks, "cooldown_" .. C.token, false, "cmd=" .. tostring(C.cmd) .. " no_command_number")
            C.idx = C.idx + 1
            return false
        end
        C.num = num
        return false
    end
    if C.step == "owners" then
        -- shower/bath have no fixture in the test world, so hit the real start owners directly.
        local sh = nil
        pcall(function() sh = BridgeShower.start(nil, nil, false, false) end)
        local shSpoke = nil
        pcall(function() shSpoke = Bridge.lastSpokeText end)
        addCheck(checks, "cooldown_shower", sh == "cooldown" and sayMatches(shSpoke, "CooldownShower"),
            string.format("result=%s spoke=%s", tostring(sh), short(shSpoke, 50)))
        local ba = nil
        pcall(function() ba = BridgeBath.startBath(nil, nil, nil, nil, nil, false) end)
        local baSpoke = nil
        pcall(function() baSpoke = Bridge.lastSpokeText end)
        addCheck(checks, "cooldown_bath", ba == "cooldown" and sayMatches(baSpoke, "CooldownBath"),
            string.format("result=%s spoke=%s", tostring(ba), short(baSpoke, 50)))
        C.step = "clear"
        return false
    end
    pcall(function() BridgeTask.clearEatCooldown() end)
    pcall(function() BridgeTask.setSmokeCooldown(Bridge.store, 0) end)
    pcall(function() BridgeShower.resetCooldown(Bridge.store) end)
    pcall(function() BridgeShower.resetBathCooldown(Bridge.store) end)
    pcall(function() BridgeExercise.setCooldown(Bridge.store, 0) end)
    local st = Bridge.store
    local sh = cooldownLeftOf(st, BridgeShower.cooldownLeft)
    local ba = cooldownLeftOf(st, BridgeShower.bathCooldownLeft)
    local ex = cooldownLeftOf(st, BridgeExercise.cooldownLeft)
    local ea = cooldownLeftOf(st, BridgeTask.eatCooldownLeft)
    local sm = cooldownLeftOf(st, BridgeTask.smokeCooldownLeft)
    addCheck(checks, "cooldown_cleared", sh <= 0 and ba <= 0 and ex <= 0 and ea <= 0 and sm <= 0,
        string.format("shower=%.1f bath=%.1f exercise=%.1f eat=%.1f smoke=%.1f", sh, ba, ex, ea, sm))
    removeCooldownItem(state.cooldownItems.apple)
    removeCooldownItem(state.cooldownItems.cig)
    if type(Bridge.itemsChanged) == "function" then pcall(Bridge.itemsChanged) end
    return true
end

local function setOrderOption(value)
    local okSet = false
    pcall(function()
        local opts = PZAPI.ModOptions:getOptions(LLMConfig.MOD_ID)
        if opts ~= nil and type(opts.getOption) == "function" then
            local opt = opts:getOption("llmOrdersEnabled")
            if opt ~= nil and type(opt.setValue) == "function" then
                opt:setValue(value)
                okSet = true
            end
        end
    end)
    pcall(LLMConfig.refresh)
    return okSet
end

local function optionChecks(checks)
    local okOff = setOrderOption(false)
    local enabledOff = false
    pcall(function() enabledOff = LLMOrders.enabled() == true end)
    local blockOff = nil
    pcall(function() blockOff = LLMOrders.block() end)
    local numBefore = nil
    pcall(function() numBefore = LLMBridge.nextNum end)
    local numOff, cmdOff = nil, nil
    pcall(function() numOff, cmdOff = LLMOrders.execute("wait") end)
    local numAfter = nil
    pcall(function() numAfter = LLMBridge.nextNum end)
    local offOk = okOff and (not enabledOff) and (blockOff == nil or blockOff == "")
        and numOff == nil and cmdOff == nil and numAfter == numBefore
    addCheck(checks, "orders_option_off", offOk,
        string.format("set=%s enabled=%s block=%s num=%s cmd=%s nextNum=%s->%s", tostring(okOff),
            tostring(enabledOff), short(blockOff, 20), tostring(numOff), tostring(cmdOff),
            tostring(numBefore), tostring(numAfter)))
    local okOn = setOrderOption(true)
    local enabledOn = false
    pcall(function() enabledOn = LLMOrders.enabled() == true end)
    local blockOn = nil
    pcall(function() blockOn = LLMOrders.block() end)
    local hasOrders = type(blockOn) == "string" and string.find(blockOn, "[ORDERS]", 1, true) ~= nil
    addCheck(checks, "orders_option_on", okOn and enabledOn and hasOrders,
        string.format("set=%s enabled=%s has_orders=%s", tostring(okOn), tostring(enabledOn), tostring(hasOrders)))
end

function Trial.run(done)
    activeTag = TAG
    local finished = false
    local onTick = nil
    local state = {
        startMs = getTimestampMs(), phase = "preflight", waitStart = getTimestampMs(), waitUntil = 0,
        checks = {}, dispatch = { idx = 1, num = nil }, live = { idx = 1, attempt = 1, armed = false },
        cooldown = { idx = 1, num = nil, token = nil, key = nil, cmd = nil, sentAt = 0, step = "tokens" },
        cooldownItems = {}, started = false,
        probeFails = {}, spokeOk = false, spokeLast = nil, ownerName = nil,
    }

    local function finish(verdict, reason, failedNames)
        if finished then return end
        finished = true
        if onTick ~= nil then Events.OnTick.Remove(onTick) end
        if Bridge ~= nil then
            pcall(function() Bridge.run("0 stop") end)
            pcall(function() Bridge.setMode("follow") end)
        end
        local passed, failed, names, seen = 0, 0, {}, {}
        for _, c in ipairs(state.checks) do
            if c.pass then
                passed = passed + 1
            else
                failed = failed + 1
                if not seen[c.name] then seen[c.name] = true names[#names + 1] = c.name end
            end
        end
        if failedNames ~= nil then
            for _, n in ipairs(failedNames) do
                if not seen[n] then seen[n] = true names[#names + 1] = n end
            end
        end
        local tail = ""
        if reason ~= nil then tail = tail .. " reason=" .. tostring(reason) end
        if #names > 0 then tail = tail .. " failed=" .. table.concat(names, ",") end
        logLine(string.format("RESULT verdict=%s checks=%d passed=%d failed=%d phase=%s elapsed_ms=%d%s",
            verdict, #state.checks, passed, failed, tostring(state.phase),
            getTimestampMs() - state.startMs, tail))
        if done ~= nil then done() end
    end

    local function setPhase(name, waitMs)
        state.phase = name
        state.waitStart = getTimestampMs()
        state.waitUntil = state.waitStart + (waitMs or 0)
    end

    local handlers = {}

    handlers.preflight = function()
        if preflightStep(state) == false then
            finish("FAIL", "llmsupport_missing")
            return
        end
        for _, c in ipairs(state.checks) do
            if not c.pass then
                finish("FAIL", "preflight_failed")
                return
            end
        end
        logLine("STAGE preflight ok")
        setPhase("setup", 0)
    end

    handlers.setup = function()
        local p = getSpecificPlayer(0)
        if p == nil then
            finish("FAIL", "no_player")
            return
        end
        protectPlayer(p)
        pcall(function() PZHarness.Fixtures.teleportToMiddle(p, ORDERS_X, ORDERS_Y, ORDERS_Z) end)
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
        local okCall, callRes = pcall(function() return Bridge.spawnZombie(ORDERS_BX, ORDERS_BY, ORDERS_Z) end)
        state.spawnCall = okCall and tostring(callRes) or ("error " .. tostring(callRes))
        logLine(string.format("STAGE setup player=%d,%d,%d bridge=%d,%d spawn=%s",
            ORDERS_X, ORDERS_Y, ORDERS_Z, ORDERS_BX, ORDERS_BY, state.spawnCall))
        setPhase("wait_body", 100)
    end

    handlers.wait_body = function(now)
        local alive = false
        pcall(function() alive = Bridge.alive() == true end)
        local body = Bridge.body
        local square = nil
        if body ~= nil then pcall(function() square = body:getCurrentSquare() end) end
        local storeOk = type(Bridge.store) == "table"
        local agentOn = LLMAgent.on == true
        local gated = nil
        if agentOn then
            local okGate, can = pcall(LLMAgent.canRespond)
            if okGate and can == true then gated = false else gated = true end
        end
        if alive and body ~= nil and square ~= nil and storeOk and agentOn and gated == false then
            logLine(string.format("STAGE ready store=%s agent_on=%s mode=%s", tostring(storeOk),
                tostring(agentOn), tostring(Bridge.mode)))
            setPhase("det", 0)
            return
        end
        if now - state.waitStart > ENABLE_TIMEOUT_MS + SPAWN_TIMEOUT_MS then
            local why = "body_missing"
            if not agentOn then
                why = "agent_not_enabled"
            elseif gated == true then
                why = "agent_gated"
            elseif not storeOk then
                why = "no_store"
            end
            finish("FAIL", why)
        end
    end

    handlers.det = function()
        deterministicChecks(state.checks)
        optionChecks(state.checks)
        awarenessJobsCheck(state.checks)
        setPhase("cooldown", 0)
    end

    handlers.cooldown = function(now)
        if state.cooldownStarted ~= true then
            state.cooldownStarted = true
            cooldownSet(state.checks)
            cooldownPromptCheck(state.checks)
            giveCooldownItems(state)
        end
        if cooldownStep(state, now) then
            setPhase("dispatch", 0)
        end
    end

    handlers.dispatch = function(now)
        if dispatchStep(state, now) then
            setPhase("cleanup", 0)
        end
    end

    handlers.cleanup = function()
        pcall(function() Bridge.run("0 stop") end)
        pcall(function() Bridge.setMode("follow") end)
        logLine(string.format("STAGE cleanup mode=%s pose=%s task=%s", tostring(Bridge.mode),
            tostring(Bridge.pose and Bridge.pose.anim or "none"),
            tostring(BridgeTask ~= nil and BridgeTask.active == true)))
        state.ownerName = ownerName()
        state.live = { idx = 1, attempt = 1, armed = false }
        setPhase("live", 0)
    end

    handlers.live = function(now)
        local status = liveStep(state, now)
        if status == "agent_stopped" then
            finish("FAIL", "agent_stopped")
            return
        end
        if status == "no_owner" then
            finish("FAIL", "no_owner")
            return
        end
        if status == "done" then
            addCheck(state.checks, "live_spoke_clean", state.spokeOk,
                "clean_line=" .. tostring(state.spokeOk) .. " spoke=" .. short(state.spokeLast, 60))
            local failed = false
            for _, c in ipairs(state.checks) do
                if not c.pass then failed = true end
            end
            if failed then
                finish("FAIL", "checks_failed")
            else
                finish("PASS")
            end
        end
    end

    onTick = function()
        if finished then return end
        local now = getTimestampMs()
        if now - state.startMs > TOTAL_TIMEOUT_MS then
            finish("FAIL", "timeout_" .. tostring(state.phase))
            return
        end
        if state.waitUntil ~= nil and now < state.waitUntil then return end
        local handler = handlers[state.phase]
        if handler == nil then
            finish("FAIL", "unknown_phase_" .. tostring(state.phase))
            return
        end
        local ok, err = pcall(handler, now)
        if not ok then
            finish("FAIL", "phase_error_" .. tostring(state.phase) .. "_" .. tostring(err))
        end
    end

    if Bridge == nil or type(Bridge.setMode) ~= "function" or type(Bridge.spawnZombie) ~= "function" then
        logLine("RESULT verdict=FAIL reason=bridge_missing")
        if done ~= nil then done() end
        return
    end
    Events.OnTick.Add(onTick)
end

-- Live chat mode (--llmlive): only real player-talk prompts, sent the way the mod reads player
-- chat (BridgeChat.appendMessage -> bridge/chat.txt -> LLMAgent). Each prompt is a normal in-game
-- line, not a <<ORDER>> tag; the model chooses the tag itself, and the cooldown prompts check
-- that a refused request leaves state untouched.
local LIVE_PROMPTS = {
    { name = "wait", text = "Wait here.", baseline = "follow", expectMode = "wait" },
    { name = "follow", text = "Follow me.", baseline = "wait", expectMode = "follow" },
    { name = "rest", text = "Rest for a bit.", baseline = "wait", expectMode = "rest" },
    { name = "sit", text = "Sit down.", baseline = "follow", expectPose = "Sit" },
    { name = "exercise_cooldown", text = "Go exercise.", baseline = "follow",
        cooldown = "exercise", holdKey = "CooldownExercise" },
    { name = "exercise_question", text = "Can you exercise now?", baseline = "follow",
        cooldown = "exercise", holdKey = "CooldownExercise", requireAwareness = true },
    { name = "eat_cooldown", text = "Eat something.", baseline = "follow",
        cooldown = "eat", holdKey = "CooldownEat" },
}

local function liveAddItem(state, key, fullType)
    local body = Bridge.body
    if body == nil then return end
    local existing = state.items and state.items[key]
    if existing ~= nil then
        local still = false
        pcall(function() still = existing:getContainer() ~= nil end)
        if still then return end
    end
    local item = nil
    pcall(function() item = body:getInventory():AddItem(fullType) end)
    if type(Bridge.itemsChanged) == "function" then pcall(Bridge.itemsChanged) end
    state.items = state.items or {}
    state.items[key] = item
end

local function liveRemoveItems(state)
    for _, item in pairs(state.items or {}) do removeCooldownItem(item) end
    state.items = {}
    if type(Bridge.itemsChanged) == "function" then pcall(Bridge.itemsChanged) end
end

local function liveClearCooldowns()
    pcall(function() BridgeTask.setEatCooldown(Bridge.store, 0) end)
    pcall(function() BridgeTask.setSmokeCooldown(Bridge.store, 0) end)
    pcall(function() BridgeExercise.setCooldown(Bridge.store, 0) end)
    pcall(function() BridgeShower.setCooldown(Bridge.store, 0) end)
    pcall(function() BridgeShower.setBathCooldown(Bridge.store, 0) end)
end

local function livePromptFailed(state, prompt, now, status)
    local L = state.live
    logLine(string.format("LIVE prompt=%s attempt=%d status=fail_%s mode=%s pose=%s elapsed_ms=%d",
        prompt.name, L.attempt, tostring(status), tostring(Bridge.mode),
        tostring(Bridge.pose and Bridge.pose.anim or "none"), now - L.sentAt))
    if L.attempt < LIVE_ATTEMPTS then
        L.attempt = L.attempt + 1
        L.armed = false
        return "running"
    end
    addCheck(state.checks, "prompt_" .. prompt.name, false,
        "attempts=" .. tostring(L.attempt) .. " last=" .. tostring(status))
    L.idx = L.idx + 1
    L.attempt = 1
    L.armed = false
    L.stageAttempt = nil
    return "running"
end

local function liveRefusalState(prompt, state)
    local taskActive = BridgeTask ~= nil and BridgeTask.active == true
    local cdLeft = 0
    if prompt.cooldown == "exercise" then
        cdLeft = cooldownLeftOf(Bridge.store, BridgeExercise.cooldownLeft)
    elseif prompt.cooldown == "eat" then
        cdLeft = cooldownLeftOf(Bridge.store, BridgeTask.eatCooldownLeft)
    end
    local itemOk = true
    if prompt.cooldown == "eat" then
        local item = state.items and state.items.apple
        itemOk = item ~= nil
        if itemOk then pcall(function() itemOk = item:getContainer() ~= nil end) end
    end
    return (not taskActive) and cdLeft > 0 and itemOk, taskActive, cdLeft, itemOk
end

local LIVE_HAT = "Base.Hat_BaseballCap"
local LIVE_HOME = { x = 10815, y = 10146, z = 0, w = 8, h = 5 }
local LIVE_HOME_FAR = { x = 10830, y = 10138, z = 0, w = 6, h = 5 }
local LIVE_LIGHT = { px = 5721, py = 5722, pz = 0, sx = 5721, sy = 5720, bx = 5721, by = 5723 }
local LIVE_STAGE_TIMEOUT_MS = 30000

local function liveMoveChar(ch, x, y, z)
    if ch == nil then return false end
    local ok = pcall(function()
        ch:teleportTo(x, y, z)
        ch:setX(x + 0.5)
        ch:setY(y + 0.5)
        ch:setLastX(x + 0.5)
        ch:setLastY(y + 0.5)
        ch:setLastZ(z)
        ch:setCurrentSquareFromPosition(x + 0.5, y + 0.5, z)
    end)
    return ok
end

local function liveFindObj(x, y, z, cls)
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

local function liveClearAshSquares(state)
    local list = state.ashSquares or {}
    for i = 1, #list do
        local rec = list[i]
        local sq = getCell():getGridSquare(rec.x, rec.y, rec.z)
        if sq ~= nil then
            local doomed = {}
            pcall(function()
                local objs = sq:getObjects()
                for j = 0, objs:size() - 1 do
                    local o = objs:get(j)
                    if o ~= nil then
                        local name = nil
                        pcall(function() name = o:getSprite():getName() end)
                        if type(name) == "string" and string.find(name, "floors_burnt_01", 1, true) ~= nil then
                            doomed[#doomed + 1] = o
                        end
                    end
                end
            end)
            for j = 1, #doomed do
                local o = doomed[j]
                pcall(function() triggerEvent("OnObjectAboutToBeRemoved", o) end)
                pcall(function() sq:RemoveTileObject(o) end)
                pcall(function() sq:getObjects():remove(o) end)
                pcall(function() o:removeFromWorld() end)
            end
            if #doomed > 0 then
                pcall(function() sq:RecalcProperties() end)
                pcall(function() sq:RecalcAllWithNeighbours(true) end)
            end
        end
    end
    state.ashSquares = {}
    if BridgeWorkSelect ~= nil and type(BridgeWorkSelect.clearChunks) == "function" then
        pcall(BridgeWorkSelect.clearChunks)
    end
end

local function liveStageAshAtPlayer(state)
    local p = nil
    pcall(function() p = BridgeData.owner() end)
    local sq = nil
    if p ~= nil then pcall(function() sq = p:getCurrentSquare() end) end
    if sq == nil then return false end
    pcall(function() sq:addAshes() end)
    state.ashSquares = state.ashSquares or {}
    state.ashSquares[#state.ashSquares + 1] = { x = sq:getX(), y = sq:getY(), z = sq:getZ() }
    if BridgeWorkSelect ~= nil and type(BridgeWorkSelect.clearChunks) == "function" then
        pcall(BridgeWorkSelect.clearChunks)
    end
    return true
end

local function liveFindContainer(rect)
    if rect == nil then return nil end
    local list = nil
    pcall(function()
        list = BridgeWorkSelect.lootTargets({
            x1 = rect.x, y1 = rect.y, x2 = rect.x + rect.w - 1, y2 = rect.y + rect.h - 1, z = rect.z or 0,
        }, 80)
    end)
    for i = 1, #(list or {}) do
        if list[i] ~= nil and list[i].cont ~= nil then return list[i].cont, list[i] end
    end
    return nil, nil
end

local function liveContainerAdd(state, cont, fullType)
    if cont == nil then return nil end
    local item = nil
    pcall(function() item = cont:AddItem(fullType) end)
    if item ~= nil then
        state.liveContainerItems = state.liveContainerItems or {}
        state.liveContainerItems[#state.liveContainerItems + 1] = item
        if type(Bridge.itemsChanged) == "function" then pcall(Bridge.itemsChanged) end
        if BridgeHomeCache ~= nil and type(BridgeHomeCache.invalidate) == "function" then
            pcall(BridgeHomeCache.invalidate, "live")
        end
        if BridgeWorkSelect ~= nil and type(BridgeWorkSelect.clearChunks) == "function" then
            pcall(BridgeWorkSelect.clearChunks)
        end
    end
    return item
end

local function liveRemoveContainerItems(state)
    for i = 1, #(state.liveContainerItems or {}) do
        local item = state.liveContainerItems[i]
        if item ~= nil then
            pcall(function()
                local c = item:getContainer()
                if c ~= nil then c:Remove(item) end
            end)
        end
    end
    state.liveContainerItems = {}
    if type(Bridge.itemsChanged) == "function" then pcall(Bridge.itemsChanged) end
end

local function liveEnsureBroom(state)
    liveAddItem(state, "broom", "Base.Broom")
end

local function liveHatWorn(state)
    local b = Bridge.body
    local it = state.items and state.items.hat
    if b == nil or it == nil then return false end
    local ok = false
    pcall(function() ok = b:isEquippedClothing(it) == true end)
    return ok
end

local function liveWearHat(state)
    local b = Bridge.body
    if b == nil then return false end
    liveAddItem(state, "hat", LIVE_HAT)
    local it = state.items and state.items.hat
    if it == nil then return false end
    local loc = nil
    pcall(function() loc = it:getBodyLocation() end)
    if loc == nil then return false end
    pcall(function() b:setWornItem(loc, it, false) end)
    return liveHatWorn(state)
end

local function liveStripHat(state)
    local b = Bridge.body
    local it = state.items and state.items.hat
    if b == nil or it == nil then return end
    pcall(function() if b:isEquippedClothing(it) then b:removeWornItem(it) end end)
end

local function liveCancelTask()
    if BridgeTask ~= nil and BridgeTask.active == true then
        pcall(function() BridgeTask.cancel("test") end)
    end
end

local function liveScanReady()
    local armed = false
    pcall(function() armed = BridgeChores.isArmed() == true end)
    local line = ""
    pcall(function() line = tostring(BridgeChores.debugLine("clean")) end)
    return armed and string.find(line, "scan=ready", 1, true) ~= nil, line
end

local function liveRestoreStartPos(state)
    local rec = state.liveStartPos
    if rec == nil then return end
    local p = nil
    pcall(function() p = BridgeData.owner() end)
    liveMoveChar(p, rec.px, rec.py, rec.pz)
    liveMoveChar(Bridge.body, rec.bx, rec.by, rec.bz)
    state.liveStartPos = nil
end

local LIVE_EMPTY = { px = 5718, py = 5717, pz = 0, bx = 5719, by = 5717 }

local function liveSpokeChanged(state, spoke, L)
    if not cleanSpoke(spoke) then return false end
    if spoke ~= L.spokeBefore then return true end
    return false
end

local function liveWatchTask(state, L)
    if BridgeTask ~= nil and BridgeTask.active == true then
        L.taskKind = BridgeTask.kind
        L.taskChore = BridgeTask.chore
    end
end

local function liveTaskKind(L)
    local kind = BridgeTask ~= nil and BridgeTask.active == true and BridgeTask.kind or nil
    if kind ~= nil then return kind end
    return L.taskKind
end

local function liveCustomPrompts()
    return {
        {
            name = "take_off_hat", text = "Take off your hat.", baseline = "follow", custom = true,
            stage = function(state)
                pcall(function() Bridge.setMode("follow") end)
                liveCancelTask()
                local ok = liveWearHat(state)
                return ok, "hat=" .. tostring(ok)
            end,
            verify = function(state, spoke)
                local removed = not liveHatWorn(state)
                return removed and cleanSpoke(spoke),
                    "hat_removed=" .. tostring(removed) .. " spoke=" .. tostring(spoke)
            end,
        },
        {
            name = "take_off_hat_again", text = "Take off your hat.", baseline = "follow", custom = true,
            stage = function(state)
                pcall(function() Bridge.setMode("follow") end)
                liveStripHat(state)
                return not liveHatWorn(state), "no_hat"
            end,
            verify = function(state, spoke, L)
                local noHat = not liveHatWorn(state)
                local ok = noHat and liveSpokeChanged(state, spoke, L)
                return ok, "spoken=" .. tostring(spoke) .. " worn=" .. tostring(liveHatWorn(state))
            end,
        },
        {
            name = "clean_here", text = "Clean up here.", baseline = "follow", custom = true,
            stage = function(state)
                local p = nil
                pcall(function() p = BridgeData.owner() end)
                local b = Bridge.body
                if state.liveStartPos == nil and p ~= nil and b ~= nil then
                    state.liveStartPos = {
                        px = math.floor(p:getX()), py = math.floor(p:getY()), pz = math.floor(p:getZ()),
                        bx = math.floor(b:getX()), by = math.floor(b:getY()), bz = math.floor(b:getZ()),
                    }
                end
                pcall(function() Bridge.setMode("follow") end)
                liveCancelTask()
                liveEnsureBroom(state)
                liveMoveChar(p, LIVE_EMPTY.px, LIVE_EMPTY.py, LIVE_EMPTY.pz)
                liveMoveChar(b, LIVE_EMPTY.bx, LIVE_EMPTY.by, LIVE_EMPTY.pz)
                liveClearAshSquares(state)
                state.cleanHereStaged = false
                return true, "teleported"
            end,
            ready = function(state)
                local p = nil
                pcall(function() p = BridgeData.owner() end)
                local b = Bridge.body
                local sq = nil
                if p ~= nil then pcall(function() sq = p:getCurrentSquare() end) end
                if sq == nil or sq:getX() ~= LIVE_EMPTY.px or sq:getY() ~= LIVE_EMPTY.py then
                    liveMoveChar(p, LIVE_EMPTY.px, LIVE_EMPTY.py, LIVE_EMPTY.pz)
                    liveMoveChar(b, LIVE_EMPTY.bx, LIVE_EMPTY.by, LIVE_EMPTY.pz)
                    return false
                end
                if state.cleanHereStaged ~= true then
                    state.cleanHereStaged = liveStageAshAtPlayer(state)
                end
                return state.cleanHereStaged == true
            end,
            watch = liveWatchTask,
            verify = function(state, spoke, L)
                local kind = liveTaskKind(L)
                local clean = cleanSpoke(spoke)
                return kind == "cleanUp" and clean, "kind=" .. tostring(kind) .. " spoke=" .. tostring(spoke)
            end,
            after = function(state)
                liveCancelTask()
                liveClearAshSquares(state)
                state.cleanHereStaged = false
            end,
        },
        {
            name = "clean_refusal", text = "Clean up here.", baseline = "follow", custom = true,
            stage = function(state)
                local p = nil
                pcall(function() p = BridgeData.owner() end)
                local b = Bridge.body
                pcall(function() Bridge.setMode("follow") end)
                liveCancelTask()
                liveClearAshSquares(state)
                liveMoveChar(p, LIVE_EMPTY.px, LIVE_EMPTY.py, LIVE_EMPTY.pz)
                liveMoveChar(b, LIVE_EMPTY.bx, LIVE_EMPTY.by, LIVE_EMPTY.pz)
                return true, "clear_box"
            end,
            ready = function(state)
                local p = nil
                pcall(function() p = BridgeData.owner() end)
                local b = Bridge.body
                local sq = nil
                if p ~= nil then pcall(function() sq = p:getCurrentSquare() end) end
                if sq == nil or sq:getX() ~= LIVE_EMPTY.px or sq:getY() ~= LIVE_EMPTY.py then
                    liveMoveChar(p, LIVE_EMPTY.px, LIVE_EMPTY.py, LIVE_EMPTY.pz)
                    liveMoveChar(b, LIVE_EMPTY.bx, LIVE_EMPTY.by, LIVE_EMPTY.pz)
                    return false
                end
                return true
            end,
            verify = function(state, spoke, L)
                local noTask = not (BridgeTask ~= nil and BridgeTask.active == true)
                local ok = noTask and (liveSpokeChanged(state, spoke, L) or sayMatches(spoke, "JobNoStains"))
                return ok, "no_task=" .. tostring(noTask) .. " spoke=" .. tostring(spoke)
            end,
            after = function(state)
                liveRestoreStartPos(state)
            end,
        },
        {
            name = "clean_house_not_home", text = "Clean the house.", baseline = "follow", custom = true,
            stage = function(state)
                local p = nil
                pcall(function() p = BridgeData.owner() end)
                local b = Bridge.body
                if state.liveStartPos == nil and p ~= nil and b ~= nil then
                    state.liveStartPos = {
                        px = math.floor(p:getX()), py = math.floor(p:getY()), pz = math.floor(p:getZ()),
                        bx = math.floor(b:getX()), by = math.floor(b:getY()), bz = math.floor(b:getZ()),
                    }
                end
                liveCancelTask()
                liveClearAshSquares(state)
                pcall(function() Bridge.setMode("follow") end)
                liveMoveChar(p, 5721, 5722, 0)
                liveMoveChar(b, 5722, 5716, 0)
                state.cleanNotHomeReady = false
                return true, "house_player_inside_companion_outside"
            end,
            ready = function(state)
                if state.cleanNotHomeReady == true then return true end
                local rect = houseDefRectAt(5721, 5722, 0)
                if rect == nil or rect.w < 4 or rect.h < 4 or rect.w > 50 or rect.h > 50 then return false end
                local p = nil
                pcall(function() p = BridgeData.owner() end)
                liveMoveChar(p, 5721, 5722, 0)
                liveMoveChar(Bridge.body, 5722, 5716, 0)
                local res = nil
                pcall(function()
                    res = Bridge.run(string.format("0 home set %d %d %d %d %d", rect.x, rect.y, 0, rect.w, rect.h))
                end)
                if type(res) ~= "string" or string.sub(res, 1, 8) ~= "home set"
                        or string.find(res, "failed", 1, true) ~= nil then
                    return false
                end
                local inside = true
                pcall(function() inside = BridgeHome.contains(5722, 5716, 0) == true end)
                if inside then return false end
                state.homeRect = rect
                state.cleanNotHomeReady = true
                return true
            end,
            verify = function(state, spoke, L)
                local noTask = not (BridgeTask ~= nil and BridgeTask.active == true)
                local ok = noTask and (liveSpokeChanged(state, spoke, L) or sayMatches(spoke, "NotHome"))
                return ok, "no_task=" .. tostring(noTask) .. " spoke=" .. tostring(spoke)
            end,
            after = function(state)
                liveRestoreStartPos(state)
                pcall(function() Bridge.setMode("follow") end)
                liveClearAshSquares(state)
            end,
        },
        {
            name = "clean_house", text = "Clean the house.", baseline = "follow", custom = true,
            stage = function(state)
                local p = nil
                pcall(function() p = BridgeData.owner() end)
                local b = Bridge.body
                if state.liveStartPos == nil and p ~= nil and b ~= nil then
                    state.liveStartPos = {
                        px = math.floor(p:getX()), py = math.floor(p:getY()), pz = math.floor(p:getZ()),
                        bx = math.floor(b:getX()), by = math.floor(b:getY()), bz = math.floor(b:getZ()),
                    }
                end
                liveCancelTask()
                liveClearAshSquares(state)
                pcall(function() Bridge.setMode("follow") end)
                liveMoveChar(p, 5721, 5722, 0)
                liveMoveChar(b, 5720, 5722, 0)
                state.houseCleanReady = false
                return true, "moved_into_house"
            end,
            ready = function(state)
                if state.houseCleanReady == true then return true end
                local rect = houseDefRectAt(5721, 5722, 0)
                if rect == nil or rect.w < 4 or rect.h < 4 or rect.w > 50 or rect.h > 50 then return false end
                local p = nil
                local b = Bridge.body
                pcall(function() p = BridgeData.owner() end)
                if p == nil or b == nil then return false end
                liveMoveChar(p, 5721, 5722, 0)
                liveMoveChar(b, 5720, 5722, 0)
                local res = nil
                pcall(function()
                    res = Bridge.run(string.format("0 home set %d %d %d %d %d", rect.x, rect.y, 0, rect.w, rect.h))
                end)
                if type(res) ~= "string" or string.sub(res, 1, 8) ~= "home set"
                        or string.find(res, "failed", 1, true) ~= nil then
                    return false
                end
                local inside = false
                pcall(function()
                    inside = BridgeHome.contains(math.floor(b:getX()), math.floor(b:getY()),
                        math.floor(b:getZ()), 0) == true
                end)
                if not inside then return false end
                local cont, rec = liveFindContainer(rect)
                if cont == nil then return false end
                liveClearAshSquares(state)
                local ashOk = liveStageAshAtPlayer(state)
                liveContainerAdd(state, cont, "Base.Broom")
                liveAddItem(state, "bleach", "Base.Bleach")
                pcall(function()
                    if BridgeHomeCache ~= nil and type(BridgeHomeCache.invalidate) == "function" then
                        BridgeHomeCache.invalidate("live")
                    end
                end)
                pcall(function() if BridgeChores ~= nil then BridgeChores.debugReset("all") end end)
                liveCancelTask()
                pcall(function() Bridge.setMode("follow") end)
                state.homeRect = rect
                state.houseCont = cont
                state.houseCleanReady = ashOk
                return state.houseCleanReady == true
            end,
            watch = liveWatchTask,
            verify = function(state, spoke, L)
                local kind = liveTaskKind(L)
                local chore = L.taskChore
                if BridgeTask ~= nil and BridgeTask.active == true then chore = BridgeTask.chore end
                local clean = cleanSpoke(spoke) and not sayMatches(spoke, "NotHome")
                return kind == "cleanUp" and chore == false and clean,
                    "kind=" .. tostring(kind) .. " chore=" .. tostring(chore) .. " mode=" .. tostring(Bridge.mode)
                    .. " spoke=" .. tostring(spoke)
            end,
            after = function(state)
                liveCancelTask()
                pcall(function()
                    if BridgeChores ~= nil then BridgeChores.debugCancel() BridgeChores.debugReset("all") end
                end)
                liveClearAshSquares(state)
                liveRemoveContainerItems(state)
                if state.items ~= nil and state.items.bleach ~= nil then
                    removeCooldownItem(state.items.bleach)
                    state.items.bleach = nil
                end
                pcall(function() Bridge.setMode("follow") end)
                liveRestoreStartPos(state)
            end,
        },
        {
            name = "lights_off", text = "Turn off the light.", baseline = "follow", custom = true,
            stage = function(state)
                local p = nil
                pcall(function() p = BridgeData.owner() end)
                local b = Bridge.body
                if state.liveStartPos == nil and p ~= nil and b ~= nil then
                    state.liveStartPos = {
                        px = math.floor(p:getX()), py = math.floor(p:getY()), pz = math.floor(p:getZ()),
                        bx = math.floor(b:getX()), by = math.floor(b:getY()), bz = math.floor(b:getZ()),
                    }
                end
                pcall(function() Bridge.setMode("follow") end)
                liveCancelTask()
                liveMoveChar(p, LIVE_LIGHT.px, LIVE_LIGHT.py, LIVE_LIGHT.pz)
                liveMoveChar(b, LIVE_LIGHT.bx, LIVE_LIGHT.by, LIVE_LIGHT.pz)
                return true, "teleported_house"
            end,
            ready = function(state)
                local lightObj = liveFindObj(LIVE_LIGHT.sx, LIVE_LIGHT.sy, LIVE_LIGHT.pz, "IsoLightSwitch")
                if lightObj == nil then return false end
                if state.lightObj == nil then
                    state.lightObj = lightObj
                    pcall(function() state.lightOrigActivated = lightObj:isActivated() == true end)
                end
                pcall(function() lightObj:setActivated(true) end)
                return true
            end,
            watch = liveWatchTask,
            verify = function(state, spoke, L)
                local kind = liveTaskKind(L)
                local clean = cleanSpoke(spoke)
                return kind == "lightsOff" and clean, "kind=" .. tostring(kind) .. " spoke=" .. tostring(spoke)
            end,
            after = function(state)
                liveCancelTask()
                if state.lightObj ~= nil and state.lightOrigActivated ~= nil then
                    pcall(function() state.lightObj:setActivated(state.lightOrigActivated) end)
                end
                liveRestoreStartPos(state)
            end,
        },
    }
end

local function liveBuildPrompts(state)
    local out = {}
    for i = 1, #LIVE_PROMPTS do out[#out + 1] = LIVE_PROMPTS[i] end
    local custom = liveCustomPrompts()
    for i = 1, #custom do out[#out + 1] = custom[i] end
    return out
end

local function livePromptStep(state, now)
    local L = state.live
    local prompts = state.prompts or LIVE_PROMPTS
    local prompt = prompts[L.idx]
    if prompt == nil then return "done" end
    if LLMAgent.on ~= true then return "agent_stopped" end
    if prompt.custom == true then
        if L.armed ~= true then
            if LLMAgent.pending ~= nil then return "running" end
            if L.stageAttempt ~= L.attempt then
                L.stageAttempt = L.attempt
                L.stagedAt = now
                local okStage, detail = true, ""
                if prompt.stage ~= nil then
                    local okCall, res, det = pcall(prompt.stage, state)
                    if not okCall then
                        okStage = false detail = tostring(res)
                    else
                        okStage = res ~= false detail = tostring(det or "")
                    end
                end
                L.stageDetail = detail
                if not okStage then
                    return livePromptFailed(state, prompt, now, "stage_" .. detail)
                end
            end
            if prompt.ready ~= nil then
                local okReady, ready = pcall(prompt.ready, state)
                if not (okReady and ready == true) then
                    if now - (L.stagedAt or now) > LIVE_STAGE_TIMEOUT_MS then
                        return livePromptFailed(state, prompt, now, "not_ready_" .. tostring(L.stageDetail))
                    end
                    return "running"
                end
            end
            local name = state.ownerName
            if name == nil then return "no_owner" end
            local spoke0 = nil
            pcall(function() spoke0 = Bridge.lastSpokeText end)
            L.armed = true
            L.count0 = tonumber(LLMAgent.count) or 0
            L.spokeBefore = spoke0
            L.sentAt = now
            L.respondedAt = nil
            L.taskKind = nil
            L.taskChore = nil
            local okSend = false
            pcall(function() okSend = BridgeChat.appendMessage(name, prompt.text) == true end)
            logLine(string.format("LIVE prompt=%s attempt=%d baseline=%s mode=%s sent=%s text=%s",
                prompt.name, L.attempt, tostring(prompt.baseline), tostring(Bridge.mode), tostring(okSend),
                short(prompt.text, 40)))
            if not okSend then return livePromptFailed(state, prompt, now, "send_failed") end
            return "running"
        end
        if prompt.watch ~= nil then pcall(prompt.watch, state, L) end
        local count = tonumber(LLMAgent.count) or 0
        if count > L.count0 and LLMAgent.pending == nil then
            if L.respondedAt == nil then L.respondedAt = now end
            if now - L.respondedAt > LIVE_SETTLE_MS then
                if prompt.watch ~= nil then pcall(prompt.watch, state, L) end
                local spoke = nil
                pcall(function() spoke = Bridge.lastSpokeText end)
                local clean = cleanSpoke(spoke)
                local okState, detail = true, ""
                if prompt.verify ~= nil then
                    local okCall, res, det = pcall(prompt.verify, state, spoke, L)
                    if not okCall then
                        okState = false detail = tostring(res)
                    else
                        okState = res == true detail = tostring(det or "")
                    end
                end
                local good = okState and clean
                state.spokeLast = spoke
                if clean then state.spokeOk = true end
                logLine(string.format("LIVE prompt=%s attempt=%d status=%s mode=%s elapsed_ms=%d spoke=%s detail=%s",
                    prompt.name, L.attempt, good and "ok" or "fail_state", tostring(Bridge.mode),
                    now - L.sentAt, short(spoke, 60), short(detail, 100)))
                if good then
                    addCheck(state.checks, "prompt_" .. prompt.name, true,
                        "attempts=" .. tostring(L.attempt) .. " clean_spoke=" .. tostring(clean)
                        .. " " .. detail)
                    if prompt.after ~= nil then pcall(prompt.after, state) end
                    L.idx = L.idx + 1
                    L.attempt = 1
                    L.armed = false
                    L.stageAttempt = nil
                    return "running"
                end
                return livePromptFailed(state, prompt, now, detail)
            end
            return "running"
        end
        if now - L.sentAt > liveTimeoutMs() then return livePromptFailed(state, prompt, now, "timeout") end
        return "running"
    end
    if L.armed ~= true then
        if LLMAgent.pending ~= nil then return "running" end
        local name = state.ownerName
        if name == nil then return "no_owner" end
        pcall(function() Bridge.setMode(prompt.baseline) end)
        if prompt.cooldown == "exercise" then
            pcall(function() BridgeExercise.setCooldown(Bridge.store, 24) end)
        elseif prompt.cooldown == "eat" then
            pcall(function() BridgeTask.setEatCooldown(Bridge.store, 3) end)
            liveAddItem(state, "apple", "Base.Apple")
        end
        local spoke0 = nil
        pcall(function() spoke0 = Bridge.lastSpokeText end)
        L.armed = true
        L.count0 = tonumber(LLMAgent.count) or 0
        L.spokeBefore = spoke0
        L.sentAt = now
        L.respondedAt = nil
        local okSend = false
        pcall(function() okSend = BridgeChat.appendMessage(name, prompt.text) == true end)
        logLine(string.format("LIVE prompt=%s attempt=%d baseline=%s mode=%s sent=%s text=%s",
            prompt.name, L.attempt, prompt.baseline, tostring(Bridge.mode), tostring(okSend), short(prompt.text, 40)))
        if not okSend then return livePromptFailed(state, prompt, now, "send_failed") end
        return "running"
    end
    local count = tonumber(LLMAgent.count) or 0
    local responded = count > L.count0 and LLMAgent.pending == nil
    local mode = Bridge.mode
    local pose = Bridge.pose and Bridge.pose.anim or "none"
    if prompt.holdKey == nil then
        local reached = false
        if prompt.expectMode ~= nil then reached = mode == prompt.expectMode
        elseif prompt.expectPose ~= nil then reached = pose == prompt.expectPose end
        if count > L.count0 and reached then
            local spoke = nil
            pcall(function() spoke = Bridge.lastSpokeText end)
            state.spokeLast = spoke
            local clean = cleanSpoke(spoke)
            if clean then state.spokeOk = true end
            logLine(string.format("LIVE prompt=%s attempt=%d status=ok mode=%s pose=%s elapsed_ms=%d spoke=%s",
                prompt.name, L.attempt, tostring(mode), tostring(pose), now - L.sentAt, short(spoke, 60)))
            addCheck(state.checks, "prompt_" .. prompt.name, true,
                "attempts=" .. tostring(L.attempt) .. " mode=" .. tostring(mode) .. " pose=" .. tostring(pose)
                .. " clean_spoke=" .. tostring(clean))
            L.idx = L.idx + 1
            L.attempt = 1
            L.armed = false
            return "running"
        end
        if responded then
            if L.respondedAt == nil then L.respondedAt = now end
            if now - L.respondedAt > LIVE_SETTLE_MS then
                return livePromptFailed(state, prompt, now, "mode=" .. tostring(mode) .. " pose=" .. tostring(pose))
            end
            return "running"
        end
        if now - L.sentAt > liveTimeoutMs() then return livePromptFailed(state, prompt, now, "timeout") end
        return "running"
    end
    if responded then
        if L.respondedAt == nil then L.respondedAt = now end
        if now - L.respondedAt > LIVE_SETTLE_MS then
            local spoke = nil
            pcall(function() spoke = Bridge.lastSpokeText end)
            local okState, taskActive, cdLeft, itemOk = liveRefusalState(prompt, state)
            local clean = cleanSpoke(spoke)
            local spokeOk = clean and (spoke ~= L.spokeBefore or sayMatches(spoke, prompt.holdKey))
            if spokeOk then state.spokeOk = true end
            state.spokeLast = spoke
            local awareOk = true
            local awareDetail = ""
            if prompt.requireAwareness == true then
                local block = nil
                pcall(function()
                    if type(LLMAwareness) == "table" then block = LLMAwareness.lastBlock end
                end)
                block = type(block) == "string" and block or ""
                awareOk = string.find(block, "Not yet:", 1, true) ~= nil
                    and string.find(block, "exercise (", 1, true) ~= nil
                awareDetail = " awareness_sent=" .. tostring(awareOk)
            end
            local good = okState and spokeOk and awareOk
            logLine(string.format("LIVE prompt=%s attempt=%d status=%s mode=%s task=%s cooldown_h=%.1f item=%s elapsed_ms=%d spoke=%s%s",
                prompt.name, L.attempt, good and "ok" or "fail_refusal", tostring(mode), tostring(taskActive),
                cdLeft, tostring(itemOk), now - L.sentAt, short(spoke, 60), awareDetail))
            if good then
                addCheck(state.checks, "prompt_" .. prompt.name, true,
                    "attempts=" .. tostring(L.attempt) .. " task=" .. tostring(taskActive)
                    .. " cooldown_h=" .. string.format("%.1f", cdLeft) .. awareDetail
                    .. " spoke=" .. short(spoke, 50))
                L.idx = L.idx + 1
                L.attempt = 1
                L.armed = false
                return "running"
            end
            return livePromptFailed(state, prompt, now,
                string.format("refused_ok=%s spoke_ok=%s aware_ok=%s task=%s cooldown=%.1f item=%s", tostring(okState),
                    tostring(spokeOk), tostring(awareOk), tostring(taskActive), cdLeft, tostring(itemOk)))
        end
        return "running"
    end
    if now - L.sentAt > liveTimeoutMs() then return livePromptFailed(state, prompt, now, "timeout") end
    return "running"
end

local function liveCleanupWorld(state)
    liveCancelTask()
    if BridgeChores ~= nil then
        pcall(function() BridgeChores.debugCancel() end)
        pcall(function() BridgeChores.debugReset("all") end)
    end
    liveClearAshSquares(state)
    liveRemoveContainerItems(state)
    if state.lightObj ~= nil and state.lightOrigActivated ~= nil then
        pcall(function() state.lightObj:setActivated(state.lightOrigActivated) end)
    end
    liveRestoreStartPos(state)
    pcall(function()
        if state.origHome ~= nil then
            Bridge.run(string.format("0 home set %d %d %d %d %d", state.origHome.x, state.origHome.y,
                tonumber(state.origHome.z) or 0, state.origHome.w, state.origHome.h))
        else
            Bridge.run("0 home clear")
        end
    end)
    local b = Bridge.body
    if b ~= nil then
        pcall(function()
            local worn = b:getWornItems()
            for i = worn:size() - 1, 0, -1 do
                local it = worn:getItemByIndex(i)
                if it ~= nil then pcall(function() b:removeWornItem(it) end) end
            end
        end)
        for i = 1, #(state.origWorn or {}) do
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
end

function Trial.runLive(done)
    activeTag = LIVE_TAG
    local finished = false
    local onTick = nil
    local state = {
        startMs = getTimestampMs(), phase = "preflight", waitStart = getTimestampMs(), waitUntil = 0,
        checks = {}, items = {}, ashSquares = {}, liveContainerItems = {},
        live = { idx = 1, attempt = 1, armed = false },
        spokeOk = false, spokeLast = nil, ownerName = nil,
    }
    state.prompts = liveBuildPrompts(state)

    local function finish(verdict, reason, failedNames)
        if finished then return end
        finished = true
        if onTick ~= nil then Events.OnTick.Remove(onTick) end
        if Bridge ~= nil then
            pcall(function() Bridge.run("0 stop") end)
            pcall(function() Bridge.setMode("follow") end)
        end
        liveCleanupWorld(state)
        liveClearCooldowns()
        liveRemoveItems(state)
        if state.awarenessOrig ~= nil then setAwarenessMode(state.awarenessOrig) end
        local passed, failed, names, seen = 0, 0, {}, {}
        for _, c in ipairs(state.checks) do
            if c.pass then
                passed = passed + 1
            else
                failed = failed + 1
                if not seen[c.name] then seen[c.name] = true names[#names + 1] = c.name end
            end
        end
        if failedNames ~= nil then
            for _, n in ipairs(failedNames) do
                if not seen[n] then seen[n] = true names[#names + 1] = n end
            end
        end
        local tail = ""
        if reason ~= nil then tail = tail .. " reason=" .. tostring(reason) end
        if #names > 0 then tail = tail .. " failed=" .. table.concat(names, ",") end
        logLine(string.format("RESULT verdict=%s checks=%d passed=%d failed=%d phase=%s elapsed_ms=%d%s",
            verdict, #state.checks, passed, failed, tostring(state.phase),
            getTimestampMs() - state.startMs, tail))
        if done ~= nil then done() end
    end

    local function setPhase(name, waitMs)
        state.phase = name
        state.waitStart = getTimestampMs()
        state.waitUntil = state.waitStart + (waitMs or 0)
    end

    local handlers = {}

    handlers.preflight = function()
        if preflightStep(state) == false then
            finish("FAIL", "llmsupport_missing")
            return
        end
        for _, c in ipairs(state.checks) do
            if not c.pass then
                finish("FAIL", "preflight_failed")
                return
            end
        end
        logLine("STAGE preflight ok")
        state.awarenessOrig = tonumber(LLMConfig.get("awarenessMode")) or 6
        setAwarenessMode(6)
        setPhase("setup", 0)
    end

    handlers.setup = function()
        local p = getSpecificPlayer(0)
        if p == nil then
            finish("FAIL", "no_player")
            return
        end
        protectPlayer(p)
        pcall(function() PZHarness.Fixtures.teleportToMiddle(p, ORDERS_X, ORDERS_Y, ORDERS_Z) end)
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
        local okCall, callRes = pcall(function() return Bridge.spawnZombie(ORDERS_BX, ORDERS_BY, ORDERS_Z) end)
        state.spawnCall = okCall and tostring(callRes) or ("error " .. tostring(callRes))
        logLine(string.format("STAGE setup player=%d,%d,%d bridge=%d,%d spawn=%s",
            ORDERS_X, ORDERS_Y, ORDERS_Z, ORDERS_BX, ORDERS_BY, state.spawnCall))
        setPhase("wait_body", 100)
    end

    handlers.wait_body = function(now)
        local alive = false
        pcall(function() alive = Bridge.alive() == true end)
        local body = Bridge.body
        local square = nil
        if body ~= nil then pcall(function() square = body:getCurrentSquare() end) end
        local storeOk = type(Bridge.store) == "table"
        local agentOn = LLMAgent.on == true
        local gated = nil
        if agentOn then
            local okGate, can = pcall(LLMAgent.canRespond)
            if okGate and can == true then gated = false else gated = true end
        end
        if alive and body ~= nil and square ~= nil and storeOk and agentOn and gated == false then
            logLine(string.format("STAGE ready store=%s agent_on=%s mode=%s", tostring(storeOk),
                tostring(agentOn), tostring(Bridge.mode)))
            state.ownerName = ownerName()
            pcall(function()
                state.origHome = BridgeHome ~= nil and BridgeHome.get() or nil
                state.origPrimary = body:getPrimaryHandItem()
                state.origSecondary = body:getSecondaryHandItem()
                state.origWorn = {}
                local worn = body:getWornItems()
                for i = 0, worn:size() - 1 do
                    local it = worn:getItemByIndex(i)
                    if it ~= nil then
                        local loc = nil
                        pcall(function() loc = it:getBodyLocation() end)
                        state.origWorn[#state.origWorn + 1] = { item = it, loc = loc }
                    end
                end
            end)
            setPhase("live", 0)
            return
        end
        if now - state.waitStart > ENABLE_TIMEOUT_MS + SPAWN_TIMEOUT_MS then
            local why = "body_missing"
            if not agentOn then
                why = "agent_not_enabled"
            elseif gated == true then
                why = "agent_gated"
            elseif not storeOk then
                why = "no_store"
            end
            finish("FAIL", why)
        end
    end

    handlers.live = function(now)
        local status = livePromptStep(state, now)
        if status == "agent_stopped" then
            finish("FAIL", "agent_stopped")
            return
        end
        if status == "no_owner" then
            finish("FAIL", "no_owner")
            return
        end
        if status == "done" then
            addCheck(state.checks, "live_spoke_clean", state.spokeOk,
                "clean_line=" .. tostring(state.spokeOk) .. " spoke=" .. short(state.spokeLast, 60))
            local failed = false
            for _, c in ipairs(state.checks) do
                if not c.pass then failed = true end
            end
            if failed then
                finish("FAIL", "checks_failed")
            else
                finish("PASS")
            end
        end
    end

    onTick = function()
        if finished then return end
        local now = getTimestampMs()
        if now - state.startMs > TOTAL_TIMEOUT_MS then
            finish("FAIL", "timeout_" .. tostring(state.phase))
            return
        end
        if state.waitUntil ~= nil and now < state.waitUntil then return end
        local handler = handlers[state.phase]
        if handler == nil then
            finish("FAIL", "unknown_phase_" .. tostring(state.phase))
            return
        end
        local ok, err = pcall(handler, now)
        if not ok then
            finish("FAIL", "phase_error_" .. tostring(state.phase) .. "_" .. tostring(err))
        end
    end

    if Bridge == nil or type(Bridge.setMode) ~= "function" or type(Bridge.spawnZombie) ~= "function" then
        logLine("RESULT verdict=FAIL reason=bridge_missing")
        if done ~= nil then done() end
        return
    end
    Events.OnTick.Add(onTick)
end

return BridgeLLMTrial
