param([ValidatePattern('^[A-Za-z]$')][string]$Drive,
    [string]$RegionFile,[string]$ResultFile,[string]$StageFile='',
    [ValidateRange(0,1)][int]$Bank=0,[string]$BeforeHash='',[string]$BackupFile='',
    [ValidateSet(0,3,4,5,6,7,8,9,10,11,12,13,14,15,16,17,18,19,20)][int]$SongSlot=0)
$ErrorActionPreference='Stop'
# This project uses one identified raw TF card. Refuse system disks or another
# card; changing card identity requires an explicit review of these constants.
$part=Get-Partition -DriveLetter $Drive
$disk=Get-Disk -Number $part.DiskNumber
if($disk.Number -ne 2 -or $disk.BusType -ne 'USB' -or
   $disk.SerialNumber.Trim() -ne '121220160204' -or $disk.Size -ne 15931539456 -or
   $disk.IsBoot -or $disk.IsSystem){throw 'Refusing device: not the identified project TF card'}
Add-Type -TypeDefinition @'
using System; using System.Runtime.InteropServices; using Microsoft.Win32.SafeHandles;
public static class M6TFNative {
 [DllImport("kernel32.dll",CharSet=CharSet.Unicode,SetLastError=true)]
 public static extern SafeFileHandle CreateFile(string p,uint a,uint s,IntPtr z,uint c,uint f,IntPtr t);
 [DllImport("kernel32.dll",SetLastError=true)]
 public static extern bool DeviceIoControl(SafeFileHandle h,uint c,IntPtr i,uint n,byte[] o,uint l,out uint r,IntPtr x);
 public static void Control(SafeFileHandle h,uint c,byte[] o) {
   uint r; if(!DeviceIoControl(h,c,IntPtr.Zero,0,o,o==null ? 0u : (uint)o.Length,out r,IntPtr.Zero))
     throw new System.ComponentModel.Win32Exception(Marshal.GetLastWin32Error());
 }
}
'@
function Read-Exact($stream,[long]$position,[int]$length){
    $stream.Position=$position;$bytes=New-Object byte[] $length;$read=0
    while($read -lt $length){$n=$stream.Read($bytes,$read,$length-$read);if($n -eq 0){throw 'short raw read'};$read+=$n}
    return ,$bytes
}
function Hash-Bytes([byte[]]$bytes){
    $hash=[Security.Cryptography.SHA256]::Create()
    try{return ([BitConverter]::ToString($hash.ComputeHash($bytes))).Replace('-','').ToLower()}finally{$hash.Dispose()}
}
$volume=$null;$physical=$null;$stream=$null;$locked=$false
try{
    $volume=[M6TFNative]::CreateFile(('\\.\'+$Drive+':'),3221225472,3,[IntPtr]::Zero,3,0,[IntPtr]::Zero)
    if($volume.IsInvalid){throw 'Open volume failed; use an administrator PowerShell'}
    $identity=New-Object byte[] 12;[M6TFNative]::Control($volume,0x002D1080,$identity)
    if([BitConverter]::ToUInt32($identity,4) -ne 2){throw 'Volume identity mismatch'}
    [M6TFNative]::Control($volume,0x00090018,@());$locked=$true
    [M6TFNative]::Control($volume,0x00090020,@())
    $physical=[M6TFNative]::CreateFile('\\.\PhysicalDrive2',3221225472,3,[IntPtr]::Zero,3,0,[IntPtr]::Zero)
    if($physical.IsInvalid){throw 'Open physical TF failed'}
    $stream=[IO.FileStream]::new($physical,[IO.FileAccess]::ReadWrite,4096,$false)
    $offset=if($SongSlot){134217728L+($SongSlot-3)*33554432L}else{67108864L}
    $stride=if($SongSlot){16777216}else{8192}
    $before=New-Object byte[] 16384
    [Array]::Copy((Read-Exact $stream $offset 8192),0,$before,0,8192)
    [Array]::Copy((Read-Exact $stream ($offset+$stride) 8192),0,$before,8192,8192)
    $result=@{Result='READ';Disk=2;Serial='121220160204';LBA=($offset/512);SongSlot=$SongSlot}
    if($StageFile){
        if(-not $BackupFile -or (Test-Path -LiteralPath $BackupFile)){throw 'A new backup filename is required'}
        if((Hash-Bytes $before) -ne $BeforeHash){throw 'TF changed after inspection; no write performed'}
        $stage=[IO.File]::ReadAllBytes($StageFile)
        if(($SongSlot -eq 0 -and $stage.Length -ne 8192) -or
            ($SongSlot -ne 0 -and ($stage.Length -lt 8192 -or $stage.Length -gt 16777216 -or $stage.Length%512 -ne 0 -or $stage[4] -notin @(2,3))) -or $stage[16] -ne 255 -or
            [Text.Encoding]::ASCII.GetString($stage,0,4) -ne 'M6TF'){throw 'Invalid bounded staging record'}
        $protected=Read-Exact $stream 0 67108864
        $protectedHash=Hash-Bytes $protected
        # USB serial identifies the reader, not necessarily the inserted card.
        # Match the verified M5.2/M5.3 media prefix before any raw-sector write.
        if($protectedHash -ne 'f275798577793b9432d87c85ca9f0996cfb9494214d32719d81cd8d3d6dbc91f'){
            throw 'TF media differs from the verified project card; no write performed'
        }
        $customBefore=if($SongSlot){Read-Exact $stream 67108864L 16384}else{$before}
        $position=$offset+$Bank*$stride
        $backupBytes=if($SongSlot){Read-Exact $stream $position $stride}else{$before}
        $backup=[IO.File]::Open($BackupFile,[IO.FileMode]::CreateNew,[IO.FileAccess]::Write)
        try{$backup.Write($backupBytes,0,$backupBytes.Length);$backup.Flush($true)}finally{$backup.Dispose()}
        $stream.Position=$position;$stream.Write($stage,0,$stage.Length);$stream.Flush($true)
        if((Hash-Bytes (Read-Exact $stream $position $stage.Length)) -ne (Hash-Bytes $stage)){throw 'Staging PCM/chart readback failed'}
        $stage[16]=165;$stream.Position=$position;$stream.Write($stage,0,512);$stream.Flush($true)
        $after=New-Object byte[] 16384
        [Array]::Copy((Read-Exact $stream $offset 8192),0,$after,0,8192)
        [Array]::Copy((Read-Exact $stream ($offset+$stride) 8192),0,$after,8192,8192)
        $expected=$before.Clone();[Array]::Copy($stage,0,$expected,$Bank*8192,8192)
        if((Hash-Bytes $after) -ne (Hash-Bytes $expected)){throw 'Final readback failed'}
        if((Hash-Bytes (Read-Exact $stream $position $stage.Length)) -ne (Hash-Bytes $stage)){throw 'Final PCM/chart readback failed'}
        if((Hash-Bytes (Read-Exact $stream 0 67108864)) -ne $protectedHash){throw 'Protected media hash changed'}
        if($SongSlot -and (Hash-Bytes (Read-Exact $stream 67108864L 16384)) -ne (Hash-Bytes $customBefore)){throw 'Protected CUSTOM changed'}
        $before=$after;$result.Result='COMMITTED';$result.Backup=$BackupFile;$result.Protected64MiBSHA256=$protectedHash
    }
    [IO.File]::WriteAllBytes($RegionFile,$before)
    $result | ConvertTo-Json | Set-Content -LiteralPath $ResultFile -Encoding UTF8
}finally{
    if($stream){$stream.Dispose()}elseif($physical){$physical.Dispose()}
    if($locked){[M6TFNative]::Control($volume,0x0009001C,@())}
    if($volume){$volume.Dispose()}
}
