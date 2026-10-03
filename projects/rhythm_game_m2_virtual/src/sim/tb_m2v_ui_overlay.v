`timescale 1ns/1ps

module tb_m2v_ui_overlay;
    localparam integer FRAME_WIDTH  = 640;
    localparam integer FRAME_HEIGHT = 480;
    localparam [2:0] UI_TITLE  = 3'd1;
    localparam [2:0] UI_SELECT = 3'd2;
    localparam [2:0] UI_PLAY   = 3'd3;
    localparam [2:0] UI_PAUSE  = 3'd4;
    localparam [2:0] UI_RESULT = 3'd5;
    reg clk=0, rst_n=0;
    always #20 clk=~clk;
    reg [9:0] pixel_x = 0;
    reg [9:0] pixel_y = 0;
    reg [2:0] ui_state = UI_TITLE;
    reg selected_song = 1'b1;
    reg [15:0] ui_time_ms = 0;
    reg [7:0] perfect_count = 8'd8;
    reg [7:0] good_count = 8'd4;
    reg [7:0] miss_count = 8'd1;
    reg [7:0] combo = 8'd12;
    wire [18:0] pixel_addr;
    wire [23:0] background_rgb;
    wire [23:0] pixel_rgb;
    integer frame_fd;
    integer file_fd;
    integer byte_value;
    integer blue_byte;
    integer green_byte;
    integer red_byte;
    integer row;
    integer col;
    integer x;
    integer y;

    assign pixel_addr = pixel_y * FRAME_WIDTH + pixel_x;

    m2v_framebuffer u_framebuffer (
        .pixel_addr(pixel_addr), .display_buffer(1'b0), .pixel_rgb(background_rgb)
    );

    m2v_ui_compositor u_compositor (
        .pix_clk(clk), .pix_rst_n(rst_n), .snapshot_update(1'b1), .max_combo(8'd12),
        .pixel_x(pixel_x), .pixel_y(pixel_y), .cues(121'd0),.background_rgb(background_rgb),
        .ui_state(ui_state), .selected_song(selected_song), .ui_time_ms(ui_time_ms),
        .perfect_count(perfect_count), .good_count(good_count), .miss_count(miss_count), .combo(combo), .note_active(4'hf), .judge_type(2'd0), .judge_lane(2'd0), .judge_flash_ms(8'd0), .spectrum(32'd0),
        .pixel_rgb(pixel_rgb)
    );

    task write_bmp_header;
        begin
            $fwrite(frame_fd, "BM");
            $fwrite(frame_fd, "%c%c%c%c", 8'h36, 8'h10, 8'h0E, 8'h00);
            $fwrite(frame_fd, "%c%c%c%c", 0,0,0,0);
            $fwrite(frame_fd, "%c%c%c%c", 8'h36,0,0,0);
            $fwrite(frame_fd, "%c%c%c%c", 8'h28,0,0,0);
            $fwrite(frame_fd, "%c%c%c%c", 8'h80,2,0,0);
            $fwrite(frame_fd, "%c%c%c%c", 8'h20,8'hFE,8'hFF,8'hFF);
            $fwrite(frame_fd, "%c%c", 1,0); $fwrite(frame_fd, "%c%c", 8'h18,0);
            $fwrite(frame_fd, "%c%c%c%c", 0,0,0,0); $fwrite(frame_fd, "%c%c%c%c", 0,8'h10,14,0);
            $fwrite(frame_fd, "%c%c%c%c%c%c%c%c%c%c%c%c%c%c%c%c", 0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0);
        end
    endtask

    task load_background;
        begin
            file_fd = $fopen("../../assets/card_image_1.bmp", "rb");
            if (file_fd == 0) $fatal(1, "cannot open virtual TF background");
            for (col = 0; col < 54; col = col + 1) byte_value = $fgetc(file_fd);
            for (row = 0; row < FRAME_HEIGHT; row = row + 1)
                for (col = 0; col < FRAME_WIDTH; col = col + 1) begin
                    blue_byte = $fgetc(file_fd); green_byte = $fgetc(file_fd); red_byte = $fgetc(file_fd);
                    if ((blue_byte < 0) || (green_byte < 0) || (red_byte < 0)) $fatal(1, "truncated virtual TF background");
                    u_framebuffer.frame0[(FRAME_HEIGHT - 1 - row) * FRAME_WIDTH + col] = {red_byte[7:0], green_byte[7:0], blue_byte[7:0]};
                end
            $fclose(file_fd);
        end
    endtask

    task capture_frame;
        input [255:0] filename;
        begin
            frame_fd = $fopen(filename, "wb");
            if (frame_fd == 0) $fatal(1, "cannot create M2-V2 frame");
            write_bmp_header;
            for (y = 0; y < FRAME_HEIGHT; y = y + 1)
                for (x = 0; x < FRAME_WIDTH; x = x + 1) begin
                    pixel_x = x; pixel_y = y; #1;
                    if ((^pixel_rgb) === 1'bx) $fatal(1, "X pixel in M2-V2 compositor");
                    $fwrite(frame_fd, "%c%c%c", pixel_rgb[7:0], pixel_rgb[15:8], pixel_rgb[23:16]);
                end
            $fclose(frame_fd);
        end
    endtask

    task expect_background;
        input [9:0] x_pos;
        input [9:0] y_pos;
        begin
            pixel_x = x_pos; pixel_y = y_pos; #1;
            if (pixel_rgb !== background_rgb) $fatal(1, "background was unexpectedly covered at (%0d,%0d)", x_pos, y_pos);
        end
    endtask

    task expect_overlay;
        input [9:0] x_pos;
        input [9:0] y_pos;
        begin
            pixel_x = x_pos; pixel_y = y_pos; #1;
            if (pixel_rgb === background_rgb) $fatal(1, "UI overlay missing at (%0d,%0d)", x_pos, y_pos);
        end
    endtask

    initial begin
        load_background;
        #80;rst_n=1;#80;
        ui_state = UI_TITLE;
        expect_background(10, 10);
        expect_overlay(320, 220);
        capture_frame("artifacts/m2v_title_overlay.bmp");
        ui_state = UI_SELECT;
        expect_background(320, 20);
        expect_overlay(80, 180);
        capture_frame("artifacts/m2v_select_overlay.bmp");
        ui_state = UI_PLAY;
        expect_background(20, 240);
        expect_overlay(120, 240);
        capture_frame("artifacts/m2v_play_overlay.bmp");
        ui_state = UI_PAUSE;
        capture_frame("artifacts/m2v_pause_overlay.bmp");
        ui_state = UI_RESULT;
        capture_frame("artifacts/m2v_result_overlay.bmp");
        $display("PASS: M2-V2 virtual SDRAM BMP background with M2 title/select/play/pause/result OSD");
        $finish;
    end
endmodule
