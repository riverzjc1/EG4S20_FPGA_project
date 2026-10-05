param(
    [string]$Python='python',
    [string]$VenvRoot='E:/FPGA_Sim/m6_venv',
    [string]$TdRoot='E:/Anlogic/TD_6.2.1_Engineer_6.2.168.116',
    [string]$ModelSim='E:/modeltech64_10.4/win64/vsim.exe',
    [string]$OfficialHdl='E:/FPGA_Sim/hx4s20_official_2026/lab_ex5_i2s/src/user_source/hdl_source',
    [string]$SdramModel='E:/FPGA_Sim/vendor_reference/APUG011_v1_2/source_code/model/IS42s32200.v',
    [string]$SongPack='E:/AI_codex_workspace/AIGC/song03-07-fpga-playable-pack-v02.zip',
    [switch]$ConfigurePc,
    [switch]$RunPcTests
)
$ErrorActionPreference='Stop'
$tool=Join-Path (Split-Path $PSScriptRoot -Parent) 'tools/m6_chart'
$venvPython=Join-Path $VenvRoot 'Scripts/python.exe'
if($ConfigurePc){
    if($VenvRoot -match '[^\x00-\x7F]' -or $VenvRoot.Contains(' ')){throw 'Use an ASCII virtual environment path without spaces'}
    if(!(Test-Path -LiteralPath $venvPython)){
        & $Python -m venv $VenvRoot
        if($LASTEXITCODE -ne 0){throw 'Python virtual environment creation failed'}
    }
    & $venvPython -m pip install -r (Join-Path $tool 'requirements.txt')
    if($LASTEXITCODE -ne 0){throw 'PC dependency installation failed'}
}
$pcReady=$false
if(Test-Path -LiteralPath $venvPython){
    & $venvPython -c 'import mido, serial, PIL' 2>$null
    $pcReady=($LASTEXITCODE -eq 0)
}
$pcTests='NOT_RUN'
if($RunPcTests){
    if(!$pcReady){throw 'PC dependencies are missing; run with -ConfigurePc first'}
    & $venvPython -m unittest discover -s $tool -p 'test_*.py' -v
    if($LASTEXITCODE -ne 0){throw 'PC tests failed'}
    $pcTests='PASS'
}
[ordered]@{
    pc_ready=$pcReady
    pc_tests=$pcTests
    venv_python=$venvPython
    td_synthesis_present=(Test-Path -LiteralPath (Join-Path $TdRoot 'bin/td_commands_prompt.exe'))
    td_programmer_present=(Test-Path -LiteralPath (Join-Path $TdRoot 'bin/bw_commands_prompt.exe'))
    td_license_file_present=(Test-Path -LiteralPath (Join-Path $TdRoot 'license/Anlogic.lic'))
    td_license_validity='NOT_VERIFIED'
    modelsim_present=(Test-Path -LiteralPath $ModelSim)
    modelsim_license_validity='NOT_VERIFIED'
    official_hdl_present=(Test-Path -LiteralPath $OfficialHdl -PathType Container)
    sdram_model_present=(Test-Path -LiteralPath $SdramModel -PathType Leaf)
    song_pack_present=(Test-Path -LiteralPath $SongPack -PathType Leaf)
    rtl_simulation='NOT_RUN'
    synthesis_and_route='NOT_RUN'
    tf_flash_write='NOT_RUN'
} | ConvertTo-Json
