`timescale 1ns/1ps
module tb_m2v_piano_long_auto;
reg clk=0,rst_n=0,session=0,enable=0,write=0;always #10 clk=~clk;
reg [10:0] address=0;reg [7:0] data=0,program_data[0:2047];reg [22:0] position=0;
wire [24:0] target;wire [22:0] onset,duration;wire ready,finished,valid,pressed;wire [7:0] token;
wire [6:0] note;wire [22:0] stamp;wire [10:0] perfect,good,combo,max_combo,total,correct,wrong,missed;
m2v_piano_engine #(.PERFORMANCE_ONLY(1)) engine(.clk(clk),.rst_n(rst_n),.session(session),.enable(enable),
 .sample_position(position),.group_count(8'd128),.load_write(write),.load_address(address),.load_data(data),
 .key_valid(valid),.key_note(note),.key_pressed(pressed),.key_sample(stamp),
 .target_notes(target),.target_onset(onset),.target_duration(duration),.target_ready(ready),.group_token(token),
 .perfect_count(perfect),.good_count(good),.combo(combo),.max_combo(max_combo),.total(total),.correct(correct),.wrong(wrong),.missed(missed),
 .extra(),.short_notes(),.early_count(),.late_count(),.complete_chords(),.chord_count(),.finished(finished),.feedback(),.visual(),.input_overflow());
m2v_piano_demo_input input_path(.clk(clk),.rst_n(rst_n),.session(session),.enable(enable),.auto_mode(1'b1),.key4_rise(1'b0),
 .sample_position(position),.target_notes(target),.target_onset(onset),.target_duration(duration),.target_ready(ready),.group_token(token),
 .physical_valid(1'b0),.physical_note(7'd0),.physical_pressed(1'b0),.physical_sample(23'd0),
 .key_valid(valid),.key_note(note),.key_pressed(pressed),.key_sample(stamp));
integer presses=0,releases=0,i,n,before_count,expected;reg [24:0] held=0,mask;reg [22:0] close_at;
always @(posedge clk)if(rst_n && valid)begin
 if(note<48 || note>72)$fatal(1,"Auto pitch outside physical keyboard");
 if(pressed)begin if(!enable || held[note-48])$fatal(1,"Duplicate/paused Auto press");held[note-48]=1;presses=presses+1;end
 else begin if(!held[note-48])$fatal(1,"Auto release without held key");held[note-48]=0;releases=releases+1;end
end
initial begin
 $readmemh("piano-long.hex",program_data);
 repeat(5)@(negedge clk);rst_n=1;
 for(i=0;i<2048;i=i+1)begin @(negedge clk);write=1;address=i;data=program_data[i];end
 @(negedge clk);write=0;session=1;enable=1;
 for(i=0;i<128;i=i+1)begin
  wait(ready && token==i);@(negedge clk);position=onset-1;close_at=onset+duration;mask=target;
  before_count=presses;repeat(80)@(negedge clk);if(presses!=before_count)$fatal(1,"Early Auto press");
  if(i==32 || i==64 || i==96)begin enable=0;repeat(100)@(negedge clk);
   if(presses!=before_count || held!=0)$fatal(1,"Pause advanced Auto");enable=1;end
  position=onset;repeat(80)@(negedge clk);expected=0;
  for(n=0;n<25;n=n+1)if(mask[n])expected=expected+1;
  if(presses-before_count!=expected || held!==mask)$fatal(1,"Wrong Auto chord group %0d",i);
  position=close_at;repeat(80)@(negedge clk);if(held!=0)$fatal(1,"Auto did not release group %0d",i);
  position=close_at+1;
 end
 wait(finished);repeat(20)@(negedge clk);
 if(presses!=130 || releases!=130 || {perfect,good,combo,max_combo,total,correct,wrong,missed}!=0)$fatal(1,"Long performance totals/scoring");
 $display("PASS: all 128 actual DAT groups, 130 Auto key presses/releases, three pauses, final chord and no scoring in 90-second performance mode");$finish;
end
initial begin #10000000;$fatal(1,"Long Auto watchdog");end
endmodule
