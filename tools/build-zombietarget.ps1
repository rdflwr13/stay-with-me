param(
    [string]$Pz = "E:\Games\SteamLibrary\steamapps\common\ProjectZomboid",
    [string]$Root = "C:\Users\Michael\Zomboid\Workshop\stay-with-me"
)

$ErrorActionPreference = "Stop"

$src = Join-Path $Root "src\swmzombietarget"
$stubs = Join-Path $Root "tools\stubs"
$out = Join-Path $Root "Contents\mods\StayWithMeZombieTarget\common\media\java\client\StayWithMeZombieTarget.jar"
$tmp = Join-Path $env:TEMP ("swmzombietarget-" + [guid]::NewGuid().ToString("N"))
$stubOut = Join-Path $tmp "stubs"
$classOut = Join-Path $tmp "classes"

New-Item -ItemType Directory -Path $stubOut | Out-Null
New-Item -ItemType Directory -Path $classOut | Out-Null
try {
    $zbJar = Join-Path $Pz "ZombieBuddy.jar"
    if (-not (Test-Path -LiteralPath $zbJar)) {
        throw "Missing $zbJar"
    }

    $stubFiles = Get-ChildItem -LiteralPath $stubs -Recurse -Filter *.java | ForEach-Object { $_.FullName }
    if (-not $stubFiles) {
        throw "No stub sources found under $stubs"
    }
    & javac --release 17 -d $stubOut $stubFiles
    if ($LASTEXITCODE -ne 0) {
        throw "javac failed for stubs"
    }

    if (-not (Test-Path -LiteralPath $src)) {
        throw "Missing source folder $src"
    }
    $files = Get-ChildItem -LiteralPath $src -Recurse -Filter *.java | ForEach-Object { $_.FullName }
    if (-not $files) {
        throw "No Java sources found under $src"
    }

    $cp = $stubOut + ";" + $zbJar
    & javac --release 17 -cp $cp -d $classOut $files
    if ($LASTEXITCODE -ne 0) {
        throw "javac failed for sources"
    }

    $outDir = Split-Path -Parent $out
    New-Item -ItemType Directory -Path $outDir -Force | Out-Null
    if (Test-Path -LiteralPath $out) {
        Remove-Item -LiteralPath $out -Force
    }

    & jar --create --file $out -C $classOut .
    if ($LASTEXITCODE -ne 0) {
        throw "jar failed"
    }

    $entries = & jar --list --file $out
    foreach ($required in @(
        "swmzombietarget/SwmZombieTarget.class",
        "swmzombietarget/Patch_ZombieUpdate.class",
        "swmzombietarget/Patch_TargetVisible.class",
        "swmzombietarget/Patch_AttackExecute.class",
        "swmzombietarget/Patch_NoTeeth.class",
        "swmzombietarget/Patch_AttackAnimEvent.class",
        "swmzombietarget/Patch_Spotted.class",
        "swmzombietarget/Patch_AttackGuard.class",
        "swmzombietarget/Patch_SendZombieHit.class",
        "swmzombietarget/Patch_HitPlayerSet.class",
        "swmzombietarget/Patch_HitPlayerConsistent.class",
        "swmzombietarget/Patch_HitPlayerProcess.class",
        "swmzombietarget/Patch_HitPacketLog.class",
        "swmzombietarget/Patch_HitPacketPlayerId.class",
        "swmzombietarget/Patch_AntiCheatTarget.class",
        "swmzombietarget/Patch_PathToCharacter.class",
        "swmzombietarget/Patch_FenceLunge.class",
        "swmzombietarget/CompanionInjury.class",
        "swmzombietarget/Patch_GetBodyDamage.class",
        "swmzombietarget/Patch_BodyDamageUpdate.class",
        "swmzombietarget/Patch_CombatDamage.class",
        "swmzombietarget/Patch_BodyDamageHealth.class",
        "swmzombietarget/Patch_UpdateBandages.class"
    )) {
        if ($entries -notcontains $required) {
            throw "Jar is missing $required"
        }
    }
    foreach ($entry in $entries) {
        if ($entry -like "swmviewpointfix/*" -or $entry -like "swmflashlight/*" -or $entry -like "swmllm/*" -or $entry -like "swmsleepfix/*") {
            throw "Jar contains a foreign package entry: $entry"
        }
    }

    Write-Output "Built $out"
    $entries | ForEach-Object { Write-Output $_ }
} finally {
    Remove-Item -LiteralPath $tmp -Recurse -Force -ErrorAction SilentlyContinue
}
