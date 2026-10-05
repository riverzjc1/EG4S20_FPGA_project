param([string]$RunRoot=('E:/FPGA_Sim/m51_'+(Get-Date -Format 'yyyyMMdd_HHmmss')),[string[]]$Cases=@('formal','capacity','intro','preview'),[switch]$IntroAsset,[string]$ModelSim='E:/modeltech64_10.4/win64/vsim.exe')
$ErrorActionPreference='Stop'
if(Test-Path -LiteralPath $RunRoot){throw 'Fresh ASCII run path required'}
if($RunRoot -match '[^\x00-\x7F]'){throw 'ASCII run path required'}
$project=Split-Path $PSScriptRoot -Parent
New-Item -ItemType Directory -Path $RunRoot | Out-Null
$sources=@()
foreach($n in @('rhythm_game_core','rhythm_renderer','rhythm_m2_ui_controller','rhythm_m2_ui_renderer')){$sources+=Join-Path (Split-Path $project -Parent) "rhythm_game_mvp/src/hdl/$n.v"}
$sources+=Join-Path (Split-Path $project -Parent) 'audio_visualizer_prototype/src/hdl/pcm_spectrum_4band.v'
foreach($n in @('m2v_pcm_sequence','m2v_ui_snapshot','m2v_music_energy','m2v_music_visual','m2v_ui_compositor','m2v_chart_rom','m2v_song02_chart_rom','m2v_builtin_chart','m2v_song_game','m2v_game_scene','m2v_demo_audio')){$sources+=Join-Path $project "src/hdl/$n.v"}
foreach($case in $Cases){$sources+=Join-Path $project "src/sim/tb_m2v_m51_$case.sv"}
foreach($p in $sources){Copy-Item -LiteralPath $p -Destination $RunRoot}
Copy-Item -LiteralPath (Join-Path $project 'assets/ui/themes_20261004/song01/play_640x480.bmp') -Destination "$RunRoot/song1.bmp"
Copy-Item -LiteralPath (Join-Path $project 'assets/ui/themes_20261004/song02/play_640x480.bmp') -Destination "$RunRoot/song2.bmp"
Copy-Item -LiteralPath (Join-Path $project 'assets/songs/demo_song_01/hybrid_v02/local_animation.bin') -Destination $RunRoot
if($IntroAsset){Copy-Item -LiteralPath (Join-Path $project 'assets/ui/m51_intro_v01/intro_48k_mono_s16le.pcm') -Destination "$RunRoot/intro.pcm"}
$sources | ForEach-Object {Get-FileHash -LiteralPath $_} | Select-Object Path,Hash | Export-Csv "$RunRoot/sources-sha256.csv" -NoTypeInformation
Copy-Item -LiteralPath (Join-Path $project 'src/board/m2v_builtin_chart.hex') -Destination $RunRoot
Push-Location $RunRoot
try {
 foreach($case in $Cases){
  $top="tb_m2v_m51_$case"
  $hdl=if($case -eq 'capacity'){'m2v_song_game.v m2v_chart_rom.v m2v_ui_snapshot.v'}else{'rhythm_game_core.v rhythm_renderer.v rhythm_m2_ui_controller.v rhythm_m2_ui_renderer.v pcm_spectrum_4band.v m2v_pcm_sequence.v m2v_ui_snapshot.v m2v_music_energy.v m2v_music_visual.v m2v_ui_compositor.v m2v_chart_rom.v m2v_song02_chart_rom.v m2v_builtin_chart.v m2v_song_game.v m2v_game_scene.v m2v_demo_audio.v'}
  $flags=if($case -eq 'intro' -and $IntroAsset){'-gREAL_ASSET=1'}else{''}
  @('onerror {quit -code 1 -force}','onbreak {quit -code 1 -force}','if {[file exists work]} {vdel -lib work -all}','vlib work',"vlog $hdl","vlog -sv $top.sv","vsim -t ps $flags work.$top",'run -all','quit -code 0 -force') | Set-Content "$case.do" -Encoding ASCII
  & $ModelSim -c -l "$case.log" -do "$case.do" | Out-Null
  $exitCode=$LASTEXITCODE;$log=Get-Content "$case.log" -Raw
  Select-String "$case.log" -Pattern 'PASS:|\*\* (Warning|Error|Fatal)' | ForEach-Object {$_.Line}
  if($exitCode -ne 0 -or $log -notmatch 'PASS: M51' -or $log -match '\*\* (Warning|Error|Fatal)'){throw "M51 $case failed"}
 }
 @{Result='PASS';Cases=$Cases;Scope='M5.1 actual formal chart, capacity fixture, one-shot PCM intro fixture and actual compositor; not physical board acceptance'} | ConvertTo-Json | Set-Content summary.json -Encoding UTF8
}finally{Pop-Location}
