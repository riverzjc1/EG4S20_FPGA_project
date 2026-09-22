param(
    [string]$Archive = 'E:\BaiduNetdiskDownload\HX4S20_Contest_202606 _v1\6_EG4S20数据手册\设计的IP参考设计文档.zip',
    [string]$ReferenceRoot = 'E:\FPGA_Sim\vendor_reference\APUG011_v1_2'
)
$ErrorActionPreference = 'Stop'
$ReferenceRoot = [IO.Path]::GetFullPath($ReferenceRoot)
if ($ReferenceRoot -match '[^\x00-\x7F]' -or $ReferenceRoot.Contains(' ')) { throw 'Use an ASCII reference path without spaces.' }
$model = Join-Path $ReferenceRoot 'source_code\model\IS42s32200.v'
$expected = '6AAD09C411B00E319EA6E7FF5A85453EB990532541AE368084406F78A276690B'
if (Test-Path -LiteralPath $model) {
    if ((Get-FileHash -LiteralPath $model).Hash -ne $expected) { throw "Existing model differs; preserved: $model" }
    Write-Output "Verified existing APUG011 model: $model"
    return
}
$nestedName = 'APUG011_high_performance_sdram_read_write_reference_design_v1.2.zip'
$outer = [IO.Compression.ZipFile]::OpenRead($Archive)
$buffer = [IO.MemoryStream]::new()
try {
    $entry = $outer.GetEntry($nestedName)
    if (!$entry) { throw "Nested archive missing: $nestedName" }
    $stream = $entry.Open()
    try { $stream.CopyTo($buffer) } finally { $stream.Dispose() }
} finally { $outer.Dispose() }
$buffer.Position = 0
$inner = [IO.Compression.ZipArchive]::new($buffer,[IO.Compression.ZipArchiveMode]::Read)
try {
    $matches = @($inner.Entries | Where-Object { $_.FullName.Replace('\','/') -match '(^|/)source_code/model/IS42s32200\.v$' })
    if ($matches.Count -ne 1) { throw 'Expected exactly one APUG011 SDRAM model.' }
    $bytes = [IO.MemoryStream]::new()
    $stream = $matches[0].Open()
    try { $stream.CopyTo($bytes) } finally { $stream.Dispose() }
    $hash = [Security.Cryptography.SHA256]::Create()
    try { $actual = [BitConverter]::ToString($hash.ComputeHash($bytes.ToArray())).Replace('-','') } finally { $hash.Dispose() }
    if ($actual -ne $expected) { throw "Model hash differs: $actual" }
    # Extract a single approved file to a fixed destination; never trust zip paths.
    New-Item -ItemType Directory -Path (Split-Path $model -Parent) -Force | Out-Null
    [IO.File]::WriteAllBytes($model,$bytes.ToArray())
    $bytes.Dispose()
    @{Archive=$Archive; Nested=$nestedName; Entry=$matches[0].FullName; SHA256=$actual} | ConvertTo-Json | Set-Content -LiteralPath (Join-Path $ReferenceRoot 'model-provenance.json') -Encoding utf8
} finally { $inner.Dispose(); $buffer.Dispose() }
Write-Output "Prepared unmodified APUG011 model: $model"
