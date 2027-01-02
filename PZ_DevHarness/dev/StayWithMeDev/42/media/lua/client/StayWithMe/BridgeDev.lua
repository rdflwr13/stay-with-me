require "PZHarness/Runner"
require "StayWithMe/BridgeScenario"
require "StayWithMe/BridgeOutfitBagTrial"
require "StayWithMe/BridgeTombFitTrial"
require "StayWithMe/BridgeScanTrial"
require "StayWithMe/BridgePerfTrial"
require "StayWithMe/BridgeGunTrial"
require "StayWithMe/BridgeInjuryTrial"
require "StayWithMe/BridgeInjuryWindowTrial"
require "StayWithMe/BridgeInjurySaveTrial"
require "StayWithMe/BridgePlushieHugTrial"
require "StayWithMe/BridgeCookTrial"
require "StayWithMe/BridgeLLMTrial"
require "StayWithMe/BridgeReadTrial"
require "StayWithMe/BridgeTaskOrdersTrial"

-- Keep Stay With Me's startup popups out of harness runs: the changelog/news window and the
-- "zombies are disabled" warning (the harness test world has no zombie spawns).
if BridgeNews ~= nil then
    BridgeNews.DELAY_TICKS = 0
    BridgeNews.timer = 0
    if Events ~= nil and Events.OnGameStart ~= nil then
        Events.OnGameStart.Add(function()
            BridgeNews.timer = 0
        end)
    end
end

PZHarness.register({
    scenario = "StayWithMeScenario",
    prefix = "bridge_",
    modes = {
        trial = { run = function(selection, done) BridgeTrial.run(done) end },
        trialcontact = { run = function(selection, done) BridgeTrial.runContact(done) end },
        trialdefense = { run = function(selection, done) BridgeTrial.runDefense(done, selection) end },
        trial5 = { run = function(selection, done) BridgeTrial.run(done, 5) end },
        trialwall = { run = function(selection, done) BridgeTrial.run(done, 6, true) end },
        trialindoor = { run = function(selection, done) BridgeTrial.run(done, 3, false, true) end },
        trialindoorcornered = { run = function(selection, done) BridgeTrial.run(done, 6, false, false, false, false, false, false, false, false, false, true) end },
        trialindoorcornered2 = { run = function(selection, done) BridgeTrial.run(done, 6, false, false, false, false, false, false, false, false, false, false, true) end },
        trialindoorcornered3 = { run = function(selection, done) BridgeTrial.run(done, 6, false, false, false, false, false, false, false, false, false, false, false, true) end },
        trialindoorcornered45 = { run = function(selection, done) BridgeTrial.run(done, 6, false, false, false, false, false, false, false, false, false, false, false, false, true) end },
        trialfence = { run = function(selection, done) BridgeTrial.run(done, 6, false, false, true) end },
        trialfence2 = { run = function(selection, done) BridgeTrial.run(done, 6, false, false, false, false, false, false, false, false, false, false, false, false, false, true) end },
        trialindoorpinned = { run = function(selection, done) BridgeTrial.run(done, 6, false, false, false, false, false, false, false, false, false, false, false, false, false, false, true) end },
        trialindoorpinned2 = { run = function(selection, done) BridgeTrial.run(done, 6, false, false, false, false, false, false, false, false, false, false, false, false, false, false, false, true) end },
        trialindoorstairsbottom = { run = function(selection, done) BridgeTrial.run(done, 6, false, false, false, false, false, false, false, false, false, false, false, false, false, false, false, false, true) end },
        stairsdown = { run = function(selection, done) BridgeTrial.run(done, 6, false, false, false, false, false, false, false, false, false, false, false, false, false, false, false, false, false, true) end },
        surrounded = { run = function(selection, done) BridgeTrial.run(done, 5, false, false, false, false, false, false, false, false, false, false, false, false, false, false, false, false, false, false, true) end },
        outfitbag = { run = function(selection, done) BridgeOutfitBagTrial.run(done) end },
        tombfit = { run = function(selection, done) BridgeTombFitTrial.run(done) end },
        scanexclude = { run = function(selection, done) BridgeScanTrial.run(done) end },
        perftrial = { run = function(selection, done) BridgePerfTrial.run(done) end },
        guntrial = { run = function(selection, done) BridgeGunTrial.run(done) end },
        injuryroll = { run = function(selection, done) BridgeInjuryTrial.runRoll(done) end },
        injurywound = { run = function(selection, done) BridgeInjuryTrial.runWound(done) end },
        selftreat = { run = function(selection, done) BridgeInjuryTrial.runSelfTreat(done) end },
        selfcare = { run = function(selection, done) BridgeInjuryTrial.runSelfCare(done) end },
        injurywindow = { run = function(selection, done) BridgeInjuryWindowTrial.run(done) end },
        injurysave = { run = function(selection, done) BridgeInjurySaveTrial.run(done) end },
        plushiehug = { run = function(selection, done) BridgePlushieHugTrial.run(done) end },
        cooktrial = { run = function(selection, done) BridgeCookTrial.run(done) end },
        llmorders = { run = function(selection, done) BridgeLLMTrial.run(done) end },
        llmlive = { run = function(selection, done) BridgeLLMTrial.runLive(done) end },
        readtrack = { run = function(selection, done) BridgeReadTrial.run(done) end },
        taskorders = { run = function(selection, done) BridgeTaskOrdersTrial.run(done) end },
        trialcornered = { run = function(selection, done) BridgeTrial.run(done, 3, false, false, false, true) end },
        trialcorneredonewall = { run = function(selection, done) BridgeTrial.run(done, 6, false, false, false, false, false, false, true) end },
        trialcornered2 = { run = function(selection, done) BridgeTrial.run(done, 6, false, false, false, false, false, false, false, false, true) end },
        trialboxedin = { run = function(selection, done) BridgeTrial.run(done, 6, false, false, false, false, false, false, false, true) end },
        trialobstacles = { run = function(selection, done) BridgeTrial.run(done, 6, false, false, false, false, true) end },
        trialobstacles2 = { run = function(selection, done) BridgeTrial.run(done, 6, false, false, false, false, false, true) end },
    },
})
