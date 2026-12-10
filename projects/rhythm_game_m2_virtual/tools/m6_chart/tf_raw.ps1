[CmdletBinding(DefaultParameterSetName='Song')]
param(
    [Parameter(ParameterSetName='Song',Mandatory=$true)]
    [Parameter(ParameterSetName='MenuMedia',Mandatory=$true)]
    [ValidatePattern('^[A-Za-z]$')][string]$Drive,
    [Parameter(ParameterSetName='Song',Mandatory=$true)]
    [Parameter(ParameterSetName='MenuMedia',Mandatory=$true)][string]$RegionFile,
    [Parameter(Mandatory=$true)][string]$ResultFile,
    [Parameter(ParameterSetName='Song')][Parameter(ParameterSetName='MenuMedia')]
    [Parameter(ParameterSetName='MenuValidate',Mandatory=$true)][string]$StageFile='',
    [Parameter(ParameterSetName='Song')][ValidateRange(0,1)][int]$Bank=0,
    [Parameter(ParameterSetName='Song')][Parameter(ParameterSetName='MenuMedia')][string]$BeforeHash='',
    [Parameter(ParameterSetName='Song')][Parameter(ParameterSetName='MenuMedia')][string]$BackupFile='',
    [Parameter(ParameterSetName='Song')]
    [ValidateSet(0,3,4,5,6,7,8,9,10,11,12,13,14,15,16,17,18,19,20)][int]$SongSlot=0,
    [Parameter(ParameterSetName='MenuMedia',Mandatory=$true)]
    [Parameter(ParameterSetName='MenuValidate',Mandatory=$true)][switch]$MenuMedia,
    [Parameter(ParameterSetName='MenuMedia')][Parameter(ParameterSetName='MenuValidate')][switch]$MainHd,
    [Parameter(ParameterSetName='MenuValidate',Mandatory=$true)][switch]$ValidateOnly
)
$ErrorActionPreference='Stop'
function Hash-Bytes([byte[]]$bytes){
    $hash=[Security.Cryptography.SHA256]::Create()
    try{return ([BitConverter]::ToString($hash.ComputeHash($bytes))).Replace('-','').ToLower()}finally{$hash.Dispose()}
}
function Assert-MenuMedia([byte[]]$payload){
    if($MainHd){
        if($payload.Length -ne 4194304 -or $payload[0] -ne 66 -or $payload[1] -ne 77 -or
           [BitConverter]::ToUInt32($payload,2) -ne 3686454 -or [BitConverter]::ToUInt32($payload,6) -ne 0 -or
           [BitConverter]::ToUInt32($payload,10) -ne 54 -or [BitConverter]::ToUInt32($payload,14) -ne 40 -or
           [BitConverter]::ToInt32($payload,18) -ne 1280 -or [BitConverter]::ToInt32($payload,22) -ne 960 -or
           [BitConverter]::ToUInt16($payload,26) -ne 1 -or [BitConverter]::ToUInt16($payload,28) -ne 24 -or
           [BitConverter]::ToUInt32($payload,30) -ne 0 -or [BitConverter]::ToUInt32($payload,34) -ne 3686400){throw 'Invalid 1280x960 HD main menu BMP'}
        for($padding=3686454;$padding -lt 4194304;$padding++){if($payload[$padding] -ne 0){throw 'Nonzero HD menu padding'}}
        return @{Format='M6_MENU_MAIN_HD_V1';LBA=1597440;Bytes=$payload.Length;SHA256=(Hash-Bytes $payload);Pages=@(@{Page=0;LBA=1597440;Width=1280;Height=960})}
    }
    if($payload.Length -ne 5242880){throw 'Menu media must be exactly five 1 MiB slots'}
    $pages=@()
    for($page=0;$page -lt 5;$page++){
        $start=$page*1048576
        if($payload[$start] -ne 66 -or $payload[$start+1] -ne 77 -or
           [BitConverter]::ToUInt32($payload,$start+2) -ne 921654 -or
           [BitConverter]::ToUInt32($payload,$start+6) -ne 0 -or
           [BitConverter]::ToUInt32($payload,$start+10) -ne 54 -or
           [BitConverter]::ToUInt32($payload,$start+14) -ne 40 -or
           [BitConverter]::ToInt32($payload,$start+18) -ne 640 -or
           [BitConverter]::ToInt32($payload,$start+22) -ne 480 -or
           [BitConverter]::ToUInt16($payload,$start+26) -ne 1 -or
           [BitConverter]::ToUInt16($payload,$start+28) -ne 24 -or
           [BitConverter]::ToUInt32($payload,$start+30) -ne 0 -or
           [BitConverter]::ToUInt32($payload,$start+34) -ne 921600){throw "Invalid menu BMP in page $page"}
        for($padding=$start+921654;$padding -lt $start+1048576;$padding++){
            if($payload[$padding] -ne 0){throw "Nonzero menu slot padding in page $page"}
        }
        $bmp=New-Object byte[] 921654;[Array]::Copy($payload,$start,$bmp,0,$bmp.Length)
        $pages+=@{Page=$page;LBA=1572864+$page*2048;Bytes=$bmp.Length;SHA256=(Hash-Bytes $bmp)}
    }
    return @{Format='M6_MENU_BMP5_V1';LBA=1572864;StrideSectors=2048;Bytes=$payload.Length;SHA256=(Hash-Bytes $payload);Pages=$pages}
}
# Offline validation returns before disk discovery, native handles or UAC.
if($PSCmdlet.ParameterSetName -ne 'Song' -and !$MenuMedia){throw 'MenuMedia switch must be enabled'}
if($PSCmdlet.ParameterSetName -eq 'MenuValidate' -and !$ValidateOnly){throw 'ValidateOnly switch must be enabled'}
if($MenuMedia){
    $menuPaths=@{}
    foreach($menuPath in @($StageFile,$RegionFile,$ResultFile,$BackupFile)){
        if($menuPath){
            $absolutePath=[IO.Path]::GetFullPath($menuPath)
            if($menuPaths.ContainsKey($absolutePath)){throw 'Menu input, readback, receipt and backup paths must be distinct'}
            $menuPaths[$absolutePath]=$true
        }
    }
}
$menuStage=$null;$menuMetadata=$null
if($MenuMedia -and $StageFile){
    $menuStage=[IO.File]::ReadAllBytes($StageFile);$menuMetadata=Assert-MenuMedia $menuStage
}
if($ValidateOnly){
    $menuMetadata.Result='MENU_MEDIA_VALIDATED_OFFLINE'
    $menuMetadata | ConvertTo-Json -Depth 6 | Set-Content -LiteralPath $ResultFile -Encoding UTF8
    return
}
if($MenuMedia -and $StageFile -and ($BeforeHash -notmatch '^[0-9a-fA-F]{64}$' -or !$BackupFile -or (Test-Path -LiteralPath $BackupFile))){
    throw 'Menu write requires inspected SHA256 and a new full-region backup filename'
}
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
function Read-LibraryHeaders($stream){
    $headers=New-Object byte[] 294912
    for($slot=0;$slot -lt 18;$slot++){
        $first=134217728L+$slot*33554432L
        [Array]::Copy((Read-Exact $stream $first 8192),0,$headers,$slot*16384,8192)
        [Array]::Copy((Read-Exact $stream ($first+16777216L) 8192),0,$headers,$slot*16384+8192,8192)
    }
    return ,$headers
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
    if($MenuMedia){
        # Fixed 768..773 MiB region; the existing 18 dual-bank song slots end
        # at 704 MiB. No caller-controlled offset or length is accepted.
        $menuOffset=if($MainHd){817889280L}else{805306368L}
        $menuLength=if($MainHd){4194304}else{5242880}
        $before=Read-Exact $stream $menuOffset $menuLength
        $result=@{Result='MENU_MEDIA_READ';Disk=2;Serial='121220160204';LBA=($menuOffset/512);Bytes=$menuLength;BeforeSHA256=(Hash-Bytes $before)}
        if($StageFile){
            if((Hash-Bytes $before) -ne $BeforeHash){throw 'TF menu region changed after inspection; no write performed'}
            $protectedHash=Hash-Bytes (Read-Exact $stream 0 67108864)
            if($protectedHash -ne 'f275798577793b9432d87c85ca9f0996cfb9494214d32719d81cd8d3d6dbc91f'){
                throw 'TF media differs from the verified project card; no write performed'
            }
            $customHash=Hash-Bytes (Read-Exact $stream 67108864L 16384)
            $catalogHash=Hash-Bytes (Read-LibraryHeaders $stream)
            $backup=[IO.File]::Open($BackupFile,[IO.FileMode]::CreateNew,[IO.FileAccess]::Write)
            try{$backup.Write($before,0,$before.Length);$backup.Flush($true)}finally{$backup.Dispose()}
            if((Get-Item -LiteralPath $BackupFile).Length -ne $menuLength -or
               (Get-FileHash -LiteralPath $BackupFile -Algorithm SHA256).Hash -ne $BeforeHash){throw 'Menu backup verification failed; no write performed'}
            $stream.Position=$menuOffset;$stream.Write($menuStage,0,$menuLength);$stream.Flush($true)
            $after=Read-Exact $stream $menuOffset $menuLength
            if((Hash-Bytes $after) -ne $menuMetadata.SHA256){throw 'Full menu media readback failed'}
            if((Hash-Bytes (Read-Exact $stream 0 67108864)) -ne $protectedHash){throw 'Protected media hash changed'}
            if((Hash-Bytes (Read-Exact $stream 67108864L 16384)) -ne $customHash){throw 'Protected CUSTOM changed'}
            if((Hash-Bytes (Read-LibraryHeaders $stream)) -ne $catalogHash){throw 'Protected song library headers changed'}
            $before=$after;$result.Result='MENU_MEDIA_WRITTEN_VERIFIED';$result.Backup=$BackupFile
            $result.PayloadSHA256=$menuMetadata.SHA256;$result.Pages=$menuMetadata.Pages
            $result.Protected64MiBSHA256=$protectedHash;$result.ProtectedCustomSHA256=$customHash;$result.ProtectedCatalogSHA256=$catalogHash
        }
        [IO.File]::WriteAllBytes($RegionFile,$before)
        $result | ConvertTo-Json -Depth 6 | Set-Content -LiteralPath $ResultFile -Encoding UTF8
        return
    }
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
            ($SongSlot -ne 0 -and ($stage.Length -lt 8192 -or $stage.Length -gt 16777216 -or $stage.Length%512 -ne 0 -or $stage[4] -notin @(2,3,4))) -or $stage[16] -ne 255 -or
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
