-- LLMOrders: the hidden <<ORDER token>> catalog that lets an LLM chat reply trigger one
-- existing Bridge command. The LLM is only an intent parser; BridgeOrders/BridgeAgent
-- remain the command owners. Only the player-chat path (LLMAgent) executes a tag;
-- other LLM paths strip the tag without executing.

LLMOrders = LLMOrders or {}
LLMOrders.silence = nil

LLMOrders.DEFS = {
    -- Movement / mode
    { group = "Movement/mode", token = "follow", cmd = "go", hint = "follow me" },
    { token = "wait", cmd = "wait", hint = "wait here" },
    { token = "stop", cmd = "stop", hint = "stop any current job, chore, cleaning or exercise and stay put" },
    { token = "rest", cmd = "rest", hint = "rest" },
    { token = "home", cmd = "mode home", hint = "go home" },
    -- Poses
    { group = "Poses", token = "sit", cmd = "sit", hint = "sit down" },
    { token = "stand", cmd = "stand", hint = "stand up" },
    { token = "sleep", cmd = "sleep", hint = "sleep" },
    { token = "getup", cmd = "getup", hint = "get up from a seat or bed" },
    -- Actions
    { group = "Actions", token = "eat", cmd = "eat", hint = "eat something" },
    { token = "cook", cmd = "cook", hint = "cook or reheat food she is carrying" },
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
    -- Doors
    { group = "Doors", token = "doors_follow_off", cmd = "autoclose follow off", hint = "while following, do not auto-close doors" },
    { token = "doors_follow_opened", cmd = "autoclose follow opened", hint = "while following, close doors she opened" },
    { token = "doors_follow_all", cmd = "autoclose follow all", hint = "while following, close all doors" },
    { token = "doors_work_off", cmd = "autoclose work off", hint = "while working, do not auto-close doors" },
    { token = "doors_work_opened", cmd = "autoclose work opened", hint = "while working, close doors she opened" },
    { token = "doors_work_all", cmd = "autoclose work all", hint = "while working, close all doors" },
    -- Gear/reading
    { group = "Gear/reading", token = "weapon_off", cmd = "weapon off", hint = "put away the assigned melee weapon" },
    { token = "gun_off", cmd = "gun off", hint = "put away the assigned gun" },
    { token = "read_stop", cmd = "read stop", hint = "stop reading" },
    -- Clothing
    { group = "Clothing", token = "take_off_hat", cmd = "takeoff hat", hint = "take off hat" },
    { token = "take_off_outer", cmd = "takeoff outer", hint = "take off jacket or coat" },
    { token = "take_off_top", cmd = "takeoff top", hint = "take off shirt or top" },
    { token = "take_off_legs", cmd = "takeoff legs", hint = "take off pants or skirt" },
    { token = "take_off_shoes", cmd = "takeoff shoes", hint = "take off shoes and socks" },
    { token = "take_off_gloves", cmd = "takeoff gloves", hint = "take off gloves" },
    { token = "take_off_face", cmd = "takeoff face", hint = "take off mask or eyewear" },
    { token = "take_off_neck", cmd = "takeoff neck", hint = "take off scarf or necklace" },
    { token = "take_off_full", cmd = "takeoff full", hint = "take off a full suit or dress" },
    { token = "take_off_all", cmd = "takeoff all", hint = "take off all clothes" },
    -- Jobs here
    { group = "Jobs here", token = "clean", cmd = "jobhere cleanUp", hint = "clean up stains around the player" },
    { token = "clear_plants", cmd = "jobhere clearPlants", hint = "clear plants around the player" },
    { token = "chop", cmd = "jobhere chopTree", hint = "chop trees around the player" },
    { token = "move_corpses", cmd = "jobhere moveCorpses", hint = "move corpses around the player (needs a corpse pile)" },
    { token = "open_doors", cmd = "jobhere openDoors", hint = "open doors around the player" },
    { token = "close_doors", cmd = "jobhere closeDoors", hint = "close doors around the player" },
    { token = "open_windows", cmd = "jobhere openWindows", hint = "open windows around the player" },
    { token = "close_windows", cmd = "jobhere closeWindows", hint = "close windows around the player" },
    { token = "open_curtains", cmd = "jobhere openCurtains", hint = "open curtains around the player" },
    { token = "close_curtains", cmd = "jobhere closeCurtains", hint = "close curtains around the player" },
    { token = "lights_on", cmd = "jobhere lightsOn", hint = "turn on lights around the player" },
    { token = "lights_off", cmd = "jobhere lightsOff", hint = "turn off lights around the player" },
    -- Home chores
    { group = "Home chores", token = "clean_house", cmd = "chores do clean", hint = "clean the whole house at home" },
    { token = "tidy_yard", cmd = "chores do yard", hint = "clear plants across the yard at home" },
    { token = "chop_home", cmd = "chores do chop", hint = "chop trees on the home grounds" },
    { token = "close_windows_home", cmd = "chores do closeWindows", hint = "close open windows across the home" },
    { token = "close_curtains_home", cmd = "chores do closeCurtains", hint = "close curtains across the home" },
    { token = "move_corpses_home", cmd = "chores do corpses", hint = "move corpses at home (needs a corpse pile)" },
    { token = "do_chores", cmd = "chores do next", hint = "start whatever chore is needed at home" },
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
    lines[#lines + 1] = "When the player tells you to stop, quit, or leave something alone, reply with a short acknowledgement (\"Stopping.\", \"Right.\") and add the matching stop tag. Use the specific stop token when the catalog has one for that action (exercise_stop, shower_stop, bath_stop, heal_stop, read_stop). For cleaning, jobs, chores, or anything without its own stop token, use the generic <<ORDER stop>>; it cancels whatever she is doing now and leaves mind-the-house/home mode. There is no clean_stop or per-job stop token. Never say she will keep going or refuse to stop."
    lines[#lines + 1] = "Orders run silently after your reply; Bridge will not add a second spoken line. Job, chore, and clothing orders can still be refused out loud by Bridge in other flows (nothing to do, missing tools, not at home, already busy), so reply briefly in character and never claim the task is finished or promise it will succeed."
    lines[#lines + 1] = "Use only the listed tokens and never invent one. Omit the tag for normal conversation, questions, or requests not on the list. Never add a tag when the player only asks about an action. One order tag at most."
    lines[#lines + 1] = "Earlier replies in the conversation show only the spoken words; every new reply still needs its hidden tags. The tags are invisible and removed before speaking; never mention them."
    lines[#lines + 1] = "Output only the spoken reply and its hidden tags. Decide silently: never write reasoning, token analysis, drafts, or self-corrections in the reply."
    lines[#lines + 1] = "Tone tag stays at the start. If you also write the required <<BOND ...>> tag, the reply ends with BOND first and ORDER after it: [tired] Fine. <<BOND 0 0>> <<ORDER wait>>"
    lines[#lines + 1] = "Examples: \"Wait here.\" -> Wait here. <<ORDER wait>>  |  \"Rest for a bit.\" -> Alright. <<ORDER rest>>  |  \"Stay close.\" -> Right. <<ORDER close>>  |  \"Can you exercise?\" -> Yeah, when I'm rested. (no tag)  |  \"Take off your hat.\" -> Sure. <<ORDER take_off_hat>>  |  \"Clean up here.\" -> On it. <<ORDER clean>>  |  \"Clean the house.\" -> Right. <<ORDER clean_house>>  |  \"Cook something.\" -> On it. <<ORDER cook>>  |  \"Stop cleaning.\" -> Right. <<ORDER stop>>  |  \"Stop exercising.\" -> Stopping. <<ORDER exercise_stop>>"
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
                .. ". If the player tells you to do one of these actions, jobs, or chores, say in character that you cannot yet and do not add an <<ORDER ...>> tag."
        end
    end
    local i = 1
    while i <= #LLMOrders.DEFS do
        local group = LLMOrders.DEFS[i].group
        local items = {}
        while i <= #LLMOrders.DEFS and (LLMOrders.DEFS[i].group == group or LLMOrders.DEFS[i].group == nil) do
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

function LLMOrders.suppressBridgeSpeech()
    local s = LLMOrders.silence
    if s == nil then return false end
    local ack = type(Bridge) == "table" and tonumber(Bridge.ack) or 0
    if ack ~= s.num then
        if ack > s.num then LLMOrders.silence = nil end
        return false
    end
    local result = type(Bridge) == "table" and tostring(Bridge.result or "") or ""
    local prefix = tostring(s.num) .. ":"
    if string.sub(result, 1, #prefix) == prefix then
        LLMOrders.silence = nil
        return false
    end
    return true
end

function LLMOrders.execute(token, suppressBridge)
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
    if num ~= nil and suppressBridge == true then
        LLMOrders.silence = { num = num }
    end
    print("[LLM] order " .. key .. " -> " .. def.cmd .. " (#" .. tostring(num) .. ")")
    return num, def.cmd
end
