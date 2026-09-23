param(
    [string]$RunRoot=('E:\FPGA_Sim\a2_renderer_' + (Get-Date -Format 'yyyyMMdd_HHmmss')),
    [string]$ModelSim='E:\modeltech64_10.4\win64\vsim.exe'
)
$ErrorActionPreference='Stop'
$RunRoot=[IO.Path]::GetFullPath($RunRoot)
if($RunRoot -match '[^\x00-\x7F]' -or $RunRoot.Contains(' ')){throw 'Use an ASCII run path without spaces'}
if(Test-Path -LiteralPath $RunRoot){throw 'Choose a new run directory'}
$projects=Split-Path (Split-Path $PSScriptRoot -Parent) -Parent
$repo=Split-Path $projects -Parent
$renderer=Join-Path $projects 'rhythm_game_mvp/src/hdl/rhythm_renderer.v'
$test=Join-Path $projects 'rhythm_game_mvp/src/sim/tb_rhythm_renderer_a2.sv'
$baseline='7516b5e8c341c0bbaf47b5f564a4563eb96bd311'
$gitPath='projects/rhythm_game_mvp/src/hdl/rhythm_renderer.v'
$legacy=@(& git -C $repo show "${baseline}:$gitPath")
if($LASTEXITCODE -ne 0 -or !$legacy){throw 'Cannot read pre-A2 renderer from Git baseline'}
$legacyText=($legacy -join "`n") -replace '(?m)^module rhythm_renderer\b','module rhythm_renderer_legacy'
if($legacyText -notmatch '(?m)^module rhythm_renderer_legacy\b'){throw 'Legacy module rename failed'}
New-Item -ItemType Directory -Path $RunRoot | Out-Null
Copy-Item -LiteralPath $renderer,$test -Destination $RunRoot
$legacyPath=Join-Path $RunRoot 'rhythm_renderer_legacy.v'
$legacyText | Set-Content -LiteralPath $legacyPath -Encoding ascii
@'
onerror {quit -code 1 -force}
onbreak {quit -code 1 -force}
vlib work
vlog rhythm_renderer.v rhythm_renderer_legacy.v tb_rhythm_renderer_a2.sv
vsim -c work.tb_rhythm_renderer_a2
run -all
quit -code 0 -force
'@ | Set-Content -LiteralPath (Join-Path $RunRoot 'run.do') -Encoding ascii
$inputs=@($renderer,$test,$PSCommandPath)
$inputs | ForEach-Object {Get-FileHash -LiteralPath $_} | Select-Object Path,Hash |
    Export-Csv -LiteralPath (Join-Path $RunRoot 'sources-sha256.csv') -NoTypeInformation
@{BaselineCommit=$baseline;BaselineSource=$gitPath;BaselineSha256=(Get-FileHash -LiteralPath $legacyPath).Hash} |
    ConvertTo-Json | Set-Content -LiteralPath (Join-Path $RunRoot 'baseline.json') -Encoding ascii
Push-Location $RunRoot
try {
    & $ModelSim -c -l a2.log -do run.do | Out-Null
    $exitCode=$LASTEXITCODE
    $log=Get-Content -LiteralPath 'a2.log' -Raw
    if($exitCode -ne 0 -or $log -notmatch 'PASS: A2 renderer legacy equivalence checks=39033' -or
       $log -match '\*\* (Fatal|Error)'){throw "A2 renderer equivalence failed: $RunRoot"}
    Write-Output "PASS: A2 renderer legacy equivalence checks=39033; evidence=$RunRoot"
} finally {Pop-Location}
