param(
    [string]$RunRoot = ('E:\FPGA_Sim\sdram_matrix_' + (Get-Date -Format 'yyyyMMdd_HHmmss'))
)
$ErrorActionPreference = 'Stop'
$RunRoot = [IO.Path]::GetFullPath($RunRoot)
if ($RunRoot -match '[^\x00-\x7F]' -or $RunRoot.Contains(' ')) { throw 'Use an ASCII run path without spaces.' }
if (Test-Path -LiteralPath $RunRoot) { throw 'Run directory exists; choose a new directory.' }
New-Item -ItemType Directory -Path $RunRoot | Out-Null
$cases = @(
    @{Name='original_180'; Phase=4; Fix=$false; Inject=$false; Failure='read mismatch address=00000003 beat=3 got=zzzzzzzz'},
    @{Name='phase_only_270'; Phase=6; Fix=$false; Inject=$false; Failure='no automatic refresh'},
    @{Name='macro_only_180'; Phase=4; Fix=$true; Inject=$false; Failure='read mismatch address=00000003 beat=3 got=zzzzzzzz'},
    @{Name='candidate_270'; Phase=6; Fix=$true; Inject=$false; Failure=$null},
    @{Name='checker_negative'; Phase=6; Fix=$true; Inject=$true; Failure='read mismatch address=00000000 beat=0'}
)
$results = @()
foreach ($case in $cases) {
    $target = Join-Path $RunRoot $case.Name
    $failed = $false
    try {
        $null = & (Join-Path $PSScriptRoot 'run_sdram_probe.ps1') -RunRoot $target -PhaseNs $case.Phase -FixRefreshMacro:$case.Fix -InjectBadExpected:$case.Inject -Trace:($case.Name -eq 'original_180')
    } catch {
        $failed = $true
        $failureMessage = $_.Exception.Message
    }
    $logPath = Join-Path $target 'td_project\sdram-probe.log'
    if (!(Test-Path -LiteralPath $logPath)) { throw "No simulation log for $($case.Name): $failureMessage" }
    $log = Get-Content -LiteralPath $logPath -Raw
    if ($case.Failure) {
        if (!$failed -or !$log.Contains($case.Failure)) { throw "Expected failure not reproduced: $($case.Name). See $logPath" }
        $status = 'EXPECTED_FAILURE'
    } else {
        if ($failed) { throw $failureMessage }
        $status = 'PASS'
    }
    $results += [pscustomobject]@{Case=$case.Name; Status=$status; PhaseNs=$case.Phase; FixRefreshMacro=$case.Fix; Reason=$case.Failure; Log=$logPath}
    Write-Output "$($case.Name): $status"
    $results | ConvertTo-Json -Depth 4 | Set-Content -LiteralPath (Join-Path $RunRoot 'summary.json') -Encoding utf8
}
Write-Output "Diagnostic matrix complete. Only candidate_270 passed the full functional suite; hardware STA remains open. Evidence: $RunRoot"
