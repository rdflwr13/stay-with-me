-- LLMOrders: the hidden <<ORDER token>> catalog that lets an LLM chat reply trigger one
-- existing Bridge command. The LLM is only an intent parser; BridgeOrders/BridgeAgent
-- remain the command owners. Only the player-chat path (LLMAgent) executes a tag;
-- other LLM paths strip the tag without executing.

LLMOrders = LLMOrders or {}

LLMOrders.DEFS = {
    -- Movement / mode
    { group = "Movement/mode", token = "follow", cmd = "go", hint = "follow me" },
    { token = "wait", cmd = "wait", hint = "wait here" },
    { token = "stop", cmd = "stop", hint = "stop and stay put" },
    { token = "rest", cmd = "rest", hint = "rest" },
    { token = "home", cmd = "mode home", hint = "go home" },
    -- Poses
    { group = "Poses", token = "sit", cmd = "sit", hint = "sit down" },
    { token = "stand", cmd = "stand", hint = "stand up" },
    { token = "sleep", cmd = "sleep", hint = "sleep" },
    { token = "getup", cmd = "getup", hint = "get up from a seat or bed" },
    -- Actions
    { group = "Actions", token = "eat", cmd = "eat", hint = "eat something" },
    { token = "smoke", cmd = "smoke", hint = "have a smoke" },
    { token = "store", cmd = "store", hint = "put things away at home" },
    { token = "fuel", cmd = "fuel", hint = "fill a fuel can" },
    { token = "generator", cmd = "generator", hint = "refuel the generator" },
    -- Spacing / torch
    { group = "Spacing/torch", token = "behind", cmd = "keep behind", hint = "stay behind me" },
    { token = "close", cmd = "far off", hint = "stay close" },
    { token = "space", cmd = "far on", hint = "give me space" },
    { token = "torch_off", cmd = "torch off", hint = "torch off" },
    { token = "torch_auto", cmd = "torch auto", hint = "torch auto" },
    -- Combat
    { group = "Combat", token = "bodyguard", cmd = "combat bodyguard", hint = "guard me" },
    { token = "escort", cmd = "combat escort", hint = "escort me" },
    { token = "aggressive", cmd = "combat aggressive", hint = "fight aggressively" },
    { token = "backup", cmd = "combat backup", hint = "stay back and back me up" },
    { token = "stayback", cmd = "combat stayback", hint = "stay back" },
    -- Exercise / washing
    { group = "Exercise/washing", token = "exercise", cmd = "exercise", hint = "start exercising" },
    { token = "exercise_stop", cmd = "exercise stop", hint = "stop exercising" },
    { token = "shower", cmd = "shower start", hint = "take a shower" },
    { token = "shower_stop", cmd = "shower stop", hint = "stop showering" },
    { token = "bath", cmd = "bath start", hint = "take a bath" },
    { token = "bath_stop", cmd = "bath stop", hint = "stop bathing" },
    -- Medical
    { group = "Medical", token = "heal_self", cmd = "heal self", hint = "treat your own wounds" },
    { token = "heal_me", cmd = "heal", hint = "treat my wounds" },
    { token = "heal_stop", cmd = "heal stop", hint = "stop treating wounds" },
    -- Gun policy
    { group = "Gun policy", token = "gun_use_on", cmd = "guns use on", hint = "use guns" },
    { token = "gun_use_off", cmd = "guns use off", hint = "do not use guns" },
    { token = "ammo_free", cmd = "guns reserve free", hint = "fire freely" },
    { token = "ammo_conserve", cmd = "guns reserve conserve", hint = "conserve ammo" },
    { token = "ammo_emergency", cmd = "guns reserve emergency", hint = "only shoot in emergencies" },
    { token = "melee_on", cmd = "guns melee on", hint = "switch to melee up close" },
    { token = "melee_off", cmd = "guns melee off", hint = "do not use melee" },
    { token = "reload_on", cmd = "guns reload on", hint = "reload when idle" },
    { token = "reload_off", cmd = "guns reload off", hint = "do not reload when idle" },
    { token = "mags_on", cmd = "guns mags on", hint = "take care of magazines" },
    { token = "mags_off", cmd = "guns mags off", hint = "do not bother with magazines" },
    -- Car
    { group = "Car", token = "car_out", cmd = "car out", hint = "get out of the car" },
    { token = "car_lock", cmd = "car lock", hint = "lock the car" },
    { token = "car_unlock", cmd = "car unlock", hint = "unlock the car" },
}

LLMOrders.byToken = {}
for i = 1, #LLMOrders.DEFS do
    local def = LLMOrders.DEFS[i]
    LLMOrders.byToken[def.token] = def
end

local function normalize(text)
    local s = tostring(text or "")
    s = string.gsub(s, "^%s+", "")
    s = string.gsub(s, "%s+$", "")
    return string.lower(s)
end

local function shortText(text, maxLen)
    local s = string.gsub(tostring(text or ""), "[\r\n]+", " ")
    s = string.gsub(s, "^%s+", "")
    s = string.gsub(s, "%s+$", "")
    maxLen = maxLen or 32
    if #s > maxLen then s = string.sub(s, 1, maxLen) .. "..." end
    return s
end

function LLMOrders.commandFor(token)
    if type(token) ~= "string" then return nil end
    local def = LLMOrders.byToken[normalize(token)]
    if def == nil then return nil end
    return def.cmd
end

function LLMOrders.enabled()
    if type(LLMConfig) ~= "table" or type(LLMConfig.get) ~= "function" then return false end
    local ok, value = pcall(LLMConfig.get, "llmOrdersEnabled")
    if not ok then return false end
    return value ~= false
end

function LLMOrders.block()
    if not LLMOrders.enabled() then return nil end
    local lines = {}
    lines[#lines + 1] = "[ORDERS]"
    lines[#lines + 1] = "When the player tells you to do one of the actions listed below, do it: reply in character first, then end the reply with one hidden tag in this exact form: <<ORDER token>>"
    lines[#lines + 1] = "Short or soft commands count too when the player tells or asks you to do the action: \"Wait here.\", \"Rest for a bit.\", \"Stay close.\" are all orders. A question about whether you can or will do an action (\"Can you exercise?\", \"Will you eat?\") is not an order: answer it in character and add no tag."
    lines[#lines + 1] = "When the player tells you to stop, quit, or leave something alone (\"Stop.\", \"Stop exercising.\", \"Stop treating.\"), always do it: reply with a short acknowledgement (\"Stopping.\", \"Right.\") and add the matching stop tag. Never say you will keep going or refuse to stop."
    lines[#lines + 1] = "Use only the listed tokens and never invent one. Omit the tag for normal conversation, questions, or requests not on the list. Never add a tag when the player only asks about an action. One order tag at most."
    lines[#lines + 1] = "Earlier replies in the conversation show only the spoken words; every new reply still needs its hidden tags. The tags are invisible and removed before speaking; never mention them."
    lines[#lines + 1] = "Tone tag stays at the start. If you also write the required <<BOND ...>> tag, the reply ends with BOND first and ORDER after it: [tired] Fine. <<BOND 0 0>> <<ORDER wait>>"
    lines[#lines + 1] = "Examples: \"Wait here.\" -> Wait here. <<ORDER wait>>  |  \"Rest for a bit.\" -> Alright. <<ORDER rest>>  |  \"Stay close.\" -> Right. <<ORDER close>>  |  \"Can you exercise?\" -> Yeah, when I'm rested. (no tag)"
    local avail = nil
    pcall(function()
        if type(LLMAwareness) == "table" and type(LLMAwareness.availabilityLine) == "function" then
            avail = LLMAwareness.availabilityLine()
        end
    end)
    if type(avail) == "string" and avail ~= "" then
        local awarenessOn = false
        pcall(function()
            if type(LLMAwareness) == "table" and type(LLMAwareness.enabled) == "function" then
                awarenessOn = LLMAwareness.enabled() == true
            end
        end)
        if not awarenessOn then
            lines[#lines + 1] = "Not available yet: " .. avail
                .. ". If the player tells you to do one of these, say in character that you cannot yet and do not add an <<ORDER ...>> tag."
        end
    end
    local i = 1
    while i <= #LLMOrders.DEFS do
        local group = LLMOrders.DEFS[i].group
        local items = {}
        while i <= #LLMOrders.DEFS and LLMOrders.DEFS[i].group == group do
            local def = LLMOrders.DEFS[i]
            items[#items + 1] = def.token .. " (" .. def.hint .. ")"
            i = i + 1
        end
        lines[#lines + 1] = tostring(group) .. ": " .. table.concat(items, ", ")
    end
    return table.concat(lines, "\n")
end

local TAG_PATTERN = "%s*<<%s*[Oo][Rr][Dd][Ee][Rr]%s*([^>]*)>>"

local function stripAll(text)
    if type(text) ~= "string" then return text, nil, {} end
    local token = nil
    local ignored = {}
    local cleaned = string.gsub(text, TAG_PATTERN, function(body)
        local key = normalize(body)
        if key == "" then
            -- empty tag: removed, nothing to report
        elseif LLMOrders.commandFor(key) ~= nil then
            if token == nil then token = key end
        else
            ignored[#ignored + 1] = key
        end
        return ""
    end)
    cleaned = string.gsub(cleaned, "^%s+", "")
    cleaned = string.gsub(cleaned, "%s+$", "")
    return cleaned, token, ignored
end

function LLMOrders.take(text)
    local cleaned, token, ignored = stripAll(text)
    for i = 1, #ignored do
        print("[LLM] order ignored " .. shortText(ignored[i]))
    end
    return cleaned, token
end

function LLMOrders.strip(text)
    local cleaned = stripAll(text)
    return cleaned
end

function LLMOrders.isOwner(author)
    if type(author) ~= "string" or author == "" then return false end
    if BridgeData == nil or type(BridgeData.owner) ~= "function" then return false end
    local ok, p = pcall(BridgeData.owner)
    if not ok or p == nil then return false end
    local name = nil
    pcall(function() name = p:getDisplayName() end)
    if type(name) ~= "string" or name == "" then return false end
    return author == name
end

function LLMOrders.execute(token)
    if not LLMOrders.enabled() then
        print("[LLM] order ignored " .. shortText(token) .. " (orders off)")
        return nil
    end
    local key = normalize(token)
    local def = LLMOrders.byToken[key]
    if def == nil then
        print("[LLM] order ignored " .. shortText(token))
        return nil
    end
    if LLMBridge == nil or type(LLMBridge.append) ~= "function" then
        print("[LLM] order " .. key .. " -> " .. def.cmd .. " (#nil)")
        return nil
    end
    local num = LLMBridge.append(def.cmd)
    print("[LLM] order " .. key .. " -> " .. def.cmd .. " (#" .. tostring(num) .. ")")
    return num, def.cmd
end
