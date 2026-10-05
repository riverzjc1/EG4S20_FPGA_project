param(
    [string]$RunRoot=('E:/FPGA_Sim/m6_regression_'+(Get-Date -Format 'yyyyMMdd_HHmmss')),
    [string]$Python='E:/FPGA_Sim/m6_venv/Scripts/python.exe',
    [string]$SongPack='E:/AI_codex_workspace/AIGC/song03-07-fpga-playable-pack-v02.zip',
    [switch]$SongLibrary
)
$ErrorActionPreference='Stop'
if(Test-Path -LiteralPath $RunRoot){throw 'Fresh ASCII run directory required'}
if($RunRoot -match '[^\x00-\x7F]' -or $RunRoot.Contains(' ')){throw 'ASCII path without spaces required'}
New-Item -ItemType Directory -Path $RunRoot | Out-Null
$uploadCases=@('protocol','uart','game','tf')
if($SongLibrary){$uploadCases+='library'}
& "$PSScriptRoot/run_m6_validation.ps1" -RunRoot "$RunRoot/upload-game" -Python $Python -SongPack $SongPack -Cases $uploadCases
& "$PSScriptRoot/run_m4_validation.ps1" -RunRoot "$RunRoot/builtin-pcm" -Cases dual,watch -Song2Formal 1 -CustomEnable 1
& "$PSScriptRoot/run_m51_validation.ps1" -RunRoot "$RunRoot/manual-boundaries" -Cases formal,capacity
& "$PSScriptRoot/run_m4_validation.ps1" -RunRoot "$RunRoot/m3-m4-cdc" -Cases player,music_ui,snapshot
& "$PSScriptRoot/run_m52_validation.ps1" -RunRoot "$RunRoot/menu-audio"
& "$PSScriptRoot/run_theme_board_adapter.ps1" -RunRoot "$RunRoot/board-adapter"
$mediaCases=@('m6_tf_spi','m6_media')
if($SongLibrary){
 & "$PSScriptRoot/run_m51_validation.ps1" -RunRoot "$RunRoot/library-ui" -Cases library_ui
 $mediaCases=@('m6_tf_spi','library_audio','library_media')
}
& "$PSScriptRoot/run_s4_validation.ps1" -RunRoot "$RunRoot/real-media" -Cases $mediaCases -TFCustom -Python $Python -SongPack $SongPack
@{Result='PASS';SongLibrary=[bool]$SongLibrary;Scope='M6 + builtin PCM/Manual/Auto/LISTEN + M3/M4/CDC + menu audio + board adapter + actual UART/SPI/SDRAM';PhysicalBoard='NOT_MEASURED';Timing='Separate routed acceptance required'} |
    ConvertTo-Json | Set-Content "$RunRoot/summary.json" -Encoding UTF8
Write-Output "PASS: M6 full automatic regression $RunRoot"
