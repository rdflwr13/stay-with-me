local options = PZAPI.ModOptions:create(LLMConfig.MOD_ID, "Stay With Me LLM")

options:addTitle("Stay With Me LLM")
options:addDescription("Talk to the companion through an OpenAI-compatible provider. Requires ZombieBuddy and Stay With Me.")
options:addDescription("Never share your API key or hand out your Zomboid\\Lua\\bridge\\llm folder. It holds your conversations and your settings. Anyone with that folder or your key can read your chats and spend your credits.")

options:addTickBox("enabled", "Enable LLM chat",
    LLMConfig.defaults.enabled,
    "When on, the mod silences her automatic lines, reads your chat and lets the model answer as her. When off, she talks on her own again.")

options:addTickBox("awareness", "Send awareness",
    LLMConfig.defaults.awareness,
    "Send her a short snapshot of the world each time she replies: time, place, room contents, both bodies, threats, inventory. Turn off for a plain chatbot.")

local sizeCombo = options:addComboBox("awarenessChars", "Awareness size",
    "How much of the snapshot to send. Larger is more context and more tokens.")
for i, label in ipairs(LLMConfig.AWARENESS_LABELS) do
    sizeCombo:addItem(label, i == 3)
end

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
options:addButton("resetPrompt", "Reset system prompt",
    "Restores the built-in default prompt. Use this after a mod update, or if the field was emptied or truncated.",
    function() LLMTest.resetPrompt() end)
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
