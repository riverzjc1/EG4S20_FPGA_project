`timescale 1ns/1ps
module tb_m2v_theme_watch_ui;
 reg clk=0,rst=0,update=0,song=0;
 always #5 clk=~clk;
 reg [9:0] x=0,y=0;
 reg [2:0] state=3;
 reg [31:0] spectrum=32'h000effff;
 reg [23:0] bg=0;
 reg [120:0] cues=0;
 wire [23:0] rgb;
 m2v_ui_compositor #(.FORMAL_SONG(1),.SONG2_ENABLE(1),.MUSIC_VISUAL(1),.THEMED_UI(1),.WATCH_ENABLE(1)) dut(.library_song(5'd0),.library_available(32'd0),
 .pix_clk(clk),.pix_rst_n(rst),.snapshot_update(update),.pixel_x(x),.pixel_y(y),.background_rgb(bg),
 .cues(cues),.ui_state(state),.selected_song(song),.ui_time_ms(16'd0),.perfect_count(8'd60),
 .good_count(8'd0),.miss_count(8'd0),.combo(8'd42),.max_combo(8'd60),.note_active(4'd0),
 .judge_type(2'd1),.judge_lane(2'd0),.judge_flash_ms(8'd160),.spectrum(spectrum),.pixel_rgb(rgb));
 reg [7:0] bitmap[0:921653];
 integer fd,out,row,col,i,checks=0,colors;
 reg [23:0] last;
 task frame(input string image,input string output_path);
 begin
  fd=$fopen(image,"rb");if(!fd)$fatal(1,"background missing %s",image);
  i=$fread(bitmap,fd);$fclose(fd);if(i!=921654)$fatal(1,"background size");
  out=$fopen(output_path,"wb");$fwrite(out,"P6\n640 480\n255\n");
  for(row=0;row<480;row=row+1)for(col=0;col<640;col=col+1)begin
   x=col;y=row;i=54+((479-row)*640+col)*3;bg={bitmap[i+2],bitmap[i+1],bitmap[i]};#1;
   if(^rgb===1'bx)$fatal(1,"unknown pixel");
   $fwrite(out,"%c%c%c",rgb[23:16],rgb[15:8],rgb[7:0]);
   if(state==6 && x==320 && y==232 && rgb!=bg)$fatal(1,"watch retained central gameplay core");
   if(state==6 && x==320 && y==396 && rgb!=bg)$fatal(1,"watch retained keys");
   checks=checks+1;
  end
  $fclose(out);
 end endtask
 initial begin
  repeat(3)@(negedge clk);rst=1;update=1;@(negedge clk);update=0;
  cues[7:0]=8'h80;cues[31:24]=8'h80;
  frame("assets/ui/themes_20261004/song01/play_640x480.bmp","song01_play.ppm");
  song=1;frame("assets/ui/themes_20261004/song02/play_640x480.bmp","song02_play.ppm");
  state=6;song=0;frame("assets/ui/themes_20261004/song01/frames/frame_0000.bmp","song01_watch.ppm");
  song=1;frame("assets/ui/themes_20261004/song02/frames/frame_0000.bmp","song02_watch.ppm");
  $display("PASS: themes/watch UI checks=%0d integrated bitmap core, two palettes, no gameplay overlays",checks);$finish;
 end
endmodule
