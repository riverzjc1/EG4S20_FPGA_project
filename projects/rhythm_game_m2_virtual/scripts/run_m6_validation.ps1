param(
    [string]$RunRoot=('E:/FPGA_Sim/m6_'+(Get-Date -Format 'yyyyMMdd_HHmmss')),
    [string]$Python='E:/FPGA_Sim/m6_venv/Scripts/python.exe',
    [string]$ModelSim='E:/modeltech64_10.4/win64/vsim.exe',
    [string[]]$Cases=@('protocol','uart','game')
)
$ErrorActionPreference='Stop'
if(Test-Path $RunRoot){throw 'Fresh ASCII run path required'}
if($RunRoot -match '[^\x00-\x7F]' -or $RunRoot.Contains(' ')){throw 'ASCII run path required'}
New-Item -ItemType Directory $RunRoot | Out-Null
$project=Split-Path $PSScriptRoot -Parent
$projects=Split-Path $project -Parent
$tool=Join-Path $project 'tools/m6_chart'
& $Python -m unittest discover -s $tool -p test_chart_cli.py -v *> "$RunRoot/pc-tests.log"
if($LASTEXITCODE -ne 0){Get-Content "$RunRoot/pc-tests.log";throw 'PC tests failed'}
& $Python (Join-Path $tool 'test_chart_cli.py') --vectors $RunRoot
if($LASTEXITCODE -ne 0){throw 'PC compiler vector generation failed'}
$inputs=@()
foreach($n in @('rhythm_game_core','rhythm_renderer','rhythm_m2_ui_controller','rhythm_m2_ui_renderer')){$inputs+=Join-Path $projects "rhythm_game_mvp/src/hdl/$n.v"}
$inputs+=Join-Path $projects 'audio_visualizer_prototype/src/hdl/pcm_spectrum_4band.v'
foreach($n in @('m2v_uart','m2v_custom_chart','m2v_chart_rom','m2v_song02_chart_rom','m2v_song_game','m2v_pcm_sequence','m2v_ui_snapshot','m2v_music_energy','m2v_music_visual','m2v_ui_compositor','m2v_game_scene')){$inputs+=Join-Path $project "src/hdl/$n.v"}
$names=@($inputs | ForEach-Object {Split-Path $_ -Leaf})
foreach($case in $Cases){$inputs+=Join-Path $project "src/sim/tb_m2v_m6_$case.sv"}
foreach($f in $inputs){Copy-Item -LiteralPath $f $RunRoot}
$inputs+=Join-Path $tool 'chart_cli.py';$inputs+=Join-Path $tool 'test_chart_cli.py';$inputs+=$PSCommandPath
$inputs | ForEach-Object {Get-FileHash -LiteralPath $_} | Select-Object Path,Hash | Export-Csv "$RunRoot/sources-sha256.csv" -NoTypeInformation
Push-Location $RunRoot
try{
    foreach($case in $Cases){
        $top="tb_m2v_m6_$case"
        @('onerror {quit -code 1 -force}','onbreak {quit -code 1 -force}','if {[file exists work]} {vdel -lib work -all}','vlib work',('vlog '+($names -join ' ')),"vlog -sv $top.sv","vsim -t ps work.$top",'run -all','quit -code 0 -force') | Set-Content "$case.do" -Encoding ASCII
        & $ModelSim -c -l "$case.log" -do "$case.do" | Out-Null
        $code=$LASTEXITCODE;$log=Get-Content "$case.log" -Raw
        Select-String "$case.log" -Pattern 'PASS:|\*\* (Warning|Error|Fatal)' | ForEach-Object {$_.Line}
        if($code -ne 0 -or $log -notmatch 'PASS: M6' -or $log -match '\*\* (Warning|Error|Fatal)'){throw "M6 $case failed: $RunRoot"}
    }
    @{Result='PASS';Cases=$Cases;Scope='PC compiler + actual UART/BRAM/core lifecycle RTL; physical verification separate'} | ConvertTo-Json | Set-Content summary.json -Encoding UTF8
}finally{Pop-Location}
