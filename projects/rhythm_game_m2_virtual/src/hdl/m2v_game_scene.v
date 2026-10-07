// Play/pause slice; background and coordinates must be aligned in pix_clk.
module m2v_game_scene #(
    parameter integer DISPLAY_ASSETS=0,EVENT_ENABLE=0,CLEAN_SELECT=0,SONG2_OP=0,
    parameter integer GAME_CLK_HZ=50_000_000,
    parameter integer LIFECYCLE=0,
    parameter integer INTRO_MS=500,INTRO_AUDIO=0,INTRO_SAMPLES=96000,MENU_AUDIO=0,MENU_SAMPLES=768000,SFX_AUDIO=0,
    parameter integer AUDIO_SAMPLES=1920000,SAMPLE_BITS=21,TIME_BITS=(SAMPLE_BITS>21 ? 17:16),
    parameter integer SONG2_ENABLE=0,SONG2_SAMPLES=4320000,
    parameter integer PRACTICE=0,
    parameter integer EXTERNAL_PCM=0,
    parameter integer FORMAL_SONG=0,
    parameter integer AUTO_PLAY=0,
    parameter integer PREVIEW_MS=600,COUNT_BITS=8,SONG2_FORMAL=0,M51_VISUAL=0,SCENE_VISUAL=0,CUSTOM_ENABLE=0,TF_CUSTOM_ENABLE=0,LIBRARY_ENABLE=0,
    parameter integer MUSIC_VISUAL=1,THEMED_UI=0,WATCH_ENABLE=0,JUDGE_BOTTOM=0,
    parameter [23:0] CORE_COLOR=24'h26b8cc, SPECTRUM_COLOR=24'h6ef5ff,
    parameter integer BAND0_SHIFT=18, BAND1_SHIFT=16, BAND2_SHIFT=14, BAND3_SHIFT=12,
    parameter integer PEAK_SHIFT=11, VISUAL_ATTACK=2
) (
    input wire rst_n, game_clk, pix_clk, enable,
    input wire [3:0] key_rise,
    input wire cmd_start,cmd_next,cmd_pause,auto_mode,
    input wire uart_rx,
    output wire uart_tx,
    output wire [2:0] upload_status,
    input wire tf_boot_busy,tf_boot_valid,tf_boot_abort,tf_fault,input wire [7:0] tf_boot_data,
    output wire tf_prepared,tf_committed,tf_failed,tf_idle,
    input wire [31:0] library_available,input wire library_ready,package_mode,
    input wire [1:0] library_capabilities,input wire [7:0] visual_state,
    input wire [22:0] package_packet_samples,library_samples,
    output wire [4:0] library_selected,
    input wire pix_frame_start,
    input wire [9:0] pixel_x, pixel_y,
    input wire [23:0] background_rgb,
    input wire signed [23:0] demo_pcm,
    input wire [SAMPLE_BITS-1:0] audio_position,
    input wire audio_advance,
    output wire audio_take,audio_session_live,menu_mode,
    output wire [23:0] pixel_rgb,
    output wire pcm_valid,
    output wire signed [23:0] pcm_left, pcm_right,
    output wire [TIME_BITS-1:0] game_time_ms,
    output wire [2:0] game_ui_state,
    output wire selected_song
);
    wire [COUNT_BITS-1:0] perfect_count, good_count, miss_count, combo, max_combo;
    reg audio_live;
    reg [1:0] game_release;
    reg [1:0] session_release;
    always @(posedge game_clk or negedge rst_n)
        if (!rst_n) game_release <= 0;
        else game_release <= {game_release[0],1'b1};
    wire global_reset_n=game_release[1];
    wire [2:0] lifecycle_state;
    wire [15:0] menu_time;
    wire lifecycle_song;
    wire [(LIBRARY_ENABLE ? 5:1)-1:0] lifecycle_index;
    assign library_selected=LIBRARY_ENABLE ? lifecycle_index:5'd0;
    wire custom_valid,custom_song,upload_busy,custom_committed;
    reg restored_song_pending;
    wire [10:0] custom_note_count;
    wire [91:0] custom_targets;
    wire [43:0] custom_counts,custom_heads;
    wire [3:0] custom_target_valid;
    reg custom_selected;
    assign lifecycle_song=LIBRARY_ENABLE ? (lifecycle_index==20 ? custom_song:lifecycle_index!=0):lifecycle_index[0];
    wire library_track=LIBRARY_ENABLE && library_selected>=2 && library_selected<20;
    wire use_custom_request=CUSTOM_ENABLE && custom_valid && (LIBRARY_ENABLE ? (library_selected>=2 && library_ready):(custom_selected && custom_song==lifecycle_song));
    wire use_custom,engine_song;
    generate if(LIBRARY_ENABLE)begin : registered_chart_selection
        // Selection settles while the engine is held in reset in SELECT.
        // Remove the five-bit menu decode from the sample judgement path.
        reg custom_d,song_d;
        always @(posedge game_clk or negedge global_reset_n)
            if(!global_reset_n)begin custom_d<=0;song_d<=0;end
            else begin custom_d<=use_custom_request;song_d<=lifecycle_song;end
        assign use_custom=custom_d;assign engine_song=song_d;
    end else begin
        assign use_custom=use_custom_request;assign engine_song=lifecycle_song;
    end endgenerate
    reg watching;
    wire requested_listen=WATCH_ENABLE && (lifecycle_state==2 ? key_rise[2]:watching);
    wire mode_allowed=!EVENT_ENABLE || (requested_listen ? library_capabilities[1]:library_capabilities[0]);
    wire start_allowed=cmd_start && !upload_busy && mode_allowed && (!LIBRARY_ENABLE || (library_ready &&
        (library_selected<2 || custom_valid || (EVENT_ENABLE && requested_listen))));
    wire [31:0] menu_available=CLEAN_SELECT ? (library_available & 32'h000fffff):library_available;
    wire next_allowed=LIBRARY_ENABLE ? (cmd_next && !upload_busy):(cmd_next && !upload_busy) ||
        ((custom_committed || (restored_song_pending && lifecycle_state==2)) && custom_valid && lifecycle_song!=custom_song);
    always @(posedge game_clk or negedge global_reset_n)
        if(!global_reset_n)restored_song_pending<=0;
        else if(custom_committed && lifecycle_state!=2)restored_song_pending<=1;
        else if(lifecycle_state==2 && lifecycle_song==custom_song)restored_song_pending<=0;
    generate if(CUSTOM_ENABLE)begin : custom_chart
        wire [7:0] rx_data,tx_data;
        wire rx_valid,rx_error,tx_valid,tx_ready;
        wire store_busy;
        wire boot_busy=TF_CUSTOM_ENABLE && tf_boot_busy;
        wire restore_fault=TF_CUSTOM_ENABLE && tf_fault;
        wire prepared;
        wire [7:0] boot_data=TF_CUSTOM_ENABLE ? tf_boot_data:8'd0;
        wire boot_valid=TF_CUSTOM_ENABLE && tf_boot_valid;
        wire [2:0] store_status;
        reg boot_fault_latched;
        always @(posedge game_clk or negedge global_reset_n)
            if(!global_reset_n)boot_fault_latched<=0;
            else if(boot_busy)boot_fault_latched<=restore_fault;
            else if(store_status==1)boot_fault_latched<=0;
        assign upload_busy=store_busy || boot_busy;
        // A rejected newer record must report FAIL even if old CUSTOM loads.
        // A subsequent UART transaction clears the boot warning normally.
        assign upload_status=LIBRARY_ENABLE && boot_busy ? 3'd1:!boot_busy && boot_fault_latched ? 3'd4:store_status;
        m2v_uart #(.CLK_HZ(GAME_CLK_HZ)) serial(.clk(game_clk),.rst_n(global_reset_n),.rx(uart_rx),
            .rx_data(rx_data),.rx_valid(rx_valid),.rx_error(rx_error),.tx_data(tx_data),.tx_valid(tx_valid && !boot_busy),.tx_ready(tx_ready),.tx(uart_tx));
        m2v_custom_chart #(.LIBRARY_ENABLE(LIBRARY_ENABLE),.CLK_HZ(GAME_CLK_HZ),.SONG1_SAMPLES(AUDIO_SAMPLES),.SONG2_SAMPLES(SONG2_SAMPLES)) store(
            .clk(game_clk),.rst_n(global_reset_n),.allow_upload(lifecycle_state==2 || boot_busy),
            .package_mode(LIBRARY_ENABLE && package_mode),.package_samples(package_packet_samples),
            .rx_data(boot_busy ? boot_data:rx_data),.rx_valid(boot_busy ? boot_valid:rx_valid),.rx_error((TF_CUSTOM_ENABLE && tf_boot_abort) || (rx_error && !boot_busy)),
            .tx_data(tx_data),.tx_valid(tx_valid),.tx_ready(boot_busy ? 1'b1:tx_ready),
            .heads(custom_heads),.targets(custom_targets),.counts(custom_counts),.target_valid(custom_target_valid),
            .valid(custom_valid),.song(custom_song),.note_count(custom_note_count),.status(store_status),.busy(store_busy),.committed(custom_committed),.generation(),
            .prepared(prepared));
        assign tf_prepared=prepared;assign tf_committed=custom_committed;assign tf_failed=store_status==4;assign tf_idle=!store_busy;
    end else begin
        assign tf_prepared=0;assign tf_committed=0;assign tf_failed=0;assign tf_idle=1;
        assign uart_tx=1;assign upload_status=0;assign upload_busy=0;assign custom_committed=0;
        assign custom_valid=0;assign custom_song=0;assign custom_note_count=0;
        assign custom_targets=0;assign custom_counts=0;assign custom_target_valid=0;
    end endgenerate
    always @(posedge game_clk or negedge global_reset_n)
        if(!global_reset_n)custom_selected<=0;
        else if(custom_committed)custom_selected<=1;
        else if(lifecycle_state==2 && !upload_busy)begin
            if(cmd_next)custom_selected<=0;
            else if(!LIBRARY_ENABLE && key_rise[0] && custom_valid && custom_song==lifecycle_song)custom_selected<=!custom_selected;
        end
    rhythm_m2_ui_controller #(.SELECT_BITS(LIBRARY_ENABLE ? 5:1),.LIBRARY_ENABLE(LIBRARY_ENABLE),.AUDIO_INTRO(INTRO_AUDIO),.CLK_HZ(GAME_CLK_HZ),.INTRO_MS(INTRO_MS)) u_lifecycle (
        .clk(game_clk),.rst_n(global_reset_n),.cmd_start(start_allowed),.cmd_next(next_allowed),.cmd_pause(cmd_pause),
        .cmd_previous(LIBRARY_ENABLE && key_rise[0] && !upload_busy),.song_available(menu_available),
        .set_selected(LIBRARY_ENABLE && !CLEAN_SELECT && custom_committed && (!tf_boot_busy || !package_mode)),.selected_value(5'd20),
        .intro_finished(audio_position>=INTRO_SAMPLES),
        .game_finished(FORMAL_SONG ? audio_position>=(library_track ? library_samples:((SONG2_ENABLE && lifecycle_song) ? SONG2_SAMPLES:AUDIO_SAMPLES)):game_time_ms>=(PRACTICE ? 8400 : 2600)),.ui_state(lifecycle_state),.selected_song(lifecycle_index),.ui_time_ms(menu_time)
    );
    always @(posedge game_clk or negedge global_reset_n)
        if(!global_reset_n)watching<=0;
        else if(lifecycle_state==1)watching<=0;
        else if(lifecycle_state==2 && start_allowed)watching<=WATCH_ENABLE && key_rise[2];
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
    wire menu_play=MENU_AUDIO && (lifecycle_state==1 || lifecycle_state==2 || lifecycle_state==5);
    assign menu_mode=menu_play;
    wire sample_tick;
    reg [5:0] sample_in_ms;
    wire tick_ms=sample_tick && sample_in_ms==47;
    always @(posedge game_clk or negedge game_reset_n)
        if (!game_reset_n) sample_in_ms <= 0;
        else if (sample_tick) sample_in_ms <= tick_ms ? 0 : sample_in_ms+1'b1;
    // The fractional sample clock supplies output demand; only a successful
    // FIFO consume advances the formal chart and its derived milliseconds.
    wire signed [23:0] test_left,test_right;
    assign audio_take=(MENU_AUDIO || SFX_AUDIO) ? (sample_tick && audio_live && (play_enable || intro_play || menu_play)):sample_tick;
    // A registered session flag avoids decode glitches during PLAY -> PAUSE.
    generate if(MENU_AUDIO)begin : menu_session
        reg [1:0] stream_mode;
        reg [3:0] settle;
        wire [1:0] requested_mode=intro_play ? 2'd1:menu_play ? 2'd2:session_live ? 2'd3:2'd0;
        // A source change drops the existing FIFO session while CMD17 drains.
        // Eight game clocks let the existing SD source synchronizers settle.
        always @(posedge game_clk or negedge global_reset_n)
            if(!global_reset_n)begin audio_live<=0;stream_mode<=0;settle<=0;end
            else if(stream_mode!=requested_mode)begin audio_live<=0;stream_mode<=requested_mode;settle<=8;end
            else if(settle!=0)begin settle<=settle-1'b1;audio_live<=0;end
            else if(menu_play && audio_position>=MENU_SAMPLES)begin audio_live<=0;settle<=8;end
            else audio_live<=requested_mode!=0;
    end else begin : original_session
    always @(posedge game_clk or negedge global_reset_n)
        if(!global_reset_n)audio_live<=0;
        else if(FORMAL_SONG && lifecycle_state==5 && cmd_start)audio_live<=0;
        else audio_live<=intro_play || (lifecycle_state>=(SONG2_ENABLE ? 3:2) && lifecycle_state<=(FORMAL_SONG ? 5:4));
    end endgenerate
    generate if(LIBRARY_ENABLE)begin : library_session
        reg live_registered;
        always @(posedge game_clk or negedge global_reset_n)
            if(!global_reset_n)live_registered<=0;
            else live_registered<=audio_live && !upload_busy;
        assign audio_session_live=live_registered;
    end else begin
        assign audio_session_live=audio_live;
    end endgenerate
    generate if(EXTERNAL_PCM)begin : formal_audio
        reg signed [23:0] held;
        always @(posedge game_clk or negedge global_reset_n)
            if(!global_reset_n)held<=0;
            else if(!play_enable && !intro_play && !menu_play)held<=0;
            else if(sample_tick)held<=demo_pcm;
        if(SFX_AUDIO)begin : feedback_mix
            reg [10:0] effect_address,effect_end;
            reg effect_active;
            wire signed [15:0] effect_sample;
            reg [COUNT_BITS-1:0] last_perfect,last_good,last_miss;
            m2v_sfx_rom effect_rom(.clk(game_clk),.rst_n(global_reset_n),.address(effect_address),.sample(effect_sample));
            always @(posedge game_clk or negedge global_reset_n)
                if(!global_reset_n)begin effect_address<=0;effect_end<=0;effect_active<=0;last_perfect<=0;last_good<=0;last_miss<=0;end
                else begin
                    last_perfect<=perfect_count;last_good<=good_count;last_miss<=miss_count;
                    if((cmd_start || cmd_next || cmd_pause) && lifecycle_state!=0)begin effect_address<=0;effect_end<=1023;effect_active<=1;end
                    else if(play_enable && !watching && (perfect_count!=last_perfect || good_count!=last_good || miss_count!=last_miss))begin
                        effect_address<=(miss_count!=last_miss) ? 1536:1024;
                        effect_end<=(miss_count!=last_miss) ? 2047:1535;effect_active<=1;
                    end else if(sample_tick && effect_active)begin
                        if(effect_address==effect_end)effect_active<=0;
                        else effect_address<=effect_address+1'b1;
                    end
                end
            wire signed [23:0] base_sample=(audio_advance && (play_enable || intro_play || menu_play)) ? demo_pcm:24'sd0;
            wire signed [23:0] effect_pcm=effect_active ? {effect_sample,8'd0}:24'sd0;
            wire signed [24:0] sum_sample={base_sample[23],base_sample}+{effect_pcm[23],effect_pcm};
            reg signed [23:0] mixed;
            always @(posedge game_clk or negedge global_reset_n)
                if(!global_reset_n)mixed<=0;
                else if(sample_tick)mixed<=sum_sample>25'sd8388607 ? 24'sh7fffff:sum_sample< -25'sd8388608 ? 24'sh800000:sum_sample[23:0];
            assign pcm_left=mixed;assign pcm_right=mixed;
        end else begin
            assign pcm_left=held;assign pcm_right=held;
        end
    end else begin : test_audio
        assign pcm_left=test_left;assign pcm_right=test_right;
    end endgenerate
    m2v_pcm_sequence #(.CLK_FREQ_HZ(GAME_CLK_HZ),.CONTINUOUS(LIFECYCLE),.NOTE_HOLD_SAMPLES(PRACTICE ? 96000 : 24000)) u_pcm (
        .clk(game_clk), .rst_n(global_reset_n), .enable(SFX_AUDIO || play_enable || intro_play || menu_play), .restart(!SFX_AUDIO && !game_reset_n && !intro_play && !menu_play),
        .sample_tick(sample_tick), .sample_valid(pcm_valid),
        .sample_left(test_left), .sample_right(test_right)
    );
    wire [7:0] judge_flash_ms;
    wire [3:0] note_active;
    wire [1:0] judge_type, judge_lane;
    wire [120:0] game_cues;
    generate if(FORMAL_SONG)begin : song_game
        m2v_song_game #(.CUSTOM_ENABLE(CUSTOM_ENABLE),.COUNT_BITS(COUNT_BITS),.SONG2_FORMAL(SONG2_FORMAL),.AUTO_PLAY(AUTO_PLAY),.PREVIEW_MS(PREVIEW_MS),.SAMPLE_BITS(SAMPLE_BITS),.TIME_BITS(TIME_BITS),.SONG2_ENABLE(SONG2_ENABLE)) engine(.clk(game_clk),.rst_n(game_reset_n),.enable(play_enable && !watching),
            .custom_mode(use_custom),.custom_targets(custom_targets),.custom_counts(custom_counts),.custom_target_valid(custom_target_valid),.custom_heads(custom_heads),
            .advance(audio_advance),.sample_position(audio_position),.song_select(LIBRARY_ENABLE ? engine_song:selected_song),.key_rise(key_rise),.auto_mode(auto_mode),
            .game_time_ms(game_time_ms),.perfect_count(perfect_count),.good_count(good_count),.miss_count(miss_count),
            .combo(combo),.max_combo(max_combo),.judge_type(judge_type),.judge_lane(judge_lane),.judge_flash_ms(judge_flash_ms),
            .cues(game_cues),.auto_keys());
        assign note_active=(CUSTOM_ENABLE && lifecycle_state==2) ? {upload_status,use_custom}:{2'b0,use_custom,watching};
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
        assign game_cues=0;assign custom_heads=0;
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
    wire [4:0] pix_library_song;wire [31:0] pix_library_available;
    wire [15:0] pix_time_ms;
    wire [COUNT_BITS-1:0] pix_perfect, pix_good, pix_miss, pix_combo, pix_max_combo;
    wire [7:0] pix_flash;
    wire [3:0] pix_note_active;
    wire [1:0] pix_judge_type, pix_judge_lane;
    wire [31:0] pix_spectrum;
    wire [120:0] pix_cues;
    wire [9:0] pix_visual;
    wire [COUNT_BITS-1:0] snapshot_max_combo=(CUSTOM_ENABLE && lifecycle_state==2) ? custom_note_count:max_combo;
    m2v_ui_snapshot #(.EVENT_ENABLE(EVENT_ENABLE),.LIBRARY_ENABLE(LIBRARY_ENABLE),.COUNT_BITS(COUNT_BITS),.FORMAL_CUES(FORMAL_SONG)) u_snapshot (
        .src_clk(game_clk), .src_rst_n(rst_n), .src_ui_state(game_ui_state),
        .src_library_song(library_selected),.src_library_available(menu_available),
        .src_visual({library_capabilities,visual_state}),.pix_visual(pix_visual),
        .pix_library_song(pix_library_song),.pix_library_available(pix_library_available),
        .src_selected_song(selected_song), .src_time_ms(LIFECYCLE && game_ui_state<3 ? menu_time:game_time_ms[15:0]),
        .src_perfect_count(perfect_count), .src_good_count(good_count),
        .src_miss_count(miss_count), .src_combo(combo), .src_max_combo(snapshot_max_combo), .src_note_active(note_active),
        .src_judge_type(judge_type), .src_judge_lane(judge_lane),
        .src_judge_flash_ms(judge_flash_ms), .src_spectrum(spectrum),.src_cues(game_cues),.pix_cues(pix_cues),
        .pix_clk(pix_clk), .pix_rst_n(rst_n), .pix_snapshot_request(pix_frame_start),
        .pix_snapshot_update(pix_update), .pix_ui_state(pix_ui_state),
        .pix_selected_song(pix_selected_song), .pix_time_ms(pix_time_ms),
        .pix_perfect_count(pix_perfect), .pix_good_count(pix_good), .pix_miss_count(pix_miss),
        .pix_combo(pix_combo), .pix_max_combo(pix_max_combo), .pix_note_active(pix_note_active), .pix_judge_type(pix_judge_type),
        .pix_judge_lane(pix_judge_lane), .pix_judge_flash_ms(pix_flash), .pix_spectrum(pix_spectrum)
    );
    generate if(DISPLAY_ASSETS)begin : baked_display
        m2v_asset_compositor #(.SONG2_OP(SONG2_OP),.COUNT_BITS(COUNT_BITS),.EVENT_ENABLE(EVENT_ENABLE),.CLEAN_SELECT(CLEAN_SELECT)) renderer(
            .visual_state(pix_visual),
            .pix_clk(pix_clk),.pix_rst_n(rst_n),.snapshot_update(pix_update),
            .pixel_x(pixel_x),.pixel_y(pixel_y),.background_rgb(background_rgb),.cues(pix_cues),
            .library_song(pix_library_song),.library_available(pix_library_available),.ui_state(pix_ui_state),.selected_song(pix_selected_song),
            .perfect_count(pix_perfect),.good_count(pix_good),.miss_count(pix_miss),.combo(pix_combo),.max_combo(pix_max_combo),
            .note_active(pix_note_active),.judge_type(pix_judge_type),.judge_flash_ms(pix_flash),.spectrum(pix_spectrum),.pixel_rgb(pixel_rgb));
    end else begin : legacy_display
    m2v_ui_compositor #(.LIBRARY_ENABLE(LIBRARY_ENABLE),.CUSTOM_ENABLE(CUSTOM_ENABLE),.COUNT_BITS(COUNT_BITS),.SONG2_FORMAL(SONG2_FORMAL),.SCENE_VISUAL(SCENE_VISUAL),.M51_VISUAL(M51_VISUAL),.JUDGE_BOTTOM(JUDGE_BOTTOM),.THEMED_UI(THEMED_UI),.WATCH_ENABLE(WATCH_ENABLE),.SONG2_ENABLE(SONG2_ENABLE),.PRACTICE(PRACTICE),.FORMAL_SONG(FORMAL_SONG),.MUSIC_VISUAL(MUSIC_VISUAL),
        .CORE_COLOR(CORE_COLOR),.SPECTRUM_COLOR(SPECTRUM_COLOR)) u_compositor (
        .pix_clk(pix_clk), .pix_rst_n(rst_n), .snapshot_update(pix_update),
        .pixel_x(pixel_x), .pixel_y(pixel_y), .background_rgb(background_rgb),.cues(pix_cues),
        .library_song(pix_library_song),.library_available(pix_library_available),.ui_state(pix_ui_state), .selected_song(pix_selected_song), .ui_time_ms(pix_time_ms),
        .perfect_count(pix_perfect), .good_count(pix_good), .miss_count(pix_miss), .combo(pix_combo), .max_combo(pix_max_combo),
        .note_active(pix_note_active), .judge_type(pix_judge_type), .judge_lane(pix_judge_lane),
        .judge_flash_ms(pix_flash), .spectrum(pix_spectrum), .pixel_rgb(pixel_rgb)
    );
    end endgenerate
endmodule
