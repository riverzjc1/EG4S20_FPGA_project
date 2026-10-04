# Authorized project TF card only. Raw media, not a filesystem; no formatting.
param([string]$RunRoot='E:/FPGA_Sim/theme_watch_card_media_20261004_01')
$ErrorActionPreference='Stop'
$runRoot=[IO.Path]::GetFullPath($RunRoot)
$resultPath=Join-Path $runRoot 'write.result.json'
Start-Transcript -Path (Join-Path $runRoot 'write.log') -Force
try {
    $partitions=@(Get-Partition -DriveLetter G)
    $disk=Get-Disk -Number 2
    if($partitions.Count -ne 1 -or $partitions[0].DiskNumber -ne 2 -or @(Get-Partition -DiskNumber 2).Count -ne 1){throw 'Unexpected G: partition mapping'}
    if($disk.BusType -ne 'USB' -or $disk.SerialNumber.Trim() -ne '121220160204' -or $disk.Size -ne 15931539456 -or $disk.IsBoot -or $disk.IsSystem){throw 'Authorized TF card identity mismatch'}
    $manifest=Get-Content -Raw (Join-Path $runRoot 'write-manifest.json') | ConvertFrom-Json
    [string[]]$paths=@();[long[]]$offsets=@()
    foreach($entry in $manifest){
        if($entry.file -notmatch '^[a-z0-9_]+\.bin$'){throw 'Unexpected payload filename'}
        $p=Join-Path $runRoot $entry.file
        if((Get-Item -LiteralPath $p).Length -ne $entry.bytes -or (Get-FileHash -LiteralPath $p).Hash -ne $entry.sha256){throw 'Payload hash/length mismatch'}
        $paths+=$p;$offsets+=[long]$entry.lba*512
    }
    if(($offsets -join ',') -ne '2097152,8388608,12582912,33554432,37748736'){throw 'Unexpected five visual-only write windows'}
    Add-Type -TypeDefinition @'
using System;
using System.IO;
using System.ComponentModel;
using System.Runtime.InteropServices;
using Microsoft.Win32.SafeHandles;
public static class TfThemeOnce {
    [DllImport("kernel32.dll", CharSet=CharSet.Unicode, SetLastError=true)]
    static extern SafeFileHandle CreateFile(string name,uint access,uint share,IntPtr security,uint creation,uint flags,IntPtr template);
    [DllImport("kernel32.dll", SetLastError=true)]
    static extern bool DeviceIoControl(SafeFileHandle h,uint code,IntPtr input,uint inputSize,byte[] output,uint size,out uint returned,IntPtr overlap);
    static void Control(SafeFileHandle h,uint code){uint n;if(!DeviceIoControl(h,code,IntPtr.Zero,0,null,0,out n,IntPtr.Zero))throw new Win32Exception(Marshal.GetLastWin32Error());}
    static uint DiskNumber(SafeFileHandle h){byte[] b=new byte[12];uint n;if(!DeviceIoControl(h,0x002D1080,IntPtr.Zero,0,b,12,out n,IntPtr.Zero))throw new Win32Exception(Marshal.GetLastWin32Error());if(n<12)throw new IOException("Incomplete identity");return BitConverter.ToUInt32(b,4);}
    static byte[] ReadRange(FileStream s){byte[] b=new byte[41943040];int o=0;s.Position=0;while(o<b.Length){int n=s.Read(b,o,b.Length-o);if(n==0)throw new EndOfStreamException();o+=n;}return b;}
    public static void WriteAndVerify(string[] paths,long[] offsets,string backup,string readback){
        if(paths.Length!=5 || offsets.Length!=5)throw new IOException("Expected five payloads");
        byte[][] payloads=new byte[5][];
        for(int i=0;i<5;i++){payloads[i]=File.ReadAllBytes(paths[i]);if(offsets[i]%512!=0 || payloads[i].Length%512!=0 || offsets[i]+payloads[i].Length>41943040)throw new IOException("Invalid aligned visual window");if(i>0 && offsets[i]<offsets[i-1]+payloads[i-1].Length)throw new IOException("Overlapping payloads");}
        using(SafeFileHandle volume=CreateFile(@"\\.\G:",0xC0000000,3,IntPtr.Zero,3,0,IntPtr.Zero)){
            if(volume.IsInvalid)throw new Win32Exception(Marshal.GetLastWin32Error());if(DiskNumber(volume)!=2)throw new IOException("Volume identity mismatch");
            Control(volume,0x00090018);
            try {Control(volume,0x00090020);
                using(SafeFileHandle physical=CreateFile(@"\\.\PhysicalDrive2",0xC0000000,3,IntPtr.Zero,3,0,IntPtr.Zero)){
                    if(physical.IsInvalid)throw new Win32Exception(Marshal.GetLastWin32Error());if(DiskNumber(physical)!=2)throw new IOException("Disk identity mismatch");
                    using(FileStream stream=new FileStream(physical,FileAccess.ReadWrite,4096,false)){
                        byte[] expected=ReadRange(stream);File.WriteAllBytes(backup,expected);
                        for(int i=0;i<5;i++){stream.Position=offsets[i];stream.Write(payloads[i],0,payloads[i].Length);Buffer.BlockCopy(payloads[i],0,expected,(int)offsets[i],payloads[i].Length);}
                        stream.Flush(true);byte[] actual=ReadRange(stream);File.WriteAllBytes(readback,actual);
                        for(int i=0;i<actual.Length;i++)if(actual[i]!=expected[i])throw new IOException("Full readback/preserved-region mismatch at "+i);
                    }
                }
            }finally{Control(volume,0x0009001C);}
        }
    }
}
'@
    $backup=Join-Path $runRoot 'tf_before_first40MiB.bin'
    if(Test-Path -LiteralPath $backup){throw 'Backup exists: refusing repeat write'}
    $readback=Join-Path $runRoot 'tf_after_first40MiB.img'
    [TfThemeOnce]::WriteAndVerify($paths,$offsets,$backup,$readback)
    @{status='PASS_WRITE_FULL_READBACK';disk=2;serial='121220160204';backup_sha256=(Get-FileHash $backup).Hash;readback_sha256=(Get-FileHash $readback).Hash;regions=$manifest;preserved='All other bytes in first40MiB, including both PCM songs';completed=(Get-Date -Format o)} | ConvertTo-Json -Depth 6 | Set-Content $resultPath -Encoding UTF8
    Get-Content $resultPath
}catch{
    @{status='FAILED';error=$_.Exception.Message;completed=(Get-Date -Format o)} | ConvertTo-Json | Set-Content $resultPath -Encoding UTF8
    Write-Output $_
}finally{Stop-Transcript}
