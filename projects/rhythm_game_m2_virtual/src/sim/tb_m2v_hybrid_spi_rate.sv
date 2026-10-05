`timescale 1ns/1ps
// Pin-level throughput/stress fixture: actual official SD IP and all three
// clients, no encrypted SDRAM/HDMI timing overhead. Not a physical card test.
module tb_m2v_hybrid_spi_rate #(parameter CORE_PROFILE=0,TOKEN_DELAY=160);
 reg sd=0,game=0,pix=0,rst=0;always #5 sd=~sd;always #10 game=~game;always #20 pix=~pix;
 wire init,cs,sck,mosi,miso,req,valid,ended;wire [31:0] addr;wire [7:0] data;
 wire [1:0] owner;
 wire ar,lr;wire [31:0] aa,la;reg br=0;reg [31:0] ba=4096;
 reg bmp_inflight=0;integer background_sectors=0;
 always @(posedge sd)begin
  br<=0;
  if(rst && init && !bmp_inflight && background_sectors<128)begin br<=1;bmp_inflight<=1;end
  if(ended && owner==0)begin bmp_inflight<=0;ba<=ba+1; background_sectors=background_sectors+1;end
 end
 m2v_hybrid_sector_arbiter arb(.clk(sd),.rst_n(rst),.audio_req(ar),.bmp_req(br),.local_req(lr),
 .audio_addr(aa),.bmp_addr(ba),.local_addr(la),.sector_valid(valid),.sector_end(ended),.req(req),.addr(addr),.owner(owner));
 sd_card_top #(.SPI_LOW_SPEED_DIV(0),.SPI_HIGH_SPEED_DIV(0)) controller(.clk(sd),.rst(!rst),
 .SD_nCS(cs),.SD_DCLK(sck),.SD_MOSI(mosi),.SD_MISO(miso),.sd_init_done(init),
 .sd_sec_read(req),.sd_sec_read_addr(addr),.sd_sec_read_data(data),.sd_sec_read_data_valid(valid),.sd_sec_read_end(ended),
 .sd_sec_write(1'b0),.sd_sec_write_addr(32'd0),.sd_sec_write_data(8'd0),.sd_sec_write_data_req(),.sd_sec_write_end());
 m2v_sd_card_model #(.CORE_PROFILE(CORE_PROFILE),.FORMAL_MEDIA(1),.ANIMATION(1),.WATCH_SUPPORT(1),.HYBRID_SUPPORT(1),.TOKEN_DELAY(TOKEN_DELAY)) card(
 .cs(cs),.sck(sck),.mosi(mosi),.miso(miso),.read_commands());
 reg take=0,paused=0;integer divider=0;
 wire primed,underflow,advance;wire [22:0] position;wire signed [23:0] pcm;
 always @(posedge game)begin
  take<=0;
  if(divider==1041)begin divider<=0;take<=primed && !paused;end else divider<=divider+1;
 end
 m2v_demo_audio #(.SAMPLE_BITS(23)) audio(.dynamic_enable(1'b0),.dynamic_lba(32'd0),.dynamic_samples(23'd0),.menu_mode(1'b0),.intro_mode(1'b0),.rst_n(rst),.sd_clk(sd),.game_clk(game),.session_live(init),.song_select(1'b0),
 .media_ready(init),.take(take),.sector_req(ar),.sector_addr(aa),.sector_data(data),
 .sector_valid(valid && owner==1),.sector_end(ended && owner==1),.busy(),.pcm(pcm),
 .sample_position(position),.sample_advance(advance),.primed(primed),.underflow(underflow));
 integer display_counter=0;reg fs=0;
 always @(posedge pix)begin fs<=display_counter==0;if(display_counter==419999)display_counter<=0;else display_counter<=display_counter+1;end
 wire [31:0] loaded,rejected,late;wire [(CORE_PROFILE ? 7:6)-1:0] shown;
 m2v_local_animation #(.CORE_PROFILE(CORE_PROFILE),.FRAMES(CORE_PROFILE ? 120:60),.FIRST_LBA(CORE_PROFILE ? 94208:81920)) local_layer(.song_select(1'b0),.intro_mode(1'b0),.rst_n(rst),.game_clk(game),.sd_clk(sd),.pix_clk(pix),
 .active(init),.paused(paused),.sample_advance(advance),.sample_position(position),.frame_start(fs),
 .scan_x(10'd480),.scan_y(10'd224),.sector_req(lr),.sector_addr(la),.sector_valid(valid && owner==2),
 .sector_end(ended && owner==2),.sector_data(data),.visible(),.rgb(),.loaded_frames(loaded),.rejected_frames(rejected),.late_frames(late),.displayed_frame(shown));
 integer samples=0,sectors=0,local_sectors=0,audio_sectors=0,old_busy=0;
 realtime transaction_begin,total_busy=0,first_issue=0,last_end;
 always @(posedge sd)begin
  if(arb.busy && !old_busy)begin transaction_begin=$realtime;if(sectors==0)first_issue=$realtime;end
  old_busy=arb.busy;
  if(ended)begin
   total_busy=total_busy+$realtime-transaction_begin;last_end=$realtime;sectors=sectors+1;
   if(owner==2)local_sectors=local_sectors+1;if(owner==1)audio_sectors=audio_sectors+1;
  end
 end
 always @(posedge game)if(rst)begin
  if(underflow)$fatal(1,"stress PCM underflow");
  if(advance)begin
   if(pcm!=={card.pcm[samples*2+1],card.pcm[samples*2],8'd0})$fatal(1,"stress PCM order");
   samples=samples+1;
  end
 end
 integer saved,saved_target;
 initial begin
  #203;rst=1;wait(samples>=3200);@(negedge game);paused=1;
  repeat(100)@(negedge game);saved=samples;saved_target=local_layer.target;
  repeat(250000)@(negedge game);
  if(saved!=samples || saved_target!=local_layer.target)$fatal(1,"stress pause drift");
  paused=0;wait(samples>=8000 && loaded>=5 && background_sectors==128);
  if(rejected!=0)$fatal(1,"stress rejects");
  $display("INFO: HYBRID sustained_model_MBps=%0.6f span_model_MBps=%0.6f busy_ms=%0.6f span_ms=%0.6f",sectors*512*1000.0/total_busy,sectors*512*1000.0/(last_end-first_issue),total_busy/1000000.0,(last_end-first_issue)/1000000.0);
  $display("PASS: HYBRID pin-level stress sectors=%0d background=%0d audio=%0d local=%0d samples=%0d loaded=%0d shown=%0d token_delay=%0d no_underflow pause/resume",sectors,background_sectors,audio_sectors,local_sectors,samples,loaded,shown,TOKEN_DELAY);$finish;
 end
 initial begin #500000000;$fatal(1,"stress timeout samples=%0d loaded=%0d",samples,loaded);end
endmodule
