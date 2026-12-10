`timescale 1ns/1ps
module tb_m2v_piano_page_fade;
reg clk=0,rst_n=0,frame=0,request=0,bank=0,pages=0;
reg [1:0] brightness=0,page_index=0;
reg [9:0] px=200,py=200;
always #20 clk=~clk;
wire commit;wire [23:0] rgb;
m2v_display_extensions #(.INPUT_SETTINGS(1),.PAGE_TRANSITIONS(1)) dut(
 .rst_n(rst_n),.game_clk(clk),.pix_clk(clk),.frame_start(frame),
 .ui_state(3'd3),.song2(1'b0),.key4(1'b0),.brightness_setting(brightness),
 .page_fade_enable(pages),.page_index(page_index),
 .sample_valid(1'b0),.sample(16'sd0),.pixel_x(px),.pixel_y(py),.rgb(24'h204060),
 .switch_request(request),.display_valid(1'b1),.display_bank(bank),.switch_commit(commit),.pixel_rgb(rgb));
integer commits=0,i;reg [5:0] previous_edge=0;reg checked=0;
always @(posedge clk)begin #1;
 if(rst_n)begin
  if(checked && !frame && dut.page_transition.edge_x!=previous_edge)$fatal(1,"Wipe edge changed during active frame");
  previous_edge=dut.page_transition.edge_x;checked=1;
  if(commit)begin commits=commits+1;if(pages && !frame)$fatal(1,"Page commit outside blank");end
 end end
task blank;begin @(negedge clk);frame=1;@(negedge clk);frame=0;repeat(8)@(negedge clk);end endtask
task pulse;begin @(negedge clk);request=1;repeat(3)@(negedge clk);request=0;repeat(3)@(negedge clk);end endtask
task probe(input integer x,input integer y,input [23:0] expected);begin
 @(negedge clk);px=x;py=y;repeat(9)@(negedge clk);
 if(rgb!==expected)$fatal(1,"Wipe pixel (%0d,%0d) got%h expected%h",x,y,rgb,expected);
end endtask
initial begin
 repeat(5)@(negedge clk);rst_n=1;repeat(12)@(negedge clk);
 probe(200,200,24'h204060);
 pages=1;page_index=1;repeat(6)@(negedge clk);pulse();
 // A held request must not bypass the cover on its second/third clock.
 if(commits!=0)$fatal(1,"Held request bypassed cover");
 for(i=1;i<=7;i=i+1)begin
  blank();probe(i*80-1,200,24'hf2ecde);probe(i*80,200,24'h204060);
 end
 if(commits!=0)$fatal(1,"Early commit before full paper cover");
 blank();probe(639,200,24'hf2ecde);
 if(commits!=1 || dut.shown_page!=0)$fatal(1,"Paper cover/commit mismatch");
 blank();blank();probe(0,200,24'hf2ecde);
 if(commits!=1)$fatal(1,"Commit repeated while waiting for bank");
 bank=1;repeat(3)@(negedge clk);
 if(dut.shown_page!=0)$fatal(1,"Page number changed before blank ACK");
 for(i=1;i<=7;i=i+1)begin
  blank();probe(i*80-1,200,24'h204060);probe(i*80,200,24'hf2ecde);
  if(dut.shown_page!=1)$fatal(1,"Page number did not follow bank ACK");
 end
 blank();probe(639,200,24'h204060);
 // Top horizontal bar distinguishes page 2 from page 1; persistent /4.
 probe(580,20,24'hfff9e9);probe(576,16,24'h9a642d);
 repeat(31)blank();probe(576,16,24'h344c45);
 // At 25% global brightness, even the covered frame is still paper-colour.
 brightness=2;repeat(6)@(negedge clk);blank();
 probe(200,200,24'h081018);page_index=2;repeat(6)@(negedge clk);pulse();
 blank();probe(0,200,24'h3c3b37);
 // Leaving piano during cover releases the pending loader transaction.
 pages=0;repeat(5)@(negedge clk);blank();probe(0,200,24'h081018);
 if(commits!=2)$fatal(1,"Cancelled page switch did not release loader");
 // A direct ordinary request is one cycle wide, as in the real loader.
 @(negedge clk);request=1;@(negedge clk);request=0;repeat(3)@(negedge clk);
 if(commits!=3)$fatal(1,"Ordinary switch no longer direct");
 $display("PASS: paper cover/reveal edges, vblank-only publication, held request, ACK page number, highlighted N/4 badge, 25%% brightness, cancellation and direct switch");$finish;
end
initial begin #200000;$fatal(1,"Page wipe timeout");end
endmodule
