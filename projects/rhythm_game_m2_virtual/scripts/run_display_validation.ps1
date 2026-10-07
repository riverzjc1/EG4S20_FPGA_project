param([switch]$Visual,[switch]$Capture,[switch]$Song02Op,[string]$OpMediaPayload='',
      [string]$RunRoot=('E:/FPGA_Sim/display_assets_'+(Get-Date -Format yyyyMMdd_HHmmss)),
      [string]$Python='C:/Users/sanduo/AppData/Local/Programs/Python/Python312/python.exe',
      [string]$ModelSim='E:/modeltech64_10.4/win64/vsim.exe')
$ErrorActionPreference='Stop'
if($Capture -and !$Visual){throw 'Capture is supported by the Visual raster test'}
if(Test-Path $RunRoot){throw 'Fresh ASCII directory required'}
if($RunRoot -match '[^\x00-\x7F ]' -or $RunRoot.Contains(' ')){throw 'ASCII run path required'}
$project=Split-Path $PSScriptRoot -Parent
New-Item -ItemType Directory $RunRoot | Out-Null
& $Python (Join-Path $PSScriptRoot 'prepare_display_assets.py') --out "$RunRoot/assets"
if($LASTEXITCODE -ne 0){throw 'Asset compiler failed'}
Copy-Item "$RunRoot/assets/*" $RunRoot
if($Song02Op){
    if(!(Test-Path -LiteralPath $OpMediaPayload)){throw 'Song02Op requires native media payload'}
    & $Python (Join-Path $PSScriptRoot 'prepare_song02_op_fixture.py') --payload $OpMediaPayload --out $RunRoot
    if($LASTEXITCODE -ne 0){throw 'OP fixture failed'}
}
$sources=@((Join-Path (Split-Path $project -Parent) 'rhythm_game_mvp/src/hdl/rhythm_renderer.v'))
foreach($name in @('m2v_ui_compositor','m2v_music_visual','m2v_asset_compositor','m2v_music_assets')){$sources+=Join-Path $project "src/hdl/$name.v"}
$testTop=if($Song02Op){'tb_m2v_song02_op_display'}elseif($Visual){'tb_m2v_visual_display'}else{'tb_m2v_display_assets'}
$sources+=Join-Path $project "src/sim/$testTop.sv"
foreach($f in $sources){Copy-Item -LiteralPath $f $RunRoot}
$sources+=$PSCommandPath;$sources+=Join-Path $PSScriptRoot 'prepare_display_assets.py'
$sources | ForEach-Object {Get-FileHash -LiteralPath $_} | Select-Object Path,Hash | Export-Csv "$RunRoot/sources-sha256.csv" -NoTypeInformation
@('onerror {quit -code 1 -force}','onbreak {quit -code 1 -force}','vlib work',
  "vlog -sv rhythm_renderer.v m2v_ui_compositor.v m2v_music_visual.v m2v_asset_compositor.v m2v_music_assets.v $testTop.sv",
  "vsim -t ps work.$testTop $(if($Capture){'+CAPTURE'})",'run -all','quit -code 0 -force') | Set-Content "$RunRoot/run.do" -Encoding ASCII
Push-Location $RunRoot
try{
    & $ModelSim -c -l simulation.log -do run.do | Out-Null
    $code=$LASTEXITCODE;$log=Get-Content simulation.log -Raw
    Select-String simulation.log -Pattern 'PASS:|\*\* (Error|Fatal|Warning)' | ForEach-Object {$_.Line}
    if($code -ne 0 -or $log -notmatch 'PASS: (DISPLAY ASSETS|VISUAL DISPLAY|OP DISPLAY)' -or $log -match '\*\* (Error|Fatal|Warning)'){throw "Display validation failed: $RunRoot"}
}finally{Pop-Location}
