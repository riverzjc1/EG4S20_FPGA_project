param(
    [string]$RunRoot=('E:\FPGA_Sim\board_smoke_' + (Get-Date -Format 'yyyyMMdd_HHmmss')),
    [string]$TdRoot='E:\Anlogic\TD_6.2.1_Engineer_6.2.168.116',
    [string]$OfficialHdl='E:\FPGA_Sim\hx4s20_official_2026\lab_ex5_i2s\src\user_source\hdl_source',
    [string]$ModelSim='E:\modeltech64_10.4\win64\vsim.exe',
    [ValidateSet('off','low','medium','high')][string]$PlaceHoldFix='medium',
    [ValidateRange(1,100)][int]$PlaceSeed=3,
    [switch]$HighTiming,
    [switch]$CompactPacking,
    [switch]$M6TfTiming
)
$ErrorActionPreference='Stop'
if($M6TfTiming){$HighTiming=$true;$CompactPacking=$true}
$RunRoot=[IO.Path]::GetFullPath($RunRoot)
if($RunRoot -match '[^\x00-\x7F ]' -or $RunRoot.Contains(' ')){throw 'Use ASCII run path without spaces'}
if(Test-Path -LiteralPath $RunRoot){throw 'Choose a new run directory'}
$project=Split-Path $PSScriptRoot -Parent
$projects=Split-Path $project -Parent
$hdl=Join-Path $RunRoot 'user_source/hdl_source'
$work=Join-Path $RunRoot 'td_project'
New-Item -ItemType Directory -Path $hdl,$work,(Join-Path $hdl 'include'),(Join-Path $hdl 'SD') | Out-Null
$inputs=[Collections.Generic.List[string]]::new()
$files=[Collections.Generic.List[string]]::new()
function Add-Source([string]$Source,[string]$Relative){
    Copy-Item -LiteralPath $Source -Destination (Join-Path $hdl $Relative)
    $inputs.Add($Source)
    if($Relative -notmatch 'global_def|video_define'){$files.Add('../user_source/hdl_source/'+$Relative)}
}
foreach($name in @('sdr_init_ref.enc.v','sdr_wrrd.enc.v','sdr_as_ram.enc.v')){Add-Source (Join-Path $OfficialHdl "include/$name") "include/$name"}
Add-Source (Join-Path $project 'src/board/global_def.v') 'include/global_def.v'
foreach($name in @('color_bar.v','video_define.v','bmp_read.v','spi_master.v','sd_card_cmd.v','sd_card_sec_read_write.v','sd_card_top.v')){Add-Source (Join-Path $OfficialHdl "SD/$name") "SD/$name"}
Copy-Item -LiteralPath (Join-Path $project 'src/board/m2v_song_package.vh') -Destination $hdl
$inputs.Add((Join-Path $project 'src/board/m2v_song_package.vh'))
Copy-Item -LiteralPath (Join-Path $project 'src/board/m2v_song02_package.vh') -Destination $hdl
$inputs.Add((Join-Path $project 'src/board/m2v_song02_package.vh'))
Copy-Item -LiteralPath (Join-Path $project 'src/board/m2v_hybrid_package.vh') -Destination $hdl
$inputs.Add((Join-Path $project 'src/board/m2v_hybrid_package.vh'))
Add-Source (Join-Path $project 'src/board/sys_pll.v') 'sys_pll.v'
foreach($name in @('video_pll.v','afifo_16_32_256.v','afifo_32_16_256.v')){Add-Source (Join-Path $OfficialHdl "IP/$name") $name}
foreach($name in @('hdmi_phy_warpper.v','lane_lvds_10_1.v','audio_arc_calculate.v')){Add-Source (Join-Path $OfficialHdl $name) $name}
Add-Source (Join-Path $OfficialHdl 'hdmi1.4b_transmitter_core/hdmi_1_4b_transmitter_core_wrapper.enc.v') 'hdmi_1_4b_transmitter_core_wrapper.enc.v'
foreach($name in @('rhythm_game_core','rhythm_renderer','rhythm_m2_ui_controller','rhythm_m2_ui_renderer')){Add-Source (Join-Path $projects "rhythm_game_mvp/src/hdl/$name.v") "$name.v"}
Add-Source (Join-Path $projects 'audio_visualizer_prototype/src/hdl/pcm_spectrum_4band.v') 'pcm_spectrum_4band.v'
foreach($name in @('m2v_pcm_sequence','m2v_ui_snapshot','m2v_music_energy','m2v_music_visual','m2v_ui_compositor','m2v_asset_compositor','m2v_music_assets','m2v_chart_rom','m2v_song02_chart_rom','m2v_builtin_chart','m2v_song_game','m2v_uart','m2v_chart_tf','m2v_visual_events','m2v_song_library','m2v_custom_chart','m2v_sfx_rom','m2v_game_scene','m2v_pcm_cdc','m2v_video_axis','m2v_hdmi_output','m2v_sdram_framebuffer','m2v_demo_audio','m2v_animation_clock','m2v_animation_loader','m2v_sector_arbiter','m2v_hybrid_sector_arbiter','m2v_local_animation','m2v_system_top')){Add-Source (Join-Path $project "src/hdl/$name.v") "$name.v"}
Add-Source (Join-Path $project 'src/board/m2v_board_smoke_top.v') 'm2v_board_smoke_top.v'
Add-Source (Join-Path $project 'src/board/m2v_board_status.v') 'm2v_board_status.v'
Copy-Item -LiteralPath (Join-Path $project 'src/board/hx4s20c_smoke.sdc') -Destination $work
$inputs.Add((Join-Path $project 'src/board/hx4s20c_smoke.sdc'))
Copy-Item -LiteralPath (Join-Path $project 'src/board/hx4s20c_smoke.adc') -Destination $work
$inputs.Add((Join-Path $project 'src/board/hx4s20c_smoke.adc'))
Copy-Item -LiteralPath (Join-Path $project 'src/board/m2v_sfx.hex') -Destination $work
Copy-Item -LiteralPath (Join-Path $project 'src/board/m2v_sfx_delta.hex') -Destination $work
Copy-Item -LiteralPath (Join-Path $project 'src/board/m2v_builtin_chart.hex') -Destination $work
Copy-Item -LiteralPath (Join-Path $project 'src/board/m2v_sfx.hex') -Destination $hdl
Copy-Item -LiteralPath (Join-Path $project 'src/board/m2v_sfx_delta.hex') -Destination $hdl
Copy-Item -LiteralPath (Join-Path $project 'src/board/m2v_builtin_chart.hex') -Destination $hdl
$inputs.Add((Join-Path $project 'src/board/m2v_sfx.hex'))
$inputs.Add((Join-Path $project 'src/board/m2v_sfx_delta.hex'))
$inputs.Add((Join-Path $project 'src/board/m2v_builtin_chart.hex'))
foreach($asset in (Get-ChildItem -LiteralPath (Join-Path $project 'assets/display_compiled') -File)){
    if($asset.Extension -in @('.hex','.vh')){Copy-Item -LiteralPath $asset.FullName -Destination $work;Copy-Item -LiteralPath $asset.FullName -Destination $hdl;$inputs.Add($asset.FullName)}
}
$inputs.Add($PSCommandPath)
$ramCheck=Join-Path $PSScriptRoot 'check_ram_inference.ps1'
$inputs.Add($ramCheck)
$inputs | ForEach-Object {Get-FileHash -LiteralPath $_} | Select-Object Path,Hash | Export-Csv (Join-Path $RunRoot 'sources-sha256.csv') -NoTypeInformation
$order=0
$entries=($files | ForEach-Object {
    $order++
@"
            <File Path="$_">
                <FileInfo>
                    <Attr Name="UsedInSyn" Val="true"/>
                    <Attr Name="UsedInP&R" Val="true"/>
                    <Attr Name="BelongTo" Val="design_1"/>
                    <Attr Name="CompileOrder" Val="$order"/>
                </FileInfo>
            </File>
"@
}) -join "`n"
@"
<?xml version="1.0" encoding="UTF-8"?>
<Project Version="3" Minor="2" RunTime="2026-09-22T18:00:00">
    <Project_Created_Time></Project_Created_Time>
    <TD_Version>6.2.168116</TD_Version>
    <Name>board_smoke</Name>
    <HardWare>
        <Family>EG4</Family>
        <Device>EG4S20BG256</Device>
        <Speed></Speed>
    </HardWare>
    <Source_Files>
        <Verilog>
$entries
        </Verilog>
    </Source_Files>
    <FileSets>
        <FileSet Name="design_1" Type="DesignFiles">
        </FileSet>
    </FileSets>
    <TOP_MODULE>
        <LABEL>m2v_board_smoke_top</LABEL>
        <MODULE>m2v_board_smoke_top</MODULE>
        <CREATEINDEX>user</CREATEINDEX>
    </TOP_MODULE>
    <Property>
    </Property>
    <Device_Settings>
    </Device_Settings>
    <Configurations>
    </Configurations>
</Project>
"@ | Set-Content (Join-Path $work 'board_smoke.prj') -Encoding utf8
@'
import_device eagle_s20.db -package EG4S20BG256
open_project board_smoke.prj
elaborate -top m2v_board_smoke_top
read_adc hx4s20c_smoke.adc
read_sdc hx4s20c_smoke.sdc
optimize_rtl
report_area -file s4_rtl.area
COMPACT_GATE_OPTIONS
optimize_gate -packarea s4_gate.area
legalize_phy_inst
update_timing
report_timing_summary -file s4_gate.timing
export_db s4_gate.db
HIGH_TIMING_OPTIONS
COMPACT_PLACE_OPTIONS
M6TF_PLACE_OPTIONS
set_param place fix_hold PLACE_HOLD_FIX
place
update_timing -mode manhattan
report_timing_summary -file s4_place.timing
export_db s4_place.db
set_param route fix_hold off
M6TF_ROUTE_OPTIONS
route
# TD doc/scripts/DefaultFlow.tcl: physical hold repair after detailed route.
fix_hold
set_param route fix_hold on
update_timing -mode final
report_area -io_info -file s4_phy.area
report_timing_status -file s4_phy.ts
report_timing_summary -file s4_pr.timing
report_timing_exception -file s4_exception.timing
flow_status -file s4_flow.status
export_db s4_pr.db
puts "S4_IMPLEMENTATION_FINISHED_NOT_TIMING_ACCEPTANCE"
exit
'@.Replace('COMPACT_GATE_OPTIONS',$(if($CompactPacking){'set_param gate pack_effort high'}else{''})).Replace('COMPACT_PLACE_OPTIONS',$(if($CompactPacking){"set_param place pack_mode more_lut_pair"}else{''})).Replace('M6TF_PLACE_OPTIONS',$(if($M6TfTiming){"set_param place seed $PlaceSeed`nset_param place opt_timing ultra`nset_param place logic_level_opt on`nset_param place max_fanout 40`nset_param place post_place_opt ultra"}else{''})).Replace('M6TF_ROUTE_OPTIONS',$(if($M6TfTiming){"set_param route timing greedy`nset_param route post_route_opt high"}else{''})).Replace('PLACE_HOLD_FIX',$(if($M6TfTiming){'on'}else{$PlaceHoldFix})).Replace('HIGH_TIMING_OPTIONS',$(if($HighTiming){"set_param place effort high`nset_param place opt_timing high`nset_param place timing_driven_mode on`nset_param place hfn_opt_effort high"}else{''})) | Set-Content (Join-Path $work 'run.tcl') -Encoding ascii
# Compile and bind the wiring-only harness before synthesis. This is NOT a
# behavioral SDRAM test: the device primitive here has no memory behavior.
$lib=(Join-Path $TdRoot 'sim_release/eg4').Replace('\','/')
$compile=@('onerror {quit -code 1 -force}','onbreak {quit -code 1 -force}','vlib work')
$compile+='vlog '+((@('eg_phy_glbl','eg_logic_io','eg_logic_clk','eg_phy_clk','eg_logic_bram','eg_phy_bram','eg_logic_ramfifo','eg_phy_pll','eg_phy_sdram_2m_32') | ForEach-Object {"$lib/$_.v"}) -join ' ')
$compile+='vlog -permissive +incdir+../user_source/hdl_source/SD+../user_source/hdl_source '+($files -join ' ')
$compile+='vsim -t ps -voptargs=-permissive work.m2v_board_smoke_top work.glbl'
$compile+='echo "PASS: S4 STA harness compiled and bound"'
$compile+='quit -code 0 -force'
$compile | Set-Content (Join-Path $work 'check.do') -Encoding ascii
Push-Location $work
try {
    & $ModelSim -c -l elaboration.log -do check.do | Out-Null
    $binding=Get-Content elaboration.log -Raw
    $bindingWarnings=@($binding -split "`r?`n" | Where-Object {$_ -match '\*\* Warning:' -and $_ -notmatch 'eg_logic_ramfifo\.v\(159\)|afifo_(16_32|32_16)_256\.v\(231\)|(sys_pll|video_pll)\.v\((73|66)\)|sdr_init_ref\.enc\.v\((83|213)\)|nofile\(130\)'})
    if($LASTEXITCODE -ne 0 -or !$binding.Contains('PASS: S4 STA harness compiled and bound') -or $binding -match '\*\* (Fatal|Error)' -or $bindingWarnings.Count -ne 0){throw 'STA harness failed elaboration'}
    Write-Output "Harness elaborated. RUN TD : $work"
    & (Join-Path $TdRoot 'bin/td_commands_prompt.exe') run.tcl *> td-console.log
    $tdExit=$LASTEXITCODE
    Get-Content td-console.log -Tail 25
    if(!(Test-Path s4_gate.area)){throw "TD gate report missing, exit=$tdExit; see $work"}
    & $ramCheck -AreaReport (Join-Path $work 's4_gate.area') -ConsoleLog (Join-Path $work 'td-console.log') | Tee-Object -FilePath 'ram-inference.log'
    if($tdExit -ne 0 -or !(Test-Path s4_pr.timing)){throw "TD implementation incomplete, exit=$tdExit; see $work"}
    # final_timing.rpt is emitted by route BEFORE the explicit hold repair.
    # These two reports are generated after fix_hold and match s4_pr.db.
    $timing=Get-Content s4_pr.timing -Raw
    $status=Get-Content s4_phy.ts -Raw
    $metrics=[ordered]@{Report='s4_pr.timing';Database='s4_pr.db';PlaceSeed=$PlaceSeed}
    foreach($name in @('SWNS','STNS','HWNS','HTNS')){
        $match=[regex]::Match($timing,($name+':\s*([-0-9.]+)ns'))
        $check=[regex]::Match($status,($name+':\s*([-0-9.]+)ns'))
        if(!$match.Success -or !$check.Success -or $match.Groups[1].Value -ne $check.Groups[1].Value){throw "Inconsistent final $name reports"}
        $metrics[$name]=[double]$match.Groups[1].Value
    }
    $metrics | ConvertTo-Json | Set-Content timing-acceptance.json -Encoding UTF8
    if($timing -notmatch 'Confidence\s*:\s*Routed' -or $metrics.SWNS -lt 0 -or $metrics.HWNS -lt 0 -or $metrics.STNS -ne 0 -or $metrics.HTNS -ne 0){throw "Final routed STA failed: $work/s4_pr.timing"}
    Write-Output "PASS: final routed STA setup=$($metrics.SWNS) ns hold=$($metrics.HWNS) ns TNS=0; $work"
} finally {Pop-Location}
