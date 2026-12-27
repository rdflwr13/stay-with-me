-- The debug scenario every harness mode of this probe starts.
debugScenarios = debugScenarios or {}
debugScenarios.HarnessProbeScenario = {
    name = "Harness Probe",
    startLoc = { x = 10835, y = 10144, z = 0 }, -- middle of Muldraugh
    onStart = function()
    end,
}
