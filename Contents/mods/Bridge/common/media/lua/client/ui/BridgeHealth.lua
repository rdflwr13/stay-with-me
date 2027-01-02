require "ISUI/ISCollapsableWindow"
require "ISUI/ISScrollingListBox"
require "ISUI/ISButton"
require "ISUI/ISPanel"
require "ISUI/ISContextMenu"
require "TimedActions/ISBaseTimedAction"

BridgeHealth = BridgeHealth or {}

local BASE_W = 420
local BASE_H = 360
local PANEL_BASE_H = 322
local DIAG_W = 123
local DIAG_H = 302
local FONT = UIFont.Small

local COL_BAD = { 0.89, 0.28, 0.28 }
local COL_GOOD = { 0.28, 0.89, 0.28 }
local COL_WARN = { 1, 0.28, 0 }
local COL_INFECT = { 1, 0.28, 0 }
local TONES = { bad = COL_BAD, good = COL_GOOD, warn = COL_WARN, infect = COL_INFECT }

local PART_FILE = {
    Head = "head", Neck = "neck", Torso_Upper = "chest", Torso_Lower = "abdomen", Groin = "groin",
    UpperArm_L = "upperarm_left", UpperArm_R = "upperarm_right",
    ForeArm_L = "lowerarm_left", ForeArm_R = "lowerarm_right",
    Hand_L = "hand_left", Hand_R = "hand_right",
    UpperLeg_L = "upperleg_left", UpperLeg_R = "upperleg_right",
    LowerLeg_L = "lowerleg_left", LowerLeg_R = "lowerleg_right",
    Foot_L = "foot_left", Foot_R = "foot_right",
}

local SIG_FLAGS = {
    "scratched", "cut", "deep", "bitten", "bleeding", "glass", "bullet", "fracture",
    "splint", "infected", "burn", "burnWash", "stitched", "bandaged", "dirty", "alcohol",
}

BridgeHealth.ACTION_KEY = {
    bandage = "ContextMenu_Bandage",
    unbandage = "ContextMenu_Remove_Bandage",
    disinfect = "ContextMenu_Disinfect",
    stitch = "ContextMenu_Stitch",
    splint = "ContextMenu_Splint",
    glass = "ContextMenu_Remove_Glass",
    bullet = "ContextMenu_Remove_Bullet",
    burn = "ContextMenu_Clean_Burn",
}

BridgeHealth.window = nil
BridgeHealth.panel = nil
BridgeHealth.textureStatus = { base = false, overlays = 0, missing = {} }

local function log(text)
    if BridgeLog ~= nil and type(BridgeLog.on) == "function" and BridgeLog.on() then
        print("[BridgeHealth] " .. tostring(text))
    end
end

local function round(value)
    if type(value) ~= "number" or value ~= value then return 0 end
    return math.floor(value + 0.5)
end

local function fontH()
    local h = 12
    pcall(function() h = getTextManager():getFontHeight(FONT) end)
    return tonumber(h) or 12
end

local function textW(text)
    local w = 0
    pcall(function() w = getTextManager():MeasureStringX(FONT, tostring(text or "")) end)
    return tonumber(w) or 0
end

local function textOr(key, fallback)
    local out = fallback or key
    if key ~= nil then pcall(function() out = getText(key) end) end
    return out
end

function BridgeHealth.scale()
    if BridgeUIScale ~= nil and type(BridgeUIScale.effectiveFor) == "function" then
        return BridgeUIScale.effectiveFor(BASE_W, BASE_H)
    end
    return 1
end

function BridgeHealth.enabled()
    return BridgeHeal ~= nil and type(BridgeHeal.companionInjuryOn) == "function"
        and BridgeHeal.companionInjuryOn() == true
end

local function sevFrom(getter, hi, lo)
    local t = 0
    pcall(function() t = getter() end)
    t = tonumber(t) or 0
    if t > hi then return "IGUI_health_Severe" end
    if t > lo then return "IGUI_health_Moderate" end
    return nil
end

local function pushLine(lines, key, argKey, tone)
    local arg = nil
    if argKey ~= nil then
        arg = argKey
        pcall(function() arg = getText(argKey) end)
    end
    lines[#lines + 1] = { key = key, argKey = argKey, arg = arg, tone = tone }
end

local function woundLines(w)
    local lines = {}
    local part = w.part
    if w.bitten then pushLine(lines, "IGUI_health_Bitten", nil, "bad") end
    if w.deep then
        local sev = sevFrom(function() return part:getDeepWoundTime() end, 10, 8)
        pushLine(lines, "IGUI_health_DeepWound", sev, "bad")
    end
    if w.cut then
        local sev = sevFrom(function() return part:getCutTime() end, 17, 14)
        pushLine(lines, "IGUI_health_Cut", sev, "bad")
    end
    if w.scratched then
        local sev = sevFrom(function() return part:getScratchTime() end, 17, 14)
        pushLine(lines, "IGUI_health_Scratched", sev, "bad")
    end
    if w.bleeding then pushLine(lines, "IGUI_health_Bleeding", nil, "bad") end
    if w.glass then pushLine(lines, "IGUI_health_LodgedGlassShards", nil, "bad") end
    if w.bullet then pushLine(lines, "IGUI_health_LodgedBullet", nil, "bad") end
    if w.fracture then
        local sev = sevFrom(function() return part:getFractureTime() end, 50, 20)
        pushLine(lines, "IGUI_health_Fracture", sev, "bad")
    end
    if w.burn then
        pushLine(lines, "IGUI_health_Burned", w.burnWash and "IGUI_health_NeedCleaning" or nil, "bad")
    end
    if w.infected then pushLine(lines, "IGUI_health_Infected", nil, "infect") end
    if w.stitched then
        local arg = "IGUI_health_NeedTime"
        local st = 0
        pcall(function() st = part:getStitchTime() end)
        if (tonumber(st) or 0) > 40 then arg = "IGUI_health_Good" end
        pushLine(lines, "IGUI_health_Stitched", arg, "good")
    end
    if w.splint then
        local arg = nil
        local factor, ft = 0, 0
        pcall(function() factor = part:getSplintFactor() end)
        pcall(function() ft = part:getFractureTime() end)
        if (tonumber(factor) or 0) > 4 then
            arg = "IGUI_health_Good"
        elseif (tonumber(ft) or 0) > 2 then
            arg = "IGUI_health_Moderate"
        end
        pushLine(lines, "IGUI_health_Splinted", arg, "good")
    end
    if w.bandaged then
        if w.dirty then
            pushLine(lines, "IGUI_health_DirtyBandage", nil, "warn")
        else
            pushLine(lines, "IGUI_health_Bandaged", nil, "good")
        end
    end
    if #lines == 0 and w.we ~= nil and type(BridgeWoundExpCompat) == "table"
            and type(BridgeWoundExpCompat.describe) == "function" then
        local s = nil
        pcall(function() s = BridgeWoundExpCompat.describe(w.we) end)
        if s ~= nil and s ~= "" then
            lines[#lines + 1] = { key = tostring(s), raw = true, arg = nil, tone = "bad" }
        end
    end
    return lines
end

function BridgeHealth.partSig(w)
    if w == nil then return "" end
    local out = { tostring(w.key or "?") }
    for _, k in ipairs(SIG_FLAGS) do out[#out + 1] = w[k] == true and "1" or "0" end
    return table.concat(out, ",")
end

function BridgeHealth.snapshot()
    local body = Bridge ~= nil and Bridge.body or nil
    local present = false
    if body ~= nil and Bridge ~= nil and type(Bridge.alive) == "function" then
        pcall(function() present = Bridge.alive() == true end)
    end
    local player = nil
    if BridgeData ~= nil and type(BridgeData.owner) == "function" then
        pcall(function() player = BridgeData.owner() end)
    end
    if player == nil then pcall(function() player = getSpecificPlayer(0) end) end
    local inRange = false
    if present and player ~= nil then
        local d, dz = 99, 9
        pcall(function()
            local dx = player:getX() - body:getX()
            local dy = player:getY() - body:getY()
            d = math.sqrt(dx * dx + dy * dy)
            dz = math.abs(player:getZ() - body:getZ())
        end)
        inRange = d <= 2.0 and dz < 0.5
    end
    local enabled = BridgeHealth.enabled()
    local wounds = {}
    if enabled and present and BridgeHeal ~= nil and type(BridgeHeal.scan) == "function" then
        pcall(function() wounds = BridgeHeal.scan(body) or {} end)
    end
    local rows = {}
    for _, w in ipairs(wounds) do
        local lines = woundLines(w)
        if #lines > 0 then
            local pi = nil
            pcall(function() pi = w.part:getIndex() end)
            rows[#rows + 1] = { partIndex = pi, key = w.key, name = w.name, lines = lines }
        end
    end
    local clean = #wounds == 0
    local treatingSelf = BridgeHeal ~= nil and BridgeHeal.self ~= nil and BridgeHeal.self.active == true
    local playerTreating = BridgeHeal ~= nil and BridgeHeal.playerTreatActive == true
    local canSelfTreat = enabled and present and inRange and not treatingSelf and not playerTreating
        and BridgeHeal ~= nil and BridgeHeal.self ~= nil
    return {
        enabled = enabled,
        body = body, present = present, player = player, inRange = inRange,
        wounds = wounds, clean = clean,
        statusKey = clean and "IGUI_health_ok" or "IGUI_health_Wounded",
        rows = rows, blocked = present and not inRange,
        treatingSelf = treatingSelf, playerTreating = playerTreating,
        canSelfTreat = canSelfTreat,
    }
end

function BridgeHealth.snapSig(snap)
    if snap == nil then return "" end
    local out = {
        snap.present and "1" or "0",
        snap.inRange and "1" or "0",
        snap.blocked and "1" or "0",
        snap.clean and "1" or "0",
        tostring(snap.statusKey or ""),
        snap.canSelfTreat and "1" or "0",
        snap.treatingSelf and "1" or "0",
        snap.playerTreating and "1" or "0",
    }
    for _, row in ipairs(snap.rows or {}) do
        out[#out + 1] = tostring(row.partIndex) .. ":" .. tostring(row.key) .. ":" .. tostring(row.name)
        for _, ln in ipairs(row.lines or {}) do
            out[#out + 1] = tostring(ln.key) .. "=" .. tostring(ln.arg or "") .. ":" .. tostring(ln.tone or "")
        end
    end
    return table.concat(out, "|")
end

function BridgeHealth.hasItem(character, item)
    if character == nil or item == nil then return false end
    local inv = nil
    pcall(function() inv = character:getInventory() end)
    if inv == nil then return false end
    local has = false
    pcall(function() has = inv:contains(item) == true end)
    if not has then pcall(function() has = inv:containsRecursive(item) == true end) end
    return has
end

function BridgeHealth.actionLabel(step)
    if step == nil then return "" end
    local key = BridgeHealth.ACTION_KEY[step.kind]
    return key ~= nil and textOr(key, step.kind) or tostring(step.kind)
end

local function stepLabel(step)
    local label = BridgeHealth.actionLabel(step)
    local itemName = nil
    if step.item ~= nil then pcall(function() itemName = step.item:getName() end) end
    if itemName ~= nil and itemName ~= "" then
        label = label .. " (" .. tostring(itemName) .. ")"
    end
    return label
end

local function overlayWound(w)
    if w.bandaged then return w.dirty and "bandagedirty" or "bandage" end
    if w.scratched or w.cut then return "scratch" end
    if w.bitten then return "bite" end
    if w.deep then return "deepwound" end
    if w.stitched then return "stitches" end
    if w.fracture then return "bones" end
    if w.splint then return "splint" end
    if w.glass then return "glass" end
    if w.bullet then return "bullet" end
    if w.burn then return "burn" end
    if w.infected then return "infection" end
    return nil
end

BridgeHealthListBox = ISScrollingListBox:derive("BridgeHealthListBox")

function BridgeHealthListBox:onRightMouseUp(x, y)
    local row = self:rowAt(x, y)
    local item = self.items[row]
    if item == nil then return end
    local data = item.item
    if data == nil or data.partIndex == nil then return end
    local snap = BridgeHealth.snapshot()
    if not snap.present or snap.blocked then return end
    local ax, ay = self:getX() + x, self:getY() + y
    pcall(function() ax, ay = self:getAbsoluteX() + x, self:getAbsoluteY() + y end)
    BridgeHealth.buildPartMenu(data.partIndex, ax, ay)
end

function BridgeHealthListBox:doDrawItem(y, item, alt)
    if not item.height then item.height = self.itemheight end
    if item.height <= 0 then return y + item.height end
    local row = item.item or {}
    local fh = self.fontHgt or fontH()
    if row.placeholder then
        self:drawTextCentre(tostring(row.name or ""), self.width / 2,
            y + math.max(0, (item.height - fh) / 2), 0.8, 0.8, 0.8, 1, FONT)
        return y + item.height
    end
    local padX = 6
    local cy = y + 2
    self:drawText(tostring(row.name or ""), padX, cy, 1, 1, 1, 1, FONT)
    cy = cy + fh + 1
    for _, ln in ipairs(row.lines or {}) do
        local tone = TONES[ln.tone] or COL_BAD
        local text = ln.raw and tostring(ln.key) or textOr(ln.key, tostring(ln.key))
        if ln.arg ~= nil then text = text .. " (" .. tostring(ln.arg) .. ")" end
        self:drawText("- " .. text, padX + 10, cy, tone[1], tone[2], tone[3], 1, FONT)
        cy = cy + fh + 1
    end
    return y + item.height
end

function BridgeHealthListBox:render()
    ISScrollingListBox.render(self)
    if self.tooFar ~= nil then
        local fh = self.fontHgt or fontH()
        local y = math.max(0, (self.height - fh) / 2)
        self:drawTextCentre(tostring(self.tooFar), self.width / 2, y, 1, 0.5, 0.3, 1, FONT)
    end
end

function BridgeHealthListBox:new(x, y, width, height)
    local o = ISScrollingListBox:new(x, y, width, height)
    setmetatable(o, self)
    self.__index = self
    return o
end

BridgeTreatAction = ISBaseTimedAction:derive("BridgeTreatAction")

function BridgeTreatAction:isValid()
    if BridgeHealth == nil or type(BridgeHealth.enabled) ~= "function" or not BridgeHealth.enabled() then return false end
    if Bridge == nil or Bridge.body == nil or Bridge.body ~= self.patient then return false end
    if type(Bridge.alive) ~= "function" or not Bridge.alive() then return false end
    if self.character == nil or self.patient == nil then return false end
    local d = 99
    pcall(function()
        local dx = self.character:getX() - self.patient:getX()
        local dy = self.character:getY() - self.patient:getY()
        d = math.sqrt(dx * dx + dy * dy)
    end)
    if d > 2.0 then return false end
    local bd = nil
    pcall(function() bd = self.patient:getBodyDamage() end)
    if bd == nil then return false end
    if BridgeHeal == nil or BridgeHeal.self == nil or BridgeHeal.self.active == true then return false end
    if self.step == nil or self.partIndex == nil then return false end
    if self.jobItem ~= nil and not BridgeHealth.hasItem(self.character, self.jobItem) then return false end
    local steps = BridgeHeal.planFor(self.character, self.patient, self.partIndex)
    local match = nil
    for _, st in ipairs(steps or {}) do
        if st.kind == self.step.kind then match = st break end
    end
    if match == nil then return false end
    if BridgeHealth.partSig(match.w) ~= self.woundSig then return false end
    return true
end

function BridgeTreatAction:waitToStart()
    if self.character == self.patient then return false end
    self.character:faceThisObject(self.patient)
    return self.character:shouldBeTurning()
end

function BridgeTreatAction:stopSound()
    if self.soundId ~= nil then
        pcall(function() self.character:getEmitter():stopOrTriggerSound(self.soundId) end)
        self.soundId = nil
    end
end

function BridgeTreatAction:start()
    self:setActionAnim("Loot")
    pcall(function() self.character:SetVariable("LootPosition", "Mid") end)
    pcall(function() self.character:reportEvent("EventLootItem") end)
    self:setOverrideHandModels(nil, nil)
    local name = BridgeHeal.stepSound(self.step)
    if name ~= nil and BridgeSound ~= nil and type(BridgeSound.sfx) == "function" then
        self.soundId = BridgeSound.sfx(self.character, name)
    end
    BridgeHeal.playerTreatActive = true
    if self.jobItem ~= nil then
        pcall(function()
            self.jobItem:setJobType(self.jobType or "")
            self.jobItem:setJobDelta(0)
        end)
    end
end

function BridgeTreatAction:update()
    pcall(function() self.character:faceThisObject(self.patient) end)
    pcall(function() self.character:setMetabolicTarget(Metabolics.LightDomestic) end)
    if self.jobItem ~= nil then
        pcall(function() self.jobItem:setJobDelta(self:getJobDelta()) end)
    end
end

function BridgeTreatAction:stop()
    self:stopSound()
    BridgeHeal.playerTreatActive = false
    if self.jobItem ~= nil then pcall(function() self.jobItem:setJobDelta(0) end) end
    ISBaseTimedAction.stop(self)
end

function BridgeTreatAction:perform()
    self:stopSound()
    local ok, err = pcall(BridgeHeal.applyStep, self.character, self.patient, self.step, { noKit = true })
    local applied = ok and err == nil
    if applied then
        local xp = BridgeHeal.stepXp(self.step)
        if xp > 0 then
            pcall(function() addXp(self.character, Perks.Doctor, xp) end)
        end
    end
    BridgeHeal.playerTreatActive = false
    if self.jobItem ~= nil then pcall(function() self.jobItem:setJobDelta(0) end) end
    log(string.format("treat step=%s part=%s ok=%s%s", tostring(self.step ~= nil and self.step.kind or "?"),
        tostring(self.partKey or "?"), tostring(applied), applied and "" or (" err=" .. tostring(err))))
    ISBaseTimedAction.perform(self)
end

function BridgeTreatAction:new(character, patient, step)
    local o = ISBaseTimedAction:new(character)
    setmetatable(o, self)
    self.__index = self
    o.character = character
    o.patient = patient
    o.step = step
    local partIndex = nil
    if step ~= nil and step.w ~= nil then
        pcall(function() partIndex = step.w.part:getIndex() end)
        o.partKey = step.w.key
        o.woundSig = BridgeHealth.partSig(step.w)
    end
    o.partIndex = partIndex
    o.jobItem = step ~= nil and step.item or nil
    if o.jobItem ~= nil then pcall(function() o.itemType = o.jobItem:getFullType() end) end
    o.jobType = BridgeHealth.actionLabel(step)
    o.stopOnWalk = partIndex ~= nil and partIndex > BodyPartType.ToIndex(BodyPartType.Groin)
    o.stopOnRun = true
    local lvl = 0
    pcall(function() lvl = character:getPerkLevel(Perks.Doctor) end)
    o.maxTime = BridgeHeal.stepDuration(step, lvl)
    return o
end

BridgeHealthPanel = ISPanel:derive("BridgeHealthPanel")

function BridgeHealthPanel:createChildren()
    ISPanel.createChildren(self)
    local S = BridgeHealth.scale()
    self.S = S
    local PAD = round(10 * S)
    self.PAD = PAD
    self.DIAG_W = round(DIAG_W * S)
    self.DIAG_H = round(DIAG_H * S)
    local fh = fontH()
    self.FONT_H = fh
    self.LINE_H = fh + 1
    local gap = math.max(1, round(2 * S))
    local btnH = fh + math.max(2, round(6 * S))
    local rightX = PAD + self.DIAG_W + PAD
    local rightW = math.max(40, self.width - rightX - PAD)
    self.rightX = rightX
    self.rightW = rightW
    local listY = PAD + (fh + gap) * 2
    local bottomH = btnH + gap + fh + gap
    local listH = math.max(fh + 10, self.height - listY - bottomH)
    self.listY = listY
    self.listH = listH
    local lb = BridgeHealthListBox:new(rightX, listY, rightW, listH)
    lb:initialise()
    lb:instantiate()
    lb.font = FONT
    lb.fontHgt = fh
    lb.itemheight = fh + 4
    lb.drawBorder = false
    lb.backgroundColor.a = 0.0
    lb.textColor = { r = 1, g = 1, b = 1, a = 1 }
    self:addChild(lb)
    self.listbox = lb
    local btn = ISButton:new(rightX, listY + listH + gap, rightW, btnH,
        textOr("IGUI_NotAlone_HealthTreatSelf", "Treat own wounds"), BridgeHealth, BridgeHealth.onTreatSelf)
    btn:initialise()
    btn:instantiate()
    btn:setFont(FONT)
    btn:setTooltip(textOr("IGUI_NotAlone_HealthTreatSelfTip", ""))
    btn:setEnable(false)
    self:addChild(btn)
    self.treatBtn = btn
    self.hintY = btn:getBottom() + gap
    self.overlays = {}
    self.rows = {}
    self.lastTick = -1
    self.lastSnapTick = nil
    self.dirty = true
    self:refresh()
end

function BridgeHealthPanel:rowHeight(row)
    local fh = self.FONT_H or 12
    if row == nil then return fh + 8 end
    if row.placeholder then return fh + 8 end
    local n = row.lines ~= nil and #row.lines or 0
    return fh + 5 + n * (fh + 1)
end

local function spriteMetrics(tex)
    local w, h, ox, oy = 0, 0, 0, 0
    if tex == nil then return w, h, ox, oy end
    pcall(function()
        w, h = tex:getWidth(), tex:getHeight()
        ox, oy = tex:getOffsetX(), tex:getOffsetY()
    end)
    return tonumber(w) or 0, tonumber(h) or 0, tonumber(ox) or 0, tonumber(oy) or 0
end

local function spriteEntry(tex)
    if tex == nil then return nil end
    local w, h, ox, oy = spriteMetrics(tex)
    if w <= 0 or h <= 0 then return nil end
    return { tex = tex, w = w, h = h, ox = ox, oy = oy }
end

function BridgeHealthPanel:buildTextures()
    local body = Bridge ~= nil and Bridge.body or nil
    local sex = "male"
    if body ~= nil then pcall(function() if body:isFemale() then sex = "female" end end) end
    local status = { base = false, overlays = 0, missing = {} }
    local base = nil
    pcall(function() base = getTexture("media/ui/BodyDamage/" .. sex .. "_base.png") end)
    if base == nil then
        pcall(function() base = getTexture("media/ui/defense/" .. sex .. "_base.png") end)
    end
    self.baseSprite = spriteEntry(base)
    if self.baseSprite ~= nil then
        status.base = true
    else
        status.missing[#status.missing + 1] = "base:" .. sex
    end
    self.overlays = {}
    local wounds = {}
    if body ~= nil and BridgeHealth.enabled() then
        pcall(function() wounds = BridgeHeal.scan(body) or {} end)
    end
    for _, w in ipairs(wounds) do
        local part = PART_FILE[w.key]
        local wound = overlayWound(w)
        if part ~= nil and wound ~= nil then
            local path = "media/ui/BodyDamage/" .. sex .. "_" .. wound .. "_" .. part .. ".png"
            local tex = nil
            pcall(function() tex = getTexture(path) end)
            local entry = spriteEntry(tex)
            if entry ~= nil then
                self.overlays[#self.overlays + 1] = entry
                status.overlays = status.overlays + 1
            else
                status.missing[#status.missing + 1] = path
            end
        end
    end
    BridgeHealth.textureStatus = status
end

function BridgeHealthPanel:syncList()
    local lb = self.listbox
    if lb == nil then return end
    lb:clear()
    lb:setScrollHeight(0)
    lb:setYScroll(0)
    lb.tooFar = nil
    local snap = self.snap or {}
    if snap.blocked then
        local nm = ""
        pcall(function() nm = Bridge.companionName() end)
        lb.tooFar = getText("IGUI_TradingUI_TooFarAway", nm)
        return
    end
    if snap.clean then
        local row = { placeholder = true, name = textOr("IGUI_NotAlone_HealthNoWounds", "No wounds"), lines = {} }
        local item = lb:addItem(row.name, row, nil)
        item.height = self:rowHeight(row)
        return
    end
    for _, row in ipairs(self.rows or {}) do
        local item = lb:addItem(tostring(row.name or ""), row, nil)
        item.height = self:rowHeight(row)
    end
end

function BridgeHealthPanel:syncButton()
    local btn = self.treatBtn
    if btn == nil then return end
    local can = self.snap ~= nil and self.snap.canSelfTreat == true
    if btn.enable ~= can then btn:setEnable(can) end
    self.canSelfTreat = can
end

function BridgeHealthPanel:refresh(snap)
    snap = snap or BridgeHealth.snapshot()
    self.snap = snap
    self.rows = snap.rows or {}
    self.snapSig = BridgeHealth.snapSig(snap)
    local sig = {}
    for _, row in ipairs(self.rows) do
        sig[#sig + 1] = tostring(row.partIndex) .. ":" .. tostring(row.key)
        for _, ln in ipairs(row.lines or {}) do sig[#sig + 1] = tostring(ln.key) end
    end
    local sigText = table.concat(sig, "|")
    if sigText ~= self.texSig then
        self.texSig = sigText
        self:buildTextures()
    end
    self:syncList()
    self:syncButton()
end

function BridgeHealthPanel:update()
    if Bridge == nil or Bridge.body == nil or type(Bridge.alive) ~= "function" or not Bridge.alive()
            or not BridgeHealth.enabled() then
        BridgeHealth.close()
        return
    end
    local tick = Bridge.tick or 0
    if tick == self.lastTick then return end
    self.lastTick = tick
    local snap = BridgeHealth.snapshot()
    local sig = BridgeHealth.snapSig(snap)
    if self.dirty or sig ~= self.snapSig then
        self.dirty = false
        self:refresh(snap)
    end
end

function BridgeHealthPanel:render()
    local PAD = self.PAD or 10
    local S = self.S or 1
    local function drawSprite(spr)
        if spr == nil then return end
        self:drawTextureScaled(spr.tex, PAD + spr.ox * S, PAD + spr.oy * S, spr.w * S, spr.h * S, 1)
    end
    drawSprite(self.baseSprite)
    for _, spr in ipairs(self.overlays or {}) do drawSprite(spr) end
    local rx = self.rightX or PAD
    local fh = self.FONT_H or 12
    local gap = math.max(1, round(2 * S))
    local y = PAD
    self:drawText(getText("IGUI_health_Overall_Body_Status"), rx, y, 1, 1, 1, 1, FONT)
    y = y + fh + gap
    local snap = self.snap
    local sk = (snap ~= nil and snap.statusKey) or "IGUI_health_ok"
    self:drawText(getText(sk), rx, y, 1, 1, 1, 1, FONT)
    local hy = self.hintY or (self.height - PAD - fh)
    self:drawText(getText("IGUI_health_RightClickTreatement"), rx, hy, 0.75, 0.75, 0.75, 1, FONT)
end

function BridgeHealthPanel:new(x, y, width, height)
    local o = ISPanel:new(x, y, width, height)
    setmetatable(o, self)
    self.__index = self
    return o
end

BridgeHealthWindow = ISCollapsableWindow:derive("BridgeHealthWindow")

function BridgeHealthWindow:applyScaleRevision()
    if BridgeWindow ~= nil and type(BridgeWindow.refreshFonts) == "function" then
        BridgeWindow.refreshFonts()
    end
    local S = BridgeHealth.scale()
    local w = math.floor(BASE_W * S + 0.5)
    self:setWidth(w)
    if self.panel ~= nil then
        self:removeChild(self.panel)
        self.panel = nil
    end
    local ph = math.floor(PANEL_BASE_H * S + 0.5)
    local panel = BridgeHealthPanel:new(0, self:titleBarHeight(), w, ph)
    panel:initialise()
    self:addChild(panel)
    self.panel = panel
    BridgeHealth.panel = panel
    self:setHeight(self:titleBarHeight() + ph + self:resizeWidgetHeight())
    self.uiRevision = BridgeUIScale ~= nil and BridgeUIScale.revision or 0
end

function BridgeHealthWindow:createChildren()
    ISCollapsableWindow.createChildren(self)
    self:applyScaleRevision()
end

function BridgeHealthWindow:prerender()
    local rev = BridgeUIScale ~= nil and BridgeUIScale.revision or 0
    if self.uiRevision ~= rev then
        self:applyScaleRevision()
    end
    ISCollapsableWindow.prerender(self)
end

function BridgeHealthWindow:close()
    ISCollapsableWindow.close(self)
    self:removeFromUIManager()
    if BridgeHealth.window == self then
        BridgeHealth.window = nil
        BridgeHealth.panel = nil
    end
end

function BridgeHealthWindow:new(x, y, width, height)
    local o = ISCollapsableWindow:new(x, y, width, height)
    setmetatable(o, self)
    self.__index = self
    local nm = ""
    pcall(function() nm = Bridge.companionName() end)
    pcall(function() o.title = getText("IGUI_health_playerHealth", nm) end)
    o:setResizable(false)
    o.uiRevision = BridgeUIScale ~= nil and BridgeUIScale.revision or 0
    return o
end

function BridgeHealth.open()
    if not BridgeHealth.enabled() then return end
    if BridgeHealth.window ~= nil then
        BridgeHealth.window:close()
        BridgeHealth.window = nil
    end
    local S = BridgeHealth.scale()
    local w = math.floor(BASE_W * S + 0.5)
    local h = math.floor(PANEL_BASE_H * S + 0.5) + 30
    local scrW, scrH = 1920, 1080
    pcall(function()
        scrW, scrH = getCore():getScreenWidth(), getCore():getScreenHeight()
    end)
    local x, y = 70, 50
    pcall(function() x = getPlayerScreenLeft(0) + 70 end)
    pcall(function() y = getPlayerScreenTop(0) + 50 end)
    if x + w > scrW - 10 then x = scrW - w - 10 end
    if y + h > scrH - 10 then y = scrH - h - 10 end
    if x < 10 then x = 10 end
    if y < 10 then y = 10 end
    local win = BridgeHealthWindow:new(x, y, w, 100)
    win:initialise()
    win:addToUIManager()
    BridgeHealth.window = win
    BridgeHealth.panel = win.panel
    log(string.format("open w=%d h=%d scale=%.3f", w, win:getHeight(), S))
end

function BridgeHealth.close()
    local win = BridgeHealth.window
    BridgeHealth.window = nil
    BridgeHealth.panel = nil
    if win ~= nil then pcall(function() win:close() end) end
end

function BridgeHealth.isTreating()
    return BridgeHeal ~= nil and BridgeHeal.playerTreatActive == true
end

function BridgeHealth.onTreatSelf()
    if not BridgeHealth.enabled() then return end
    local snap = BridgeHealth.snapshot()
    if not snap.canSelfTreat then return end
    if BridgeHeal == nil or type(BridgeHeal.selfStart) ~= "function" then return end
    BridgeHeal.selfStart(Bridge.body, true)
    if BridgeHealth.panel ~= nil then BridgeHealth.panel.dirty = true end
end

function BridgeHealth.buildPartMenu(partIndex, x, y)
    if not BridgeHealth.enabled() then return nil end
    local snap = BridgeHealth.snapshot()
    if not snap.present or snap.blocked then return nil end
    local player = snap.player
    if player == nil or BridgeHeal == nil or type(BridgeHeal.planFor) ~= "function" then return nil end
    local all, missing = BridgeHeal.planFor(player, Bridge.body, partIndex)
    local steps = {}
    for _, st in ipairs(all or {}) do
        if string.sub(tostring(st.kind or ""), 1, 3) ~= "we_" then steps[#steps + 1] = st end
    end
    missing = missing or {}
    local context = ISContextMenu.get(0, x, y)
    if context == nil then return nil end
    local sig = ""
    local wound = nil
    if steps[1] ~= nil and steps[1].w ~= nil then wound = steps[1].w end
    if wound == nil then
        for _, w in ipairs(BridgeHeal.scan(Bridge.body) or {}) do
            local idx = nil
            pcall(function() idx = w.part:getIndex() end)
            if idx == partIndex then wound = w break end
        end
    end
    if wound ~= nil then sig = BridgeHealth.partSig(wound) end
    for _, st in ipairs(steps) do
        context:addOption(stepLabel(st), BridgeHealth, BridgeHealth.onPartAction,
            { partIndex = partIndex, step = st, sig = sig, key = wound ~= nil and wound.key or nil })
    end
    if #steps == 0 then
        local label = textOr("IGUI_NotAlone_HealthNoSupplies", "No supplies")
        if #missing == 0 then label = textOr("IGUI_NotAlone_HealthNothingToDo", "Nothing to do") end
        local opt = context:addOption(label, nil, nil)
        if opt ~= nil then opt.notAvailable = true end
    end
    pcall(function() context:setVisible(true) end)
    return context
end

function BridgeHealth.onPartAction(target, arg)
    if not BridgeHealth.enabled() then return end
    if arg == nil or arg.step == nil then return end
    local snap = BridgeHealth.snapshot()
    if not snap.present or snap.blocked then return end
    local player = snap.player
    if player == nil or BridgeHeal == nil then return end
    local steps = BridgeHeal.planFor(player, Bridge.body, arg.partIndex)
    local match = nil
    for _, st in ipairs(steps or {}) do
        if st.kind == arg.step.kind then match = st break end
    end
    if match == nil then
        log("part action stale kind=" .. tostring(arg.step.kind) .. " part=" .. tostring(arg.partIndex))
        return
    end
    if arg.sig ~= nil and arg.sig ~= "" and BridgeHealth.partSig(match.w) ~= arg.sig then
        log("part action stale signature kind=" .. tostring(arg.step.kind) .. " part=" .. tostring(arg.partIndex))
        return
    end
    if BridgeHeal.self ~= nil and BridgeHeal.self.active == true then
        log("part action blocked: self treatment active")
        return
    end
    local action = BridgeTreatAction:new(player, Bridge.body, match)
    ISTimedActionQueue.add(action)
    log("queue step=" .. tostring(match.kind) .. " part=" .. tostring(arg.partIndex))
end

return BridgeHealth
