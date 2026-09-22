param([string]$EvidenceRoot=(Join-Path (Split-Path $PSScriptRoot -Parent) 'tests\s4-evidence'))
$ErrorActionPreference='Stop'
$EvidenceRoot=[IO.Path]::GetFullPath($EvidenceRoot)
$manifest=Get-Content -LiteralPath (Join-Path $EvidenceRoot 'audit-manifest.json') -Raw | ConvertFrom-Json
$checkedFiles=0
foreach($item in $manifest.Files){
    $path=Join-Path $EvidenceRoot $item.RelativePath
    if(!(Test-Path -LiteralPath $path)){throw "Missing evidence: $path"}
    if((Get-FileHash -LiteralPath $path).Hash -ne $item.Sha256){throw "Evidence changed: $path"}
    $checkedFiles++
}
foreach($case in $manifest.Cases){
    $path=Join-Path $EvidenceRoot $case.Log
    $log=Get-Content -LiteralPath $path -Raw
    if(!$log.Contains($case.RequiredMarker)){throw "Required outcome missing: $($case.Name)"}
    if($case.ExpectedFailure){
        if($log -match '\*\* Error:'){throw "Unexpected compiler error in negative test: $($case.Name)"}
    }elseif($log -match '\*\* (Fatal|Error)|ERROR:|violation'){
        throw "Unexpected failure: $($case.Name)"
    }
    Write-Output "VERIFIED $($case.Name)"
}
# Current implementation snapshot is separate from historical case manifests.
# The latter preserve the exact source revision used by each original run.
$checkedSources=0
foreach($entry in (Import-Csv -LiteralPath (Join-Path $EvidenceRoot 'current-source-sha256.csv'))){
    if(!(Test-Path -LiteralPath $entry.Path)){throw "Dependency/source unavailable: $($entry.Path)"}
    if((Get-FileHash -LiteralPath $entry.Path).Hash -ne $entry.Hash){throw "Source changed after acceptance: $($entry.Path)"}
    $checkedSources++
}
Write-Output "PASS: S4 evidence audit cases=$($manifest.Cases.Count) files=$checkedFiles sources=$checkedSources"
Write-Output 'This verifies recorded logs and hashes; use run_all_simulations.ps1 -Suite System to replay simulation.'
