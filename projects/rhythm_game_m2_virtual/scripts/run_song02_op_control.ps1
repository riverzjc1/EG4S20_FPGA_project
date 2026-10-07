param([string]$RunRoot=('E:/FPGA_Sim/song02_op_control_'+(Get-Date -Format yyyyMMdd_HHmmss)),
      [string]$ModelSim='E:/modeltech64_10.4/win64/vsim.exe')
$ErrorActionPreference='Stop'
if((Test-Path -LiteralPath $RunRoot) -or $RunRoot -match '[^\x00-\x7F]' -or $RunRoot.Contains(' ')){throw 'Fresh ASCII run directory required'}
$project=Split-Path $PSScriptRoot -Parent
New-Item -ItemType Directory -Path $RunRoot | Out-Null
$sources=@('src/hdl/m2v_visual_events.v','src/hdl/m2v_animation_loader.v','src/sim/tb_m2v_song02_op.sv','assets/display_compiled/song02_op_events.hex') |
    ForEach-Object {Join-Path $project $_}
foreach($source in $sources){Copy-Item -LiteralPath $source -Destination $RunRoot}
$sources | ForEach-Object {Get-FileHash -LiteralPath $_} | Select-Object Path,Hash | Export-Csv "$RunRoot/sources-sha256.csv" -NoTypeInformation
@('onerror {quit -code 1 -force}','onbreak {quit -code 1 -force}','vlib work',
  'vlog -sv m2v_visual_events.v m2v_animation_loader.v tb_m2v_song02_op.sv',
  'vsim -t ps work.tb_m2v_song02_op','run -all','quit -code 0 -force') | Set-Content "$RunRoot/run.do" -Encoding ASCII
Push-Location $RunRoot
try{
    & $ModelSim -c -l simulation.log -do run.do | Out-Null
    $code=$LASTEXITCODE;$log=Get-Content simulation.log -Raw
    Select-String simulation.log -Pattern 'PASS:|\*\* (Error|Fatal|Warning)' | ForEach-Object {$_.Line}
    if($code -ne 0 -or $log -notmatch 'PASS: SONG02 OP all48' -or $log -match '\*\* (Error|Fatal|Warning)'){throw 'OP control regression failed'}
}finally{Pop-Location}
