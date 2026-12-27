require "PZHarness/TestLib"
local T = PZHarness.Test

T.test("probe_player_spawned", {
    run = function(self)
        self.player = T.player()
        self.square = self.player and self.player:getCurrentSquare() or nil
    end,
    validate = function(self)
        T.expect(self.player ~= nil, "the player exists")
        T.expect(self.square ~= nil, "the player stands on a loaded square")
    end,
})

T.test("probe_world_has_no_zombies", {
    run = function(self)
        self.zombies = SandboxVars.Zombies
    end,
    validate = function(self)
        T.expectEqual("SandboxVars.Zombies", tonumber(self.zombies), 6)
    end,
})

T.test("probe_give_axe_and_count", {
    run = function(self)
        T.give(self, "after", { { type = "Base.Axe" } })
        T.count(self, "after", { "Base.Axe" })
    end,
    validate = function(self)
        local counts = self.counts.after or {}
        T.expectEqual("axes carried", counts["Base.Axe"] or 0, 1)
    end,
})
