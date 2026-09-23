param(
    [string]$BmpPath = (Join-Path (Split-Path $PSScriptRoot -Parent) 'assets/card_image_0.bmp'),
    [string]$OutputDir = ('E:\FPGA_Sim\board_media_' + (Get-Date -Format 'yyyyMMdd_HHmmss'))
)
$ErrorActionPreference = 'Stop'
$bmp = [IO.Path]::GetFullPath($BmpPath)
$out = [IO.Path]::GetFullPath($OutputDir)
if (!(Test-Path -LiteralPath $bmp -PathType Leaf)) { throw "BMP missing: $bmp" }
if (Test-Path -LiteralPath $out) { throw "Output directory exists: $out" }
$data = [IO.File]::ReadAllBytes($bmp)
if ($data.Length -lt 54 -or [Text.Encoding]::ASCII.GetString($data,0,2) -ne 'BM') { throw 'Not a BMP file' }
$declared = [BitConverter]::ToUInt32($data,2)
$offset = [BitConverter]::ToUInt32($data,10)
$width = [BitConverter]::ToInt32($data,18)
$height = [BitConverter]::ToInt32($data,22)
$planes = [BitConverter]::ToUInt16($data,26)
$bits = [BitConverter]::ToUInt16($data,28)
$compression = [BitConverter]::ToUInt32($data,30)
if ($width -ne 640 -or $height -ne 480 -or $planes -ne 1 -or $bits -ne 24 -or $compression -ne 0 -or
    $offset -ne 54 -or $declared -ne $data.Length -or $data.Length -ne 921654) {
    throw 'Expected an uncompressed, bottom-up 640x480 RGB888 BMP with a 54-byte header'
}
$sectors = [int][Math]::Ceiling($data.Length / 512.0)
$image = [byte[]]::new($sectors * 512)
[Array]::Copy($data,$image,$data.Length)
New-Item -ItemType Directory -Path $out | Out-Null
$target = Join-Path $out 'hx4s20c_lba0_bmp_test.img'
[IO.File]::WriteAllBytes($target,$image)
$readback = [IO.File]::ReadAllBytes($target)
if ($readback.Length -ne $image.Length) { throw 'Image length verification failed' }
for ($i=0; $i -lt $data.Length; $i++) {
    if ($readback[$i] -ne $data[$i]) { throw "Image data mismatch at byte $i" }
}
for ($i=$data.Length; $i -lt $readback.Length; $i++) {
    if ($readback[$i] -ne 0) { throw "Nonzero padding at byte $i" }
}
$manifest = [ordered]@{
    purpose = 'Dedicated test TF card, raw LBA 0 BMP for m2v_board_smoke_top'
    inputBmp = $bmp
    inputSha256 = (Get-FileHash -LiteralPath $bmp -Algorithm SHA256).Hash
    outputImage = $target
    outputSha256 = (Get-FileHash -LiteralPath $target -Algorithm SHA256).Hash
    lba = 0
    bytes = $image.Length
    sectors = $sectors
    width = $width
    height = $height
    bitsPerPixel = $bits
    warning = 'Writing this raw image to a whole TF card overwrites its partition table and existing data; never use a card containing files to keep.'
}
$manifest | ConvertTo-Json | Set-Content -LiteralPath (Join-Path $out 'manifest.json') -Encoding utf8
Write-Output "Prepared $target ($($image.Length) bytes, $sectors sectors)"
Write-Output "SHA256 $($manifest.outputSha256)"
Write-Output $manifest.warning
