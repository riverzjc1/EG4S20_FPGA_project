param(
    [string]$RunRoot = ('E:\FPGA_Sim\sdram_framebuffer_suite_' + (Get-Date -Format 'yyyyMMdd_HHmmss'))
)
$ErrorActionPreference='Stop'
$RunRoot=[IO.Path]::GetFullPath($RunRoot)
if ($RunRoot -match '[^\x00-\x7F]' -or $RunRoot.Contains(' ')) {throw 'Use an ASCII run path without spaces.'}
if (Test-Path -LiteralPath $RunRoot) {throw 'Run directory exists; choose a new directory.'}
New-Item -ItemType Directory -Path $RunRoot | Out-Null
$cases=@(
    @{Name='bounded_stall'; Over=$false; Auto=$false; Failure=$null},
    @{Name='controller_auto_refresh'; Over=$false; Auto=$true; Failure='REFRESH_GAP: consecutive refreshes violate model tRC=70 ns'},
    @{Name='overstall_negative'; Over=$true; Auto=$false; Failure='EXPECTED_UNDERFLOW: 200 us service stall reached pixel FIFO'}
)
$results=@()
foreach($case in $cases) {
    $target=Join-Path $RunRoot $case.Name
    $failed=$false
    try {
        $null=& (Join-Path $PSScriptRoot 'run_sdram_framebuffer.ps1') -RunRoot $target -Overstall:$case.Over -ControllerAutoRefresh:$case.Auto
    } catch { $failed=$true; $failureMessage=$_.Exception.Message }
    $logPath=Join-Path $target 'td_project\framebuffer.log'
    if (!(Test-Path -LiteralPath $logPath)) {throw "No log for $($case.Name): $failureMessage"}
    $log=Get-Content -LiteralPath $logPath -Raw
    if ($case.Failure) {
        if (!$failed -or !$log.Contains($case.Failure)) {throw "Expected failure not reproduced: $($case.Name), see $logPath"}
        $status='EXPECTED_FAILURE'
    } else {
        if ($failed) {throw $failureMessage}
        $status='PASS'
    }
    $results += [pscustomobject]@{Case=$case.Name; Status=$status; Reason=$case.Failure; Log=$logPath}
    $results | ConvertTo-Json -Depth 3 | Set-Content -LiteralPath (Join-Path $RunRoot 'summary.json') -Encoding utf8
    Write-Output "$($case.Name): $status"
}
Write-Output "S2 functional/negative suite complete. Production timing remains open. Evidence: $RunRoot"
