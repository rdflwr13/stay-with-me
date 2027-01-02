-- The debug scenario every harness mode of this dev mod starts.
debugScenarios = debugScenarios or {}
local mode = PZHarness ~= nil and PZHarness.run ~= nil and PZHarness.run.mode or ""
local startLoc = { x = 10835, y = 10144, z = 0 } -- middle of Muldraugh
if mode == "trialindoor" then
    startLoc = { x = 5721, y = 5722, z = 0 }
elseif mode == "trialindoorcornered" then
    startLoc = { x = 6511, y = 5260, z = 0 }
elseif mode == "trialindoorcornered2" then
    startLoc = { x = 6515, y = 5264, z = 0 }
elseif mode == "trialindoorcornered3" then
    startLoc = { x = 6511, y = 5262, z = 0 }
elseif mode == "trialindoorcornered45" then
    startLoc = { x = 6511, y = 5260, z = 0 }
elseif mode == "trialindoorpinned" then
    startLoc = { x = 6511, y = 5260, z = 0 }
elseif mode == "trialindoorpinned2" then
    startLoc = { x = 6517, y = 5260, z = 0 }
elseif mode == "trialindoorstairsbottom" then
    startLoc = { x = 6428, y = 5305, z = 0 }
elseif mode == "stairsdown" then
    startLoc = { x = 6425, y = 5304, z = 1 }
elseif mode == "surrounded" then
    startLoc = { x = 11228, y = 6755, z = 0 }
elseif mode == "trialcontact" then
    startLoc = { x = 10825, y = 10148, z = 0 }
elseif mode == "trialdefense" then
    startLoc = { x = 10835, y = 10144, z = 0 }
elseif mode == "trialwall" then
    startLoc = { x = 6508, y = 5247, z = 0 }
elseif mode == "trialfence" then
    startLoc = { x = 6391, y = 5508, z = 0 }
elseif mode == "trialfence2" then
    startLoc = { x = 6418, y = 5506, z = 0 }
elseif mode == "trialcornered" then
    startLoc = { x = 6071, y = 5258, z = 0 }
elseif mode == "trialcorneredonewall" then
    startLoc = { x = 6427, y = 5414, z = 0 }
elseif mode == "trialcornered2" then
    startLoc = { x = 6398, y = 5501, z = 0 }
elseif mode == "trialboxedin" then
    startLoc = { x = 6466, y = 5205, z = 0 }
elseif mode == "trialobstacles" then
    startLoc = { x = 6480, y = 5204, z = 0 }
elseif mode == "trialobstacles2" then
    startLoc = { x = 11731, y = 6929, z = 0 }
elseif mode == "outfitbag" then
    startLoc = { x = 10817, y = 10148, z = 0 }
elseif mode == "tombfit" then
    startLoc = { x = 10817, y = 10148, z = 0 }
elseif mode == "scanexclude" then
    startLoc = { x = 10817, y = 10148, z = 0 }
elseif mode == "perftrial" then
    startLoc = { x = 10817, y = 10148, z = 0 }
elseif mode == "guntrial" then
    startLoc = { x = 10817, y = 10148, z = 0 }
elseif mode == "llmorders" or mode == "llmlive" then
    startLoc = { x = 5721, y = 5722, z = 0 }
elseif mode == "injuryroll" or mode == "injurywound" or mode == "selftreat" or mode == "selfcare" or mode == "injurywindow" or mode == "injurysave" or mode == "plushiehug" or mode == "readtrack" then
    startLoc = { x = 10817, y = 10148, z = 0 }
elseif mode == "taskorders" then
    startLoc = { x = 5721, y = 5722, z = 0 }
elseif mode == "cooktrial" then
    startLoc = { x = 5721, y = 5722, z = 0 }
end
debugScenarios.StayWithMeScenario = {
    name = "Stay With Me Harness",
    startLoc = startLoc,
    onStart = function()
        local chr = getPlayer()
        if chr ~= nil then
            chr:setFemale(false)
            chr:getDescriptor():setFemale(false)
            chr:resetModel()
            if PZHarness ~= nil and PZHarness.Fixtures ~= nil and PZHarness.Fixtures.TWO_SIDED ~= nil then
                PZHarness.Fixtures.TWO_SIDED.setSandbox(chr, { table = "ZombieLore", key = "Speed", value = 2 })
            end
        end
    end,
}
