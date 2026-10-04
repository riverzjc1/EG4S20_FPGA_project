param([string]$RunRoot=('E:/FPGA_Sim/m51_song_'+(Get-Date -Format 'yyyyMMdd_HHmmss')))
$ErrorActionPreference='Stop'
& "$PSScriptRoot/run_m4_validation.ps1" -RunRoot $RunRoot -Cases dual,watch -Song2Formal 1
