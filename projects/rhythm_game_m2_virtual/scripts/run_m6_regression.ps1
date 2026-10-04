param(
    [string]$RunRoot=('E:/FPGA_Sim/m6_regression_'+(Get-Date -Format 'yyyyMMdd_HHmmss')),
    [string]$Python='E:/FPGA_Sim/m6_venv/Scripts/python.exe'
)
$ErrorActionPreference='Stop'
if(Test-Path -LiteralPath $RunRoot){throw 'Fresh ASCII run directory required'}
if($RunRoot -match '[^\x00-\x7F]' -or $RunRoot.Contains(' ')){throw 'ASCII path without spaces required'}
New-Item -ItemType Directory -Path $RunRoot | Out-Null
& "$PSScriptRoot/run_m6_validation.ps1" -RunRoot "$RunRoot/upload-game" -Python $Python
& "$PSScriptRoot/run_m4_validation.ps1" -RunRoot "$RunRoot/builtin-pcm" -Cases dual,watch -Song2Formal 1 -CustomEnable 1
& "$PSScriptRoot/run_m51_validation.ps1" -RunRoot "$RunRoot/manual-boundaries" -Cases formal,capacity
& "$PSScriptRoot/run_m4_validation.ps1" -RunRoot "$RunRoot/m3-m4-cdc" -Cases player,music_ui,snapshot
& "$PSScriptRoot/run_m52_validation.ps1" -RunRoot "$RunRoot/menu-audio"
& "$PSScriptRoot/run_theme_board_adapter.ps1" -RunRoot "$RunRoot/board-adapter"
& "$PSScriptRoot/run_s4_validation.ps1" -RunRoot "$RunRoot/real-media" -Cases m6_tf_spi,m6_media -TFCustom -Python $Python
@{Result='PASS';Scope='M6 + builtin PCM/Manual/Auto/LISTEN + M3/M4/CDC + menu audio + board adapter + actual UART/SPI/SDRAM';PhysicalBoard='NOT_MEASURED';Timing='Separate routed acceptance required'} |
    ConvertTo-Json | Set-Content "$RunRoot/summary.json" -Encoding UTF8
Write-Output "PASS: M6 full automatic regression $RunRoot"
