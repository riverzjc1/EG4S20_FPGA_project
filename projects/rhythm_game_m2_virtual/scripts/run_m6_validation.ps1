param(
    [string]$RunRoot=('E:/FPGA_Sim/m6_'+(Get-Date -Format 'yyyyMMdd_HHmmss')),
    [string]$Python='E:/FPGA_Sim/m6_venv/Scripts/python.exe',
    [string]$ModelSim='E:/modeltech64_10.4/win64/vsim.exe',
    [string]$SongPack='E:/AI_codex_workspace/AIGC/song03-07-fpga-playable-pack-v02.zip',
    [string]$TdRoot='E:/Anlogic/TD_6.2.1_Engineer_6.2.168.116',
    [string]$OfficialHdl='E:/FPGA_Sim/hx4s20_official_2026/lab_ex5_i2s/src/user_source/hdl_source',
    [string[]]$Cases=@('protocol','uart','game','tf')
)
$ErrorActionPreference='Stop'
if(Test-Path $RunRoot){throw 'Fresh ASCII run path required'}
if($RunRoot -match '[^\x00-\x7F]' -or $RunRoot.Contains(' ')){throw 'ASCII run path required'}
New-Item -ItemType Directory $RunRoot | Out-Null
$project=Split-Path $PSScriptRoot -Parent
$projects=Split-Path $project -Parent
$tool=Join-Path $project 'tools/m6_chart'
& $Python -m unittest discover -s $tool -p test_*.py -v *> "$RunRoot/pc-tests.log"
if($LASTEXITCODE -ne 0){Get-Content "$RunRoot/pc-tests.log";throw 'PC tests failed'}
& $Python (Join-Path $tool 'test_chart_cli.py') --vectors $RunRoot
if($LASTEXITCODE -ne 0){throw 'PC compiler vector generation failed'}
& $Python (Join-Path $tool 'test_tf_chart.py') --vectors $RunRoot
if($LASTEXITCODE -ne 0){throw 'TF record vectors failed'}
if(($Cases -contains 'library') -or ($Cases -contains 'visual')){
    & $Python (Join-Path $tool 'test_song_library.py') --vectors $RunRoot $SongPack
    if($LASTEXITCODE -ne 0){throw 'Song library vectors failed'}
}
if($Cases -contains 'visual'){
    & $Python (Join-Path $tool 'test_visual_events.py') --vectors $RunRoot
    if($LASTEXITCODE -ne 0){throw 'Visual vectors failed'}
}
Copy-Item -LiteralPath (Join-Path $project 'src/board/m2v_builtin_chart.hex') $RunRoot
$inputs=@((Join-Path $project 'src/board/m2v_builtin_chart.hex'))
foreach($n in @('rhythm_game_core','rhythm_renderer','rhythm_m2_ui_controller','rhythm_m2_ui_renderer')){$inputs+=Join-Path $projects "rhythm_game_mvp/src/hdl/$n.v"}
$inputs+=Join-Path $projects 'audio_visualizer_prototype/src/hdl/pcm_spectrum_4band.v'
foreach($n in @('m2v_visual_events','m2v_uart','m2v_chart_tf','m2v_song_library','m2v_custom_chart','m2v_chart_rom','m2v_song02_chart_rom','m2v_builtin_chart','m2v_song_game','m2v_pcm_sequence','m2v_ui_snapshot','m2v_music_energy','m2v_music_visual','m2v_ui_compositor','m2v_game_scene')){$inputs+=Join-Path $project "src/hdl/$n.v"}
$libraryNames=@()
if(($Cases -contains 'tf') -or ($Cases -contains 'library') -or ($Cases -contains 'visual')){
    $lib=Join-Path $TdRoot 'sim_release/eg4'
    foreach($n in @('eg_phy_glbl','eg_logic_io','eg_logic_bram','eg_phy_bram','eg_logic_ramfifo')){$inputs+=Join-Path $lib "$n.v";$libraryNames+="$n.v"}
    $inputs+=Join-Path $OfficialHdl 'IP/afifo_32_16_256.v'
    $libraryNames+='afifo_32_16_256.v'
}
$names=@($inputs | Where-Object {$_ -match '\.v$'} | ForEach-Object {Split-Path $_ -Leaf})
foreach($case in $Cases){$inputs+=Join-Path $project "src/sim/tb_m2v_m6_$case.sv"}
foreach($f in $inputs){Copy-Item -LiteralPath $f $RunRoot}
foreach($name in @('chart_cli.py','test_chart_cli.py','tf_chart.py','test_tf_chart.py','song_library.py','test_song_library.py','visual_events.py','test_visual_events.py')){$inputs+=Join-Path $tool $name}
if(($Cases -contains 'library') -or ($Cases -contains 'visual')){$inputs+=$SongPack}
$inputs+=$PSCommandPath
$inputs | ForEach-Object {Get-FileHash -LiteralPath $_} | Select-Object Path,Hash | Export-Csv "$RunRoot/sources-sha256.csv" -NoTypeInformation
Push-Location $RunRoot
try{
    foreach($case in $Cases){
        $top="tb_m2v_m6_$case"
        @('onerror {quit -code 1 -force}','onbreak {quit -code 1 -force}','if {[file exists work]} {vdel -lib work -all}','vlib work',('vlog -permissive '+($names -join ' ')),"vlog -sv $top.sv","vsim -t ps -voptargs=-permissive work.$top $(if($case -in @('tf','library','visual')){'work.glbl'})",'run -all','quit -code 0 -force') | Set-Content "$case.do" -Encoding ASCII
        & $ModelSim -c -l "$case.log" -do "$case.do" | Out-Null
        $code=$LASTEXITCODE;$log=Get-Content "$case.log" -Raw
        Select-String "$case.log" -Pattern 'PASS:|\*\* (Warning|Error|Fatal)' | ForEach-Object {$_.Line}
        $unexpected=@($log -split "`r?`n" | Where-Object {$_ -match '\*\* Warning:' -and $_ -notmatch 'afifo_32_16_256\.v\(231\)'})
        if($code -ne 0 -or $log -notmatch 'PASS: M6' -or $log -match '\*\* (Error|Fatal)' -or $unexpected.Count -ne 0){throw "M6 $case failed: $RunRoot"}
    }
    @{Result='PASS';Cases=$Cases;Scope='PC compiler + actual UART/BRAM/core lifecycle RTL; physical verification separate'} | ConvertTo-Json | Set-Content summary.json -Encoding UTF8
}finally{Pop-Location}
