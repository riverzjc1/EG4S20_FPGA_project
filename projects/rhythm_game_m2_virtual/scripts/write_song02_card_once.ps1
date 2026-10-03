# Only the card explicitly authorized on 2026-10-04 (serial/size/G: guarded).
# Run elevated; backup 26 MiB before adding Song02 background/audio; preserve every other byte.
param([string]$RunRoot='E:/FPGA_Sim/song02_card_media_20261004_01')
$ErrorActionPreference = 'Stop'
$runRoot=[IO.Path]::GetFullPath($RunRoot)
$resultPath = "$runRoot/tf_song02_write_v01.result.json"
Start-Transcript -Path "$runRoot/tf_song02_write_v01.log" -Force
try {
    $partition = @(Get-Partition -DriveLetter G)
    if ($partition.Count -ne 1 -or $partition[0].DiskNumber -ne 2) { throw 'G: no longer maps uniquely to disk 2.' }
    $disk = Get-Disk -Number 2
    if ($disk.BusType -ne 'USB' -or $disk.SerialNumber.Trim() -ne '121220160204' -or $disk.Size -ne 15931539456 -or $disk.IsBoot -or $disk.IsSystem) { throw 'Disk identity does not match authorized TF card.' }
    if (@(Get-Partition -DiskNumber 2).Count -ne 1) { throw 'Unexpected extra partitions on authorized card.' }
    $backgroundPath = (Join-Path $runRoot 'background_lba24576.bin')
    $audioPath = (Join-Path $runRoot 'audio_lba32768.bin')
    $backgroundHash = '7B323E954F374DAFDFCD6C0510CADE459FE3ABDAF919CE418C3E55288768414E'
    $audioHash = '2BBDD517896EB9A7E9FDB96F0F4A391306154E396DAB351BF8E9DC2158E9F30D'
    if ((Get-FileHash -LiteralPath $backgroundPath).Hash -ne $backgroundHash -or (Get-Item -LiteralPath $backgroundPath).Length -ne 922112) { throw 'Background payload mismatch.' }
    if ((Get-FileHash -LiteralPath $audioPath).Hash -ne $audioHash -or (Get-Item -LiteralPath $audioPath).Length -ne 8640000) { throw 'Audio payload mismatch.' }
    $disk | Select-Object Number,BusType,SerialNumber,Size,IsBoot,IsSystem | Format-List
    Add-Type -TypeDefinition @"
using System;
using System.IO;
using System.ComponentModel;
using System.Runtime.InteropServices;
using Microsoft.Win32.SafeHandles;
public static class TfSong02Once {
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
    public static void WriteAndVerify(string backgroundPath, string audioPath, string backupPath, string readbackPath) {
        byte[] background=File.ReadAllBytes(backgroundPath),audio=File.ReadAllBytes(audioPath);
        if(background.Length!=922112 || audio.Length!=8640000)throw new IOException("Unexpected payload size");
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
                        byte[] original=ReadRange(stream,27262976); File.WriteAllBytes(backupPath,original);
                        stream.Position=12582912;stream.Write(background,0,background.Length);
                        stream.Position=16777216;stream.Write(audio,0,audio.Length);stream.Flush(true);
                        byte[] all=ReadRange(stream,27262976);File.WriteAllBytes(readbackPath,all);
                        for(int k=0;k<all.Length;k++) {
                            byte expected=(k>=12582912 && k<12582912+background.Length) ? background[k-12582912] :
                                (k>=16777216 && k<16777216+audio.Length) ? audio[k-16777216] : original[k];
                            if(all[k]!=expected)throw new IOException("Readback/preserved-region mismatch at byte "+k);
                        }
                    }
                }
            } finally { Control(volume,0x0009001C); }
        }
    }
}
"@
    $backupPath = "$runRoot/tf_before_song02_first26MiB.bin"
    if (Test-Path -LiteralPath $backupPath) { throw 'Backup already exists; refusing accidental repeat write.' }
    $readbackPath = "$runRoot/tf_after_song02_first26MiB.img"
    [TfSong02Once]::WriteAndVerify($backgroundPath,$audioPath,$backupPath,$readbackPath)
    $actualHash = (Get-FileHash -LiteralPath $readbackPath -Algorithm SHA256).Hash
    # C# compared every byte: both payload windows and every untouched byte in 26MiB.
    $result = @{Status='PASS_WRITE_AND_FULL_READBACK'; DiskNumber=2; SerialNumber='121220160204'; BackgroundLba=24576; BackgroundBytes=922112; AudioLba=32768; AudioBytes=8640000; UntouchedRegions='PASS byte-for-byte'; Readback26MiBSha256=$actualHash; CompletedAt=(Get-Date -Format o)}
    $result | ConvertTo-Json | Set-Content -LiteralPath $resultPath -Encoding UTF8
    $result | Format-List
} catch {
    $_ | Out-String | Write-Output
    @{Status='FAILED'; Error=$_.Exception.Message; CompletedAt=(Get-Date -Format o)} | ConvertTo-Json | Set-Content -LiteralPath $resultPath -Encoding UTF8
} finally { Stop-Transcript }
