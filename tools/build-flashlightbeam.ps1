param(
    [string]$Pz = "E:\Games\SteamLibrary\steamapps\common\ProjectZomboid",
    [string]$Root = "C:\Users\Michael\Zomboid\Workshop\stay-with-me"
)

$ErrorActionPreference = "Stop"

$src = Join-Path $Root "Contents\mods\src\swmflashlight"
$stubs = Join-Path $Root "tools\stubs"
$out = Join-Path $Root "Contents\mods\StayWithMeFlashlightBeam\common\media\java\client\StayWithMeFlashlightBeam.jar"
$tmp = Join-Path $env:TEMP ("swmflashlightbeam-" + [guid]::NewGuid().ToString("N"))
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
    if ($entries -notcontains "swmflashlight/ZombieTorch.class") {
        throw "Jar is missing swmflashlight/ZombieTorch.class"
    }
    if ($entries -notcontains "swmflashlight/Patch_GetTorches.class") {
        throw "Jar is missing swmflashlight/Patch_GetTorches.class"
    }
    foreach ($entry in $entries) {
        if ($entry -like "swmviewpointfix/*" -or $entry -like "swmllm/*") {
            throw "Jar contains a foreign package entry: $entry"
        }
    }

    Write-Output "Built $out"
    $entries | ForEach-Object { Write-Output $_ }
} finally {
    Remove-Item -LiteralPath $tmp -Recurse -Force -ErrorAction SilentlyContinue
}
