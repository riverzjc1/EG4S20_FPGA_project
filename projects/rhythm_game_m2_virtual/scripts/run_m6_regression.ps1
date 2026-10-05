param(
    [string]$RunRoot=('E:/FPGA_Sim/m6_regression_'+(Get-Date -Format 'yyyyMMdd_HHmmss')),
    [string]$Python='E:/FPGA_Sim/m6_venv/Scripts/python.exe',
    [string]$SongPack='E:/AI_codex_workspace/AIGC/song03-07-fpga-playable-pack-v02.zip',
    [string]$ModelSim='E:/modeltech64_10.4/win64/vsim.exe',
    [string]$TdRoot='E:/Anlogic/TD_6.2.1_Engineer_6.2.168.116',
    [string]$OfficialHdl='E:/FPGA_Sim/hx4s20_official_2026/lab_ex5_i2s/src/user_source/hdl_source',
    [string]$SdramModel='E:/FPGA_Sim/vendor_reference/APUG011_v1_2/source_code/model/IS42s32200.v',
    [switch]$SongLibrary,[switch]$VisualEvents
)
$ErrorActionPreference='Stop'
if(Test-Path -LiteralPath $RunRoot){throw 'Fresh ASCII run directory required'}
if($RunRoot -match '[^\x00-\x7F]' -or $RunRoot.Contains(' ')){throw 'ASCII path without spaces required'}
New-Item -ItemType Directory -Path $RunRoot | Out-Null
if($VisualEvents){$SongLibrary=$true}
$uploadCases=@('protocol','uart','game','tf')
if($SongLibrary){$uploadCases+='library'}
if($VisualEvents){$uploadCases+='visual'}
& "$PSScriptRoot/run_m6_validation.ps1" -RunRoot "$RunRoot/upload-game" -Python $Python -SongPack $SongPack -Cases $uploadCases -ModelSim $ModelSim -TdRoot $TdRoot -OfficialHdl $OfficialHdl
if($VisualEvents){ & "$PSScriptRoot/run_shared_preview_validation.ps1" -RunRoot "$RunRoot/shared-preview" -ModelSim $ModelSim }
& "$PSScriptRoot/run_m4_validation.ps1" -RunRoot "$RunRoot/builtin-pcm" -Cases dual,watch -Song2Formal 1 -CustomEnable 1 -ModelSim $ModelSim
& "$PSScriptRoot/run_m51_validation.ps1" -RunRoot "$RunRoot/manual-boundaries" -Cases formal,capacity -ModelSim $ModelSim
& "$PSScriptRoot/run_m4_validation.ps1" -RunRoot "$RunRoot/m3-m4-cdc" -Cases player,music_ui,snapshot -ModelSim $ModelSim
& "$PSScriptRoot/run_m52_validation.ps1" -RunRoot "$RunRoot/menu-audio" -ModelSim $ModelSim
& "$PSScriptRoot/run_theme_board_adapter.ps1" -RunRoot "$RunRoot/board-adapter" -ModelSim $ModelSim
$mediaCases=@('m6_tf_spi','m6_media')
if($SongLibrary){
 & "$PSScriptRoot/run_m51_validation.ps1" -RunRoot "$RunRoot/library-ui" -Cases library_ui -ModelSim $ModelSim
 $mediaCases=@('m6_tf_spi','library_audio','library_media')
}
if($VisualEvents){
 & "$PSScriptRoot/run_visual_event_validation.ps1" -RunRoot "$RunRoot/visual-loader" -Python $Python -ModelSim $ModelSim -TdRoot $TdRoot -OfficialHdl $OfficialHdl
 & "$PSScriptRoot/run_display_validation.ps1" -RunRoot "$RunRoot/frozen-display" -ModelSim $ModelSim -Python $Python
 & "$PSScriptRoot/run_display_validation.ps1" -Visual -RunRoot "$RunRoot/visual-display" -ModelSim $ModelSim -Python $Python
 $mediaCases+='visual_media'
}
& "$PSScriptRoot/run_s4_validation.ps1" -RunRoot "$RunRoot/real-media" -Cases $mediaCases -TFCustom -Python $Python -SongPack $SongPack -ModelSim $ModelSim -OfficialHdl $OfficialHdl -EgLibrary (Join-Path $TdRoot 'sim_release/eg4') -SdramModel $SdramModel
@{Result='PASS';VisualEvents=[bool]$VisualEvents;SongLibrary=[bool]$SongLibrary;Scope='M6 + builtin PCM/Manual/Auto/LISTEN + M3/M4/CDC + menu audio + board adapter + actual UART/SPI/SDRAM';PhysicalBoard='NOT_MEASURED';Timing='Separate routed acceptance required'} |
    ConvertTo-Json | Set-Content "$RunRoot/summary.json" -Encoding UTF8
Write-Output "PASS: M6 full automatic regression $RunRoot"
