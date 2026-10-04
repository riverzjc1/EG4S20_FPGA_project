param([string]$RunRoot=('E:/FPGA_Sim/hybrid_spi_rate_'+(Get-Date -Format 'yyyyMMdd_HHmmss')),[switch]$Core,[ValidateRange(0,1400)][int]$TokenDelay=160)
$ErrorActionPreference='Stop'
if(Test-Path $RunRoot){throw 'Fresh run path required'}
if($RunRoot -match '[^\x00-\x7F]' -or $RunRoot.Contains(' ')){throw 'ASCII path required'}
$project=Split-Path $PSScriptRoot -Parent
New-Item -ItemType Directory "$RunRoot/sim" | Out-Null
Copy-Item (Join-Path $project 'assets') $RunRoot -Recurse
$inputs=@($PSCommandPath)
foreach($f in @('src/hdl/m2v_local_animation.v','src/hdl/m2v_hybrid_sector_arbiter.v','src/hdl/m2v_demo_audio.v','src/sim/m2v_sd_card_model.sv','src/sim/tb_m2v_hybrid_spi_rate.sv')){
 $src=Join-Path $project $f;Copy-Item $src "$RunRoot/sim";$inputs+=$src
}
$h='E:/FPGA_Sim/hx4s20_official_2026/lab_ex5_i2s/src/user_source/hdl_source/SD'
foreach($name in @('spi_master.v','sd_card_cmd.v','sd_card_sec_read_write.v','sd_card_top.v')){$inputs+=Join-Path $h $name}
$inputs | ForEach-Object {Get-FileHash $_} | Select-Object Path,Hash | Export-Csv "$RunRoot/sources-sha256.csv" -NoTypeInformation
@('onerror {quit -code 1 -force}','onbreak {quit -code 1 -force}','vlib work',
"vlog +incdir+$h $h/spi_master.v $h/sd_card_cmd.v $h/sd_card_sec_read_write.v $h/sd_card_top.v",
'vlog m2v_demo_audio.v m2v_local_animation.v m2v_hybrid_sector_arbiter.v',
'vlog -sv m2v_sd_card_model.sv tb_m2v_hybrid_spi_rate.sv',
"vsim -t ps -gCORE_PROFILE=$([int][bool]$Core) -gTOKEN_DELAY=$TokenDelay work.tb_m2v_hybrid_spi_rate",'run -all','quit -code 0 -force') | Set-Content "$RunRoot/sim/run.do" -Encoding ascii
Push-Location "$RunRoot/sim"
try {
 & E:/modeltech64_10.4/win64/vsim.exe -c -l simulation.log -do run.do | Out-Null
 $log=Get-Content simulation.log -Raw
 Select-String simulation.log -Pattern 'PASS:|INFO:|\*\* Error|\*\* Fatal' | ForEach-Object {$_.Line}
 if($LASTEXITCODE -ne 0 -or $log -notmatch 'PASS: HYBRID pin-level stress' -or $log -match '\*\* (Warning|Error|Fatal)'){throw 'Pin-level stress failed'}
 @{Result='PASS';Scope='Real SD RTL, modeled card; not physical FPGA SPI throughput'} | ConvertTo-Json | Set-Content ../summary.json
}finally{Pop-Location}
