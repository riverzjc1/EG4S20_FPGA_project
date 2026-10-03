`timescale 1ns/1ps

// M1's real judgement outputs are the source bundle for the M2 pixel snapshot.
module tb_m2v_m1_snapshot_integration;
    localparam [2:0] UI_PLAY = 3'd3, UI_RESULT = 3'd5;
    reg game_clk = 1'b0;
    reg pix_clk = 1'b0;
    reg rst_n = 1'b0;
    reg [3:0] key_rise = 0;
    reg pix_snapshot_request = 0;
    wire [15:0] game_time_ms;
    wire [3:0] note_active, pix_note_active;
    wire [1:0] judge_type, judge_lane, pix_judge_type, pix_judge_lane;
    wire [7:0] judge_flash_ms, pix_judge_flash_ms;
    wire [31:0] pix_spectrum;
    wire [7:0] perfect_count, good_count, miss_count, combo, max_combo;
    wire [2:0] src_ui_state = (game_time_ms >= 16'd2600) ? UI_RESULT : UI_PLAY;
    wire pix_snapshot_update;
    wire [2:0] pix_ui_state;
    wire pix_selected_song;
    wire [15:0] pix_time_ms;
    wire [7:0] pix_perfect_count, pix_good_count, pix_miss_count, pix_combo, pix_max_combo;

    always #1 game_clk = ~game_clk;
    always #20 pix_clk = ~pix_clk;

    rhythm_game_core #(.CLK_HZ(1000)) u_game (
        .clk(game_clk), .rst_n(rst_n), .enable(1'b1), .tick_ms(1'b0), .key_rise(key_rise), .game_time_ms(game_time_ms),
        .perfect_count(perfect_count), .good_count(good_count), .miss_count(miss_count),
        .combo(combo), .max_combo(max_combo), .note_active(note_active), .judge_type(judge_type), .judge_lane(judge_lane), .judge_flash_ms(judge_flash_ms)
    );

    m2v_ui_snapshot u_snapshot (
        .src_clk(game_clk), .src_rst_n(rst_n), .src_ui_state(src_ui_state), .src_selected_song(1'b0),
        .src_time_ms(game_time_ms), .src_perfect_count(perfect_count), .src_good_count(good_count),
        .src_miss_count(miss_count), .src_combo(combo), .src_max_combo(max_combo), .src_note_active(note_active), .src_judge_type(judge_type), .src_judge_lane(judge_lane), .src_judge_flash_ms(judge_flash_ms), .src_cues(121'd0),.pix_cues(),.src_spectrum(32'd0), .pix_clk(pix_clk), .pix_rst_n(rst_n),
        .pix_snapshot_request(pix_snapshot_request), .pix_snapshot_update(pix_snapshot_update),
        .pix_ui_state(pix_ui_state), .pix_selected_song(pix_selected_song), .pix_time_ms(pix_time_ms),
        .pix_perfect_count(pix_perfect_count), .pix_good_count(pix_good_count),
        .pix_miss_count(pix_miss_count), .pix_combo(pix_combo), .pix_max_combo(pix_max_combo), .pix_note_active(pix_note_active), .pix_judge_type(pix_judge_type), .pix_judge_lane(pix_judge_lane), .pix_judge_flash_ms(pix_judge_flash_ms), .pix_spectrum(pix_spectrum)
    );

    task pulse_key;
        input [3:0] lane;
        begin
            @(negedge game_clk); key_rise = lane;
            @(negedge game_clk); key_rise = 0;
        end
    endtask

    task request_snapshot;
        begin
            repeat (3) begin
                repeat (12) @(negedge pix_clk);
                pix_snapshot_request=1;
                @(negedge pix_clk); pix_snapshot_request=0;
            end
            @(negedge pix_clk);
        end
    endtask

    initial begin
        repeat (4) @(posedge game_clk);
        rst_n = 1'b1;
        wait (game_time_ms == 16'd1000); pulse_key(4'b0001);
        wait (game_time_ms == 16'd1550); pulse_key(4'b0010);
        wait (game_time_ms == 16'd2000); pulse_key(4'b0100);
        wait (game_time_ms >= 16'd2600);
        request_snapshot;
        if ((perfect_count !== 8'd2) || (good_count !== 8'd1) || (miss_count !== 8'd1) || (max_combo !== 8'd3))
            $fatal(1, "M1 judgement result changed before snapshot");
        if ((pix_ui_state !== UI_RESULT) || (pix_perfect_count !== 8'd2) || (pix_good_count !== 8'd1) ||
            (pix_miss_count !== 8'd1) || (pix_combo !== 8'd0) || (pix_max_combo !== 8'd3))
            $fatal(1, "M1 to M2 pixel snapshot integration mismatch");
        $display("PASS: M2-V4 M1 judgement -> coherent pixel snapshot: P=%0d G=%0d M=%0d", pix_perfect_count, pix_good_count, pix_miss_count);
        $finish;
    end
endmodule
