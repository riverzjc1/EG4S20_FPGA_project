param([string]$RunDir='E:/FPGA_CAD/Piano25_system_v3/sim_run')
$ErrorActionPreference='Stop'
$sourceRoot=Split-Path -Parent $PSScriptRoot
New-Item -ItemType Directory -Path $RunDir -Force | Out-Null
Copy-Item -LiteralPath "$sourceRoot/src/hdl/piano25_scan.v" -Destination $RunDir
Copy-Item -LiteralPath "$sourceRoot/src/sim/tb_piano25_scan.sv" -Destination $RunDir
Push-Location $RunDir
try {
    & 'E:/modeltech64_10.4/win64/vlib.exe' work
    if ($LASTEXITCODE -ne 0) {throw 'vlib failed'}
    & 'E:/modeltech64_10.4/win64/vlog.exe' -sv piano25_scan.v tb_piano25_scan.sv
    if ($LASTEXITCODE -ne 0) {throw 'vlog failed'}
    & 'E:/modeltech64_10.4/win64/vsim.exe' -c -l scan_sim.log work.tb_piano25_scan -do 'onerror {quit -code 1}; run -all; quit -code 0'
    if ($LASTEXITCODE -ne 0) {throw 'vsim failed'}
    $log=Get-Content -LiteralPath scan_sim.log -Raw
    if ($log -notmatch 'PIANO25_SCAN_PASS' -or $log -match '\*\* (Fatal|Error):') {throw 'Test did not pass'}
    New-Item -ItemType Directory -Path "$sourceRoot/tests" -Force | Out-Null
    Copy-Item -LiteralPath scan_sim.log -Destination "$sourceRoot/tests/scan_sim.log"
} finally {Pop-Location}
