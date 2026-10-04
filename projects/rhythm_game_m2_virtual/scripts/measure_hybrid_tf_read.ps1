param([string]$Out='E:/FPGA_Sim/hybrid_tf_read_20261004.json')
$ErrorActionPreference='Stop'
# Resolve identity afresh. Read-only: no disk state changes, lock, format or write.
$matches=@(Get-Disk | Where-Object {$_.BusType -eq 'USB' -and $_.SerialNumber.Trim() -eq '121220160204' -and $_.Size -eq 15931539456 -and !$_.IsBoot -and !$_.IsSystem})
if($matches.Count -ne 1){throw 'Expected exactly one known project TF card'}
$disk=$matches[0]
$result=[ordered]@{Scope='Physical project TF, Windows USB reader sequential read; NOT FPGA SPI';Disk=$disk.Number;Serial=$disk.SerialNumber.Trim();BytesPerRun=8388608;Runs=@()}
try {
 $stream=[IO.File]::Open(('\\.\PhysicalDrive'+$disk.Number),[IO.FileMode]::Open,[IO.FileAccess]::Read,[IO.FileShare]::ReadWrite)
 try {
  $buffer=New-Object byte[] 1048576
  foreach($offset in @(2097152,12582912,33554432)){
   $stream.Position=$offset;$remaining=8388608;$timer=[Diagnostics.Stopwatch]::StartNew()
   while($remaining -gt 0){$n=$stream.Read($buffer,0,[Math]::Min($remaining,$buffer.Length));if($n -le 0){throw 'Short disk read'};$remaining-=$n}
   $timer.Stop();$result.Runs+=@{Offset=$offset;Seconds=$timer.Elapsed.TotalSeconds;MBps=8388608/$timer.Elapsed.TotalSeconds/1000000}
  }
  $result.Status='PASS_READ_ONLY';$result.MinMBps=($result.Runs.MBps | Measure-Object -Minimum).Minimum
 } finally {$stream.Dispose()}
} catch {$result.Status='UNAVAILABLE';$result.Error=$_.Exception.Message}
$result | ConvertTo-Json -Depth 6 | Set-Content -LiteralPath $Out -Encoding utf8
Get-Content -LiteralPath $Out
