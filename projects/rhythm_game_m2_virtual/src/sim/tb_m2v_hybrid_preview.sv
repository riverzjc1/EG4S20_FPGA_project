`timescale 1ns/1ps
// Render the actual compositor with HDV1 decoded resource pixels, not a UI mockup.
module tb_m2v_hybrid_preview;
 reg clk=0,rst=0,update=0;always #5 clk=~clk;
 reg [9:0] x=0,y=0;reg [31:0] spectrum=0;reg [23:0] bg=0;
 reg [120:0] cues=0;reg [1:0] judge=1;wire [23:0] rgb;
 m2v_ui_compositor #(.JUDGE_BOTTOM(1),.FORMAL_SONG(1),.SONG2_ENABLE(1),.MUSIC_VISUAL(1),.THEMED_UI(1),.WATCH_ENABLE(1)) dut(.library_song(5'd0),.library_available(32'd0),
 .pix_clk(clk),.pix_rst_n(rst),.snapshot_update(update),.pixel_x(x),.pixel_y(y),.background_rgb(bg),
 .cues(cues),.ui_state(3'd3),.selected_song(1'b0),.ui_time_ms(16'd1000),.perfect_count(8'd60),
 .good_count(8'd0),.miss_count(8'd0),.combo(8'd42),.max_combo(8'd60),.note_active(4'd0),
 .judge_type(judge),.judge_lane(2'd0),.judge_flash_ms(8'd160),.spectrum(spectrum),.pixel_rgb(rgb));
 reg [7:0] bitmap[0:921653],local_media[0:276479];
 reg [15:0] w;reg [23:0] original;
 integer fd,out,row,col,i,f,offset,checks=0,glyph_checks=0;
 initial begin
  fd=$fopen("play_640x480.bmp","rb");i=$fread(bitmap,fd);$fclose(fd);if(i!=921654)$fatal(1,"bitmap");
  fd=$fopen("local_animation.bin","rb");i=$fread(local_media,fd);$fclose(fd);if(i!=276480)$fatal(1,"local resource");
  repeat(3)@(negedge clk);rst=1;
  for(f=0;f<60;f=f+1)begin
   spectrum={16'd0,4'(f%16),4'((f+4)%16),4'((f+8)%16),4'((f+12)%16)};
   cues=0;cues[7:0]=8'h10|(15-f%16);cues[31:24]=8'h10|((f+8)%16);
   judge=f<20 ? 1:f<40 ? 2:3;
   @(negedge clk);update=1;@(negedge clk);update=0;
   out=$fopen($sformatf("preview_%04d.ppm",f),"wb");$fwrite(out,"P6\n640 480\n255\n");
   for(row=0;row<480;row=row+1)for(col=0;col<640;col=col+1)begin
    x=col;y=row;i=54+((479-row)*640+col)*3;original={bitmap[i+2],bitmap[i+1],bitmap[i]};bg=original;
    if(col>=480 && col<608 && row>=224 && row<288)begin
     offset=f*4608+512+((row-224)/2*64+(col-480)/2)*2;
     w={local_media[offset+1],local_media[offset]};
     if(w!=0)bg={w[15:11],w[15:13],w[10:5],w[10:9],w[4:0],w[4:2]};
    end
    #1;
    if(^rgb===1'bx)$fatal(1,"unknown output");
    if(row>=354 && row<394 && col<200 && col>10 && rgb!=original)$fatal(1,"large bottom shadow");
    if(col==320 && row==450 && rgb!=original)$fatal(1,"bottom background blocked");
    if(row>=358 && row<390 && col>=236 && col<404 && rgb!=original)glyph_checks=glyph_checks+1;
    $fwrite(out,"%c%c%c",rgb[23:16],rgb[15:8],rgb[7:0]);checks=checks+1;
   end
   $fclose(out);
  end
  if(glyph_checks<500)$fatal(1,"bottom judgement missing");
  $display("PASS: HYBRID compositor pixels=%0d bottom_glyphs=%0d 60 resource frames safe zones no bottom panel",checks,glyph_checks);$finish;
 end
endmodule
