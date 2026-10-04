`timescale 1ns/1ps
module tb_m2v_watch_arbiter;
 reg clk=0,rst=0,a=0,b=0,done=0,valid=0;
 always #5 clk=~clk;
 wire req,owner,busy;wire [31:0] addr;
 reg [31:0] bmp_addr=65536;
 m2v_sector_arbiter dut(.clk(clk),.rst_n(rst),.audio_req(a),.bmp_req(b),.sector_valid(valid),.sector_end(done),
 .audio_addr(32'd8192),.bmp_addr(bmp_addr),.req(req),.addr(addr),.audio_owner(owner),.busy(busy));
 integer i,n=0;
 task accept;begin
  repeat(i%17+3)begin @(negedge clk);if(!req || !busy)$fatal(1,"request lost before delayed acceptance");end
  valid=1;@(negedge clk);valid=0;if(req)$fatal(1,"request held after acceptance");
 end endtask
 task finish;begin accept;repeat(3)@(negedge clk);done=1;@(negedge clk);done=0;end endtask
 initial begin
  repeat(3)@(negedge clk);rst=1;
  for(i=0;i<100;i=i+1)begin
   @(negedge clk);a=1;b=1;@(negedge clk);a=0;b=0;
   if(!req || !owner || addr!=8192)$fatal(1,"PCM did not win simultaneous requests");n=n+1;
   finish;wait(req);@(negedge clk);
   if(owner || addr!=65536)$fatal(1,"queued BMP pulse/address lost");n=n+1;
   finish;repeat(3)@(negedge clk);
   if(req || busy)$fatal(1,"extra transaction");
  end
  // Real bmp_read's level request: held throughout each sector, low during
  // its end pulse, then raised with the incremented address.
  for(i=0;i<20;i=i+1)begin
   @(negedge clk);bmp_addr=65536+i;b=1;
   @(negedge clk);if(!req || owner || addr!=65536+i)$fatal(1,"held BMP start/address");n=n+1;
   accept;
   repeat(7)begin @(negedge clk);if(req)$fatal(1,"duplicate held BMP request");end
   done=1;@(negedge clk);done=0;b=0;
   repeat(3)begin @(negedge clk);if(req || busy)$fatal(1,"stale BMP sector requeued");end
  end
  $display("PASS: WATCH sector priority/queued pulses/held BMP/delayed acceptance transfers=%0d",n);$finish;
 end
 initial begin #100000;$fatal(1,"arbiter timeout");end
endmodule
