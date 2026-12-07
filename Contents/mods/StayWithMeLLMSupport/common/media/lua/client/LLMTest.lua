LLMTest = LLMTest or {}
LLMTest.pending = nil
LLMTest.bridgeNum = nil
LLMTest.bridgeAt = 0

local function inGame()
    local ok = false
    pcall(function()
        ok = MainScreen ~= nil and MainScreen.instance ~= nil and MainScreen.instance.inGame == true
    end)
    return ok
end

local function player()
    local p = nil
    pcall(function() p = getPlayer() end)
    if p == nil then pcall(function() p = getSpecificPlayer(0) end) end
    return p
end

local function report(msg, good, popup)
    print("[LLM] " .. tostring(msg))
    pcall(function() BridgeChat.addLine("LLM", tostring(msg), 0.6, 0.9, 0.6) end)
    if popup ~= true then return end
    if not inGame() then return end
    if BridgeWarn ~= nil and type(BridgeWarn.show) == "function" then
        local shown = pcall(BridgeWarn.show, tostring(msg))
        if shown then return end
    end
    local p = player()
    if p ~= nil then
        pcall(function()
            if good then
                HaloTextHelper.addGoodText(p, tostring(msg))
            else
                HaloTextHelper.addBadText(p, tostring(msg))
            end
        end)
    end
end

function LLMTest.connection()
    local api = LLMConfig.class()
    if api == nil or type(api.test) ~= "function" then
        report("Connection test unavailable: LLM class not loaded", false, true)
        return
    end
    LLMAgent.configure()
    LLMTest.pending = api.test()
    report("Connection test requested", true, false)
end

function LLMTest.onResult(id, ok, text)
    if id ~= LLMTest.pending then return end
    LLMTest.pending = nil
    local msg
    local good = ok == "1"
    if good then
        msg = "Connection OK: " .. tostring(text)
    else
        msg = "Connection failed: " .. tostring(text)
    end
    report(msg, good, true)
end

function LLMTest.bridge()
    LLMTest.bridgeNum = LLMBridge.append("say LLM bridge test")
    pcall(function() LLMTest.bridgeAt = getTimestampMs() end)
    if LLMTest.bridgeNum == nil then
        report("Bridge test failed: could not write in.txt", false, true)
    else
        report("Bridge test command " .. tostring(LLMTest.bridgeNum) .. " sent", true, false)
    end
end

function LLMTest.tick()
    if LLMTest.bridgeNum == nil then return end
    local now = 0
    pcall(function() now = getTimestampMs() end)
    if now - LLMTest.bridgeAt < 1000 then return end
    local found = LLMBridge.readResult(LLMTest.bridgeNum)
    if found == nil then return end
    report("Bridge test result: " .. tostring(found), true, true)
    LLMTest.bridgeNum = nil
end

Events.OnTick.Add(LLMTest.tick)

function LLMTest.resetPrompt()
    local def = LLMConfig.defaults.systemPrompt
    if type(def) ~= "string" or def == "" then
        report("Reset failed: no default prompt", false, true)
        return
    end
    local decoded = string.gsub(def, "\\n", "\n")
    local session = false
    if LLMStore ~= nil and type(LLMStore.writeSettings) == "function" then
        pcall(LLMStore.init)
        if LLMStore.dir ~= nil then
            session = true
            pcall(LLMStore.writeSettings, {
                model = LLMConfig.get("model"),
                temperature = LLMConfig.get("temperature"),
                maxTokens = LLMConfig.get("maxTokens"),
                systemPrompt = decoded,
            })
        end
    end
    if not session then
        local opts = nil
        pcall(function() opts = PZAPI.ModOptions:getOptions(LLMConfig.MOD_ID) end)
        if opts == nil then
            report("Reset failed: options not loaded", false, true)
            return
        end
        local opt = nil
        pcall(function() opt = opts:getOption("systemPrompt") end)
        if opt == nil then
            report("Reset failed: prompt option missing", false, true)
            return
        end
        pcall(function() opt:setValue(def) end)
        pcall(function() PZAPI.ModOptions:save() end)
    end
    LLMConfig.refresh()
    report("System prompt reset to default.", true, true)
end