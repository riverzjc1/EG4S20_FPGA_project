`timescale 1ns/1ps

module tb_rhythm_game_mvp;
    localparam integer W = 320;
    localparam integer H = 240;
    reg clk = 0;
    reg rst_n = 0;
    reg [3:0] key_rise = 0;
    reg game_enable = 1'b1;
    reg [9:0] pixel_x = 0;
    reg [9:0] pixel_y = 0;
    reg [15:0] frame_time_ms = 16'd1400;
    reg [3:0] frame_note_active = 4'b1111;
    reg [7:0] frame_combo = 8'd3;
    wire [15:0] game_time_ms;
    wire [7:0] perfect_count, good_count, miss_count, combo, max_combo;
    wire [3:0] note_active;
    wire [1:0] judge_type, judge_lane;
    wire [7:0] judge_flash_ms;
    wire [7:0] red, green, blue, pcm_u8;
    integer ppm_fd, bmp_fd, wav_fd, x, y, i;

    always #1 clk = ~clk;

    rhythm_game_core #(.CLK_HZ(1000)) u_game (
        .clk(clk), .rst_n(rst_n), .enable(game_enable), .tick_ms(1'b0), .key_rise(key_rise), .game_time_ms(game_time_ms),
        .perfect_count(perfect_count), .good_count(good_count), .miss_count(miss_count),
        .combo(combo), .max_combo(max_combo), .note_active(note_active),
        .judge_type(judge_type), .judge_lane(judge_lane), .judge_flash_ms(judge_flash_ms)
    );

    rhythm_renderer #(.SCREEN_W(W), .SCREEN_H(H)) u_renderer (
        .pixel_x(pixel_x), .pixel_y(pixel_y), .game_time_ms(frame_time_ms),
        .combo(frame_combo), .note_active(frame_note_active), .judge_type(2'd0),
        .judge_lane(2'd0), .judge_flash_ms(8'd0), .red(red), .green(green), .blue(blue)
    );

    rhythm_audio_demo u_audio (.clk(clk), .rst_n(rst_n), .pcm_u8(pcm_u8));

    task pulse_key;
        input [3:0] lane;
        begin
            @(negedge clk); key_rise = lane;
            @(negedge clk); key_rise = 0;
        end
    endtask

    task write_wav_header;
        begin
            $fwrite(wav_fd, "RIFF");
            $fwrite(wav_fd, "%c%c%c%c", 8'h64, 8'h1F, 8'h00, 8'h00); // 36 + 8000
            $fwrite(wav_fd, "WAVEfmt ");
            $fwrite(wav_fd, "%c%c%c%c", 8'h10, 8'h00, 8'h00, 8'h00);
            $fwrite(wav_fd, "%c%c", 8'h01, 8'h00); // PCM
            $fwrite(wav_fd, "%c%c", 8'h01, 8'h00); // mono
            $fwrite(wav_fd, "%c%c%c%c", 8'h40, 8'h1F, 8'h00, 8'h00); // 8000 Hz
            $fwrite(wav_fd, "%c%c%c%c", 8'h40, 8'h1F, 8'h00, 8'h00); // byte rate
            $fwrite(wav_fd, "%c%c", 8'h01, 8'h00); // block align
            $fwrite(wav_fd, "%c%c", 8'h08, 8'h00); // 8 bits/sample
            $fwrite(wav_fd, "data");
            $fwrite(wav_fd, "%c%c%c%c", 8'h40, 8'h1F, 8'h00, 8'h00); // 8000 bytes
        end
    endtask

    task write_bmp_header;
        begin
            $fwrite(bmp_fd, "BM");
            $fwrite(bmp_fd, "%c%c%c%c", 8'h36, 8'h84, 8'h03, 8'h00); // 54 + 320*240*3
            $fwrite(bmp_fd, "%c%c%c%c", 8'h00, 8'h00, 8'h00, 8'h00);
            $fwrite(bmp_fd, "%c%c%c%c", 8'h36, 8'h00, 8'h00, 8'h00); // pixel offset
            $fwrite(bmp_fd, "%c%c%c%c", 8'h28, 8'h00, 8'h00, 8'h00); // DIB header size
            $fwrite(bmp_fd, "%c%c%c%c", 8'h40, 8'h01, 8'h00, 8'h00); // width=320
            $fwrite(bmp_fd, "%c%c%c%c", 8'h10, 8'hFF, 8'hFF, 8'hFF); // top-down height=-240
            $fwrite(bmp_fd, "%c%c", 8'h01, 8'h00); // planes
            $fwrite(bmp_fd, "%c%c", 8'h18, 8'h00); // 24-bit BGR
            $fwrite(bmp_fd, "%c%c%c%c", 8'h00, 8'h00, 8'h00, 8'h00); // no compression
            $fwrite(bmp_fd, "%c%c%c%c", 8'h00, 8'h84, 8'h03, 8'h00); // pixel bytes
            $fwrite(bmp_fd, "%c%c%c%c%c%c%c%c%c%c%c%c%c%c%c%c",
                    0,0,0,0, 0,0,0,0, 0,0,0,0, 0,0,0,0);
        end
    endtask

    initial begin
        $display("[TB] reset");
        repeat (4) @(posedge clk);
        rst_n = 1;

        // Renderer contract: any settled note is removed immediately, not
        // only when it would have received a PERFECT judgement.
        frame_time_ms = 16'd1000; pixel_x = 10'd70; pixel_y = 10'd198; #1;
        if ({red, green, blue} !== 24'hFF648A) $fatal(1, "active note 0 was not rendered");
        frame_note_active[0] = 1'b0; #1;
        if ({red, green, blue} !== 24'hFFE057) $fatal(1, "resolved note 0 was still rendered");
        frame_note_active = 4'b1111;
        frame_time_ms = 16'd1400;

        // Pause must freeze gameplay time rather than only masking the UI.
        wait (game_time_ms == 16'd900);
        game_enable = 1'b0;
        repeat (8) @(posedge clk);
        if (game_time_ms !== 16'd900) $fatal(1, "pause did not freeze game time");
        game_enable = 1'b1;

        wait (game_time_ms == 16'd1000); pulse_key(4'b0001); // PERFECT lane 0
        #1;
        if ((note_active[0] !== 1'b0) || (judge_type !== 2'd1) ||
            (judge_lane !== 2'd0) || (judge_flash_ms == 0)) begin
            $fatal(1, "PERFECT did not immediately resolve note 0");
        end
        wait (game_time_ms == 16'd1550); pulse_key(4'b0010); // GOOD lane 1, +50 ms
        #1;
        if ((note_active[1] !== 1'b0) || (judge_type !== 2'd2) ||
            (judge_lane !== 2'd1) || (judge_flash_ms == 0)) begin
            $fatal(1, "GOOD did not immediately resolve note 1");
        end
        wait (game_time_ms == 16'd2000); pulse_key(4'b0100); // PERFECT lane 2
        wait (game_time_ms == 16'd2600); // lane 3 deliberately missed
        #1;
        if ((perfect_count !== 8'd2) || (good_count !== 8'd1) ||
            (miss_count !== 8'd1) || (max_combo !== 8'd3)) begin
            $display("[TB] FAIL P=%0d G=%0d M=%0d max_combo=%0d", perfect_count, good_count, miss_count, max_combo);
            $fatal(1);
        end
        if ((note_active[3] !== 1'b0) || (judge_type !== 2'd3) ||
            (judge_lane !== 2'd3) || (judge_flash_ms == 0)) begin
            $fatal(1, "MISS did not immediately resolve note 3");
        end
        $display("[TB] PASS P=%0d G=%0d M=%0d max_combo=%0d", perfect_count, good_count, miss_count, max_combo);

        ppm_fd = $fopen("artifacts/rhythm_frame_1400ms.ppm", "wb");
        if (ppm_fd == 0) $fatal(1, "cannot create PPM artifact");
        bmp_fd = $fopen("artifacts/rhythm_frame_1400ms.bmp", "wb");
        if (bmp_fd == 0) $fatal(1, "cannot create BMP artifact");
        $fwrite(ppm_fd, "P6\n%0d %0d\n255\n", W, H);
        write_bmp_header;
        for (y = 0; y < H; y = y + 1) begin
            for (x = 0; x < W; x = x + 1) begin
                pixel_x = x; pixel_y = y; #1;
                $fwrite(ppm_fd, "%c%c%c", red, green, blue);
                $fwrite(bmp_fd, "%c%c%c", blue, green, red);
            end
        end
        $fclose(ppm_fd);
        $fclose(bmp_fd);

        wav_fd = $fopen("artifacts/rhythm_demo.wav", "wb");
        if (wav_fd == 0) $fatal(1, "cannot create WAV artifact");
        write_wav_header;
        for (i = 0; i < 8000; i = i + 1) begin
            @(posedge clk); #1;
            $fwrite(wav_fd, "%c", pcm_u8);
        end
        $fclose(wav_fd);
        $display("[TB] artifacts written: rhythm_frame_1400ms.ppm/.bmp, rhythm_demo.wav");
        $finish;
    end
endmodule
