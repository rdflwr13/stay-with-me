LLMRecent = LLMRecent or {}
LLMRecent.FILE = "recent.txt"
LLMRecent.MAX_STORED = 100

local function hex(text)
    local ok, out = pcall(BridgeChat.toHex, tostring(text))
    if ok and type(out) == "string" then return out end
    return ""
end

local function unhex(text)
    local ok, out = pcall(BridgeChat.fromHex, tostring(text))
    if ok and type(out) == "string" then return out end
    return ""
end

local function worldAge()
    local h = 0
    pcall(function() h = getGameTime():getWorldAgeHours() end)
    return tonumber(h) or 0
end

local function ensureStore()
    if LLMStore == nil then return false end
    if LLMStore.dir == nil and type(LLMStore.init) == "function" then
        pcall(LLMStore.init)
    end
    return LLMStore.dir ~= nil
end

function LLMRecent.add(kind, text)
    if LLMConfig == nil or type(LLMConfig.get) ~= "function" then return end
    if LLMConfig.get("enabled") ~= true then return end
    if type(text) ~= "string" or text == "" then return end
    if not ensureStore() then return end
    if #text > 300 then text = string.sub(text, 1, 300) end
    local age = worldAge()
    local stamp = "?"
    if type(LLMStore.stamp) == "function" then
        local ok, s = pcall(LLMStore.stamp)
        if ok and type(s) == "string" and s ~= "" then stamp = s end
    end
    local line = "rec|" .. tostring(age) .. "|" .. stamp .. "|" .. tostring(kind or "line") .. "|" .. hex(text)
    pcall(LLMStore.appendLine, LLMRecent.FILE, line)
    local lines = LLMStore.readLines(LLMRecent.FILE)
    if #lines > LLMRecent.MAX_STORED then
        local keep = {}
        local start = #lines - LLMRecent.MAX_STORED + 1
        for i = start, #lines do keep[#keep + 1] = lines[i] end
        LLMStore.writeLines(LLMRecent.FILE, keep)
    end
end

function LLMRecent.read()
    local out = {}
    if LLMStore == nil then return out end
    local lines = LLMStore.readLines(LLMRecent.FILE)
    local now = worldAge()
    local hours = 2
    if LLMConfig ~= nil and type(LLMConfig.get) == "function" then
        hours = tonumber(LLMConfig.get("recentSpeechHours")) or 2
    end
    local dropped = false
    for i = 1, #lines do
        local age, stamp, kind, body = string.match(lines[i], "^rec|([^|]*)|([^|]*)|([^|]*)|(.*)$")
        if age ~= nil then
            local a = tonumber(age) or 0
            if now - a > hours then
                dropped = true
            else
                out[#out + 1] = { age = a, stamp = stamp, kind = kind, text = unhex(body), raw = lines[i] }
            end
        else
            dropped = true
        end
    end
    if dropped then
        local keep = {}
        for i = 1, #out do keep[#keep + 1] = out[i].raw end
        LLMStore.writeLines(LLMRecent.FILE, keep)
    end
    table.sort(out, function(a, b) return a.age > b.age end)
    return out
end

function LLMRecent.buildBlock()
    if LLMConfig == nil or type(LLMConfig.get) ~= "function" then return nil end
    local count = tonumber(LLMConfig.get("recentSpeechCount")) or 0
    if count <= 0 then return nil end
    local list = LLMRecent.read()
    if #list == 0 then return nil end
    local lines = {}
    lines[#lines + 1] = "[RECENTLY SAID]"
    lines[#lines + 1] = "These are things you've said recently through automated in-game scripts. This is you reacting and responding to the environment, the player, and threats."
    for i = 1, math.min(count, #list) do
        lines[#lines + 1] = "[" .. tostring(list[i].stamp) .. "] \"" .. tostring(list[i].text) .. "\""
    end
    return table.concat(lines, "\n")
end

function LLMRecent.install()
    if Bridge ~= nil then
        Bridge.speechHook = LLMRecent.add
    end
end

LLMRecent.install()

if Events ~= nil and Events.OnGameStart ~= nil then
    Events.OnGameStart.Add(function() pcall(LLMRecent.install) end)
end
