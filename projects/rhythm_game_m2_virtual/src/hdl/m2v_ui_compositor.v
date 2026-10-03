// Board UI: one TF/BMP background plus bounded dynamic overlays at 640x480.
// A2 note renderer and gameplay time/feedback are unchanged. No framebuffer,
// Unicode decoder, per-pixel decimal divide or new image loading path.
module m2v_ui_compositor #(parameter integer PRACTICE=0,
                          parameter integer BAKED_LABELS=0) (
    input wire pix_clk, pix_rst_n, snapshot_update,
    input wire [9:0] pixel_x, pixel_y,
    input wire [23:0] background_rgb,
    input wire [2:0] ui_state,
    input wire selected_song,
    input wire [15:0] ui_time_ms,
    input wire [7:0] perfect_count, good_count, miss_count, combo, max_combo,
    input wire [3:0] note_active,
    input wire [1:0] judge_type, judge_lane,
    input wire [7:0] judge_flash_ms,
    input wire [31:0] spectrum,
    output reg [23:0] pixel_rgb
);
    localparam [2:0] UI_INTRO=0, UI_TITLE=1, UI_SELECT=2,
                     UI_PLAY=3, UI_PAUSE=4, UI_RESULT=5;

    // Authoritative 640x480 layout. All bounds are [start,end), physical pixels.
    // Fixed glyph cells: 16x16 (2x), large numeric cells: 32x32 (4x).
    localparam integer SCREEN_W=640, SCREEN_H=480,
        CONTENT_X0=40, CONTENT_X1=600, CONTENT_Y0=48, CONTENT_Y1=424,
        HEADER_X=64, HEADER_Y=64,
        TITLE_X0=80, TITLE_X1=560, TITLE_Y0=112, TITLE_Y1=360,
        TITLE_NAME_X=208, TITLE_NAME_Y=160,
        TITLE_START_X0=176, TITLE_START_X1=464, TITLE_START_Y0=272, TITLE_START_Y1=320,
        TITLE_START_X=208, TITLE_START_Y=288,
        SONG_A_X0=56, SONG_A_X1=304, SONG_B_X0=336, SONG_B_X1=584,
        SONG_Y0=136, SONG_Y1=344, SONG_TEXT_Y=176,
        SONG_A_TEXT_X=112, SONG_B_TEXT_X=392, SONG_CURSOR_Y=256,
        MENU_HINT_X=64, MENU_HINT_Y=384,
        PLAY_X0=112, PLAY_X1=500, PLAY_Y0=48, PLAY_Y1=432,
        PLAY_HEADER_X=128, PLAY_HEADER_Y=16,
        HUD_X0=508, HUD_X1=632, HUD_Y0=48, HUD_Y1=416,
        COMBO_LABEL_X=528, COMBO_LABEL_Y=64, COMBO_NUMBER_X=528, COMBO_NUMBER_Y=88,
        FEEDBACK_X=512, FEEDBACK_Y=160,
        HUD_STATS_X=528, HUD_P_Y=240, HUD_G_Y=288, HUD_M_Y=336,
        PAUSE_X0=192, PAUSE_X1=432, PAUSE_Y0=176, PAUSE_Y1=256,
        PAUSE_TEXT_X=232, PAUSE_TEXT_Y=192, PAUSE_HINT_X=216, PAUSE_HINT_Y=224,
        RESULT_X0=80, RESULT_X1=560, RESULT_Y0=112, RESULT_Y1=416,
        RESULT_LABEL_X=128, RESULT_NUMBER_X=400,
        RESULT_P_Y=144, RESULT_G_Y=200, RESULT_M_Y=256, RESULT_MAX_Y=312,
        RESULT_HINT_X=192, RESULT_HINT_Y=376,
        SPECTRUM_X0=120, SPECTRUM_PITCH=96, SPECTRUM_WIDTH=80,
        SPECTRUM_Y0=440, SPECTRUM_Y1=472, BORDER=2;
    localparam [23:0] PANEL=24'h101a2d, MUTED=24'h7e91b5, WHITE=24'he8faff,
        CYAN=24'h6ef5ff, GOLD=24'hffd055, PINK=24'hff728b;

    wire [23:0] game_rgb;
    rhythm_renderer #(.PRACTICE(PRACTICE)) u_game_renderer (
        .pixel_x({1'b0,pixel_x[9:1]}), .pixel_y({1'b0,pixel_y[9:1]}),
        .game_time_ms(ui_time_ms), .combo(8'd0), .note_active(note_active),
        .judge_type(judge_type), .judge_lane(judge_lane), .judge_flash_ms(judge_flash_ms),
        .red(game_rgb[23:16]), .green(game_rgb[15:8]), .blue(game_rgb[7:0])
    );

    // Convert each counter once after a coherent snapshot (in vertical blank).
    // Digits are ready one pixel clock after snapshot_update, well before DE.
    // Pixel RGB stays combinational: no HDMI/background latency change.
    function [11:0] decimal_digits;
        input [7:0] value;
        integer i;
        reg [11:0] b;
        begin
            b=0;
            for(i=7;i>=0;i=i-1) begin
                if(b[3:0]>=5) b[3:0]=b[3:0]+4'd3;
                if(b[7:4]>=5) b[7:4]=b[7:4]+4'd3;
                if(b[11:8]>=5) b[11:8]=b[11:8]+4'd3;
                b={b[10:0],value[i]};
            end
            decimal_digits=b;
        end
    endfunction
    reg [11:0] perfect_bcd, good_bcd, miss_bcd, combo_bcd, max_bcd;
    always @(posedge pix_clk or negedge pix_rst_n) begin
        if(!pix_rst_n) begin
            perfect_bcd<=0; good_bcd<=0; miss_bcd<=0; combo_bcd<=0; max_bcd<=0;
        end else if(snapshot_update) begin
            perfect_bcd<=decimal_digits(perfect_count);
            good_bcd<=decimal_digits(good_count);
            miss_bcd<=decimal_digits(miss_count);
            combo_bcd<=decimal_digits(combo);
            max_bcd<=decimal_digits(max_combo);
        end
    end

    // Fixed ASCII subset only. Each glyph is 5x7 in an 8x8 cell; MSB is left.
    function [63:0] glyph_bits;
        input [7:0] letter;
        begin
            case(letter)
                8'd65: glyph_bits=64'h708888f888888800; // A
                8'd66: glyph_bits=64'hf08888f08888f000; // B
                8'd67: glyph_bits=64'h7880808080807800; // C
                8'd68: glyph_bits=64'hf08888888888f000; // D
                8'd69: glyph_bits=64'hf88080f08080f800; // E
                8'd70: glyph_bits=64'hf88080f080808000; // F
                8'd71: glyph_bits=64'h788080b888887000; // G
                8'd72: glyph_bits=64'h888888f888888800; // H
                8'd73: glyph_bits=64'hf82020202020f800; // I
                8'd75: glyph_bits=64'h8890a0c0a0908800; // K
                8'd76: glyph_bits=64'h808080808080f800; // L
                8'd77: glyph_bits=64'h88d8a8a888888800; // M
                8'd78: glyph_bits=64'h88c8a89888888800; // N
                8'd79: glyph_bits=64'h7088888888887000; // O
                8'd80: glyph_bits=64'hf08888f080808000; // P
                8'd82: glyph_bits=64'hf08888f0a0908800; // R
                8'd83: glyph_bits=64'h788080700808f000; // S
                8'd84: glyph_bits=64'hf820202020202000; // T
                8'd85: glyph_bits=64'h8888888888887000; // U
                8'd87: glyph_bits=64'h888888a8a8d88800; // W
                8'd88: glyph_bits=64'h8888502050888800; // X
                8'd89: glyph_bits=64'h8888502020202000; // Y
                8'd48: glyph_bits=64'h708898a8c8887000; // 0
                8'd49: glyph_bits=64'h2060202020207000; // 1
                8'd50: glyph_bits=64'h708808102040f800; // 2
                8'd51: glyph_bits=64'hf00808700808f000; // 3
                8'd52: glyph_bits=64'h10305090f8101000; // 4
                8'd53: glyph_bits=64'hf88080f00808f000; // 5
                8'd54: glyph_bits=64'h708080f088887000; // 6
                8'd55: glyph_bits=64'hf808102040404000; // 7
                8'd56: glyph_bits=64'h7088887088887000; // 8
                8'd57: glyph_bits=64'h7088887808087000; // 9
                8'd62: glyph_bits=64'h8040201020408000; // >
                default: glyph_bits=0;
            endcase
        end
    endfunction

    reg text_on, large_text;
    reg [127:0] text_line;
    reg [9:0] text_dx, text_dy;
    reg [23:0] text_color;
    reg [3:0] cell_index;
    reg [2:0] glyph_col, glyph_row;
    reg [7:0] letter;
    reg [63:0] bits;
    reg [5:0] bit_index;
    reg [7:0] level;
    reg [23:0] bar_color;

    // Only these fixed strings/three digits are supported, not a GUI API.
    task label;
        input [127:0] line;
        input integer ox, oy, cells;
        input big;
        input [23:0] color;
        begin
            if(pixel_x>=ox && pixel_x<ox+(cells*(big ? 32:16)) &&
               pixel_y>=oy && pixel_y<oy+(big ? 32:16)) begin
                text_on=1; text_line=line; large_text=big;
                text_dx=pixel_x-ox; text_dy=pixel_y-oy; text_color=color;
            end
        end
    endtask
    task number;
        input [11:0] bcd;
        input integer ox,oy;
        input big;
        input [23:0] color;
        reg [7:0] hundreds,tens,ones;
        begin
            hundreds=bcd[11:8]==0 ? 8'd32 : 8'd48+{4'd0,bcd[11:8]};
            tens=bcd[11:4]==0 ? 8'd32 : 8'd48+{4'd0,bcd[7:4]};
            ones=8'd48+{4'd0,bcd[3:0]};
            label({hundreds,tens,ones,104'd0},ox,oy,3,big,color);
        end
    endtask
    task panel;
        input integer x0,x1,y0,y1;
        input [23:0] color;
        input fill;
        begin
            if(pixel_x>=x0 && pixel_x<x1 && pixel_y>=y0 && pixel_y<y1) begin
                if(fill) pixel_rgb=PANEL;
                if(pixel_x<x0+BORDER || pixel_x>=x1-BORDER ||
                   pixel_y<y0+BORDER || pixel_y>=y1-BORDER) pixel_rgb=color;
            end
        end
    endtask

    always @(*) begin
        pixel_rgb=background_rgb;
        text_on=0; text_line=0; large_text=0; text_dx=0; text_dy=0; text_color=WHITE;
        cell_index=0; glyph_col=0; glyph_row=0; letter=0; bits=0; bit_index=0;
        level=0; bar_color=0;
        case(ui_state)
            UI_INTRO: begin
                panel(TITLE_X0,TITLE_X1,TITLE_Y0,TITLE_Y1,CYAN,!BAKED_LABELS);
                if(!BAKED_LABELS) label({"RHYTHM",80'd0},TITLE_NAME_X,TITLE_NAME_Y,6,1,WHITE);
            end
            UI_TITLE: begin
                panel(TITLE_X0,TITLE_X1,TITLE_Y0,TITLE_Y1,MUTED,!BAKED_LABELS);
                panel(TITLE_START_X0,TITLE_START_X1,TITLE_START_Y0,TITLE_START_Y1,CYAN,!BAKED_LABELS);
                if(!BAKED_LABELS) begin
                    label({"RHYTHM",80'd0},TITLE_NAME_X,TITLE_NAME_Y,6,1,WHITE);
                    label({"KEY2 START",48'd0},TITLE_START_X,TITLE_START_Y,10,0,CYAN);
                end
                label({">",120'd0},TITLE_START_X0+8,TITLE_START_Y,1,0,CYAN);
            end
            UI_SELECT: begin
                if(!BAKED_LABELS) begin
                    label({"SELECT",80'd0},HEADER_X,HEADER_Y,6,1,WHITE);
                    label({"SONG A",80'd0},SONG_A_TEXT_X,SONG_TEXT_Y,6,0,WHITE);
                    label({"SONG B",80'd0},SONG_B_TEXT_X,SONG_TEXT_Y,6,0,WHITE);
                    label({"KEY2 START",48'd0},MENU_HINT_X,MENU_HINT_Y,10,0,WHITE);
                    label({"KEY4 NEXT",56'd0},SONG_B_X0,MENU_HINT_Y,9,0,MUTED);
                end
                panel(SONG_A_X0,SONG_A_X1,SONG_Y0,SONG_Y1,selected_song ? MUTED:CYAN,!BAKED_LABELS);
                panel(SONG_B_X0,SONG_B_X1,SONG_Y0,SONG_Y1,selected_song ? CYAN:MUTED,!BAKED_LABELS);
                label({">",120'd0},selected_song ? SONG_B_TEXT_X:SONG_A_TEXT_X,SONG_CURSOR_Y,1,1,CYAN);
            end
            UI_PLAY,UI_PAUSE: begin
                // Same A2 coordinates, note windows, judge line and lane flashes.
                if((pixel_y<PLAY_Y0 && !BAKED_LABELS) ||
                   (pixel_x>=PLAY_X0 && pixel_x<PLAY_X1 && pixel_y>=PLAY_Y0 && pixel_y<PLAY_Y1))
                    pixel_rgb=game_rgb;
                panel(HUD_X0,HUD_X1,HUD_Y0,HUD_Y1,MUTED,1);
                if(!BAKED_LABELS) label({"FOUR KEY",64'd0},PLAY_HEADER_X,PLAY_HEADER_Y,8,0,WHITE);
                label({"COMBO",88'd0},COMBO_LABEL_X,COMBO_LABEL_Y,5,0,CYAN);
                number(combo_bcd,COMBO_NUMBER_X,COMBO_NUMBER_Y,1,WHITE);
                if(judge_flash_ms!=0) begin
                    case(judge_type)
                        1: label({"PERFECT",72'd0},FEEDBACK_X,FEEDBACK_Y,7,0,CYAN);
                        2: label({"GOOD",96'd0},FEEDBACK_X,FEEDBACK_Y,4,0,GOLD);
                        3: label({"MISS",96'd0},FEEDBACK_X,FEEDBACK_Y,4,0,PINK);
                        default: begin end
                    endcase
                end
                label({"P",120'd0},HUD_STATS_X,HUD_P_Y,1,0,CYAN);
                number(perfect_bcd,HUD_STATS_X+32,HUD_P_Y,0,WHITE);
                label({"G",120'd0},HUD_STATS_X,HUD_G_Y,1,0,GOLD);
                number(good_bcd,HUD_STATS_X+32,HUD_G_Y,0,WHITE);
                label({"M",120'd0},HUD_STATS_X,HUD_M_Y,1,0,PINK);
                number(miss_bcd,HUD_STATS_X+32,HUD_M_Y,0,WHITE);
                if(pixel_x>=SPECTRUM_X0 && pixel_x<SPECTRUM_X0+SPECTRUM_WIDTH) begin level=spectrum[7:0];bar_color=24'hff648a;end
                if(pixel_x>=SPECTRUM_X0+SPECTRUM_PITCH && pixel_x<SPECTRUM_X0+SPECTRUM_PITCH+SPECTRUM_WIDTH) begin level=spectrum[15:8];bar_color=24'hffb74d;end
                if(pixel_x>=SPECTRUM_X0+2*SPECTRUM_PITCH && pixel_x<SPECTRUM_X0+2*SPECTRUM_PITCH+SPECTRUM_WIDTH) begin level=spectrum[23:16];bar_color=24'h5ce1e6;end
                if(pixel_x>=SPECTRUM_X0+3*SPECTRUM_PITCH && pixel_x<SPECTRUM_X0+3*SPECTRUM_PITCH+SPECTRUM_WIDTH) begin level=spectrum[31:24];bar_color=24'haa8cff;end
                if(pixel_y>=SPECTRUM_Y0 && pixel_y<SPECTRUM_Y1 && (SPECTRUM_Y1-pixel_y)<=(level>>3)) pixel_rgb=bar_color;
                if(ui_state==UI_PAUSE) begin
                    panel(PAUSE_X0,PAUSE_X1,PAUSE_Y0,PAUSE_Y1,GOLD,1);
                    label({"PAUSE",88'd0},PAUSE_TEXT_X,PAUSE_TEXT_Y,5,1,GOLD);
                    label({"SW2 RESUME",48'd0},PAUSE_HINT_X,PAUSE_HINT_Y,10,0,WHITE);
                end
            end
            UI_RESULT: begin
                panel(RESULT_X0,RESULT_X1,RESULT_Y0,RESULT_Y1,MUTED,!BAKED_LABELS);
                if(!BAKED_LABELS) begin
                    label({"RESULT",80'd0},HEADER_X,HEADER_Y,6,1,WHITE);
                    label({"PERFECT",72'd0},RESULT_LABEL_X,RESULT_P_Y,7,0,CYAN);
                    label({"GOOD",96'd0},RESULT_LABEL_X,RESULT_G_Y,4,0,GOLD);
                    label({"MISS",96'd0},RESULT_LABEL_X,RESULT_M_Y,4,0,PINK);
                    label({"MAX COMBO",56'd0},RESULT_LABEL_X,RESULT_MAX_Y,9,0,CYAN);
                    label({"KEY2 RESTART",32'd0},RESULT_HINT_X,RESULT_HINT_Y,12,0,WHITE);
                end
                number(perfect_bcd,RESULT_NUMBER_X,RESULT_P_Y,1,CYAN);
                number(good_bcd,RESULT_NUMBER_X,RESULT_G_Y,1,GOLD);
                number(miss_bcd,RESULT_NUMBER_X,RESULT_M_Y,1,PINK);
                number(max_bcd,RESULT_NUMBER_X,RESULT_MAX_Y,1,WHITE);
            end
            default: begin end
        endcase
        // A single fixed glyph decoder is shared by every label and digit.
        if(text_on) begin
            cell_index=large_text ? text_dx[8:5]:text_dx[7:4];
            glyph_col=large_text ? text_dx[4:2]:text_dx[3:1];
            glyph_row=large_text ? text_dy[4:2]:text_dy[3:1];
            letter=text_line[127-(cell_index*8) -: 8];
            bits=glyph_bits(letter);
            bit_index={~glyph_row,~glyph_col};
            if(bits[bit_index]) pixel_rgb=text_color;
        end
    end
endmodule
