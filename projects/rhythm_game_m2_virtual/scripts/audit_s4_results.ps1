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
$sourcePaths=@{}
$changedPaths=@{}
function Compare-ArchivedSources($snapshot){
    foreach($entry in (Import-Csv -LiteralPath $snapshot)){
        # The auditor is tooling, not an RTL or simulation input. Its archived
        # hash remains in the immutable CSV, but changing this check alone must
        # not make the design appear stale.
        if([IO.Path]::GetFullPath($entry.Path) -eq [IO.Path]::GetFullPath($PSCommandPath)){continue}
        $sourcePaths[$entry.Path]=$true
        if(!(Test-Path -LiteralPath $entry.Path) -or
           (Get-FileHash -LiteralPath $entry.Path).Hash -ne $entry.Hash){
            $changedPaths[$entry.Path]=$true
        }
    }
}
Compare-ArchivedSources (Join-Path $EvidenceRoot 'current-source-sha256.csv')
Write-Output "PASS: archived S4 evidence cases=$($manifest.Cases.Count) files=$checkedFiles"
$fixRoot=Join-Path (Split-Path $EvidenceRoot -Parent) 's4-fifo-bram-evidence'
$fixFiles=Import-Csv -LiteralPath (Join-Path $fixRoot 'evidence-sha256.csv')
foreach($item in $fixFiles){
    $path=Join-Path $fixRoot $item.File
    if(!(Test-Path -LiteralPath $path)){throw "Missing FIFO-fix evidence: $path"}
    if((Get-FileHash -LiteralPath $path).Hash -ne $item.Hash){throw "FIFO-fix evidence changed: $path"}
}
foreach($name in @('s2','s3','s4','td')){
    Compare-ArchivedSources (Join-Path $fixRoot "$name-sources-sha256.csv")
}
$s2=Get-Content -LiteralPath (Join-Path $fixRoot 's2-framebuffer.log') -Raw
$s3=Get-Content -LiteralPath (Join-Path $fixRoot 's3-osd.log') -Raw
$s4=Get-Content -LiteralPath (Join-Path $fixRoot 's4-system.log') -Raw
$gate=Get-Content -LiteralPath (Join-Path $fixRoot 'td-gate.area') -Raw
$timing=Get-Content -LiteralPath (Join-Path $fixRoot 'td-routed.timing') -Raw
if($s2 -notmatch 'PASS: real SDRAM framebuffer writes=921600' -or
   $s3 -notmatch 'PASS: S3 real SDRAM OSD background_pixels=387072' -or
   $s4 -notmatch 'PASS: S4 system SPI sectors=5406 writes=3 background_pixels=13824000' -or
   $s2 -match '\*\* (Fatal|Error)' -or $s3 -match '\*\* (Fatal|Error)' -or $s4 -match '\*\* (Fatal|Error)'){
    throw 'FIFO-fix functional regression evidence failed'
}
if($gate -notmatch '(?m)^#lut\s+(\d+)\s+' -or
   $gate -notmatch '(?m)^#reg\s+(\d+)\s+' -or
   $gate -notmatch '(?m)^#bram\s+(\d+)\s+' -or
   $gate -notmatch '(?m)^\|\s+u_read_fifo\s+\|[^\r\n]*\|\s*\d+\s+\|\s*\d+\s+\|\s*\d+\s+\|\s*2\s+\|' -or
   $timing -notmatch 'Confidence\s+: Routed' -or
   $timing -notmatch 'SWNS:\s*[-+]?\d+(?:\.\d+)?ns, STNS:\s*[-+]?\d+(?:\.\d+)?ns'){
    throw 'FIFO-fix TD resource or routed timing evidence failed'
}
Write-Output "PASS: archived FIFO-fix evidence files=$($fixFiles.Count) source_lists=4 S2/S3/S4=PASS read_fifo_BRAM=2"
if($changedPaths.Count){
    Write-Output "STALE: current worktree differs from archived run in $($changedPaths.Count) of $($sourcePaths.Count) source paths; consult newer evidence for current acceptance."
    $changedPaths.Keys | Sort-Object | ForEach-Object { Write-Output "  CHANGED_OR_MISSING $_" }
}else{
    Write-Output "MATCH: current worktree matches all $($sourcePaths.Count) archived source paths."
}
Write-Output 'Archived results are historical evidence only; this audit does not replay simulation or close current timing.'
if($changedPaths.Count){exit 2}
