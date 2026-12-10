`timescale 1ns/1ps
// Real lifecycle/Auto counters plus the shared settings snapshot mailbox.
module tb_m2v_result_settings;
reg clk=0,rst_n=0;always #10 clk=~clk;
reg start=0,next=0,pause=0,auto_on=1,frame=0,quality_set=0,quality=0;
reg [3:0] keys=0;reg [22:0] position=0;
wire [2:0] ui;wire [4:0] selected;wire take,live;
m2v_game_scene #(.MODE_MENU(1),.PIANO_ENABLE(1),.LIBRARY_ENABLE(1),.EVENT_ENABLE(1),.CUSTOM_ENABLE(1),.TF_CUSTOM_ENABLE(1),
 .GAME_CLK_HZ(960000),.LIFECYCLE(1),.FORMAL_SONG(1),.SONG2_ENABLE(1),.SONG2_FORMAL(1),
 .SFX_AUDIO(1),.MENU_AUDIO(1),.EXTERNAL_PCM(1),.WATCH_ENABLE(1),.SAMPLE_BITS(23),.COUNT_BITS(11)) scene(
 .rst_n(rst_n),.game_clk(clk),.pix_clk(clk),.enable(1'b0),.key_rise(keys),
 .cmd_start(start),.cmd_next(next),.cmd_pause(pause),.auto_mode(auto_on),.quality_set(quality_set),.quality_value(quality),
 .menu_asset_ready(1'b1),.menu_asset_page(),.brightness_setting(),.background_scale(),
 .uart_rx(1'b1),.uart_tx(),.upload_status(),.tf_boot_busy(1'b0),.tf_boot_valid(1'b0),
 .tf_boot_abort(1'b0),.tf_fault(1'b0),.tf_boot_data(8'd0),.tf_prepared(),.tf_committed(),.tf_failed(),.tf_idle(),
 .library_available(32'h80003),.library_available_play(32'd3),.library_available_listen(32'd3),.library_available_piano(32'h80000),
 .library_ready(1'b1),.package_mode(1'b0),.library_capabilities(3'd3),.visual_state(8'd0),
 .piano_write(1'b0),.piano_address(11'd0),.piano_data(8'd0),.piano_groups(8'd0),
 .piano_key_valid(1'b0),.piano_key_note(7'd0),.piano_key_pressed(1'b0),.piano_key_sample(23'd0),
 .piano_mode(),.piano_practice(),.package_packet_samples(23'd0),.library_samples(23'd960000),.library_selected(selected),
 .pix_frame_start(frame),.pixel_x(10'd0),.pixel_y(10'd0),.background_rgb(24'd0),.demo_pcm(24'sd0),
 .audio_position(position),.audio_advance(take),.audio_take(take),.audio_session_live(live),.menu_mode(),
 .pixel_rgb(),.pcm_valid(),.pcm_left(),.pcm_right(),.game_time_ms(),.game_ui_state(ui),.selected_song());
task clocks(input integer n);begin repeat(n)@(negedge clk);end endtask
task button(input integer id);begin
 @(negedge clk);keys=1<<id;start=id==1 && (ui==1 || ui==2 || ui==5);next=id==0 && (ui==1 || ui==2);
 @(negedge clk);keys=0;start=0;next=0;clocks(40);
end endtask
task snapshot;integer n;begin
 for(n=0;n<3;n=n+1)begin frame=1;clocks(1);frame=0;clocks(30);end
end endtask
task pause_song;begin pause=1;clocks(1);pause=0;clocks(30);end endtask
task check_settings;begin
 if(scene.key_volume_setting!=1 || scene.volume_setting!=3 || scene.brightness_setting!=1 || scene.background_scale!=2)
  $fatal(1,"Shared settings reset during navigation");
 snapshot;
 if(scene.pix_cues[18:16]!=1 || scene.pix_cues[13:11]!=3 || scene.pix_cues[10:9]!=1 || {scene.pix_cues[19],scene.pix_cues[14]}!=2)
  $fatal(1,"Rendered settings differ from actual audio/brightness/quality registers");
end endtask
integer n,lane,nearest,total,previous_total;
task auto_song(input integer expected);begin
 clocks(100);total=0;
 for(lane=0;lane<4;lane=lane+1)total=total+scene.song_game.engine.count[lane];
 if(total!=expected)$fatal(1,"Unexpected real chart size %0d",total);
 for(n=0;n<expected;n=n+1)begin
  nearest=8388607;
  for(lane=0;lane<4;lane=lane+1)
   if(scene.song_game.engine.head[lane]<scene.song_game.engine.count[lane] && scene.song_game.engine.target_ready[lane] && scene.song_game.engine.target[lane]<nearest)
    nearest=scene.song_game.engine.target[lane];
  if(nearest!=8388607)begin position=nearest;clocks(100);end
 end
 if(scene.perfect_count!=expected || scene.good_count || scene.miss_count || scene.max_combo!=expected || scene.combo!=expected)
  $fatal(1,"Actual Auto counters before Result P%0d G%0d M%0d C%0d MAX%0d",scene.perfect_count,scene.good_count,scene.miss_count,scene.combo,scene.max_combo);
 position=selected==0 ? 1920000:4320000;clocks(60);
 if(ui!=5)$fatal(1,"Auto failed to enter Result");
 snapshot;clocks(300);
 if(scene.pix_ui_state!=5 || scene.pix_perfect!=expected || scene.pix_good || scene.pix_miss || scene.pix_combo!=expected || scene.pix_max_combo!=expected || scene.pix_note_active[0])
  $fatal(1,"Final score lost or selected LISTEN result instead of PLAY result");
 $display("PASS: actual Song%0d full Auto %0d PERFECT / 0 GOOD / 0 MISS / combo and maximum %0d survive Result and CDC",selected+1,expected,expected);
end endtask
initial begin
 clocks(5);rst_n=1;clocks(60);
 button(0);button(0);button(0);button(1); // home settings
 button(1);button(0);button(1);button(0);button(1);button(1);button(0);button(1);
 check_settings;button(2);button(0);button(0);button(0);button(1);button(1);
 if(ui!=3)$fatal(1,"PLAY entry");
 pause_song;button(0);button(0);button(1);check_settings;
 quality=1;quality_set=1;clocks(1);quality_set=0;clocks(40);snapshot;
 if(scene.background_scale!=0 || {scene.pix_cues[19],scene.pix_cues[14]}!=0)$fatal(1,"SW4 up did not synchronize settings");
 quality=0;quality_set=1;clocks(1);quality_set=0;clocks(40);
 quality_set=1;clocks(1);quality_set=0;clocks(40);check_settings;
 pause_song;auto_song(84);
 button(1);position=0;button(0);button(1);auto_song(226);
 button(2);position=0;button(0);button(0);button(0);button(1);check_settings;
 $display("PASS: one settings value across home/pause/results/songs; independent key volume, master, brightness and SW4 all survive navigation");$finish;
end
initial begin #30000000;$fatal(1,"Result/settings watchdog");end
endmodule
