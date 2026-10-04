// Play/pause slice; background and coordinates must be aligned in pix_clk.
module m2v_game_scene #(
    parameter integer GAME_CLK_HZ=50_000_000,
    parameter integer LIFECYCLE=0,
    parameter integer INTRO_MS=500,INTRO_AUDIO=0,INTRO_SAMPLES=96000,
    parameter integer AUDIO_SAMPLES=1920000,SAMPLE_BITS=21,TIME_BITS=(SAMPLE_BITS>21 ? 17:16),
    parameter integer SONG2_ENABLE=0,SONG2_SAMPLES=4320000,
    parameter integer PRACTICE=0,
    parameter integer EXTERNAL_PCM=0,
    parameter integer FORMAL_SONG=0,
    parameter integer AUTO_PLAY=0,
    parameter integer PREVIEW_MS=600,COUNT_BITS=8,SONG2_FORMAL=0,M51_VISUAL=0,
    parameter integer MUSIC_VISUAL=1,THEMED_UI=0,WATCH_ENABLE=0,JUDGE_BOTTOM=0,
    parameter [23:0] CORE_COLOR=24'h26b8cc, SPECTRUM_COLOR=24'h6ef5ff,
    parameter integer BAND0_SHIFT=18, BAND1_SHIFT=16, BAND2_SHIFT=14, BAND3_SHIFT=12,
    parameter integer PEAK_SHIFT=11, VISUAL_ATTACK=2
) (
    input wire rst_n, game_clk, pix_clk, enable,
    input wire [3:0] key_rise,
    input wire cmd_start,cmd_next,cmd_pause,auto_mode,
    input wire pix_frame_start,
    input wire [9:0] pixel_x, pixel_y,
    input wire [23:0] background_rgb,
    input wire signed [23:0] demo_pcm,
    input wire [SAMPLE_BITS-1:0] audio_position,
    input wire audio_advance,
    output wire audio_take,audio_session_live,
    output wire [23:0] pixel_rgb,
    output wire pcm_valid,
    output wire signed [23:0] pcm_left, pcm_right,
    output wire [TIME_BITS-1:0] game_time_ms,
    output wire [2:0] game_ui_state,
    output wire selected_song
);
    reg [1:0] game_release;
    reg [1:0] session_release;
    always @(posedge game_clk or negedge rst_n)
        if (!rst_n) game_release <= 0;
        else game_release <= {game_release[0],1'b1};
    wire global_reset_n=game_release[1];
    wire [2:0] lifecycle_state;
    wire [15:0] menu_time;
    wire lifecycle_song;
    rhythm_m2_ui_controller #(.AUDIO_INTRO(INTRO_AUDIO),.CLK_HZ(GAME_CLK_HZ),.INTRO_MS(INTRO_MS)) u_lifecycle (
        .clk(game_clk),.rst_n(global_reset_n),.cmd_start(cmd_start),.cmd_next(cmd_next),.cmd_pause(cmd_pause),
        .intro_finished(audio_position>=INTRO_SAMPLES),
        .game_finished(FORMAL_SONG ? audio_position>=((SONG2_ENABLE && lifecycle_song) ? SONG2_SAMPLES:AUDIO_SAMPLES):game_time_ms>=(PRACTICE ? 8400 : 2600)),.ui_state(lifecycle_state),.selected_song(lifecycle_song),.ui_time_ms(menu_time)
    );
    reg watching;
    always @(posedge game_clk or negedge global_reset_n)
        if(!global_reset_n)watching<=0;
        else if(lifecycle_state==1)watching<=0;
        else if(lifecycle_state==2 && cmd_start)watching<=WATCH_ENABLE && key_rise[2];
    assign game_ui_state=(WATCH_ENABLE && watching && lifecycle_state==3) ? 3'd6:
                        (WATCH_ENABLE && watching && lifecycle_state==4) ? 3'd7:LIFECYCLE ? lifecycle_state : (enable ? 3'd3:3'd4);
    assign selected_song=LIFECYCLE ? lifecycle_song:1'b0;
    wire session_live=!LIFECYCLE || (lifecycle_state>=3);
    wire session_reset_n=global_reset_n && session_live;
    always @(posedge game_clk or negedge session_reset_n)
        if(!session_reset_n)session_release<=0;
        else session_release<={session_release[0],1'b1};
    wire game_reset_n=LIFECYCLE ? session_release[1] : global_reset_n;
    wire play_enable=LIFECYCLE ? (lifecycle_state==3 && game_reset_n) : enable;
    wire intro_play=INTRO_AUDIO && lifecycle_state==0;
    wire sample_tick;
    reg [5:0] sample_in_ms;
    wire tick_ms=sample_tick && sample_in_ms==47;
    always @(posedge game_clk or negedge game_reset_n)
        if (!game_reset_n) sample_in_ms <= 0;
        else if (sample_tick) sample_in_ms <= tick_ms ? 0 : sample_in_ms+1'b1;
    // The fractional sample clock supplies output demand; only a successful
    // FIFO consume advances the formal chart and its derived milliseconds.
    wire signed [23:0] test_left,test_right;
    assign audio_take=sample_tick;
    // A registered session flag avoids decode glitches during PLAY -> PAUSE.
    reg audio_live;
    always @(posedge game_clk or negedge global_reset_n)
        if(!global_reset_n)audio_live<=0;
        else if(FORMAL_SONG && lifecycle_state==5 && cmd_start)audio_live<=0;
        else audio_live<=intro_play || (lifecycle_state>=(SONG2_ENABLE ? 3:2) && lifecycle_state<=(FORMAL_SONG ? 5:4));
    assign audio_session_live=audio_live;
    generate if(EXTERNAL_PCM)begin : formal_audio
        reg signed [23:0] held;
        always @(posedge game_clk or negedge global_reset_n)
            if(!global_reset_n)held<=0;
            else if(!play_enable && !intro_play)held<=0;
            else if(sample_tick)held<=demo_pcm;
        assign pcm_left=held;assign pcm_right=held;
    end else begin : test_audio
        assign pcm_left=test_left;assign pcm_right=test_right;
    end endgenerate
    m2v_pcm_sequence #(.CLK_FREQ_HZ(GAME_CLK_HZ),.CONTINUOUS(LIFECYCLE),.NOTE_HOLD_SAMPLES(PRACTICE ? 96000 : 24000)) u_pcm (
        .clk(game_clk), .rst_n(global_reset_n), .enable(play_enable || intro_play), .restart(!game_reset_n && !intro_play),
        .sample_tick(sample_tick), .sample_valid(pcm_valid),
        .sample_left(test_left), .sample_right(test_right)
    );
    wire [COUNT_BITS-1:0] perfect_count, good_count, miss_count, combo, max_combo;
    wire [7:0] judge_flash_ms;
    wire [3:0] note_active;
    wire [1:0] judge_type, judge_lane;
    wire [120:0] game_cues;
    generate if(FORMAL_SONG)begin : song_game
        m2v_song_game #(.COUNT_BITS(COUNT_BITS),.SONG2_FORMAL(SONG2_FORMAL),.AUTO_PLAY(AUTO_PLAY),.PREVIEW_MS(PREVIEW_MS),.SAMPLE_BITS(SAMPLE_BITS),.TIME_BITS(TIME_BITS),.SONG2_ENABLE(SONG2_ENABLE)) engine(.clk(game_clk),.rst_n(game_reset_n),.enable(play_enable && !watching),
            .advance(audio_advance),.sample_position(audio_position),.song_select(selected_song),.key_rise(key_rise),.auto_mode(auto_mode),
            .game_time_ms(game_time_ms),.perfect_count(perfect_count),.good_count(good_count),.miss_count(miss_count),
            .combo(combo),.max_combo(max_combo),.judge_type(judge_type),.judge_lane(judge_lane),.judge_flash_ms(judge_flash_ms),
            .cues(game_cues),.auto_keys());
        assign note_active={3'b0,watching};
    end else begin : legacy_game
    wire [15:0] legacy_time;
    assign game_time_ms=legacy_time;
    rhythm_game_core #(.CLK_HZ(GAME_CLK_HZ), .EXTERNAL_TICK(1), .PRACTICE(PRACTICE)) u_game (
        .clk(game_clk), .rst_n(game_reset_n), .enable(play_enable), .tick_ms(tick_ms),
        .key_rise(key_rise), .game_time_ms(legacy_time),
        .perfect_count(perfect_count), .good_count(good_count), .miss_count(miss_count),
        .combo(combo), .max_combo(max_combo), .note_active(note_active),
        .judge_type(judge_type), .judge_lane(judge_lane), .judge_flash_ms(judge_flash_ms)
    );
        assign game_cues=0;
    end endgenerate
    wire [31:0] spectrum;
    wire spectrum_valid;
    generate if(FORMAL_SONG && MUSIC_VISUAL)begin : formal_visual
        m2v_music_energy #(.BAND0_SHIFT(BAND0_SHIFT),.BAND1_SHIFT(BAND1_SHIFT),
            .BAND2_SHIFT(BAND2_SHIFT),.BAND3_SHIFT(BAND3_SHIFT),.PEAK_SHIFT(PEAK_SHIFT),.ATTACK(VISUAL_ATTACK)) energy(
            .clk(game_clk),.rst_n(global_reset_n && (session_live || intro_play)),.enable(play_enable || intro_play),
            .sample(demo_pcm[23:8]),.sample_valid(audio_advance),.visual_levels(spectrum));
        assign spectrum_valid=0;
    end else begin : legacy_visual
    pcm_spectrum_4band u_spectrum (
        .clk(game_clk), .rst_n(game_reset_n), .pcm_sample(pcm_left[23:8]),
        .sample_valid(pcm_valid && (!LIFECYCLE || play_enable)), .level_0(spectrum[7:0]), .level_1(spectrum[15:8]),
        .level_2(spectrum[23:16]), .level_3(spectrum[31:24]), .frame_valid(spectrum_valid)
    );
    end endgenerate
    wire [2:0] pix_ui_state;
    wire pix_selected_song, pix_update;
    wire [15:0] pix_time_ms;
    wire [COUNT_BITS-1:0] pix_perfect, pix_good, pix_miss, pix_combo, pix_max_combo;
    wire [7:0] pix_flash;
    wire [3:0] pix_note_active;
    wire [1:0] pix_judge_type, pix_judge_lane;
    wire [31:0] pix_spectrum;
    wire [120:0] pix_cues;
    m2v_ui_snapshot #(.COUNT_BITS(COUNT_BITS),.FORMAL_CUES(FORMAL_SONG)) u_snapshot (
        .src_clk(game_clk), .src_rst_n(rst_n), .src_ui_state(game_ui_state),
        .src_selected_song(selected_song), .src_time_ms(LIFECYCLE && game_ui_state<3 ? menu_time:game_time_ms[15:0]),
        .src_perfect_count(perfect_count), .src_good_count(good_count),
        .src_miss_count(miss_count), .src_combo(combo), .src_max_combo(max_combo), .src_note_active(note_active),
        .src_judge_type(judge_type), .src_judge_lane(judge_lane),
        .src_judge_flash_ms(judge_flash_ms), .src_spectrum(spectrum),.src_cues(game_cues),.pix_cues(pix_cues),
        .pix_clk(pix_clk), .pix_rst_n(rst_n), .pix_snapshot_request(pix_frame_start),
        .pix_snapshot_update(pix_update), .pix_ui_state(pix_ui_state),
        .pix_selected_song(pix_selected_song), .pix_time_ms(pix_time_ms),
        .pix_perfect_count(pix_perfect), .pix_good_count(pix_good), .pix_miss_count(pix_miss),
        .pix_combo(pix_combo), .pix_max_combo(pix_max_combo), .pix_note_active(pix_note_active), .pix_judge_type(pix_judge_type),
        .pix_judge_lane(pix_judge_lane), .pix_judge_flash_ms(pix_flash), .pix_spectrum(pix_spectrum)
    );
    m2v_ui_compositor #(.COUNT_BITS(COUNT_BITS),.SONG2_FORMAL(SONG2_FORMAL),.M51_VISUAL(M51_VISUAL),.JUDGE_BOTTOM(JUDGE_BOTTOM),.THEMED_UI(THEMED_UI),.WATCH_ENABLE(WATCH_ENABLE),.SONG2_ENABLE(SONG2_ENABLE),.PRACTICE(PRACTICE),.FORMAL_SONG(FORMAL_SONG),.MUSIC_VISUAL(MUSIC_VISUAL),
        .CORE_COLOR(CORE_COLOR),.SPECTRUM_COLOR(SPECTRUM_COLOR)) u_compositor (
        .pix_clk(pix_clk), .pix_rst_n(rst_n), .snapshot_update(pix_update),
        .pixel_x(pixel_x), .pixel_y(pixel_y), .background_rgb(background_rgb),.cues(pix_cues),
        .ui_state(pix_ui_state), .selected_song(pix_selected_song), .ui_time_ms(pix_time_ms),
        .perfect_count(pix_perfect), .good_count(pix_good), .miss_count(pix_miss), .combo(pix_combo), .max_combo(pix_max_combo),
        .note_active(pix_note_active), .judge_type(pix_judge_type), .judge_lane(pix_judge_lane),
        .judge_flash_ms(pix_flash), .spectrum(pix_spectrum), .pixel_rgb(pixel_rgb)
    );
endmodule
