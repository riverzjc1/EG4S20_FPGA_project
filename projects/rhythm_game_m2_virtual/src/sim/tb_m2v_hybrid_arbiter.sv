`timescale 1ns/1ps
module tb_m2v_hybrid_arbiter;
 reg clk=0,rst=0,ar=0,br=0,lr=0,valid=0,ended=0;
 always #5 clk=~clk;
 reg [31:0] aa=0,ba=0,la=0;
 wire req;wire [31:0] addr;wire [1:0] owner;
 m2v_hybrid_sector_arbiter dut(.clk(clk),.rst_n(rst),.audio_req(ar),.bmp_req(br),.local_req(lr),
 .audio_addr(aa),.bmp_addr(ba),.local_addr(la),.sector_valid(valid),.sector_end(ended),.req(req),.addr(addr),.owner(owner));
 integer round,k,waits,transfers=0,seen;reg [31:0] selected;
 initial begin
  repeat(3)@(negedge clk);rst=1;
  for(round=0;round<100;round=round+1)begin
   @(negedge clk);aa=1000+round;ba=2000+round;la=3000+round;ar=1;br=1;lr=1;
   @(negedge clk);ar=0;lr=0;seen=0;
   for(k=0;k<3;k=k+1)begin
    wait(req);selected=addr;
    if(k==0 && owner!=1)$fatal(1,"PCM priority");
    if(seen&(1<<owner))$fatal(1,"duplicate owner");seen=seen|(1<<owner);
    if(addr!=(owner==1 ? aa:owner==2 ? la:ba))$fatal(1,"saved address");
    // Late CMD16/token acceptance: request must stay asserted until payload.
    repeat(20+round%7)begin @(negedge clk);if(!req || addr!=selected)$fatal(1,"lost acceptance");end
    valid=1;@(negedge clk);valid=0;
    repeat(3)@(negedge clk);if(req)$fatal(1,"request held after acceptance");
    ended=1;@(negedge clk);ended=0;
    if(owner==0)br=0;
    transfers=transfers+1;
   end
   if(seen!=7)$fatal(1,"starvation");
   repeat(10)@(negedge clk);if(req)$fatal(1,"held BMP requeued");
  end
  $display("PASS: HYBRID arbiter transfers=%0d PCM priority/BMP-local fairness/held BMP/queued pulses/CMD16 delay",transfers);$finish;
 end
 initial begin #1000000;$fatal(1,"arbiter timeout");end
endmodule
