// Combinational scanline renderer. It deliberately stores no frame buffer.
module rhythm_renderer #(
    parameter integer SCREEN_W = 320,
    parameter integer SCREEN_H = 240,
    parameter integer JUDGE_Y = 198,
    parameter integer APPROACH_MS = 1200
) (
    input  wire [9:0]  pixel_x,
    input  wire [9:0]  pixel_y,
    input  wire [15:0] game_time_ms,
    input  wire [7:0]  combo,
    output reg  [7:0]  red,
    output reg  [7:0]  green,
    output reg  [7:0]  blue
);
    integer note_y0, note_y1, note_y2, note_y3;
    integer visible0, visible1, visible2, visible3;
    integer lane;

    function integer lane_at;
        input [9:0] x;
        begin
            if      ((x >= 60)  && (x < 104)) lane_at = 0;
            else if ((x >= 108) && (x < 152)) lane_at = 1;
            else if ((x >= 156) && (x < 200)) lane_at = 2;
            else if ((x >= 204) && (x < 248)) lane_at = 3;
            else                             lane_at = -1;
        end
    endfunction

    always @(*) begin
        note_y0 = JUDGE_Y - ((1000 - game_time_ms) * JUDGE_Y) / APPROACH_MS;
        note_y1 = JUDGE_Y - ((1500 - game_time_ms) * JUDGE_Y) / APPROACH_MS;
        note_y2 = JUDGE_Y - ((2000 - game_time_ms) * JUDGE_Y) / APPROACH_MS;
        note_y3 = JUDGE_Y - ((2500 - game_time_ms) * JUDGE_Y) / APPROACH_MS;
        visible0 = (game_time_ms <= 1100);
        visible1 = (game_time_ms >= 300)  && (game_time_ms <= 1600);
        visible2 = (game_time_ms >= 800)  && (game_time_ms <= 2100);
        visible3 = (game_time_ms >= 1300) && (game_time_ms <= 2600);
        lane = lane_at(pixel_x);

        // Background, HUD stripe, then neutral track surface.
        red = 8'h0A; green = 8'h10; blue = 8'h24;
        if (pixel_y < 24) begin
            red = 8'h18; green = 8'h2B; blue = 8'h55;
        end
        if (lane >= 0) begin
            red = 8'h16; green = 8'h22; blue = 8'h43;
        end
        if ((pixel_x == 56) || (pixel_x == 104) || (pixel_x == 152) ||
            (pixel_x == 200) || (pixel_x == 248)) begin
            red = 8'h45; green = 8'h5C; blue = 8'h90;
        end
        if ((pixel_y >= JUDGE_Y) && (pixel_y < JUDGE_Y + 3)) begin
            red = 8'hFF; green = 8'hE0; blue = 8'h57;
        end

        // A tiny combo meter in the HUD: three lit blocks mean combo=3.
        if ((pixel_y >= 6) && (pixel_y < 18) && (pixel_x >= 260) &&
            (pixel_x < (260 + combo * 8))) begin
            red = 8'h7A; green = 8'hE5; blue = 8'hFF;
        end

        if (visible0 && (lane == 0) && (pixel_y >= note_y0) && (pixel_y < note_y0 + 12)) begin
            red = 8'hFF; green = 8'h64; blue = 8'h8A;
        end
        if (visible1 && (lane == 1) && (pixel_y >= note_y1) && (pixel_y < note_y1 + 12)) begin
            red = 8'hFF; green = 8'hB7; blue = 8'h4D;
        end
        if (visible2 && (lane == 2) && (pixel_y >= note_y2) && (pixel_y < note_y2 + 12)) begin
            red = 8'h5C; green = 8'hE1; blue = 8'hE6;
        end
        if (visible3 && (lane == 3) && (pixel_y >= note_y3) && (pixel_y < note_y3 + 12)) begin
            red = 8'hAA; green = 8'h8C; blue = 8'hFF;
        end
    end
endmodule
