param([string]$RunRoot=('E:/FPGA_Sim/hybrid_preview_'+(Get-Date -Format 'yyyyMMdd_HHmmss')))
$ErrorActionPreference='Stop'
if(Test-Path $RunRoot){throw 'Fresh run path required'}
$project=Split-Path $PSScriptRoot -Parent
New-Item -ItemType Directory $RunRoot | Out-Null
$sources=@((Join-Path (Split-Path $project -Parent) 'rhythm_game_mvp/src/hdl/rhythm_renderer.v'))
foreach($rel in @('src/hdl/m2v_music_visual.v','src/hdl/m2v_ui_compositor.v','src/sim/tb_m2v_hybrid_preview.sv','assets/ui/themes_20261004/song01/play_640x480.bmp','assets/songs/demo_song_01/hybrid_v02/local_animation.bin')){$sources+=Join-Path $project $rel}
foreach($f in $sources){Copy-Item $f $RunRoot}
$sources | ForEach-Object {Get-FileHash $_} | Select-Object Path,Hash | Export-Csv "$RunRoot/sources-sha256.csv" -NoTypeInformation
@('onerror {quit -code 1 -force}','onbreak {quit -code 1 -force}','vlib work',
'vlog rhythm_renderer.v m2v_music_visual.v m2v_ui_compositor.v','vlog -sv tb_m2v_hybrid_preview.sv',
'vsim -t ps work.tb_m2v_hybrid_preview','run -all','quit -code 0 -force') | Set-Content "$RunRoot/run.do" -Encoding ascii
Push-Location $RunRoot
try {
 & E:/modeltech64_10.4/win64/vsim.exe -c -l simulation.log -do run.do | Out-Null
 $log=Get-Content simulation.log -Raw
 Select-String simulation.log -Pattern 'PASS:|\*\* Error|\*\* Fatal' | ForEach-Object {$_.Line}
 if($LASTEXITCODE -ne 0 -or $log -notmatch 'PASS: HYBRID compositor' -or $log -match '\*\* (Warning|Error|Fatal)'){throw 'Preview failed'}
}finally{Pop-Location}
