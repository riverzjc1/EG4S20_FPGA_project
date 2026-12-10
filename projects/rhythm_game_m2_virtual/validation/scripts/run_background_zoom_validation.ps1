param(
    [Parameter(Mandatory=$true)][string]$BuildRoot,
    [string]$RunRoot=('E:/FPGA_Sim/background_zoom_check_'+(Get-Date -Format yyyyMMdd_HHmmss)),
    [string]$ModelSim='vsim',
    [Parameter(Mandatory=$true)][string]$TdRoot,
    [string]$SdramModel=(Join-Path $PSScriptRoot '../models/IS42s32200.v'),
    [ValidateSet('bmp_quality','board_pause','settings_background','menu_scene','result_settings','settings_display','background_zoom','piano_score_quad','piano_page_fade','piano_page_control','piano_paged_library','piano_long_auto','piano_pages_media')]
    [string[]]$Cases=@('bmp_quality','board_pause','settings_background','menu_scene','result_settings','settings_display','background_zoom')
)
# Replay the exact frozen inputs from run_board_smoke, including generated
# fonts and candidate parameters. Do not construct a second source manifest.
$ErrorActionPreference='Stop'
if($RunRoot -match '[^\x00-\x7F]' -or $RunRoot.Contains(' ')){throw 'ASCII run path without spaces required'}
if(Test-Path -LiteralPath $RunRoot){throw 'Fresh run directory required'}
if(!(Test-Path -LiteralPath "$BuildRoot/td_project/check.do")){throw 'Frozen project snapshot required'}
$TdRoot=(Resolve-Path -LiteralPath $TdRoot).Path.Replace('\','/')
if($TdRoot -match '[^\x00-\x7F]' -or $TdRoot.Contains(' ')){throw 'ASCII TD path without spaces required'}
if(!(Test-Path -LiteralPath "$TdRoot/sim_release/eg4/eg_phy_glbl.v")){throw 'TD EG4 simulation library missing'}
$SdramModel=(Resolve-Path -LiteralPath $SdramModel).Path.Replace('\','/')
$project=Split-Path $PSScriptRoot -Parent
New-Item -ItemType Directory -Path "$RunRoot/td_project" -Force | Out-Null
Copy-Item -LiteralPath "$BuildRoot/user_source" -Destination $RunRoot -Recurse
Get-ChildItem -LiteralPath "$BuildRoot/td_project" -File | Where-Object {$_.Extension -in @('.hex','.vh')} |
    Copy-Item -Destination "$RunRoot/td_project"
$compile=@(Get-Content -LiteralPath "$BuildRoot/td_project/check.do" |
    Where-Object {$_ -notmatch '^vsim |^echo |^quit '} |
    ForEach-Object {$_.Replace('E:/Anlogic/TD_6.2.1_Engineer_6.2.168.116',$TdRoot)})
$compile+="vlog `"$SdramModel`""
foreach($case in $Cases){
    $name="tb_m2v_$case"
    Copy-Item -LiteralPath "$project/src/sim/$name.sv" -Destination "$RunRoot/td_project"
    $compile+="vlog -sv $name.sv"
}
$compile+='quit -code 0 -force'
$compile | Set-Content -LiteralPath "$RunRoot/td_project/compile.do" -Encoding ascii
$hashes=@(Get-ChildItem -LiteralPath $RunRoot -Recurse -File | Get-FileHash | Select-Object Path,Hash)
$hashes | Export-Csv -LiteralPath "$RunRoot/inputs-sha256.csv" -NoTypeInformation
$results=[ordered]@{BuildRoot=$BuildRoot;Cases=@{};Transport='Accelerated sectors; actual SDRAM controller/model';Board='Not measured'}
Push-Location "$RunRoot/td_project"
try{
    & $ModelSim -c -l compile.log -do compile.do | Out-Null
    if($LASTEXITCODE -ne 0 -or (Get-Content compile.log -Raw) -match '\*\* (Error|Fatal)'){throw 'Zoom compile failed'}
    foreach($case in $Cases){
        $name="tb_m2v_$case"
        $acc=if($case -in @('background_zoom','piano_score_quad','piano_pages_media')){''}else{'-voptargs=+acc'}
        @('onerror {quit -code 1 -force}','onbreak {quit -code 1 -force}',
            "vsim -t ps $acc work.$name work.glbl",'run -all','quit -code 0 -force') |
            Set-Content -LiteralPath "$name.do" -Encoding ascii
        & $ModelSim -c -l "$name.log" -do "$name.do" | Out-Null
        $log=Get-Content -LiteralPath "$name.log" -Raw
        if($LASTEXITCODE -ne 0 -or $log -match '\*\* (Error|Fatal)|ERROR:|violation' -or $log -notmatch 'PASS:'){
            Get-Content -LiteralPath "$name.log" -Tail 20;throw "Zoom check failed: $case"
        }
        $results.Cases[$case]='PASS'
        Select-String -LiteralPath "$name.log" -Pattern 'PASS:' | ForEach-Object {$_.Line}
    }
}finally{Pop-Location}
$results | ConvertTo-Json -Depth 4 | Set-Content -LiteralPath "$RunRoot/summary.json" -Encoding utf8
