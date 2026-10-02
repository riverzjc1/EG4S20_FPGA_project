// M2-V2: combines the virtual SDRAM pixel with the existing M2 UI renderer.
// UI coordinates are half-resolution (320x240); a 2x nearest-neighbour map
// preserves the lightweight scanline renderer while the HDMI path stays 640x480.
module m2v_ui_compositor #(parameter integer PRACTICE=0) (
    input  wire [9:0]  pixel_x,
    input  wire [9:0]  pixel_y,
    input  wire [23:0] background_rgb,
    input  wire [2:0]  ui_state,
    input  wire        selected_song,
    input  wire [15:0] ui_time_ms,
    input  wire [7:0]  perfect_count,
    input  wire [7:0]  good_count,
    input  wire [7:0]  miss_count,
    input  wire [7:0]  combo,
    input  wire [3:0]  note_active,
    input  wire [1:0]  judge_type, judge_lane,
    input  wire [7:0]  judge_flash_ms,
    input  wire [31:0] spectrum,
    output reg  [23:0] pixel_rgb
);
    localparam [2:0] UI_INTRO  = 3'd0,
                     UI_TITLE  = 3'd1,
                     UI_SELECT = 3'd2,
                     UI_PLAY   = 3'd3,
                     UI_PAUSE  = 3'd4,
                     UI_RESULT = 3'd5;
    wire [7:0] ui_red;
    wire [7:0] ui_green;
    wire [7:0] ui_blue;
    reg ui_opaque;
    wire [7:0] game_red, game_green, game_blue;
    rhythm_renderer #(.PRACTICE(PRACTICE)) u_game_renderer (
        .pixel_x(pixel_x >> 1), .pixel_y(pixel_y >> 1), .game_time_ms(ui_time_ms),
        .combo(combo), .note_active(note_active), .judge_type(judge_type),
        .judge_lane(judge_lane), .judge_flash_ms(judge_flash_ms),
        .red(game_red), .green(game_green), .blue(game_blue)
    );
    reg [7:0] level;
    reg [23:0] bar_color;

    rhythm_m2_ui_renderer u_ui_renderer (
        .pixel_x(pixel_x >> 1), .pixel_y(pixel_y >> 1), .ui_state(ui_state),
        .selected_song(selected_song), .ui_time_ms(ui_time_ms),
        .perfect_count(perfect_count), .good_count(good_count), .miss_count(miss_count), .combo(combo),
        .red(ui_red), .green(ui_green), .blue(ui_blue)
    );

    // The mask deliberately covers only the graphical regions drawn by the
    // UI renderer; elsewhere the TF/BMP frame remains visible.
    always @(*) begin
        ui_opaque = 1'b0;
        case (ui_state)
            UI_INTRO:  ui_opaque = (pixel_x >= 80) && (pixel_x < 560) && (pixel_y >= 180) && (pixel_y < 300);
            UI_TITLE:  ui_opaque = (pixel_x >= 68) && (pixel_x < 572) && (pixel_y >= 88) && (pixel_y < 368);
            UI_SELECT: ui_opaque = ((pixel_x >= 40) && (pixel_x < 296) && (pixel_y >= 72) && (pixel_y < 408)) ||
                                   ((pixel_x >= 344) && (pixel_x < 600) && (pixel_y >= 72) && (pixel_y < 408));
            UI_PLAY:   ui_opaque = (pixel_y < 60) ||
                                   ((pixel_x >= 64) && (pixel_x < 608)) ||
                                   ((pixel_y >= 380) && (pixel_y < 388));
            UI_PAUSE:  ui_opaque = (pixel_y < 60) ||
                                   ((pixel_x >= 64) && (pixel_x < 608)) ||
                                   ((pixel_y >= 380) && (pixel_y < 388));
            UI_RESULT: ui_opaque = (pixel_x >= 96) && (pixel_x < 544) && (pixel_y >= 68) && (pixel_y < 420);
            default:   ui_opaque = 1'b0;
        endcase
        pixel_rgb = ui_opaque ? {ui_red, ui_green, ui_blue} : background_rgb;
        level=0;
        bar_color=0;
        if (ui_state==UI_PLAY || ui_state==UI_PAUSE) begin
            // Real M1 notes replace the old decorative moving notes.
            pixel_rgb=background_rgb;
            if (pixel_y<48 || (pixel_x>=112 && pixel_x<500 && pixel_y<432))
                pixel_rgb={game_red,game_green,game_blue};
            // Four compact bars below the judgement area; no frame RAM.
            if (pixel_x>=120 && pixel_x<200) begin level=spectrum[7:0]; bar_color=24'hff648a; end
            if (pixel_x>=216 && pixel_x<296) begin level=spectrum[15:8]; bar_color=24'hffb74d; end
            if (pixel_x>=312 && pixel_x<392) begin level=spectrum[23:16]; bar_color=24'h5ce1e6; end
            if (pixel_x>=408 && pixel_x<488) begin level=spectrum[31:24]; bar_color=24'haa8cff; end
            if (pixel_y>=440 && pixel_y<472 && (472-pixel_y)<=(level>>3))
                pixel_rgb=bar_color;
            if (ui_state==UI_PAUSE && pixel_x>=280 && pixel_x<360 && pixel_y>=180 && pixel_y<260)
                pixel_rgb=24'hffd055;
        end
    end
endmodule
