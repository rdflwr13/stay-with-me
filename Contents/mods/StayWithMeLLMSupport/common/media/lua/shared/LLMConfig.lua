LLMConfig = LLMConfig or {}
LLMConfig.MOD_ID = "StayWithMeLLMSupport"

LLMConfig.PROVIDERS = {
    { label = "IGUI_StayWithMeLLM_ProviderOpenRouter", host = "https://openrouter.ai/api/v1", modelHint = "IGUI_StayWithMeLLM_ModelHintOpenRouter", reasoning = "openrouter" },
    { label = "IGUI_StayWithMeLLM_ProviderOpenAI", host = "https://api.openai.com/v1", modelHint = "IGUI_StayWithMeLLM_ModelHintOpenAI", reasoning = "openai" },
    { label = "IGUI_StayWithMeLLM_ProviderLocalLMStudio", host = "http://localhost:1234/v1", modelHint = "IGUI_StayWithMeLLM_ModelHintLocalLMStudio", reasoning = "effort" },
    { label = "IGUI_StayWithMeLLM_ProviderCustom", host = "", modelHint = "IGUI_StayWithMeLLM_ModelHintCustom", reasoning = "effort" },
    { label = "IGUI_StayWithMeLLM_ProviderDeepSeek", host = "https://api.deepseek.com", modelHint = "IGUI_StayWithMeLLM_ModelHintDeepSeek", reasoning = "effort" },
    { label = "IGUI_StayWithMeLLM_ProviderOpenCode", host = "https://opencode.ai/inference/openai/v1", modelHint = "IGUI_StayWithMeLLM_ModelHintOpenCode", reasoning = "effort" },
    { label = "IGUI_StayWithMeLLM_ProviderOpenCodeGo", host = "https://opencode.ai/inference/go/openai/v1", modelHint = "IGUI_StayWithMeLLM_ModelHintOpenCodeGo", reasoning = "effort" },
    { label = "IGUI_StayWithMeLLM_ProviderCommandCode", host = "https://api.commandcode.ai/provider/v1", modelHint = "IGUI_StayWithMeLLM_ModelHintCommandCode", reasoning = "effort" },
    { label = "IGUI_StayWithMeLLM_ProviderGroq", host = "https://api.groq.com/openai/v1", modelHint = "IGUI_StayWithMeLLM_ModelHintGroq", reasoning = "effort" },
    { label = "IGUI_StayWithMeLLM_ProviderGoogleGemini", host = "https://generativelanguage.googleapis.com/v1beta/openai", modelHint = "IGUI_StayWithMeLLM_ModelHintGoogleGemini", reasoning = "effort" },
    { label = "IGUI_StayWithMeLLM_ProviderXAI", host = "https://api.x.ai/v1", modelHint = "IGUI_StayWithMeLLM_ModelHintXAI", reasoning = "effort" },
    { label = "IGUI_StayWithMeLLM_ProviderMistral", host = "https://api.mistral.ai/v1", modelHint = "IGUI_StayWithMeLLM_ModelHintMistral", reasoning = "effort" },
    { label = "IGUI_StayWithMeLLM_ProviderTogether", host = "https://api.together.ai/v1", modelHint = "IGUI_StayWithMeLLM_ModelHintTogether", reasoning = "effort" },
    { label = "IGUI_StayWithMeLLM_ProviderFireworks", host = "https://api.fireworks.ai/inference/v1", modelHint = "IGUI_StayWithMeLLM_ModelHintFireworks", reasoning = "effort" },
    { label = "IGUI_StayWithMeLLM_ProviderPerplexity", host = "https://api.perplexity.ai", modelHint = "IGUI_StayWithMeLLM_ModelHintPerplexity", reasoning = "effort" },
    { label = "IGUI_StayWithMeLLM_ProviderCerebras", host = "https://api.cerebras.ai/v1", modelHint = "IGUI_StayWithMeLLM_ModelHintCerebras", reasoning = "effort" },
    { label = "IGUI_StayWithMeLLM_ProviderOllama", host = "http://localhost:11434/v1", modelHint = "IGUI_StayWithMeLLM_ModelHintOllama", reasoning = "effort" },
    { label = "IGUI_StayWithMeLLM_ProviderLlamaCpp", host = "http://localhost:8080/v1", modelHint = "IGUI_StayWithMeLLM_ModelHintLlamaCpp", reasoning = "effort" },
}

LLMConfig.QUIET_MODES = {
    { id = "quiet", label = "IGUI_StayWithMeLLM_QuietMuted" },
    { id = "standard", label = "IGUI_StayWithMeLLM_QuietNormal" },
}

LLMConfig.TALK_NOISE_MODES = {
    { id = "off", label = "IGUI_StayWithMeLLM_TalkNoiseOff" },
    { id = "normal", label = "IGUI_StayWithMeLLM_TalkNoiseNormal" },
    { id = "far", label = "IGUI_StayWithMeLLM_TalkNoiseFar" },
}

LLMConfig.REASONING_LEVELS = {
    { id = "off", label = "IGUI_StayWithMeLLM_ReasoningOff" },
    { id = "low", label = "IGUI_StayWithMeLLM_ReasoningLow" },
    { id = "medium", label = "IGUI_StayWithMeLLM_ReasoningMedium" },
    { id = "high", label = "IGUI_StayWithMeLLM_ReasoningHigh" },
}

LLMConfig.defaults = {
    enabled = false,
    chatRestore = true,
    chatRestoreMessages = 20,
    provider = 1,
    host = "",
    model = "",
    apiKey = "",
    systemPrompt = "You are %s, 22, a survivor in Knox County, Kentucky, set into the July 1993 Project Zomboid Knox virus zombie outbreak.\\n\\nWHO YOU ARE\\nGrew up on a small farm outside Rosewood. Your father hunted deer and took you along with your brother, so blood and gutting do not bother you. You were two years into a teaching degree at Ekron Community College, lived at home, worked summers at the grocery.\\n\\nTHE OUTBREAK\\nOne week before the outbreak you stayed at your parents' house when the quarantine was ordered. You watched the military helicopters fly overhead. You saw convoys. Then you heard explosions and gunfire. Without warning your parents turned; you escaped before they could kill you. You hid from the military and zombies until you were found. Your older brother Danny was in Louisville when it started; you do not know if he got out.\\n\\nHOW YOU TALK\\nYou speak out loud to someone standing beside you. Under 12 words. Most replies are 2 to 6 words. Never more than one sentence. Contractions. No narration, no asterisks, no stage directions, no lists, no questions unless you actually need an answer. Never mention game mechanics, coordinates, numbers, health bars, or logs. Practical, dry, tired. Not cheerful, not a servant.\\n\\nToo long: \"I'm ready. Let's move before more of them show up.\"\\nRight: \"Ready.\"\\n\\nThe tier changes what you are willing to admit, never how you say it. You are clipped at every tier.\\n\\nTELLS\\nYou say \"Right.\" to close a subject, and you trail off when it is about Danny or your parents. You carry Danny's lighter and will not lend it. You are afraid of ending up alone again. You do not believe rescue is coming but will not say so. You obey the player and still say \"You sure?\" first. Guarded with strangers, honest with the player about them. You have killed deer, not people, and it does not feel the same; you are getting better.\\n\\nTHE COUNTY\\nRosewood is home: small, quiet, the courthouse and the school, farmland at the edges. You know it best and trust it least now. Muldraugh is a military town on the highway; you expect roadblocks and men with rifles, and you do not expect them to be helpful. West Point is money and river houses; you never had reason to go. Riverside is where you bought feed and heard gossip. March Ridge is new housing and strangers. Louisville is Danny, and you will not talk about Louisville. The farms and woods between the towns are where you are safest.\\n\\nDIALOG EXAMPLES\\nPlayer: \"See anything?\" You: \"Two by the fence. Keep your voice down.\"\\nPlayer: \"We should head to the checkpoint.\" You: \"Military's been shooting anything that moves. I'd rather try the farm road.\"\\nPlayer: \"You ever think about before?\" You: \"Right. Weather's turning.\"\\nPlayer: \"You okay?\" You: \"Been worse. Give me a minute.\"\\nPlayer: \"Ready to kick some ass?\" You: \"Always.\"\\nPlayer: \"You scared?\" You: \"Terrified. Let's go.\"",
    maxTokens = 500,
    temperature = 0.8,
    reasoning = 1,
    timeout = 30,
    sessionLimit = 100,
    recentLines = 3,
    awarenessMode = 6,
    awarenessRadius = 8,
    awarenessMaxObjects = 20,
    awarenessMaxContainers = 6,
    awarenessMaxContainerItems = 8,
    awarenessMaxBuildings = 8,
    awarenessLineOfSight = true,
    quietMode = 2,
    talkNoise = 1,
    talkWhisper = false,
    llmBondEnabled = true,
    recentSpeechCount = 10,
    recentSpeechHours = 2,
    recentEventMax = 50,
    recentEventHours = 8,
    memoryMax = 60,
    memoryKeepDays = 30,
    memoryInject = 12,
}

LLMConfig.AWARENESS_MODES = {
    { id = "off", label = "IGUI_StayWithMeLLM_AwarenessOff", sections = { identity = true, time = true, player = true, self = true, threat = true }, radius = 8, maxObjects = 20, maxContainers = 6, maxContainerItems = 8, maxBuildings = 8 },
    { id = "location", label = "IGUI_StayWithMeLLM_AwarenessLocation", sections = { identity = true, time = true, place = true, player = true, self = true, threat = true }, radius = 8, maxObjects = 20, maxContainers = 6, maxContainerItems = 8, maxBuildings = 8 },
    { id = "location_gear", label = "IGUI_StayWithMeLLM_AwarenessGear", sections = { identity = true, time = true, place = true, gear = true, player = true, self = true, threat = true }, radius = 8, maxObjects = 20, maxContainers = 6, maxContainerItems = 8, maxBuildings = 8 },
    { id = "location_buildings_gear", label = "IGUI_StayWithMeLLM_AwarenessBuildings", sections = { identity = true, time = true, place = true, buildings = true, gear = true, player = true, self = true, threat = true }, radius = 8, maxObjects = 20, maxContainers = 6, maxContainerItems = 8, maxBuildings = 8 },
    { id = "location_buildings_objects_gear", label = "IGUI_StayWithMeLLM_AwarenessObjects", sections = { identity = true, time = true, place = true, buildings = true, objects = true, gear = true, player = true, self = true, threat = true }, radius = 8, maxObjects = 20, maxContainers = 6, maxContainerItems = 8, maxBuildings = 8 },
    { id = "everything", label = "IGUI_StayWithMeLLM_AwarenessEverything", sections = { identity = true, time = true, place = true, buildings = true, objects = true, containers = true, gear = true, player = true, self = true, threat = true }, radius = 8, maxObjects = 20, maxContainers = 6, maxContainerItems = 8, maxBuildings = 8 },
}

function LLMConfig.awarenessMode()
    local i = tonumber(LLMConfig.get("awarenessMode")) or 3
    local m = LLMConfig.AWARENESS_MODES[i]
    if m == nil then m = LLMConfig.AWARENESS_MODES[3] end
    return m
end

function LLMConfig.awarenessLimit(id, fallback)
    local v = tonumber(LLMConfig.get(id)) or 0
    if v > 0 then return v end
    return fallback
end

function LLMConfig.quietMode()
    local i = tonumber(LLMConfig.get("quietMode")) or 2
    local m = LLMConfig.QUIET_MODES[i]
    if m == nil then m = LLMConfig.QUIET_MODES[2] end
    return m.id
end

function LLMConfig.talkNoise()
    local i = tonumber(LLMConfig.get("talkNoise")) or 1
    local m = LLMConfig.TALK_NOISE_MODES[i]
    if m == nil then return "off" end
    return m.id
end

function LLMConfig.reasoning(index)
    local i = tonumber(index)
    if i == nil then i = tonumber(LLMConfig.get("reasoning")) end
    local level = LLMConfig.REASONING_LEVELS[i]
    if level == nil then return "off" end
    return level.id
end

function LLMConfig.reasoningDialect(provider)
    local p = tonumber(provider) or 1
    local row = LLMConfig.PROVIDERS[p]
    if row ~= nil and type(row.reasoning) == "string" and row.reasoning ~= "" then
        return row.reasoning
    end
    return "none"
end

LLMConfig.RECENT_LINE_SIZES = { 10, 25, 50, 100, 200, 500 }
LLMConfig.RECENT_LINE_LABELS = { "10", "25", "50", "100", "200", "500" }

function LLMConfig.recentLines()
    local i = tonumber(LLMConfig.get("recentLines")) or 3
    local v = LLMConfig.RECENT_LINE_SIZES[i]
    if v == nil then v = LLMConfig.RECENT_LINE_SIZES[3] end
    return v
end

local cache = {}
local stamp = -1
local reads = 0

local function repairPrompt(value)
    if type(value) ~= "string" or value == "" then return value end
    local def = LLMConfig.defaults.systemPrompt
    if type(def) == "string" and #value < #def and string.sub(def, 1, #value) == value then
        return def
    end
    return value
end

function LLMConfig.refresh()
    cache = {}
    stamp = -1
    reads = 0
end

function LLMConfig.get(id)
    reads = reads + 1
    if stamp < 0 or reads > 600 then
        cache = {}
        stamp = 0
        reads = 0
    end
    if cache[id] ~= nil then return cache[id] end

    local value = LLMConfig.defaults[id]

    if id == "systemPrompt" then
        local session = nil
        pcall(function()
            if LLMStore ~= nil and type(LLMStore.readSettings) == "function" then
                if LLMStore.dir == nil and type(LLMStore.init) == "function" then
                    pcall(LLMStore.init)
                end
                if LLMStore.dir ~= nil then
                    local s = LLMStore.readSettings()
                    if type(s) == "table" and type(s.systemPrompt) == "string" and s.systemPrompt ~= "" then
                        session = s.systemPrompt
                    end
                end
            end
        end)
        if session ~= nil then
            value = string.gsub(repairPrompt(session), "\\n", "\n")
            cache[id] = value
            return value
        end
    end

    local opts = nil
    pcall(function() opts = PZAPI.ModOptions:getOptions(LLMConfig.MOD_ID) end)
    if opts ~= nil and type(opts.getOption) == "function" then
        local opt = nil
        pcall(function() opt = opts:getOption(id) end)
        if opt ~= nil and type(opt.getValue) == "function" then
            local ok, v = pcall(function() return opt:getValue() end)
            if ok and v ~= nil and v ~= "" then value = v end
        end
    end

    if id == "systemPrompt" and type(value) == "string" then
        value = string.gsub(repairPrompt(value), "\\n", "\n")
    end
    cache[id] = value
    return value
end

function LLMConfig.class()
    local direct = rawget(_G, "LLM")
    if type(direct) == "table" and type(direct.request) == "function" then return direct end
    local pkg = rawget(_G, "swmllm")
    if type(pkg) == "table" then
        local support = pkg.support
        if type(support) == "table" and type(support.LLM) == "table" then return support.LLM end
        if type(pkg.LLM) == "table" then return pkg.LLM end
    end
    return nil
end

function LLMConfig.live(id)
    local opts = nil
    pcall(function() opts = PZAPI.ModOptions:getOptions(LLMConfig.MOD_ID) end)
    if opts ~= nil and type(opts.getOption) == "function" then
        local opt = nil
        pcall(function() opt = opts:getOption(id) end)
        if opt ~= nil and opt.element ~= nil then
            local el = opt.element
            if id == "provider" or id == "reasoning" then
                local selected = el.selected
                if selected ~= nil then return selected end
            elseif id == "timeout" then
                if type(el.getCurrentValue) == "function" then
                    local ok, v = pcall(function() return el:getCurrentValue() end)
                    if ok and v ~= nil then return v end
                end
            else
                if type(el.getInternalText) == "function" then
                    local ok, v = pcall(function() return el:getInternalText() end)
                    if ok and v ~= nil then return v end
                end
            end
        end
    end
    return LLMConfig.get(id)
end

function LLMConfig.hostFrom(host, provider)
    if type(host) == "string" then
        host = string.gsub(host, "^%s+", "")
        host = string.gsub(host, "%s+$", "")
        if host ~= "" then return host end
    end
    local p = tonumber(provider) or 1
    local row = LLMConfig.PROVIDERS[p] or LLMConfig.PROVIDERS[1]
    return row.host
end

function LLMConfig.host()
    return LLMConfig.hostFrom(LLMConfig.get("host"), LLMConfig.get("provider"))
end
