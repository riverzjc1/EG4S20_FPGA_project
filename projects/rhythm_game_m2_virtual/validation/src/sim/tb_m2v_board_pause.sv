`timescale 1ns/1ps
module tb_m2v_board_pause;
reg clk=0,fast=0,pix=0,rst=0,sw=0,quality_sw=0;always #10 clk=~clk;always #5 fast=~fast;always #20 pix=~pix;
reg [3:0] keys=0;wire [2:0] ui;reg last_pause=0;integer n;
m2v_board_smoke_top #(.PIANO_ENABLE(1)) dut(.clk(clk),.reset_switch(1'b0),.pause_switch(1'b0),.auto_switch(1'b0),.quality_switch(quality_sw),
 .uart_rx(1'b1),.piano_serial_data(1'b1),.piano_scan_clk(),.piano_load_n(),.uart_tx(),.key_n(4'hf),.external_key_n(4'hf),
 .HDMI_CLK_P(),.HDMI_D2_P(),.HDMI_D1_P(),.HDMI_D0_P(),.HDMI_DDC_SCL(),.HDMI_DDC_SDA(),
 .sd_ncs(),.sd_dclk(),.sd_mosi(),.sd_miso(1'b1),.seg_sel(),.seg_data());
defparam dut.quality_button.DEBOUNCE_CYCLES=4;
assign ui=dut.game_ui_state;
task clocks(input integer count);begin repeat(count)@(negedge clk);end endtask
task button(input integer id);begin @(negedge clk);keys=1<<id;@(negedge clk);keys=0;clocks(12);end endtask
always @(posedge clk)if(rst)begin
 if(last_pause && dut.cmd_pause)$fatal(1,"Board pause command remained high");last_pause<=dut.cmd_pause;
end
initial begin
 force dut.rst_n=rst;force dut.mem_clk=clk;force dut.mem_clk_shifted=clk;force dut.sd_clk=fast;force dut.pix_clk=pix;force dut.serial_clk=fast;
 // Exercise actual board command wiring after the unchanged debouncers.
 force dut.key_press=keys;force dut.pause_down=sw;force dut.auto_down=0;
 force dut.core.scene.select_ready=1;force dut.core.scene.menu_available=32'h3;force dut.core.scene.upload_busy=0;
 force dut.core.menu_asset_ready=1;force dut.core.tf_boot_busy=0;
 clocks(6);rst=1;clocks(50);button(1);button(1);clocks(50);
 if(ui!=3)$fatal(1,"Board start keys");
 if(dut.core.scene.background_scale!=1)$fatal(1,"Boot must default to full image fit");
 quality_sw=1;clocks(2);quality_sw=0;clocks(12);
 if(dut.core.scene.background_scale!=1)$fatal(1,"SW4 bounce bypassed debouncer");
 quality_sw=1;clocks(12);if(dut.core.scene.background_scale!=2)$fatal(1,"SW4 up did not reach shared setting");
 for(n=0;n<4;n=n+1)begin button(n);if(!dut.core.scene.live_piano_audio.sound.active[n])$fatal(1,"Board key %0d not routed to voice",n);end
 sw=1;clocks(20);if(ui!=4 || !dut.core.scene.pause_menu)$fatal(1,"SW2 visible pause menu");
 button(0);button(0);button(1);if(!dut.core.scene.settings_open)$fatal(1,"Paused board keys cannot enter settings");
 quality_sw=0;clocks(12);if(dut.core.scene.background_scale!=2 || !dut.core.scene.snapshot_cues[19] || dut.core.scene.snapshot_cues[14] || ui!=4)$fatal(1,"Paused SW4 down not synchronized to settings");
 quality_sw=1;clocks(12);if(dut.core.scene.background_scale!=0)$fatal(1,"Second up must shrink");
 quality_sw=0;clocks(12);quality_sw=1;clocks(12);if(dut.core.scene.background_scale!=1)$fatal(1,"Third up must fit");
 button(2);button(0);button(0);button(1);clocks(100);
 if(ui!=3 || dut.cmd_pause)$fatal(1,"Menu continue immediately re-paused with SW2 still high");
 sw=0;clocks(20);if(ui!=4)$fatal(1,"Opposite SW2 edge did not pause");
 button(1);clocks(100);if(ui!=3)$fatal(1,"Continue while SW2 low");
 $display("PASS: actual board four key routes, paused KEY1/KEY2 settings, SW2 edges/resume, SW4 polarity/debounce and shared setting during PLAY/PAUSE");$finish;
end
initial begin #1000000;$fatal(1,"Board pause watchdog");end
endmodule
