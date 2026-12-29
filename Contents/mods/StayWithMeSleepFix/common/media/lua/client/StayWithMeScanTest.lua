StayWithMeScanTest = StayWithMeScanTest or {}

local function installer()
    local scan = rawget(_G, "SwmScanTest")
    if type(scan) ~= "table" then
        local pkg = rawget(_G, "swmsleepfix")
        if type(pkg) == "table" then scan = pkg.SwmScanTest end
    end
    if type(scan) ~= "table" then return nil end
    if type(scan.install) ~= "function" or type(scan.installed) ~= "function" then return nil end
    return scan
end

local function isInstalled()
    local scan = installer()
    if scan == nil then return false end
    local ok, value = pcall(scan.installed)
    return ok and value == true
end

local function tryInstall()
    local scan = installer()
    if scan == nil then return false end
    if isInstalled() then return true end
    local ok, value = pcall(scan.install)
    if ok and value == true then return true end
    return isInstalled()
end

local retryTick = nil
local tickCount = 0
local announcement = nil

local function announce(text)
    if announcement == text then return end
    announcement = text
    print("[SWM Scan Test] " .. tostring(text))
end

local function stopRetry()
    if retryTick ~= nil and Events ~= nil and Events.OnTick ~= nil then
        Events.OnTick.Remove(retryTick)
    end
    retryTick = nil
end

local function onRetryTick()
    if isInstalled() then
        stopRetry()
        return
    end
    tickCount = tickCount + 1
    if tickCount % 30 ~= 0 then return end
    if tryInstall() then
        stopRetry()
    end
end

local function onGameStart()
    if tryInstall() then
        return
    end
    local scan = installer()
    if scan == nil then
        announce("SwmScanTest is not exposed, retrying")
    end
    if retryTick == nil and Events ~= nil and Events.OnTick ~= nil then
        tickCount = 0
        retryTick = onRetryTick
        Events.OnTick.Add(retryTick)
    end
end

if Events ~= nil and Events.OnGameStart ~= nil then
    Events.OnGameStart.Add(onGameStart)
end

return StayWithMeScanTest
