`include "m2v_song_package.vh"
`include "m2v_hybrid_package.vh"
`include "m2v_song02_package.vh"
// HX4S20C board bring-up adapter for the existing S4 core.
// TF card: formal 640x480 RGB888 BMP at LBA4096; Demo PCM at LBA8192.
// KEY1..4 are lanes 0..3 in PLAY; menus use KEY1 next, KEY2 confirm, KEY3 back.
// SW1 reset; SW2 pause/resume; SW3 up AUTO/down MANUAL (C6). SW6 digits.
module m2v_board_smoke_top #(parameter integer PIANO_ENABLE=1,BACKGROUND_ANIMATION=0,INTRO_AUDIO=1,MODE_MENU=1,EXTENSIONS_ENABLE=1,SONG2_HERO=1,
    parameter integer PREVIEW_MS=`M5_SONG_PREVIEW_MS,
    parameter integer MUSIC_VISUAL=`M5_SONG_MUSIC_VISUAL,
    parameter [23:0] CORE_COLOR=`M5_SONG_CORE_COLOR,SPECTRUM_COLOR=`M5_SONG_SPECTRUM_COLOR,
    parameter integer BAND0_SHIFT=`M5_SONG_BAND0_SHIFT,BAND1_SHIFT=`M5_SONG_BAND1_SHIFT,BAND2_SHIFT=`M5_SONG_BAND2_SHIFT,BAND3_SHIFT=`M5_SONG_BAND3_SHIFT,
    parameter integer PEAK_SHIFT=`M5_SONG_PEAK_SHIFT,VISUAL_ATTACK=`M5_SONG_VISUAL_ATTACK) (
    input  wire clk,
    input  wire reset_switch,
    input  wire pause_switch,
    input  wire auto_switch,
    input  wire quality_switch,
    input  wire uart_rx,
    input wire piano_serial_data,
    output wire piano_scan_clk,piano_load_n,
    output wire uart_tx,
    input  wire [3:0] key_n,
    input  wire [3:0] external_key_n,
    output wire HDMI_CLK_P,
    output wire HDMI_D2_P,
    output wire HDMI_D1_P,
    output wire HDMI_D0_P,
    output wire HDMI_DDC_SCL,
    inout  wire HDMI_DDC_SDA,
    output wire sd_ncs,
    output wire sd_dclk,
    output wire sd_mosi,
    input  wire sd_miso,
    output wire [5:0] seg_sel,
    output wire [7:0] seg_data
);
    // Use the existing zero-phase 50MHz PLL output for game and SDRAM logic.
    // Sharing its clock mesh avoids raw-pad -> PLL inter-domain hold skew.
    // Boot timer stays on the oscillator so it can release the PLL reset.
    wire sd_clk, mem_clk, mem_clk_shifted, pix_clk, serial_clk;
    wire game_clk=mem_clk;
    reg [15:0] startup_count=16'd0;
    always @(posedge clk or posedge reset_switch)
        if (reset_switch) startup_count<=0;
        else if (!(&startup_count)) startup_count<=startup_count+1'b1;
    // Register the terminal decode before it fans out to the PLLs/reset trees.
    // Async assertion remains immediate; release gains one oscillator cycle.
    reg startup_done=1'b0;
    always @(posedge clk or posedge reset_switch)
        if(reset_switch)startup_done<=0;
        else startup_done<=&startup_count;
    wire rst_n=startup_done && !reset_switch;
    sys_pll sys_pll_m0 (
        .refclk(clk), .reset(!rst_n),
        .clk0_out(sd_clk), .clk1_out(mem_clk), .clk2_out(mem_clk_shifted)
    );
    video_pll video_pll_m0 (
        .refclk(clk), .reset(!rst_n),
        .clk0_out(pix_clk), .clk1_out(serial_clk)
    );

    wire [3:0] key_press,board_key_press,external_key_press;
    genvar k;
    generate for(k=0;k<4;k=k+1) begin : lane_buttons
        m2v_board_button button(.clk(game_clk),.rst_n(rst_n),
            .key_n(key_n[k]),.press(board_key_press[k]),.down());
        // Separate synchronizers/debouncers let either controller work while
        // the matching key on the other controller is held down.
        m2v_board_button external_button(.clk(game_clk),.rst_n(rst_n),
            .key_n(external_key_n[k]),.press(external_key_press[k]),.down());
    end endgenerate
    assign key_press=board_key_press | external_key_press;
    wire start_press=key_press[1], select_press=MODE_MENU ? key_press[0]:key_press[3];
    wire pause_down,auto_down;
    m2v_board_button auto_button(.clk(game_clk),.rst_n(rst_n),
        .key_n(!auto_switch),.press(),.down(auto_down));
    m2v_board_button pause_button(.clk(game_clk),.rst_n(rst_n),
        .key_n(!pause_switch),.press(),.down(pause_down));
    wire quality_down;
    reg previous_quality;
    reg [2:0] quality_seen;
    m2v_board_button quality_button(.clk(game_clk),.rst_n(rst_n),
        .key_n(!quality_switch),.press(),.down(quality_down));
    always @(posedge game_clk or negedge rst_n)
        if(!rst_n)begin previous_quality<=0;quality_seen<=0;end
        else begin previous_quality<=quality_down;quality_seen<={quality_seen[1:0],1'b1};end
    // One upward operation cycles 50% -> fit -> 200%; returning down arms the next operation.
    wire quality_set=quality_seen[2] && quality_down && !previous_quality;
    wire [2:0] game_ui_state;
    wire piano_key_valid,piano_key_pressed;
    wire [6:0] piano_key_note;
    wire [22:0] piano_key_sample,piano_sample_position;
    generate if(PIANO_ENABLE)begin : piano_input
        m2v_piano_scan scanner(.clk(game_clk),.rst_n(rst_n),.serial_data(piano_serial_data),.sample_position(piano_sample_position),
            .scan_clk(piano_scan_clk),.load_n(piano_load_n),.keys(),.event_valid(piano_key_valid),
            .event_note(piano_key_note),.event_pressed(piano_key_pressed),.event_sample(piano_key_sample),.wiring_fault());
    end else begin
        assign piano_scan_clk=0;assign piano_load_n=1;assign piano_key_valid=0;assign piano_key_pressed=0;assign piano_key_note=0;assign piano_key_sample=0;
    end endgenerate
    wire cmd_start = (start_press || (!MODE_MENU && key_press[2] && game_ui_state==3'd2)) && (game_ui_state == 3'd1 ||
                                     game_ui_state == 3'd2 ||
                                     game_ui_state == 3'd5);
    reg previous_pause;
    always @(posedge game_clk or negedge rst_n)
        if(!rst_n)previous_pause<=0;else previous_pause<=pause_down;
    // A menu resume must not be immediately undone by the switch's old level.
    wire cmd_pause = (pause_down!=previous_pause) &&
        (game_ui_state==3'd3 || game_ui_state==3'd4 || game_ui_state==3'd6 || game_ui_state==3'd7);
    wire cmd_next = select_press && (game_ui_state==3'd2 || (MODE_MENU && game_ui_state==3'd1));

    wire sd_initialized, load_ready, write_done, display_valid;
    wire write_overflow, read_underflow, protocol_error, audio_overflow;
    reg load_start, load_issued;
    always @(posedge sd_clk or negedge rst_n) begin
        if (!rst_n) begin
            load_start <= 1'b0;
            load_issued <= 1'b0;
        end else begin
            load_start <= 1'b0;
            if (!load_issued && sd_initialized && load_ready) begin
                load_start <= 1'b1;
                load_issued <= 1'b1;
            end
        end
    end

    wire sdram_clk, ras_n, cas_n, we_n;
    wire [2:0] upload_status;
    wire [1:0] ba;
    wire [10:0] address;
    wire [3:0] dqm;
    wire [31:0] dq;
    m2v_system_top #(.EXTENSIONS_ENABLE(EXTENSIONS_ENABLE),.MODE_MENU(MODE_MENU),.PIANO_ENABLE(PIANO_ENABLE),.SONG2_OP(1),.SONG2_HERO(SONG2_HERO),.EVENT_ENABLE(1),.CLEAN_SELECT(1),.DISPLAY_ASSETS(1),.LIBRARY_ENABLE(1),.TF_CUSTOM_ENABLE(1),.CUSTOM_ENABLE(1),.INTRO_AUDIO(MODE_MENU ? 0 : INTRO_AUDIO),.INTRO_SAMPLES(`HDV_INTRO_SAMPLES),.INTRO_MS(4000),.INTRO_WARMUP_MS(MODE_MENU ? 0 : 3000),.INTRO_AUDIO_LBA(`HDV_INTRO_AUDIO_LBA),.INTRO_LOCAL_LBA(`HDV_INTRO_LBA),.MENU_AUDIO(1),.MENU_SAMPLES(`HDV_MENU_SAMPLES),.SFX_AUDIO(1),.DEFER_SONG_BACKGROUND(1),.SCENE_VISUAL(1),.CORE_ANIMATION(1),.MENU_AUDIO_LBA(`HDV_MENU_AUDIO_LBA),.SONG2_LOCAL_LBA(`HDV_SONG2_LBA),.COUNT_BITS(11),.SONG2_FORMAL(1),.M51_VISUAL(1),.LOCAL_FRAMES(`HDV_FRAMES),.LOCAL_SAMPLES_PER_FRAME(`HDV_SAMPLES_PER_FRAME),.LOCAL_LBA(`HDV_LBA),.JUDGE_BOTTOM(`HDV_JUDGE_BOTTOM),.HYBRID_VISUAL(0),.THEMED_UI(1),.WATCH_ENABLE(1),.SONG2_ENABLE(1),.SAMPLE_BITS(`M5_SONG2_SAMPLE_BITS),
        .SONG2_AUDIO_LBA(`M5_SONG2_AUDIO_LBA),.SONG2_STATIC_LBA(`M5_SONG2_BG_LBA),.SONG2_SAMPLES(`M5_SONG2_AUDIO_SAMPLES),.BACKGROUND_ANIMATION(BACKGROUND_ANIMATION),
        .ANIMATION_FPS(`M5_SONG_ANIMATION_FPS),.ANIMATION_FRAMES(`M5_SONG_ANIMATION_FRAMES),.ANIMATION_LOOP(`M5_SONG_ANIMATION_LOOP),
        .ANIMATION_LBA(`M5_SONG_ANIMATION_LBA),.STATIC_LBA(`M5_SONG_BG_LBA),
        .AUDIO_LBA(`M5_SONG_AUDIO_LBA),.AUDIO_SAMPLES(`M5_SONG_AUDIO_SAMPLES),.SDRAM_CLK_HZ(50_000_000),.PRACTICE(1),.FORMAL_MEDIA(1),.FORMAL_SONG(1),.PREVIEW_MS(PREVIEW_MS),.MUSIC_VISUAL(MUSIC_VISUAL),
        .CORE_COLOR(CORE_COLOR),.SPECTRUM_COLOR(SPECTRUM_COLOR),
        .BAND0_SHIFT(BAND0_SHIFT),.BAND1_SHIFT(BAND1_SHIFT),.BAND2_SHIFT(BAND2_SHIFT),.BAND3_SHIFT(BAND3_SHIFT),
        .PEAK_SHIFT(PEAK_SHIFT),.VISUAL_ATTACK(VISUAL_ATTACK)) core (
        .rst_n(rst_n), .game_clk(game_clk), .sd_clk(sd_clk),
        .mem_clk(mem_clk), .mem_clk_shifted(mem_clk_shifted),
        .pix_clk(pix_clk), .serial_clk(serial_clk),
        .uart_rx(uart_rx),.uart_tx(uart_tx),.upload_status(upload_status),
        .piano_key_valid(piano_key_valid),.piano_key_note(piano_key_note),.piano_key_pressed(piano_key_pressed),.piano_key_sample(piano_key_sample),.piano_sample_position(piano_sample_position),
        .cmd_start(cmd_start), .cmd_next(cmd_next), .cmd_pause(cmd_pause),.auto_mode(auto_down),
        .quality_set(quality_set),.quality_value(quality_down),
        .key_rise(MODE_MENU ? key_press:((game_ui_state==3'd3 || game_ui_state==3'd2) ? key_press : 4'b0000)), .load_start(load_start), .load_sector(`M5_SONG_BG_LBA),
        .load_ready(load_ready), .write_done(write_done), .sd_initialized(sd_initialized),
        .manual_next(1'b0), .auto_enable(1'b0), .auto_tick(1'b0),
        .sd_cs(sd_ncs), .sd_sck(sd_dclk), .sd_mosi(sd_mosi), .sd_miso(sd_miso),
        .sdram_clk(sdram_clk), .ras_n(ras_n), .cas_n(cas_n), .we_n(we_n),
        .ba(ba), .address(address), .dqm(dqm), .dq(dq),
        .d0(HDMI_D0_P), .d1(HDMI_D1_P), .d2(HDMI_D2_P), .dc(HDMI_CLK_P),
        .ddc_scl(HDMI_DDC_SCL), .ddc_sda(HDMI_DDC_SDA),
        .game_ui_state(game_ui_state), .game_time_ms(),
        .display_valid(display_valid), .display_bank(),
        .write_overflow(write_overflow), .read_underflow(read_underflow),
        .protocol_error(protocol_error), .audio_overflow(audio_overflow)
    );

    reg image_written;
    always @(posedge sd_clk or negedge rst_n)
        if (!rst_n) image_written <= 1'b0;
        else if (write_done) image_written <= 1'b1;
    wire any_fault = write_overflow | read_underflow |
                     protocol_error | audio_overflow;
    reg [1:0] sd_status, load_status, write_status, display_status, fault_status;
    always @(posedge game_clk or negedge rst_n) begin
        if (!rst_n) begin
            sd_status <= 2'b00;
            load_status <= 2'b00;
            write_status <= 2'b00;
            display_status <= 2'b00;
            fault_status <= 2'b00;
        end else begin
            sd_status <= {sd_status[0], sd_initialized};
            load_status <= {load_status[0], load_issued};
            write_status <= {write_status[0], image_written};
            display_status <= {display_status[0], display_valid};
            fault_status <= {fault_status[0], any_fault};
        end
    end
    m2v_board_status #(.CUSTOM_ENABLE(1)) status_display (
        .clk(game_clk), .rst_n(rst_n),
        .sd_ready(sd_status[1]), .load_started(load_status[1]),
        .image_written(write_status[1]), .display_ready(display_status[1]),
        .fault(fault_status[1]), .ui_state(game_ui_state),.upload_status(upload_status),
        .seg_sel(seg_sel), .seg_data(seg_data)
    );
    EG_PHY_SDRAM_2M_32 memory (
        .clk(sdram_clk), .ras_n(ras_n), .cas_n(cas_n), .we_n(we_n),
        .addr(address), .ba(ba), .dq(dq), .cs_n(1'b0), .cke(1'b1),
        .dm0(dqm[0]), .dm1(dqm[1]), .dm2(dqm[2]), .dm3(dqm[3])
    );
endmodule

module m2v_board_button #(parameter integer DEBOUNCE_CYCLES=1_000_000) (
    input wire clk, rst_n, key_n,
    output reg press,
    output wire down
);
    localparam [19:0] DEBOUNCE_LAST = DEBOUNCE_CYCLES-1; // 20 ms at 50 MHz
    reg [1:0] sync_key;
    reg stable_key;
    reg [19:0] stable_count;
    assign down=!stable_key;
    always @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            sync_key <= 2'b11;
            stable_key <= 1'b1;
            stable_count <= 20'd0;
            press <= 1'b0;
        end else begin
            sync_key <= {sync_key[0], key_n};
            press <= 1'b0;
            if (sync_key[1] == stable_key) begin
                stable_count <= 20'd0;
            end else if (stable_count == DEBOUNCE_LAST) begin
                stable_count <= 20'd0;
                stable_key <= sync_key[1];
                if (!sync_key[1]) press <= 1'b1;
            end else begin
                stable_count <= stable_count + 1'b1;
            end
        end
    end
endmodule


