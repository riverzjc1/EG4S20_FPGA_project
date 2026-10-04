`timescale 1ns/1ps
// Actual board adapter + isolated core/clock/memory stubs. This verifies pin
// event wiring only; real media is tested separately by watch_media.
module tb_m2v_theme_board_adapter;
 reg clk=0,reset=0,pause=0,auto=0;reg [3:0] keys=15;
 always #10 clk=~clk;
 wire [5:0] seg_sel;wire [7:0] seg_data;
 tri1 sda;
 m2v_board_smoke_top dut(
        .uart_rx(1'b1),.uart_tx(),
        .clk(clk),.reset_switch(reset),.pause_switch(pause),.auto_switch(auto),.key_n(keys),
 .HDMI_CLK_P(),.HDMI_D0_P(),.HDMI_D1_P(),.HDMI_D2_P(),.HDMI_DDC_SCL(),.HDMI_DDC_SDA(sda),
 .sd_ncs(),.sd_dclk(),.sd_mosi(),.sd_miso(1'b1),.seg_sel(seg_sel),.seg_data(seg_data));
 defparam dut.lane_buttons[0].button.DEBOUNCE_CYCLES=4;
 defparam dut.lane_buttons[1].button.DEBOUNCE_CYCLES=4;
 defparam dut.lane_buttons[2].button.DEBOUNCE_CYCLES=4;
 defparam dut.lane_buttons[3].button.DEBOUNCE_CYCLES=4;
 defparam dut.pause_button.DEBOUNCE_CYCLES=4;
 defparam dut.auto_button.DEBOUNCE_CYCLES=4;
 integer watch_starts=0,game_starts=0,lane_events=0,hidden_events=0;
 always @(posedge clk)if(dut.rst_n)begin
  if(dut.core.state==2 && dut.core.cmd_start)begin
   if(dut.core.key_rise[2])watch_starts=watch_starts+1;else game_starts=game_starts+1;
  end
  if(dut.core.state==3 && dut.core.key_rise[0])lane_events=lane_events+1;
  if(dut.core.state==6 && dut.core.key_rise!=0)hidden_events=hidden_events+1;
 end
 task press(input integer key);begin
  @(negedge clk);keys[key]=0;repeat(12)@(negedge clk);
  keys[key]=1;repeat(12)@(negedge clk);
 end endtask
 initial begin
  #203;reset=1;repeat(3)@(negedge clk);reset=0;wait(dut.rst_n);
  @(negedge clk);dut.core.sd_up=1;
  wait(dut.load_issued);repeat(6)@(negedge clk);
  if(dut.core.load_requests!=1)$fatal(1,"board initial load not exactly once");
  dut.core.state=2;press(2);
  if(watch_starts!=1 || game_starts!=0)$fatal(1,"KEY3 SELECT lost or entered game");
  press(1);if(game_starts!=1 || watch_starts!=1)$fatal(1,"KEY2 SELECT incorrectly WATCH");
  dut.core.state=3;press(0);if(lane_events!=1)$fatal(1,"KEY1 PLAY missing");
  dut.core.state=6;press(0);if(hidden_events!=0)$fatal(1,"WATCH forwarded judgement keys");
  pause=1;repeat(12)@(negedge clk);if(!dut.core.cmd_pause)$fatal(1,"SW2 WATCH pause missing");
  dut.core.state=7;pause=0;repeat(12)@(negedge clk);if(!dut.core.cmd_pause)$fatal(1,"SW2 WATCH resume missing");
  auto=1;repeat(12)@(negedge clk);if(!dut.core.auto_mode)$fatal(1,"SW3 route missing");
  reset=1;#1;if(dut.rst_n)$fatal(1,"SW1 reset missing");
  repeat(5)@(negedge clk);reset=0;wait(dut.rst_n);wait(dut.load_issued);
  repeat(6)@(negedge clk);
  if(dut.core.load_requests!=2)$fatal(1,"PLL stopped-reset boot/reboot deadlock");
  $display("PASS: actual board adapter immediate boot load/KEY3 LISTEN/KEY2 GAME/PLAY keys/WATCH isolation/SW1/SW2/SW3");$finish;
 end
 initial begin #3000000;$fatal(1,"board adapter timeout");end
endmodule
