`timescale 1ns/1ps
// Synthetic capacity test only; this ROM is not a music asset or production source.
module m2v_song02_chart_rom #(parameter FORMAL_CHART=0)(input [1:0] lane,input [7:0] index,output [22:0] target,output [8:0] count);
 assign count=130;assign target=12000+index*48000;
endmodule
module tb_m2v_m51_capacity;
 reg clk=0,pix=0,rst=0,advance=0,frame=0;always #10 clk=~clk;always #17 pix=~pix;
 reg [22:0] pos=0;wire [9:0] p,g,m,c,mc,pp,pm;
 wire [120:0] cues;wire [3:0] ak;
 m2v_song_game #(.COUNT_BITS(10),.SONG2_ENABLE(1),.SONG2_FORMAL(1),.SAMPLE_BITS(23)) dut(
        .custom_mode(1'b0),.custom_targets(92'd0),.custom_counts(44'd0),.custom_target_valid(4'd0),.custom_heads(),
 .clk(clk),.rst_n(rst),.enable(1'b1),.advance(advance),.auto_mode(1'b1),.song_select(1'b1),.sample_position(pos),.key_rise(4'd0),
 .perfect_count(p),.good_count(g),.miss_count(m),.combo(c),.max_combo(mc),.game_time_ms(),.judge_type(),.judge_lane(),.judge_flash_ms(),.cues(cues),.auto_keys(ak));
 m2v_ui_snapshot #(.COUNT_BITS(10),.FORMAL_CUES(1)) snap(.src_visual(10'd768),.pix_visual(),.pix_library_song(),.pix_library_available(),.src_library_song(5'd0),.src_library_available(32'd0),
 .src_clk(clk),.src_rst_n(rst),.src_ui_state(3'd5),.src_selected_song(1'b1),.src_time_ms(16'd0),
 .src_perfect_count(p),.src_good_count(g),.src_miss_count(m),.src_combo(c),.src_max_combo(mc),.src_note_active(4'd0),
 .src_judge_type(2'd0),.src_judge_lane(2'd0),.src_judge_flash_ms(8'd0),.src_spectrum(32'd0),.src_cues(cues),.pix_cues(),
 .pix_clk(pix),.pix_rst_n(rst),.pix_snapshot_request(frame),.pix_snapshot_update(),.pix_ui_state(),.pix_selected_song(),.pix_time_ms(),
 .pix_perfect_count(pp),.pix_good_count(),.pix_miss_count(),.pix_combo(),.pix_max_combo(pm),.pix_note_active(),.pix_judge_type(),.pix_judge_lane(),.pix_judge_flash_ms(),.pix_spectrum());
 integer run,k;
 initial begin
  for(run=0;run<2;run=run+1)begin
   @(negedge clk);rst=0;pos=0;advance=0;repeat(5)@(negedge clk);rst=1;repeat(5)@(negedge clk);
   for(k=0;k<130;k=k+1)begin
    @(negedge clk);pos=12000+k*48000;advance=1;
    @(negedge clk);advance=0;repeat(3)@(negedge clk);
    if(p!=(k+1)*4 || c!=p || g!=0 || m!=0)$fatal(1,"capacity overflow/cursor at %0d p=%0d",k,p);
   end
   for(k=0;k<6;k=k+1)begin @(negedge pix);frame=1;@(negedge pix);frame=0;repeat(20)@(negedge pix);end
   if(pp!=520 || pm!=520)$fatal(1,"snapshot >255 truncated");
   if(dut.head[0]!=130 || dut.head[3]!=130)$fatal(1,"cursor >127 wrapped");
  end
  $display("PASS: M51 synthetic 520 notes / 130 per lane twice; 10bit P/combo/max/CDC and 8bit lane cursor");$finish;
 end
endmodule
