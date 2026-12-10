// Four-lane, ROM-chart timing and judgement core for the MVP simulation slice.
module rhythm_game_core #(
    parameter integer CLK_HZ = 50_000_000,
    parameter integer EXTERNAL_TICK = 0,
    parameter integer PRACTICE = 0
) (
    input  wire        clk,
    input  wire        rst_n,
    input  wire        enable,
    input  wire        tick_ms,
    // Debounced, one-clock key press events. Bit 0..3 map to lanes 0..3.
    input  wire [3:0]  key_rise,
    output reg  [15:0] game_time_ms,
    output reg  [7:0]  perfect_count,
    output reg  [7:0]  good_count,
    output reg  [7:0]  miss_count,
    output reg  [7:0]  combo,
    output reg  [7:0]  max_combo,
    // A cleared bit means its chart note has been judged and must not render.
    output wire [3:0]  note_active,
    // Short-lived render feedback.  1=PERFECT, 2=GOOD, 3=MISS.
    output reg  [1:0]  judge_type,
    output reg  [1:0]  judge_lane,
    output reg  [7:0]  judge_flash_ms
);
    localparam integer MS_DIV = (CLK_HZ < 1000) ? 1 : (CLK_HZ / 1000);
    localparam [1:0] JUDGE_NONE    = 2'd0,
                     JUDGE_PERFECT = 2'd1,
                     JUDGE_GOOD    = 2'd2,
                     JUDGE_MISS    = 2'd3;
    localparam [7:0] JUDGE_FLASH_MS = 8'd180;
    localparam [15:0] NOTE0=PRACTICE ? 2000 : 1000,
                      NOTE1=PRACTICE ? 4000 : 1500,
                      NOTE2=PRACTICE ? 6000 : 2000,
                      NOTE3=PRACTICE ? 8000 : 2500;
    localparam [15:0] PERFECT_WINDOW=PRACTICE ? 100 : 25,
                      GOOD_WINDOW=PRACTICE ? 300 : 75;

    reg [31:0] ms_divider;
    reg [3:0]  note_done;

    assign note_active = ~note_done;

    function [15:0] abs_diff;
        input [15:0] a;
        input [15:0] b;
        begin
            abs_diff = (a >= b) ? (a - b) : (b - a);
        end
    endfunction

    task register_hit;
        input [15:0] note_time;
        input        lane_pressed;
        input [1:0]  note_index;
        reg [15:0] delta;
        begin
            if (lane_pressed && !note_done[note_index]) begin
                delta = abs_diff(game_time_ms, note_time);
                if (delta <= GOOD_WINDOW) begin
                    note_done[note_index] <= 1'b1;
                    if (delta <= PERFECT_WINDOW) begin
                        perfect_count <= perfect_count + 1'b1;
                        judge_type <= JUDGE_PERFECT;
                    end else begin
                        good_count <= good_count + 1'b1;
                        judge_type <= JUDGE_GOOD;
                    end
                    judge_lane <= note_index;
                    judge_flash_ms <= JUDGE_FLASH_MS;
                    combo <= combo + 1'b1;
                    if ((combo + 1'b1) > max_combo)
                        max_combo <= combo + 1'b1;
                end
            end
        end
    endtask

    always @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            ms_divider    <= 0;
            game_time_ms  <= 0;
            perfect_count <= 0;
            good_count    <= 0;
            miss_count    <= 0;
            combo         <= 0;
            max_combo     <= 0;
            note_done     <= 0;
            judge_type    <= JUDGE_NONE;
            judge_lane    <= 0;
            judge_flash_ms <= 0;
        end else if (enable) begin
            if (EXTERNAL_TICK ? tick_ms : (ms_divider == MS_DIV - 1)) begin
                ms_divider   <= 0;
                game_time_ms <= game_time_ms + 1'b1;
                if (judge_flash_ms != 0) begin
                    judge_flash_ms <= judge_flash_ms - 1'b1;
                    if (judge_flash_ms == 8'd1)
                        judge_type <= JUDGE_NONE;
                end
            end else begin
                if (!EXTERNAL_TICK) ms_divider <= ms_divider + 1'b1;
            end

            register_hit(NOTE0, key_rise[0], 2'd0);
            register_hit(NOTE1, key_rise[1], 2'd1);
            register_hit(NOTE2, key_rise[2], 2'd2);
            register_hit(NOTE3, key_rise[3], 2'd3);

            // An unhit note becomes a MISS strictly after its GOOD window.
            if (!note_done[0] && (game_time_ms > NOTE0+GOOD_WINDOW)) begin
                note_done[0] <= 1'b1; miss_count <= miss_count + 1'b1; combo <= 0;
                judge_type <= JUDGE_MISS; judge_lane <= 2'd0; judge_flash_ms <= JUDGE_FLASH_MS;
            end
            if (!note_done[1] && (game_time_ms > NOTE1+GOOD_WINDOW)) begin
                note_done[1] <= 1'b1; miss_count <= miss_count + 1'b1; combo <= 0;
                judge_type <= JUDGE_MISS; judge_lane <= 2'd1; judge_flash_ms <= JUDGE_FLASH_MS;
            end
            if (!note_done[2] && (game_time_ms > NOTE2+GOOD_WINDOW)) begin
                note_done[2] <= 1'b1; miss_count <= miss_count + 1'b1; combo <= 0;
                judge_type <= JUDGE_MISS; judge_lane <= 2'd2; judge_flash_ms <= JUDGE_FLASH_MS;
            end
            if (!note_done[3] && (game_time_ms > NOTE3+GOOD_WINDOW)) begin
                note_done[3] <= 1'b1; miss_count <= miss_count + 1'b1; combo <= 0;
                judge_type <= JUDGE_MISS; judge_lane <= 2'd3; judge_flash_ms <= JUDGE_FLASH_MS;
            end
        end
    end
endmodule
