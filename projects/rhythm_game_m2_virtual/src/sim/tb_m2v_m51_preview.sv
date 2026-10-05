`timescale 1ns/1ps
module tb_m2v_m51_preview;
 reg clk=0,rst=0,update=0;always #5 clk=~clk;
 reg [9:0] x=0,y=0;reg [31:0] levels=0;reg [23:0] bg=0;
 reg [2:0] state=1;reg song=0;reg [120:0] cues=0;wire [23:0] rgb;
 m2v_ui_compositor #(.COUNT_BITS(10),.SONG2_FORMAL(1),.M51_VISUAL(1),.JUDGE_BOTTOM(1),.FORMAL_SONG(1),.SONG2_ENABLE(1),.MUSIC_VISUAL(1),.THEMED_UI(1),.WATCH_ENABLE(1)) dut(.library_song(5'd0),.library_available(32'd0),
 .pix_clk(clk),.pix_rst_n(rst),.snapshot_update(update),.pixel_x(x),.pixel_y(y),.background_rgb(bg),
 .cues(cues),.ui_state(state),.selected_song(song),.ui_time_ms(16'd1000),.perfect_count(10'd1023),
 .good_count(10'd0),.miss_count(10'd0),.combo(10'd512),.max_combo(10'd1023),.note_active(4'd0),
 .judge_type(2'd1),.judge_lane(2'd0),.judge_flash_ms(8'd160),.spectrum(levels),.pixel_rgb(rgb));
 reg [7:0] bitmap1[0:921653],bitmap2[0:921653],local_media[0:276479];
 reg [15:0] w;reg [23:0] original,title_pixels[0:307199];
 integer fd,out,row,col,i,f,offset,checks=0,ring_checks=0,key_checks=0;
 initial begin
  fd=$fopen("song1.bmp","rb");i=$fread(bitmap1,fd);$fclose(fd);if(i!=921654)$fatal(1,"bitmap1");
  fd=$fopen("song2.bmp","rb");i=$fread(bitmap2,fd);$fclose(fd);if(i!=921654)$fatal(1,"bitmap2");
  fd=$fopen("local_animation.bin","rb");i=$fread(local_media,fd);$fclose(fd);if(i!=276480)$fatal(1,"local");
  repeat(3)@(negedge clk);rst=1;
  for(f=0;f<8;f=f+1)begin
   state=f<2 ? 1:f<6 ? 6:f==6 ? 3:5;song=f>=4;
   levels=f==2 || f==4 ? 32'h00000000:32'h0000ffff;
   cues=0;cues[7:0]=8'h1a;cues[15:8]=8'h1d;cues[23:16]=8'h10;cues[31:24]=8'h18;
   @(negedge clk);update=1;@(negedge clk);update=0;
   if(dut.perfect_bcd!==16'h1023 || dut.combo_bcd!==16'h0512)$fatal(1,"10bit BCD truncated");
   out=$fopen($sformatf("m51_%02d.ppm",f),"wb");$fwrite(out,"P6\n640 480\n255\n");
   for(row=0;row<480;row=row+1)for(col=0;col<640;col=col+1)begin
    x=col;y=row;i=54+((479-row)*640+col)*3;
    original=song ? {bitmap2[i+2],bitmap2[i+1],bitmap2[i]}:{bitmap1[i+2],bitmap1[i+1],bitmap1[i]};bg=original;
    if(state==6 && !song && col>=480 && col<608 && row>=224 && row<288)begin
     offset=(f*11%60)*4608+512+((row-224)/2*64+(col-480)/2)*2;
     w={local_media[offset+1],local_media[offset]};
     if(w!=0)bg={w[15:11],w[15:13],w[10:5],w[10:9],w[4:0],w[4:2]};
    end
    #1;if(^rgb===1'bx)$fatal(1,"unknown output");
    if(f==0)title_pixels[row*640+col]=rgb;
    if(f==1 && title_pixels[row*640+col]!=rgb)$fatal(1,"TITLE changed with audio levels");
    if(state==6 && row>=350 && rgb!=original)$fatal(1,"LISTEN has game HUD/shadow");
    if(state==6 && dut.music_visible)ring_checks=ring_checks+1;
    if(f==6 && row==430 && (col==128 || col==256 || col==384 || col==512) && rgb!=original)key_checks=key_checks+1;
    $fwrite(out,"%c%c%c",rgb[23:16],rgb[15:8],rgb[7:0]);checks=checks+1;
   end
   $fclose(out);
  end
  if(ring_checks<1000 || key_checks!=4)$fatal(1,"LISTEN ring or formal four keys missing");
  $display("PASS: M51 compositor pixels=%0d TITLE stable LISTEN open lower frame ring_pixels=%0d formal_keys=%0d 10bit four-digit Result",checks,ring_checks,key_checks);$finish;
 end
endmodule
