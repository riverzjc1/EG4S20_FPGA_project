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
$fixRoot=Join-Path (Split-Path $EvidenceRoot -Parent) 's4-fifo-bram-evidence'
$fixFiles=Import-Csv -LiteralPath (Join-Path $fixRoot 'evidence-sha256.csv')
foreach($item in $fixFiles){
    $path=Join-Path $fixRoot $item.File
    if(!(Test-Path -LiteralPath $path)){throw "Missing FIFO-fix evidence: $path"}
    if((Get-FileHash -LiteralPath $path).Hash -ne $item.Hash){throw "FIFO-fix evidence changed: $path"}
}
foreach($name in @('s2','s3','s4','td')){
    $path=Join-Path $fixRoot "$name-sources-sha256.csv"
    foreach($source in (Import-Csv -LiteralPath $path)){
        if(!(Test-Path -LiteralPath $source.Path)){throw "FIFO-fix source unavailable: $($source.Path)"}
        if((Get-FileHash -LiteralPath $source.Path).Hash -ne $source.Hash){throw "FIFO-fix source changed: $($source.Path)"}
    }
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
if($gate -notmatch '(?m)^#lut\s+9520\s+' -or
   $gate -notmatch '(?m)^#reg\s+3595\s+' -or
   $gate -notmatch '(?m)^#bram\s+18\s+' -or
   $gate -notmatch '(?m)^\|\s+u_read_fifo\s+\|[^\r\n]*\|57\s+\|18\s+\|94\s+\|2\s+\|' -or
   $timing -notmatch 'Confidence\s+: Routed' -or
   $timing -notmatch 'SWNS: -20\.854ns, STNS: -782\.043ns'){
    throw 'FIFO-fix TD resource or routed timing evidence failed'
}
Write-Output "PASS: FIFO-fix evidence audit files=$($fixFiles.Count) source_lists=4 S2/S3/S4=PASS BRAM=2 routed_WNS=-20.854ns"
Write-Output 'This verifies archived logs, reports and source hashes; it does not replay simulation or close timing.'
