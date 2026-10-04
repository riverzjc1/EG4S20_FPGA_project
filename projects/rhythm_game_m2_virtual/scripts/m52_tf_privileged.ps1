param([string]$RunRoot='E:/FPGA_Sim/m52_tf_privileged_20261004_01')
$ErrorActionPreference='Stop'
$taskRoot=[IO.Path]::GetFullPath($RunRoot)
function Check-Card {
 $d=Get-Disk -Number 2
 $p=@(Get-Partition -DriveLetter G)
 if($d.BusType -ne 'USB' -or $d.SerialNumber.Trim() -ne '121220160204' -or $d.Size -ne 15931539456 -or $d.IsBoot -or $d.IsSystem -or $p.Count -ne 1 -or $p[0].DiskNumber -ne 2){throw 'Known project TF identity mismatch'}
}
Start-Transcript -Path (Join-Path $taskRoot 'privileged.log') -Force
try {
 Check-Card
 Add-Type -TypeDefinition @'

using System;
using System.IO;
using System.ComponentModel;
using System.Runtime.InteropServices;
using Microsoft.Win32.SafeHandles;
public static class TfM52Privileged {
    [DllImport("kernel32.dll", CharSet=CharSet.Unicode, SetLastError=true)]
    static extern SafeFileHandle CreateFile(string name,uint access,uint share,IntPtr security,uint creation,uint flags,IntPtr template);
    [DllImport("kernel32.dll", SetLastError=true)]
    static extern bool DeviceIoControl(SafeFileHandle h,uint code,IntPtr input,uint inputSize,byte[] output,uint size,out uint returned,IntPtr overlap);
    static void Control(SafeFileHandle h,uint code){uint n;if(!DeviceIoControl(h,code,IntPtr.Zero,0,null,0,out n,IntPtr.Zero))throw new Win32Exception(Marshal.GetLastWin32Error());}
    static uint DiskNumber(SafeFileHandle h){byte[] b=new byte[12];uint n;if(!DeviceIoControl(h,0x002D1080,IntPtr.Zero,0,b,12,out n,IntPtr.Zero))throw new Win32Exception(Marshal.GetLastWin32Error());if(n<12)throw new IOException("Incomplete identity");return BitConverter.ToUInt32(b,4);}
    static byte[] ReadRange(FileStream s){byte[] b=new byte[67108864];int o=0;s.Position=0;while(o<b.Length){int n=s.Read(b,o,b.Length-o);if(n==0)throw new EndOfStreamException();o+=n;}return b;}
    public static void ProbeRw(){
        using(SafeFileHandle volume=CreateFile(@"\\.\G:",0xC0000000,3,IntPtr.Zero,3,0,IntPtr.Zero)){
            if(volume.IsInvalid)throw new Win32Exception(Marshal.GetLastWin32Error());if(DiskNumber(volume)!=2)throw new IOException("Volume mismatch");
            using(SafeFileHandle physical=CreateFile(@"\\.\PhysicalDrive2",0xC0000000,3,IntPtr.Zero,3,0,IntPtr.Zero)){
                if(physical.IsInvalid)throw new Win32Exception(Marshal.GetLastWin32Error());if(DiskNumber(physical)!=2)throw new IOException("Disk mismatch");
                using(FileStream stream=new FileStream(physical,FileAccess.ReadWrite,4096,false)){byte[] b=new byte[512];if(stream.Read(b,0,512)!=512)throw new IOException("Short probe read");}
            }
        }
    }
    public static void WriteAndVerify(string[] paths,long[] offsets,string backup,string readback){
        if(paths.Length<1 || paths.Length>7 || offsets.Length!=paths.Length)throw new IOException("Expected bounded M52 payloads");
        byte[][] payloads=new byte[paths.Length][];
        for(int i=0;i<paths.Length;i++){payloads[i]=File.ReadAllBytes(paths[i]);if(offsets[i]%512!=0 || payloads[i].Length%512!=0 || offsets[i]+payloads[i].Length>67108864)throw new IOException("Invalid aligned visual window");if(i>0 && offsets[i]<offsets[i-1]+payloads[i-1].Length)throw new IOException("Overlapping payloads");}
        using(SafeFileHandle volume=CreateFile(@"\\.\G:",0xC0000000,3,IntPtr.Zero,3,0,IntPtr.Zero)){
            if(volume.IsInvalid)throw new Win32Exception(Marshal.GetLastWin32Error());if(DiskNumber(volume)!=2)throw new IOException("Volume identity mismatch");
            Control(volume,0x00090018);
            try {Control(volume,0x00090020);
                using(SafeFileHandle physical=CreateFile(@"\\.\PhysicalDrive2",0xC0000000,3,IntPtr.Zero,3,0,IntPtr.Zero)){
                    if(physical.IsInvalid)throw new Win32Exception(Marshal.GetLastWin32Error());if(DiskNumber(physical)!=2)throw new IOException("Disk identity mismatch");
                    using(FileStream stream=new FileStream(physical,FileAccess.ReadWrite,4096,false)){
                        byte[] expected=ReadRange(stream);File.WriteAllBytes(backup,expected);
                        for(int i=0;i<paths.Length;i++){stream.Position=offsets[i];stream.Write(payloads[i],0,payloads[i].Length);Buffer.BlockCopy(payloads[i],0,expected,(int)offsets[i],payloads[i].Length);}
                        stream.Flush(true);byte[] actual=ReadRange(stream);File.WriteAllBytes(readback,actual);
                        for(int i=0;i<actual.Length;i++)if(actual[i]!=expected[i])throw new IOException("Full readback/preserved-region mismatch at "+i);
                    }
                }
            }finally{Control(volume,0x0009001C);}
        }
    }
}

'@
 [TfM52Privileged]::ProbeRw()
 $expires=[DateTime]::UtcNow.AddHours(2)
 @{Status='READY_READ_WRITE';Disk=2;Serial='121220160204';Probe='Opened physical and G volume read/write; read512; wrote0';ExpiresUtc=$expires.ToString('o');Allowed='Only seven fixed M52 core/menu/background/intro windows; no format or shell commands'} | ConvertTo-Json | Set-Content (Join-Path $taskRoot 'status.json') -Encoding UTF8
 while([DateTime]::UtcNow -lt $expires){
  $request=Join-Path $taskRoot 'write.request.json'
  if(Test-Path -LiteralPath $request){
   $job=ConvertFrom-Json -InputObject (Get-Content -LiteralPath $request -Raw)
   if($job -isnot [array]){$job=@($job)}
   Check-Card
   [string[]]$paths=@();[long[]]$offsets=@();$lastEnd=0L
   foreach($entry in $job){
    if($entry.file -notmatch '^[a-zA-Z0-9_]+\.bin$'){throw 'Invalid payload filename'}
    $valid=($entry.lba -in @(94208,98304,102400) -and $entry.bytes -eq 1044480) -or ($entry.lba -eq 106496 -and $entry.bytes -eq 1512448) -or ($entry.lba -in @(110592,112640) -and $entry.bytes -eq 922112) -or ($entry.lba -eq 116736 -and $entry.bytes -eq 384000)
    if(!$valid){throw 'Write range is outside approved fixed M52 windows'}
    $path=Join-Path (Join-Path $taskRoot 'payload') $entry.file
    if((Get-Item -LiteralPath $path).Length -ne $entry.bytes -or (Get-FileHash -LiteralPath $path).Hash -ne $entry.sha256){throw 'Payload length/hash mismatch'}
    $offset=[long]$entry.lba*512
    if($offset -lt $lastEnd){throw 'Write windows overlap or unsorted'}
    $paths+=$path;$offsets+=$offset;$lastEnd=$offset+[long]$entry.bytes
   }
   $backup=Join-Path $taskRoot 'tf_before_first64MiB.bin';$readback=Join-Path $taskRoot 'tf_after_first64MiB.img'
   if(Test-Path -LiteralPath $backup){throw 'Backup exists; refusing repeat write'}
   [TfM52Privileged]::WriteAndVerify($paths,$offsets,$backup,$readback)
   @{Status='PASS_WRITE_FULL_READBACK';Disk=2;Serial='121220160204';Regions=$job;BackupSha256=(Get-FileHash $backup).Hash;ReadbackSha256=(Get-FileHash $readback).Hash;Preserved='All other bytes in first64MiB';Completed=(Get-Date -Format o)} | ConvertTo-Json -Depth 8 | Set-Content (Join-Path $taskRoot 'write.result.json') -Encoding UTF8
   Move-Item -LiteralPath $request -Destination (Join-Path $taskRoot 'write.processed.json')
   break
  }
  Start-Sleep -Seconds 2
 }
} catch {
 @{Status='FAILED';Error=$_.Exception.Message;Completed=(Get-Date -Format o)} | ConvertTo-Json | Set-Content (Join-Path $taskRoot 'error.json') -Encoding UTF8
} finally {Stop-Transcript}
