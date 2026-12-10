LLMRecent = LLMRecent or {}
LLMRecent.FILE = "recent.txt"
LLMRecent.EVENTS_FILE = "recent-events.txt"
LLMRecent.MAX_STORED = 100
LLMRecent.EVENT_KINDS = {}

local EVENT_KIND_LIST = {
    "fight_end", "fight_at", "kills", "horde", "place", "place_again",
    "city", "city_again", "home", "storage", "job_end", "job_start",
    "job_cancel", "deposit", "loot", "chore_end", "chore_abort", "chore_stop",
    "chore_fail", "chore_blacklist", "fetch", "health_step", "wound", "heal",
    "wash", "sleep", "exercise", "gift", "receive", "dress", "equip", "reload",
    "mag_care", "meet",
    "carry_drop", "drop", "wear", "unwear", "gear", "transmog", "car",
    "player_hurt", "player_dead", "climb_tall_start",
    "climb_tall_done", "affection", "device", "car_enter", "car_exit",
    "car_stop", "car_task", "car_task_done", "car_seat", "car_door",
    "car_mechanic", "car_crash", "car_hurt", "car_health", "car_greet",
    "car_ahead", "car_horde", "car_zombie", "car_fuel", "car_engine",
    "car_light", "car_radio", "car_weather", "car_state", "car_eating",
    "car_drinking", "car_animal", "car_fast", "car_reckless", "car_roadkill",
    "car_lightning",
}

for i = 1, #EVENT_KIND_LIST do
    LLMRecent.EVENT_KINDS[EVENT_KIND_LIST[i]] = true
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

local function appendRecord(file, kind, text, max)
    if LLMStore == nil then return end
    if max ~= nil and max <= 0 then return end
    if not ensureStore() then return end
    if #text > 300 then text = string.sub(text, 1, 300) end
    local age = worldAge()
    local stamp = "?"
    if type(LLMStore.stamp) == "function" then
        local ok, s = pcall(LLMStore.stamp)
        if ok and type(s) == "string" and s ~= "" then stamp = s end
    end
    local line = "rec|" .. tostring(age) .. "|" .. stamp .. "|" .. tostring(kind) .. "|" .. hex(text)
    pcall(LLMStore.appendLine, file, line)
    local lines = LLMStore.readLines(file)
    local cap = max or LLMRecent.MAX_STORED
    if #lines > cap then
        local keep = {}
        local start = #lines - cap + 1
        for i = start, #lines do keep[#keep + 1] = lines[i] end
        LLMStore.writeLines(file, keep)
    end
end

function LLMRecent.add(kind, text)
    if LLMConfig == nil or type(LLMConfig.get) ~= "function" then return end
    if LLMConfig.get("enabled") ~= true then return end
    if type(text) ~= "string" or text == "" then return end
    if LLMRecent.EVENT_KINDS[kind] == true then return LLMRecent.addEvent(kind, text) end
    appendRecord(LLMRecent.FILE, kind or "line", text, LLMRecent.MAX_STORED)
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

function LLMRecent.addEvent(kind, text)
    if LLMStore == nil then return end
    local max = tonumber(LLMConfig.get("recentEventMax")) or 50
    if max <= 0 then return end
    appendRecord(LLMRecent.EVENTS_FILE, kind, text, max)
end

function LLMRecent.readEvents()
    local out = {}
    if LLMStore == nil then return out end
    local lines = LLMStore.readLines(LLMRecent.EVENTS_FILE)
    local now = worldAge()
    local hours = 8
    if LLMConfig ~= nil and type(LLMConfig.get) == "function" then
        hours = tonumber(LLMConfig.get("recentEventHours")) or 8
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
        LLMStore.writeLines(LLMRecent.EVENTS_FILE, keep)
    end
    table.sort(out, function(a, b) return a.age > b.age end)
    return out
end

function LLMRecent.buildEventBlock()
    if LLMConfig == nil or type(LLMConfig.get) ~= "function" then return nil end
    local max = tonumber(LLMConfig.get("recentEventMax")) or 50
    if max <= 0 then return nil end
    local list = LLMRecent.readEvents()
    if #list == 0 then return nil end
    local lines = { "[RECENT EVENTS]",
        "Newest first. receive/loot/fetch = source + item. place first/again = first visit. fight_at = fight end location.",
        "nearbyThreats = zombies within 8 tiles at the busiest moment. targetDist = tiles to the gun target. aimOnly = no shots fired.",
        "kills = confirmed kills. playerHit = the player was hurt. hitEvents = hit events (pellets/multi-target)." }
    for i = 1, math.min(max, #list) do
        lines[#lines + 1] = "[" .. tostring(list[i].stamp) .. "] " .. tostring(list[i].kind) .. " " .. tostring(list[i].text)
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
