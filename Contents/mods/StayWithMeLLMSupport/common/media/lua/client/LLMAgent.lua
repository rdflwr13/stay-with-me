LLMAgent = LLMAgent or {}
LLMAgent.pending = nil
LLMAgent.pendingText = nil
LLMAgent.lastSeq = 0
LLMAgent.lastAt = 0
LLMAgent.count = 0
LLMAgent.on = false
LLMAgent.frame = 0

local TICK_EVERY = 10
local CONFIG_EVERY = 30

local DEFAULT_SYSTEM = "You are %s, a survivor in Project Zomboid. Reply in one short sentence, in character. No logs, numbers, coordinates, or narration."

local function systemPrompt(name)
    local text = LLMConfig.get("systemPrompt")
    if type(text) ~= "string" or text == "" then text = DEFAULT_SYSTEM end
    local ok, out = pcall(string.format, text, name)
    if ok and type(out) == "string" and out ~= "" then return out end
    local safe = string.gsub(text, "%%s", function() return name end)
    safe = string.gsub(safe, "%%%%", "%%")
    if safe == "" then return string.format(DEFAULT_SYSTEM, name) end
    return safe
end

function LLMAgent.configure()
    local api = LLMConfig.class()
    if api == nil or type(api.configure) ~= "function" then return false end
    api.configure(tonumber(LLMConfig.get("provider")) or 1, LLMConfig.host(),
        tostring(LLMConfig.get("model") or ""), tostring(LLMConfig.get("apiKey") or ""),
        tonumber(LLMConfig.get("timeout")) or 30)
    return true
end

function LLMAgent.name()
    local name = nil
    pcall(function() name = BridgeChat.companionName() end)
    if type(name) ~= "string" or name == "" then name = "the companion" end
    return name
end

function LLMAgent.enable()
    LLMAgent.on = true
    LLMAgent.pending = nil
    LLMAgent.count = 0
    LLMStore.init()
    LLMAgent.configure()
    LLMBridge.quiet(true)
    LLMBridge.diagOn()
    local _, max = LLMBridge.readChat(0)
    LLMAgent.lastSeq = max or 0
    print("[LLM] enabled, chat seq " .. tostring(LLMAgent.lastSeq) .. ", store " .. tostring(LLMStore.dir))
end

function LLMAgent.disable()
    LLMAgent.on = false
    LLMAgent.pending = nil
    LLMBridge.quiet(false)
    print("[LLM] disabled")
end

function LLMAgent.onResult(id, ok, text)
    if id ~= LLMAgent.pending then return end
    local asked = LLMAgent.pendingText
    LLMAgent.pending = nil
    LLMAgent.pendingText = nil
    if ok == "1" and type(text) == "string" and text ~= "" then
        text = string.gsub(text, "[\r\n]+", " ")
        text = string.gsub(text, "^%s+", "")
        text = string.gsub(text, "%s+$", "")
        text = string.gsub(text, "^%s*You%s*%[D%d+%s+%d+:%d+%]%s*:?%s*", "")
        text = string.gsub(text, "^%s*You%s*:%s*", "")
        text = string.gsub(text, "^%s*user%s*%[D%d+%s+%d+:%d+%]%s*:?%s*", "")
        text = string.gsub(text, "^%s*user%s*:%s*", "")
        if #text > 300 then text = string.sub(text, 1, 300) end
        if text ~= "" then
            LLMBridge.say(text)
            if asked ~= nil and LLMStore.dir ~= nil then
                pcall(LLMStore.addTurn, asked, text)
            end
        end
    else
        print("[LLM] request failed: " .. tostring(text))
    end
end

function LLMAgent.tick()
    LLMAgent.frame = LLMAgent.frame + 1
    if LLMAgent.frame % TICK_EVERY ~= 0 then return end

    if LLMAgent.frame % CONFIG_EVERY == 0 then
        local want = LLMConfig.get("enabled") == true
        if want and not LLMAgent.on then LLMAgent.enable() end
        if not want and LLMAgent.on then LLMAgent.disable() end
    end

    local api = LLMConfig.class()
    if api == nil or type(api.poll) ~= "function" then return end
    local r = api.poll()
    if r ~= nil then
        local id, ok, text = string.match(r, "^([^|]*)|([^|]*)|(.*)$")
        if id ~= nil then
            if string.sub(id, 1, 5) == "test-" then
                if type(LLMTest) == "table" and type(LLMTest.onResult) == "function" then
                    LLMTest.onResult(id, ok, text)
                end
            else
                LLMAgent.onResult(id, ok, text)
            end
        end
        return
    end

    if not LLMAgent.on then return end
    if LLMAgent.pending ~= nil then return end
    if LLMAgent.count >= (tonumber(LLMConfig.get("sessionLimit")) or 100) then return end

    local now = getTimestampMs()
    if now - LLMAgent.lastAt < 1500 then return end

    local lines, max = LLMBridge.readChat(LLMAgent.lastSeq)
    LLMAgent.lastSeq = max or LLMAgent.lastSeq
    local name = LLMAgent.name()
    for _, m in ipairs(lines) do
        if m.author ~= name and type(m.text) == "string" and m.text ~= "" then
            local awareness = nil
            if type(LLMAwareness) == "table" and type(LLMAwareness.build) == "function" then
                pcall(function() awareness = LLMAwareness.build() end)
            end
            local packed = nil
            if LLMStore.dir ~= nil then
                local memories = LLMStore.topMemories(LLMStore.INJECT_MEMORIES)
                local lines = 50
                if LLMConfig ~= nil and type(LLMConfig.recentLines) == "function" then
                    lines = LLMConfig.recentLines()
                end
                local turns = LLMStore.recentTurns(math.max(1, math.floor(lines / 2)))
                packed = LLMStore.packMessages(systemPrompt(name), memories, turns, m.text, awareness)
            end
            local tokens = tonumber(LLMConfig.get("maxTokens")) or 120
            local temp = tonumber(LLMConfig.get("temperature")) or 0.8
            local meta = {
                model = LLMConfig.get("model"),
                tokens = tokens,
                temp = temp,
            }
            if packed ~= nil and type(api.requestMessages) == "function" then
                meta.transport = "requestMessages"
                pcall(LLMStore.writeLastPromptPacked, packed, meta)
                LLMAgent.pending = api.requestMessages(packed, tokens, temp)
            else
                local user = m.text
                if awareness ~= nil then user = user .. "\n" .. awareness end
                meta.transport = "request"
                pcall(LLMStore.writeLastPrompt, {
                    { role = "system", text = systemPrompt(name) },
                    { role = "user", text = user },
                }, meta)
                LLMAgent.pending = api.request(systemPrompt(name), user, tokens, temp)
            end
            LLMAgent.pendingText = m.text
            LLMAgent.lastAt = now
            LLMAgent.count = LLMAgent.count + 1
            break
        end
    end
end

Events.OnTick.Add(LLMAgent.tick)
Events.OnGameStart.Add(function()
    LLMAgent.on = false
    LLMAgent.pending = nil
    LLMAgent.pendingText = nil
    LLMAgent.lastSeq = 0
    LLMAgent.count = 0
    LLMAgent.frame = 0
    LLMStore.dir = nil
    LLMStore.init()
end)
