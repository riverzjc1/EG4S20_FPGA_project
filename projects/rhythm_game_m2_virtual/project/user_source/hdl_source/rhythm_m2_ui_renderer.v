// M2 scanline UI renderer for the 320x240 simulation model. No frame buffer.
module rhythm_m2_ui_renderer (
    input  wire [9:0]  pixel_x,
    input  wire [9:0]  pixel_y,
    input  wire [2:0]  ui_state,
    input  wire        selected_song,
    input  wire [15:0] ui_time_ms,
    input  wire [7:0]  perfect_count,
    input  wire [7:0]  good_count,
    input  wire [7:0]  miss_count,
    input  wire [7:0]  combo,
    output reg  [7:0]  red,
    output reg  [7:0]  green,
    output reg  [7:0]  blue
);
    localparam [2:0] UI_INTRO  = 3'd0,
                     UI_TITLE  = 3'd1,
                     UI_SELECT = 3'd2,
                     UI_PLAY   = 3'd3,
                     UI_PAUSE  = 3'd4,
                     UI_RESULT = 3'd5;
    integer lane_index;

    // Small 5x7 uppercase glyphs, expanded three times by glyph_at.  Keeping
    // this in logic avoids a font ROM in the first M2 UI slice.
    localparam [4:0] GLYPH_A = 5'd1, GLYPH_B = 5'd2, GLYPH_C = 5'd3,
                     GLYPH_D = 5'd4, GLYPH_E = 5'd5, GLYPH_G = 5'd6,
                     GLYPH_H = 5'd7, GLYPH_I = 5'd8, GLYPH_L = 5'd9,
                     GLYPH_M = 5'd10, GLYPH_N = 5'd11, GLYPH_O = 5'd12,
                     GLYPH_P = 5'd13, GLYPH_R = 5'd14, GLYPH_S = 5'd15,
                     GLYPH_T = 5'd16, GLYPH_U = 5'd17, GLYPH_Y = 5'd18;

    function [4:0] glyph_row;
        input [4:0] glyph;
        input [2:0] row;
        begin
            glyph_row = 5'b00000;
            case (glyph)
                GLYPH_A: case (row) 0: glyph_row=5'b01110; 1,2: glyph_row=5'b10001; 3: glyph_row=5'b11111; 4,5,6: glyph_row=5'b10001; endcase
                GLYPH_B: case (row) 0,3: glyph_row=5'b11110; 1,2,4,5: glyph_row=5'b10001; 6: glyph_row=5'b11110; endcase
                GLYPH_C: case (row) 0: glyph_row=5'b01111; 1,2,3,4,5: glyph_row=5'b10000; 6: glyph_row=5'b01111; endcase
                GLYPH_D: case (row) 0,6: glyph_row=5'b11110; 1,2,3,4,5: glyph_row=5'b10001; endcase
                GLYPH_E: case (row) 0,3,6: glyph_row=5'b11111; default: glyph_row=5'b10000; endcase
                GLYPH_G: case (row) 0: glyph_row=5'b01111; 1,2: glyph_row=5'b10000; 3: glyph_row=5'b10111; 4,5: glyph_row=5'b10001; 6: glyph_row=5'b01110; endcase
                GLYPH_H: case (row) 3: glyph_row=5'b11111; default: glyph_row=5'b10001; endcase
                GLYPH_I: case (row) 0,6: glyph_row=5'b11111; default: glyph_row=5'b00100; endcase
                GLYPH_L: case (row) 6: glyph_row=5'b11111; default: glyph_row=5'b10000; endcase
                GLYPH_M: case (row) 0,6: glyph_row=5'b10001; 1: glyph_row=5'b11011; 2: glyph_row=5'b10101; default: glyph_row=5'b10001; endcase
                GLYPH_N: case (row) 0,6: glyph_row=5'b10001; 1: glyph_row=5'b11001; 2: glyph_row=5'b10101; 3: glyph_row=5'b10011; default: glyph_row=5'b10001; endcase
                GLYPH_O: case (row) 0,6: glyph_row=5'b01110; default: glyph_row=5'b10001; endcase
                GLYPH_P: case (row) 0,3: glyph_row=5'b11110; 1,2: glyph_row=5'b10001; default: glyph_row=5'b10000; endcase
                GLYPH_R: case (row) 0,3: glyph_row=5'b11110; 1,2: glyph_row=5'b10001; 4: glyph_row=5'b10100; 5: glyph_row=5'b10010; 6: glyph_row=5'b10001; endcase
                GLYPH_S: case (row) 0: glyph_row=5'b01111; 1,2: glyph_row=5'b10000; 3: glyph_row=5'b01110; 4,5: glyph_row=5'b00001; 6: glyph_row=5'b11110; endcase
                GLYPH_T: case (row) 0: glyph_row=5'b11111; default: glyph_row=5'b00100; endcase
                GLYPH_U: case (row) 6: glyph_row=5'b01110; default: glyph_row=5'b10001; endcase
                GLYPH_Y: case (row) 0: glyph_row=5'b10001; 1: glyph_row=5'b01010; 2: glyph_row=5'b00100; default: glyph_row=5'b00100; endcase
                default: glyph_row = 5'b00000;
            endcase
        end
    endfunction

    function glyph_at;
        input [4:0] glyph;
        input [9:0] px;
        input [9:0] py;
        input integer origin_x;
        input integer origin_y;
        integer glyph_col;
        integer glyph_row_index;
        reg [4:0] row_pattern;
        begin
            glyph_at = 1'b0;
            if ((px >= origin_x) && (px < origin_x + 15) &&
                (py >= origin_y) && (py < origin_y + 21)) begin
                glyph_col = (px - origin_x) / 3;
                glyph_row_index = (py - origin_y) / 3;
                row_pattern = glyph_row(glyph, glyph_row_index[2:0]);
                glyph_at = row_pattern[4-glyph_col];
            end
        end
    endfunction

    always @(*) begin
        red = 8'h08; green = 8'h10; blue = 8'h28;
        lane_index = -1;

        case (ui_state)
            UI_INTRO: begin
                red = 8'h05; green = 8'h12; blue = 8'h30;
                if ((pixel_y > 90) && (pixel_y < 150) &&
                    (pixel_x > (40 + ui_time_ms[5:0])) && (pixel_x < (280 - ui_time_ms[5:0]))) begin
                    red = 8'h3D; green = 8'hE8; blue = 8'hFF;
                end
                if ((pixel_x > 90) && (pixel_x < 230) && (pixel_y > 106) && (pixel_y < 134)) begin
                    red = 8'hFF; green = 8'hD8; blue = 8'h5A;
                end
            end
            UI_TITLE: begin
                if ((pixel_x >= 34) && (pixel_x < 286) && (pixel_y >= 44) && (pixel_y < 184)) begin
                    red = 8'h12; green = 8'h29; blue = 8'h56;
                end
                if ((pixel_x >= 42) && (pixel_x < 278) && (pixel_y >= 52) && (pixel_y < 60)) begin
                    red = 8'h5A; green = 8'hE8; blue = 8'hFF;
                end
                if ((pixel_x >= 68) && (pixel_x < 252) && (pixel_y >= 88) && (pixel_y < 128)) begin
                    red = 8'hFF; green = 8'hC6; blue = 8'h53;
                end
                if ((pixel_y >= 164) && (pixel_y < 172) && (pixel_x >= 96) && (pixel_x < 224)) begin
                    red = 8'h7D; green = 8'hFF; blue = 8'hA2;
                end
                if (glyph_at(GLYPH_R,pixel_x,pixel_y,61,68) || glyph_at(GLYPH_H,pixel_x,pixel_y,79,68) ||
                    glyph_at(GLYPH_Y,pixel_x,pixel_y,97,68) || glyph_at(GLYPH_T,pixel_x,pixel_y,115,68) ||
                    glyph_at(GLYPH_H,pixel_x,pixel_y,133,68) || glyph_at(GLYPH_M,pixel_x,pixel_y,151,68)) begin
                    red = 8'hE8; green = 8'hFA; blue = 8'hFF;
                end
                if (glyph_at(GLYPH_S,pixel_x,pixel_y,119,99) || glyph_at(GLYPH_T,pixel_x,pixel_y,137,99) ||
                    glyph_at(GLYPH_A,pixel_x,pixel_y,155,99) || glyph_at(GLYPH_R,pixel_x,pixel_y,173,99) ||
                    glyph_at(GLYPH_T,pixel_x,pixel_y,191,99)) begin
                    red = 8'h12; green = 8'h29; blue = 8'h56;
                end
            end
            UI_SELECT: begin
                if ((pixel_y >= 36) && (pixel_y < 204) && (pixel_x >= 20) && (pixel_x < 148)) begin
                    red = selected_song ? 8'h19 : 8'h35;
                    green = selected_song ? 8'h2A : 8'hD8;
                    blue = selected_song ? 8'h58 : 8'hFF;
                end
                if ((pixel_y >= 36) && (pixel_y < 204) && (pixel_x >= 172) && (pixel_x < 300)) begin
                    red = selected_song ? 8'hFF : 8'h21;
                    green = selected_song ? 8'hB9 : 8'h38;
                    blue = selected_song ? 8'h57 : 8'h68;
                end
                if ((pixel_y >= 48) && (pixel_y < 58) &&
                    ((!selected_song && pixel_x >= 28 && pixel_x < 140) ||
                     ( selected_song && pixel_x >= 180 && pixel_x < 292))) begin
                    red = 8'hFF; green = 8'hFF; blue = 8'hFF;
                end
                if (glyph_at(GLYPH_S,pixel_x,pixel_y,35,72) || glyph_at(GLYPH_O,pixel_x,pixel_y,53,72) ||
                    glyph_at(GLYPH_N,pixel_x,pixel_y,71,72) || glyph_at(GLYPH_G,pixel_x,pixel_y,89,72) ||
                    glyph_at(GLYPH_A,pixel_x,pixel_y,107,72) || glyph_at(GLYPH_S,pixel_x,pixel_y,187,72) ||
                    glyph_at(GLYPH_O,pixel_x,pixel_y,205,72) || glyph_at(GLYPH_N,pixel_x,pixel_y,223,72) ||
                    glyph_at(GLYPH_G,pixel_x,pixel_y,241,72) || glyph_at(GLYPH_B,pixel_x,pixel_y,259,72)) begin
                    red = 8'hF3; green = 8'hFB; blue = 8'hFF;
                end
            end
            UI_PLAY, UI_PAUSE: begin
                if (pixel_y < 30) begin
                    red = 8'h13; green = 8'h34; blue = 8'h66;
                end
                if ((pixel_x >= 36) && (pixel_x < 96)) lane_index = 0;
                else if ((pixel_x >= 104) && (pixel_x < 164)) lane_index = 1;
                else if ((pixel_x >= 172) && (pixel_x < 232)) lane_index = 2;
                else if ((pixel_x >= 240) && (pixel_x < 300)) lane_index = 3;
                if (lane_index >= 0) begin
                    red = 8'h14; green = 8'h23; blue = 8'h45;
                end
                if ((pixel_x == 32) || (pixel_x == 100) || (pixel_x == 168) ||
                    (pixel_x == 236) || (pixel_x == 304)) begin
                    red = 8'h60; green = 8'h82; blue = 8'hB8;
                end
                if ((pixel_y >= 190) && (pixel_y < 194)) begin
                    red = 8'hFF; green = 8'hDD; blue = 8'h63;
                end
                if ((pixel_y >= 8) && (pixel_y < 22) && (pixel_x >= 220) &&
                    (pixel_x < (220 + combo * 4))) begin
                    red = 8'h6E; green = 8'hF5; blue = 8'hFF;
                end
                if (((pixel_x >= 48) && (pixel_x < 84) && (pixel_y >= 38 + ui_time_ms[7:0]) && (pixel_y < 48 + ui_time_ms[7:0])) ||
                    ((pixel_x >= 184) && (pixel_x < 220) && (pixel_y >= 78 + ui_time_ms[6:0]) && (pixel_y < 88 + ui_time_ms[6:0])) ||
                    ((pixel_x >= 252) && (pixel_x < 288) && (pixel_y >= 122 + ui_time_ms[5:0]) && (pixel_y < 132 + ui_time_ms[5:0]))) begin
                    red = 8'h7D; green = 8'hFF; blue = 8'hA2;
                end
                if (glyph_at(GLYPH_C,pixel_x,pixel_y,38,5) || glyph_at(GLYPH_O,pixel_x,pixel_y,56,5) ||
                    glyph_at(GLYPH_M,pixel_x,pixel_y,74,5) || glyph_at(GLYPH_B,pixel_x,pixel_y,92,5) ||
                    glyph_at(GLYPH_O,pixel_x,pixel_y,110,5)) begin
                    red = 8'hE8; green = 8'hFA; blue = 8'hFF;
                end
                if (ui_state == UI_PAUSE) begin
                    if ((pixel_x >= 72) && (pixel_x < 248) && (pixel_y >= 82) && (pixel_y < 158)) begin
                        red = 8'h10; green = 8'h16; blue = 8'h2A;
                    end
                    if ((pixel_x >= 92) && (pixel_x < 228) && (pixel_y >= 110) && (pixel_y < 130)) begin
                        red = 8'hFF; green = 8'hCA; blue = 8'h62;
                    end
                end
            end
            UI_RESULT: begin
                if ((pixel_x >= 48) && (pixel_x < 272) && (pixel_y >= 34) && (pixel_y < 210)) begin
                    red = 8'h16; green = 8'h2D; blue = 8'h58;
                end
                if ((pixel_x >= 76) && (pixel_x < (76 + perfect_count * 10)) && (pixel_y >= 78) && (pixel_y < 96)) begin
                    red = 8'h65; green = 8'hF4; blue = 8'hFF;
                end
                if ((pixel_x >= 76) && (pixel_x < (76 + good_count * 10)) && (pixel_y >= 112) && (pixel_y < 130)) begin
                    red = 8'hFF; green = 8'hD0; blue = 8'h55;
                end
                if ((pixel_x >= 76) && (pixel_x < (76 + miss_count * 10)) && (pixel_y >= 146) && (pixel_y < 164)) begin
                    red = 8'hFF; green = 8'h72; blue = 8'h8B;
                end
                if (glyph_at(GLYPH_R,pixel_x,pixel_y,106,47) || glyph_at(GLYPH_E,pixel_x,pixel_y,124,47) ||
                    glyph_at(GLYPH_S,pixel_x,pixel_y,142,47) || glyph_at(GLYPH_U,pixel_x,pixel_y,160,47) ||
                    glyph_at(GLYPH_L,pixel_x,pixel_y,178,47) || glyph_at(GLYPH_T,pixel_x,pixel_y,196,47)) begin
                    red = 8'hE8; green = 8'hFA; blue = 8'hFF;
                end
            end
            default: begin end
        endcase
    end
endmodule
