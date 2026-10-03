param(
    [string]$RunRoot=('E:/FPGA_Sim/m1_audio_'+(Get-Date -Format 'yyyyMMdd_HHmmss')),
    [string]$ModelSim='E:/modeltech64_10.4/win64/vsim.exe'
)
$ErrorActionPreference='Stop'
if($RunRoot -match '[^\x00-\x7F]' -or $RunRoot.Contains(' ')){throw 'Use an ASCII path without spaces'}
if(Test-Path -LiteralPath $RunRoot){throw 'Choose a fresh run directory'}
$project=Split-Path $PSScriptRoot -Parent
New-Item -ItemType Directory -Path $RunRoot | Out-Null
$sources=@(
    (Join-Path $project 'src/hdl/m2v_demo_audio.v'),
    (Join-Path $project 'src/hdl/m2v_pcm_sequence.v'),
    (Join-Path $project 'src/sim/tb_m2v_demo_audio.sv'))
foreach($source in $sources){Copy-Item -LiteralPath $source -Destination $RunRoot}
$pcm=Join-Path $project 'assets/audio/demo_song_01/demo_song_01_48k_mono_s16le.pcm'
Copy-Item -LiteralPath $pcm -Destination (Join-Path $RunRoot 'demo.pcm')
@'
onerror {quit -code 1 -force}
onbreak {quit -code 1 -force}
vlib work
vlog m2v_demo_audio.v m2v_pcm_sequence.v
vlog -sv tb_m2v_demo_audio.sv
vsim -t ps work.tb_m2v_demo_audio
run -all
quit -code 0 -force
'@ | Set-Content -LiteralPath (Join-Path $RunRoot 'run.do') -Encoding ascii
@($sources+$pcm+$PSCommandPath) | ForEach-Object{Get-FileHash -LiteralPath $_} | Select-Object Path,Hash | Export-Csv (Join-Path $RunRoot 'sources-sha256.csv') -NoTypeInformation
Push-Location $RunRoot
try{
    & $ModelSim -c -l audio.log -do run.do | Out-Null
    $exitCode=$LASTEXITCODE
    $log=Get-Content audio.log -Raw
    if($exitCode -ne 0 -or $log -notmatch 'PASS: M1 Demo PCM' -or $log -match '\*\* (Fatal|Error|Warning)'){throw "M1 audio failed: $RunRoot"}
    Select-String audio.log -Pattern 'PASS:' | ForEach-Object{$_.Line}
}finally{Pop-Location}
