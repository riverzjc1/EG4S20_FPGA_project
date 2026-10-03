# Only the card explicitly authorized on 2026-10-03 (serial/size/G: guarded).
# Run elevated; backup 8 MiB before writing formal media from LBA4096.
param([string]$RunRoot='E:/FPGA_Sim/m1_card_media_20261003_02')
$ErrorActionPreference = 'Stop'
$runRoot=[IO.Path]::GetFullPath($RunRoot)
$resultPath = "$runRoot/tf_m1_write_v01.result.json"
Start-Transcript -Path "$runRoot/tf_m1_write_v01.log" -Force
try {
    $partition = @(Get-Partition -DriveLetter G)
    if ($partition.Count -ne 1 -or $partition[0].DiskNumber -ne 2) { throw 'G: no longer maps uniquely to disk 2.' }
    $disk = Get-Disk -Number 2
    if ($disk.BusType -ne 'USB' -or $disk.SerialNumber.Trim() -ne '121220160204' -or $disk.Size -ne 15931539456 -or $disk.IsBoot -or $disk.IsSystem) { throw 'Disk identity does not match authorized TF card.' }
    if (@(Get-Partition -DiskNumber 2).Count -ne 1) { throw 'Unexpected extra partitions on authorized card.' }
    $imagePath = (Join-Path $runRoot 'm1_640_demo_v01_lba4096_payload.bin')
    $expectedHash = 'B8D40D1D56F44D895754D12E4C217E0AAC0D6716B933F81DE31DCED661AD4EFE'
    if ((Get-FileHash -LiteralPath $imagePath -Algorithm SHA256).Hash -ne $expectedHash) { throw 'Image hash mismatch.' }
    if ((Get-Item -LiteralPath $imagePath).Length -ne 5937152) { throw 'Unexpected image length.' }
    $disk | Select-Object Number,BusType,SerialNumber,Size,IsBoot,IsSystem | Format-List
    Add-Type -TypeDefinition @"
using System;
using System.IO;
using System.ComponentModel;
using System.Runtime.InteropServices;
using Microsoft.Win32.SafeHandles;
public static class TfM1Once {
    [DllImport("kernel32.dll", CharSet=CharSet.Unicode, SetLastError=true)]
    static extern SafeFileHandle CreateFile(string name, uint access, uint share, IntPtr security, uint creation, uint flags, IntPtr template);
    [DllImport("kernel32.dll", SetLastError=true)]
    static extern bool DeviceIoControl(SafeFileHandle handle, uint code, IntPtr input, uint inputSize, byte[] output, uint outputSize, out uint returned, IntPtr overlapped);
    static void Control(SafeFileHandle handle, uint code) {
        uint count;
        if (!DeviceIoControl(handle, code, IntPtr.Zero, 0, null, 0, out count, IntPtr.Zero)) throw new Win32Exception(Marshal.GetLastWin32Error());
    }
    static uint DiskNumber(SafeFileHandle handle) {
        byte[] data = new byte[12]; uint count;
        if (!DeviceIoControl(handle, 0x002D1080, IntPtr.Zero, 0, data, 12, out count, IntPtr.Zero)) throw new Win32Exception(Marshal.GetLastWin32Error());
        if (count < 12) throw new IOException("Incomplete device identity");
        return BitConverter.ToUInt32(data, 4);
    }
    static byte[] ReadRange(FileStream stream, int length) {
        byte[] data = new byte[length]; int offset=0; stream.Position=0;
        while (offset < length) { int n=stream.Read(data,offset,length-offset); if(n==0)throw new EndOfStreamException(); offset+=n; }
        return data;
    }
    public static void WriteAndVerify(string imagePath, string backupPath, string readbackPath) {
        byte[] image=File.ReadAllBytes(imagePath);
        if(image.Length!=5937152 || image.Length%512!=0)throw new IOException("Unexpected image size");
        using(SafeFileHandle volume=CreateFile(@"\\.\G:",0xC0000000,3,IntPtr.Zero,3,0,IntPtr.Zero)) {
            if(volume.IsInvalid)throw new Win32Exception(Marshal.GetLastWin32Error());
            if(DiskNumber(volume)!=2)throw new IOException("Volume disk identity mismatch");
            Control(volume,0x00090018);
            try {
                Control(volume,0x00090020);
                using(SafeFileHandle physical=CreateFile(@"\\.\PhysicalDrive2",0xC0000000,3,IntPtr.Zero,3,0,IntPtr.Zero)) {
                    if(physical.IsInvalid)throw new Win32Exception(Marshal.GetLastWin32Error());
                    if(DiskNumber(physical)!=2)throw new IOException("Physical disk identity mismatch");
                    using(FileStream stream=new FileStream(physical,FileAccess.ReadWrite,4096,false)) {
                        File.WriteAllBytes(backupPath,ReadRange(stream,8388608));
                        stream.Position=2097152; stream.Write(image,0,image.Length); stream.Flush(true);
                        byte[] all=ReadRange(stream,8388608);
                        byte[] actual=new byte[image.Length]; Array.Copy(all,2097152,actual,0,image.Length);
                        File.WriteAllBytes(readbackPath,actual);
                        for(int i=0;i<image.Length;i++)if(actual[i]!=image[i])throw new IOException("Readback mismatch at byte "+i);
                    }
                }
            } finally { Control(volume,0x0009001C); }
        }
    }
}
"@
    $backupPath = "$runRoot/tf_original_first8MiB.bin"
    if (Test-Path -LiteralPath $backupPath) { throw 'Backup already exists; refusing accidental repeat write.' }
    $readbackPath = "$runRoot/tf_written_readback_5937152_bytes.img"
    [TfM1Once]::WriteAndVerify($imagePath,$backupPath,$readbackPath)
    $actualHash = (Get-FileHash -LiteralPath $readbackPath -Algorithm SHA256).Hash
    if ($actualHash -ne $expectedHash) { throw 'Readback SHA256 mismatch.' }
    $result = @{Status='PASS_WRITE_AND_FULL_READBACK'; DiskNumber=2; SerialNumber='121220160204'; Bytes=5937152; Lba=4096; Sha256=$actualHash; CompletedAt=(Get-Date -Format o)}
    $result | ConvertTo-Json | Set-Content -LiteralPath $resultPath -Encoding UTF8
    $result | Format-List
} catch {
    $_ | Out-String | Write-Output
    @{Status='FAILED'; Error=$_.Exception.Message; CompletedAt=(Get-Date -Format o)} | ConvertTo-Json | Set-Content -LiteralPath $resultPath -Encoding UTF8
} finally { Stop-Transcript }
