<#
Pilot Bots for R1Delta 5.x: installs into (or removes from) an R1Delta client folder.

  .\install.ps1                      install into %LOCALAPPDATA%\R1Delta\current
  .\install.ps1 -GameDir <folder>    install into another client folder (the one that has 'r1delta')
  .\install.ps1 -GameRoot <folder>   the Titanfall folder (the one that has 'r1'); read from the registry
  .\install.ps1 -Uninstall           remove it again

What it does:
  - <Titanfall>\r1\addons\PilotBots\ the bot scripts, the menu and the texts, as an R1Delta addon. R1Delta's
                                     mod directory is the game's 'r1' folder, so its addons live there.
  - r1delta\bin_delta\pilotbots.dll  the native part (bot input, A* over the AI node graph, script natives)
  - r1delta\bin_delta\nmcogame64.dll R1Delta's empty stub module gets an import of pilotbots.dll, so the
                                     game loads it; the original is kept as nmcogame64.dll.pilotbots-backup.
R1Delta's launcher restores nmcogame64.dll when it updates the game: run this script again afterwards.
Run it with the game closed. The files are taken from ..\build (pilotbots.dll, PilotBotsSetupHelper.exe)
and .\payload.
#>
param(
	[string]$GameDir = (Join-Path $env:LOCALAPPDATA 'R1Delta\current'),
	[string]$GameRoot = (Get-ItemProperty 'HKCU:\Software\R1Delta' -Name InstallPath -ErrorAction SilentlyContinue).InstallPath,
	[switch]$Uninstall
)
$ErrorActionPreference = 'Stop'
if (-not $GameRoot -or -not (Test-Path (Join-Path $GameRoot 'r1\GameInfo.txt'))) { throw "Pass -GameRoot <Titanfall folder>: '$GameRoot' has no r1\GameInfo.txt." }

$root = Join-Path $GameDir 'r1delta'
$binDelta = Join-Path $root 'bin_delta'
$addon = Join-Path $GameRoot 'r1\addons\PilotBots'
$oldAddon = Join-Path $root 'addons\PilotBots'   # where earlier builds of this script put it
$stub = Join-Path $binDelta 'nmcogame64.dll'
$backup = "$stub.pilotbots-backup"
if (-not (Test-Path (Join-Path $binDelta 'r1delta.dll'))) { throw "$GameDir is not an R1Delta 5 client folder (no r1delta\bin_delta\r1delta.dll)." }
if (Get-Process -Name Titanfall, r1delta -ErrorAction SilentlyContinue) { throw 'Close the game and the R1Delta launcher first.' }

if ($Uninstall) {
	if (Test-Path $backup) { Copy-Item $backup $stub -Force; Remove-Item $backup }
	Remove-Item (Join-Path $binDelta 'pilotbots.dll') -ErrorAction SilentlyContinue
	foreach ($d in $addon, $oldAddon) { if (Test-Path $d) { Remove-Item $d -Recurse -Force } }
	Write-Host "Pilot Bots removed from $GameDir."
	return
}

$here = $PSScriptRoot
$build = Join-Path (Split-Path $here) 'build'
$dll = Join-Path $build 'pilotbots.dll'
$helper = Join-Path $build 'PilotBotsSetupHelper.exe'
$payload = Join-Path $here 'payload'
foreach ($f in $dll, $helper) { if (-not (Test-Path $f)) { throw "$f is missing: run build.bat (repository root) first." } }

# 1. The addon: scripts and resources, in the game's own layout.
foreach ($d in $addon, $oldAddon) { if (Test-Path $d) { Remove-Item $d -Recurse -Force } }
$vscripts = Join-Path $addon 'scripts\vscripts'
$resource = Join-Path $addon 'resource'
New-Item -ItemType Directory -Force $vscripts, $resource | Out-Null
Copy-Item (Join-Path $payload 'POScriptsIABots\*') $vscripts -Recurse -Force
Copy-Item (Join-Path $payload 'POMenuETextos\*') $resource -Recurse -Force
Copy-Item (Join-Path $here 'addoninfo.txt') $addon -Force

# 2. The native part.
Copy-Item $dll $binDelta -Force

# 3. Make the stub module import it. The backup is only taken from an unpatched stub.
$state = & $helper --check $stub
if ($state -ne 'import present' -and $state -ne 'import not present') { throw "Could not read $stub." }
if ($state -eq 'import not present') {
	Copy-Item $stub $backup -Force
	$tmp = "$stub.new"
	& $helper $backup $tmp
	if ($LASTEXITCODE -ne 0) { Remove-Item $tmp -ErrorAction SilentlyContinue; throw "Could not patch $stub." }
	Move-Item $tmp $stub -Force
}
Write-Host "Pilot Bots installed into $GameDir (addon: $addon). Log: $binDelta\pilotbots.log"
