param(
    [string]$RunRoot = ('E:\FPGA_Sim\sdram_framebuffer_' + (Get-Date -Format 'yyyyMMdd_HHmmss')),
    [string]$ModelSim = 'E:\modeltech64_10.4\win64\vsim.exe',
    [string]$OfficialHdl = 'E:\FPGA_Sim\hx4s20_official_2026\lab_ex5_i2s\src\user_source\hdl_source',
    [string]$ReferenceModel = 'E:\FPGA_Sim\vendor_reference\APUG011_v1_2\source_code\model\IS42s32200.v',
    [switch]$Overstall,
    [switch]$ControllerAutoRefresh,
    [switch]$GameOverlay,
    [switch]$Board50,
    [switch]$BackRewrite
)
$ErrorActionPreference = 'Stop'
$RunRoot = [IO.Path]::GetFullPath($RunRoot)
if ($RunRoot -match '[^\x00-\x7F]' -or $RunRoot.Contains(' ')) { throw 'Use an ASCII run path without spaces.' }
if (Test-Path -LiteralPath $RunRoot) { throw 'Run directory exists; choose a new directory.' }
foreach ($path in @($ModelSim,$OfficialHdl,$ReferenceModel)) {
    if (!(Test-Path -LiteralPath $path)) { throw "Dependency missing: $path" }
    if ($path -match '[^\x00-\x7F]' -or $path.Contains(' ')) { throw 'ModelSim dependencies need ASCII paths without spaces.' }
}
$project = Split-Path $PSScriptRoot -Parent
$projects = Split-Path $project -Parent
$sim = Join-Path $RunRoot 'td_project'
$inc = Join-Path $RunRoot 'user_source\hdl_source\include'
New-Item -ItemType Directory -Path $sim,$inc | Out-Null
Copy-Item -LiteralPath (Join-Path $project 'assets') -Destination $RunRoot -Recurse
$sources = @()
foreach ($file in @('sdr_init_ref.enc.v','sdr_wrrd.enc.v','sdr_as_ram.enc.v')) {
    $source = Join-Path $OfficialHdl ('include\'+$file)
    Copy-Item -LiteralPath $source -Destination $inc
    $sources += Get-FileHash -LiteralPath $source
}
$overlay=Join-Path $projects 'official_example_validation\src\hdl\sdram\global_def.v'
if($Board50){$overlay=Join-Path $project 'src/board/global_def.v'}
Copy-Item -LiteralPath $overlay -Destination $inc
$sources += Get-FileHash -LiteralPath $overlay
foreach ($file in @('src\hdl\m2v_sdram_framebuffer.v','src\sim\tb_m2v_sdram_framebuffer.sv','src\sim\run_m2v_sdram_framebuffer.do')) {
    $source=Join-Path $project $file
    Copy-Item -LiteralPath $source -Destination $sim
    $sources += Get-FileHash -LiteralPath $source
}
foreach ($file in @('SD\bmp_read.v','SD\color_bar.v','SD\video_define.v','IP\afifo_16_32_256.v','IP\afifo_32_16_256.v')) {
    $sources += Get-FileHash -LiteralPath (Join-Path $OfficialHdl $file)
}
if($GameOverlay){
    foreach($relative in @('rhythm_game_mvp\src\hdl\rhythm_game_core.v','rhythm_game_mvp\src\hdl\rhythm_m2_ui_controller.v','rhythm_game_mvp\src\hdl\rhythm_renderer.v','rhythm_game_mvp\src\hdl\rhythm_m2_ui_renderer.v','audio_visualizer_prototype\src\hdl\pcm_spectrum_4band.v')){
        $source=Join-Path $projects $relative
        Copy-Item -LiteralPath $source -Destination $sim
        $sources+=Get-FileHash -LiteralPath $source
    }
    foreach($name in @('m2v_pcm_sequence','m2v_ui_snapshot','m2v_music_energy','m2v_music_visual','m2v_ui_compositor','m2v_chart_rom','m2v_song_game','m2v_game_scene')){
        $source=Join-Path $project "src\hdl\$name.v"
        Copy-Item -LiteralPath $source -Destination $sim
        $sources+=Get-FileHash -LiteralPath $source
    }
}
$sources += Get-FileHash -LiteralPath $ReferenceModel
$sources += Get-ChildItem -LiteralPath (Join-Path $project 'assets') -File | Get-FileHash
$sources | Select-Object Path,Hash | Export-Csv -LiteralPath (Join-Path $RunRoot 'sources-sha256.csv') -NoTypeInformation
@{ClockMHz=@{Write=50;Memory=$(if($Board50){50}else{125});Pixel=25}; SdramPhaseNs=$(if($Board50){8}else{6}); CorrectedRefreshMacro=$true; ManualRefresh=(!$ControllerAutoRefresh); Overstall=[bool]$Overstall; BackRewrite=[bool]$BackRewrite; GameOverlay=[bool]$GameOverlay; GameTimebaseParameterHz=960000; RunRoot=$RunRoot} | ConvertTo-Json -Depth 3 | Set-Content -LiteralPath (Join-Path $RunRoot 'configuration.json') -Encoding utf8
$oldOfficial=$env:S2_OFFICIAL_HDL
$oldModel=$env:SDRAM_REFERENCE_MODEL
$oldArgs=$env:S2_EXTRA_ARGS
$oldRefresh=$env:S2_MANUAL_REFRESH
$oldOverlay=$env:S3_GAME_OVERLAY
$env:S3_GAME_OVERLAY=if($GameOverlay){'1'}else{'0'}
$env:S2_OFFICIAL_HDL=$OfficialHdl.Replace('\','/')
$env:SDRAM_REFERENCE_MODEL=$ReferenceModel.Replace('\','/')
$env:S2_EXTRA_ARGS=if($Overstall){'+overstall'}else{''}
if($Board50){$env:S2_EXTRA_ARGS+=' -gSDRAM_CLK_HZ=50000000'}
if($BackRewrite){$env:S2_EXTRA_ARGS+=' -gBACK_REWRITE=1'}
$env:S2_MANUAL_REFRESH=if($ControllerAutoRefresh){'0'}else{'1'}
Push-Location $sim
try {
    & $ModelSim -c -l framebuffer.log -do run_m2v_sdram_framebuffer.do | Out-Null
    $exitCode=$LASTEXITCODE
    $log=Get-Content -LiteralPath 'framebuffer.log' -Raw
    if($GameOverlay -and $log -notmatch 'PASS: S3 real SDRAM OSD'){throw "S3 SDRAM overlay failed: $sim\framebuffer.log"}
    Select-String -LiteralPath 'framebuffer.log' -Pattern 'PASS:|INFO:|\*\* Warning|\*\* Fatal|ERROR:|violation' | ForEach-Object {$_.Line}
    # Vendor FIFO's disabled B-write input and unused A-read output are omitted
    # by its generator. Preserve exactly these diagnostics, not blanket TFMPC.
    $fifoWarning='IP/afifo_(16_32|32_16)_256\.v\(231\): \(vopt-(2685|2718)\).*(' +
        "Too few port connections for 'ram_inst'\.  Expected 16, found 14|Missing connection for port '(dib|doa)')"
    $unexpectedWarnings=@($log -split "`r?`n" | Where-Object {
        $_ -match '\*\* Warning:' -and $_ -notmatch '\((vlog|vopt)-2121\)' -and $_ -notmatch $fifoWarning
    })
    if($exitCode -ne 0 -or $log -notmatch 'PASS: real SDRAM framebuffer' -or $log -match '\*\* (Error|Fatal)|ERROR:|FAIL:|violation' -or $unexpectedWarnings.Count -gt 0) {
        throw "SDRAM framebuffer failed: $sim\framebuffer.log"
    }
    Write-Output "SDRAM framebuffer passed: $sim\framebuffer.log"
} finally {
    Pop-Location
    $env:S2_OFFICIAL_HDL=$oldOfficial
    $env:SDRAM_REFERENCE_MODEL=$oldModel
    $env:S2_EXTRA_ARGS=$oldArgs
    $env:S2_MANUAL_REFRESH=$oldRefresh
    $env:S3_GAME_OVERLAY=$oldOverlay
}
