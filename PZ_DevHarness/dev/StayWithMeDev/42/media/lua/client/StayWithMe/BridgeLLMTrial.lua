BridgeLLMTrial = BridgeLLMTrial or {}
local Trial = BridgeLLMTrial

-- Dev-only harness mode (--llmorders): deterministic catalog/prompt/parser checks, dispatch of
-- every LLMOrders token through the real Bridge command path, and live LLM probes that prove an
-- ordinary owner chat line can trigger one order through LLMAgent. Requires StayWithMeLLMSupport:
-- dev/run-debug-client.sh loads it and seeds the player's ModOptions into the cache for this mode.
local TAG = "BRIDGE_LLM_ORDERS"
local PLAYER_X, PLAYER_Y, PLAYER_Z = 10817, 10148, 0
local BRIDGE_X, BRIDGE_Y = 10821, 10148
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
    local mapOk, allowedOk = true, true
    local missing, offenders = {}, {}
    for i = 1, #defs do
        local def = defs[i]
        local got = LLMOrders.commandFor(def.token)
        if got ~= def.cmd then mapOk = false missing[#missing + 1] = tostring(def.token) end
        local word = firstWord(def.cmd)
        if safe[word] ~= true then allowedOk = false offenders[#offenders + 1] = word end
    end
    addCheck(checks, "catalog_size", #defs > 0, "tokens=" .. #defs)
    addCheck(checks, "catalog_map", mapOk,
        mapOk and ("all " .. #defs .. " tokens map") or ("bad=" .. table.concat(missing, ",")))
    addCheck(checks, "catalog_safe_allowed", allowedOk,
        allowedOk and "all first words in SAFE_COMMANDS" or ("blocked=" .. table.concat(offenders, ",")))
    addCheck(checks, "safe_car", safe["car"] == true, "Bridge.CFG.SAFE_COMMANDS.car=" .. tostring(safe["car"]))
end

local function promptChecks(checks)
    local defs = LLMOrders.DEFS or {}
    local block = nil
    pcall(function() block = LLMOrders.block() end)
    if type(block) ~= "string" then block = "" end
    local missingTok = {}
    for i = 1, #defs do
        if string.find(block, defs[i].token .. " (", 1, true) == nil then
            missingTok[#missingTok + 1] = defs[i].token
        end
    end
    local syntaxOk = string.find(block, "<<ORDER", 1, true) ~= nil
    addCheck(checks, "prompt_block", syntaxOk and #missingTok == 0,
        "syntax=" .. tostring(syntaxOk) .. " tokens=" .. #defs
        .. (#missingTok > 0 and (" missing=" .. table.concat(missingTok, ",")) or ""))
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
        state.spawnCall = okCall and tostring(callRes) or ("error " .. tostring(callRes))
        logLine(string.format("STAGE setup player=%d,%d,%d bridge=%d,%d spawn=%s",
            PLAYER_X, PLAYER_Y, PLAYER_Z, BRIDGE_X, BRIDGE_Y, state.spawnCall))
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

local function livePromptStep(state, now)
    local L = state.live
    local prompt = LIVE_PROMPTS[L.idx]
    if prompt == nil then return "done" end
    if LLMAgent.on ~= true then return "agent_stopped" end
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

function Trial.runLive(done)
    activeTag = LIVE_TAG
    local finished = false
    local onTick = nil
    local state = {
        startMs = getTimestampMs(), phase = "preflight", waitStart = getTimestampMs(), waitUntil = 0,
        checks = {}, items = {}, live = { idx = 1, attempt = 1, armed = false },
        spokeOk = false, spokeLast = nil, ownerName = nil,
    }

    local function finish(verdict, reason, failedNames)
        if finished then return end
        finished = true
        if onTick ~= nil then Events.OnTick.Remove(onTick) end
        if Bridge ~= nil then
            pcall(function() Bridge.run("0 stop") end)
            pcall(function() Bridge.setMode("follow") end)
        end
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
        state.spawnCall = okCall and tostring(callRes) or ("error " .. tostring(callRes))
        logLine(string.format("STAGE setup player=%d,%d,%d bridge=%d,%d spawn=%s",
            PLAYER_X, PLAYER_Y, PLAYER_Z, BRIDGE_X, BRIDGE_Y, state.spawnCall))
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
