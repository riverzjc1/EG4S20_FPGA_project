`timescale 1ns/1ps
module tb_m2v_m51_library_ui;
 reg clk=0,rst=0,update=0;always #5 clk=~clk;
 reg [9:0] x=0,y=0;reg [23:0] bg=0;
 reg [4:0] selected=0;reg [31:0] available=32'h0010000f;
 wire [23:0] rgb;
 m2v_ui_compositor #(.LIBRARY_ENABLE(1),.CUSTOM_ENABLE(1),.COUNT_BITS(11),.SONG2_FORMAL(1),.M51_VISUAL(1),.JUDGE_BOTTOM(1),.FORMAL_SONG(1),.SONG2_ENABLE(1),.MUSIC_VISUAL(1),.THEMED_UI(1),.WATCH_ENABLE(1)) dut(
 .library_song(selected),.library_available(available),.pix_clk(clk),.pix_rst_n(rst),.snapshot_update(update),
 .pixel_x(x),.pixel_y(y),.background_rgb(bg),.cues(121'd0),.ui_state(3'd2),.selected_song(selected!=0),
 .ui_time_ms(16'd0),.perfect_count(11'd0),.good_count(11'd0),.miss_count(11'd0),.combo(11'd0),.max_combo(11'd0),
 .note_active(4'd0),.judge_type(2'd0),.judge_lane(2'd0),.judge_flash_ms(8'd0),.spectrum(32'd0),.pixel_rgb(rgb));
 reg [7:0] bitmap[0:921653];integer fd,out,row,col,i,f,checks=0;
 initial begin
  fd=$fopen("song1.bmp","rb");i=$fread(bitmap,fd);$fclose(fd);if(i!=921654)$fatal(1,"bitmap");
  repeat(3)@(negedge clk);rst=1;
  for(f=0;f<4;f=f+1)begin
   selected=f==0 ? 0:f==1 ? 2:f==2 ? 3:19;
   available=f==3 ? 32'h001fffff:32'h0010000f;
   @(negedge clk);update=1;@(negedge clk);update=0;
   if(dut.page_right!=(f==0 ? 1:f==1 ? 3:20))$fatal(1,"next valid menu card");
   out=$fopen($sformatf("library_%02d.ppm",f),"wb");$fwrite(out,"P6\n640 480\n255\n");
   for(row=0;row<480;row=row+1)for(col=0;col<640;col=col+1)begin
    x=col;y=row;i=54+((479-row)*640+col)*3;bg={bitmap[i+2],bitmap[i+1],bitmap[i]};
    #1;if(^rgb===1'bx)$fatal(1,"unknown menu output");
    $fwrite(out,"%c%c%c",rgb[23:16],rgb[15:8],rgb[7:0]);checks=checks+1;
   end
   $fclose(out);
  end
  $display("PASS: M51 library UI current/next cards sparse directory/full20/CUSTOM pixels=%0d",checks);$finish;
 end
endmodule
