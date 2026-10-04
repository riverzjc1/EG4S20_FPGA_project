`timescale 1ns/1ps

module tb_rhythm_m2_ui;
    localparam [2:0] UI_INTRO  = 3'd0;
    localparam [2:0] UI_TITLE  = 3'd1;
    localparam [2:0] UI_SELECT = 3'd2;
    localparam [2:0] UI_PLAY   = 3'd3;
    localparam [2:0] UI_PAUSE  = 3'd4;
    localparam [2:0] UI_RESULT = 3'd5;
    reg clk = 0;
    reg rst_n = 0;
    reg cmd_start = 0;
    reg cmd_next = 0;
    reg cmd_pause = 0;
    reg game_finished = 0;
    reg [9:0] pixel_x = 0;
    reg [9:0] pixel_y = 0;
    wire [2:0] ui_state;
    wire selected_song;
    wire [15:0] ui_time_ms;
    wire [7:0] red, green, blue;
    integer x, y, frame_fd;

    always #1 clk = ~clk;

    // Keep the production 50 MHz millisecond divider.  Capturing one raster
    // frame must not artificially advance game time thousands of milliseconds.
    rhythm_m2_ui_controller #(.CLK_HZ(50_000_000), .INTRO_MS(4)) u_controller (.intro_finished(1'b0),
        .clk(clk), .rst_n(rst_n), .cmd_start(cmd_start), .cmd_next(cmd_next),
        .cmd_pause(cmd_pause), .game_finished(game_finished), .ui_state(ui_state),
        .selected_song(selected_song), .ui_time_ms(ui_time_ms)
    );

    rhythm_m2_ui_renderer u_renderer (
        .pixel_x(pixel_x), .pixel_y(pixel_y), .ui_state(ui_state), .selected_song(selected_song),
        .ui_time_ms(ui_time_ms), .perfect_count(8'd8), .good_count(8'd4), .miss_count(8'd1),
        .combo(8'd12), .red(red), .green(green), .blue(blue)
    );

    task pulse;
        input [1:0] which;
        begin
            @(negedge clk);
            if (which == 0) cmd_start = 1;
            else if (which == 1) cmd_next = 1;
            else cmd_pause = 1;
            @(negedge clk);
            cmd_start = 0; cmd_next = 0; cmd_pause = 0;
        end
    endtask

    task write_bmp_header;
        begin
            $fwrite(frame_fd, "BM");
            $fwrite(frame_fd, "%c%c%c%c", 8'h36, 8'h84, 8'h03, 8'h00);
            $fwrite(frame_fd, "%c%c%c%c", 0,0,0,0);
            $fwrite(frame_fd, "%c%c%c%c", 8'h36,0,0,0);
            $fwrite(frame_fd, "%c%c%c%c", 8'h28,0,0,0);
            $fwrite(frame_fd, "%c%c%c%c", 8'h40,8'h01,0,0);
            $fwrite(frame_fd, "%c%c%c%c", 8'h10,8'hFF,8'hFF,8'hFF);
            $fwrite(frame_fd, "%c%c", 1,0); $fwrite(frame_fd, "%c%c", 8'h18,0);
            $fwrite(frame_fd, "%c%c%c%c", 0,0,0,0); $fwrite(frame_fd, "%c%c%c%c", 0,8'h84,3,0);
            $fwrite(frame_fd, "%c%c%c%c%c%c%c%c%c%c%c%c%c%c%c%c", 0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0);
        end
    endtask

    task capture;
        input [2:0] mode;
        begin
            case (mode)
                UI_INTRO:  frame_fd = $fopen("artifacts/m2_intro.bmp", "wb");
                UI_TITLE:  frame_fd = $fopen("artifacts/m2_title.bmp", "wb");
                UI_SELECT: frame_fd = $fopen("artifacts/m2_select.bmp", "wb");
                UI_PLAY:   frame_fd = $fopen("artifacts/m2_play.bmp", "wb");
                UI_PAUSE:  frame_fd = $fopen("artifacts/m2_pause.bmp", "wb");
                default:   frame_fd = $fopen("artifacts/m2_result.bmp", "wb");
            endcase
            if (frame_fd == 0) $fatal(1, "cannot create M2 BMP artifact");
            write_bmp_header;
            for (y = 0; y < 240; y = y + 1)
                for (x = 0; x < 320; x = x + 1) begin
                    pixel_x = x; pixel_y = y; #1;
                    $fwrite(frame_fd, "%c%c%c", blue, green, red);
                end
            $fclose(frame_fd);
        end
    endtask

    initial begin
        repeat (3) @(posedge clk);
        rst_n = 1;
        capture(UI_INTRO);
        wait (ui_state == UI_TITLE);
        capture(UI_TITLE);
        pulse(0);
        wait (ui_state == UI_SELECT);
        capture(UI_SELECT);
        pulse(1);
        if (selected_song !== 1'b1) $fatal(1, "song selection did not toggle");
        pulse(0);
        wait (ui_state == UI_PLAY);
        capture(UI_PLAY);
        pulse(2);
        wait (ui_state == UI_PAUSE);
        capture(UI_PAUSE);
        pulse(2);
        wait (ui_state == UI_PLAY);
        @(negedge clk); game_finished = 1;
        @(negedge clk); game_finished = 0;
        wait (ui_state == UI_RESULT);
        capture(UI_RESULT);
        pulse(0);
        wait (ui_state == UI_SELECT);
        $display("PASS: M2 UI INTRO/TITLE/SELECT/PLAY/PAUSE/RESULT transition and six BMP frames");
        $finish;
    end
endmodule
