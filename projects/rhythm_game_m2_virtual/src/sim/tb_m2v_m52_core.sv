`timescale 1ns/1ps
module tb_m2v_m52_core #(parameter LOOP=1,INTRO=0,SONG=0);
 localparam X=256,Y=160,LBA=INTRO ? 102400:(SONG ? 98304:94208);
 reg game=0,sd=0,pix=0,rst=0,active=0,pause=0,advance=0;
 always #10 game=~game;always #5 sd=~sd;always #20 pix=~pix;
 reg [22:0] position=0;
 reg fs=0;reg [9:0] x=0,y=0;integer scan=0;
 always @(negedge pix)begin
  fs=scan==0;x=X+(scan%128);y=Y+(scan/128);
  if(scan==16383)scan=0;else scan=scan+1;
 end
 wire req,visible;wire [31:0] addr,loaded,rejected,late;
 wire [23:0] rgb;wire [6:0] shown;
 reg valid=0,ended=0;reg [7:0] data=0;
 m2v_local_animation #(.CORE_PROFILE(1),.FRAMES(120),.FIRST_LBA(94208),.SONG2_LBA(98304),.INTRO_LBA(102400),.LOOP(LOOP),.INTRO_PROFILE(INTRO),.SECTOR_TIMEOUT(30000)) dut(.song_select(SONG!=0),.intro_mode(INTRO!=0),.rst_n(rst),.game_clk(game),.sd_clk(sd),.pix_clk(pix),
 .active(active),.paused(pause),.sample_advance(advance),.sample_position(position),
 .frame_start(fs),.scan_x(x),.scan_y(y),.sector_req(req),.sector_addr(addr),
 .sector_valid(valid),.sector_end(ended),.sector_data(data),.visible(visible),.rgb(rgb),
 .loaded_frames(loaded),.rejected_frames(rejected),.late_frames(late),.displayed_frame(shown));
 reg [7:0] media[0:1044479];integer fd,n,sectors=0,delay_cycles=0,corrupt_frame=-1,missing_frame=-1;
 integer base,i,frame_id;
 initial begin
  fd=$fopen("local_animation.bin","rb");if(!fd)$fatal(1,"asset missing");
  n=$fread(media,fd);$fclose(fd);if(n!=1044480)$fatal(1,"asset size");
  forever begin
   @(negedge sd);
   if(req)begin
    base=(addr-LBA)*512;frame_id=(addr-LBA)/17;
    if(base<0 || base+512>1044480)$fatal(1,"local LBA range");
    repeat(delay_cycles)@(negedge sd);
    for(i=0;i<512;i=i+1)begin
     @(negedge sd);valid=1;data=media[base+i];
     if(frame_id==missing_frame)data=255;
     if(frame_id==corrupt_frame && ((addr-LBA)%17)==1 && i==0)data=data^1;
     @(negedge sd);valid=0;
    end
    @(negedge sd);ended=1;sectors=sectors+1;
    @(negedge sd);ended=0;
   end
  end
 end
 integer checks=0,visible_checks=0,hold_frame=-1,saved,old_bank=0,pixel_base;
 reg [15:0] word565;reg [23:0] expected;
 always @(posedge pix)begin
  #1;
  if(rst)begin
   if(dut.front_bank!=old_bank && !fs)$fatal(1,"bank changed during active scan");
   old_bank=dut.front_bank;
   if(hold_frame>=0 && shown!=hold_frame)$fatal(1,"partial/missing/pause changed front shown=%0d hold=%0d time=%t",shown,hold_frame,$time);
   if(dut.front_valid && dut.active_sync[2] && !fs)begin
    pixel_base=shown*8704+512+((y-Y)/2*64+(x-X)/2)*2;
    word565={media[pixel_base+1],media[pixel_base]};
    if(visible!==(word565!=16'hf81f))$fatal(1,"chroma alignment frame=%0d x=%0d y=%0d",shown,x,y);
    expected={word565[15:11],word565[15:13],word565[10:5],word565[10:9],word565[4:0],word565[4:2]};
    if(visible && rgb!==expected)$fatal(1,"RGB/frame atomicity");
    checks=checks+1;if(visible)visible_checks=visible_checks+1;
   end
  end
 end
 task target(input integer f);
  begin @(negedge game);position=f*1600;advance=1;
   repeat(200)@(negedge game);advance=0;end
 endtask
 task show(input integer f);
  begin wait(dut.front_valid && shown==f);repeat(100)@(negedge pix);end
 endtask
 initial begin
  #203;rst=1;active=1;show(0);target(1);show(1);
  saved=rejected;corrupt_frame=2;hold_frame=1;target(2);wait(rejected>saved);
  repeat(10000)@(negedge sd);hold_frame=-1;corrupt_frame=-1;target(3);show(3);
  saved=rejected;missing_frame=4;hold_frame=3;target(4);wait(rejected>saved);
  repeat(10000)@(negedge sd);hold_frame=-1;missing_frame=-1;
  delay_cycles=5000;target(5);wait(dut.state==2);pause=1;
  repeat(30000)@(negedge sd);hold_frame=3;
  repeat(100000)@(negedge sd);if(dut.target!=5)$fatal(1,"pause deadline drift");
  hold_frame=-1;pause=0;delay_cycles=0;show(5);
  // Late loader skips to newest deterministic audio target, never rapid catch-up.
  delay_cycles=10000;target(6);wait(dut.state==2);target(10);
  show(6);delay_cycles=0;show(10);
  target(119);show(119);target(120);
  if(LOOP && !INTRO)show(0);else begin repeat(10000)@(negedge pix);if(shown!=119)$fatal(1,"nonloop end");end
  active=0;position=0;repeat(20000)@(negedge pix);
  if(visible || dut.front_valid)$fatal(1,"inactive retained animation");
  active=1;show(0);target(1);show(1);
  // Excessive token delay: drain, reject, recover; old complete front stays live.
  hold_frame=1;saved=rejected;delay_cycles=40000;target(2);wait(rejected>saved);
  hold_frame=-1;delay_cycles=0;target(3);show(3);
  if(visible_checks<500 || late==0)$fatal(1,"coverage missing");
  $display("PASS: M52 CORE64 local loop=%0d sectors=%0d loaded=%0d rejected=%0d late=%0d pixel_checks=%0d visible=%0d pause/resume/replay/slow/missing/checksum/timeout/atomic",LOOP,sectors,loaded,rejected,late,checks,visible_checks);$finish;
 end
 initial begin #100000000;$fatal(1,"local timeout state=%0d frame=%0d target=%0d",dut.state,shown,dut.target);end
endmodule
