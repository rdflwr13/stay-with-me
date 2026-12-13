LLMModels = LLMModels or {}
LLMModels.pending = nil

local function status(msg)
    if type(LLMTest) == "table" and type(LLMTest.setStatus) == "function" then
        LLMTest.setStatus("modelsStatus", msg)
    end
end

function LLMModels.fetch()
    local api = LLMConfig.class()
    if api == nil or type(api.models) ~= "function" then
        status("Model list unavailable: LLM class not loaded")
        return
    end
    LLMAgent.configure()
    status("Fetching models...")
    LLMModels.pending = api.models()
    if LLMModels.pending == nil then
        status("Model list failed: no request id")
    end
end

function LLMModels.onResult(id, ok, text)
    if id ~= LLMModels.pending then return end
    LLMModels.pending = nil
    if ok ~= "1" then
        status("Model list failed: " .. tostring(text))
        return
    end
    local list = {}
    for line in string.gmatch(tostring(text), "[^\r\n]+") do
        local modelId = string.gsub(line, "^%s+", "")
        modelId = string.gsub(modelId, "%s+$", "")
        if modelId ~= "" then table.insert(list, modelId) end
    end
    if #list == 0 then
        status("Model list failed: no models in reply")
        return
    end
    table.sort(list)
    status(tostring(#list) .. " models")
    LLMModelWindow.open(list)
end

function LLMModels.setModel(modelId)
    if type(modelId) ~= "string" or modelId == "" then return end
    local opts = nil
    pcall(function() opts = PZAPI.ModOptions:getOptions(LLMConfig.MOD_ID) end)
    if opts == nil then return end
    local opt = nil
    pcall(function() opt = opts:getOption("model") end)
    if opt == nil then return end
    pcall(function() opt:setValue(modelId) end)
    LLMConfig.refresh()
end
