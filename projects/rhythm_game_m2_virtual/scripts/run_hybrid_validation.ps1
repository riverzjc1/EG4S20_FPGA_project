param([string]$RunRoot=('E:/FPGA_Sim/hybrid_unit_'+(Get-Date -Format 'yyyyMMdd_HHmmss')),[switch]$Intro)
$ErrorActionPreference='Stop'
if(Test-Path $RunRoot){throw 'Fresh ASCII run directory required'}
if($RunRoot -match '[^\x00-\x7F]' -or $RunRoot.Contains(' ')){throw 'ASCII path required'}
$project=Split-Path $PSScriptRoot -Parent
New-Item -ItemType Directory $RunRoot | Out-Null
$files=@('src/hdl/m2v_local_animation.v','src/hdl/m2v_hybrid_sector_arbiter.v','src/sim/tb_m2v_hybrid_arbiter.sv','src/sim/tb_m2v_local_animation.sv','assets/songs/demo_song_01/hybrid_v02/local_animation.bin')
foreach($f in $files){Copy-Item (Join-Path $project $f) $RunRoot}
@($files | ForEach-Object {Join-Path $project $_}) | ForEach-Object {Get-FileHash $_} | Select-Object Path,Hash | Export-Csv "$RunRoot/sources-sha256.csv" -NoTypeInformation
Push-Location $RunRoot
try {
 foreach($loop in $(if($Intro){@(1)}else{@(1,0)})){
 if($Intro){Copy-Item (Join-Path $project 'assets/ui/m51_intro_v01/hybrid/local_animation.bin') "$RunRoot/local_animation.bin" -Force}
 $introFlag=if($Intro){1}else{0}
 @('onerror {quit -code 1 -force}','onbreak {quit -code 1 -force}','if {[file exists work]} {vdel -lib work -all}','vlib work',
 'vlog m2v_local_animation.v m2v_hybrid_sector_arbiter.v','vlog -sv tb_m2v_local_animation.sv',
 "vsim -t ps -gLOOP=$loop -gINTRO=$introFlag work.tb_m2v_local_animation",'run -all','quit -code 0 -force') | Set-Content "loop$loop.do" -Encoding ascii
 & E:/modeltech64_10.4/win64/vsim.exe -c -l "loop$loop.log" -do "loop$loop.do" | Out-Null
 $log=Get-Content "loop$loop.log" -Raw
 Select-String "loop$loop.log" -Pattern 'PASS:|\*\* Error|\*\* Fatal' | ForEach-Object {$_.Line}
 if($LASTEXITCODE -ne 0 -or $log -notmatch 'PASS: HYBRID local' -or $log -match '\*\* (Warning|Error|Fatal)'){throw 'Hybrid local regression failed'}
 }
 @('onerror {quit -code 1 -force}','onbreak {quit -code 1 -force}',
 'vlog -sv tb_m2v_hybrid_arbiter.sv','vsim -t ps work.tb_m2v_hybrid_arbiter','run -all','quit -code 0 -force') | Set-Content 'arbiter.do' -Encoding ascii
 & E:/modeltech64_10.4/win64/vsim.exe -c -l arbiter.log -do arbiter.do | Out-Null
 $log=Get-Content arbiter.log -Raw
 Select-String arbiter.log -Pattern 'PASS:|\*\* Error|\*\* Fatal' | ForEach-Object {$_.Line}
 if($LASTEXITCODE -ne 0 -or $log -notmatch 'PASS: HYBRID arbiter' -or $log -match '\*\* (Warning|Error|Fatal)'){throw 'Hybrid arbiter failed'}
 @{Result='PASS';Scope='asynchronous unit fixtures; not physical TF throughput'} | ConvertTo-Json | Set-Content summary.json
}finally{Pop-Location}
