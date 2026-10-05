param(
    [string]$RunRoot=('E:/FPGA_Sim/m4_'+(Get-Date -Format 'yyyyMMdd_HHmmss')),
    [string]$ModelSim='E:/modeltech64_10.4/win64/vsim.exe',
    [ValidateRange(200,2000)][int]$PreviewMs=600,[ValidateRange(0,1)][int]$Song2Formal=0,
    [ValidateRange(0,1)][int]$CustomEnable=0,
    [string[]]$Cases=@('energy','music_ui','player','ui','snapshot','song')
)
$ErrorActionPreference='Stop'
$RunRoot=[IO.Path]::GetFullPath($RunRoot)
if($RunRoot -match '[^\x00-\x7F]' -or $RunRoot.Contains(' ')){throw 'ASCII path required'}
if(Test-Path -LiteralPath $RunRoot){throw 'Choose a fresh run directory'}
New-Item -ItemType Directory -Path $RunRoot | Out-Null
$project=Split-Path $PSScriptRoot -Parent
$projects=Split-Path $project -Parent
$inputs=@()
foreach($rel in @('rhythm_game_core.v','rhythm_renderer.v','rhythm_m2_ui_controller.v','rhythm_m2_ui_renderer.v')){
    $src=Join-Path $projects "rhythm_game_mvp/src/hdl/$rel"
    Copy-Item -LiteralPath $src -Destination $RunRoot;$inputs+=$src
}
$src=Join-Path $projects 'audio_visualizer_prototype/src/hdl/pcm_spectrum_4band.v'
Copy-Item -LiteralPath $src -Destination $RunRoot;$inputs+=$src
foreach($name in @('m2v_uart','m2v_custom_chart','m2v_pcm_cdc','m2v_pcm_sequence','m2v_demo_audio','m2v_ui_snapshot','m2v_music_energy','m2v_music_visual','m2v_ui_compositor','m2v_chart_rom','m2v_song02_chart_rom','m2v_builtin_chart','m2v_song_game','m2v_game_scene')){
    $src=Join-Path $project "src/hdl/$name.v"
    Copy-Item -LiteralPath $src -Destination $RunRoot;$inputs+=$src
}
foreach($entry in @(@('assets/audio/demo_song_01/demo_song_01_48k_mono_s16le.pcm','demo.pcm'),@('assets/chart/demo_song_01/chart.mem','chart.mem'),@('assets/ui/fullscreen_640x480_m2/ui_play_bg.bmp','ui_play_bg.bmp'))){
    $src=Join-Path $project $entry[0];Copy-Item -LiteralPath $src -Destination (Join-Path $RunRoot $entry[1]);$inputs+=$src
}
$src=Join-Path $project 'src/sim/tb_m2v_s3_snapshot_stress.sv'
Copy-Item -LiteralPath $src -Destination $RunRoot;$inputs+=$src
if($Cases -contains 'themes'){
    New-Item -ItemType Directory -Path (Join-Path $RunRoot 'assets/ui') -Force | Out-Null
    Copy-Item -LiteralPath (Join-Path $project 'assets/ui/themes_20261004') -Destination (Join-Path $RunRoot 'assets/ui') -Recurse
}
if($Cases -contains 'dual' -or $Cases -contains 'watch'){
    $src=Join-Path $project 'assets/songs/song02_v10/audio/song02_48k_mono_s16le.pcm';Copy-Item -LiteralPath $src -Destination (Join-Path $RunRoot 'song2.pcm');$inputs+=$src
}
foreach($case in $Cases){if($case -ne 'snapshot'){
    $src=Join-Path $project $(if($case -eq 'themes'){'src/sim/tb_m2v_theme_watch_ui.sv'}elseif($case -eq 'watch'){'src/sim/tb_m2v_song02_dual.sv'}elseif($case -eq 'song02_ui'){'src/sim/tb_m2v_song02_ui.sv'}elseif($case -eq 'wide_player'){'src/sim/tb_m2v_song02_wide_player.sv'}elseif($case -eq 'dual'){'src/sim/tb_m2v_song02_dual.sv'}elseif($case -eq 'song'){'src/sim/tb_m2v_m2_song.sv'}else{$(if($case -in @('energy','music_ui')){"src/sim/tb_m2v_m4_$case.sv"}else{"src/sim/tb_m2v_m3_$case.sv"})})
    Copy-Item -LiteralPath $src -Destination $RunRoot;$inputs+=$src
}}
$inputs+=$PSCommandPath
$inputs | ForEach-Object {Get-FileHash -LiteralPath $_} | Select-Object Path,Hash | Export-Csv (Join-Path $RunRoot 'sources-sha256.csv') -NoTypeInformation
Copy-Item -LiteralPath (Join-Path $project 'src/board/m2v_builtin_chart.hex') -Destination $RunRoot
Push-Location $RunRoot
try {
    $compile=@('onerror {quit -code 1 -force}','onbreak {quit -code 1 -force}','if {[file exists work]} {vdel -lib work -all}','vlib work',
        'vlog m2v_uart.v m2v_custom_chart.v m2v_pcm_cdc.v rhythm_game_core.v rhythm_renderer.v rhythm_m2_ui_controller.v rhythm_m2_ui_renderer.v pcm_spectrum_4band.v m2v_pcm_sequence.v m2v_demo_audio.v m2v_ui_snapshot.v m2v_music_energy.v m2v_music_visual.v m2v_ui_compositor.v m2v_chart_rom.v m2v_song02_chart_rom.v m2v_builtin_chart.v m2v_song_game.v m2v_game_scene.v')
    foreach($case in $Cases){
        $top=if($case -eq 'themes'){'tb_m2v_theme_watch_ui'}elseif($case -eq 'watch'){'tb_m2v_song02_dual'}elseif($case -eq 'song02_ui'){'tb_m2v_song02_ui'}elseif($case -eq 'wide_player'){'tb_m2v_song02_wide_player'}elseif($case -eq 'dual'){'tb_m2v_song02_dual'}elseif($case -eq 'snapshot'){'tb_m2v_s3_snapshot_stress'}elseif($case -eq 'song'){'tb_m2v_m2_song'}elseif($case -in @('energy','music_ui')){"tb_m2v_m4_$case"}else{"tb_m2v_m3_$case"}
        $extra=if($case -eq 'watch'){" -gWATCH=1 -gFORMAL_CHART=$Song2Formal"}elseif($case -eq 'dual'){" -gFORMAL_CHART=$Song2Formal"}elseif($case -eq 'snapshot'){' -gFORMAL_CUES=1'}elseif($case -eq 'song'){' -gM4_CHECKS=1'}elseif($case -eq 'player'){" -gPREVIEW_MS=$PreviewMs"}else{''}
        if($case -in @('dual','watch')){$extra+=" -gCUSTOM_ENABLE=$CustomEnable"}
        ($compile+@("vlog -sv $top.sv","vsim -t ps$extra work.$top",'run -all','quit -code 0 -force')) | Set-Content "$case.do" -Encoding ascii
        & $ModelSim -c -l "$case.log" -do "$case.do" | Out-Null
        $code=$LASTEXITCODE;$log=Get-Content "$case.log" -Raw
        Select-String "$case.log" -Pattern 'PASS:|\*\* Warning|\*\* Error|\*\* Fatal' | ForEach-Object {$_.Line}
        if($case -eq 'dual' -and $log -notmatch 'PASS: Song02 dual audio master checked=12480000'){throw 'Song02 complete PCM regression failed'}
        if($code -ne 0 -or $log -notmatch 'PASS: (M2|M3|M4|S3|Song02|themes)' -or $log -match '\*\* (Warning|Error|Fatal)'){throw "M4 $case failed"}
    }
    @{Scope='RTL automatic regression; physical monitor/listening pending';Cases=$Cases;PreviewMs=$PreviewMs;Result='PASS'} | ConvertTo-Json | Set-Content 'summary.json' -Encoding utf8
}finally{Pop-Location}
Write-Output "M4 passed: $RunRoot"

