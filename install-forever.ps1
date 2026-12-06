# Copies the TGCLoot addon into the Forever AddOns folder.
# Run from anywhere: pwsh -File path\to\install-forever.ps1
$ErrorActionPreference = "Stop"
$PSNativeCommandUseErrorActionPreference = $false

$source = Join-Path $PSScriptRoot "TGCLoot"
$destRoot = "D:\Blizzard\World of Warcraft\_forever_\Interface\AddOns"
$dest = Join-Path $destRoot "TGCLoot"

if (-not (Test-Path -LiteralPath $source -PathType Container)) {
  throw "Addon folder not found: $source"
}

New-Item -ItemType Directory -Force -Path $destRoot | Out-Null

# /MIR drops files removed from the project so the installed copy matches it.
& robocopy $source $dest /MIR /NFL /NDL /NJH /NP /R:2 /W:1 | Out-Host
$code = $LASTEXITCODE
if ($code -ge 8) {
  throw "robocopy failed with exit code $code"
}

Write-Host "Copied TGCLoot to $dest"
exit 0
