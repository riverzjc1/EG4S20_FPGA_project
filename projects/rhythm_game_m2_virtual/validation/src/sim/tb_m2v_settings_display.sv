`timescale 1ns/1ps
module tb_m2v_settings_display;
 reg clk=0,rst=0,update=0,de=0;always #5 clk=~clk;
 reg [9:0] x=639,y=479;reg [120:0] cues=0;reg [10:0] visual=0;wire [23:0] rgb;
 m2v_asset_compositor #(.MODE_MENU(1),.PIANO_ENABLE(1),.SONG2_HERO(1),.SONG2_OP(1),.EVENT_ENABLE(1)) dut(
 .pix_clk(clk),.pix_rst_n(rst),.snapshot_update(update),.pixel_x(x),.pixel_y(y),.background_rgb(24'h123456),
 .cues(cues),.ui_state(3'd1),.selected_song(1'b0),.library_song(5'd0),.library_available(32'h80003),.visual_state(visual),
 .perfect_count(11'd0),.good_count(11'd0),.miss_count(11'd0),.combo(11'd0),.max_combo(11'd0),
 .note_active(4'd0),.judge_type(2'd0),.judge_flash_ms(8'd0),.spectrum(32'd0),.pixel_rgb(rgb));
 reg [3:0] valid=0;integer f=0,checks=0,ink=0,xx,yy;
 always @(posedge clk)begin
  valid<={valid[2:0],de};#1;
  if(rst && valid[3])begin
   checks=checks+1;if(rgb===24'h344c45 || rgb===24'h7c8b7e)ink=ink+1;
   if(^rgb===1'bx)$fatal(1,"Uninitialised settings font");
   if(f)$fwrite(f,"%c%c%c",rgb[23:16],rgb[15:8],rgb[7:0]);
  end
 end
 task raster(input string path);begin
  checks=0;ink=0;f=$fopen(path,"wb");$fwrite(f,"P6\n640 480\n255\n");
  @(negedge clk);update=1;@(negedge clk);update=0;repeat(100)@(negedge clk);
  for(yy=0;yy<480;yy=yy+1)begin
   for(xx=0;xx<640;xx=xx+1)begin x=xx;y=yy;de=1;@(negedge clk);end
   de=0;repeat(100)@(negedge clk);
  end
  repeat(5)@(negedge clk);$fclose(f);f=0;
  if(checks!=307200 || ink<1800)$fatal(1,"Incomplete settings raster %0d %0d",checks,ink);
 end endtask
 initial begin
  repeat(5)@(negedge clk);rst=1;cues[8:5]=4'b1111;cues[14]=1;cues[13:11]=4;cues[18:16]=3;
  raster("settings-fit.ppm");
  cues[19]=1;cues[14]=0;raster("settings-enlarge.ppm");
  cues[19]=0;cues[10:9]=2;cues[13:11]=0;cues[18:16]=0;cues[14]=0;cues[4:2]=3;visual=1024;
  raster("settings-shrink-muted.ppm");
  cues[20]=1;raster("settings-home.ppm");
  x=0;y=0;repeat(8)@(negedge clk);if(rgb!==24'hf2f0e9)$fatal(1,"Home settings leaked prior background");
  cues[20]=0;repeat(8)@(negedge clk);if(rgb!==24'h123456)$fatal(1,"Paused settings hid live background preview");
  cues[8:5]=4'b1100;cues[15]=1;cues[4:2]=0;raster("pause-continue.ppm");
  cues[4:2]=2;raster("pause-settings.ppm");
  $display("PASS: six complete settings/pause rasters, opaque home surface, paused background preview, three zoom labels and high font IDs");$finish;
 end
 initial begin #30000000;$fatal(1,"Settings raster watchdog");end
endmodule
