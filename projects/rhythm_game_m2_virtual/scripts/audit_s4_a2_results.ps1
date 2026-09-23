param([string]$EvidenceRoot=(Join-Path (Split-Path $PSScriptRoot -Parent) 'tests/s4-a2-evidence'))
$ErrorActionPreference='Stop'
$EvidenceRoot=[IO.Path]::GetFullPath($EvidenceRoot)
$manifest=Import-Csv -LiteralPath (Join-Path $EvidenceRoot 'evidence-sha256.csv')
$required=@('a2.log','a2-baseline.json','a2-legacy-renderer.v','a2-sources-sha256.csv',
    's2-framebuffer.log','s2-sources-sha256.csv','s3-osd.log','s3-sources-sha256.csv',
    's4-lifecycle.log','s4-sources-sha256.csv','s4-system-interrupted.log',
    's4-system-interrupted-sources-sha256.csv','s4-system-interrupted.status.txt',
    'td-gate.area','td-routed.timing',
    'td-ram-inference.log','td-sources-sha256.csv','workflow-sources-sha256.csv')
foreach($name in $required){if($name -notin $manifest.File){throw "Evidence manifest omits $name"}}
foreach($item in $manifest){
    $path=Join-Path $EvidenceRoot $item.File
    if(!(Test-Path -LiteralPath $path)){throw "Missing evidence: $path"}
    if((Get-FileHash -LiteralPath $path).Hash -ne $item.Hash){throw "Evidence changed: $path"}
}
function Read-Evidence([string]$name){Get-Content -LiteralPath (Join-Path $EvidenceRoot $name) -Raw}
$a2=Read-Evidence 'a2.log'
$s2=Read-Evidence 's2-framebuffer.log'
$s3=Read-Evidence 's3-osd.log'
$s4=Read-Evidence 's4-lifecycle.log'
$interrupted=Read-Evidence 's4-system-interrupted.log'
$interruptedStatus=Read-Evidence 's4-system-interrupted.status.txt'
$gate=Read-Evidence 'td-gate.area'
$timing=Read-Evidence 'td-routed.timing'
$ram=Read-Evidence 'td-ram-inference.log'
if($a2 -notmatch 'PASS: A2 renderer legacy equivalence checks=39033' -or
   $s2 -notmatch 'PASS: real SDRAM framebuffer writes=921600' -or
   $s3 -notmatch 'PASS: S3 real SDRAM OSD background_pixels=387072' -or
   $s4 -notmatch 'PASS: S4 lifecycle INTRO/TITLE/SELECT/PLAY/PAUSE/RESULT/restart' -or
   $ram -notmatch 'PASS: RAM/BRAM mapping check' -or
   ($a2+$s2+$s3+$s4) -match '\*\* (Fatal|Error)'){
    throw 'A2 functional or BRAM-check evidence failed'
}
if($interruptedStatus -notmatch 'INTERRUPTED_BY_USER' -or
   $interrupted -match 'PASS: S4 system SPI sectors='){
    throw 'Interrupted S4 run is mislabeled as a full-system pass'
}
if($gate -notmatch '(?m)^\|\s+u_read_fifo\s+\|[^\r\n]*\|\s*\d+\s+\|\s*\d+\s+\|\s*\d+\s+\|\s*2\s+\|' -or
   $timing -notmatch 'Confidence\s+: Routed' -or
   $timing -notmatch 'SWNS:\s*([-+]?\d+(?:\.\d+)?)ns, STNS:'){
    throw 'A2 routed TD or read FIFO evidence failed'
}
$overallWns=[double]$Matches[1]
$pixelLine=($timing -split "`r?`n" | Where-Object {$_ -match '^\s*clk0\s+local\s+'} | Select-Object -First 1)
if(!$pixelLine){throw 'Missing pixel clock timing row'}
$columns=$pixelLine.Trim() -split '\s+'
if($columns.Count -lt 9 -or [double]$columns[8] -le 0){throw "Pixel clock timing not closed: $pixelLine"}
$pixelWns=[double]$columns[8]
$a2Sources=Import-Csv -LiteralPath (Join-Path $EvidenceRoot 'a2-sources-sha256.csv')
$tdSources=Import-Csv -LiteralPath (Join-Path $EvidenceRoot 'td-sources-sha256.csv')
if(!($a2Sources.Path | Where-Object {$_ -match 'tb_rhythm_renderer_a2\.sv$'}) -or
   !($tdSources.Path | Where-Object {$_ -match 'check_ram_inference\.ps1$'})){
    throw 'New A2 test or BRAM checker missing from run input manifests'
}
$oldTd=Import-Csv -LiteralPath (Join-Path (Split-Path $EvidenceRoot -Parent) 's4-fifo-bram-evidence/td-sources-sha256.csv')
$added=@($tdSources.Path | Where-Object {$_ -notin $oldTd.Path})
$removed=@($oldTd.Path | Where-Object {$_ -notin $tdSources.Path})
Write-Output "PASS: archived A2 evidence files=$($manifest.Count) renderer_checks=39033 S2/S3/S4_lifecycle=PASS read_fifo_BRAM=2"
Write-Output "TD: routed pixel_WNS=${pixelWns}ns overall_WNS=${overallWns}ns; overall timing remains open when WNS < 0."
Write-Output "TD input delta against FIFO baseline: added=$($added.Count) removed=$($removed.Count)"
$added | ForEach-Object {Write-Output "  ADDED $_"}
$removed | ForEach-Object {Write-Output "  REMOVED $_"}
$changed=@{}
$paths=@{}
foreach($name in @('a2-sources-sha256.csv','s2-sources-sha256.csv','s3-sources-sha256.csv',
    's4-sources-sha256.csv','s4-system-interrupted-sources-sha256.csv',
    'td-sources-sha256.csv','workflow-sources-sha256.csv')){
    foreach($source in (Import-Csv -LiteralPath (Join-Path $EvidenceRoot $name))){
        $paths[$source.Path]=$true
        if(!(Test-Path -LiteralPath $source.Path) -or
           (Get-FileHash -LiteralPath $source.Path).Hash -ne $source.Hash){$changed[$source.Path]=$true}
    }
}
if($changed.Count){
    Write-Output "STALE: current worktree differs from A2 run in $($changed.Count) of $($paths.Count) input paths."
    $changed.Keys | Sort-Object | ForEach-Object {Write-Output "  CHANGED_OR_MISSING $_"}
    exit 2
}
Write-Output "MATCH: current worktree matches all $($paths.Count) archived A2 run input paths."
Write-Output 'The S4 full-system long test was interrupted by request and is not part of this acceptance.'
