`timescale 1ns/1ps

module tb_m2v_virtual_top;
    localparam [2:0] UI_TITLE=3'd1, UI_SELECT=3'd2, UI_PLAY=3'd3, UI_PAUSE=3'd4, UI_RESULT=3'd5;
    reg game_clk=0, pix_clk=0, game_rst_n=0, pix_rst_n=0;
    reg cmd_start=0, cmd_next=0, cmd_pause=0;
    reg [3:0] key_rise=0;
    reg manual_next=0, auto_enable=0, auto_tick=0, pix_frame_start=0;
    reg [9:0] pixel_x=0, pixel_y=0;
    wire [23:0] pixel_rgb;
    wire display_buffer, pcm_valid;
    wire signed [23:0] pcm_left, pcm_right;
    wire [2:0] game_ui_state;
    wire [15:0] game_time_ms;
    integer i;
    integer audio_frames;
    integer paused_time;
    integer paused_audio_frames;

    always #10 game_clk=~game_clk;
    always #20 pix_clk=~pix_clk;

    // Accelerated lifecycle regression; M2-V3 separately proves the real
    // 50 MHz-to-48 kHz fractional sample timing.
    m2v_virtual_top #(.GAME_CLK_HZ(1000), .INTRO_MS(4)) dut (
        .game_clk(game_clk), .game_rst_n(game_rst_n), .pix_clk(pix_clk), .pix_rst_n(pix_rst_n),
        .cmd_start(cmd_start), .cmd_next(cmd_next), .cmd_pause(cmd_pause), .key_rise(key_rise),
        .manual_next(manual_next), .auto_enable(auto_enable), .auto_tick(auto_tick), .pix_frame_start(pix_frame_start),
        .pixel_x(pixel_x), .pixel_y(pixel_y), .pixel_rgb(pixel_rgb), .display_buffer(display_buffer),
        .pcm_valid(pcm_valid), .pcm_left(pcm_left), .pcm_right(pcm_right), .game_ui_state(game_ui_state), .game_time_ms(game_time_ms)
    );

    always @(posedge game_clk) if (pcm_valid) audio_frames <= audio_frames + 1;

    task pulse_command;
        input [1:0] which;
        begin
            @(negedge game_clk);
            if (which==0) cmd_start=1; else if (which==1) cmd_next=1; else cmd_pause=1;
            @(negedge game_clk); cmd_start=0; cmd_next=0; cmd_pause=0;
        end
    endtask
    task pulse_key;
        input [3:0] lane;
        begin
            @(negedge game_clk); key_rise=lane;
            @(negedge game_clk); key_rise=0;
        end
    endtask
    task request_frame_snapshot;
        begin
            repeat (3) begin
                repeat (12) @(negedge pix_clk);
                pix_frame_start=1;
                @(negedge pix_clk); pix_frame_start=0;
            end
            @(negedge pix_clk);
        end
    endtask

    initial begin
        audio_frames=0;
        // Functional stand-in for a completed BMP DMA. V1/V2 separately verify real BMP loading.
        for (i=0; i<307200; i=i+1) begin
            dut.u_framebuffer.frame0[i]=24'hF5F5F5;
            dut.u_framebuffer.frame1[i]=24'hE0FFE8;
        end
        repeat (4) @(posedge game_clk);
        game_rst_n=1; pix_rst_n=1;
        wait (game_ui_state==UI_TITLE);
        pulse_command(0); wait (game_ui_state==UI_SELECT);
        pulse_command(1); pulse_command(0); wait (game_ui_state==UI_PLAY);
        wait (game_time_ms==1000); pulse_key(4'b0001);
        wait (game_time_ms==1550); pulse_key(4'b0010);
        wait (game_time_ms==2000); pulse_key(4'b0100);
        request_frame_snapshot;
        if ((dut.pix_ui_state!==UI_PLAY) || (dut.pix_perfect_count!==2) || (dut.pix_good_count!==1) || (dut.pix_miss_count!==0))
            $fatal(1,"PLAY snapshot does not carry M1 statistics");
        pixel_x=10; pixel_y=200; #1;
        if ((^pixel_rgb)===1'bx) $fatal(1,"compositor emitted X pixel");
        pulse_command(2); wait (game_ui_state==UI_PAUSE);
        paused_time=game_time_ms; paused_audio_frames=audio_frames;
        repeat (10000) @(posedge game_clk);
        if ((game_time_ms!==paused_time) || (audio_frames!==paused_audio_frames)) $fatal(1,"pause did not freeze game/audio");
        pulse_command(2); wait (game_ui_state==UI_PLAY);
        wait (game_ui_state==UI_RESULT);
        request_frame_snapshot;
        if ((dut.pix_ui_state!==UI_RESULT) || (dut.pix_perfect_count!==2) || (dut.pix_good_count!==1) || (dut.pix_miss_count!==1))
            $fatal(1,"RESULT snapshot does not carry final M1 statistics");
        if (audio_frames==0) $fatal(1,"no 48 kHz PCM frames during play");
        $display("PASS: M2-V5 virtual top title/select/play/pause/result, M1 HUD and PCM lifecycle");
        $finish;
    end
endmodule
