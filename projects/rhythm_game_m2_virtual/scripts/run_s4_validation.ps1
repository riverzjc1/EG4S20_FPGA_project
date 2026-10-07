param(
    [string]$RunRoot=('E:\FPGA_Sim\s4_' + (Get-Date -Format 'yyyyMMdd_HHmmss')),
    [string]$ModelSim='E:\modeltech64_10.4\win64\vsim.exe',
    [string]$OfficialHdl='E:\FPGA_Sim\hx4s20_official_2026\lab_ex5_i2s\src\user_source\hdl_source',
    [string]$EgLibrary='E:\Anlogic\TD_6.2.1_Engineer_6.2.168.116\sim_release\eg4',
    [string]$SdramModel='E:\FPGA_Sim\vendor_reference\APUG011_v1_2\source_code\model\IS42s32200.v',
    [string]$Python='E:/FPGA_Sim/m6_venv/Scripts/python.exe',
    [string]$SongPack='E:/AI_codex_workspace/AIGC/song03-07-fpga-playable-pack-v02.zip',
    [string]$OpMediaPayload='',
    [switch]$FormalAudio,
    [switch]$TFCustom,
    [switch]$M2Song,
    [ValidateSet('hdmi','sof_negative','pixel_negative','packet_negative','lifecycle','pcm_cdc','system','m1_media','m5_media','m5_audio','song02_audio','song02_media','watch_media','hybrid_media','m51_media','m52_media','m53_media','m6_media','m6_tf_spi','library_media','visual_media','op_media','library_audio')]
    [string[]]$Cases=@('hdmi','sof_negative','pixel_negative','packet_negative','lifecycle','pcm_cdc','system')
)
$ErrorActionPreference='Stop'
$RunRoot=[IO.Path]::GetFullPath($RunRoot)
foreach($path in @($RunRoot,$ModelSim,$OfficialHdl,$EgLibrary,$SdramModel)){
    if($path -match '[^\x00-\x7F]' -or $path.Contains(' ')){throw 'Use ASCII paths without spaces.'}
}
if(Test-Path -LiteralPath $RunRoot){throw 'Choose a new run directory.'}
foreach($path in @($ModelSim,$OfficialHdl,$EgLibrary,$SdramModel)){if(!(Test-Path -LiteralPath $path)){throw "Missing dependency: $path"}}
$project=Split-Path $PSScriptRoot -Parent
$projects=Split-Path $project -Parent
New-Item -ItemType Directory -Path $RunRoot | Out-Null
$oldEnv=@{}
foreach($name in @('S4_OFFICIAL_HDL','S4_EG_LIBRARY','S4_SDRAM_MODEL','S4_TEST_TOP','S4_EXTRA_ARGS')){$oldEnv[$name]=[Environment]::GetEnvironmentVariable($name)}
$env:S4_OFFICIAL_HDL=$OfficialHdl.Replace('\','/')
$env:S4_EG_LIBRARY=$EgLibrary.Replace('\','/')
$env:S4_SDRAM_MODEL=$SdramModel.Replace('\','/')
$results=[ordered]@{Scope='S4 RTL simulation only';RunRoot=$RunRoot;Cases=@{};HardwareTiming='OPEN';Synthesis='NOT_RUN'}
try{
foreach($case in $Cases){
    $root=Join-Path $RunRoot $case
    $sim=Join-Path $root 'td_project'
    $inc=Join-Path $root 'user_source\hdl_source\include'
    New-Item -ItemType Directory -Path $sim,$inc | Out-Null
    Copy-Item -LiteralPath (Join-Path $project 'assets') -Destination $root -Recurse
    $sources=@()
    foreach($name in @('sdr_init_ref.enc.v','sdr_wrrd.enc.v','sdr_as_ram.enc.v')){
        $source=Join-Path $OfficialHdl ('include\'+$name);Copy-Item -LiteralPath $source -Destination $inc;$sources+=$source
    }
    $source=if($case -in @('m1_media','m5_media','m5_audio','song02_audio','song02_media','watch_media','hybrid_media','m51_media','m52_media','m53_media','m6_media','library_media','visual_media','op_media')){Join-Path $project 'src/board/global_def.v'}else{Join-Path $projects 'official_example_validation\src\hdl\sdram\global_def.v'}
    Copy-Item -LiteralPath $source -Destination $inc;$sources+=$source
    foreach($name in @('rhythm_game_core','rhythm_renderer','rhythm_m2_ui_controller','rhythm_m2_ui_renderer')){
        $source=Join-Path $projects "rhythm_game_mvp\src\hdl\$name.v";Copy-Item -LiteralPath $source -Destination $sim;$sources+=$source
    }
    $source=Join-Path $projects 'audio_visualizer_prototype\src\hdl\pcm_spectrum_4band.v'
    Copy-Item -LiteralPath $source -Destination $sim;$sources+=$source
    foreach($name in @('m2v_pcm_sequence','m2v_ui_snapshot','m2v_music_energy','m2v_music_visual','m2v_ui_compositor','m2v_asset_compositor','m2v_music_assets','m2v_chart_rom','m2v_song02_chart_rom','m2v_builtin_chart','m2v_song_game','m2v_uart','m2v_chart_tf','m2v_visual_events','m2v_song_library','m2v_custom_chart','m2v_sfx_rom','m2v_game_scene','m2v_pcm_cdc','m2v_video_axis','m2v_hdmi_output','m2v_sdram_framebuffer','m2v_demo_audio','m2v_animation_clock','m2v_animation_loader','m2v_sector_arbiter','m2v_hybrid_sector_arbiter','m2v_local_animation','m2v_system_top')){
        $source=Join-Path $project "src\hdl\$name.v";Copy-Item -LiteralPath $source -Destination $sim;$sources+=$source
    }
    foreach($asset in (Get-ChildItem -LiteralPath (Join-Path $project 'assets/display_compiled') -File)){
        if($asset.Extension -in @('.hex','.vh')){Copy-Item -LiteralPath $asset.FullName -Destination $sim;$sources+=$asset.FullName}
    }
    $top=if($case -in @('sof_negative','pixel_negative','packet_negative')){'hdmi'}elseif($case -eq 'm51_media'){'hybrid_media'}else{$case}
    foreach($name in @('m2v_hdmi_sink.sv','m2v_hdmi_serial_check.sv','m2v_sd_card_model.sv',"tb_m2v_s4_$top.sv",'run_m2v_s4.do')){
        $source=Join-Path $project ('src\sim\'+$name);Copy-Item -LiteralPath $source -Destination $sim;$sources+=$source
    }
    foreach($name in @('eg_phy_glbl','eg_logic_io','eg_logic_bram','eg_phy_bram','eg_logic_ramfifo')){$sources+=Join-Path $EgLibrary ($name+'.v')}
    foreach($name in @('hdmi1.4b_transmitter_core\hdmi_1_4b_transmitter_core_wrapper.enc.v','hdmi_phy_warpper.v','lane_lvds_10_1.v','audio_arc_calculate.v','SD\color_bar.v','SD\video_define.v','SD\bmp_read.v','SD\spi_master.v','SD\sd_card_cmd.v','SD\sd_card_sec_read_write.v','SD\sd_card_top.v','IP\afifo_16_32_256.v','IP\afifo_32_16_256.v')){$sources+=Join-Path $OfficialHdl $name}
    $sources+=$SdramModel
    $sources+=Get-ChildItem -LiteralPath (Join-Path $project 'assets') -File | Select-Object -ExpandProperty FullName
    if($case -in @('m52_media','m53_media','m6_media','library_media','visual_media','op_media')){Copy-Item -LiteralPath (Join-Path $project 'src/board/m2v_sfx.hex') -Destination $sim;$sources+=Join-Path $project 'src/board/m2v_sfx.hex'}
    if($case -in @('m52_media','m53_media','m6_media','library_media','visual_media','op_media')){Copy-Item -LiteralPath (Join-Path $project 'src/board/m2v_sfx_delta.hex') -Destination $sim;$sources+=Join-Path $project 'src/board/m2v_sfx_delta.hex'}
    if($case -in @('m52_media','m53_media','m6_media','library_media','visual_media','op_media')){Copy-Item -LiteralPath (Join-Path $project 'src/board/m2v_builtin_chart.hex') -Destination $sim;$sources+=Join-Path $project 'src/board/m2v_builtin_chart.hex'}
    $sources | ForEach-Object{Get-FileHash -LiteralPath $_} | Select-Object Path,Hash | Export-Csv -LiteralPath (Join-Path $root 'sources-sha256.csv') -NoTypeInformation
    if($case -in @('m6_media','m6_tf_spi','library_media','visual_media','op_media','library_audio')){
        & $Python (Join-Path $project 'tools/m6_chart/test_chart_cli.py') --vectors $sim
        if($LASTEXITCODE -ne 0){throw 'M6 vectors failed'}
        & $Python (Join-Path $project 'tools/m6_chart/test_tf_chart.py') --vectors $sim
        if($LASTEXITCODE -ne 0){throw 'TF vectors failed'}
        if($case -in @('library_media','visual_media','op_media','library_audio')){
            & $Python (Join-Path $project 'tools/m6_chart/test_song_library.py') --vectors $sim $SongPack
            if($LASTEXITCODE -ne 0){throw 'Library vectors failed'}
            $sources+=$SongPack
            $sources+=Join-Path $project 'tools/m6_chart/song_library.py';$sources+=Join-Path $project 'tools/m6_chart/test_song_library.py'
        }
        $sources+=Join-Path $project 'tools/m6_chart/test_tf_chart.py';$sources+=Join-Path $project 'tools/m6_chart/tf_chart.py'
        $sources+=Join-Path $project 'tools/m6_chart/chart_cli.py'
        $sources+=Join-Path $project 'tools/m6_chart/test_chart_cli.py'
        $sources | ForEach-Object{Get-FileHash -LiteralPath $_} | Select-Object Path,Hash | Export-Csv -LiteralPath (Join-Path $root 'sources-sha256.csv') -NoTypeInformation
    }
    if($case -eq 'visual_media'){
        & $Python -X utf8 (Join-Path $PSScriptRoot 'prepare_visual_demo.py') --pack $SongPack --out "$root/demo" --media-fixture "$sim/visual_media.bin" > "$root/visual-fixture.json"
        if($LASTEXITCODE -ne 0){throw 'Visual real-media fixture failed'}
    }
    if($case -eq 'op_media'){
        if(!(Test-Path -LiteralPath $OpMediaPayload)){throw 'OP native payload required'}
        & $Python (Join-Path $PSScriptRoot 'prepare_song02_op_fixture.py') --payload $OpMediaPayload --out $sim
        if($LASTEXITCODE -ne 0){throw 'OP fixture failed'}
    }
    $env:S4_TEST_TOP="tb_m2v_s4_$top"
    $env:S4_EXTRA_ARGS=switch($case){'m51_media'{'-gM51_CHECKS=1'} 'm52_media'{'-gM51_CHECKS=1'} 'm53_media'{'-gM51_CHECKS=1'} 'm6_media'{if($TFCustom){'-gM51_CHECKS=1 -gTF_CUSTOM_ENABLE=1'}else{'-gM51_CHECKS=1'}} 'sof_negative'{'-gEARLY_SOF=0'} 'pixel_negative'{'-gCORRUPT=1'} 'packet_negative'{'-gCORRUPT=2'} 'm1_media'{if($M2Song){'-gFORMAL_SONG=1 -gFULLSCREEN=1'}else{''}} 'lifecycle'{if($FormalAudio){'-gEXTERNAL_PCM=1'}else{''}} default{''}}
    Push-Location $sim
    try{
        Write-Output "RUN S4 $case : $sim"
        & $ModelSim -c -l simulation.log -do run_m2v_s4.do | Out-Null
        $exitCode=$LASTEXITCODE
        $log=Get-Content -LiteralPath 'simulation.log' -Raw
        Select-String -LiteralPath 'simulation.log' -Pattern 'PASS:|INFO:|\*\* Fatal|\*\* Error' | ForEach-Object{$_.Line}
        $negative=$case -in @('sof_negative','pixel_negative','packet_negative')
        if($negative){
            $reason=if($case -eq 'packet_negative'){'S4_PAYLOAD_ECC:'}else{'S4_VIDEO_DATA:'}
            if($log -notmatch ('\*\* Fatal: '+$reason) -or $log -match '\*\* Error:'){throw "Wrong negative-test failure: $sim"}
            $results.Cases[$case]='EXPECTED_FAILURE_DETECTED'
        }else{
            $unexpected=@($log -split "`r?`n" | Where-Object{$_ -match '\*\* Warning:' -and $_ -notmatch 'eg_logic_ramfifo\.v\(159\)|afifo_(16_32|32_16)_256\.v\(231\)|\((vlog|vopt)-2121\)|Warning: nofile\(130\): in protected region'})
            $finishMarker=switch($case){
                'library_audio'{'PASS: LIBRARY real SPI dynamic PCM03-04'}
                'library_media'{'PASS: LIBRARY real SPI directory/PCM03-04'}
                'visual_media'{'PASS: VISUAL real SPI Song05 PCM/BMP3'}
                'op_media'{'PASS: OP real SPI Song02 PCM/BMP6'}
                'm6_tf_spi'{'PASS: M6 TF real SPI CMD17'}
                'hdmi'{'PASS: S4 HDMI sink pixels='}
                'lifecycle'{'PASS: S4 lifecycle INTRO/TITLE/SELECT/PLAY/PAUSE/RESULT/restart'}
                'pcm_cdc'{'PASS: S4 stereo CDC 251 samples'}
                'system'{'PASS: S4 system SPI sectors='}
                'm1_media'{'PASS: M1 real SPI formal BMP/SDRAM/PCM'}
                'm5_media'{'PASS: M5 real SPI animation/BMP/SDRAM/PCM'}
                'm5_audio'{'PASS: M5 real SPI registered audio FIFO'}
                'song02_audio'{'PASS: Song02 real SPI runtime-selected audio FIFO'}
                'watch_media'{'PASS: WATCH real SPI concurrent BMP/PCM'}
                'hybrid_media'{'PASS: HYBRID real SPI concurrent BMP/PCM/local'}
                'm51_media'{'PASS: HYBRID real SPI concurrent BMP/PCM/local'}
                'm52_media'{'PASS: M52 real SPI concurrent BMP/PCM/core64'}
                'm53_media'{'PASS: M53 SELECT21 changes'}
                'm6_media'{'PASS: M6 UART-or-TF/SPI/SDRAM/PCM'}
                'song02_media'{'PASS: Song02 real SPI selected background/BMP/SDRAM/PCM'}
            }
            if($exitCode -ne 0 -or !$log.Contains($finishMarker) -or $log -match '\*\* (Fatal|Error)|ERROR:|violation' -or $unexpected.Count){throw "S4 failed: $sim"}
            $results.Cases[$case]='PASS'
        }
    }finally{Pop-Location}
    $results | ConvertTo-Json -Depth 4 | Set-Content -LiteralPath (Join-Path $RunRoot 'summary.json') -Encoding utf8
}
}finally{foreach($name in $oldEnv.Keys){[Environment]::SetEnvironmentVariable($name,$oldEnv[$name])}}
Write-Output "S4 requested cases complete: $RunRoot\summary.json"

