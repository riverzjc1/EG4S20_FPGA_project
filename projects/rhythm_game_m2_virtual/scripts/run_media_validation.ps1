param(
    [string]$RunRoot = ('E:\FPGA_Sim\media_validation_' + (Get-Date -Format 'yyyyMMdd_HHmmss')),
    [string]$ModelSim = 'E:\modeltech64_10.4\win64\vsim.exe',
    [string]$OfficialRoot = 'E:\FPGA_Sim\hx4s20_official_2026',
    [switch]$SkipBaseline
)
$ErrorActionPreference = 'Stop'
$projectsRoot = Split-Path (Split-Path $PSScriptRoot -Parent) -Parent
$RunRoot = [IO.Path]::GetFullPath($RunRoot)
if ($RunRoot -match '[^\x00-\x7F]') { throw 'ModelSim run path must be ASCII.' }
if (Test-Path -LiteralPath $RunRoot) { throw 'Choose a NEW run directory; existing data will not be overwritten.' }
if (!(Test-Path -LiteralPath $ModelSim)) { throw "ModelSim missing: $ModelSim" }
$sd = Join-Path $OfficialRoot 'lab_ex4_tf\src\user_source\hdl_source\SD'
$audio = Join-Path $OfficialRoot 'lab_ex5_i2s\src\user_source\hdl_source'
foreach ($path in @($sd, $audio)) {
    if (!(Test-Path -LiteralPath $path)) { throw "Official RTL missing: $path" }
    if ($path -match '[^\x00-\x7F]' -or $path.Contains(' ')) { throw 'Official RTL path must be ASCII without spaces.' }
}
New-Item -ItemType Directory -Path $RunRoot | Out-Null
foreach ($name in @('rhythm_game_mvp','rhythm_game_m2_virtual','official_example_validation')) {
    $dest = Join-Path $RunRoot $name
    New-Item -ItemType Directory -Path $dest | Out-Null
    foreach ($part in @('src','assets')) {
        $source = Join-Path (Join-Path $projectsRoot $name) $part
        if (Test-Path -LiteralPath $source) { Copy-Item -LiteralPath $source -Destination $dest -Recurse }
    }
}
$oldSd = $env:OFFICIAL_SD_DIR
$oldAudio = $env:OFFICIAL_AUDIO_DIR
$oldTop = $env:MEDIA_TEST_TOP
$env:OFFICIAL_SD_DIR = $sd.Replace('\','/')
$env:OFFICIAL_AUDIO_DIR = $audio.Replace('\','/')
$simPath = Join-Path $RunRoot 'rhythm_game_m2_virtual\src\sim'
New-Item -ItemType Directory -Path (Join-Path $simPath 'artifacts') | Out-Null
$cases = @(
    @{Name='sd_spi'; Top='tb_m2v_sd_spi'; Do='run_media_validation.do'},
    @{Name='media_path'; Top='tb_m2v_media_path'; Do='run_media_validation.do'},
    @{Name='timing720'; Top='tb_m2v_720_timing'; Do='run_media_validation.do'},
    @{Name='official_audio'; Top=''; Do='run_official_audio.do'}
)
if (!$SkipBaseline) {
    foreach ($name in @('framebuffer','ui_overlay','pcm_sequence','ui_snapshot','m1_snapshot_integration','virtual_top')) {
        $cases += @{Name=$name; Top=''; Do="run_m2v_$name.do"}
    }
}
Push-Location $simPath
try {
    foreach ($case in $cases) {
        $env:MEDIA_TEST_TOP = $case.Top
        # Each case is a new process: a Verilog $finish must not skip later cases.
        $log = Join-Path $simPath ($case.Name + '.log')
        & $ModelSim -c -l $log -do $case.Do | Out-Null
        $exitCode = $LASTEXITCODE
        $result = Get-Content -LiteralPath $log -Raw
        if ($exitCode -ne 0 -or $result -notmatch 'PASS:' -or $result -match '\*\* (Fatal|Error)|FAIL:') {
            throw "FAILED: $($case.Name), exit=$exitCode; see $log"
        }
        Write-Output "PASS $($case.Name)"
        Select-String -LiteralPath $log -Pattern 'PASS:|\*\* Warning' | ForEach-Object { $_.Line }
    }
    Write-Output "All requested cases passed. Logs and artifacts: $simPath"
} finally {
    Pop-Location
    $env:OFFICIAL_SD_DIR = $oldSd
    $env:OFFICIAL_AUDIO_DIR = $oldAudio
    $env:MEDIA_TEST_TOP = $oldTop
}
