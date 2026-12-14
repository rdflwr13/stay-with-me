local options = PZAPI.ModOptions:create(LLMConfig.MOD_ID, "Stay With Me LLM")

options:addDescription("Talk to the companion through an OpenAI-compatible provider. Requires ZombieBuddy and Stay With Me.")
options:addDescription("Never share your API key or hand out your Zomboid\\Lua\\bridge\\llm folder. It holds your conversations and your settings. Anyone with that folder or your key can read your chats and spend your credits.")

options:addSeparator()
options:addTitle("Chat")

options:addTickBox("enabled", "Enable AI chat",
    LLMConfig.defaults.enabled,
    "When on, the mod reads your chat and lets the model answer as her. Quiet mode controls whether her automatic lines are silenced. When off, she talks on her own again.")

options:addTickBox("chatRestore", "Restore chat on load",
    LLMConfig.defaults.chatRestore,
    "Replay the last messages between you and her into the chat window when a save loads.")

options:addSlider("chatRestoreMessages", "Messages restored", 2, 50, 2,
    LLMConfig.defaults.chatRestoreMessages,
    "How many recent messages to replay. 50 is the chat window's line cap.")

local quietCombo = options:addComboBox("quietMode", "Her automatic lines",
    "Muted stops her automatic lines. Normal lets her scripted lines speak while the model answers your chat.")
for i, m in ipairs(LLMConfig.QUIET_MODES) do
    quietCombo:addItem(m.label, i == LLMConfig.defaults.quietMode)
end

options:addTickBox("llmBondEnabled", "Chat changes friendship/romance",
    LLMConfig.defaults.llmBondEnabled,
    "Let typed chat change friendship and romance. The model adds a hidden tag; it is removed before she speaks.")

options:addSeparator()
options:addTitle("What she remembers")

options:addSlider("recentSpeechCount", "Her recent spoken lines (0 = off)", 0, 50, 1,
    LLMConfig.defaults.recentSpeechCount, "How many recent scripted lines to include in the prompt. 0 disables the block.")

options:addSlider("recentSpeechHours", "Spoken-line expiry (hours)", 1, 24, 1,
    LLMConfig.defaults.recentSpeechHours, "Drop recent scripted lines older than this many in-game hours.")

options:addSlider("recentEventMax", "Recent events sent (0 = off)", 0, 200, 10,
    LLMConfig.defaults.recentEventMax,
    "How many recent event lines to store and include in the prompt. 0 disables the block.")

options:addSlider("recentEventHours", "Event expiry (hours)", 1, 24, 1,
    LLMConfig.defaults.recentEventHours,
    "Drop recent event lines older than this many in-game hours.")

local linesCombo = options:addComboBox("recentLines", "Chat history depth (lines)",
    "How many recent chat lines to send. More is more context and more tokens.")
for i, label in ipairs(LLMConfig.RECENT_LINE_LABELS) do
    linesCombo:addItem(label, i == LLMConfig.defaults.recentLines)
end

options:addSlider("memoryMax", "Memories kept (0 = off)", 0, 200, 10,
    LLMConfig.defaults.memoryMax, "How many long-term memories to keep. 0 disables storage.")

options:addSlider("memoryKeepDays", "Memory expiry (days, 0 = forever)", 0, 365, 1,
    LLMConfig.defaults.memoryKeepDays, "Drop memories older than this many in-game days. 0 keeps them forever.")

options:addSlider("memoryInject", "Memories sent per reply (0 = off)", 0, 30, 1,
    LLMConfig.defaults.memoryInject, "How many long-term memories to include in the prompt. 0 disables the block.")

options:addSeparator()
options:addTitle("World awareness")

local modeCombo = options:addComboBox("awarenessMode", "World awareness",
    "Each tier adds to the one above: Location, Gear, Buildings, Objects, Containers. The labels show what is scanned.")
for i, m in ipairs(LLMConfig.AWARENESS_MODES) do
    modeCombo:addItem(m.label, i == LLMConfig.defaults.awarenessMode)
end

options:addSlider("awarenessRadius", "Scan radius (tiles, 0 = default)", 0, 12, 1,
    LLMConfig.defaults.awarenessRadius, "Object scan radius in tiles. Default 8. Lower is cheaper; 0 uses the mode default.")
options:addSlider("awarenessMaxObjects", "Max nearby objects (0 = default)", 0, 40, 5,
    LLMConfig.defaults.awarenessMaxObjects, "Maximum object entries. Default 20. 0 uses the mode default.")
options:addSlider("awarenessMaxContainers", "Max containers (0 = default)", 0, 10, 1,
    LLMConfig.defaults.awarenessMaxContainers, "Maximum container groups. Default 6. 0 uses the mode default.")
options:addSlider("awarenessMaxContainerItems", "Max items per container (0 = default)", 0, 12, 1,
    LLMConfig.defaults.awarenessMaxContainerItems, "Maximum items listed per container. Default 8. 0 uses the mode default.")
options:addSlider("awarenessMaxBuildings", "Max buildings (0 = default)", 0, 12, 1,
    LLMConfig.defaults.awarenessMaxBuildings, "Maximum building groups. Default 8. 0 uses the mode default.")

options:addTickBox("awarenessLineOfSight", "Only things she can see",
    LLMConfig.defaults.awarenessLineOfSight,
    "Only list objects she can actually see. Default on.")

options:addSeparator()
options:addTitle("AI provider")

local combo = options:addComboBox("provider", "Provider preset",
    "Selecting a provider fills the API base URL below. Pick Custom to type your own endpoint.")
for i, p in ipairs(LLMConfig.PROVIDERS) do
    combo:addItem(p.label, i == LLMConfig.defaults.provider)
end

local hostOption = options:addTextEntry("host", "API base URL (optional)",
    LLMConfig.defaults.host,
    "Filled from the provider preset. Edit to override. Leave blank to use the provider default.")

local modelOption = options:addTextEntry("model", "Model ID",
    LLMConfig.defaults.model,
    "Model id as the provider names it, for example google/gemini-3.8-flash or a local model name.")

local getModels = options:addButton("getModels", "Get models",
    "Fetches the provider's model list and opens a picker. You can still type a model id.",
    function() LLMModels.fetch() end)
local modelsStatus = options:addTextEntry("modelsStatus", "Model list status", "",
    "Shows the last model list result.")
modelsStatus:setEnabled(false)

local function applyProviderPreset(selected, force)
    local row = LLMConfig.PROVIDERS[selected]
    if row == nil then return end
    if force or hostOption.value == nil or hostOption.value == "" then
        hostOption:setValue(row.host or "")
    end
    if modelOption ~= nil then
        modelOption.tooltip = row.modelHint or modelOption.tooltip
        if modelOption.element ~= nil then
            modelOption.element.tooltip = getText(modelOption.tooltip)
        end
    end
    LLMConfig.refresh()
end

combo.onChange = function(selected)
    applyProviderPreset(selected, true)
end

local keyOption = options:addTextEntry("apiKey", "API key (stored locally)",
    LLMConfig.defaults.apiKey,
    "Sent only to the configured host. Never logged. Leave blank for a local server that needs no key.")

local testConnection = options:addButton("testConnection", "Test Connection",
    "Sends one small request to the provider and reports the result in the Test status line.",
    function() LLMTest.connection() end)
local testStatus = options:addTextEntry("testStatus", "Test status", "",
    "Shows the last connection test result.")
testStatus:setEnabled(false)

local hostFilledFor = nil
Events.OnTickEvenPaused.Add(function()
    if hostOption == nil or hostOption.element == nil then return end
    if hostFilledFor == hostOption.element then return end
    hostFilledFor = hostOption.element
    if hostOption.value == nil or hostOption.value == "" then
        applyProviderPreset(combo:getValue(), false)
    end
end)

local lastProvider = nil
local lastProviderFor = nil
Events.OnTickEvenPaused.Add(function()
    if combo == nil or combo.element == nil then return end
    local selected = combo.element.selected
    if selected == nil then return end
    if lastProviderFor ~= combo.element then
        lastProviderFor = combo.element
        lastProvider = selected
        return
    end
    if lastProvider == selected then return end
    lastProvider = selected
    applyProviderPreset(selected, true)
end)

options:addSeparator()
options:addTitle("Reply behavior")

options:addSlider("maxTokens", "Max reply length (tokens)", 100, 2000, 50,
    LLMConfig.defaults.maxTokens, "Upper bound on the reply length. Reasoning models spend tokens before writing, so keep this well above 300 or replies come back empty or cut off.")

options:addSlider("temperature", "Creativity (temperature)", 0.1, 1.5, 0.1,
    LLMConfig.defaults.temperature, "Higher is more varied, lower is more literal.")

options:addSlider("timeout", "Reply timeout (seconds)", 5, 120, 5,
    LLMConfig.defaults.timeout, "How long to wait for the provider before giving up.")

options:addSlider("sessionLimit", "Request limit per session (0=off)", 0, 500, 10,
    LLMConfig.defaults.sessionLimit, "Stop sending requests after this many. 0 means no new requests.")

options:addSeparator()
options:addTitle("System prompt")

local promptOption = options:addTextEntry("systemPrompt", "System prompt",
    LLMConfig.defaults.systemPrompt,
    "Sent as the system message. %s is replaced with the companion's name. Leave blank to restore the default.")

options:addButton("editPrompt", "Edit system prompt...",
    "Opens a large editor for the system prompt.",
    function() LLMPromptWindow.open() end)

options:addSeparator()
options:addTitle("Diagnostics")

local testBridge = options:addButton("testBridge", "Test in-game link",
    "Writes one say command to the bridge and reports the game's reply in the Link status line.",
    function() LLMTest.bridge() end)
local bridgeStatus = options:addTextEntry("bridgeStatus", "Link status", "",
    "Shows the last in-game link test result.")
bridgeStatus:setEnabled(false)

local statusResetFor = nil
Events.OnTickEvenPaused.Add(function()
    if testStatus == nil or testStatus.element == nil then return end
    if statusResetFor == testStatus.element then return end
    statusResetFor = testStatus.element
    testStatus:setValue("Not tested")
    if bridgeStatus ~= nil then bridgeStatus:setValue("Not tested") end
    if modelsStatus ~= nil then modelsStatus:setValue("Not fetched") end
end)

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
