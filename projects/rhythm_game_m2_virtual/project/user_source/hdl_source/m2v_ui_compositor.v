// Board UI: one TF/BMP background plus bounded dynamic overlays at 640x480.
// A2 note renderer and gameplay time/feedback are unchanged. No framebuffer,
// Unicode decoder, per-pixel decimal divide or new image loading path.
module m2v_ui_compositor #(parameter integer PRACTICE=0,COUNT_BITS=8,SONG2_FORMAL=0,M51_VISUAL=0,SCENE_VISUAL=0,
                          parameter integer BAKED_LABELS=0,CUSTOM_ENABLE=0,LIBRARY_ENABLE=0,
                          parameter integer FORMAL_SONG=0,SONG2_ENABLE=0,
                          parameter integer MUSIC_VISUAL=0,THEMED_UI=0,WATCH_ENABLE=0,JUDGE_BOTTOM=0,
                          parameter [23:0] CORE_COLOR=24'h26b8cc,
                          parameter [23:0] SPECTRUM_COLOR=24'h6ef5ff) (
    input wire pix_clk, pix_rst_n, snapshot_update,
    input wire [9:0] pixel_x, pixel_y,
    input wire [23:0] background_rgb,
    input wire [120:0] cues,
    input wire [2:0] ui_state,
    input wire selected_song,
    input wire [4:0] library_song,input wire [31:0] library_available,
    input wire [15:0] ui_time_ms,
    input wire [COUNT_BITS-1:0] perfect_count, good_count, miss_count, combo, max_combo,
    input wire [3:0] note_active,
    input wire [1:0] judge_type, judge_lane,
    input wire [7:0] judge_flash_ms,
    input wire [31:0] spectrum,
    output reg [23:0] pixel_rgb
);
    localparam [2:0] UI_INTRO=0, UI_TITLE=1, UI_SELECT=2,
                     UI_PLAY=3, UI_PAUSE=4, UI_RESULT=5,UI_WATCH=6,UI_WATCH_PAUSE=7;

    // Authoritative 640x480 layout. All bounds are [start,end), physical pixels.
    // Legacy glyphs: 16x16 / 32x32. Formal sprites: 16x24 / 24x32, bold.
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

    wire watching=(ui_state==UI_WATCH || ui_state==UI_WATCH_PAUSE);
    wire [23:0] theme_accent=selected_song ? 24'hffd978:24'h8bfce3;
    wire cursor_right=LIBRARY_ENABLE ? 1'b0:selected_song;
    wire [4:0] page_left=library_song;
    function [4:0] next_present;
        input [4:0] current;reg [4:0] candidate,wrapped;reg found;integer n;
        begin candidate=current;wrapped=current;found=0;
            for(n=20;n>=0;n=n-1)begin
                if(library_available[n])begin
                    wrapped=n;
                    if(n>current)begin candidate=n;found=1;end
                end
            end
            next_present=found ? candidate:wrapped;
        end
    endfunction
    // Directory navigation runs once per coherent snapshot, outside the pixel path.
    reg [4:0] page_right;
    always @(posedge pix_clk or negedge pix_rst_n)
        if(!pix_rst_n)page_right<=0;
        else if(snapshot_update)page_right<=next_present(library_song);
    function [127:0] song_label;
        input [4:0] song;
        begin case(song)
            0:song_label={"SONG 01",72'd0};
            1:song_label={"SONG 02",72'd0};
            2:song_label={"SONG 03",72'd0};
            3:song_label={"SONG 04",72'd0};
            4:song_label={"SONG 05",72'd0};
            5:song_label={"SONG 06",72'd0};
            6:song_label={"SONG 07",72'd0};
            7:song_label={"SONG 08",72'd0};
            8:song_label={"SONG 09",72'd0};
            9:song_label={"SONG 10",72'd0};
            10:song_label={"SONG 11",72'd0};
            11:song_label={"SONG 12",72'd0};
            12:song_label={"SONG 13",72'd0};
            13:song_label={"SONG 14",72'd0};
            14:song_label={"SONG 15",72'd0};
            15:song_label={"SONG 16",72'd0};
            16:song_label={"SONG 17",72'd0};
            17:song_label={"SONG 18",72'd0};
            18:song_label={"SONG 19",72'd0};
            19:song_label={"SONG 20",72'd0};
            default:song_label={"CUSTOM",80'd0};
        endcase end
    endfunction
    wire music_visible;
    wire [23:0] music_rgb;
    generate if(FORMAL_SONG && MUSIC_VISUAL)begin : music
        m2v_music_visual #(.SCENE_VISUAL(SCENE_VISUAL),.M51_VISUAL(M51_VISUAL),.THEMED_UI(THEMED_UI),.CORE_COLOR(CORE_COLOR),.SPECTRUM_COLOR(SPECTRUM_COLOR)) layer(
            .pix_clk(pix_clk),.rst_n(pix_rst_n),.snapshot_update(snapshot_update),
            .pixel_x(pixel_x),.pixel_y(pixel_y),.levels(spectrum),.ui_state(ui_state),.selected_song(selected_song),
            .visible(music_visible),.rgb(music_rgb));
    end else begin
        assign music_visible=0;assign music_rgb=0;
    end endgenerate

    // Convert each counter once after a coherent snapshot (in vertical blank).
    // Digits are ready one pixel clock after snapshot_update, well before DE.
    // Pixel RGB stays combinational: no HDMI/background latency change.
    function [15:0] decimal_digits;
        input [COUNT_BITS-1:0] value;
        integer i;
        reg [15:0] b;
        begin
            b=0;
            for(i=COUNT_BITS-1;i>=0;i=i-1) begin
                if(b[3:0]>=5) b[3:0]=b[3:0]+4'd3;
                if(b[7:4]>=5) b[7:4]=b[7:4]+4'd3;
                if(b[11:8]>=5) b[11:8]=b[11:8]+4'd3;
                if(b[15:12]>=5) b[15:12]=b[15:12]+4'd3;
                b={b[14:0],value[i]};
            end
            decimal_digits=b;
        end
    endfunction
    reg [15:0] perfect_bcd, good_bcd, miss_bcd, combo_bcd, max_bcd;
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

    // Fixed ASCII subset only. Each glyph is 5x7 in an 8x8 font_cell; MSB is left.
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
                8'd48: glyph_bits=FORMAL_SONG ? 64'h7088888888887000:64'h708898a8c8887000; // clear open 0 / legacy slashed 0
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

    localparam integer AUTO_X=452,AUTO_Y=24,AUTO_X1=608,
        COMBO_X0=40,COMBO_X1=240,COMBO_Y0=16,COMBO_Y1=104,COMBO_TEXT_X=52,COMBO_TEXT_Y=24,COMBO_DIGIT_X=160,COMBO_DIGIT_Y=64,
        // Compile-time layout option; package generator records matching safe zones.
        // Both sprite sizes share center (336,40); no filled judgement panel.
        POP_P_X=JUDGE_BOTTOM ? 236:252,POP_GM_X=JUDGE_BOTTOM ? 272:288,POP_Y=JUDGE_BOTTOM ? 358:24,
        POP_NORMAL_P_X=JUDGE_BOTTOM ? 264:280,POP_NORMAL_GM_X=JUDGE_BOTTOM ? 288:304,POP_NORMAL_Y=JUDGE_BOTTOM ? 362:28,POP_BIG_THRESHOLD=100,BOTTOM_Y=352,IMPACT_P_Y=JUDGE_BOTTOM ? 396:360,IMPACT_G_Y=JUDGE_BOTTOM ? 400:372,KEY_DIGIT_Y=JUDGE_BOTTOM ? 438:416;
    localparam integer KEY_Y0=JUDGE_BOTTOM ? 404:384,KEY_Y1=JUDGE_BOTTOM ? 476:472,KEY_HALF=JUDGE_BOTTOM ? 27:33,
        KEY_CENTER0=128,KEY_PITCH=128,CUE_Y0=JUDGE_BOTTOM ? 414:394,CUE_Y1=JUDGE_BOTTOM ? 426:406,CHARGE_Y0=JUDGE_BOTTOM ? 432:412,CHARGE_Y1=JUDGE_BOTTOM ? 472:468;
    wire [31:0] cue_lanes=cues[31:0];
    wire [7:0] lane_types=cues[39:32];
    wire [31:0] lane_timers=cues[71:40],press_timers=cues[103:72];
    wire pop_big=judge_flash_ms>POP_BIG_THRESHOLD;
    wire mode_auto=cues[120];
    wire [7:0] mode_timer=cues[119:112];
    wire [7:0] combo_milestone=cues[111:104];
    reg [23:0] lane_color,flash_color;
    reg [7:0] mask,timer,press;
    reg [1:0] lane_type;
    integer lane,center,font_cell;
    reg [5:0] cue_offset,charge_width;
    reg [23:0] charge_color;
    reg [4:0] font_local;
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
            if(pixel_x>=ox && pixel_x<ox+(cells*(FORMAL_SONG ? (big ? 24:16):(big ? 32:16))) &&
               pixel_y>=oy && pixel_y<oy+(FORMAL_SONG ? (big ? 32:24):(big ? 32:16))) begin
                text_on=1; text_line=line; large_text=big;
                text_dx=pixel_x-ox; text_dy=pixel_y-oy; text_color=color;
            end
        end
    endtask
    task number;
        input [15:0] bcd;
        input integer ox,oy;
        input big;
        input [23:0] color;
        reg [7:0] hundreds,tens,ones;
        begin
            hundreds=bcd[15:8]==0 ? 8'd32 : 8'd48+{4'd0,bcd[11:8]};
            tens=bcd[15:4]==0 ? 8'd32 : 8'd48+{4'd0,bcd[7:4]};
            ones=8'd48+{4'd0,bcd[3:0]};
            if(bcd[15:12]!=0)label({(8'd48+{4'd0,bcd[15:12]}),hundreds,tens,ones,96'd0},ox-(FORMAL_SONG && big ? 24:16),oy,4,big,color);
            else label({hundreds,tens,ones,104'd0},ox,oy,3,big,color);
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
        pixel_rgb=music_visible ? music_rgb:background_rgb;
        text_on=0; text_line=0; large_text=0; text_dx=0; text_dy=0; text_color=WHITE;
        cell_index=0; glyph_col=0; glyph_row=0; letter=0; bits=0; bit_index=0;
        level=0; bar_color=0;lane_color=0;flash_color=0;mask=0;timer=0;press=0;lane_type=0;center=0;font_local=0;cue_offset=0;charge_width=0;charge_color=0;
        case(ui_state)
            UI_INTRO: begin
                if(!M51_VISUAL)panel(TITLE_X0,TITLE_X1,TITLE_Y0,TITLE_Y1,CYAN,!BAKED_LABELS && !M51_VISUAL);
                if(!BAKED_LABELS && !M51_VISUAL) label({"RHYTHM",80'd0},TITLE_NAME_X,TITLE_NAME_Y,6,1,WHITE);
            end
            UI_TITLE: begin
                if(!M51_VISUAL)panel(TITLE_X0,TITLE_X1,TITLE_Y0,TITLE_Y1,MUTED,!BAKED_LABELS && !M51_VISUAL);
                if(!M51_VISUAL)panel(TITLE_START_X0,TITLE_START_X1,TITLE_START_Y0,TITLE_START_Y1,CYAN,!BAKED_LABELS && !M51_VISUAL);
                if(!BAKED_LABELS) begin
                    label({"RHYTHM",80'd0},M51_VISUAL ? 248:TITLE_NAME_X,M51_VISUAL ? 64:TITLE_NAME_Y,6,1,WHITE);
                    label({"KEY2 START",48'd0},M51_VISUAL ? 240:TITLE_START_X,M51_VISUAL ? 416:TITLE_START_Y,10,0,CYAN);
                end
                if(!M51_VISUAL)label({">",120'd0},TITLE_START_X0+8,TITLE_START_Y,1,0,CYAN);
            end
            UI_SELECT: begin
                if(CUSTOM_ENABLE && !LIBRARY_ENABLE)begin
                    case(note_active[3:1])
                        1:label({"UART RX",72'd0},64,104,7,0,GOLD);
                        2:label({"UART READY",48'd0},64,104,10,0,GOLD);
                        3:label({"UART OK",72'd0},64,104,7,0,CYAN);
                        4:label({"UART FAIL",56'd0},64,104,9,0,PINK);
                        5:label({"UART ABORT",48'd0},64,104,10,0,MUTED);
                        default:label({"UART WAIT",56'd0},64,104,9,0,MUTED);
                    endcase
                    label({"KEY1 CUSTOM",40'd0},352,104,11,0,MUTED);
                    if(note_active[0])begin
                        label({"CUSTOM",80'd0},selected_song ? SONG_B_TEXT_X:SONG_A_TEXT_X,240,6,0,CYAN);
                        number(max_bcd,selected_song ? SONG_B_TEXT_X:SONG_A_TEXT_X,288,0,WHITE);
                    end
                end
                if(LIBRARY_ENABLE)begin
                    label({"KEY1 PREV",56'd0},64,104,9,0,MUTED);
                    label({"KEY4 NEXT",56'd0},352,104,9,0,MUTED);
                    case(note_active[3:1])
                        1,2:label({"TF LOAD",72'd0},cursor_right ? SONG_B_TEXT_X:SONG_A_TEXT_X,240,7,0,GOLD);
                        4:label({"TF FAIL",72'd0},cursor_right ? SONG_B_TEXT_X:SONG_A_TEXT_X,240,7,0,PINK);
                        default:if(note_active[0])number(max_bcd,cursor_right ? SONG_B_TEXT_X:SONG_A_TEXT_X,288,0,WHITE);
                    endcase
                    label({"<",120'd0},40,248,1,0,CYAN);
                    label({">",120'd0},584,248,1,0,CYAN);
                end
                if(!BAKED_LABELS) begin
                    label({"SELECT",80'd0},HEADER_X,HEADER_Y,6,1,WHITE);
                    if(LIBRARY_ENABLE)begin
                        label(song_label(page_left),SONG_A_TEXT_X,SONG_TEXT_Y,7,0,library_available[page_left] ? WHITE:MUTED);
                        label(song_label(page_right),SONG_B_TEXT_X,SONG_TEXT_Y,7,0,library_available[page_right] ? WHITE:MUTED);
                    end else if(SONG2_ENABLE)begin
                        label({"SONG 01",72'd0},SONG_A_TEXT_X,SONG_TEXT_Y,7,0,WHITE);
                        label({"SONG 02",72'd0},SONG_B_TEXT_X,SONG_TEXT_Y,7,0,WHITE);
                        label({"4 KEYS",80'd0},SONG_A_TEXT_X,SONG_TEXT_Y+32,6,0,MUTED);
                        label(SONG2_FORMAL ? {"4 KEYS",80'd0}:{"2 KEYS",80'd0},SONG_B_TEXT_X,SONG_TEXT_Y+32,6,0,MUTED);
                    end else begin
                        label({"SONG A",80'd0},SONG_A_TEXT_X,SONG_TEXT_Y,6,0,WHITE);
                        label({"SONG B",80'd0},SONG_B_TEXT_X,SONG_TEXT_Y,6,0,WHITE);
                    end
                    label({"KEY2 START",48'd0},MENU_HINT_X,MENU_HINT_Y,10,0,WHITE);
                    label({"KEY4 NEXT",56'd0},SONG_B_X0,MENU_HINT_Y,9,0,MUTED);
                    if(WATCH_ENABLE)label({"KEY3 LISTEN",40'd0},192,424,11,0,WHITE);
                end
                panel(SONG_A_X0,SONG_A_X1,SONG_Y0,SONG_Y1,cursor_right ? MUTED:CYAN,!BAKED_LABELS && !M51_VISUAL);
                panel(SONG_B_X0,SONG_B_X1,SONG_Y0,SONG_Y1,cursor_right ? CYAN:MUTED,!BAKED_LABELS && !M51_VISUAL);
                label({">",120'd0},cursor_right ? SONG_B_TEXT_X:SONG_A_TEXT_X,SONG_CURSOR_Y,1,1,CYAN);
            end
            UI_PLAY,UI_PAUSE: begin
                if(FORMAL_SONG)begin
                    // Upper/central space stays open. Key rectangles are 66x88:
                    // horizontal monitor x3 / vertical x2.25 makes them squares.
                    if(!THEMED_UI)panel(COMBO_X0,COMBO_X1,COMBO_Y0,COMBO_Y1,MUTED,1);
                    if(THEMED_UI && pixel_x>=COMBO_X0 && pixel_x<COMBO_X1 && pixel_y>=COMBO_Y1-2 && pixel_y<COMBO_Y1)pixel_rgb=theme_accent;
                    if(THEMED_UI && pixel_x>=COMBO_X0 && pixel_x<COMBO_X0+4 && pixel_y>=COMBO_Y0 && pixel_y<COMBO_Y1)pixel_rgb=theme_accent;
                    label({"COMBO",88'd0},COMBO_TEXT_X,COMBO_TEXT_Y,5,1,THEMED_UI ? theme_accent:CYAN);
                    number(combo_bcd,COMBO_DIGIT_X,COMBO_DIGIT_Y,1,combo_milestone!=0 ? GOLD:WHITE);
                    if(judge_flash_ms!=0)begin
                        // Bare bold sprites: top background remains visible.
                        case(judge_type)
                            1:label({"PERFECT",72'd0},pop_big ? POP_P_X:POP_NORMAL_P_X,pop_big ? POP_Y:POP_NORMAL_Y,7,pop_big,CYAN);
                            2:label({"GOOD",96'd0},pop_big ? POP_GM_X:POP_NORMAL_GM_X,pop_big ? POP_Y:POP_NORMAL_Y,4,pop_big,GOLD);
                            3:label({"MISS",96'd0},pop_big ? POP_GM_X:POP_NORMAL_GM_X,pop_big ? POP_Y:POP_NORMAL_Y,4,pop_big,PINK);
                            default:begin end
                        endcase
                    end
                    if(mode_auto || mode_timer!=0)begin
                        panel(AUTO_X-8,AUTO_X1,AUTO_Y-4,AUTO_Y+32,mode_timer!=0 ? GOLD:CYAN,!THEMED_UI);
                        if(mode_auto)label({"AUTO",96'd0},AUTO_X,AUTO_Y,4,1,CYAN);
                        else label({"MANUAL",80'd0},AUTO_X,AUTO_Y,6,1,GOLD);
                    end
                    if(!THEMED_UI && pixel_y>=BOTTOM_Y && pixel_y<SCREEN_H)pixel_rgb=THEMED_UI && selected_song ? 24'h0e1c32:24'h0b1422;
                    if(THEMED_UI && pixel_y>=BOTTOM_Y && pixel_y<BOTTOM_Y+2)pixel_rgb=theme_accent;
                    for(lane=0;lane<4;lane=lane+1)begin
                      if(!(SONG2_ENABLE && selected_song && !SONG2_FORMAL && (lane==1 || lane==2)))begin
                        center=KEY_CENTER0+lane*KEY_PITCH;
                        mask=cue_lanes[lane*8+:8];timer=lane_timers[lane*8+:8];press=press_timers[lane*8+:8];
                        lane_type=lane_types[lane*2+:2];
                        case(lane)
                            0:lane_color=24'hff648a;1:lane_color=24'hffb74d;
                            2:lane_color=24'h5ce1e6;default:lane_color=24'haa8cff;
                        endcase
                        // 16 positions: 54 -> 9px, then exact-time closure.
                        case(mask[3:0])
                            4'd0:begin cue_offset=6'd9;charge_width=6'd31;end
                            4'd1:begin cue_offset=6'd12;charge_width=6'd29;end
                            4'd2:begin cue_offset=6'd15;charge_width=6'd27;end
                            4'd3:begin cue_offset=6'd18;charge_width=6'd25;end
                            4'd4:begin cue_offset=6'd21;charge_width=6'd23;end
                            4'd5:begin cue_offset=6'd24;charge_width=6'd21;end
                            4'd6:begin cue_offset=6'd27;charge_width=6'd19;end
                            4'd7:begin cue_offset=6'd30;charge_width=6'd17;end
                            4'd8:begin cue_offset=6'd33;charge_width=6'd15;end
                            4'd9:begin cue_offset=6'd36;charge_width=6'd13;end
                            4'd10:begin cue_offset=6'd39;charge_width=6'd11;end
                            4'd11:begin cue_offset=6'd42;charge_width=6'd9;end
                            4'd12:begin cue_offset=6'd45;charge_width=6'd7;end
                            4'd13:begin cue_offset=6'd48;charge_width=6'd5;end
                            4'd14:begin cue_offset=6'd51;charge_width=6'd3;end
                            4'd15:begin cue_offset=6'd54;charge_width=6'd1;end
                        endcase
                        case(lane)
                            0:charge_color=24'h652c45;1:charge_color=24'h65502c;
                            2:charge_color=24'h24565f;default:charge_color=24'h46375f;
                        endcase
                        flash_color=lane_type==1 ? WHITE:lane_type==2 ? GOLD:PINK;
                        panel(center-KEY_HALF,center+KEY_HALF,KEY_Y0,KEY_Y1,lane_color,1);
                        if(pixel_x>=center-KEY_HALF+2 && pixel_x<center+KEY_HALF-2 &&
                           pixel_y>=KEY_Y0+2 && pixel_y<KEY_Y1-2)begin
                            // Charge grows from both edges inward; no vertical note travel.
                            if(mask[4] && pixel_y>=CHARGE_Y0 && pixel_y<CHARGE_Y1 &&
                               (pixel_x<center-KEY_HALF+2+(JUDGE_BOTTOM && charge_width>25 ? 25:charge_width) || pixel_x>=center+KEY_HALF-2-(JUDGE_BOTTOM && charge_width>25 ? 25:charge_width)))pixel_rgb=charge_color;
                            if(press!=0)pixel_rgb=lane_color;
                            if(timer!=0)pixel_rgb=lane_type==1 ? WHITE:lane_type==2 ? 24'h89702b:24'h842f49;
                        end
                        if(timer>80 && lane_type==1)panel(center-KEY_HALF-4,center+KEY_HALF+4,KEY_Y0-4,KEY_Y1+4,CYAN,0);
                        if(timer>120 && (lane_type==1 || lane_type==2) &&
                           pixel_x>=center-10 && pixel_x<center+10 && pixel_y<KEY_Y0 &&
                           pixel_y>=(lane_type==1 ? IMPACT_P_Y:IMPACT_G_Y))pixel_rgb=flash_color;
                        // Stationary center target plus two inward brackets, local to this key.
                        if(pixel_x>=center-1 && pixel_x<center+1 && pixel_y>=CUE_Y0 && pixel_y<CUE_Y1)pixel_rgb=MUTED;
                        if(mask[4] && pixel_y>=CUE_Y0 && pixel_y<CUE_Y1)begin
                            if(mask[5])begin
                                if(pixel_x>=center-5 && pixel_x<center+5)pixel_rgb=WHITE;
                            end else begin
                                if((pixel_x>=center-cue_offset && pixel_x<center-cue_offset+3) ||
                                   (pixel_x>=center+cue_offset-3 && pixel_x<center+cue_offset) ||
                                   ((pixel_y>=CUE_Y0+4 && pixel_y<CUE_Y1-4) &&
                                    ((pixel_x>=center-cue_offset+3 && pixel_x<center-cue_offset+7) ||
                                     (pixel_x>=center+cue_offset-7 && pixel_x<center+cue_offset-3))))pixel_rgb=lane_color;
                            end
                        end
                        case(lane)
                            0:label({"1",120'd0},center-12,KEY_DIGIT_Y,1,1,(timer!=0 || press!=0) ? PANEL:WHITE);
                            1:label({"2",120'd0},center-12,KEY_DIGIT_Y,1,1,(timer!=0 || press!=0) ? PANEL:WHITE);
                            2:label({"3",120'd0},center-12,KEY_DIGIT_Y,1,1,(timer!=0 || press!=0) ? PANEL:WHITE);
                            3:label({"4",120'd0},center-12,KEY_DIGIT_Y,1,1,(timer!=0 || press!=0) ? PANEL:WHITE);
                        endcase
                    end
                    end
                    if(judge_flash_ms>150 && (judge_type==1 || judge_type==3) &&
                       (pixel_x<2 || pixel_x>=638 || pixel_y<2 || pixel_y>=478))
                        pixel_rgb=judge_type==1 ? CYAN:PINK;
                end else begin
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
                end
                if(ui_state==UI_PAUSE) begin
                    panel(PAUSE_X0,PAUSE_X1,PAUSE_Y0,PAUSE_Y1,GOLD,1);
                    label({"PAUSE",88'd0},PAUSE_TEXT_X,PAUSE_TEXT_Y,5,1,GOLD);
                    label({"SW2 RESUME",48'd0},PAUSE_HINT_X,PAUSE_HINT_Y,10,0,WHITE);
                end
            end
            UI_WATCH,UI_WATCH_PAUSE: begin
                label({"LISTEN",80'd0},40,24,6,0,theme_accent);
                label(LIBRARY_ENABLE ? song_label(library_song):(selected_song ? {"SONG 02",72'd0}:{"SONG 01",72'd0}),40,52,7,0,WHITE);
                if(!M51_VISUAL)label({"SW2 PAUSE",56'd0},48,432,9,0,WHITE);
                // A fixed fine sphere occupies the upper right; no game HUD.
                if(ui_state==UI_WATCH_PAUSE)label({"PAUSE",88'd0},248,424,5,1,GOLD);
            end
            UI_RESULT: begin
              if(WATCH_ENABLE && note_active[0])begin
                if(!M51_VISUAL)panel(RESULT_X0,RESULT_X1,RESULT_Y0,RESULT_Y1,theme_accent,1);
                label({"FINISHED",64'd0},224,168,8,1,theme_accent);
                label({"KEY2 REPLAY",40'd0},224,256,11,0,WHITE);
              end else begin
                panel(RESULT_X0,RESULT_X1,RESULT_Y0,RESULT_Y1,MUTED,!BAKED_LABELS && !M51_VISUAL);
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
            end
            default: begin end
        endcase
        // A single fixed glyph decoder is shared by every label and digit.
        if(text_on) begin
            if(FORMAL_SONG)begin
                // Constant bounds replace divide/modulo in the pixel path.
                if(large_text)begin
                    for(font_cell=0;font_cell<8;font_cell=font_cell+1)
                        if(text_dx>=font_cell*24 && text_dx<font_cell*24+24)begin
                            cell_index=font_cell;font_local=text_dx-font_cell*24;
                        end
                    if(font_local<3)glyph_col=0;else if(font_local<6)glyph_col=1;
                    else if(font_local<9)glyph_col=2;else if(font_local<12)glyph_col=3;
                    else if(font_local<15)glyph_col=4;else if(font_local<18)glyph_col=5;
                    else if(font_local<21)glyph_col=6;else glyph_col=7;
                    glyph_row=text_dy[4:2];
                end else begin
                    cell_index=text_dx[7:4];glyph_col=text_dx[3:1];
                    if(text_dy<3)glyph_row=0;else if(text_dy<6)glyph_row=1;
                    else if(text_dy<9)glyph_row=2;else if(text_dy<12)glyph_row=3;
                    else if(text_dy<15)glyph_row=4;else if(text_dy<18)glyph_row=5;
                    else if(text_dy<21)glyph_row=6;else glyph_row=7;
                end
            end else begin
                cell_index=large_text ? text_dx[8:5]:text_dx[7:4];
                glyph_col=large_text ? text_dx[4:2]:text_dx[3:1];
            end
            if(!FORMAL_SONG)glyph_row=large_text ? text_dy[4:2]:text_dy[3:1];
            letter=text_line[127-(cell_index*8) -: 8];
            bits=glyph_bits(letter);
            // Fixed bold sprites: add one column to the right, no blending.
            if(FORMAL_SONG)bits=bits | ((bits>>1) & 64'h7f7f7f7f7f7f7f7f);
            bit_index={~glyph_row,~glyph_col};
            if(bits[bit_index]) pixel_rgb=text_color;
        end
    end
endmodule
