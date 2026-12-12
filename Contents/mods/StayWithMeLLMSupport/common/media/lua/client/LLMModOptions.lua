local options = PZAPI.ModOptions:create(LLMConfig.MOD_ID, "Stay With Me LLM")

options:addTitle("Stay With Me LLM")
options:addDescription("Talk to the companion through an OpenAI-compatible provider. Requires ZombieBuddy and Stay With Me.")
options:addDescription("Never share your API key or hand out your Zomboid\\Lua\\bridge\\llm folder. It holds your conversations and your settings. Anyone with that folder or your key can read your chats and spend your credits.")

options:addTickBox("enabled", "Enable LLM chat",
    LLMConfig.defaults.enabled,
    "When on, the mod reads your chat and lets the model answer as her. Quiet mode controls whether her automatic lines are silenced. When off, she talks on her own again.")

local quietCombo = options:addComboBox("quietMode", "Quiet mode",
    "Quiet stops her automatic lines. Standard lines lets her scripted lines speak while the model answers your chat.")
for i, m in ipairs(LLMConfig.QUIET_MODES) do
    quietCombo:addItem(m.label, i == LLMConfig.defaults.quietMode)
end

options:addTickBox("llmBondEnabled", "Award friendship/romance",
    LLMConfig.defaults.llmBondEnabled,
    "Let typed chat change friendship and romance. The model adds a hidden tag; it is removed before she speaks.")

options:addSlider("recentSpeechCount", "Recent lines to send", 0, 50, 1,
    LLMConfig.defaults.recentSpeechCount, "How many recent scripted lines to include in the prompt. 0 disables the block.")

options:addSlider("recentSpeechHours", "Recent lines expiry (hours)", 1, 24, 1,
    LLMConfig.defaults.recentSpeechHours, "Drop recent scripted lines older than this many in-game hours.")

options:addSlider("recentEventMax", "Recent events to send", 0, 200, 10,
    LLMConfig.defaults.recentEventMax,
    "How many recent event lines to store and include in the prompt. 0 disables the block.")

options:addSlider("recentEventHours", "Recent events expiry (hours)", 1, 24, 1,
    LLMConfig.defaults.recentEventHours,
    "Drop recent event lines older than this many in-game hours.")

options:addSlider("memoryMax", "Long-term memories stored", 0, 200, 10,
    LLMConfig.defaults.memoryMax, "How many long-term memories to keep. 0 disables storage.")

options:addSlider("memoryKeepDays", "Memory expiry (in-game days)", 0, 365, 1,
    LLMConfig.defaults.memoryKeepDays, "Drop memories older than this many in-game days. 0 keeps them forever.")

options:addSlider("memoryInject", "Memories to send", 0, 30, 1,
    LLMConfig.defaults.memoryInject, "How many long-term memories to include in the prompt. 0 disables the block.")

local modeCombo = options:addComboBox("awarenessMode", "Awareness",
    "Sends her a snapshot of the world each time she replies: time, place, room, objects, containers, buildings, both bodies, threats, and inventory. The labels show exactly what is scanned.")
for i, m in ipairs(LLMConfig.AWARENESS_MODES) do
    modeCombo:addItem(m.label, i == LLMConfig.defaults.awarenessMode)
end

options:addSlider("awarenessRadius", "Scan radius", 0, 12, 1,
    LLMConfig.defaults.awarenessRadius, "Object scan radius in tiles. Default 8. Lower is cheaper; 0 uses the mode default.")
options:addSlider("awarenessMaxObjects", "Max objects", 0, 40, 5,
    LLMConfig.defaults.awarenessMaxObjects, "Maximum object entries. Default 20. 0 uses the mode default.")
options:addSlider("awarenessMaxContainers", "Max containers", 0, 10, 1,
    LLMConfig.defaults.awarenessMaxContainers, "Maximum container groups. Default 6. 0 uses the mode default.")
options:addSlider("awarenessMaxContainerItems", "Max items per container", 0, 12, 1,
    LLMConfig.defaults.awarenessMaxContainerItems, "Maximum items listed per container. Default 8. 0 uses the mode default.")
options:addSlider("awarenessMaxBuildings", "Max buildings", 0, 12, 1,
    LLMConfig.defaults.awarenessMaxBuildings, "Maximum building groups. Default 8. 0 uses the mode default.")

options:addTickBox("awarenessLineOfSight", "Line of sight",
    LLMConfig.defaults.awarenessLineOfSight,
    "Only list objects she can actually see. Default on.")

local linesCombo = options:addComboBox("recentLines", "Recent chat lines",
    "How many recent chat lines to send. More is more context and more tokens.")
for i, label in ipairs(LLMConfig.RECENT_LINE_LABELS) do
    linesCombo:addItem(label, i == 3)
end

local combo = options:addComboBox("provider", "Provider",
    "Sets the default API host. Pick Custom to type your own endpoint below.")
for i, p in ipairs(LLMConfig.PROVIDERS) do
    combo:addItem(p.label, i == LLMConfig.defaults.provider)
end

options:addTextEntry("host", "API host",
    LLMConfig.defaults.host,
    "OpenAI-compatible base URL, for example https://openrouter.ai/api/v1. Leave blank to use the provider default.")

options:addTextEntry("model", "Model",
    LLMConfig.defaults.model,
    "Model id as the provider names it, for example google/gemini-3.8-flash or a local model name.")

local promptOption = options:addTextEntry("systemPrompt", "System prompt",
    LLMConfig.defaults.systemPrompt,
    "Sent as the system message. %s is replaced with the companion's name. Leave blank to restore the default.")

local keyOption = options:addTextEntry("apiKey", "API key",
    LLMConfig.defaults.apiKey,
    "Sent only to the configured host. Never logged. Leave blank for a local server that needs no key.")

options:addSlider("maxTokens", "Max reply tokens", 100, 2000, 50,
    LLMConfig.defaults.maxTokens, "Upper bound on the reply length. Reasoning models spend tokens before writing, so keep this well above 300 or replies come back empty or cut off.")

options:addSlider("temperature", "Temperature", 0.1, 1.5, 0.1,
    LLMConfig.defaults.temperature, "Higher is more varied, lower is more literal.")

options:addSlider("timeout", "Request timeout (s)", 5, 120, 5,
    LLMConfig.defaults.timeout, "How long to wait for the provider before giving up.")

options:addSlider("sessionLimit", "Requests per session", 0, 500, 10,
    LLMConfig.defaults.sessionLimit, "Stop sending requests after this many. 0 means no new requests.")

options:addSeparator()
options:addButton("editPrompt", "Edit system prompt...",
    "Opens a large editor for the system prompt.",
    function() LLMPromptWindow.open() end)
options:addButton("testConnection", "Test connection",
    "Sends one small request to the provider and reports the result in chat and the console.",
    function() LLMTest.connection() end)
options:addButton("testBridge", "Test bridge",
    "Writes one say command to the bridge and reports the game's reply.",
    function() LLMTest.bridge() end)

options.apply = function(self)
    if promptOption ~= nil then
        local raw = promptOption.value
        if promptOption.element ~= nil then
            local ok, t = pcall(function() return promptOption.element:getInternalText() end)
            if ok and type(t) == "string" then raw = t end
        end
        if type(raw) == "string" then
            promptOption.value = string.gsub(raw, "[\r\n]+", "\\n")
        end
    end
    LLMConfig.refresh()
    if LLMStore ~= nil and type(LLMStore.init) == "function" then
        pcall(LLMStore.init)
        if LLMStore.dir ~= nil then
            pcall(LLMStore.writeSettings, {
                model = LLMConfig.get("model"),
                temperature = LLMConfig.get("temperature"),
                maxTokens = LLMConfig.get("maxTokens"),
                systemPrompt = LLMConfig.get("systemPrompt"),
            })
        end
    end
    print("[LLM] settings applied")
end

local promptCollapsedFor = nil

local function collapsePromptRow()
    if promptOption == nil or promptOption.element == nil then return false end
    local box = promptOption.element
    if promptCollapsedFor == box then return true end
    local panel = box.parent
    if panel == nil or panel.childrenInOrder == nil then return false end
    local rowY = box:getY()
    local label = nil
    local nextY = nil
    for _, child in ipairs(panel.childrenInOrder) do
        if child ~= box then
            local ok, cy = pcall(function() return child:getY() end)
            if ok and cy ~= nil then
                if cy == rowY and child.Type == "ISLabel" then label = child end
                if cy > rowY and (nextY == nil or cy < nextY) then nextY = cy end
            end
        end
    end
    local rowH = 20
    if nextY ~= nil and nextY > rowY then rowH = nextY - rowY end
    pcall(function() box:setText(promptOption.value or "") end)
    pcall(function() box:setVisible(false) end)
    pcall(function() box:setHeight(0) end)
    if label ~= nil then pcall(function() label:setVisible(false) end) end
    for _, child in ipairs(panel.childrenInOrder) do
        if child ~= box and child ~= label then
            local ok, cy = pcall(function() return child:getY() end)
            if ok and cy ~= nil and cy > rowY then
                pcall(function() child:setY(cy - rowH) end)
            end
        end
    end
    pcall(function() panel:setScrollHeight(panel:getScrollHeight() - rowH) end)
    promptCollapsedFor = box
    return true
end

Events.OnTickEvenPaused.Add(function()
    if promptOption == nil or promptOption.element == nil then return end
    if promptCollapsedFor == promptOption.element then return end
    collapsePromptRow()
end)

local keyMasked = false
local function maskKeyElement()
    if keyMasked then return end
    if keyOption == nil or keyOption.element == nil then return end
    local ok = pcall(function() keyOption.element:setMasked(true) end)
    if ok then keyMasked = true end
end

Events.OnTickEvenPaused.Add(function()
    if keyMasked then return end
    maskKeyElement()
end)
