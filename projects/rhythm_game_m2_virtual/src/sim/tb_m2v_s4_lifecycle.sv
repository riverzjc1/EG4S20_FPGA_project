`timescale 1ns/1ps
module tb_m2v_s4_lifecycle #(parameter EXTERNAL_PCM=0);
    reg clk=0,pix_clk=0,rst_n=0,start=0,next_song=0,pause=0,frame=0;
    reg [3:0] keys=0;
    always #10 clk=~clk;
    initial begin #7;forever #17 pix_clk=~pix_clk;end
    integer fp=0;
    always @(negedge pix_clk)begin fp=(fp+1)%100;frame=(fp==0);end
    wire [2:0] state;wire [15:0] game_ms;wire song,valid;
    wire signed [23:0] left,right;
    m2v_game_scene #(.GAME_CLK_HZ(480000),.LIFECYCLE(1),.INTRO_MS(4),.EXTERNAL_PCM(EXTERNAL_PCM)) dut(.library_capabilities(2'd3),.visual_state(8'd0),.library_selected(),.library_available(32'd3),.library_ready(1'b1),.package_mode(1'b0),.package_packet_samples(23'd0),.library_samples(23'd0),
        .uart_rx(1'b1),.tf_boot_busy(1'b0),.tf_boot_valid(1'b0),.tf_boot_abort(1'b0),.tf_fault(1'b0),.tf_boot_data(8'd0),.tf_prepared(),.tf_committed(),.tf_failed(),.tf_idle(),.uart_tx(),.upload_status(),
        .menu_mode(),.auto_mode(1'b0),
        .rst_n(rst_n),.game_clk(clk),.pix_clk(pix_clk),.enable(1'b0),.key_rise(keys),
        .cmd_start(start),.cmd_next(next_song),.cmd_pause(pause),.pix_frame_start(frame),
        .pixel_x(10'd20),.pixel_y(10'd240),.audio_take(),.audio_session_live(),.background_rgb(24'h123456),.pixel_rgb(),
        .audio_position(21'd0),.audio_advance(1'b0),.demo_pcm(24'sh012300),.pcm_valid(valid),.pcm_left(left),.pcm_right(right),.game_time_ms(game_ms),.game_ui_state(state),.selected_song(song));
    integer all_samples=0,live_samples=0,silent=0,last_sample_cycle=0,cycle=0,started=0;
    reg sample_play;
    always @(posedge clk)begin
        sample_play=dut.play_enable;
        if(dut.global_reset_n)cycle=cycle+1;
        if(!dut.game_reset_n)live_samples=0;
        #1;
        if(valid)begin
            all_samples=all_samples+1;
            if(last_sample_cycle!=0 && cycle-last_sample_cycle!=10)$fatal(1,"S4_LIFECYCLE_SAMPLE_GAP");
            last_sample_cycle=cycle;
            if(sample_play)begin
                live_samples=live_samples+1;
                if(left==0 || left!==right)$fatal(1,"S4_PLAY_AUDIO");
            end else begin
                silent=silent+1;
                if(left!==0 || right!==0)$fatal(1,"S4_MENU_PAUSE_SILENCE");
            end
        end
        if(dut.game_reset_n && game_ms!=live_samples/48)$fatal(1,"S4_LIFECYCLE_TIMEBASE ms=%0d samples=%0d",game_ms,live_samples);
    end
    task command(input integer which);
        begin @(negedge clk);if(which==0)start=1;else if(which==1)next_song=1;else pause=1;
            @(negedge clk);start=0;next_song=0;pause=0;end
    endtask
    task hit(input integer ms,input integer lane);
        begin wait(game_ms==ms);@(negedge clk);keys=1<<lane;@(negedge clk);keys=0;end
    endtask
    integer saved_ms;reg [31:0] saved_phase;
    initial begin
        repeat(5)@(negedge clk);rst_n=1;
        wait(state==1);command(0);wait(state==2);command(1);
        if(!song)$fatal(1,"S4_SELECT_SONG");
        command(0);wait(state==3);hit(950,0);hit(1500,1);
        command(2);wait(state==4);@(negedge clk);saved_ms=game_ms;saved_phase=dut.u_pcm.phase_acc;
        repeat(10000)@(negedge clk);
        if(game_ms!=saved_ms || dut.u_pcm.phase_acc!=saved_phase || dut.pix_ui_state!=4 || dut.pix_selected_song!=1)$fatal(1,"S4_PAUSE_LIFECYCLE");
        command(2);wait(state==3);hit(2050,2);wait(state==5);
        repeat(350)@(negedge pix_clk);
        if(dut.perfect_count!=1 || dut.good_count!=2 || dut.miss_count!=1 || dut.pix_ui_state!=5 || dut.pix_note_active!=0)$fatal(1,"S4_RESULT");
        if(dut.pix_max_combo!=3 || dut.legacy_display.u_compositor.perfect_bcd!=12'h001 ||
           dut.legacy_display.u_compositor.good_bcd!=12'h002 || dut.legacy_display.u_compositor.miss_bcd!=12'h001 ||
           dut.legacy_display.u_compositor.max_bcd!=12'h003)$fatal(1,"S4_RESULT_DISPLAY_COUNTERS");
        command(0);wait(state==2);repeat(10)@(negedge clk);
        if(game_ms!=0 || dut.note_active!=15 || dut.perfect_count!=0 || dut.good_count!=0 || dut.miss_count!=0)$fatal(1,"S4_RESTART_CLEAR");
        command(1);if(song)$fatal(1,"S4_SELECT_SECOND_SESSION");command(0);wait(state==3);hit(1000,0);
        if(dut.perfect_count!=1 || dut.good_count!=0 || dut.miss_count!=0)$fatal(1,"S4_SECOND_SESSION");
        if(silent<1000 || all_samples<170000)$fatal(1,"S4_LIFECYCLE_COVERAGE");
        @(negedge clk);rst_n=0;repeat(5)@(negedge pix_clk);
        if(dut.pix_max_combo!=0 || dut.legacy_display.u_compositor.max_bcd!=0 || game_ms!=0)$fatal(1,"S4_UI_RESET");
        $display("PASS: S4 lifecycle INTRO/TITLE/SELECT/PLAY/PAUSE/RESULT/restart samples=%0d silent=%0d",all_samples,silent);$finish;
    end
    initial begin #50_000_000;$fatal(1,"S4_LIFECYCLE_TIMEOUT");end
endmodule
