// Migration/implementation probe ONLY. External ports are stimulus/observation
// interfaces, not a validated FA303 pinout; no SDRAM, HDMI PHY or bitstream.
module fa303_game_logic_probe (
    input wire rst_n, game_clk, pix_clk,
    input wire [3:0] key_rise,
    input wire cmd_start,cmd_next,cmd_pause,pix_frame_start,
    input wire [9:0] pixel_x,pixel_y,
    input wire [23:0] background_rgb,
    output wire [23:0] pixel_rgb,
    output wire pcm_valid,
    output wire signed [23:0] pcm_left,pcm_right,
    output wire [15:0] game_time_ms,
    output wire [2:0] game_ui_state,
    output wire selected_song
);
    m2v_game_scene #(.LIFECYCLE(1)) scene (
        .rst_n(rst_n),.game_clk(game_clk),.pix_clk(pix_clk),.enable(1'b1),
        .key_rise(key_rise),.cmd_start(cmd_start),.cmd_next(cmd_next),.cmd_pause(cmd_pause),
        .pix_frame_start(pix_frame_start),.pixel_x(pixel_x),.pixel_y(pixel_y),
        .background_rgb(background_rgb),.pixel_rgb(pixel_rgb),.pcm_valid(pcm_valid),
        .pcm_left(pcm_left),.pcm_right(pcm_right),.game_time_ms(game_time_ms),
        .game_ui_state(game_ui_state),.selected_song(selected_song)
    );
endmodule
