`timescale 1ns/1ps
module tb_m2v_m51_formal;
 reg clk=0,rst=0,enable=1,advance=0,auto_mode=0;
 always #10 clk=~clk;
 reg [22:0] pos=0;reg [3:0] keys=0;
 wire [9:0] p,g,m,combo,max_combo;wire [120:0] cues;
 m2v_song_game #(.COUNT_BITS(10),.SONG2_FORMAL(1),.SONG2_ENABLE(1),.SAMPLE_BITS(23)) dut(
        .custom_mode(1'b0),.custom_targets(92'd0),.custom_counts(44'd0),.custom_target_valid(4'd0),.custom_heads(),
 .clk(clk),.rst_n(rst),.enable(enable),.advance(advance),.auto_mode(auto_mode),.song_select(1'b1),
 .sample_position(pos),.key_rise(keys),.perfect_count(p),.good_count(g),.miss_count(m),
 .combo(combo),.max_combo(max_combo),.game_time_ms(),.judge_type(),.judge_lane(),.judge_flash_ms(),.cues(cues),.auto_keys());
 task reset;
 begin @(negedge clk);rst=0;pos=0;keys=0;enable=1;auto_mode=0;advance=0;repeat(4)@(negedge clk);rst=1;repeat(4)@(negedge clk);end
 endtask
 integer run,l,total,doubles,t,first_lane,first_target,offset,k,visible_checks=0;
 reg [3:0] chord;reg [120:0] saved;
 initial begin
  for(run=0;run<2;run=run+1)begin
   reset;total=0;doubles=0;
   while(total<226)begin
    t=8388607;
    for(l=0;l<4;l=l+1)if(dut.head[l]<dut.count[l] && dut.target[l]<t)t=dut.target[l];
    // For every actual event, verify each nearest-head preview reaches arrival.
    @(negedge clk);pos=t-19200;#1;
    for(l=0;l<4;l=l+1)if(dut.target[l]==t && !cues[l*8+4])$fatal(1,"400ms future cue missing");
    @(negedge clk);pos=t;chord=0;
    for(l=0;l<4;l=l+1)if(dut.head[l]<dut.count[l] && dut.target[l]==t)begin
     chord[l]=1;total=total+1;visible_checks=visible_checks+1;
    end
    if($countones(chord)==2)doubles=doubles+1;
    keys=chord;@(negedge clk);keys=0;
    if(p!=total || g!=0 || m!=0 || combo!=total)$fatal(1,"formal manual duplicate/drop event %0d",total);
    if(total>100 && total<105)begin
     enable=0;saved=cues;repeat(20)@(negedge clk);
     if(cues!==saved || p!=total)$fatal(1,"paused manual cue changed");enable=1;
    end
   end
   if(p!=226 || max_combo!=226 || doubles!=12)$fatal(1,"formal complete count/chords");
   for(l=0;l<4;l=l+1)if(dut.head[l]!=dut.count[l])$fatal(1,"lane cursor wrap");
  end
  for(k=0;k<6;k=k+1)begin
   reset;first_target=8388607;first_lane=0;
   for(l=0;l<4;l=l+1)if(dut.target[l]<first_target)begin first_target=dut.target[l];first_lane=l;end
   case(k)0:offset=-4800;1:offset=4800;2:offset=-14400;3:offset=14400;4:offset=-14401;5:offset=14401;endcase
   @(negedge clk);pos=first_target+offset;keys=k==5 ? 0:(1<<first_lane);
   @(negedge clk);keys=0;
   if(k<2 && p!=1)$fatal(1,"PERFECT boundary");
   if(k==2 || k==3)if(g!=1)$fatal(1,"GOOD boundary");
   if(k==4 && (p!=0 || g!=0 || m!=0))$fatal(1,"early out-of-window");
   if(k==5 && m!=1)$fatal(1,"MISS boundary");
  end
  $display("PASS: M51 Formal manual two runs 226 notes 12 doubles; 400ms cues checks=%0d; signed judgement boundaries; pause/replay",visible_checks);
  $finish;
 end
endmodule
