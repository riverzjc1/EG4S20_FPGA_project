param(
    [string]$RunRoot=('E:/FPGA_Sim/m5_'+(Get-Date -Format 'yyyyMMdd_HHmmss')),
    [string]$ModelSim='E:/modeltech64_10.4/win64/vsim.exe',
    [switch]$SkipSpi
)
$ErrorActionPreference='Stop'
if($RunRoot -match '[^\x00-\x7F]' -or $RunRoot.Contains(' ')){throw 'ASCII run path required'}
if(Test-Path -LiteralPath $RunRoot){throw 'Choose a fresh run directory'}
$project=Split-Path $PSScriptRoot -Parent
New-Item -ItemType Directory -Path $RunRoot | Out-Null
$inputs=@($PSCommandPath)
foreach($name in @('m2v_animation_clock','m2v_animation_loader','m2v_sector_arbiter')){
    $src=Join-Path $project "src/hdl/$name.v"
    Copy-Item -LiteralPath $src -Destination $RunRoot;$inputs+=$src
}
$src=Join-Path $project 'src/sim/tb_m2v_m5_sequence.sv'
Copy-Item -LiteralPath $src -Destination $RunRoot;$inputs+=$src
$src=Join-Path $project 'src/sim/tb_m2v_song02_loader.sv'
Copy-Item -LiteralPath $src -Destination $RunRoot;$inputs+=$src
$src=Join-Path $project 'src/sim/tb_m2v_watch_arbiter.sv'
Copy-Item -LiteralPath $src -Destination $RunRoot;$inputs+=$src
$inputs | ForEach-Object {Get-FileHash -LiteralPath $_} | Select-Object Path,Hash | Export-Csv (Join-Path $RunRoot 'sources-sha256.csv') -NoTypeInformation
Push-Location $RunRoot
try{
    foreach($loop in @(1,0)){
        @('onerror {quit -code 1 -force}','onbreak {quit -code 1 -force}',
          'if {[file exists work]} {vdel -lib work -all}','vlib work',
          'vlog m2v_animation_clock.v m2v_animation_loader.v',
          'vlog -sv tb_m2v_m5_sequence.sv',
          "vsim -t ps -gLOOP=$loop work.tb_m2v_m5_sequence",'run -all','quit -code 0 -force') | Set-Content "loop$loop.do" -Encoding ascii
        & $ModelSim -c -l "loop$loop.log" -do "loop$loop.do" | Out-Null
        $log=Get-Content "loop$loop.log" -Raw
        if($LASTEXITCODE -ne 0 -or $log -notmatch 'PASS: M5 sequence' -or $log -match '\*\* (Warning|Error|Fatal)'){throw 'M5 sequence failed'}
        Select-String "loop$loop.log" -Pattern 'PASS:' | ForEach-Object {$_.Line}
    }
    @('onerror {quit -code 1 -force}','onbreak {quit -code 1 -force}',
      'vlog -sv tb_m2v_song02_loader.sv','vsim -t ps work.tb_m2v_song02_loader',
      'run -all','quit -code 0 -force') | Set-Content 'song02_loader.do' -Encoding ascii
    & $ModelSim -c -l 'song02_loader.log' -do 'song02_loader.do' | Out-Null
    $log=Get-Content 'song02_loader.log' -Raw
    if($LASTEXITCODE -ne 0 -or $log -notmatch 'PASS: Song02' -or $log -match '\*\* (Warning|Error|Fatal)'){throw 'Song02 dynamic static loader failed'}
    Select-String 'song02_loader.log' -Pattern 'PASS:' | ForEach-Object {$_.Line}
    @('onerror {quit -code 1 -force}','onbreak {quit -code 1 -force}',
      'vlog m2v_sector_arbiter.v','vlog -sv tb_m2v_watch_arbiter.sv','vsim -t ps work.tb_m2v_watch_arbiter',
      'run -all','quit -code 0 -force') | Set-Content 'watch_arbiter.do' -Encoding ascii
    & $ModelSim -c -l 'watch_arbiter.log' -do 'watch_arbiter.do' | Out-Null
    $log=Get-Content 'watch_arbiter.log' -Raw
    if($LASTEXITCODE -ne 0 -or $log -notmatch 'PASS: WATCH' -or $log -match '\*\* (Warning|Error|Fatal)'){throw 'WATCH sector arbiter failed'}
    Select-String 'watch_arbiter.log' -Pattern 'PASS:' | ForEach-Object {$_.Line}
}finally{Pop-Location}
if(!$SkipSpi){& (Join-Path $PSScriptRoot 'run_s4_validation.ps1') -RunRoot (Join-Path $RunRoot 'spi') -Cases m5_media,m5_audio}
@{Unit='PASS';Spi=if($SkipSpi){'NOT_RUN'}else{'PASS'};Scope='RTL fixtures, physical card throughput/board animation pending'} | ConvertTo-Json | Set-Content (Join-Path $RunRoot 'summary.json') -Encoding utf8
