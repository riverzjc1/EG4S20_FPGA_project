// S4 functional integration. Clock/PLL and physical pad constraints remain
// board-adapter work; all protocol engines here are real RTL, not TB models.
module m2v_system_top #(
    parameter integer DISPLAY_ASSETS=0,EVENT_ENABLE=0,CLEAN_SELECT=0,SONG2_OP=0,SONG2_HERO=0,SONG2_OP_EVENTS=48,PIANO_ENABLE=0,MODE_MENU=0,EXTENSIONS_ENABLE=0,
    parameter integer GAME_CLK_HZ=50_000_000,
    parameter integer INTRO_MS=500,INTRO_AUDIO=0,INTRO_SAMPLES=96000,INTRO_WARMUP_MS=0,MENU_AUDIO=0,MENU_SAMPLES=768000,SFX_AUDIO=0,CORE_ANIMATION=0,
    parameter [31:0] INTRO_AUDIO_LBA=90112,INTRO_LOCAL_LBA=86016,MENU_AUDIO_LBA=106496,SONG2_LOCAL_LBA=98304,
    parameter integer BACKGROUND_ANIMATION=0,ANIMATION_FPS=2,ANIMATION_FRAMES=4,ANIMATION_LOOP=1,
    parameter [31:0] ANIMATION_LBA=16384,STATIC_LBA=4096,AUDIO_LBA=8192,
    parameter integer AUDIO_SAMPLES=1920000,SAMPLE_BITS=21,TIME_BITS=(SAMPLE_BITS>21 ? 17:16),
    parameter integer SONG2_ENABLE=0,SONG2_SAMPLES=4320000,
    parameter [31:0] SONG2_AUDIO_LBA=32768,SONG2_STATIC_LBA=24576,
    parameter integer SPI_LOW_DIV=248,
    parameter integer SDRAM_CLK_HZ=125_000_000,
    parameter integer PRACTICE=0,
    parameter integer FORMAL_MEDIA=0,
    parameter integer FORMAL_SONG=0,
    parameter integer AUTO_PLAY=0,
    parameter integer PREVIEW_MS=600,
    parameter integer M51_VISUAL=0,SONG2_FORMAL=0,COUNT_BITS=8,SCENE_VISUAL=0,DEFER_SONG_BACKGROUND=0,CUSTOM_ENABLE=0,TF_CUSTOM_ENABLE=0,LIBRARY_ENABLE=0,
    parameter integer MUSIC_VISUAL=1,THEMED_UI=0,WATCH_ENABLE=0,HYBRID_VISUAL=0,JUDGE_BOTTOM=0,
    parameter [31:0] WATCH1_LBA=65536,WATCH2_LBA=73728,LOCAL_LBA=81920,
    parameter integer LOCAL_FRAMES=60,LOCAL_SAMPLES_PER_FRAME=1600,
    parameter [23:0] CORE_COLOR=24'h26b8cc,SPECTRUM_COLOR=24'h6ef5ff,
    parameter integer BAND0_SHIFT=18,BAND1_SHIFT=16,BAND2_SHIFT=14,BAND3_SHIFT=12,
    parameter integer PEAK_SHIFT=11,VISUAL_ATTACK=2
)(
    input wire rst_n,game_clk,sd_clk,mem_clk,mem_clk_shifted,pix_clk,serial_clk,
    input wire cmd_start,cmd_next,cmd_pause,auto_mode,
    input wire quality_set,quality_value,
    input wire uart_rx,output wire uart_tx,output wire [2:0] upload_status,
    input wire [3:0] key_rise,
    input wire piano_key_valid,input wire [6:0] piano_key_note,input wire piano_key_pressed,input wire [22:0] piano_key_sample,
    output wire [22:0] piano_sample_position,
    input wire load_start,
    input wire [31:0] load_sector,
    output wire load_ready,write_done,sd_initialized,
    input wire manual_next,auto_enable,auto_tick,
    output wire sd_cs,sd_sck,sd_mosi,
    input wire sd_miso,
    output wire sdram_clk,ras_n,cas_n,we_n,
    output wire [1:0] ba,
    output wire [10:0] address,
    output wire [3:0] dqm,
    inout wire [31:0] dq,
    output wire d0,d1,d2,dc,ddc_scl,
    inout wire ddc_sda,
    output wire [2:0] game_ui_state,
    output wire [TIME_BITS-1:0] game_time_ms,
    output wire display_valid,display_bank,
    output wire write_overflow,read_underflow,protocol_error,audio_overflow
);
    reg [1:0] sd_release,pix_release,mem_release;
    always @(posedge sd_clk or negedge rst_n)
        if(!rst_n)sd_release<=0;else sd_release<={sd_release[0],1'b1};
    always @(posedge pix_clk or negedge rst_n)
        if(!rst_n)pix_release<=0;else pix_release<={pix_release[0],1'b1};
    always @(posedge mem_clk or negedge rst_n)
        if(!rst_n)mem_release<=0;else mem_release<={mem_release[0],1'b1};
    wire sd_rst_n=sd_release[1],pix_rst_n=pix_release[1],mem_rst_n=mem_release[1];
    wire sector_req,sector_valid,sector_end,raw_sector_valid,raw_sector_end,media_req;
    wire [31:0] sector_addr,media_addr;
    wire [7:0] sector_data;
    wire tf_busy_sd,tf_req,tf_recover,tf_boot_busy,tf_boot_valid,tf_boot_abort,tf_fault;
    wire [31:0] tf_addr;wire [7:0] tf_boot_data;
    wire tf_prepared,tf_committed,tf_failed,tf_idle;
    wire [31:0] library_available,library_available_play,library_available_listen,library_available_piano;
    wire [4:0] library_selected;
    wire library_ready,package_mode;
    wire [22:0] package_samples,library_samples;
    wire [31:0] library_audio_lba;
    wire [(PIANO_ENABLE ? 3:2)-1:0] library_capabilities;
    wire piano_write;wire [10:0] piano_address;wire [7:0] piano_data,piano_groups;
    wire piano_mode,piano_practice;
    wire piano_paged;
    wire piano_selected;
    generate if(PIANO_ENABLE)assign piano_selected=library_capabilities[2] && library_ready &&
        (MODE_MENU ? (game_ui_state==3 || game_ui_state==4):(game_ui_state==2 || game_ui_state>=3));
        else assign piano_selected=0;endgenerate
    wire [7:0] library_events,event_data,visual_state;
    wire [31:0] library_image_lba;
    wire event_write;wire [9:0] event_address;
    (* syn_preserve=1 *) reg [2:0] library_busy_sync;
    always @(posedge sd_clk or negedge sd_rst_n)
        if(!sd_rst_n)library_busy_sync<=7;
        else library_busy_sync<={library_busy_sync[1:0],tf_boot_busy};
    reg tf_granted,sd_flight;
    wire demo_busy;
    (* syn_preserve=1 *) reg [2:0] menu_audio_sync_sd;
    // The menu PCM FIFO keeps playing while a selected chart is parsed.
    // Refill it between chart sectors instead of resetting/pausing the song.
    // demo_busy also admits an already queued BMP/local sector ahead of audio
    // in the media arbiter, which must drain before that arbiter can advance.
    wire menu_media_refill=MODE_MENU && MENU_AUDIO && menu_audio_sync_sd[2] && demo_busy;
    generate if(LIBRARY_ENABLE)begin : library_ownership
        // Finish the media CMD17 already accepted before handing SD to the
        // chart loader. Pending media requests stay held in the existing arbiter.
        always @(posedge sd_clk or negedge sd_rst_n)
            if(!sd_rst_n)begin tf_granted<=1;sd_flight<=0;end
            else begin
                if(sector_req && sd_initialized)sd_flight<=1;
                if(raw_sector_end || tf_recover)sd_flight<=0;
                // Do not change ownership on the clock that launches CMD17.
                // This includes a request arriving while the bus was idle.
                if(!sd_flight && !sector_req)
                    tf_granted<=tf_busy_sd && !(menu_media_refill && media_req);
            end
    end else begin
        always @(*)begin tf_granted=tf_busy_sd;sd_flight=0;end
    end endgenerate
    assign sector_req=tf_granted ? tf_req:((!tf_busy_sd || menu_media_refill) ? media_req:1'b0);
    assign sector_addr=tf_granted ? tf_addr:media_addr;
    wire [7:0] media_data;
    generate if(LIBRARY_ENABLE)begin : media_input_register
        // Keep byte, valid and END aligned. Split SD ownership decode from the
        // existing 100 MHz BMP/audio consumers; TF receives the raw stream.
        reg [7:0] data_d;
        reg valid_d,end_d;
        always @(posedge sd_clk or negedge sd_rst_n)
            if(!sd_rst_n)begin data_d<=0;valid_d<=0;end_d<=0;end
            else begin data_d<=sector_data;valid_d<=raw_sector_valid && !tf_granted;end_d<=raw_sector_end && !tf_granted;end
        assign media_data=data_d;assign sector_valid=valid_d;assign sector_end=end_d;
    end else begin
        assign media_data=sector_data;
        assign sector_valid=raw_sector_valid && !tf_granted;
        assign sector_end=raw_sector_end && !tf_granted;
    end endgenerate
    generate if(LIBRARY_ENABLE && TF_CUSTOM_ENABLE && CUSTOM_ENABLE)begin : song_library
        m2v_song_library #(.CLK_HZ(GAME_CLK_HZ),.EVENT_ENABLE(EVENT_ENABLE),.PIANO_ENABLE(PIANO_ENABLE)) loader(
            .piano_write(piano_write),.piano_address(piano_address),.piano_data(piano_data),.selected_piano_groups(piano_groups),.selected_piano_paged(piano_paged),
            .selected_capabilities(library_capabilities),.selected_events(library_events),.selected_image_lba(library_image_lba),
            .event_write(event_write),.event_address(event_address),.event_data(event_data),.rst_n(rst_n),.clk(game_clk),.sd_clk(sd_clk),
            .sd_initialized(sd_initialized),.sector_data(sector_data),.sector_valid(raw_sector_valid && tf_granted),.sector_end(raw_sector_end && tf_granted),
            .sector_req(tf_req),.sector_addr(tf_addr),.busy_sd(tf_busy_sd),.sd_recover(tf_recover),
            .boot_busy(tf_boot_busy),.fault(tf_fault),.boot_data(tf_boot_data),.boot_valid(tf_boot_valid),.boot_abort(tf_boot_abort),
            .chart_prepared(tf_prepared),.chart_committed(tf_committed),.chart_failed(tf_failed),.chart_idle(tf_idle),
            .selected(library_selected),.ui_state(game_ui_state),.available(library_available),.selected_ready(library_ready),
            .available_play(library_available_play),.available_listen(library_available_listen),.available_piano(library_available_piano),
            .packet_package(package_mode),.packet_samples(package_samples),.selected_samples(library_samples),.selected_audio_lba(library_audio_lba),.load_committed());
    end else if(TF_CUSTOM_ENABLE && CUSTOM_ENABLE)begin : tf_custom
        assign piano_write=0;assign piano_address=0;assign piano_data=0;assign piano_groups=0;assign piano_paged=0;
        assign library_capabilities=3;assign library_events=0;assign library_image_lba=0;
        assign event_write=0;assign event_address=0;assign event_data=0;
        assign library_available=32'd3;assign library_available_play=32'd3;assign library_available_listen=32'd3;assign library_available_piano=0;
        assign library_ready=1;assign package_mode=0;assign package_samples=0;assign library_samples=0;assign library_audio_lba=0;
        m2v_chart_tf #(.CLK_HZ(GAME_CLK_HZ)) loader(
            .capabilities(),.event_count(),.image_count(),.event_write(),.event_address(),.event_data(),.rst_n(rst_n),.clk(game_clk),.sd_clk(sd_clk),
            .sd_initialized(sd_initialized),.sector_data(sector_data),.sector_valid(raw_sector_valid),.sector_end(raw_sector_end),
            .sector_req(tf_req),.sector_addr(tf_addr),.busy_sd(tf_busy_sd),.sd_recover(tf_recover),
            .boot_busy(tf_boot_busy),.fault(tf_fault),.boot_data(tf_boot_data),.boot_valid(tf_boot_valid),.boot_abort(tf_boot_abort),
            .chart_prepared(tf_prepared),.chart_committed(tf_committed),.chart_failed(tf_failed),.chart_idle(tf_idle),
            .load_start(1'b0),.load_package(1'b0),.header_only(1'b0),.load_slot_a(32'd0),.load_slot_b(32'd0),.packet_samples(),.record_valid(),.audio_samples(),.audio_lba());
    end else begin
        assign piano_write=0;assign piano_address=0;assign piano_data=0;assign piano_groups=0;assign piano_paged=0;
        assign tf_busy_sd=0;assign tf_req=0;assign tf_addr=0;assign tf_recover=0;
        assign tf_boot_busy=0;assign tf_boot_valid=0;assign tf_boot_abort=0;assign tf_fault=0;assign tf_boot_data=0;
        assign library_capabilities=3;assign library_events=0;assign library_image_lba=0;
        assign event_write=0;assign event_address=0;assign event_data=0;
        assign library_available=32'd3;assign library_available_play=32'd3;assign library_available_listen=32'd3;assign library_available_piano=0;
        assign library_ready=1;assign package_mode=0;assign package_samples=0;assign library_samples=0;assign library_audio_lba=0;
    end endgenerate
    wire bmp_sector_req,demo_sector_req;
    wire [31:0] bmp_sector_addr,demo_sector_addr;
    wire signed [23:0] demo_pcm;
    wire audio_take,audio_session_live,demo_underflow,audio_advance,menu_mode;
    localparam [31:0] MENU_ASSET_LBA=32'd1572864;
    localparam [31:0] MENU_MAIN_LBA=EXTENSIONS_ENABLE ? 32'd1597440:MENU_ASSET_LBA;
    wire [2:0] menu_asset_page;
    wire menu_asset_ready;
    wire menu_view=MODE_MENU && (game_ui_state==1 || game_ui_state==2);
    reg image_loaded;
    reg [2:0] loaded_game_sync;
    reg [27:0] intro_warmup;
    always @(posedge game_clk or negedge rst_n)
        if(!rst_n)begin loaded_game_sync<=0;intro_warmup<=0;end
        else begin loaded_game_sync<={loaded_game_sync[1:0],image_loaded};
            if(loaded_game_sync[2] && intro_warmup<(GAME_CLK_HZ/1000)*INTRO_WARMUP_MS)intro_warmup<=intro_warmup+1'b1;
        end
    wire intro_ready=INTRO_WARMUP_MS==0 || intro_warmup>=(GAME_CLK_HZ/1000)*INTRO_WARMUP_MS;
    wire [SAMPLE_BITS-1:0] audio_position;
    assign piano_sample_position=audio_position;
    always @(posedge sd_clk or negedge sd_rst_n)
        if(!sd_rst_n)image_loaded<=0;else if(write_done)image_loaded<=1;
    wire animation_idle,demo_primed,song_selected_game;
    reg background_song_game;
    wire song_view=game_ui_state==3 || game_ui_state==4 || game_ui_state==6 || game_ui_state==7;
    always @(posedge game_clk or negedge rst_n)
        if(!rst_n)background_song_game<=0;
        // Piano owns its score descriptor. Do not briefly request the generic
        // Song02 frame while that descriptor crosses to the SD domain.
        else if(song_view && (!MODE_MENU || !piano_mode))background_song_game<=song_selected_game;
    wire background_selection=DEFER_SONG_BACKGROUND ? background_song_game:song_selected_game;
    wire background_committed_game,background_idle_game,menu_frame_idle_game,decoder_ready;
    wire event_background_valid,event_background_sd;
    localparam OP_BG_BITS=SONG2_OP ? 5:3;
    wire [OP_BG_BITS-1:0] event_background_id,event_prepare_id;
    wire event_prepare_valid,event_prepare_due,event_due_sd,event_prefetch_sd;
    wire op_selected=SONG2_OP && library_selected==1;
    wire song1_selected=MODE_MENU && library_selected==0;
    wire gallery_selected=MODE_MENU && (library_selected==2 || library_selected==3 || library_selected==4);
    wire photo_selected=song1_selected || gallery_selected;
    wire [1:0] background_scale;
    wire [1:0] brightness_setting;
    // Staged Song01 pair at 792/793 MiB; no existing song/menu slots move.
    localparam [31:0] SONG1_STANDARD_LBA=32'd1622016,SONG1_HD_LBA=32'd1624064;
    // One HD source per static song, in adjacent 4 MiB slots after Song01.
    // Existing chart/audio banks and the dynamic Song02 plates stay in place.
    localparam [31:0] SONG3_HD_LBA=32'd1632256,SONG4_HD_LBA=32'd1640448,SONG5_HD_LBA=32'd1648640;
    wire [31:0] photo_sector=song1_selected ? SONG1_HD_LBA:library_selected==2 ? SONG3_HD_LBA:library_selected==3 ? SONG4_HD_LBA:SONG5_HD_LBA;
    wire op_first_frame_sd,op_committed_sd;
    (* syn_preserve=1 *) reg [2:0] op_first_sync;
    (* syn_preserve=1 *) reg [2:0] op_commit_sync;
    always @(posedge game_clk or negedge rst_n)
        if(!rst_n)begin op_first_sync<=0;op_commit_sync<=0;end
        else begin op_first_sync<={op_first_sync[1:0],op_first_frame_sd};op_commit_sync<={op_commit_sync[1:0],op_committed_sd};end
    wire [31:0] event_lba_sd;
    wire event_stream_ready,event_stream_ready_sd;
    wire song_take_ready=(op_selected || piano_selected || photo_selected) && song_view ? event_stream_ready:
        (!DEFER_SONG_BACKGROUND || !song_view || background_committed_game || event_stream_ready);
    // 32 bars at 90 BPM: eight bars/page. Positions are exactly sector-aligned.
    // Request each next quadrant two seconds before its first musical beat.
    wire [22:0] piano_page_position={{(23-SAMPLE_BITS){1'b0}},audio_position};
    wire [14:0] piano_page_time=piano_page_position[22:8];
    wire [1:0] piano_next_page=piano_page_time>=12000 ? 2'd3:piano_page_time>=8000 ? 2'd2:piano_page_time>=4000 ? 2'd1:2'd0;
    // Begin the paper wipe 0.4s before the next page's first note.
    wire piano_next_due=piano_next_page==0 || (piano_next_page==1 ? piano_page_time>=4300:piano_next_page==2 ? piano_page_time>=8300:piano_page_time>=12300);
    reg [1:0] piano_page;
    reg piano_page_due;
    always @(posedge game_clk or negedge rst_n)
        if(!rst_n)begin piano_page<=0;piano_page_due<=1;end
        else if(!piano_paged || !piano_selected)begin piano_page<=0;piano_page_due<=1;end
        else begin piano_page<=piano_next_page;piano_page_due<=piano_next_due;end
    generate if(EVENT_ENABLE)begin : visual_events
        // Bundled-data mailbox: payload stays fixed from request to ack.
        // Intermediate requests coalesce while a prior descriptor is crossing.
        reg [34:0] held,visible;
        reg request,ack,mailbox_pending;
        (* syn_preserve=1 *) reg [2:0] request_sync,ack_sync;
        // PC-baked PLAY/LISTEN plates share the existing BMP decoder and framebuffer.
        // 48 plates occupy reserved prefix space at 72 MiB, below the 128 MiB library.
        wire [5:0] op_art_index=event_prepare_id+((game_ui_state==6 || game_ui_state==7) ? 6'd24:6'd0);
        wire [31:0] op_sector=32'd147456+op_art_index*32'd1801;
        // Each menu BMP occupies a fixed 1 MiB slot. KEY1 only changes the
        // overlay cursor, so page navigation is the only source of menu I/O.
        wire [31:0] menu_sector=(menu_asset_page==0 || menu_asset_page==5) ? MENU_MAIN_LBA:MENU_ASSET_LBA+{18'd0,menu_asset_page,11'd0};
        wire [1:0] menu_scale=2'd1;
        wire [34:0] desired=menu_view ? {3'b111,menu_scale,menu_sector[29:0]}:
            // Bits31:30 carry the scale, stripped before SD requests.
            // Menu/score artwork stays fixed; static photos use the same HD BMP.
            (MODE_MENU && !song_view) ? held:photo_selected ? {3'b011,background_scale,photo_sector[29:0]}:piano_selected ?
            {piano_paged,(piano_paged ? piano_page_due:1'b1),1'b1,(piano_paged ? {piano_page,1'b1,library_image_lba[28:0]}:library_image_lba)}:op_selected ?
            (event_prepare_valid ? {1'b1,event_prepare_due,1'b1,op_sector}:{1'b1,34'd0}):
            (event_background_valid ? {3'b011,library_image_lba+event_background_id*32'd1801}:{3'b010,32'd0});
        reg ready_game;
        (* syn_preserve=1 *) reg [2:0] ready_sd;
        m2v_visual_events #(.BUILTIN_SCRIPT(SONG2_OP),.BACKGROUND_BITS(OP_BG_BITS),.BUILTIN_PLAY_SCRIPT(SONG2_HERO)) player(
            .builtin_script(op_selected),.prepare_accepted(event_prepare_valid && op_commit_sync[2] && ack_sync[2]==request && held[32:0]==desired[32:0]),.prepare_valid(event_prepare_valid),.prepare_id(event_prepare_id),.prepare_due(event_prepare_due),.clk(game_clk),.rst_n(rst_n),.load_busy(tf_boot_busy),.selected_ready(library_ready),
            .event_write(event_write),.event_address(event_address),.event_data(event_data),.event_count(op_selected ? SONG2_OP_EVENTS[7:0]:library_events),
            .ui_state(game_ui_state),.sample_position(audio_position),
            .background_valid(event_background_valid),.background_id(event_background_id),
            .blackout(visual_state[0]),.spectrum_mode(visual_state[2:1]),.wave(visual_state[7:3]),.executed_count());
        always @(posedge game_clk or negedge rst_n)
            if(!rst_n)begin held<=MODE_MENU ? {3'b111,2'd1,MENU_MAIN_LBA[29:0]}:35'd0;request<=0;ack_sync<=0;ready_game<=0;end
            else begin
                ack_sync<={ack_sync[1:0],ack};
                // Loading the same descriptor again is a no-op. Keep the wide
                // descriptor comparison off the 35-bit mailbox clock enable.
                if(ack_sync[2]==request)begin
                    held<=desired;
                    if(held!=desired)request<=~request;
                end
                if(!song_view)ready_game<=0;
                // A quick SELECT -> replay may still have an older background
                // load in flight. Matching the former front frame alone is not
                // sufficient: wait until the requested score is stably idle.
                else if((piano_selected || photo_selected) ? (op_commit_sync[2] && ack_sync[2]==request && held==desired && (!MODE_MENU || background_idle_game)):op_selected ? (event_prepare_valid && op_first_sync[2] && ack_sync[2]==request && held[32:0]==desired[32:0]):
                    (library_events!=0 && background_committed_game))ready_game<=1;
            end
        always @(posedge sd_clk or negedge sd_rst_n)
            if(!sd_rst_n)begin visible<=MODE_MENU ? {3'b111,2'd1,MENU_MAIN_LBA[29:0]}:35'd0;request_sync<=0;ack<=0;ready_sd<=0;mailbox_pending<=0;end
            else begin
                request_sync<={request_sync[1:0],request};ready_sd<={ready_sd[1:0],ready_game};
                // Commit status is registered from visible below. Delay receipt ACK
                // one SD cycle so its synchronized copy cannot precede that status.
                if(request_sync[2]!=ack)begin
                    if(!mailbox_pending)begin visible<=held;mailbox_pending<=1;end
                    else begin ack<=request_sync[2];mailbox_pending<=0;end
                end
            end
        assign {event_prefetch_sd,event_due_sd,event_background_sd,event_lba_sd}=visible;
        assign menu_asset_ready=menu_view && op_commit_sync[2] &&
            ack_sync[2]==request && held=={3'b111,menu_scale,menu_sector[29:0]} && menu_frame_idle_game;
        // Runtime background I/O must never stop PCM refill or sample consumption.
        assign event_stream_ready=ready_game;assign event_stream_ready_sd=ready_sd[2];
    end else begin
        assign visual_state=0;assign event_background_valid=0;assign event_background_id=0;
        assign event_prepare_valid=0;assign event_prepare_id=0;assign event_prepare_due=0;assign event_due_sd=1;assign event_prefetch_sd=0;
        assign event_background_sd=0;assign event_lba_sd=0;assign event_stream_ready=0;assign event_stream_ready_sd=0;
        assign menu_asset_ready=!MODE_MENU;
    end endgenerate
    wire audio_sector_owner;
    wire local_req,local_owner;wire [31:0] local_addr;
    wire local_visible;wire [23:0] local_rgb;
    generate if(HYBRID_VISUAL)begin : hybrid_sectors
        wire [1:0] owner;
        m2v_hybrid_sector_arbiter arbiter(.clk(sd_clk),.rst_n(sd_rst_n),
            .audio_req(demo_sector_req),.bmp_req(bmp_sector_req),.local_req(local_req),
            .audio_addr(demo_sector_addr),.bmp_addr(bmp_sector_addr),.local_addr(local_addr),
            .sector_valid(sector_valid),.sector_end(sector_end),.req(media_req),.addr(media_addr),.owner(owner));
        assign audio_sector_owner=owner==1;assign local_owner=owner==2;
    end else if(WATCH_ENABLE)begin : shared_sectors
        assign local_owner=0;
        m2v_sector_arbiter arbiter(.clk(sd_clk),.rst_n(sd_rst_n),
            .audio_req(demo_sector_req),.bmp_req(bmp_sector_req),.sector_valid(sector_valid),.sector_end(sector_end),
            .audio_addr(demo_sector_addr),.bmp_addr(bmp_sector_addr),
            .req(media_req),.addr(media_addr),.audio_owner(audio_sector_owner),.busy());
    end else begin
        assign local_owner=0;
        assign media_req=demo_busy ? demo_sector_req:bmp_sector_req;
        assign media_addr=demo_busy ? demo_sector_addr:bmp_sector_addr;
        assign audio_sector_owner=demo_busy;
    end endgenerate
    wire watch_ready;
    reg pcm_media_ready_sd;
    always @(posedge sd_clk or negedge sd_rst_n)
        if(!sd_rst_n)menu_audio_sync_sd<=0;
        else menu_audio_sync_sd<={menu_audio_sync_sd[1:0],menu_mode};
    always @(posedge sd_clk or negedge sd_rst_n)
        if(!sd_rst_n)pcm_media_ready_sd<=0;
        else pcm_media_ready_sd<=(MODE_MENU && MENU_AUDIO && menu_audio_sync_sd[2]) ||
            event_stream_ready_sd || (image_loaded && (watch_ready || (load_ready && animation_idle)));
    generate if(FORMAL_MEDIA)begin : formal_media
        m2v_demo_audio #(.DYNAMIC_AUDIO(LIBRARY_ENABLE),.MENU_ENABLE(MENU_AUDIO),.MENU_SAMPLES(MENU_SAMPLES),.MENU_FIRST_SECTOR(MENU_AUDIO_LBA),.INTRO_ENABLE(INTRO_AUDIO),.INTRO_FIRST_SECTOR(INTRO_AUDIO_LBA),.INTRO_SAMPLES(INTRO_SAMPLES),.FIRST_SECTOR(AUDIO_LBA),.SAMPLE_COUNT(AUDIO_SAMPLES),.SAMPLE_BITS(SAMPLE_BITS),.SONG2_ENABLE(SONG2_ENABLE),.SONG2_FIRST_SECTOR(SONG2_AUDIO_LBA),.SONG2_SAMPLES(SONG2_SAMPLES)) audio(.rst_n(rst_n),.sd_clk(sd_clk),.game_clk(game_clk),.intro_mode(game_ui_state==0),.menu_mode(menu_mode),
            .dynamic_enable(LIBRARY_ENABLE && library_selected>=2 && library_selected<20 && library_ready),.dynamic_lba(library_audio_lba+((piano_mode && piano_practice && !piano_paged) ? {17'd0,library_samples[22:8]}:32'd0)),.dynamic_samples(library_samples),.session_live(audio_session_live),.song_select(song_selected_game),.media_ready(pcm_media_ready_sd),.take(audio_take && song_take_ready && (game_ui_state!=0 || intro_ready) && (!(BACKGROUND_ANIMATION || SONG2_ENABLE) || demo_primed)),.primed(demo_primed),
            .sector_req(demo_sector_req),.sector_addr(demo_sector_addr),
            .sector_data(media_data),.sector_valid(sector_valid && audio_sector_owner),.sector_end(sector_end && audio_sector_owner),
            .busy(demo_busy),.pcm(demo_pcm),.sample_position(audio_position),.sample_advance(audio_advance),.underflow(demo_underflow));
    end else begin : test_media
        assign demo_sector_req=0;assign demo_sector_addr=0;assign demo_busy=0;
        assign demo_primed=1;assign demo_pcm=0;assign demo_underflow=0;assign audio_position=0;assign audio_advance=0;
    end endgenerate
    reg [1:0] tf_sd_release;
    always @(posedge sd_clk or negedge sd_rst_n)
        if(!sd_rst_n)tf_sd_release<=0;
        else if(tf_recover)tf_sd_release<=0;
        else tf_sd_release<={tf_sd_release[0],1'b1};
    sd_card_top #(.SPI_LOW_SPEED_DIV(SPI_LOW_DIV),.SPI_HIGH_SPEED_DIV(0)) sd (
        .clk(sd_clk),.rst(!sd_rst_n || tf_recover || !tf_sd_release[1]),.SD_nCS(sd_cs),.SD_DCLK(sd_sck),.SD_MOSI(sd_mosi),.SD_MISO(sd_miso),
        .sd_init_done(sd_initialized),.sd_sec_read(sector_req),.sd_sec_read_addr(sector_addr),
        .sd_sec_read_data(sector_data),.sd_sec_read_data_valid(raw_sector_valid),.sd_sec_read_end(raw_sector_end),
        .sd_sec_write(1'b0),.sd_sec_write_addr(32'd0),.sd_sec_write_data(8'd0),.sd_sec_write_data_req(),.sd_sec_write_end());
    wire write_req,write_ack,write_valid;
    wire [23:0] write_rgb;
    wire animation_load;
    wire [31:0] animation_sector;
    wire animation_switch,extension_switch;
    generate if(BACKGROUND_ANIMATION || SONG2_ENABLE || WATCH_ENABLE)begin : animated_background
        // Cross registered mode flags; no multi-bit ui_state sampling across CDC.
        reg title_mode,watch_mode,pause_mode;
        reg [14:0] watch_samples;
        reg watch_tick_toggle;
        always @(posedge game_clk or negedge rst_n)
            if(!rst_n)begin watch_samples<=0;watch_tick_toggle<=0;end
            else if(!watch_mode)begin watch_samples<=0;watch_tick_toggle<=0;end
            else if(audio_advance)begin
                if(watch_samples==23999)begin watch_samples<=0;watch_tick_toggle<=~watch_tick_toggle;end
                else watch_samples<=watch_samples+1'b1;
            end
        always @(posedge game_clk or negedge rst_n)
            if(!rst_n)begin title_mode<=0;watch_mode<=0;pause_mode<=0;end
            else begin title_mode<=game_ui_state==1;watch_mode<=WATCH_ENABLE && (game_ui_state==6 || game_ui_state==7);pause_mode<=game_ui_state==7 || (op_selected && game_ui_state==4);end
        reg [2:0] title_sync,bank_sync,valid_sync,live_sync,song_sync,watch_sync,pause_sync,watch_tick_sync,primed_sync;
        reg watch_ready_reg;
        (* syn_preserve=1 *) reg committed_song;
        reg scene_ready_sd,menu_frame_ready_sd;
        (* syn_preserve=1 *) reg [2:0] committed_sync,ready_sync;
        (* syn_preserve=1 *) reg [2:0] menu_frame_ready_sync;
        always @(posedge sd_clk or negedge sd_rst_n)
            if(!sd_rst_n)begin committed_song<=0;scene_ready_sd<=0;menu_frame_ready_sd<=0;end
            else begin scene_ready_sd<=image_loaded && animation_idle && load_ready;
                // Reading a newly selected chart does not invalidate the
                // already displayed menu page. Confirm still checks chart ready.
                menu_frame_ready_sd<=image_loaded && animation_idle && decoder_ready;
                if(image_loaded && animation_idle && load_ready)committed_song<=song_sync[2];end
        always @(posedge game_clk or negedge rst_n)
            if(!rst_n)begin committed_sync<=0;ready_sync<=0;menu_frame_ready_sync<=0;end
            else begin committed_sync<={committed_sync[1:0],committed_song};ready_sync<={ready_sync[1:0],scene_ready_sd};
                menu_frame_ready_sync<={menu_frame_ready_sync[1:0],menu_frame_ready_sd};end
        assign background_committed_game=ready_sync[2] && committed_sync[2]==song_selected_game;
        assign background_idle_game=ready_sync[2];
        assign menu_frame_idle_game=menu_frame_ready_sync[2];
        assign watch_ready=watch_ready_reg;
        always @(posedge sd_clk or negedge sd_rst_n)
            if(!sd_rst_n)watch_ready_reg<=0;
            else if(!watch_sync[2])watch_ready_reg<=0;
            else if(animation_idle && load_ready && image_loaded)watch_ready_reg<=1;
        always @(posedge sd_clk or negedge sd_rst_n)
            if(!sd_rst_n)begin title_sync<=0;bank_sync<=0;valid_sync<=0;live_sync<=0;song_sync<=0;watch_sync<=0;pause_sync<=0;watch_tick_sync<=0;primed_sync<=0;end
            else begin
                title_sync<={title_sync[1:0],title_mode};song_sync<={song_sync[1:0],background_selection};
                live_sync<={live_sync[1:0],audio_session_live};
                watch_sync<={watch_sync[1:0],watch_mode};pause_sync<={pause_sync[1:0],pause_mode};
                watch_tick_sync<={watch_tick_sync[1:0],watch_tick_toggle};primed_sync<={primed_sync[1:0],demo_primed};
                bank_sync<={bank_sync[1:0],display_bank};valid_sync<={valid_sync[1:0],display_valid};
            end
        wire active=!M51_VISUAL && ((BACKGROUND_ANIMATION && title_sync[2] && !live_sync[2]) || (watch_ready_reg && primed_sync[2]));
        wire tick,request_toggle;
        m2v_animation_clock #(.CLK_HZ(100000000),.FPS(ANIMATION_FPS)) deadlines(
            .clk(sd_clk),.rst_n(sd_rst_n),.enable(active && valid_sync[2]),.paused(1'b0),.sample_position(21'd0),.tick(tick));
        wire [31:0] committed_plate;wire committed_plate_valid,background_failed;
        // Preserve parallel two-bit matches and their balanced reductions.
        (* keep = "true" *) wire [15:0] op_plate_matches_pair;
        (* keep = "true" *) wire [3:0] op_plate_matches_byte;
        genvar op_plate_matches_i;
        for(op_plate_matches_i=0;op_plate_matches_i<16;op_plate_matches_i=op_plate_matches_i+1)begin : op_plate_matches_pairs
            assign op_plate_matches_pair[op_plate_matches_i]=committed_plate[op_plate_matches_i*2+:2]==event_lba_sd[op_plate_matches_i*2+:2];
        end
        for(op_plate_matches_i=0;op_plate_matches_i<4;op_plate_matches_i=op_plate_matches_i+1)begin : op_plate_matches_bytes
            assign op_plate_matches_byte[op_plate_matches_i]=&op_plate_matches_pair[op_plate_matches_i*4+:4];
        end
        wire op_plate_matches=&op_plate_matches_byte;
        wire op_first_matches=(committed_plate==32'd147456 && event_lba_sd==32'd147456) ||
            (committed_plate==32'd190680 && event_lba_sd==32'd190680);
        // Register comparison results before the single-bit CDC synchronizers.
        reg op_commit_q,op_first_q;
        always @(posedge sd_clk or negedge sd_rst_n)
            if(!sd_rst_n)begin op_commit_q<=0;op_first_q<=0;end
            else begin
                op_commit_q<=committed_plate_valid && event_background_sd && op_plate_matches && (!MODE_MENU || !background_failed);
                op_first_q<=SONG2_OP && committed_plate_valid && event_background_sd && op_first_matches;
            end
        assign op_committed_sd=op_commit_q;
        assign op_first_frame_sd=op_first_q;
        // Keep the descriptor mux out of the 100MHz loader control path.
        // Register address and ownership flags together; this adds 10ns to
        // descriptor delivery, while frame publication still waits for ack.
        reg [31:0] static_sector_q;
        reg event_background_q,event_due_q,event_prefetch_q;
        always @(posedge sd_clk or negedge sd_rst_n)
            if(!sd_rst_n)begin static_sector_q<=MODE_MENU ? {2'd1,MENU_MAIN_LBA[29:0]}:STATIC_LBA;event_background_q<=MODE_MENU!=0;event_due_q<=1;event_prefetch_q<=MODE_MENU!=0;end
            else begin
                static_sector_q<=event_background_sd ? event_lba_sd:(SONG2_ENABLE && song_sync[2]) ? SONG2_STATIC_LBA:STATIC_LBA;
                event_background_q<=event_background_sd;event_due_q<=event_due_sd;event_prefetch_q<=event_prefetch_sd;
            end
        m2v_animation_loader #(.DEADLINE_STATIC(SONG2_OP || MODE_MENU),.STATIC_SECTOR(MODE_MENU ? {2'd1,MENU_MAIN_LBA[29:0]}:STATIC_LBA),.FIRST_SECTOR(ANIMATION_LBA),
            .FRAME_COUNT(ANIMATION_FRAMES),.LOOP(ANIMATION_LOOP),.DYNAMIC_STATIC(SONG2_ENABLE || EVENT_ENABLE),.DYNAMIC_SEQUENCE(WATCH_ENABLE)) u_sequence(
            .clk(sd_clk),.rst_n(sd_rst_n),.enable(active && !event_background_q),.paused(pause_sync[2] && !(MODE_MENU && event_background_q && !event_prefetch_q)),.tick(watch_sync[2] ? (watch_tick_sync[2]!=watch_tick_sync[1]):tick),
            .static_due(!event_background_q || event_due_q),.static_prefetch(event_prefetch_q),.committed_sector(committed_plate),.committed_valid(committed_plate_valid),
            .sequence_sector(watch_sync[2] ? (song_sync[2] ? WATCH2_LBA:WATCH1_LBA):ANIMATION_LBA),
            .static_sector(static_sector_q),.decoder_ready(load_ready),.write_started(write_req),.write_done(write_done),
            .display_valid(valid_sync[2]),.display_bank(bank_sync[2]),
            .load_start(animation_load),.load_sector(animation_sector),.switch_toggle(request_toggle),
            .idle(animation_idle),.current_frame(),.late_ticks(),.failed(background_failed),.state_debug());
        reg [2:0] request_sync;
        reg request_seen;
        always @(posedge pix_clk or negedge pix_rst_n)
            if(!pix_rst_n)begin request_sync<=0;request_seen<=0;end
            else begin request_sync<={request_sync[1:0],request_toggle};request_seen<=request_sync[2];end
        assign animation_switch=request_sync[2]!=request_seen;
    end else begin : static_background
        assign op_first_frame_sd=0;
        assign op_committed_sd=0;
        assign watch_ready=0;assign background_committed_game=1;assign background_idle_game=1;assign menu_frame_idle_game=1;
        assign animation_load=0;assign animation_sector=0;assign animation_switch=0;assign animation_idle=1;
    end endgenerate
    // Board boot request is one-shot: defer it until TF restore/recovery ends.
    assign load_ready=decoder_ready && !tf_busy_sd && (!LIBRARY_ENABLE || !library_busy_sync[2]);
    bmp_read #(.ENABLE_SCAN(0),.ALLOW_QUAD(MODE_MENU && PIANO_ENABLE),.ALLOW_ZOOM(MODE_MENU),.ALLOW_DOWNSCALE2(EXTENSIONS_ENABLE),.ALLOW_INDEXED8(SONG2_HERO)) decoder(.clk(sd_clk),.rst(!sd_rst_n),.ready(decoder_ready),
        .scan_start(1'b0),.scan_start_sector(32'd0),.scan_max_sector(32'd0),.scan_target_count(3'd1),
        .scan_done(),.scan_found_valid(),.scan_found_sector(),.scan_found_total(),.state_code(),
        .load_start(load_start || animation_load),.background_scale(MODE_MENU && animation_load ? animation_sector[31:30]:2'd1),
        .score_quad(MODE_MENU && animation_load && animation_sector[29]),
        .load_sector(animation_load ? (MODE_MENU ? {3'b0,animation_sector[28:0]}:animation_sector):MODE_MENU ? MENU_MAIN_LBA:load_sector),.sd_init_done(sd_initialized && !tf_busy_sd),.bmp_width(16'd640),.bmp_height(16'd480),
        .write_req(write_req),.write_req_ack(write_ack),.sd_sec_read(bmp_sector_req),.sd_sec_read_addr(bmp_sector_addr),
        .sd_sec_read_data(media_data),.sd_sec_read_data_valid(sector_valid && !audio_sector_owner && !local_owner),.sd_sec_read_end(sector_end && !audio_sector_owner && !local_owner),
        .bmp_data_wr_en(write_valid),.bmp_data(write_rgb));
    wire hs,vs,de;
    color_bar timing(.clk(pix_clk),.rst(!pix_rst_n),.hs(hs),.vs(vs),.de(de),.rgb_r(),.rgb_g(),.rgb_b());
    reg vs_d,de_d,vs_aligned;
    reg [9:0] x,y,pixel_x,pixel_y;
    wire frame_start=vs_d && !vs;
    always @(posedge pix_clk or negedge pix_rst_n)begin
        if(!pix_rst_n)begin vs_d<=1;de_d<=0;vs_aligned<=0;x<=0;y<=0;pixel_x<=0;pixel_y<=0;end
        else begin
            vs_d<=vs;vs_aligned<=vs;de_d<=de;
            if(frame_start)begin x<=0;y<=0;end
            if(de)begin
                pixel_x<=x;pixel_y<=y;
                if(x==639)begin x<=0;y<=y+1'b1;end else x<=x+1'b1;
            end
        end
    end
    generate if(HYBRID_VISUAL)begin : hybrid_visual
        reg active,paused;
        reg background_ready_sd;
        reg [2:0] background_ready_game;
        always @(posedge sd_clk or negedge sd_rst_n)
            if(!sd_rst_n)background_ready_sd<=0;
            else background_ready_sd<=image_loaded && load_ready && animation_idle;
        always @(posedge game_clk or negedge rst_n)
            if(!rst_n)background_ready_game<=0;
            else background_ready_game<={background_ready_game[1:0],background_ready_sd};
        always @(posedge game_clk or negedge rst_n)
            if(!rst_n)begin active<=0;paused<=0;end
            else begin active<=!op_selected && !piano_mode && (!CORE_ANIMATION || (background_ready_game[2] && song_take_ready)) && ((INTRO_AUDIO && game_ui_state==0) || ((CORE_ANIMATION || !song_selected_game) && (game_ui_state==3 || game_ui_state==4 || (M51_VISUAL && (game_ui_state==6 || game_ui_state==7)))));paused<=game_ui_state==4 || game_ui_state==7;end
        m2v_local_animation #(.CORE_PROFILE(CORE_ANIMATION),.SONG2_LBA(SONG2_LOCAL_LBA),.INTRO_PROFILE(INTRO_AUDIO),.INTRO_LBA(INTRO_LOCAL_LBA),.FRAMES(LOCAL_FRAMES),.FIRST_LBA(LOCAL_LBA),.SAMPLES_PER_FRAME(LOCAL_SAMPLES_PER_FRAME)) local_layer(.rst_n(rst_n),.game_clk(game_clk),.sd_clk(sd_clk),.pix_clk(pix_clk),.intro_mode(game_ui_state==0),.song_select(song_selected_game),
            .active(active),.paused(paused),.sample_advance(audio_advance),.sample_position({{(23-SAMPLE_BITS){1'b0}},audio_position}),
            .frame_start(frame_start),.scan_x(x),.scan_y(y),
            .sector_req(local_req),.sector_addr(local_addr),.sector_valid(sector_valid && local_owner),
            .sector_end(sector_end && local_owner),.sector_data(media_data),.visible(local_visible),.rgb(local_rgb),
            .loaded_frames(),.rejected_frames(),.late_frames(),.displayed_frame());
    end else begin
        assign local_req=0;assign local_addr=0;assign local_visible=0;assign local_rgb=0;
    end endgenerate
    wire [23:0] background_rgb;
    wire pixel_valid,init_done,refresh_busy,controller_busy;
    wire app_wr_en,app_rd_en,app_ref_req,rd_valid;
    wire [20:0] app_wr_addr,app_rd_addr;
    wire [31:0] app_wr_data,rd_data;
    wire [3:0] app_wr_dm;
    m2v_sdram_framebuffer #(.ALLOW_BACK_REWRITE(SONG2_OP),.SDRAM_CLK_HZ(SDRAM_CLK_HZ)) framebuffer(.rst_n(rst_n),.write_clk(sd_clk),.mem_clk(mem_clk),.pix_clk(pix_clk),
        .write_req(write_req),.write_req_ack(write_ack),.write_valid(write_valid),.write_rgb(write_rgb),.write_done(write_done),
        .pix_frame_start(frame_start),.pix_de(de),.manual_next(manual_next || extension_switch),.auto_enable(auto_enable),.auto_tick(auto_tick),
        .pixel_rgb(background_rgb),.pixel_valid(pixel_valid),.display_valid(display_valid),.display_bank(display_bank),
        .init_done(init_done),.refresh_busy(refresh_busy),.sdr_busy(controller_busy),
        .app_wr_en(app_wr_en),.app_wr_addr(app_wr_addr),.app_wr_data(app_wr_data),.app_wr_dm(app_wr_dm),
        .app_rd_en(app_rd_en),.app_rd_addr(app_rd_addr),.app_ref_req(app_ref_req),.rd_valid(rd_valid),.rd_data(rd_data),
        .write_overflow(write_overflow),.read_underflow(read_underflow),.protocol_error(protocol_error));
    sdr_as_ram #(.self_refresh_open(0)) controller(.Sdr_clk(mem_clk),.Sdr_clk_sft(mem_clk_shifted),.Rst(!mem_rst_n),
        .Sdr_init_done(init_done),.Sdr_init_ref_vld(refresh_busy),.Sdr_busy(controller_busy),.App_ref_req(app_ref_req),
        .App_wr_en(app_wr_en),.App_wr_addr(app_wr_addr),.App_wr_dm(app_wr_dm),.App_wr_din(app_wr_data),
        .App_rd_en(app_rd_en),.App_rd_addr(app_rd_addr),.Sdr_rd_en(rd_valid),.Sdr_rd_dout(rd_data),
        .SDRAM_CLK(sdram_clk),.SDR_RAS(ras_n),.SDR_CAS(cas_n),.SDR_WE(we_n),.SDR_BA(ba),.SDR_ADDR(address),.SDR_DM(dqm),.SDR_DQ(dq));
    wire [23:0] rgb,pcm_left,pcm_right;
    wire [23:0] extension_rgb;
    generate if(EXTENSIONS_ENABLE)begin : display_extensions
        m2v_display_extensions #(.INPUT_SETTINGS(MODE_MENU),.PAGE_TRANSITIONS(MODE_MENU && PIANO_ENABLE)) effects(.rst_n(rst_n),.game_clk(game_clk),.pix_clk(pix_clk),.frame_start(frame_start),
            .ui_state(game_ui_state),.song2(op_selected),.key4(key_rise[3]),
            .brightness_setting(brightness_setting),
            .page_fade_enable(piano_paged && piano_selected && piano_mode),
            .page_index(piano_page),
            .sample_valid(audio_advance),.sample(demo_pcm[23:8]),.pixel_x(pixel_x),.pixel_y(pixel_y),.rgb(rgb),
            .switch_request(animation_switch),.display_valid(display_valid),.display_bank(display_bank),
            .switch_commit(extension_switch),.pixel_rgb(extension_rgb));
    end else begin
        assign extension_switch=animation_switch;assign extension_rgb=rgb;
    end endgenerate
    wire pcm_valid;
    m2v_game_scene #(.MODE_MENU(MODE_MENU),.PIANO_ENABLE(PIANO_ENABLE),.SONG2_OP(SONG2_OP),.SONG2_HERO(SONG2_HERO),.EVENT_ENABLE(EVENT_ENABLE),.CLEAN_SELECT(CLEAN_SELECT),.DISPLAY_ASSETS(DISPLAY_ASSETS),.LIBRARY_ENABLE(LIBRARY_ENABLE),.TF_CUSTOM_ENABLE(TF_CUSTOM_ENABLE),.CUSTOM_ENABLE(CUSTOM_ENABLE),.MENU_AUDIO(MENU_AUDIO),.MENU_SAMPLES(MENU_SAMPLES),.SFX_AUDIO(SFX_AUDIO),.INTRO_AUDIO(INTRO_AUDIO),.INTRO_SAMPLES(INTRO_SAMPLES),.COUNT_BITS(COUNT_BITS),.SONG2_FORMAL(SONG2_FORMAL),.SCENE_VISUAL(SCENE_VISUAL),.M51_VISUAL(M51_VISUAL),.JUDGE_BOTTOM(JUDGE_BOTTOM),.THEMED_UI(THEMED_UI),.WATCH_ENABLE(WATCH_ENABLE),.GAME_CLK_HZ(GAME_CLK_HZ),.LIFECYCLE(1),.INTRO_MS(INTRO_MS),.AUDIO_SAMPLES(AUDIO_SAMPLES),.SAMPLE_BITS(SAMPLE_BITS),.TIME_BITS(TIME_BITS),.SONG2_ENABLE(SONG2_ENABLE),.SONG2_SAMPLES(SONG2_SAMPLES),.PRACTICE(PRACTICE),.EXTERNAL_PCM(FORMAL_MEDIA),.FORMAL_SONG(FORMAL_SONG),.AUTO_PLAY(AUTO_PLAY),.PREVIEW_MS(PREVIEW_MS),.MUSIC_VISUAL(MUSIC_VISUAL),
        .CORE_COLOR(CORE_COLOR),.SPECTRUM_COLOR(SPECTRUM_COLOR),
        .BAND0_SHIFT(BAND0_SHIFT),.BAND1_SHIFT(BAND1_SHIFT),.BAND2_SHIFT(BAND2_SHIFT),.BAND3_SHIFT(BAND3_SHIFT),
        .PEAK_SHIFT(PEAK_SHIFT),.VISUAL_ATTACK(VISUAL_ATTACK)) scene(
        .rst_n(rst_n),.game_clk(game_clk),.pix_clk(pix_clk),.enable(1'b0),.key_rise(key_rise),.auto_mode(auto_mode),
        .uart_rx(uart_rx),.uart_tx(uart_tx),.upload_status(upload_status),
        .tf_boot_busy(tf_boot_busy),.tf_boot_valid(tf_boot_valid),.tf_boot_abort(tf_boot_abort),.tf_fault(tf_fault),.tf_boot_data(tf_boot_data),
        .tf_prepared(tf_prepared),.tf_committed(tf_committed),.tf_failed(tf_failed),.tf_idle(tf_idle),
        .library_available(library_available),.library_ready(library_ready && !tf_boot_busy),
        .library_available_play(library_available_play),.library_available_listen(library_available_listen),.library_available_piano(library_available_piano),
        .library_capabilities(library_capabilities),.visual_state(gallery_selected ? {5'd0,visual_state[2:1],1'b0}:visual_state),
        .package_mode(package_mode),.package_packet_samples(package_samples),.library_samples(library_samples),.library_selected(library_selected),
        .cmd_start(cmd_start),.cmd_next(cmd_next),.cmd_pause(cmd_pause),.pix_frame_start(frame_start),
        .pixel_x(pixel_x),.pixel_y(pixel_y),.background_rgb(local_visible ? local_rgb:(pixel_valid ? background_rgb:24'd0)),
        .audio_position(audio_position),.audio_advance(audio_advance),.demo_pcm(demo_pcm),.audio_take(audio_take),.audio_session_live(audio_session_live),.menu_mode(menu_mode),
        .pixel_rgb(rgb),.pcm_valid(pcm_valid),.pcm_left(pcm_left),.pcm_right(pcm_right),
        .game_time_ms(game_time_ms),.game_ui_state(game_ui_state),.selected_song(song_selected_game),
        .piano_mode(piano_mode),.piano_practice(piano_practice),
        .menu_asset_page(menu_asset_page),.menu_asset_ready(menu_asset_ready),
        .brightness_setting(brightness_setting),.background_scale(background_scale),
        .quality_set(quality_set),.quality_value(quality_value),
        .piano_write(piano_write),.piano_address(piano_address),.piano_data(piano_data),.piano_groups(piano_groups),
        .piano_key_valid(piano_key_valid),.piano_key_note(piano_key_note),.piano_key_pressed(piano_key_pressed),.piano_key_sample(piano_key_sample));
    wire audio_valid;
    wire [23:0] audio_left,audio_right;
    wire cdc_overflow;
    assign audio_overflow=cdc_overflow | demo_underflow;
    m2v_pcm_cdc audio_cdc(.rst_n(rst_n),.src_clk(game_clk),.dst_clk(pix_clk),
        .src_valid(pcm_valid),.src_left(pcm_left),.src_right(pcm_right),
        .dst_valid(audio_valid),.dst_left(audio_left),.dst_right(audio_right),.overflow(cdc_overflow));
    wire [9:0] c0,c1,c2,cc;
    wire locked,axis_user,axis_valid,axis_last,axis_ready;
    wire [23:0] axis_data;
    reg [3:0] asset_de,asset_vs;
    always @(posedge pix_clk or negedge pix_rst_n)
        if(!pix_rst_n)begin asset_de<=0;asset_vs<=0;end
        else begin asset_de<={asset_de[2:0],de_d};asset_vs<={asset_vs[2:0],vs_aligned};end
    reg [2:0] effect_de,effect_vs;
    always @(posedge pix_clk or negedge pix_rst_n)
        if(!pix_rst_n)begin effect_de<=0;effect_vs<=0;end
        else begin effect_de<={effect_de[1:0],DISPLAY_ASSETS ? asset_de[3]:de_d};effect_vs<={effect_vs[1:0],DISPLAY_ASSETS ? asset_vs[3]:vs_aligned};end
    m2v_hdmi_output hdmi(.rst_n(pix_rst_n),.pix_clk(pix_clk),.serial_clk(serial_clk),.vs(EXTENSIONS_ENABLE ? effect_vs[2]:DISPLAY_ASSETS ? asset_vs[3]:vs_aligned),.de(EXTENSIONS_ENABLE ? effect_de[2]:DISPLAY_ASSETS ? asset_de[3]:de_d),.rgb(extension_rgb),
        .audio_valid(audio_valid),.audio_left(audio_left),.audio_right(audio_right),
        .d0(d0),.d1(d1),.d2(d2),.dc(dc),.c0(c0),.c1(c1),.c2(c2),.cc(cc),.locked(locked),
        .ddc_scl(ddc_scl),.ddc_sda(ddc_sda),.axis_user(axis_user),.axis_valid(axis_valid),
        .axis_last(axis_last),.axis_ready(axis_ready),.axis_data(axis_data));
endmodule
