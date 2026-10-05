`timescale 1ns/1ps
// Actual four-second intro and fifteen-and-three-quarter-second menu PCM,
// plus real song excerpts. The shared player must flush source transitions.
module tb_m2v_m52_audio;
 localparam N=144000,INTRO_N=192000,MENU_N=756000;
 reg clk=0,sd=0,pix=0,rst=0,start=0,next_song=0,pause=0;
 reg [3:0] keys=0;
 always #10 clk=~clk;always #2 sd=~sd;always #17 pix=~pix;
 wire [2:0] state;wire song,menu,req,live,take,primed,adv,fault;
 wire [22:0] pos;wire [31:0] addr;wire signed [23:0] pcm,left,right;wire pcm_valid;
 reg [7:0] data=0;reg valid=0,done=0;
 m2v_demo_audio #(.INTRO_ENABLE(1),.INTRO_SAMPLES(INTRO_N),.INTRO_FIRST_SECTOR(116736),.MENU_ENABLE(1),.MENU_SAMPLES(MENU_N),.MENU_FIRST_SECTOR(106496),.SAMPLE_COUNT(N),.SAMPLE_BITS(23),.SONG2_ENABLE(1),.SONG2_SAMPLES(N)) audio(.dynamic_enable(1'b0),.dynamic_lba(32'd0),.dynamic_samples(23'd0),
 .rst_n(rst),.game_clk(clk),.sd_clk(sd),.session_live(live),.media_ready(1'b1),.take(take && primed),.intro_mode(state==0),.menu_mode(menu),.song_select(song),
 .sector_req(req),.sector_addr(addr),.sector_data(data),.sector_valid(valid),.sector_end(done),.busy(),.pcm(pcm),.sample_position(pos),.sample_advance(adv),.primed(primed),.underflow(fault));
 m2v_game_scene #(.INTRO_AUDIO(1),.INTRO_SAMPLES(INTRO_N),.MENU_AUDIO(1),.MENU_SAMPLES(MENU_N),.SFX_AUDIO(1),.AUDIO_SAMPLES(N),.SONG2_SAMPLES(N),.GAME_CLK_HZ(480000),.LIFECYCLE(1),.SAMPLE_BITS(23),.COUNT_BITS(10),.SONG2_FORMAL(1),.SONG2_ENABLE(1),.FORMAL_SONG(1),.EXTERNAL_PCM(1),.M51_VISUAL(1),.WATCH_ENABLE(1)) scene(.library_capabilities(2'd3),.visual_state(8'd0),.library_selected(),.library_available(32'd3),.library_ready(1'b1),.package_mode(1'b0),.package_packet_samples(23'd0),.library_samples(23'd0),
        .uart_rx(1'b1),.tf_boot_busy(1'b0),.tf_boot_valid(1'b0),.tf_boot_abort(1'b0),.tf_fault(1'b0),.tf_boot_data(8'd0),.tf_prepared(),.tf_committed(),.tf_failed(),.tf_idle(),.uart_tx(),.upload_status(),
 .rst_n(rst),.game_clk(clk),.pix_clk(pix),.enable(1'b0),.key_rise(keys),.cmd_start(start),.cmd_next(next_song),.cmd_pause(pause),.auto_mode(1'b1),
 .pix_frame_start(1'b0),.pixel_x(10'd0),.pixel_y(10'd0),.background_rgb(24'h345678),.demo_pcm(pcm),.audio_position(pos),.audio_advance(adv),
 .audio_take(take),.audio_session_live(live),.menu_mode(menu),.pixel_rgb(),.pcm_valid(pcm_valid),.pcm_left(left),.pcm_right(right),.game_time_ms(),.game_ui_state(state),.selected_song(song));
 reg [7:0] intro_pcm[0:383999],menu_pcm[0:1511999],song1_pcm[0:N*2-1],song2_pcm[0:N*2-1];
 integer fd,n,i,base,source,requests=0,pops=0,intro_pops=0,menu_starts=0,game_starts=0,fx_samples=0,saved,played_songs=0;
 reg [15:0] expected;
 initial begin
  fd=$fopen("intro.pcm","rb");n=$fread(intro_pcm,fd);$fclose(fd);if(n!=384000)$fatal(1,"intro asset");
  fd=$fopen("menu.pcm","rb");n=$fread(menu_pcm,fd);$fclose(fd);if(n!=1512000)$fatal(1,"menu asset");
  fd=$fopen("song1.pcm","rb");n=$fread(song1_pcm,fd);$fclose(fd);if(n!=N*2)$fatal(1,"song1 asset");
  fd=$fopen("song2.pcm","rb");n=$fread(song2_pcm,fd);$fclose(fd);if(n!=N*2)$fatal(1,"song2 asset");
 end
 always @(posedge clk)if(rst && adv)begin
  if(state==0)begin expected={intro_pcm[pos*2+1],intro_pcm[pos*2]};intro_pops=intro_pops+1;end
  else if(menu)begin expected={menu_pcm[pos*2+1],menu_pcm[pos*2]};if(pos==0)menu_starts=menu_starts+1;end
  else begin expected=song ? {song2_pcm[pos*2+1],song2_pcm[pos*2]}:{song1_pcm[pos*2+1],song1_pcm[pos*2]};if(pos==0)game_starts=game_starts+1;end
  if(pcm!=={expected,8'd0})$fatal(1,"source leak state=%0d song=%0d pos=%0d",state,song,pos);
  pops=pops+1;
 end
 always @(posedge clk)begin
  #1;
  if(rst && pcm_valid && scene.formal_audio.feedback_mix.effect_active && left!=pcm)fx_samples=fx_samples+1;
 end
 initial forever begin
  @(posedge sd);if(rst && req)begin
   requests=requests+1;
   if(addr>=116736 && addr<116736+750)begin source=0;base=(addr-116736)*512;end
   else if(addr>=106496 && addr<106496+2954)begin source=1;base=(addr-106496)*512;end
   else if(addr>=8192 && addr<8192+(N+255)/256)begin source=2;base=(addr-8192)*512;end
   else if(addr>=32768 && addr<32768+(N+255)/256)begin source=3;base=(addr-32768)*512;end
   else $fatal(1,"invalid PCM LBA %0d",addr);
   if(requests==1)repeat(20000)@(posedge sd);
   // Slow CMD17 makes menu -> song transition occur during an accepted read.
   repeat(400)@(posedge sd);
   for(i=0;i<512;i=i+1)begin
    @(negedge sd);valid=1;
    case(source)
     0:data=intro_pcm[base+i];
     1:data=(base+i<MENU_N*2) ? menu_pcm[base+i]:0;
     2:data=(base+i<N*2) ? song1_pcm[base+i]:0;
     3:data=(base+i<N*2) ? song2_pcm[base+i]:0;
    endcase
   end
   @(negedge sd);valid=0;done=1;@(negedge sd);done=0;
  end
 end
 task command(input integer kind);
  begin @(negedge clk);case(kind)0:start=1;1:next_song=1;2:pause=1;endcase
   @(negedge clk);start=0;next_song=0;pause=0;end
 endtask
 initial begin
  repeat(5)@(negedge clk);rst=1;wait(state==1);
  if(intro_pops!=INTRO_N)$fatal(1,"intro not complete");
  wait(menu_starts>=3);if(state!=1 || scene.perfect_count!=0)$fatal(1,"standby drift/scoring");
  command(0);wait(state==2);wait(audio.inflight);command(0);wait(state==3);wait(pos>6000);
  command(2);wait(state==4);saved=pos;repeat(10000)@(negedge clk);if(pos!=saved)$fatal(1,"pause drift from SFX");
  command(2);wait(state==3);wait(state==5);
  if(scene.perfect_count==0 || scene.miss_count!=0)$fatal(1,"real Auto judgement excerpt failed");
  command(0);wait(state==2);command(1);wait(song);keys=4'b0100;command(0);keys=0;wait(state==6);wait(pos>6000);
  command(2);wait(state==7);saved=pos;repeat(10000)@(negedge clk);if(pos!=saved)$fatal(1,"LISTEN pause drift");
  command(2);wait(state==6);wait(state==5);if(scene.perfect_count || scene.good_count || scene.miss_count)$fatal(1,"LISTEN counted");
  command(0);wait(state==2);command(0);wait(state==3);wait(state==5);
  if(game_starts!=3 || intro_pops!=INTRO_N || fx_samples<100 || fault)$fatal(1,"coverage/underflow starts=%0d fx=%0d fault=%0d",game_starts,fx_samples,fault);
  $display("PASS: M52 actual intro=%0d PCM; menu loops=%0d; cold source switches/replay=%0d; actual song excerpts/manual pause/LISTEN no scoring; SFX output samples=%0d; all %0d PCM pops exact; requests=%0d",intro_pops,menu_starts,game_starts,fx_samples,pops,requests);$finish;
 end
 initial begin #1000000000;$fatal(1,"audio timeout state=%0d pos=%0d menu_starts=%0d",state,pos,menu_starts);end
endmodule
