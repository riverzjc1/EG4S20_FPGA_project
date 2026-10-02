param([string]$RepositoryRoot = 'E:\AAA_deepseek_workspace\mission_2026_8_16\FPGA比赛', [string]$BackupRoot = 'E:\FPGA_CAD\backups')
$ErrorActionPreference = 'Stop'
Add-Type -AssemblyName System.IO.Compression
Add-Type -AssemblyName System.IO.Compression.FileSystem
$taskStamp = Get-Date -Format 'yyyyMMdd_HHmmss'
$destination = Join-Path $BackupRoot "Piano25_pre_system_v2_$taskStamp"
if (Test-Path -LiteralPath $destination) { throw 'Backup destination already exists' }
New-Item -ItemType Directory -Path $destination -Force | Out-Null
$entries = [System.Collections.Generic.List[object]]::new()
foreach ($source in @(@{Root=(Join-Path $RepositoryRoot 'projects\FPGA-Piano25'); Prefix='repository/projects/FPGA-Piano25'}, @{Root='E:\FPGA_CAD\Piano25_v003'; Prefix='working/Piano25_v003'})) {
  $resolved = (Resolve-Path -LiteralPath $source.Root).Path.TrimEnd('\')
  foreach ($file in Get-ChildItem -LiteralPath $resolved -File -Recurse -Force | Where-Object {-not $_.Name.StartsWith('~$')}) {
    $relative = $file.FullName.Substring($resolved.Length + 1).Replace('\','/')
    $entries.Add(@{source=$file.FullName; member="$($source.Prefix)/$relative"})
  }
}
$docFiles = @(Get-ChildItem -LiteralPath (Join-Path $RepositoryRoot 'docs') -File | Where-Object {$_.Name -like '25键钢琴*' -or $_.Name -like '钢琴键盘扩展*'})
$docFiles += Get-Item -LiteralPath (Join-Path $RepositoryRoot 'AGENTS.md')
foreach ($file in $docFiles) {
  $relative = $file.FullName.Substring($RepositoryRoot.TrimEnd('\').Length + 1).Replace('\','/')
  $entries.Add(@{source=$file.FullName; member="repository/$relative"})
}
$archivePath = Join-Path $destination 'Piano25_baseline.zip'
$zip = [System.IO.Compression.ZipFile]::Open($archivePath,[System.IO.Compression.ZipArchiveMode]::Create)
try {
  foreach ($entry in $entries) {
    $entry.size = (Get-Item -LiteralPath $entry.source -Force).Length
    $entry.sha256 = (Get-FileHash -LiteralPath $entry.source -Algorithm SHA256).Hash
    [System.IO.Compression.ZipFileExtensions]::CreateEntryFromFile($zip,$entry.source,$entry.member,[System.IO.Compression.CompressionLevel]::Optimal) | Out-Null
  }
} finally { $zip.Dispose() }
$verified = 0
$zip = [System.IO.Compression.ZipFile]::OpenRead($archivePath)
try {
  if ($zip.Entries.Count -ne $entries.Count) { throw 'Entry count mismatch' }
  foreach ($entry in $entries) {
    $z = $zip.GetEntry($entry.member)
    if ($null -eq $z -or $z.Length -ne $entry.size) { throw "Entry size mismatch: $($entry.member)" }
    $stream = $z.Open(); $sha = [System.Security.Cryptography.SHA256]::Create()
    try { $hash = [System.BitConverter]::ToString($sha.ComputeHash($stream)).Replace('-','') } finally {$stream.Dispose(); $sha.Dispose()}
    if ($hash -ne $entry.sha256) {throw "Archive hash mismatch: $($entry.member)"}
    if ((Get-FileHash -LiteralPath $entry.source -Algorithm SHA256).Hash -ne $entry.sha256) {throw "Source changed during backup: $($entry.source)"}
    $verified++
  }
} finally { $zip.Dispose() }
$manifest = @{created=(Get-Date -Format o); status='PASS_ALL_ENTRY_SHA256_AND_UNCHANGED_SOURCE'; archive=$archivePath; archive_sha256=(Get-FileHash -LiteralPath $archivePath -Algorithm SHA256).Hash; verified_entries=$verified; bytes=($entries | Measure-Object -Property size -Sum).Sum; entries=$entries; restoration_note='Restore repository members into the original repository; working members into E:/FPGA_CAD/Piano25_v003 to preserve absolute CAD references. Existing native EasyEDA importable project file is not present; Gerbers and API snapshots do not replace it.'}
$manifest | ConvertTo-Json -Depth 8 | Set-Content -LiteralPath (Join-Path $destination 'backup_manifest.json') -Encoding UTF8
$manifest | Select-Object status,archive,archive_sha256,verified_entries,bytes | ConvertTo-Json
