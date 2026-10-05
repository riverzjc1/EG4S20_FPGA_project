param([string]$RunRoot=('E:/FPGA_Sim/shared_preview_'+(Get-Date -Format yyyyMMdd_HHmmss)),
      [string]$ModelSim='E:/modeltech64_10.4/win64/vsim.exe')
$ErrorActionPreference='Stop'
if(Test-Path $RunRoot){throw 'Fresh run directory required'}
if($RunRoot -match '[^\x00-\x7F]' -or $RunRoot.Contains(' ')){throw 'ASCII run path required'}
$project=Split-Path $PSScriptRoot -Parent
New-Item -ItemType Directory $RunRoot | Out-Null
$inputs=@($PSCommandPath,(Join-Path $project 'src/sim/tb_m2v_shared_preview.sv'),(Join-Path $project 'src/board/m2v_builtin_chart.hex'))
foreach($n in @('m2v_song_game','m2v_builtin_chart','m2v_chart_rom','m2v_song02_chart_rom')){$inputs+=Join-Path $project "src/hdl/$n.v"}
foreach($f in $inputs){Copy-Item -LiteralPath $f $RunRoot}
$inputs | ForEach-Object {Get-FileHash -LiteralPath $_} | Select-Object Path,Hash | Export-Csv "$RunRoot/sources-sha256.csv" -NoTypeInformation
@('onerror {quit -code 1 -force}','onbreak {quit -code 1 -force}','vlib work',
'vlog -sv m2v_chart_rom.v m2v_song02_chart_rom.v m2v_builtin_chart.v m2v_song_game.v tb_m2v_shared_preview.sv',
'vsim -t ps work.tb_m2v_shared_preview','run -all','quit -code 0 -force') | Set-Content "$RunRoot/run.do" -Encoding ascii
Push-Location $RunRoot
try {
    & $ModelSim -c -l simulation.log -do run.do | Out-Null
    $code=$LASTEXITCODE;$log=Get-Content simulation.log -Raw
    Select-String simulation.log -Pattern 'PASS:|\*\* (Error|Fatal|Warning)' | ForEach-Object {$_.Line}
    if($code -ne 0 -or $log -notmatch 'PASS: SHARED PREVIEW' -or $log -match '\*\* (Error|Fatal|Warning)'){throw 'Shared preview regression failed'}
} finally {Pop-Location}
