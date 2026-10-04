param([string]$RunRoot=('E:/FPGA_Sim/m52_movie_'+(Get-Date -Format 'yyyyMMdd_HHmmss')),[switch]$Scene)
$ErrorActionPreference='Stop'
if(Test-Path $RunRoot){throw 'Fresh ASCII path required'}
if($RunRoot -match '[^\x00-\x7F]'){throw 'ASCII path required'}
$project=Split-Path $PSScriptRoot -Parent
New-Item -ItemType Directory $RunRoot | Out-Null
$src=@((Join-Path (Split-Path $project -Parent) 'rhythm_game_mvp/src/hdl/rhythm_renderer.v'),(Join-Path (Split-Path $project -Parent) 'audio_visualizer_prototype/src/hdl/pcm_spectrum_4band.v'))
foreach($n in @('m2v_music_energy','m2v_music_visual','m2v_ui_compositor')){$src+=Join-Path $project "src/hdl/$n.v"}
$src+=Join-Path $project 'src/sim/tb_m2v_m52_movie.sv'
foreach($p in $src){Copy-Item -LiteralPath $p $RunRoot}
$src | ForEach-Object {Get-FileHash -LiteralPath $_} | Select-Object Path,Hash | Export-Csv "$RunRoot/sources-sha256.csv" -NoTypeInformation
foreach($p in @(@('assets/ui/m52_living_core_v01/song01/background.bmp','song1.bmp'),@('assets/ui/m52_living_core_v01/song02/background.bmp','song2.bmp'),@('assets/ui/m52_living_core_v01/song01/hybrid/local_animation.bin','local_animation.bin'),@('assets/ui/m52_living_core_v01/intro/hybrid/local_animation.bin','intro_animation.bin'),@('assets/ui/m52_living_core_v01/audio/intro.pcm','intro.pcm'),@('assets/ui/m52_living_core_v01/song02/hybrid/local_animation.bin','local_animation2.bin'),@('assets/songs/song02_v10/audio/song02_48k_mono_s16le.pcm','song2.pcm'),@('assets/audio/demo_song_01/demo_song_01_48k_mono_s16le.pcm','song.pcm'))){Copy-Item -LiteralPath (Join-Path $project $p[0]) (Join-Path $RunRoot $p[1])}
@('onerror {quit -code 1 -force}','onbreak {quit -code 1 -force}','vlib work','vlog rhythm_renderer.v pcm_spectrum_4band.v m2v_music_energy.v m2v_music_visual.v m2v_ui_compositor.v','vlog -sv tb_m2v_m52_movie.sv',"vsim -t ps $(if($Scene){'-gSCENE=1'}) work.tb_m2v_m52_movie",'run -all','quit -code 0 -force') | Set-Content "$RunRoot/run.do" -Encoding ASCII
Push-Location $RunRoot
try {
 & E:/modeltech64_10.4/win64/vsim.exe -c -l simulation.log -do run.do | Out-Null
 $log=Get-Content simulation.log -Raw
 Select-String simulation.log -Pattern 'PASS:|\*\* (Warning|Error|Fatal)' | ForEach-Object {$_.Line}
 if($LASTEXITCODE -ne 0 -or $log -notmatch 'PASS: M52 actual compositor movie' -or $log -match '\*\* (Warning|Error|Fatal)'){throw 'Movie preview failed'}
}finally{Pop-Location}
