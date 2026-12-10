param(
    [string]$Image = (Join-Path $PSScriptRoot 'TF_playback.img'),
    [ValidatePattern('^[A-Za-z]$')][string]$Drive,
    [string]$BackupDirectory,
    [switch]$Write
)
$ErrorActionPreference = 'Stop'
$imagePath = (Resolve-Path -LiteralPath $Image).Path
$metadata = Get-Content -LiteralPath (Join-Path $PSScriptRoot 'regions.json') -Raw | ConvertFrom-Json
$expected = [IO.File]::ReadAllText($imagePath + '.sha256').Trim()
if ($expected -notmatch '^[0-9a-fA-F]{64}$' -or
    (Get-Item -LiteralPath $imagePath).Length -ne $metadata.image_bytes -or
    (Get-FileHash -LiteralPath $imagePath -Algorithm SHA256).Hash -ne $expected) {
    throw 'Image length or SHA256 mismatch. Rebuild the image before writing.'
}

# This class is also compiled by the default offline validation command.
Add-Type -TypeDefinition @'
using System;
using System.ComponentModel;
using System.IO;
using System.Runtime.InteropServices;
using System.Security.Cryptography;
using Microsoft.Win32.SafeHandles;

public static class PlaybackTfWriter {
    [DllImport("kernel32.dll", CharSet=CharSet.Unicode, SetLastError=true)]
    static extern SafeFileHandle CreateFile(string path, uint access, uint share,
        IntPtr security, uint creation, uint flags, IntPtr template);
    [DllImport("kernel32.dll", SetLastError=true)]
    static extern bool DeviceIoControl(SafeFileHandle handle, uint code, IntPtr input,
        uint inputLength, byte[] output, uint outputLength, out uint returned, IntPtr overlap);

    static void Control(SafeFileHandle handle, uint code) {
        uint returned;
        if (!DeviceIoControl(handle, code, IntPtr.Zero, 0, null, 0, out returned, IntPtr.Zero))
            throw new Win32Exception(Marshal.GetLastWin32Error());
    }

    static void CheckIdentity(SafeFileHandle handle, int diskNumber) {
        byte[] result = new byte[12];
        uint returned;
        if (handle.IsInvalid || !DeviceIoControl(handle, 0x002D1080, IntPtr.Zero, 0,
                result, 12, out returned, IntPtr.Zero) || returned < 12 ||
                BitConverter.ToUInt32(result, 4) != diskNumber)
            throw new IOException("Opened handle does not match the selected disk.");
    }

    static string HashPrefix(Stream stream, long bytes) {
        stream.Position = 0;
        byte[] buffer = new byte[1048576];
        using (var hash = SHA256.Create()) {
            while (bytes > 0) {
                int count = stream.Read(buffer, 0, (int)Math.Min(buffer.Length, bytes));
                if (count == 0) throw new EndOfStreamException();
                hash.TransformBlock(buffer, 0, count, buffer, 0);
                bytes -= count;
            }
            hash.TransformFinalBlock(new byte[0], 0, 0);
            return BitConverter.ToString(hash.Hash).Replace("-", "").ToLowerInvariant();
        }
    }

    static void CopyPrefix(Stream source, Stream target, long bytes) {
        source.Position = 0;
        target.Position = 0;
        byte[] buffer = new byte[1048576];
        while (bytes > 0) {
            int count = source.Read(buffer, 0, (int)Math.Min(buffer.Length, bytes));
            if (count == 0) throw new EndOfStreamException();
            target.Write(buffer, 0, count);
            bytes -= count;
        }
    }

    public static void Execute(string imagePath, string backupDirectory, string drive, int diskNumber, string expectedHash) {
        using (var volume = CreateFile(@"\\.\" + drive + ":", 0xC0000000, 3,
                IntPtr.Zero, 3, 0, IntPtr.Zero)) {
            CheckIdentity(volume, diskNumber);
            Control(volume, 0x00090018);
            try {
                Control(volume, 0x00090020);
                using (var handle = CreateFile(@"\\.\PhysicalDrive" + diskNumber, 0xC0000000, 3,
                        IntPtr.Zero, 3, 0, IntPtr.Zero)) {
                    CheckIdentity(handle, diskNumber);
                    using (var disk = new FileStream(handle, FileAccess.ReadWrite, 1048576, false))
                    using (var image = new FileStream(imagePath, FileMode.Open, FileAccess.Read, FileShare.Read)) {
                        long bytes = image.Length;
                        if (HashPrefix(image, bytes) != expectedHash)
                            throw new IOException("Image changed after validation. Card was not written.");
                        string backupPath = Path.Combine(backupDirectory, "before.img");
                        Console.WriteLine("Backing up the complete affected card region...");
                        using (var backup = new FileStream(backupPath, FileMode.CreateNew, FileAccess.ReadWrite)) {
                            CopyPrefix(disk, backup, bytes);
                            backup.Flush(true);
                            string oldHash = HashPrefix(backup, bytes);
                            if (HashPrefix(disk, bytes) != oldHash)
                                throw new IOException("Backup readback failed. Card was not written.");
                            File.WriteAllText(backupPath + ".sha256", oldHash + Environment.NewLine);
                        }
                        Console.WriteLine("Writing the playback image...");
                        CopyPrefix(image, disk, bytes);
                        disk.Flush(true);
                        Console.WriteLine("Reading back every written byte...");
                        if (HashPrefix(disk, bytes) != HashPrefix(image, bytes))
                            throw new IOException("Card readback mismatch. Keep the backup for recovery.");
                    }
                }
            } finally {
                Control(volume, 0x0009001C);
            }
        }
    }
}
'@

if (!$Write) {
    Write-Output "OFFLINE PASS. Image SHA256 $expected. Add -Drive G -BackupDirectory <new-local-folder> -Write to write a card."
    return
}
if (!$Drive -or !$BackupDirectory) { throw 'Writing requires Drive and a new BackupDirectory.' }
$principal = New-Object Security.Principal.WindowsPrincipal([Security.Principal.WindowsIdentity]::GetCurrent())
if (!$principal.IsInRole([Security.Principal.WindowsBuiltInRole]::Administrator)) {
    throw 'Run PowerShell as administrator to write a TF card.'
}
$partitions = @(Get-Partition -DriveLetter $Drive)
if ($partitions.Count -ne 1) { throw 'Select one TF volume by its drive letter.' }
$disk = Get-Disk -Number $partitions[0].DiskNumber
$mounted = @(Get-Partition -DiskNumber $disk.Number | Where-Object { $_.DriveLetter })
if ($disk.IsBoot -or $disk.IsSystem -or $disk.BusType -ne 'USB' -or
    $disk.IsOffline -or $disk.IsReadOnly -or $mounted.Count -ne 1 -or
    $disk.Size -lt $metadata.image_bytes) {
    throw 'Target must be a writable USB TF reader with one mounted volume and sufficient capacity.'
}
$backupPath = [IO.Path]::GetFullPath($BackupDirectory)
if ([IO.Path]::GetPathRoot($imagePath) -ieq ($Drive + ':\') -or
    [IO.Path]::GetPathRoot($backupPath) -ieq ($Drive + ':\')) {
    throw 'Keep the image and backup on the computer, outside the selected TF card.'
}
New-Item -ItemType Directory -Path $backupPath -ErrorAction Stop | Out-Null
@{Drive=$Drive;Disk=$disk.Number;Serial=$disk.SerialNumber;Size=$disk.Size;ImageSHA256=$expected} |
    ConvertTo-Json | Set-Content -LiteralPath (Join-Path $backupPath 'target.json') -Encoding UTF8
[PlaybackTfWriter]::Execute($imagePath, $backupPath, $Drive.ToUpperInvariant(), $disk.Number, $expected.ToLowerInvariant())
@{Result='WRITE_AND_FULL_READBACK_PASS';SHA256=$expected;Bytes=$metadata.image_bytes} |
    ConvertTo-Json | Set-Content -LiteralPath (Join-Path $backupPath 'receipt.json') -Encoding UTF8
Write-Output 'TF playback image written and fully verified.'
