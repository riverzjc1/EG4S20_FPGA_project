// Functional integration top. TF/SDRAM and HDMI PHY adapters are deliberately
// outside this module; its framebuffer pixel input/output and PCM stream are
// the hand-off points for the later official-board top.
module m2v_virtual_top #(
    parameter integer GAME_CLK_HZ = 50_000_000,
    parameter integer INTRO_MS = 500
) (
    input wire game_clk, input wire game_rst_n, input wire pix_clk, input wire pix_rst_n,
    input wire cmd_start, input wire cmd_next, input wire cmd_pause, input wire [3:0] key_rise,
    input wire manual_next, input wire auto_enable, input wire auto_tick, input wire pix_frame_start,
    input wire [9:0] pixel_x, input wire [9:0] pixel_y,
    output wire [23:0] pixel_rgb, output wire display_buffer,
    output wire pcm_valid, output wire signed [23:0] pcm_left, output wire signed [23:0] pcm_right,
    output wire [2:0] game_ui_state, output wire [15:0] game_time_ms
);
    localparam [2:0] UI_SELECT = 3'd2, UI_PLAY = 3'd3;
    reg session_started;
    wire game_enable = (game_ui_state == UI_PLAY);
    wire core_rst_n = game_rst_n & session_started;
    wire [3:0] note_active, pix_note_active;
    wire [1:0] judge_type, judge_lane, pix_judge_type, pix_judge_lane;
    wire [7:0] judge_flash_ms, pix_judge_flash_ms;
    wire [31:0] pix_spectrum;
    wire [7:0] perfect_count, good_count, miss_count, combo, max_combo;
    wire game_finished = session_started && (game_time_ms >= 16'd2600);
    wire [2:0] pix_ui_state;
    wire pix_selected_song;
    wire [15:0] pix_time_ms;
    wire [7:0] pix_perfect_count, pix_good_count, pix_miss_count, pix_combo, pix_max_combo;
    wire pix_update;
    wire [18:0] pixel_addr = pixel_y * 640 + pixel_x;
    wire [23:0] background_rgb;
    wire pcm_source_valid;
    wire selected_song;

    rhythm_m2_ui_controller #(.CLK_HZ(GAME_CLK_HZ), .INTRO_MS(INTRO_MS)) u_ui (.intro_finished(1'b0),
        .clk(game_clk), .rst_n(game_rst_n), .cmd_start(cmd_start), .cmd_next(cmd_next), .cmd_pause(cmd_pause),
        .game_finished(game_finished), .ui_state(game_ui_state), .selected_song(selected_song), .ui_time_ms()
    );

    always @(posedge game_clk or negedge game_rst_n) begin
        if (!game_rst_n) session_started <= 1'b0;
        else if (game_ui_state == UI_SELECT) session_started <= 1'b0;
        else if (game_ui_state == UI_PLAY) session_started <= 1'b1;
    end

    rhythm_game_core #(.CLK_HZ(GAME_CLK_HZ)) u_game (
        .clk(game_clk), .rst_n(core_rst_n), .enable(game_enable), .tick_ms(1'b0), .key_rise(key_rise), .game_time_ms(game_time_ms),
        .perfect_count(perfect_count), .good_count(good_count), .miss_count(miss_count), .combo(combo), .max_combo(max_combo), .note_active(note_active), .judge_type(judge_type), .judge_lane(judge_lane), .judge_flash_ms(judge_flash_ms)
    );

    m2v_pcm_sequence #(.CLK_FREQ_HZ(GAME_CLK_HZ)) u_pcm (
        .clk(game_clk), .rst_n(core_rst_n), .enable(game_enable), .restart(1'b0), .sample_tick(), .sample_valid(pcm_source_valid),
        .sample_left(pcm_left), .sample_right(pcm_right)
    );
    assign pcm_valid = pcm_source_valid & game_enable;

    m2v_frame_switcher u_switcher (
        .clk(game_clk), .rst_n(game_rst_n), .manual_next(manual_next), .auto_enable(auto_enable), .auto_tick(auto_tick),
        .display_buffer(display_buffer)
    );
    m2v_framebuffer u_framebuffer (
        .pixel_addr(pixel_addr), .display_buffer(display_buffer), .pixel_rgb(background_rgb)
    );
    m2v_ui_snapshot u_snapshot (
        .src_clk(game_clk), .src_rst_n(game_rst_n), .src_ui_state(game_ui_state), .src_selected_song(selected_song),
        .src_time_ms(game_time_ms), .src_perfect_count(perfect_count), .src_good_count(good_count),
        .src_miss_count(miss_count), .src_combo(combo), .src_max_combo(max_combo), .src_note_active(note_active), .src_judge_type(judge_type), .src_judge_lane(judge_lane), .src_judge_flash_ms(judge_flash_ms), .src_cues(121'd0),.pix_cues(),.src_spectrum(32'd0), .pix_clk(pix_clk), .pix_rst_n(pix_rst_n),
        .pix_snapshot_request(pix_frame_start), .pix_snapshot_update(pix_update), .pix_ui_state(pix_ui_state),
        .pix_selected_song(pix_selected_song), .pix_time_ms(pix_time_ms), .pix_perfect_count(pix_perfect_count),
        .pix_good_count(pix_good_count), .pix_miss_count(pix_miss_count), .pix_combo(pix_combo), .pix_max_combo(pix_max_combo), .pix_note_active(pix_note_active), .pix_judge_type(pix_judge_type), .pix_judge_lane(pix_judge_lane), .pix_judge_flash_ms(pix_judge_flash_ms), .pix_spectrum(pix_spectrum)
    );
    m2v_ui_compositor u_compositor (
        .pix_clk(pix_clk), .pix_rst_n(pix_rst_n), .snapshot_update(pix_update),
        .pixel_x(pixel_x), .pixel_y(pixel_y), .cues(121'd0),.background_rgb(background_rgb), .ui_state(pix_ui_state),
        .selected_song(pix_selected_song), .ui_time_ms(pix_time_ms), .perfect_count(pix_perfect_count),
        .good_count(pix_good_count), .miss_count(pix_miss_count), .combo(pix_combo), .max_combo(pix_max_combo), .note_active(pix_note_active), .judge_type(pix_judge_type), .judge_lane(pix_judge_lane), .judge_flash_ms(pix_judge_flash_ms), .spectrum(pix_spectrum), .pixel_rgb(pixel_rgb)
    );
endmodule
