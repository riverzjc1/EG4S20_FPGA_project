`timescale 1ns/1ps
module tb_m2v_menu_scene;
reg clk=0,rst_n=0;always #10 clk=~clk;
reg start=0,next=0,pause=0,auto_on=0,boot_busy=0;
reg assets_ready=1;
wire [2:0] asset_page;
reg [3:0] keys=0;
reg [22:0] position=0;
wire [2:0] ui;
wire [4:0] selected;
wire live,menu,take,valid,piano_mode;
wire signed [23:0] left,right;
wire [2:0] caps=selected==19 ? 3'd4:3'd3;
reg load=0;reg [10:0] addr=0;reg [7:0] data=0;
m2v_game_scene #(.MODE_MENU(1),.PIANO_ENABLE(1),.LIBRARY_ENABLE(1),.EVENT_ENABLE(1),.CUSTOM_ENABLE(1),.TF_CUSTOM_ENABLE(1),
 .GAME_CLK_HZ(960000),.LIFECYCLE(1),.FORMAL_SONG(1),.SONG2_ENABLE(1),.SONG2_FORMAL(1),
 .SFX_AUDIO(1),.MENU_AUDIO(1),.EXTERNAL_PCM(1),.WATCH_ENABLE(1),.SAMPLE_BITS(23),.COUNT_BITS(11)) scene(
 .rst_n(rst_n),.game_clk(clk),.pix_clk(clk),.enable(1'b0),.key_rise(keys),
 .cmd_start(start),.cmd_next(next),.cmd_pause(pause),.auto_mode(auto_on),.quality_set(1'b0),.quality_value(1'b0),.brightness_setting(),.background_scale(),
 .menu_asset_ready(assets_ready),.menu_asset_page(asset_page),
 .uart_rx(1'b1),.uart_tx(),.upload_status(),.tf_boot_busy(boot_busy),.tf_boot_valid(1'b0),
 .tf_boot_abort(1'b0),.tf_fault(1'b0),.tf_boot_data(8'd0),.tf_prepared(),.tf_committed(),.tf_failed(),.tf_idle(),
 .library_available(32'h80003),.library_available_play(32'd3),.library_available_listen(32'd3),.library_available_piano(32'h80000),
 .library_ready(!boot_busy),.package_mode(1'b0),.library_capabilities(caps),.visual_state(8'd0),
 .piano_write(load),.piano_address(addr),.piano_data(data),.piano_groups(8'd1),
 .piano_key_valid(1'b0),.piano_key_note(7'd0),.piano_key_pressed(1'b0),.piano_key_sample(23'd0),
 .piano_mode(piano_mode),.piano_practice(),.package_packet_samples(23'd0),.library_samples(23'd960000),.library_selected(selected),
 .pix_frame_start(1'b0),.pixel_x(10'd0),.pixel_y(10'd0),.background_rgb(24'd0),.demo_pcm(24'sd100),
 .audio_position(position),.audio_advance(take),.audio_take(take),.audio_session_live(live),.menu_mode(menu),
 .pixel_rgb(),.pcm_valid(valid),.pcm_left(left),.pcm_right(right),.game_time_ms(),.game_ui_state(ui),.selected_song());
task clocks;input integer n;begin repeat(n)@(negedge clk);end endtask
task button;input integer id;begin
 @(negedge clk);keys=1<<id;start=id==1 && (ui==1 || ui==2 || ui==5);next=id==0 && (ui==1 || ui==2);
 @(negedge clk);keys=0;start=0;next=0;clocks(40);
end endtask
task toggle_pause;begin @(negedge clk);pause=1;@(negedge clk);pause=0;clocks(40);end endtask
task pause_settings;begin button(0);button(0);button(1);end endtask
integer i,heard=0;reg [127:0] group_data;
reg signed [23:0] probe_l,probe_r;
longint signed target_l,target_r,delta_l,delta_r;
integer level,j;
reg [43:0] paused_score;
task check_volume;
 begin
  level=scene.volume_setting;
  force scene.raw_pcm_left=probe_l;force scene.raw_pcm_right=probe_r;
  for(j=0;j<64;j=j+1)begin
   probe_l=(j==0) ? -8388608:(j==1) ? 8388607:$random;
   probe_r=(j==0) ? 8388607:(j==1) ? -8388608:$random;
   clocks(1);target_l=probe_l;target_r=probe_r;target_l=(target_l*level)/4;target_r=(target_r*level)/4;
   delta_l=$signed(left)-target_l;delta_r=$signed(right)-target_r;
   if(delta_l>2 || delta_l< -2 || delta_r>2 || delta_r< -2)$fatal(1,"Signed stereo volume level %0d",level);
   if(level==4 && (left!==probe_l || right!==probe_r))$fatal(1,"100 percent not bit exact");
   if(level==0 && (left!==0 || right!==0))$fatal(1,"Mute not zero");
  end
  release scene.raw_pcm_left;release scene.raw_pcm_right;
 end
endtask
always @(posedge clk)if(rst_n && scene.piano_pcm!=0)heard=heard+1;
initial begin
 clocks(5);rst_n=1;clocks(60);
 if(ui!=1 || !menu || !live || scene.menu_cursor!=0)$fatal(1,"Home/menu music startup");
 // Header transfer and browsing do not end the existing menu audio session.
 boot_busy=1;clocks(40);if(!live)$fatal(1,"Catalog scan reset menu music");
 button(1);if(ui!=2 || selected!=0)$fatal(1,"Rhythm selector entry while scanning");
 button(0);if(selected!=1 || !live)$fatal(1,"KEY1 next/music continuity");
 button(0);if(selected!=0)$fatal(1,"Rhythm selector leaked Piano song");
 button(1);if(ui!=2)$fatal(1,"Started unready song");boot_busy=0;assets_ready=0;clocks(20);
 button(1);if(ui!=2 || !live || asset_page!=1 || scene.snapshot_cues[8])$fatal(1,"Started before TF selector image committed");
 button(0);if(selected!=1 || asset_page!=1 || !live)$fatal(1,"KEY1 changed TF page or menu music");
 button(0);assets_ready=1;clocks(20);if(!scene.snapshot_cues[8])$fatal(1,"TF ready not included in UI snapshot");
 button(1);if(ui!=3 || piano_mode)$fatal(1,"Rhythm play");
 button(3);clocks(200);if(heard==0)$fatal(1,"Fourth game key silent");
 position=10000;toggle_pause;if(ui!=4 || scene.piano_pcm!=0)$fatal(1,"Rhythm pause");
 paused_score={scene.perfect_count,scene.good_count,scene.miss_count,scene.combo};
 if(scene.snapshot_ui_state!=1 || !scene.snapshot_cues[15])$fatal(1,"Pause menu not visible");
 pause_settings;if(ui!=4 || scene.menu_page!=3 || scene.snapshot_ui_state!=1 || !live || take)$fatal(1,"Paused settings entry reset audio/lifecycle");
 button(1);if(scene.brightness_setting!=1 || selected!=0 || position!=10000)$fatal(1,"75 percent brightness/pause preservation");
 button(1);if(scene.brightness_setting!=3)$fatal(1,"50 percent brightness");
 button(1);if(scene.brightness_setting!=2)$fatal(1,"25 percent brightness");
 button(1);if(scene.brightness_setting!=0)$fatal(1,"Brightness wrap");
 button(0);check_volume;
 for(i=0;i<5;i=i+1)begin button(1);check_volume;end
 if(scene.volume_setting!=4)$fatal(1,"Volume wrap");
 button(0);button(0);button(1);if(scene.background_scale!=2 || selected!=0 || ui!=4 || !live || take)$fatal(1,"Resolution affected paused session");
 button(2);if(ui!=4 || scene.menu_page!=0 || scene.snapshot_ui_state!=1 || scene.menu_cursor!=2)$fatal(1,"Settings back must remain in pause menu");
 if(paused_score!=={scene.perfect_count,scene.good_count,scene.miss_count,scene.combo})$fatal(1,"Settings modified score");
 button(0);button(0);button(1);if(ui!=3 || !live || position!=10000)$fatal(1,"Menu continue reset session");
 toggle_pause;button(0);button(1);position=0;
 if(ui!=0)$fatal(1,"Restart did not enter reset/loading state");
 clocks(100);if(live || scene.perfect_count!=0 || scene.combo!=0)$fatal(1,"Restart failed to clear PCM session/score");
 clocks(20000);if(ui!=3 || selected!=0 || !live || piano_mode)$fatal(1,"Automatic replay did not restart same song");
 toggle_pause;
 button(2);if(ui!=2)$fatal(1,"Paused back to selector");button(2);if(ui!=1)$fatal(1,"Selector back home");
 button(0);button(1);if(ui!=2 || scene.selected_mode!=1)$fatal(1,"Watch selector");
 button(1);if(ui!=6 || !scene.watching)$fatal(1,"Watch play mode");
 button(3);clocks(100);if(scene.piano_pcm!=0 || scene.perfect_count!=0)$fatal(1,"Watch judged/sounded keys");
 toggle_pause;if(ui!=7)$fatal(1,"Watch pause");
 pause_settings;if(ui!=7 || scene.menu_page!=3 || !scene.watching || scene.snapshot_ui_state!=1)$fatal(1,"Watch paused settings");
 toggle_pause;if(ui!=6 || scene.menu_page!=0 || !scene.watching)$fatal(1,"SW2 resume from settings");
 toggle_pause;button(0);button(1);position=0;if(ui!=0 || !scene.watching)$fatal(1,"Watch restart reset mode flag");
 clocks(20100);if(ui!=6 || !scene.watching)$fatal(1,"Watch restart returned to wrong mode");
 toggle_pause;button(2);button(2);
 button(0);button(1);if(ui!=2 || selected!=19 || scene.selected_mode!=2)$fatal(1,"Piano-only selector");
 button(0);if(selected!=19)$fatal(1,"One score selection changed");
 // One C4-E4-G4 target chord at 100 ms; no external scan hardware events.
 group_data=0;group_data[22:0]=4800;group_data[54:32]=24000;
 group_data[88:64]=(25'd1<<12)|(25'd1<<16)|(25'd1<<19);
 for(i=0;i<16;i=i+1)begin @(negedge clk);load=1;addr=i;data=group_data[i*8+:8];end
 @(negedge clk);load=0;position=0;button(1);
 if(ui!=3 || !piano_mode || !scene.piano_practice)$fatal(1,"Piano exercise start");
 if(!scene.piano_snapshot[44])$fatal(1,"Score loading card not held before first audio position");
 position=4800;button(3);clocks(120);
 if(scene.piano_snapshot[44])$fatal(1,"Score loading card stuck after audio starts");
 if(scene.piano_perfect!=0 || scene.piano_combo!=0 || scene.live_piano_audio.sound.piano.active!=7)$fatal(1,"KEY4 chord sound/judgement p=%0d combo=%0d voices=%h",scene.piano_perfect,scene.piano_combo,scene.live_piano_audio.sound.piano.active);
 toggle_pause;if(scene.piano_pcm!=0)$fatal(1,"Piano pause mute");
 pause_settings;if(ui!=4 || !piano_mode || scene.menu_page!=3)$fatal(1,"Piano paused settings");
 button(2);if(ui!=4 || scene.menu_page!=0 || !piano_mode || scene.piano_perfect!=0)$fatal(1,"Piano settings changed score/mode");
 button(0);button(0);button(0);button(1);position=0;auto_on=1;
 if(ui!=0 || !piano_mode)$fatal(1,"Piano restart/loading mode");
 clocks(20100);if(ui!=3 || !piano_mode || scene.piano_perfect!=0)$fatal(1,"Piano restart score/mode");
 position=4800;clocks(180);
 if(scene.piano_perfect!=0 || scene.piano_max_combo!=0 || scene.live_piano_audio.sound.piano.active!=7)$fatal(1,"Piano Auto notes/judgement");
 position=960000;clocks(50);if(ui!=5)$fatal(1,"Piano result");
 button(2);if(ui!=1)$fatal(1,"Result back home");auto_on=0;position=0;
 button(0);button(1);if(ui!=1 || scene.menu_page!=3)$fatal(1,"Main settings page");
 button(0);button(0);button(0);button(1);if(scene.background_scale!=0)$fatal(1,"Settings persist/main resolution toggle");
 button(0);button(1);if(scene.menu_page!=0 || scene.menu_cursor!=3)$fatal(1,"Settings return row");
 button(0);button(1);if(ui!=1 || scene.menu_page!=1)$fatal(1,"Help page");
 button(2);button(0);button(1);if(ui!=1 || scene.menu_page!=2 || live || left!=0 || right!=0)$fatal(1,"Sleep black/audio state");
 button(1);if(scene.menu_page!=0 || !live || !menu)$fatal(1,"Sleep wake");
 button(0);if(scene.menu_cursor!=0)$fatal(1,"Six-row main wrap");
 $display("PASS: visible PAUSE menu, continue/restart/settings/back, same song/mode, reset or preserved score/session, five settings rows; signed master volume, watch/piano/autoplay/help/sleep");$finish;
end
initial begin #10000000;$fatal(1,"Menu scene timeout");end
endmodule
