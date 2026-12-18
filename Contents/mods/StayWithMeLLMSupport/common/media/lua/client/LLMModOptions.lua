local options = PZAPI.ModOptions:create(LLMConfig.MOD_ID, "IGUI_StayWithMeLLM_ModTitle")

options:addDescription("IGUI_StayWithMeLLM_DescIntro")
options:addDescription("IGUI_StayWithMeLLM_DescPrivacy")

options:addSeparator()
options:addTitle("IGUI_StayWithMeLLM_TitleChat")

options:addTickBox("enabled", "IGUI_StayWithMeLLM_OptEnabled",
    LLMConfig.defaults.enabled,
    "IGUI_StayWithMeLLM_OptEnabledTip")

options:addTickBox("chatRestore", "IGUI_StayWithMeLLM_OptChatRestore",
    LLMConfig.defaults.chatRestore,
    "IGUI_StayWithMeLLM_OptChatRestoreTip")

options:addSlider("chatRestoreMessages", "IGUI_StayWithMeLLM_OptChatRestoreMessages", 2, 50, 2,
    LLMConfig.defaults.chatRestoreMessages,
    "IGUI_StayWithMeLLM_OptChatRestoreMessagesTip")

local quietCombo = options:addComboBox("quietMode", "IGUI_StayWithMeLLM_OptQuietMode",
    "IGUI_StayWithMeLLM_OptQuietModeTip")
for i, m in ipairs(LLMConfig.QUIET_MODES) do
    quietCombo:addItem(m.label, i == LLMConfig.defaults.quietMode)
end

local talkNoiseCombo = options:addComboBox("talkNoise", "IGUI_StayWithMeLLM_OptTalkNoise",
    "IGUI_StayWithMeLLM_OptTalkNoiseTip")
for i, m in ipairs(LLMConfig.TALK_NOISE_MODES) do
    talkNoiseCombo:addItem(m.label, i == LLMConfig.defaults.talkNoise)
end

options:addTickBox("talkWhisper", "IGUI_StayWithMeLLM_OptTalkWhisper",
    LLMConfig.defaults.talkWhisper,
    "IGUI_StayWithMeLLM_OptTalkWhisperTip")

options:addTickBox("llmBondEnabled", "IGUI_StayWithMeLLM_OptBond",
    LLMConfig.defaults.llmBondEnabled,
    "IGUI_StayWithMeLLM_OptBondTip")

options:addSeparator()
options:addTitle("IGUI_StayWithMeLLM_TitleMemory")

options:addSlider("recentSpeechCount", "IGUI_StayWithMeLLM_OptRecentSpeechCount", 0, 50, 1,
    LLMConfig.defaults.recentSpeechCount, "IGUI_StayWithMeLLM_OptRecentSpeechCountTip")

options:addSlider("recentSpeechHours", "IGUI_StayWithMeLLM_OptRecentSpeechHours", 1, 24, 1,
    LLMConfig.defaults.recentSpeechHours, "IGUI_StayWithMeLLM_OptRecentSpeechHoursTip")

options:addSlider("recentEventMax", "IGUI_StayWithMeLLM_OptRecentEventMax", 0, 200, 10,
    LLMConfig.defaults.recentEventMax,
    "IGUI_StayWithMeLLM_OptRecentEventMaxTip")

options:addSlider("recentEventHours", "IGUI_StayWithMeLLM_OptRecentEventHours", 1, 24, 1,
    LLMConfig.defaults.recentEventHours,
    "IGUI_StayWithMeLLM_OptRecentEventHoursTip")

local linesCombo = options:addComboBox("recentLines", "IGUI_StayWithMeLLM_OptRecentLines",
    "IGUI_StayWithMeLLM_OptRecentLinesTip")
for i, label in ipairs(LLMConfig.RECENT_LINE_LABELS) do
    linesCombo:addItem(label, i == LLMConfig.defaults.recentLines)
end

options:addSlider("memoryMax", "IGUI_StayWithMeLLM_OptMemoryMax", 0, 200, 10,
    LLMConfig.defaults.memoryMax, "IGUI_StayWithMeLLM_OptMemoryMaxTip")

options:addSlider("memoryKeepDays", "IGUI_StayWithMeLLM_OptMemoryKeepDays", 0, 365, 1,
    LLMConfig.defaults.memoryKeepDays, "IGUI_StayWithMeLLM_OptMemoryKeepDaysTip")

options:addSlider("memoryInject", "IGUI_StayWithMeLLM_OptMemoryInject", 0, 30, 1,
    LLMConfig.defaults.memoryInject, "IGUI_StayWithMeLLM_OptMemoryInjectTip")

options:addSeparator()
options:addTitle("IGUI_StayWithMeLLM_TitleAwareness")

local modeCombo = options:addComboBox("awarenessMode", "IGUI_StayWithMeLLM_OptAwarenessMode",
    "IGUI_StayWithMeLLM_OptAwarenessModeTip")
for i, m in ipairs(LLMConfig.AWARENESS_MODES) do
    modeCombo:addItem(m.label, i == LLMConfig.defaults.awarenessMode)
end

options:addSlider("awarenessRadius", "IGUI_StayWithMeLLM_OptAwarenessRadius", 0, 12, 1,
    LLMConfig.defaults.awarenessRadius, "IGUI_StayWithMeLLM_OptAwarenessRadiusTip")
options:addSlider("awarenessMaxObjects", "IGUI_StayWithMeLLM_OptAwarenessMaxObjects", 0, 40, 5,
    LLMConfig.defaults.awarenessMaxObjects, "IGUI_StayWithMeLLM_OptAwarenessMaxObjectsTip")
options:addSlider("awarenessMaxContainers", "IGUI_StayWithMeLLM_OptAwarenessMaxContainers", 0, 10, 1,
    LLMConfig.defaults.awarenessMaxContainers, "IGUI_StayWithMeLLM_OptAwarenessMaxContainersTip")
options:addSlider("awarenessMaxContainerItems", "IGUI_StayWithMeLLM_OptAwarenessMaxContainerItems", 0, 12, 1,
    LLMConfig.defaults.awarenessMaxContainerItems, "IGUI_StayWithMeLLM_OptAwarenessMaxContainerItemsTip")
options:addSlider("awarenessMaxBuildings", "IGUI_StayWithMeLLM_OptAwarenessMaxBuildings", 0, 12, 1,
    LLMConfig.defaults.awarenessMaxBuildings, "IGUI_StayWithMeLLM_OptAwarenessMaxBuildingsTip")

options:addTickBox("awarenessLineOfSight", "IGUI_StayWithMeLLM_OptAwarenessLineOfSight",
    LLMConfig.defaults.awarenessLineOfSight,
    "IGUI_StayWithMeLLM_OptAwarenessLineOfSightTip")

options:addSeparator()
options:addTitle("IGUI_StayWithMeLLM_TitleProvider")

local combo = options:addComboBox("provider", "IGUI_StayWithMeLLM_OptProvider",
    "IGUI_StayWithMeLLM_OptProviderTip")
for i, p in ipairs(LLMConfig.PROVIDERS) do
    combo:addItem(p.label, i == LLMConfig.defaults.provider)
end

local hostOption = options:addTextEntry("host", "IGUI_StayWithMeLLM_OptHost",
    LLMConfig.defaults.host,
    "IGUI_StayWithMeLLM_OptHostTip")

local modelOption = options:addTextEntry("model", "IGUI_StayWithMeLLM_OptModel",
    LLMConfig.defaults.model,
    "IGUI_StayWithMeLLM_OptModelTip")

local getModels = options:addButton("getModels", "IGUI_StayWithMeLLM_BtnGetModels",
    "IGUI_StayWithMeLLM_BtnGetModelsTip",
    function() LLMModels.fetch() end)
local modelsStatus = options:addTextEntry("modelsStatus", "IGUI_StayWithMeLLM_OptModelsStatus", "",
    "IGUI_StayWithMeLLM_OptModelsStatusTip")
modelsStatus:setEnabled(false)

local reasoningCombo = options:addComboBox("reasoning", "IGUI_StayWithMeLLM_OptReasoning",
    "IGUI_StayWithMeLLM_OptReasoningTip")
for i, level in ipairs(LLMConfig.REASONING_LEVELS) do
    reasoningCombo:addItem(level.label, i == LLMConfig.defaults.reasoning)
end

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

local keyOption = options:addTextEntry("apiKey", "IGUI_StayWithMeLLM_OptApiKey",
    LLMConfig.defaults.apiKey,
    "IGUI_StayWithMeLLM_OptApiKeyTip")

local testConnection = options:addButton("testConnection", "IGUI_StayWithMeLLM_BtnTestConnection",
    "IGUI_StayWithMeLLM_BtnTestConnectionTip",
    function() LLMTest.connection() end)
local testStatus = options:addTextEntry("testStatus", "IGUI_StayWithMeLLM_OptTestStatus", "",
    "IGUI_StayWithMeLLM_OptTestStatusTip")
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
options:addTitle("IGUI_StayWithMeLLM_TitleReply")

options:addSlider("maxTokens", "IGUI_StayWithMeLLM_OptMaxTokens", 100, 2000, 50,
    LLMConfig.defaults.maxTokens, "IGUI_StayWithMeLLM_OptMaxTokensTip")

options:addSlider("temperature", "IGUI_StayWithMeLLM_OptTemperature", 0.1, 1.5, 0.1,
    LLMConfig.defaults.temperature, "IGUI_StayWithMeLLM_OptTemperatureTip")

options:addSlider("timeout", "IGUI_StayWithMeLLM_OptTimeout", 5, 120, 5,
    LLMConfig.defaults.timeout, "IGUI_StayWithMeLLM_OptTimeoutTip")

options:addSlider("sessionLimit", "IGUI_StayWithMeLLM_OptSessionLimit", 0, 500, 10,
    LLMConfig.defaults.sessionLimit, "IGUI_StayWithMeLLM_OptSessionLimitTip")

options:addSeparator()
options:addTitle("IGUI_StayWithMeLLM_TitlePrompt")

local promptOption = options:addTextEntry("systemPrompt", "IGUI_StayWithMeLLM_OptSystemPrompt",
    LLMConfig.defaults.systemPrompt,
    "IGUI_StayWithMeLLM_OptSystemPromptTip")

options:addButton("editPrompt", "IGUI_StayWithMeLLM_BtnEditPrompt",
    "IGUI_StayWithMeLLM_BtnEditPromptTip",
    function() LLMPromptWindow.open() end)

options:addSeparator()
options:addTitle("IGUI_StayWithMeLLM_TitleDiagnostics")

local testBridge = options:addButton("testBridge", "IGUI_StayWithMeLLM_BtnTestBridge",
    "IGUI_StayWithMeLLM_BtnTestBridgeTip",
    function() LLMTest.bridge() end)
local bridgeStatus = options:addTextEntry("bridgeStatus", "IGUI_StayWithMeLLM_OptBridgeStatus", "",
    "IGUI_StayWithMeLLM_OptBridgeStatusTip")
bridgeStatus:setEnabled(false)

local statusResetFor = nil
Events.OnTickEvenPaused.Add(function()
    if testStatus == nil or testStatus.element == nil then return end
    if statusResetFor == testStatus.element then return end
    statusResetFor = testStatus.element
    testStatus:setValue(getText("IGUI_StayWithMeLLM_StatusNotTested"))
    if bridgeStatus ~= nil then bridgeStatus:setValue(getText("IGUI_StayWithMeLLM_StatusNotTested")) end
    if modelsStatus ~= nil then modelsStatus:setValue(getText("IGUI_StayWithMeLLM_StatusNotFetched")) end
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

local keyMaskedFor = nil
local function maskKeyElement()
    if keyOption == nil or keyOption.element == nil then return end
    if keyMaskedFor == keyOption.element then return end
    local ok = pcall(function() keyOption.element:setMasked(true) end)
    if ok then keyMaskedFor = keyOption.element end
end

Events.OnTickEvenPaused.Add(function()
    maskKeyElement()
end)
