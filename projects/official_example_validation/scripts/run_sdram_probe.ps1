param(
    [string]$RunRoot = ('E:\FPGA_Sim\sdram_probe_' + (Get-Date -Format 'yyyyMMdd_HHmmss')),
    [string]$ModelSim = 'E:\modeltech64_10.4\win64\vsim.exe',
    [string]$OfficialHdl = 'E:\FPGA_Sim\hx4s20_official_2026\lab_ex5_i2s\src\user_source\hdl_source',
    [string]$ReferenceModel = 'E:\FPGA_Sim\vendor_reference\APUG011_v1_2\source_code\model\IS42s32200.v',
    [ValidateRange(0.1,7.9)][double]$PhaseNs = 4.0,
    [switch]$FixRefreshMacro,
    [switch]$Trace,
    [switch]$InjectBadExpected
)
$ErrorActionPreference = 'Stop'
$RunRoot = [IO.Path]::GetFullPath($RunRoot)
if ($RunRoot -match '[^\x00-\x7F]' -or $RunRoot.Contains(' ')) { throw 'Use an ASCII run path without spaces.' }
if (Test-Path -LiteralPath $RunRoot) { throw 'Run directory exists; choose a new directory.' }
foreach ($path in @($ModelSim,$OfficialHdl,$ReferenceModel)) {
    if (!(Test-Path -LiteralPath $path)) { throw "Dependency missing: $path" }
}
$sim = Join-Path $RunRoot 'td_project'
$inc = Join-Path $RunRoot 'user_source\hdl_source\include'
New-Item -ItemType Directory -Path $sim,$inc | Out-Null
$sources = @()
foreach ($file in @('global_def.v','sdr_init_ref.enc.v','sdr_wrrd.enc.v','sdr_as_ram.enc.v')) {
    $source = Join-Path $OfficialHdl ('include\' + $file)
    Copy-Item -LiteralPath $source -Destination $inc
    $sources += Get-FileHash -LiteralPath $source -Algorithm SHA256
}
$sources += Get-FileHash -LiteralPath $ReferenceModel -Algorithm SHA256
$sourceSim = Join-Path (Split-Path $PSScriptRoot -Parent) 'src\sim'
if ($FixRefreshMacro) {
    $overlay = Join-Path (Split-Path $PSScriptRoot -Parent) 'src\hdl\sdram\global_def.v'
    Copy-Item -LiteralPath $overlay -Destination (Join-Path $inc 'global_def.v')
    $sources += Get-FileHash -LiteralPath $overlay -Algorithm SHA256
}
@{ PhaseNs=$PhaseNs; FixRefreshMacro=[bool]$FixRefreshMacro; InjectBadExpected=[bool]$InjectBadExpected; RunRoot=$RunRoot } | ConvertTo-Json | Set-Content -LiteralPath (Join-Path $RunRoot 'configuration.json') -Encoding utf8
foreach ($file in @('tb_official_sdram_probe.sv','run_official_sdram_probe.do')) {
    Copy-Item -LiteralPath (Join-Path $sourceSim $file) -Destination $sim
    $sources += Get-FileHash -LiteralPath (Join-Path $sourceSim $file) -Algorithm SHA256
}
$sources | Select-Object Path,Hash | Export-Csv -LiteralPath (Join-Path $RunRoot 'sources-sha256.csv') -NoTypeInformation
$oldModel = $env:SDRAM_REFERENCE_MODEL
$oldPhase = $env:SDRAM_PHASE_NS
$oldArgs = $env:SDRAM_PROBE_ARGS
$env:SDRAM_REFERENCE_MODEL = $ReferenceModel.Replace('\','/')
$env:SDRAM_PHASE_NS = $PhaseNs.ToString([Globalization.CultureInfo]::InvariantCulture)
$env:SDRAM_PROBE_ARGS = (@(if ($Trace) {'+trace'}; if ($InjectBadExpected) {'+inject_bad_expected'}) -join ' ')
Push-Location $sim
try {
    & $ModelSim -c -l sdram-probe.log -do run_official_sdram_probe.do | Out-Null
    $exitCode = $LASTEXITCODE
    $log = Get-Content -LiteralPath 'sdram-probe.log' -Raw
    Select-String -LiteralPath 'sdram-probe.log' -Pattern 'PASS:|INFO:|Error|ERROR|Fatal|Warning|violation|mismatch' | ForEach-Object { $_.Line }
    $unexpectedWarnings = @($log -split "`r?`n" | Where-Object { $_ -match '\*\* Warning:' -and $_ -notmatch '\((vlog|vopt)-2121\)' })
    if ($exitCode -ne 0 -or $log -notmatch 'PASS: official SDRAM controller/reference model' -or $log -match '\*\* (Error|Fatal)|ERROR:|FAIL:|violation' -or $unexpectedWarnings.Count -gt 0) {
        throw "SDRAM probe failed or model reported a violation; see $sim\sdram-probe.log"
    }
    Write-Output "All SDRAM checks passed; log: $sim\sdram-probe.log"
} finally {
    Pop-Location
    $env:SDRAM_REFERENCE_MODEL = $oldModel
    $env:SDRAM_PHASE_NS = $oldPhase
    $env:SDRAM_PROBE_ARGS = $oldArgs
}
