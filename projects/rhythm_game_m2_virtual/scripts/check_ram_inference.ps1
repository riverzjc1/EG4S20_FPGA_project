# Check that every memory in the synthesized/implemented design really landed on BRAM.
#
# Background (2026-09-22 incident): the read FIFO was explicitly overridden with
# SHOW_AHEAD_EN=1. TD 6.2 then failed to infer the 512x32 storage as BRAM and expanded it
# into 8802 LUT + 12312 flip-flops -- 48% of all LUT and 78% of all registers -- which made
# placement exceed the MSlice capacity. TD only emitted SYN-5042 *WARNING*, never an error,
# so "synthesis passed" was not enough to catch it. This script turns that check into a
# failing assertion.
#
# Rules (each anchored on measured evidence from the incident):
#   Rule A (hard fail) Any instance whose Module starts with "ram_infer_" must have bram > 0.
#                      Healthy: ram_infer_rfifo_32_32_512 = 0 lut / 0 seq / 2 bram
#                      Broken : ram_infer_rfifo_32_32_512 = 8802 lut / 12312 seq / 0 bram
#   Rule B (hard fail) Any Module containing rfifo/wfifo/afifo with bram = 0 and lut above
#                      -MaxUnmappedLut (default 200) is treated as expanded. The healthy
#                      cross-domain pointer module fifo_cross_domain_addr_process_al_* uses 16 lut.
#   Rule C (hard fail) SYN-5042 (BRAM inference failure) present in the TD console log.
#   Rule D (warning)   bram = 0 with seq above -MaxUnmappedSeq (default 2000). A name-agnostic
#                      safety net; warning only, so ordinary control logic is not reported as failure.
#
# Usage:
#   # point at one TD run directory (picks s4_phy.area / s4_gate.area and the console log)
#   .\check_ram_inference.ps1 -RunDir E:\FPGA_Sim\s4_timing_xxx\td_project
#   # or verify archived reports offline (no TD run needed)
#   .\check_ram_inference.ps1 -AreaReport <...\td-gate.area> -ConsoleLog <...\td-console.log>
#
# Exit code: 0 when it passes; a thrown error (non-zero) when a rule fails.
# Read-only: it never modifies artifacts and never invokes TD.
# ASCII only on purpose: Windows PowerShell 5.1 reads BOM-less script files as ANSI.

param(
    [string]$RunDir,
    [string]$AreaReport,
    [string]$ConsoleLog,
    [int]$MaxUnmappedLut = 200,
    [int]$MaxUnmappedSeq = 2000
)
$ErrorActionPreference='Stop'

function Get-AreaHierarchy {
    param([string]$Path)
    $rows = New-Object 'System.Collections.Generic.List[object]'
    $col = $null
    $headerCount = 0
    foreach($line in (Get-Content -LiteralPath $Path)){
        if($line -notmatch '^\|'){ continue }
        $parts = $line.Trim().Trim('|').Split('|')
        $cells = @($parts | ForEach-Object { $_.Trim() })
        if($cells.Count -ge 2 -and $cells[0] -eq 'Instance' -and $cells[1] -eq 'Module'){
            $col = @{}
            for($i=0; $i -lt $cells.Count; $i++){ $col[$cells[$i]] = $i }
            $headerCount = $cells.Count
            continue
        }
        if(-not $col){ continue }
        if($cells.Count -ne $headerCount){ continue }
        if($cells[$col['bram']] -notmatch '^\d+$'){ continue }
        $ripple = 0
        if($col.ContainsKey('ripple')){ $ripple = [int]$cells[$col['ripple']] }
        $dsp = 0
        if($col.ContainsKey('dsp')){ $dsp = [int]$cells[$col['dsp']] }
        # Keep the indentation of the first cell: the report nests by two spaces per level,
        # so depth distinguishes an aggregate row from the leaf that actually owns the RAM.
        $depth = $parts[0].Length - $parts[0].TrimStart().Length
        $entry = New-Object psobject -Property @{
            Instance = $cells[$col['Instance']]
            Module   = $cells[$col['Module']]
            Lut      = [int]$cells[$col['lut']]
            Ripple   = $ripple
            Seq      = [int]$cells[$col['seq']]
            Bram     = [int]$cells[$col['bram']]
            Dsp      = $dsp
            Depth    = $depth
        }
        $rows.Add($entry)
    }
    # Reports are inclusive. A parent may also own ROM/RAM directly, so
    # subtract its immediate children instead of summing leaf rows only.
    for($i=0; $i -lt $rows.Count; $i++){
        $isLeaf = $true
        if($i -lt ($rows.Count - 1)){
            if($rows[$i+1].Depth -gt $rows[$i].Depth){ $isLeaf = $false }
        }
        $rows[$i] | Add-Member -NotePropertyName IsLeaf -NotePropertyValue $isLeaf -Force
        $owned = $rows[$i].Bram
        $childDepth = $null
        for($j=$i+1; $j -lt $rows.Count -and $rows[$j].Depth -gt $rows[$i].Depth; $j++){
            if($null -eq $childDepth){ $childDepth=$rows[$j].Depth }
            if($rows[$j].Depth -eq $childDepth){ $owned-=$rows[$j].Bram }
        }
        $rows[$i] | Add-Member -NotePropertyName OwnedBram -NotePropertyValue $owned -Force
    }
    return $rows
}

function Get-DeclaredBram {
    param([string]$Path)
    foreach($line in (Get-Content -LiteralPath $Path)){
        $m = [regex]::Match($line, '^#bram\s+(\d+)\s+out of\s+(\d+)')
        if($m.Success){ return @([int]$m.Groups[1].Value, [int]$m.Groups[2].Value) }
    }
    return $null
}

if($RunDir){
    $RunDir = [IO.Path]::GetFullPath($RunDir)
    if(-not (Test-Path -LiteralPath $RunDir)){ throw "RunDir not found: $RunDir" }
    if(-not $ConsoleLog){ $ConsoleLog = Join-Path $RunDir 'td-console.log' }
    if(-not $AreaReport){
        foreach($name in @('s4_phy.area','s4_gate.area','s4_rtl.area')){
            $candidate = Join-Path $RunDir $name
            if(Test-Path -LiteralPath $candidate){ $AreaReport = $candidate; break }
        }
    }
}
if((-not $AreaReport) -or (-not (Test-Path -LiteralPath $AreaReport))){
    throw "AreaReport not found: $AreaReport (pass -RunDir or -AreaReport)"
}
$AreaReport = [IO.Path]::GetFullPath($AreaReport)

$failures = New-Object 'System.Collections.Generic.List[string]'
$warnings = New-Object 'System.Collections.Generic.List[string]'

# Rule C: TD's own BRAM inference warning
if($ConsoleLog -and (Test-Path -LiteralPath $ConsoleLog)){
    $hits = @(Select-String -LiteralPath $ConsoleLog -Pattern 'SYN-5042' -ErrorAction SilentlyContinue)
    foreach($hit in $hits){ $failures.Add("SYN-5042 BRAM inference failed: " + $hit.Line.Trim()) }
}

$rows = Get-AreaHierarchy -Path $AreaReport
if($rows.Count -eq 0){ throw "No hierarchy resource rows parsed from $AreaReport (column layout may have changed)" }

foreach($r in $rows){
    # Rule A: ram_infer_* must be BRAM-backed
    if($r.Module -match '^ram_infer_'){
        if($r.Bram -le 0){
            $failures.Add("RuleA memory not mapped to BRAM: " + $r.Instance + " (" + $r.Module + ") lut=" + $r.Lut + " seq=" + $r.Seq + " bram=" + $r.Bram)
        }
        continue
    }
    # Rule B: FIFO wrapper without BRAM but consuming many LUT
    if($r.Module -match '(rfifo|wfifo|afifo)'){
        if(($r.Bram -le 0) -and ($r.Lut -gt $MaxUnmappedLut)){
            $failures.Add("RuleB FIFO looks expanded: " + $r.Instance + " (" + $r.Module + ") lut=" + $r.Lut + " seq=" + $r.Seq + " bram=0")
        }
        continue
    }
    # Rule D: name-agnostic safety net (warning only)
    if(($r.Bram -le 0) -and ($r.Seq -gt $MaxUnmappedSeq)){
        $warnings.Add("RuleD no BRAM but unusually many registers: " + $r.Instance + " (" + $r.Module + ") seq=" + $r.Seq + " lut=" + $r.Lut)
    }
}

$bramLeaves = @($rows | Where-Object { $_.OwnedBram -gt 0 })
$bramLeafTotal = 0
if($bramLeaves.Count -gt 0){ $bramLeafTotal = ($bramLeaves | Measure-Object -Property OwnedBram -Sum).Sum }
$declared = Get-DeclaredBram -Path $AreaReport
$declaredText = 'n/a'
if($declared){ $declaredText = ("" + $declared[0] + " of " + $declared[1]) }

Write-Output ("Area report : " + $AreaReport)
if($ConsoleLog -and (Test-Path -LiteralPath $ConsoleLog)){ Write-Output ("Console log : " + $ConsoleLog) }
Write-Output ("Parsed hierarchy rows: " + $rows.Count + "; BRAM owners: " + $bramLeaves.Count + "; exclusive BRAM sum: " + $bramLeafTotal + "; declared #bram: " + $declaredText)
foreach($r in ($bramLeaves | Sort-Object Instance)){
    Write-Output ("  BRAM {0,3}  {1}  [{2}]" -f $r.OwnedBram, $r.Instance, $r.Module)
}
if($declared -and ($bramLeafTotal -ne $declared[0])){
    $failures.Add("exclusive BRAM sum " + $bramLeafTotal + " does not match declared #bram " + $declared[0])
}
foreach($w in $warnings){ Write-Output ("WARN: " + $w) }

if($failures.Count -gt 0){
    foreach($f in $failures){ Write-Output ("FAIL: " + $f) }
    throw ("RAM/BRAM mapping check failed (" + $failures.Count + " item(s))")
}
Write-Output ("PASS: RAM/BRAM mapping check; BRAM owners=" + $bramLeaves.Count + " sum=" + $bramLeafTotal + " (declared " + $declaredText + "); no SYN-5042; no expanded memory")
