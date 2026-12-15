BridgeRadArcheryCompat = BridgeRadArcheryCompat or {}
local M = BridgeRadArcheryCompat

local MOD_ID = "RadArchery"
local MOD_IDS = { "RadArchery", "RadArcheryRestrung" }
local RETRY_EVERY = 60
local ticks = 0
local lastArrowByBowType = {}
local ARROW_ROUND = "Base.RadPinpointCarbonArrow"
local ARROW_PACK = "Base.RadPinpointCarbonArrowPack"
local ARROW_CRATE = "Base.RadPinpointCarbonArrowCrate"

M.MOD_ID = MOD_ID
M.MOD_IDS = MOD_IDS
M.RETRY_EVERY = RETRY_EVERY

local function warn(text)
    if M.testing then return end
    print("[BridgeRadArcheryCompat] " .. tostring(text))
end

local function hasMod(mods)
    if mods == nil then return false end
    local function match(id)
        id = tostring(id)
        for _, modId in ipairs(MOD_IDS) do
            if id == modId or id == "\\" .. modId then return true end
        end
        return false
    end
    if type(mods) == "table" then
        for _, id in ipairs(mods) do
            if match(id) then return true end
        end
        return false
    end
    for _, modId in ipairs(MOD_IDS) do
        local ok, yes = pcall(function() return mods:contains(modId) end)
        if ok and yes then return true end
        ok, yes = pcall(function() return mods:contains("\\" .. modId) end)
        if ok and yes then return true end
    end
    local n = 0
    pcall(function() n = mods:size() end)
    for i = 0, n - 1 do
        local id = nil
        pcall(function() id = mods:get(i) end)
        if id ~= nil and match(id) then return true end
    end
    return false
end

function M.active()
    if M.modActive == true then return true end
    local on = false
    pcall(function() on = hasMod(getActivatedMods()) end)
    if on then M.modActive = true end
    return on
end

local function radArchery()
    local mod = rawget(_G, "RadArchery")
    if type(mod) == "table" then return mod end
    return nil
end

local function bowSet()
    local mod = radArchery()
    if mod == nil then return nil end
    local set = mod.Bows
    if type(set) == "table" then return set end
    return nil
end

function M.isBow(item)
    if item == nil then return false end
    local set = bowSet()
    if set == nil then return false end
    local t = nil
    pcall(function() t = item:getType() end)
    return type(t) == "string" and set[t] ~= nil
end

function M.isBowDesc(desc)
    if type(desc) ~= "table" then return false end
    local set = bowSet()
    if set == nil then return false end
    local full = desc.fullType
    if type(full) ~= "string" then return false end
    local module, t = string.match(full, "^([^%.]+)%.(.+)$")
    return module == "Base" and type(t) == "string" and set[t] ~= nil
end

function M.arrowEntries()
    local mod = radArchery()
    if mod == nil then return {} end
    local arrows = mod.BowArrows
    if type(arrows) ~= "table" then return {} end
    local out, seenKey, seenItem = {}, {}, {}
    local function add(key)
        if type(key) ~= "string" or key == "" or seenKey[key] then return end
        local entry = arrows[key]
        if type(entry) ~= "table" then return end
        local item = entry.item
        if type(item) ~= "string" or item == "" or seenItem[item] then return end
        seenKey[key] = true
        seenItem[item] = true
        out[#out + 1] = item
    end
    local pref = mod.BowArrowPreference
    if type(pref) == "table" then
        for _, key in ipairs(pref) do add(key) end
    end
    for key, entry in pairs(arrows) do
        if type(entry) == "table" and type(entry.item) == "string" then add(key) end
    end
    return out
end

function M.archeryLevel()
    if type(isServer) == "function" then
        local srv = false
        pcall(function() srv = isServer() == true end)
        if srv then return nil end
    end
    local skills = rawget(_G, "BridgeSkills")
    if type(skills) ~= "table" or type(skills.level) ~= "function" then return nil end
    local level = nil
    pcall(function() level = skills.level("Archery") end)
    if type(level) ~= "number" then return nil end
    return level
end

local function ensureSkillTracked()
    local data = rawget(_G, "BridgeData")
    local keys = type(data) == "table" and data.SKILL_KEYS or nil
    if type(keys) == "table" then
        local found = false
        for _, k in ipairs(keys) do
            if k == "Archery" then found = true break end
        end
        if not found then keys[#keys + 1] = "Archery" end
    end
    local skills = rawget(_G, "BridgeSkills")
    local tracked = type(skills) == "table" and skills.TRACKED or nil
    if type(tracked) == "table" and tracked ~= keys then
        local found = false
        for _, k in ipairs(tracked) do
            if k == "Archery" then found = true break end
        end
        if not found then tracked[#tracked + 1] = "Archery" end
    end
end

local loadedArrowKey

local function arrowEntryForKey(key)
    local mod = radArchery()
    if mod == nil or type(key) ~= "string" then return nil end
    if type(mod.ArrowByItemKey) == "table" and mod.ArrowByItemKey[key] ~= nil then
        return mod.ArrowByItemKey[key]
    end
    if type(mod.AmmoByItemKey) == "table" and mod.AmmoByItemKey[key] ~= nil then
        return mod.AmmoByItemKey[key]
    end
    return nil
end

local function isArrowType(full)
    return arrowEntryForKey(full) ~= nil
end

local function arrowDamageMulti(item)
    local mod = radArchery()
    if mod == nil then return 1.0 end
    local entry = nil
    local key = loadedArrowKey(item)
    if key == nil and item ~= nil then
        local full = nil
        pcall(function() full = item:getFullType() end)
        if type(full) == "string" then key = lastArrowByBowType[full] end
    end
    entry = arrowEntryForKey(key)
    if entry == nil and type(mod.loadedArrow) == "function" then
        pcall(function() entry = mod.loadedArrow(item) end)
    end
    local mult = entry ~= nil and tonumber(entry.damageMulti) or nil
    if mult == nil or mult ~= mult or mult <= 0 then return 1.0 end
    return mult
end

local function applyBowFields(desc, item)
    if type(desc) ~= "table" then return desc end
    desc.sound = "BowRelease"
    desc.flash = false
    desc.smoke = false
    local mult = arrowDamageMulti(item)
    local minD, maxD = nil, nil
    local script = nil
    pcall(function() script = item:getScriptItem() end)
    if script ~= nil then
        pcall(function() minD = tonumber(script:getMinDamage()) end)
        pcall(function() maxD = tonumber(script:getMaxDamage()) end)
    end
    if minD == nil then minD = tonumber(desc.minDamage) or 0 end
    if maxD == nil then maxD = tonumber(desc.maxDamage) or 0 end
    desc.minDamage = minD * mult
    desc.maxDamage = maxD * mult
    return desc
end

local function inventoryItems(body)
    local scan = rawget(_G, "BridgeInventoryScan")
    if type(scan) == "table" and type(scan.items) == "function" then
        local ok, list = pcall(scan.items, body)
        if ok and type(list) == "table" then return list end
    end
    local out = {}
    pcall(function()
        local inv = body:getInventory()
        local items = inv:getItems()
        for i = 0, items:size() - 1 do
            out[#out + 1] = items:get(i)
        end
    end)
    return out
end

local function findBowItem(body, desc)
    if body == nil or type(desc) ~= "table" then return nil end
    local full = desc.fullType
    if type(full) ~= "string" then return nil end
    local mark = nil
    local rules = rawget(_G, "BridgeGunRules")
    if type(rules) == "table" then mark = rules.MARK end
    local function matches(it)
        if not M.isBow(it) then return false end
        local itFull = nil
        pcall(function() itFull = it:getFullType() end)
        return itFull == full
    end
    local function isMarked(it)
        local marked = false
        if type(mark) == "string" then
            pcall(function()
                local md = it:getModData()
                marked = type(md) == "table" and md[mark] == true
            end)
        end
        return marked
    end
    local primary, secondary = nil, nil
    pcall(function() primary = body:getPrimaryHandItem() end)
    pcall(function() secondary = body:getSecondaryHandItem() end)
    if matches(primary) then return primary end
    if matches(secondary) then return secondary end
    local fallback = nil
    for _, it in ipairs(inventoryItems(body)) do
        if matches(it) then
            if isMarked(it) then return it end
            if fallback == nil then fallback = it end
        end
    end
    return fallback
end

local function setLoadedArrow(item, fullType)
    if item == nil or type(fullType) ~= "string" or fullType == "" then return end
    pcall(function()
        local md = item:getModData()
        if type(md) == "table" then md.RadArchery_loadedArrow = fullType end
    end)
end

loadedArrowKey = function(item)
    if item == nil then return nil end
    local key = nil
    pcall(function()
        local md = item:getModData()
        if type(md) == "table" and type(md.RadArchery_loadedArrow) == "string" then
            key = md.RadArchery_loadedArrow
        end
    end)
    if type(key) == "string" and key ~= "" then return key end
    return nil
end

local function installUnnockGuard()
    if M.unnockGuarded then return true end
    local mod = radArchery()
    if mod == nil or type(mod.unnockNow) ~= "function" then return false end
    local baseUnnockNow = mod.unnockNow
    mod.unnockNow = function(character, bow)
        local isPlayer = false
        pcall(function() isPlayer = instanceof(character, "IsoPlayer") == true end)
        if isPlayer then return baseUnnockNow(character, bow) end
        local ok, result = pcall(function()
            local arrow = mod.loadedArrow(bow)
            local landed = mod.stowArrow(character, arrow and arrow.item or "Base.RadCarvedArrow")
            if landed == nil then return false end
            bow:setCurrentAmmoCount(0)
            return true
        end)
        if ok then return result end
        return false
    end
    M.unnockGuarded = true
    return true
end

function M.install(quiet)
    if M.installed then return true end
    if not M.active() then return false end
    local rules = rawget(_G, "BridgeGunRules")
    if type(rules) ~= "table" then return false end
    if type(rules.describe) ~= "function" or type(rules.ammoTypesFor) ~= "function"
            or type(rules.setRounds) ~= "function" or type(rules.loadedRoundType) ~= "function"
            or type(rules.hitChance) ~= "function" or type(rules.aimTicks) ~= "function"
            or type(rules.effectiveRange) ~= "function" or type(rules.removeOneLooseRound) ~= "function"
            or type(rules.shotDesc) ~= "function" or type(rules.boxTypesFor) ~= "function"
            or type(rules.findAmmoBox) ~= "function" or type(rules.cartonBreakdown) ~= "function" then
        return false
    end
    ensureSkillTracked()
    installUnnockGuard()
    local baseDescribe = rules.describe
    local baseAmmoTypesFor = rules.ammoTypesFor
    local baseSetRounds = rules.setRounds
    local baseLoadedRoundType = rules.loadedRoundType
    local baseHitChance = rules.hitChance
    local baseAimTicks = rules.aimTicks
    local baseEffectiveRange = rules.effectiveRange
    local baseRemoveOneLooseRound = rules.removeOneLooseRound
    local baseShotDesc = rules.shotDesc
    local baseBoxTypesFor = rules.boxTypesFor
    local baseFindAmmoBox = rules.findAmmoBox
    local baseCartonBreakdown = rules.cartonBreakdown

    rules.describe = function(item)
        local desc = baseDescribe(item)
        if type(desc) == "table" and M.isBow(item) then applyBowFields(desc, item) end
        return desc
    end

    rules.ammoTypesFor = function(desc, owner)
        if M.isBowDesc(desc) then return M.arrowEntries() end
        return baseAmmoTypesFor(desc, owner)
    end

    rules.setRounds = function(item, rounds, containsClip)
        if M.isBow(item) then return baseSetRounds(item, rounds, false) end
        return baseSetRounds(item, rounds, containsClip)
    end

    rules.loadedRoundType = function(item)
        if M.isBow(item) then
            local key = loadedArrowKey(item)
            if key == nil then
                local full = nil
                pcall(function() full = item:getFullType() end)
                if type(full) == "string" then key = lastArrowByBowType[full] end
            end
            if key ~= nil then return key end
        end
        return baseLoadedRoundType(item)
    end

    rules.hitChance = function(gun, distance, moving, aimingLevel)
        if M.isBowDesc(gun) then
            local level = M.archeryLevel()
            if level ~= nil then aimingLevel = level end
        end
        return baseHitChance(gun, distance, moving, aimingLevel)
    end

    rules.aimTicks = function(desc, aimingLevel)
        if M.isBowDesc(desc) then
            local level = M.archeryLevel()
            if level ~= nil then aimingLevel = level end
        end
        return baseAimTicks(desc, aimingLevel)
    end

    rules.effectiveRange = function(desc, aimingLevel)
        if M.isBowDesc(desc) then
            local level = M.archeryLevel()
            if level ~= nil then aimingLevel = level end
        end
        return baseEffectiveRange(desc, aimingLevel)
    end

    rules.removeOneLooseRound = function(body, desc, items, owner)
        local removed = baseRemoveOneLooseRound(body, desc, items, owner)
        if removed ~= nil and M.isBowDesc(desc) then
            local full = nil
            pcall(function() full = removed:getFullType() end)
            if isArrowType(full) then
                if type(desc.fullType) == "string" then lastArrowByBowType[desc.fullType] = full end
                local set = false
                local function try(it)
                    if it == nil or not M.isBow(it) then return end
                    local itFull = nil
                    pcall(function() itFull = it:getFullType() end)
                    if itFull == desc.fullType then
                        setLoadedArrow(it, full)
                        set = true
                    end
                end
                pcall(function() try(body:getPrimaryHandItem()) end)
                pcall(function() try(body:getSecondaryHandItem()) end)
                for _, it in ipairs(inventoryItems(body)) do try(it) end
                local gf = rawget(_G, "BridgeGunfight")
                if gf ~= nil and gf.gunItem ~= nil then try(gf.gunItem) end
                if not M.testing then
                    warn("loaded arrow " .. tostring(full) .. " set=" .. tostring(set))
                end
            end
        end
        return removed
    end

    rules.shotDesc = function(desc, item)
        local out = baseShotDesc(desc, item)
        if type(out) == "table" and M.isBowDesc(out) and M.isBow(item) then
            applyBowFields(out, item)
        end
        return out
    end

    rules.boxTypesFor = function(roundType, gun)
        local out = baseBoxTypesFor(roundType, gun)
        if M.isBowDesc(gun) and roundType == ARROW_ROUND then
            local seen = {}
            for _, t in ipairs(out) do seen[t] = true end
            if not seen[ARROW_PACK] then out[#out + 1] = ARROW_PACK end
        end
        return out
    end

    rules.findAmmoBox = function(body, gun, items, owner)
        local best = baseFindAmmoBox(body, gun, items, owner)
        if best ~= nil or not M.isBowDesc(gun) then return best end
        local list = items
        if type(list) ~= "table" then
            local ok, scanned = pcall(function() return BridgeInventoryScan.items(body) end)
            if ok and type(scanned) == "table" then list = scanned else list = {} end
        end
        for _, item in ipairs(list) do
            local full = nil
            pcall(function() full = item:getFullType() end)
            if full == ARROW_CRATE then
                local spec = BridgeGunRules.unpackOf(full)
                if spec ~= nil then
                    return { item = item, type = full, out = ARROW_PACK, amount = spec.amount, ticks = spec.ticks }
                end
            end
        end
        return nil
    end

    rules.cartonBreakdown = function(itemType)
        local bd, why, spec = baseCartonBreakdown(itemType)
        if bd ~= nil or itemType ~= ARROW_CRATE then return bd, why, spec end
        local s = BridgeGunRules.unpackOf(itemType)
        if s == nil then return bd, why, spec end
        local amount = math.floor(tonumber(s.amount) or 0)
        if amount <= 1 then return bd, why, spec end
        local out = s.exactOut
        if out == nil and type(s.out) == "table" and #s.out == 1 then out = s.out[1] end
        if out ~= ARROW_PACK then return bd, why, spec end
        return { out = out, amount = amount, ticks = s.ticks }, nil, s
    end

    M.installed = true
    M.lastFailure = nil
    if not quiet and not M.reported then
        M.reported = true
        warn("installed: RadArchery bow integration")
    end
    return true
end

function M.status()
    return string.format("installed=%s mod=%s", tostring(M.installed == true), tostring(M.active() == true))
end

M.install(true)

if type(Events) == "table" and Events.OnGameStart ~= nil and Events.OnGameStart.Add ~= nil then
    Events.OnGameStart.Add(function()
        if M.active() then
            M.install(false)
            installUnnockGuard()
        end
    end)
end

if type(Events) == "table" and Events.OnTick ~= nil and Events.OnTick.Add ~= nil then
    Events.OnTick.Add(function()
        ticks = ticks + 1
        if ticks % RETRY_EVERY ~= 0 then return end
        if not M.active() then return end
        if not M.installed then pcall(M.install, false) end
        if not M.unnockGuarded then pcall(installUnnockGuard) end
    end)
end
