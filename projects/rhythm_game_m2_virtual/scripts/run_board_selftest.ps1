param(
    [string]$RunRoot = ('E:\FPGA_Sim\board_selftest_' + (Get-Date -Format 'yyyyMMdd_HHmmss')),
    [string]$ModelSim = 'E:\modeltech64_10.4\win64\vsim.exe',
    [string]$TdRoot = 'E:\Anlogic\TD_6.2.1_Engineer_6.2.168.116'
)
$ErrorActionPreference = 'Stop'
$run = [IO.Path]::GetFullPath($RunRoot)
if ($run -match '[^\x00-\x7F]' -or $run.Contains(' ')) { throw 'Use a new ASCII path without spaces' }
if (Test-Path -LiteralPath $run) { throw 'Run directory already exists' }
$project = Split-Path $PSScriptRoot -Parent
$src = Join-Path $project 'src/board'
$simSrc = Join-Path $project 'src/sim/tb_m2v_board_selftest.sv'
$work = Join-Path $run 'td_project'
New-Item -ItemType Directory -Path $run,$work | Out-Null
foreach ($name in @('m2v_board_selftest_top.v','hx4s20c_selftest.adc','hx4s20c_selftest.sdc')) {
    Copy-Item -LiteralPath (Join-Path $src $name) -Destination $work
}
Copy-Item -LiteralPath $simSrc -Destination $work
$inputs = @(
    (Join-Path $src 'm2v_board_selftest_top.v'),
    (Join-Path $src 'hx4s20c_selftest.adc'),
    (Join-Path $src 'hx4s20c_selftest.sdc'),
    $simSrc,
    $PSCommandPath
)
$inputs | ForEach-Object { Get-FileHash -LiteralPath $_ -Algorithm SHA256 } |
    Select-Object Path,Hash | Export-Csv -LiteralPath (Join-Path $run 'sources-sha256.csv') -NoTypeInformation
@'
onerror {quit -code 1 -force}
onbreak {quit -code 1 -force}
vlib work
vlog m2v_board_selftest_top.v
vlog -sv tb_m2v_board_selftest.sv
vsim work.tb_m2v_board_selftest
run -all
quit -code 0 -force
'@ | Set-Content -LiteralPath (Join-Path $work 'check.do') -Encoding ascii
@'
<?xml version="1.0" encoding="UTF-8"?>
<Project Version="3" Minor="2" RunTime="2026-09-23T00:00:00">
    <Project_Created_Time></Project_Created_Time>
    <TD_Version>6.2.168116</TD_Version>
    <Name>board_selftest</Name>
    <HardWare><Family>EG4</Family><Device>EG4S20BG256</Device><Speed></Speed></HardWare>
    <Source_Files><Verilog><File Path="m2v_board_selftest_top.v"><FileInfo>
        <Attr Name="UsedInSyn" Val="true"/><Attr Name="UsedInP&R" Val="true"/>
        <Attr Name="BelongTo" Val="design_1"/><Attr Name="CompileOrder" Val="1"/>
    </FileInfo></File></Verilog></Source_Files>
    <FileSets><FileSet Name="design_1" Type="DesignFiles"></FileSet></FileSets>
    <TOP_MODULE><LABEL>m2v_board_selftest_top</LABEL><MODULE>m2v_board_selftest_top</MODULE><CREATEINDEX>user</CREATEINDEX></TOP_MODULE>
    <Property></Property><Device_Settings></Device_Settings><Configurations></Configurations>
</Project>
'@ | Set-Content -LiteralPath (Join-Path $work 'board_selftest.prj') -Encoding utf8
@'
import_device eagle_s20.db -package EG4S20BG256
open_project board_selftest.prj
elaborate -top m2v_board_selftest_top
read_adc hx4s20c_selftest.adc
read_sdc hx4s20c_selftest.sdc
optimize_rtl
optimize_gate -packarea gate.area
legalize_phy_inst
place
route
update_timing -mode final
report_area -io_info -file routed.area
report_timing_status -file routed.ts
report_timing_summary -file routed.timing
flow_status -file flow.status
export_db routed.db
puts "SELFTEST_ROUTE_COMPLETE"
'@ | Set-Content -LiteralPath (Join-Path $work 'route.tcl') -Encoding ascii
@'
import_device eagle_s20.db -package EG4S20BG256
open_project board_selftest.prj -noanalyze
import_db routed.db
bitgen -bit board_selftest_TIMING_PASS.bit
puts "SELFTEST_BITGEN_COMPLETE"
'@ | Set-Content -LiteralPath (Join-Path $work 'bitgen.tcl') -Encoding ascii
Push-Location $work
try {
    & $ModelSim -c -l simulation.log -do check.do *> simulation-console.log
    $log = Get-Content -LiteralPath 'simulation.log' -Raw
    if ($LASTEXITCODE -ne 0 -or $log -notmatch 'PASS: board selftest six digits and wraparound' -or $log -match '\*\* (Error|Fatal)') {
        throw "Selftest simulation failed: $work\simulation.log"
    }
    & (Join-Path $TdRoot 'bin/td_commands_prompt.exe') route.tcl *> route-console.log
    if (!(Test-Path -LiteralPath 'routed.timing')) { throw "TD route failed: $work\route-console.log" }
    $timing = Get-Content -LiteralPath 'routed.timing' -Raw
    $setup = [regex]::Match($timing,'SWNS:\s*([+-]?\d+\.\d+)ns')
    $hold = [regex]::Match($timing,'HWNS:\s*([+-]?\d+\.\d+)ns')
    if ($timing -notmatch 'Confidence\s*:\s*Routed' -or !$setup.Success -or !$hold.Success) {
        throw "Routed timing summary missing: $work\routed.timing"
    }
    $setupNs = [double]::Parse($setup.Groups[1].Value,[Globalization.CultureInfo]::InvariantCulture)
    $holdNs = [double]::Parse($hold.Groups[1].Value,[Globalization.CultureInfo]::InvariantCulture)
    if ($setupNs -lt 0 -or $holdNs -lt 0) { throw "Selftest timing failed: SWNS=$setupNs HWNS=$holdNs" }
    & (Join-Path $TdRoot 'bin/td_commands_prompt.exe') bitgen.tcl *> bitgen-console.log
    $bit = Join-Path $work 'board_selftest_TIMING_PASS.bit'
    if (!(Test-Path -LiteralPath $bit)) { throw "Bitstream missing: $work\bitgen-console.log" }
    $result = [ordered]@{
        purpose = 'HX4S20C first-download seven-segment selftest, no SDRAM/TF/HDMI'
        simulation = 'PASS'
        routedSetupWnsNs = $setupNs
        routedHoldWnsNs = $holdNs
        bitstream = $bit
        bitstreamSha256 = (Get-FileHash -LiteralPath $bit -Algorithm SHA256).Hash
    }
    $result | ConvertTo-Json | Set-Content -LiteralPath (Join-Path $run 'result.json') -Encoding utf8
    Write-Output "PASS: board selftest bitstream $bit"
    Write-Output "Routed SWNS=$setupNs ns HWNS=$holdNs ns SHA256=$($result.bitstreamSha256)"
} finally {
    Pop-Location
}
