param([string]$RunRoot=('E:/FPGA_Sim/m52_'+(Get-Date -Format 'yyyyMMdd_HHmmss')),[string[]]$Cases=@('core1','core2','intro','audio'),[string]$ModelSim='E:/modeltech64_10.4/win64/vsim.exe')
$ErrorActionPreference='Stop'
if(Test-Path $RunRoot){throw 'Fresh ASCII directory required'}
if($RunRoot -match '[^\x00-\x7F]'){throw 'ASCII directory required'}
$project=Split-Path $PSScriptRoot -Parent
New-Item -ItemType Directory $RunRoot | Out-Null
$sources=@()
foreach($n in @('rhythm_game_core','rhythm_renderer','rhythm_m2_ui_controller','rhythm_m2_ui_renderer')){$sources+=Join-Path (Split-Path $project -Parent) "rhythm_game_mvp/src/hdl/$n.v"}
$sources+=Join-Path (Split-Path $project -Parent) 'audio_visualizer_prototype/src/hdl/pcm_spectrum_4band.v'
foreach($n in @('m2v_pcm_sequence','m2v_ui_snapshot','m2v_music_energy','m2v_music_visual','m2v_ui_compositor','m2v_chart_rom','m2v_song02_chart_rom','m2v_builtin_chart','m2v_song_game','m2v_sfx_rom','m2v_game_scene','m2v_demo_audio','m2v_local_animation')){$sources+=Join-Path $project "src/hdl/$n.v"}
foreach($n in @('core','audio')){$sources+=Join-Path $project "src/sim/tb_m2v_m52_$n.sv"}
foreach($f in $sources){Copy-Item -LiteralPath $f $RunRoot}
Copy-Item -LiteralPath (Join-Path $project 'src/board/m2v_sfx.hex') $RunRoot
Copy-Item -LiteralPath (Join-Path $project 'src/board/m2v_sfx_delta.hex') $RunRoot
foreach($name in @('intro','menu')){Copy-Item -LiteralPath (Join-Path $project "assets/ui/m52_living_core_v01/audio/$name.pcm") $RunRoot}
Copy-Item -LiteralPath (Join-Path $project 'assets/audio/demo_song_01/demo_song_01_48k_mono_s16le.pcm') "$RunRoot/song1.pcm"
Copy-Item -LiteralPath (Join-Path $project 'assets/songs/song02_v10/audio/song02_48k_mono_s16le.pcm') "$RunRoot/song2.pcm"
$sources | ForEach-Object {Get-FileHash -LiteralPath $_} | Select-Object Path,Hash | Export-Csv "$RunRoot/sources-sha256.csv" -NoTypeInformation
Copy-Item -LiteralPath (Join-Path $project 'src/board/m2v_builtin_chart.hex') -Destination $RunRoot
Push-Location $RunRoot
try {
 foreach($case in $Cases){
  $top='tb_m2v_m52_core';$flags='';$hdl='m2v_local_animation.v'
  switch($case){
   core1{$asset='song01';$flags='-gSONG=0'}
   core2{$asset='song02';$flags='-gSONG=1'}
   intro{$asset='intro';$flags='-gINTRO=1'}
   audio{$top='tb_m2v_m52_audio';$hdl='rhythm_game_core.v rhythm_renderer.v rhythm_m2_ui_controller.v rhythm_m2_ui_renderer.v pcm_spectrum_4band.v m2v_pcm_sequence.v m2v_ui_snapshot.v m2v_music_energy.v m2v_music_visual.v m2v_ui_compositor.v m2v_chart_rom.v m2v_song02_chart_rom.v m2v_builtin_chart.v m2v_song_game.v m2v_sfx_rom.v m2v_game_scene.v m2v_demo_audio.v'}
   default{throw "Unknown case $case"}
  }
  if($case -ne 'audio'){Copy-Item -LiteralPath (Join-Path $project "assets/ui/m52_living_core_v01/$asset/hybrid/local_animation.bin") local_animation.bin -Force}
  @('onerror {quit -code 1 -force}','onbreak {quit -code 1 -force}','if {[file exists work]} {vdel -lib work -all}','vlib work',"vlog $hdl","vlog -sv $top.sv","vsim -t ps $flags work.$top",'run -all','quit -code 0 -force') | Set-Content "$case.do" -Encoding ASCII
  & $ModelSim -c -l "$case.log" -do "$case.do" | Out-Null
  $code=$LASTEXITCODE;$log=Get-Content "$case.log" -Raw
  Select-String "$case.log" -Pattern 'PASS:|\*\* (Warning|Error|Fatal)' | ForEach-Object {$_.Line}
  if($code -ne 0 -or $log -notmatch 'PASS: M52' -or $log -match '\*\* (Warning|Error|Fatal)'){throw "M52 $case failed"}
 }
 @{Result='PASS';Cases=$Cases;Scope='Actual core64 RGB565 payloads and PCM samples; simulation, not physical HDMI acceptance'} | ConvertTo-Json | Set-Content summary.json -Encoding UTF8
}finally{Pop-Location}
