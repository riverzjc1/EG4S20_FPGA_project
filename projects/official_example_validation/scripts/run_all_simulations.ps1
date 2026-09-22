param(
    [ValidateSet('All','Sdram','Media','Framebuffer','Game','System')][string]$Suite = 'All',
    [string]$RunRoot = ('E:\FPGA_Sim\regression_' + (Get-Date -Format 'yyyyMMdd_HHmmss'))
)
$ErrorActionPreference = 'Stop'
$RunRoot = [IO.Path]::GetFullPath($RunRoot)
if ($RunRoot -match '[^\x00-\x7F]' -or $RunRoot.Contains(' ')) { throw 'Use an ASCII run path without spaces.' }
if (Test-Path -LiteralPath $RunRoot) { throw 'Run directory exists; choose a new directory.' }
New-Item -ItemType Directory -Path $RunRoot | Out-Null
$summary = [ordered]@{MediaLayeredTests='NOT_RUN'; SdramCandidateFunctional='NOT_RUN'; FramebufferFunctional='NOT_RUN'; GameFunctional='NOT_RUN'; SystemFunctional='NOT_RUN'; ProductionSdram='KNOWN_FAILURES'; HardwareTiming='OPEN'; RunRoot=$RunRoot}
$projects = Split-Path (Split-Path $PSScriptRoot -Parent) -Parent
if ($Suite -in @('All','Sdram')) {
    & (Join-Path $PSScriptRoot 'prepare_sdram_model.ps1')
    & (Join-Path $PSScriptRoot 'run_sdram_matrix.ps1') -RunRoot (Join-Path $RunRoot 'sdram')
    $summary.SdramCandidateFunctional = 'PASS'
}
if ($Suite -in @('All','Media')) {
    & (Join-Path $projects 'rhythm_game_m2_virtual\scripts\run_media_validation.ps1') -RunRoot (Join-Path $RunRoot 'media')
    $summary.MediaLayeredTests = 'PASS'
}
if ($Suite -in @('All','Framebuffer')) {
    & (Join-Path $PSScriptRoot 'prepare_sdram_model.ps1')
    & (Join-Path $projects 'rhythm_game_m2_virtual\scripts\run_sdram_framebuffer_suite.ps1') -RunRoot (Join-Path $RunRoot 'framebuffer')
    $summary.FramebufferFunctional='PASS'
}
if ($Suite -in @('All','Game')) {
    & (Join-Path $projects 'rhythm_game_m2_virtual\scripts\run_s3_validation.ps1') -RunRoot (Join-Path $RunRoot 'game')
    & (Join-Path $PSScriptRoot 'prepare_sdram_model.ps1')
    & (Join-Path $projects 'rhythm_game_m2_virtual\scripts\run_sdram_framebuffer.ps1') -RunRoot (Join-Path $RunRoot 'game-framebuffer') -GameOverlay
    $summary.GameFunctional='PASS'
}
if ($Suite -in @('All','System')) {
    & (Join-Path $PSScriptRoot 'prepare_sdram_model.ps1')
    & (Join-Path $projects 'rhythm_game_m2_virtual\scripts\run_s4_validation.ps1') -RunRoot (Join-Path $RunRoot 'system')
    $summary.SystemFunctional='PASS'
}
$summary | ConvertTo-Json | Set-Content -LiteralPath (Join-Path $RunRoot 'summary.json') -Encoding utf8
Write-Output "Requested simulations complete: $RunRoot\summary.json"
