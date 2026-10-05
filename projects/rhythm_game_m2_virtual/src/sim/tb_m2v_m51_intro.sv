`timescale 1ns/1ps
// Shortened PCM transaction fixture. Verifies intro sample-master lifecycle;
// the ramp samples here are simulation evidence, never an intro sound asset.
module tb_m2v_m51_intro #(parameter REAL_ASSET=0);
 localparam N=REAL_ASSET ? 96000:2048,SECTORS=N/256;
 reg clk=0,sd=0,pix=0,rst=0,start=0;always #10 clk=~clk;always #2 sd=~sd;always #17 pix=~pix;
 wire [2:0] state;wire [22:0] pos;wire req,live,take,primed,adv,fault;wire [31:0] addr;
 reg [7:0] data=0;reg valid=0,done=0;wire signed [23:0] pcm;
 m2v_demo_audio #(.INTRO_ENABLE(1),.INTRO_SAMPLES(N),.SAMPLE_BITS(23),.SONG2_ENABLE(1)) audio(.dynamic_enable(1'b0),.dynamic_lba(32'd0),.dynamic_samples(23'd0),.menu_mode(1'b0),
 .rst_n(rst),.game_clk(clk),.sd_clk(sd),.session_live(live),.media_ready(1'b1),.take(take && primed),.intro_mode(state==0),.song_select(1'b0),
 .sector_req(req),.sector_addr(addr),.sector_data(data),.sector_valid(valid),.sector_end(done),.busy(),.pcm(pcm),.sample_position(pos),.sample_advance(adv),.primed(primed),.underflow(fault));
 m2v_game_scene #(.INTRO_AUDIO(1),.INTRO_SAMPLES(N),.GAME_CLK_HZ(480000),.LIFECYCLE(1),.SAMPLE_BITS(23),.SONG2_ENABLE(1),.FORMAL_SONG(1),.EXTERNAL_PCM(1),.M51_VISUAL(1)) scene(.library_capabilities(2'd3),.visual_state(8'd0),.library_selected(),.library_available(32'd3),.library_ready(1'b1),.package_mode(1'b0),.package_packet_samples(23'd0),.library_samples(23'd0),
        .uart_rx(1'b1),.tf_boot_busy(1'b0),.tf_boot_valid(1'b0),.tf_boot_abort(1'b0),.tf_fault(1'b0),.tf_boot_data(8'd0),.tf_prepared(),.tf_committed(),.tf_failed(),.tf_idle(),.uart_tx(),.upload_status(),
        .menu_mode(),
 .rst_n(rst),.game_clk(clk),.pix_clk(pix),.enable(1'b0),.key_rise(4'd0),.cmd_start(start),.cmd_next(1'b0),.cmd_pause(1'b0),.auto_mode(1'b0),
 .pix_frame_start(1'b0),.pixel_x(10'd0),.pixel_y(10'd0),.background_rgb(24'h345678),.demo_pcm(pcm),.audio_position(pos),.audio_advance(adv),
 .audio_take(take),.audio_session_live(live),.pixel_rgb(),.pcm_valid(),.pcm_left(),.pcm_right(),.game_time_ms(),.game_ui_state(state),.selected_song());
 integer n,sectors=0,samples=0,base,fd,bytes_read;
 reg [7:0] actual_pcm[0:191999];
 initial if(REAL_ASSET)begin fd=$fopen("intro.pcm","rb");bytes_read=$fread(actual_pcm,fd);$fclose(fd);if(bytes_read!=192000)$fatal(1,"actual intro asset length");end
 always @(posedge clk)if(rst && adv && state==0)begin
  if(REAL_ASSET && pcm!=={actual_pcm[samples*2+1],actual_pcm[samples*2],8'b0})$fatal(1,"actual intro PCM mismatch %0d",samples);
  samples=samples+1;
 end
 initial forever begin
  @(posedge sd);if(rst && req)begin
   if(addr<90112 || addr>=90112+SECTORS)$fatal(1,"intro wrong PCM source %0d",addr);
   sectors=sectors+1;base=(addr-90112)*256;
   // Delay before initial PCM; intro must not time out on UI wall clock.
   if(sectors==1)repeat(20000)@(posedge sd);
   for(n=0;n<512;n=n+1)begin @(negedge sd);valid=1;data=REAL_ASSET ? actual_pcm[base*2+n]:(n[0] ? ((base+n/2)>>8):(base+n/2));end
   @(negedge sd);valid=0;done=1;@(negedge sd);done=0;
  end
 end
 initial begin
  repeat(5)@(negedge clk);rst=1;
  repeat(2000)@(negedge clk);if(state!=0 || pos!=0)$fatal(1,"intro wall-clock drift before media");
  start=1;@(negedge clk);start=0;if(state!=0)$fatal(1,"intro command incorrectly skips");
  wait(state==1);if(samples!=N || sectors!=SECTORS)$fatal(1,"intro incomplete samples=%0d sectors=%0d",samples,sectors);
  repeat(20000)@(negedge clk);if(state!=1 || live || pos!=0 || sectors!=SECTORS)$fatal(1,"TITLE loops/reuses intro");
  start=1;@(negedge clk);start=0;repeat(10)@(negedge clk);if(state!=2)$fatal(1,"TITLE SELECT failed");
  $display("PASS: M51 one-shot Intro Audio Master %0d exact PCM pops / %0d sectors real_asset=%0d; delayed media holds INTRO; clean TITLE; no repeat; SELECT",N,SECTORS,REAL_ASSET);$finish;
 end
 initial begin #100000000;$fatal(1,"intro fixture timeout");end
endmodule
