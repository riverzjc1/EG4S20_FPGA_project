param(
    [string]$RunRoot=('E:\FPGA_Sim\s3_' + (Get-Date -Format 'yyyyMMdd_HHmmss')),
    [string]$ModelSim='E:\modeltech64_10.4\win64\vsim.exe',
    [switch]$FormalBackground,
    [string[]]$Cases=@('render','scene','snapshot_stress','audio_clock','spectrum','practice','ui')
)
$ErrorActionPreference='Stop'
$RunRoot=[IO.Path]::GetFullPath($RunRoot)
if($RunRoot -match '[^\x00-\x7F]' -or $RunRoot.Contains(' ')){throw 'Use an ASCII path without spaces.'}
if(Test-Path -LiteralPath $RunRoot){throw 'Choose a new run directory.'}
$project=Split-Path $PSScriptRoot -Parent
$projects=Split-Path $project -Parent
New-Item -ItemType Directory -Path $RunRoot | Out-Null
$sources=@()
foreach($relative in @('rhythm_game_mvp\src\hdl\rhythm_game_core.v','rhythm_game_mvp\src\hdl\rhythm_m2_ui_controller.v','rhythm_game_mvp\src\hdl\rhythm_renderer.v','rhythm_game_mvp\src\hdl\rhythm_m2_ui_renderer.v','audio_visualizer_prototype\src\hdl\pcm_spectrum_4band.v')){
    $source=Join-Path $projects $relative
    Copy-Item -LiteralPath $source -Destination $RunRoot
    $sources+=Get-FileHash -LiteralPath $source
}
foreach($name in @('m2v_pcm_sequence','m2v_ui_snapshot','m2v_music_energy','m2v_music_visual','m2v_ui_compositor','m2v_chart_rom','m2v_song_game','m2v_game_scene')){
    $source=Join-Path $project "src\hdl\$name.v"
    Copy-Item -LiteralPath $source -Destination $RunRoot
    $sources+=Get-FileHash -LiteralPath $source
}
Copy-Item -LiteralPath (Join-Path $project 'src\sim\run_m2v_s3.do') -Destination $RunRoot
if($Cases -contains 'ui'){
    $source=Join-Path $project $(if($FormalBackground){'assets/ui/current_640x480/ui_common_bg.bmp'}else{'assets/ui/ui_common_bg.bmp'})
    Copy-Item -LiteralPath $source -Destination $RunRoot
    $sources+=Get-FileHash -LiteralPath $source
}
if($Cases -contains 'practice'){
    $source=Join-Path $project 'src/board/m2v_board_smoke_top.v'
    Copy-Item -LiteralPath $source -Destination $RunRoot
    $sources+=Get-FileHash -LiteralPath $source
}
foreach($case in $Cases){
    $source=Join-Path $project "src\sim\tb_m2v_s3_$case.sv"
    Copy-Item -LiteralPath $source -Destination $RunRoot
    $sources+=Get-FileHash -LiteralPath $source
}
$sources | Select-Object Path,Hash | Export-Csv -LiteralPath (Join-Path $RunRoot 'sources-sha256.csv') -NoTypeInformation
$oldTop=$env:S3_TEST_TOP
$results=[ordered]@{RunRoot=$RunRoot;Scope='RTL simulation only';Cases=@{}}
Push-Location $RunRoot
try{
    foreach($case in $Cases){
        $env:S3_TEST_TOP="tb_m2v_s3_$case"
        & $ModelSim -c -l "$case.log" -do run_m2v_s3.do | Out-Null
        $exitCode=$LASTEXITCODE
        $log=Get-Content -LiteralPath "$case.log" -Raw
        Select-String -LiteralPath "$case.log" -Pattern 'PASS:|\*\* Warning|\*\* Error|\*\* Fatal' | ForEach-Object {$_.Line}
        if($exitCode -ne 0 -or $log -notmatch 'PASS: S3' -or $log -match '\*\* (Fatal|Error|Warning)|FAIL:'){throw "S3 $case failed: $RunRoot\$case.log"}
        $results.Cases[$case]='PASS'
    }
    $results | ConvertTo-Json -Depth 4 | Set-Content -LiteralPath 'summary.json' -Encoding utf8
}finally{Pop-Location;$env:S3_TEST_TOP=$oldTop}
Write-Output "S3 validation passed: $RunRoot"
