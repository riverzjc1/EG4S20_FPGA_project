`timescale 1ns/1ps
// Descriptor/readiness integration; image/idle completion are controlled here.
// BMP byte-stream scaling is covered separately by the decoder regression.
module tb_m2v_settings_background;
 reg gc=0,sc=0,pc=0,rst=0;always #10 gc=~gc;always #5 sc=~sc;always #20 pc=~pc;
 reg [2:0] ui=1;reg [1:0] hd=1;reg committed=0,idle=0;
 reg [4:0] song=0;integer s,z;reg [31:0] expected_lba;
 m2v_system_top #(.MODE_MENU(1),.EVENT_ENABLE(1),.WATCH_ENABLE(1),.SONG2_OP(1),.SONG2_HERO(1),.LIBRARY_ENABLE(1),.PIANO_ENABLE(1),
 .FORMAL_MEDIA(1),.SAMPLE_BITS(23),.COUNT_BITS(11),.DEFER_SONG_BACKGROUND(1),.DISPLAY_ASSETS(1),.EXTENSIONS_ENABLE(1)) dut(
 .rst_n(rst),.game_clk(gc),.sd_clk(sc),.pix_clk(pc),.mem_clk(gc),.mem_clk_shifted(gc),.serial_clk(sc),
 .cmd_start(1'b0),.cmd_next(1'b0),.cmd_pause(1'b0),.key_rise(4'd0),.auto_mode(1'b0),.quality_set(1'b0),.quality_value(1'b0),.uart_rx(1'b1),
 .load_start(1'b0),.load_sector(32'd4096),.manual_next(1'b0),.auto_enable(1'b0),.auto_tick(1'b0),.sd_miso(1'b1),
 .piano_key_valid(1'b0),.piano_key_note(7'd0),.piano_key_pressed(1'b0),.piano_key_sample(23'd0),
 .uart_tx(),.upload_status(),.piano_sample_position(),.load_ready(),.write_done(),.sd_initialized(),
 .sd_cs(),.sd_sck(),.sd_mosi(),.sdram_clk(),.ras_n(),.cas_n(),.we_n(),.ba(),.address(),.dqm(),.dq(),
 .d0(),.d1(),.d2(),.dc(),.ddc_scl(),.ddc_sda(),.game_ui_state(),.game_time_ms(),
 .display_valid(),.display_bank(),.write_overflow(),.read_underflow(),.protocol_error(),.audio_overflow());
 task clocks(input integer n);begin repeat(n)@(negedge gc);end endtask
 initial begin
  force dut.game_ui_state=ui;force dut.library_selected=song;force dut.background_scale=hd;
  force dut.piano_selected=0;force dut.library_ready=1;force dut.library_events=0;
  force dut.tf_boot_busy=0;force dut.op_committed_sd=committed;force dut.background_idle_game=idle;
  force dut.background_committed_game=1;
  clocks(5);rst=1;clocks(40);ui=3;clocks(40);
  if(dut.visual_events.desired!=={3'b011,2'd1,30'd1624064} || dut.event_lba_sd!=32'h4018c800 || !dut.event_background_sd)$fatal(1,"HD descriptor mailbox");
  if(dut.song_take_ready)$fatal(1,"Old menu commit incorrectly released Song01 PCM");
  committed=1;clocks(20);if(dut.song_take_ready)$fatal(1,"Busy image released PCM");
  idle=1;clocks(20);if(!dut.song_take_ready)$fatal(1,"Committed HD did not release PCM");
  ui=4;hd=0;committed=0;idle=0;clocks(40);
  if(dut.event_lba_sd!=32'h0018c800 || !dut.event_background_sd || !dut.song_take_ready)$fatal(1,"Paused shrink switch stalled/reset stream readiness");
  ui=3;clocks(20);if(!dut.song_take_ready)$fatal(1,"Resume reset ready flag");
  ui=7;hd=2;clocks(40);if(dut.event_lba_sd!=32'h8018c800 || !dut.song_take_ready)$fatal(1,"Watch paused enlarge selection");
  if(dut.animated_background.u_sequence.paused)$fatal(1,"Static WATCH pause blocked zoom publication");
  ui=1;force dut.menu_asset_page=5;hd=0;clocks(40);
  if(dut.event_lba_sd!=={2'd1,30'd1597440})$fatal(1,"Home settings loaded a song background");
  hd=2;clocks(40);if(dut.event_lba_sd!=={2'd1,30'd1597440})$fatal(1,"Home zoom setting changed menu bitmap");
  release dut.menu_asset_page;
  ui=2;clocks(20);if(dut.event_stream_ready)$fatal(1,"New session retained ready flag");
  for(s=2;s<=4;s=s+1)begin
   song=s;ui=2;clocks(40);ui=3;committed=0;idle=0;clocks(40);
   if(dut.song_take_ready)$fatal(1,"New gallery song started on stale menu");
   committed=1;idle=1;clocks(40);if(!dut.song_take_ready)$fatal(1,"Gallery image did not release PCM");
   expected_lba=1632256+(s-2)*8192;
   for(z=0;z<3;z=z+1)begin
    ui=z==1 ? 4:7;hd=z;clocks(40);
    if(dut.event_lba_sd!=={hd,expected_lba[29:0]} || !dut.song_take_ready)$fatal(1,"Shared gallery zoom song%0d zoom%0d",s+1,z);
    if(dut.animated_background.u_sequence.paused)$fatal(1,"Paused gallery image blocked");
    force dut.animation_load=1'b1;force dut.animation_sector=dut.event_lba_sd;
    #1;if(dut.decoder.load_sector!==expected_lba || dut.decoder.background_scale!==hd || dut.decoder.score_quad)$fatal(1,"Gallery tags leaked into SD address");
    release dut.animation_load;release dut.animation_sector;
   end
   force dut.visual_state=8'hff;#1;
   if(dut.scene.visual_state!==8'h06)$fatal(1,"Old blackout/wave still hides static gallery");
   release dut.visual_state;
  end
  song=1;ui=6;clocks(40);
  if(dut.photo_selected || !dut.op_selected)$fatal(1,"Song02 dynamic route was replaced");
  $display("PASS: Home settings keep menu independent of zoom; all four static photos share three sizes, initial commit gating, paused publication, physical LBA stripping, sticky PCM and Song02 preservation");$finish;
 end
 initial begin #100000;$fatal(1,"Settings background watchdog");end
endmodule
