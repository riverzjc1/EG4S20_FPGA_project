param([string]$RunRoot=('E:/FPGA_Sim/theme_adapter_'+(Get-Date -Format 'yyyyMMdd_HHmmss')),[string]$ModelSim='E:/modeltech64_10.4/win64/vsim.exe')
$ErrorActionPreference='Stop'
if(Test-Path $RunRoot){throw 'Fresh run directory required'}
if($RunRoot -match '[^\x00-\x7F ]' -or $RunRoot.Contains(' ')){throw 'ASCII path required'}
New-Item -ItemType Directory $RunRoot | Out-Null
$project=Split-Path $PSScriptRoot -Parent
$files=@('src/board/m2v_board_smoke_top.v','src/board/m2v_board_status.v','src/board/m2v_hybrid_package.vh','src/board/m2v_song_package.vh','src/board/m2v_song02_package.vh','src/sim/tb_m2v_theme_board_adapter.sv')
foreach($f in $files){Copy-Item (Join-Path $project $f) $RunRoot}
$top=[IO.File]::ReadAllText((Join-Path $project 'src/hdl/m2v_system_top.v'))
$header=$top.Substring(0,$top.IndexOf(');')+2)
$stubs=@'
reg [2:0] state=1;
reg sd_up=0;integer load_requests=0;
assign game_ui_state=state;assign sd_initialized=sd_up;assign load_ready=1;
assign write_done=0;assign display_valid=0;
assign uart_tx=1;assign upload_status=0;
assign write_overflow=0;assign read_underflow=0;assign protocol_error=0;assign audio_overflow=0;
always @(posedge sd_clk)if(load_start)load_requests=load_requests+1;
endmodule
module EG_LOGIC_BUFG(input i,output o);
assign o=i;
endmodule
module sys_pll(input refclk,reset,output clk0_out,clk1_out,clk2_out);
// A reset PLL must not supply the boot timer's clock. Catch boot deadlock.
reg fast=0;always #5 fast=~fast;assign clk0_out=reset ? 1'b0:fast;
assign clk1_out=reset ? 1'b0:refclk;assign clk2_out=reset ? 1'b0:refclk;
endmodule
module video_pll(input refclk,reset,output clk0_out,clk1_out);
assign clk0_out=reset ? 1'b0:refclk;assign clk1_out=reset ? 1'b0:refclk;
endmodule
module EG_PHY_SDRAM_2M_32(input clk,ras_n,cas_n,we_n,input [10:0] addr,input [1:0] ba,
inout [31:0] dq,input cs_n,cke,dm0,dm1,dm2,dm3);
assign dq=32'bz;
endmodule
'@
[IO.File]::WriteAllText((Join-Path $RunRoot 'adapter_stubs.v'),$header+"`n"+$stubs,[Text.UTF8Encoding]::new($false))
(@($PSCommandPath,(Join-Path $project 'src/hdl/m2v_system_top.v'))+@($files | ForEach-Object {Join-Path $project $_})) | ForEach-Object {Get-FileHash $_} | Select-Object Path,Hash | Export-Csv "$RunRoot/sources-sha256.csv" -NoTypeInformation
@('onerror {quit -code 1 -force}','onbreak {quit -code 1 -force}','vlib work',
'vlog adapter_stubs.v m2v_board_smoke_top.v m2v_board_status.v',
'vlog -sv tb_m2v_theme_board_adapter.sv','vsim -t ps work.tb_m2v_theme_board_adapter','run -all','quit -code 0 -force') | Set-Content "$RunRoot/run.do" -Encoding ascii
Push-Location $RunRoot
try {
 & $ModelSim -c -l simulation.log -do run.do | Out-Null
 $log=Get-Content simulation.log -Raw
 if($LASTEXITCODE -ne 0 -or $log -notmatch 'PASS: actual board adapter' -or $log -match '\*\* (Warning|Error|Fatal)'){throw 'Board adapter regression failed'}
 Select-String simulation.log -Pattern 'PASS:' | ForEach-Object {$_.Line}
}finally{Pop-Location}
