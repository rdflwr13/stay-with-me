LLMStore = LLMStore or {}

LLMStore.ROOT = "bridge/llm"
LLMStore.MAX_MEMORIES = 60
LLMStore.MAX_TURNS = 200
LLMStore.KEEP_TURNS = 100
LLMStore.INJECT_MEMORIES = 12
LLMStore.INJECT_TURNS = 10

LLMStore.dir = nil
LLMStore.nextMem = 1
LLMStore.nextTurn = 1

local function sanitize(text)
    local s = tostring(text or "")
    s = string.gsub(s, "[^%w%-_]", "_")
    if s == "" then s = "unknown" end
    return s
end

local function worldKey()
    local key = nil
    pcall(function()
        local w = getWorld()
        key = tostring(w:getGameMode()) .. "_" .. tostring(w:getWorld())
    end)
    if key == nil or key == "" then key = "save" end
    return sanitize(key)
end

local function playerKey()
    local name = nil
    pcall(function()
        local p = getPlayer()
        if p ~= nil then name = p:getUsername() end
    end)
    if name == nil or name == "" then
        pcall(function()
            local p = getPlayer()
            if p ~= nil then name = p:getDisplayName() end
        end)
    end
    if name == nil or name == "" then name = "player" end
    return sanitize(name)
end

function LLMStore.path(file)
    if LLMStore.dir == nil then return nil end
    return LLMStore.dir .. "/" .. file
end

local function hasWorld()
    local ok = false
    pcall(function()
        local w = getWorld()
        local p = getPlayer()
        ok = w ~= nil and p ~= nil
    end)
    return ok
end

function LLMStore.init()
    if not hasWorld() then
        LLMStore.dir = nil
        return nil
    end
    local dir = LLMStore.ROOT .. "/" .. worldKey() .. "/" .. playerKey()
    if LLMStore.dir == dir then return dir end
    LLMStore.dir = dir
    LLMStore.nextMem = 1
    LLMStore.nextTurn = 1
    return dir
end

function LLMStore.readLines(file)
    local out = {}
    local path = LLMStore.path(file)
    if path == nil then return out end
    local r = getFileReader(path, false)
    if r == nil then return out end
    while true do
        local line = r:readLine()
        if line == nil then break end
        if line ~= "" then out[#out + 1] = line end
    end
    r:close()
    return out
end

function LLMStore.writeLines(file, lines)
    local path = LLMStore.path(file)
    if path == nil then return false end
    local w = getFileWriter(path, true, false)
    if w == nil then return false end
    for i = 1, #lines do
        w:write(lines[i] .. "\r\n")
    end
    w:close()
    return true
end

function LLMStore.appendLine(file, line)
    local path = LLMStore.path(file)
    if path == nil then return false end
    local w = getFileWriter(path, true, true)
    if w == nil then return false end
    w:write(line .. "\r\n")
    w:close()
    return true
end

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

function LLMStore.readSettings()
    local t = {}
    local lines = LLMStore.readLines("settings.txt")
    for i = 1, #lines do
        local k, v = string.match(lines[i], "^([^=]+)=(.*)$")
        if k ~= nil then
            if k == "systemPrompt" then
                t[k] = unhex(v)
            else
                t[k] = v
            end
        end
    end
    return t
end

function LLMStore.writeSettings(t)
    local lines = {}
    if t.model ~= nil then lines[#lines + 1] = "model=" .. tostring(t.model) end
    if t.temperature ~= nil then lines[#lines + 1] = "temperature=" .. tostring(t.temperature) end
    if t.maxTokens ~= nil then lines[#lines + 1] = "maxTokens=" .. tostring(t.maxTokens) end
    if t.systemPrompt ~= nil then lines[#lines + 1] = "systemPrompt=" .. hex(t.systemPrompt) end
    return LLMStore.writeLines("settings.txt", lines)
end

function LLMStore.readMemories()
    local out = {}
    local lines = LLMStore.readLines("memories.txt")
    for i = 1, #lines do
        local id, tag, weight, text = string.match(lines[i], "^mem|(%d+)|([^|]*)|(%d+)|(.*)$")
        if id ~= nil then
            local n = tonumber(id)
            if n ~= nil then
                if n >= LLMStore.nextMem then LLMStore.nextMem = n + 1 end
                out[#out + 1] = { id = n, tag = tag, weight = tonumber(weight) or 1, text = unhex(text) }
            end
        end
    end
    return out
end

function LLMStore.writeMemories(list)
    local lines = {}
    for i = 1, #list do
        local m = list[i]
        lines[#lines + 1] = "mem|" .. tostring(m.id) .. "|" .. tostring(m.tag) .. "|"
            .. tostring(m.weight) .. "|" .. hex(m.text)
    end
    return LLMStore.writeLines("memories.txt", lines)
end

function LLMStore.addMemory(tag, weight, text)
    if type(text) ~= "string" or text == "" then return nil end
    local list = LLMStore.readMemories()
    for i = 1, #list do
        if list[i].text == text then return list[i].id end
    end
    local m = { id = LLMStore.nextMem, tag = tag or "event", weight = tonumber(weight) or 1, text = text }
    LLMStore.nextMem = LLMStore.nextMem + 1
    list[#list + 1] = m
    if #list > LLMStore.MAX_MEMORIES then
        table.sort(list, function(a, b)
            if a.weight ~= b.weight then return a.weight > b.weight end
            return a.id > b.id
        end)
        local kept = {}
        for i = 1, LLMStore.MAX_MEMORIES do kept[i] = list[i] end
        list = kept
    end
    LLMStore.writeMemories(list)
    return m.id
end

function LLMStore.topMemories(count)
    local list = LLMStore.readMemories()
    table.sort(list, function(a, b)
        if a.weight ~= b.weight then return a.weight > b.weight end
        return a.id > b.id
    end)
    local out = {}
    for i = 1, math.min(count or LLMStore.INJECT_MEMORIES, #list) do
        out[#out + 1] = list[i].text
    end
    return out
end

function LLMStore.readHistory()
    local out = {}
    local lines = LLMStore.readLines("history.txt")
    for i = 1, #lines do
        local seq, player, reply = string.match(lines[i], "^turn|(%d+)|([^|]*)|(.*)$")
        if seq ~= nil then
            local n = tonumber(seq)
            if n ~= nil then
                if n >= LLMStore.nextTurn then LLMStore.nextTurn = n + 1 end
                out[#out + 1] = { seq = n, player = unhex(player), reply = unhex(reply) }
            end
        end
    end
    return out
end

function LLMStore.addTurn(playerText, replyText)
    local seq = LLMStore.nextTurn
    LLMStore.nextTurn = seq + 1
    LLMStore.appendLine("history.txt", "turn|" .. tostring(seq) .. "|" .. hex(playerText) .. "|" .. hex(replyText))
    local count = 0
    local lines = LLMStore.readLines("history.txt")
    count = #lines
    if count > LLMStore.MAX_TURNS then
        local keep = {}
        local start = count - LLMStore.KEEP_TURNS + 1
        for i = start, count do keep[#keep + 1] = lines[i] end
        LLMStore.writeLines("history.txt", keep)
    end
    return seq
end

function LLMStore.recentTurns(count)
    local list = LLMStore.readHistory()
    local out = {}
    local start = #list - (count or LLMStore.INJECT_TURNS) + 1
    if start < 1 then start = 1 end
    for i = start, #list do out[#out + 1] = list[i] end
    return out
end

function LLMStore.packMessages(systemText, memories, turns, playerText, stateText)
    local lines = {}
    local sys = systemText or ""
    lines[#lines + 1] = "system|" .. hex(sys)
    local inject = LLMStore.injectBlock()
    if inject ~= nil and inject ~= "" then
        lines[#lines + 1] = "system|" .. hex(inject)
    end
    for i = 1, #turns do
        lines[#lines + 1] = "user|" .. hex(turns[i].player)
        lines[#lines + 1] = "assistant|" .. hex(turns[i].reply)
    end
    local user = playerText or ""
    if stateText ~= nil and stateText ~= "" then user = user .. "\n" .. stateText end
    lines[#lines + 1] = "user|" .. hex(user)
    return table.concat(lines, "\n")
end

function LLMStore.bondLine()
    local rel = nil
    pcall(function()
        if BridgeData ~= nil and type(BridgeData.relOf) == "function" then
            rel = BridgeData.relOf(Bridge.store)
        end
    end)
    if rel == nil then return nil end

    local days = tonumber(rel.days) or 0
    local f = tonumber(rel.f) or 0
    local r = tonumber(rel.r) or 0

    local tier = "Known"
    pcall(function()
        if BridgeData ~= nil and type(BridgeData.relTier) == "function" then
            tier = BridgeData.relTier(rel)
        end
    end)

    local phrase = "You barely know them. Do not volunteer anything."
    if tier == "Cold" then
        phrase = "You do not trust them. Say as little as you can."
    elseif tier == "Pal" then
        phrase = "You are getting along. You can tease them."
    elseif tier == "Friend" then
        phrase = "You are friends. You can admit you are glad they are here."
    elseif tier == "Close" then
        phrase = "You are close. You can say the true thing instead of the safe one."
    end

    local line = "[BOND] Day " .. tostring(days) .. " together. " .. phrase

    local romance = false
    pcall(function()
        if BridgeSocial ~= nil and type(BridgeSocial.romanceOpen) == "function" then
            romance = BridgeSocial.romanceOpen(rel) == true
        end
    end)
    if romance then
        if r >= 50 then
            line = line .. " You love them. You have not said it plainly."
        elseif r >= 25 then
            line = line .. " Something is there. Neither of you has said it."
        end
    end
    return line
end

function LLMStore.injectBlock()
    local parts = {}
    local bond = LLMStore.bondLine()
    if bond ~= nil then parts[#parts + 1] = bond end
    local mems = LLMStore.topMemories(LLMStore.INJECT_MEMORIES)
    if #mems > 0 then
        parts[#parts + 1] = "[REMEMBER] " .. table.concat(mems, " ")
    end
    if #parts == 0 then return nil end
    return table.concat(parts, "\n")
end