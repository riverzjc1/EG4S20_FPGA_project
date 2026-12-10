`timescale 1ns/1ps
// Descriptor/readiness integration; image/idle completion are controlled here.
// BMP byte-stream scaling is covered separately by the decoder regression.
module tb_m2v_piano_page_control;
 reg gc=0,sc=0,pc=0,rst=0;always #10 gc=~gc;always #5 sc=~sc;always #20 pc=~pc;
 reg [2:0] ui=1;reg [1:0] hd=1;reg committed=0,idle=0;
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
 reg [22:0] position=0;reg paged=1;
 task expect_page(input integer page,input reg due);begin
  clocks(40);
  if(dut.piano_page!=page || dut.piano_page_due!=due)$fatal(1,"Piano page/deadline %0d %b",dut.piano_page,dut.piano_page_due);
  if(dut.event_lba_sd!=={page[1:0],1'b1,29'd2000000} || dut.event_due_sd!=due || !dut.event_prefetch_sd)$fatal(1,"Page descriptor CDC");
  if(!dut.song_take_ready)$fatal(1,"Page request interrupted PCM readiness");
  force dut.animation_load=1'b1;force dut.animation_sector=dut.event_lba_sd;
  #1;if(dut.decoder.load_sector!=2000000 || dut.decoder.background_scale!=page || !dut.decoder.score_quad)$fatal(1,"Page tags leaked into physical LBA");
  release dut.animation_load;release dut.animation_sector;
 end endtask
 initial begin
  force dut.game_ui_state=ui;force dut.library_selected=19;force dut.library_capabilities=3'd4;
  force dut.library_ready=1;force dut.library_events=0;force dut.piano_selected=1;force dut.piano_mode=1;
  force dut.piano_practice=1;force dut.piano_paged=paged;force dut.library_image_lba=32'd2000000;
  force dut.library_audio_lba=32'd1500000;force dut.library_samples=23'd4336128;force dut.audio_position=position;
  force dut.tf_boot_busy=0;force dut.op_committed_sd=committed;force dut.background_idle_game=idle;
  force dut.background_committed_game=1;
  clocks(5);rst=1;ui=3;committed=1;idle=1;clocks(70);expect_page(0,1);
  if(dut.formal_media.audio.dynamic_lba!=1500000)$fatal(1,"Single PRACTICE offset");
  committed=0;idle=0;
  position=3999*256;expect_page(0,1);
  position=4000*256;expect_page(1,0);position=4299*256;expect_page(1,0);position=4300*256;expect_page(1,1);
  position=8000*256;expect_page(2,0);position=8300*256;expect_page(2,1);
  position=12000*256;expect_page(3,0);position=12300*256;expect_page(3,1);
  ui=4;clocks(200);expect_page(3,1);
  force dut.scene.settings_open=1'b1;clocks(40);expect_page(3,1);
  release dut.scene.settings_open;expect_page(3,1);
  paged=0;clocks(40);
  if(dut.event_lba_sd!=2000000 || dut.formal_media.audio.dynamic_lba!=1516938)$fatal(1,"Legacy two-track Piano layout");
  position=0;paged=1;ui=2;clocks(40);ui=3;committed=1;idle=1;expect_page(0,1);
  $display("PASS: four score page descriptors, two-second prefetch, early fade deadline, tagged LBA stripping, uninterrupted PCM, pause settings, legacy offsets and replay");$finish;
 end
 initial begin #100000;$fatal(1,"Settings background watchdog");end
endmodule
