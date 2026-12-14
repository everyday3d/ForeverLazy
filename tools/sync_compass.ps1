# ForeverLazyCompass shares files with Forever Lazy. The originals live under ForeverLazy\; this copies them into ForeverLazyCompass\.
# The copies are not kept in git (see .gitignore). Run it after changing a shared file, before testing or packing ForeverLazyCompass.
#   .\tools\sync_compass.ps1                     copy the shared files
#   .\tools\sync_compass.ps1 -Install <AddOns>   and put ForeverLazyCompass into that AddOns folder
param([string]$Install)
$ErrorActionPreference = 'Stop'
$root = Split-Path $PSScriptRoot -Parent
$from = Join-Path $root 'ForeverLazy'
$to = Join-Path $root 'ForeverLazyCompass'
$shared = @(
    'UpdateCheck.lua', 'Thanks.lua', 'CompassExtras.lua', 'CompassBar.lua', 'Data.lua', 'Carrot.lua',
    'data\Quests.lua', 'data\Npcs.lua', 'data\Objects.lua', 'data\Items.lua', 'data\Zones.lua',
    'media\tombstone.tga', 'media\skins',
    'libs\LibStub', 'libs\CallbackHandler-1.0', 'libs\HereBeDragons'
)
foreach ($item in $shared) {
    $source = Join-Path $from $item
    $target = Join-Path $to $item
    $parent = Split-Path $target -Parent
    if (-not (Test-Path $parent)) { [void](New-Item -ItemType Directory -Force $parent) }
    if (Test-Path $source -PathType Container) {
        if (-not (Test-Path $target)) { [void](New-Item -ItemType Directory -Force $target) }
        Copy-Item (Join-Path $source '*') $target -Recurse -Force
    } else {
        Copy-Item $source $target -Force
    }
}
Copy-Item (Join-Path $root 'LICENSE') (Join-Path $to 'LICENSE') -Force
"shared files copied into ForeverLazyCompass"
if ($Install) {
    $dest = Join-Path $Install 'ForeverLazyCompass'
    if (-not (Test-Path $dest)) { [void](New-Item -ItemType Directory -Force $dest) }
    Copy-Item (Join-Path $to '*') $dest -Recurse -Force
    "installed to $dest"
}
