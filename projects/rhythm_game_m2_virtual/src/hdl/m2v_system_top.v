// S4 functional integration. Clock/PLL and physical pad constraints remain
// board-adapter work; all protocol engines here are real RTL, not TB models.
module m2v_system_top #(
    parameter integer GAME_CLK_HZ=50_000_000,
    parameter integer INTRO_MS=500,
    parameter integer SPI_LOW_DIV=248,
    parameter integer SDRAM_CLK_HZ=125_000_000,
    parameter integer PRACTICE=0,
    parameter integer FORMAL_MEDIA=0,
    parameter integer FORMAL_SONG=0,
    parameter integer AUTO_PLAY=0,
    parameter integer PREVIEW_MS=600,
    parameter integer MUSIC_VISUAL=1,
    parameter [23:0] CORE_COLOR=24'h26b8cc,SPECTRUM_COLOR=24'h6ef5ff,
    parameter integer BAND0_SHIFT=18,BAND1_SHIFT=16,BAND2_SHIFT=14,BAND3_SHIFT=12,
    parameter integer PEAK_SHIFT=11,VISUAL_ATTACK=2
)(
    input wire rst_n,game_clk,sd_clk,mem_clk,mem_clk_shifted,pix_clk,serial_clk,
    input wire cmd_start,cmd_next,cmd_pause,auto_mode,
    input wire [3:0] key_rise,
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
    output wire [15:0] game_time_ms,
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
    wire sector_req,sector_valid,sector_end;
    wire [31:0] sector_addr;
    wire [7:0] sector_data;
    wire bmp_sector_req,demo_sector_req,demo_busy;
    wire [31:0] bmp_sector_addr,demo_sector_addr;
    wire signed [23:0] demo_pcm;
    wire audio_take,audio_session_live,demo_underflow,audio_advance;
    wire [20:0] audio_position;
    reg image_loaded;
    always @(posedge sd_clk or negedge sd_rst_n)
        if(!sd_rst_n)image_loaded<=0;else if(write_done)image_loaded<=1;
    assign sector_req=demo_busy ? demo_sector_req:bmp_sector_req;
    assign sector_addr=demo_busy ? demo_sector_addr:bmp_sector_addr;
    generate if(FORMAL_MEDIA)begin : formal_media
        m2v_demo_audio audio(.rst_n(rst_n),.sd_clk(sd_clk),.game_clk(game_clk),
            .session_live(audio_session_live),.media_ready(image_loaded && load_ready),.take(audio_take),
            .sector_req(demo_sector_req),.sector_addr(demo_sector_addr),
            .sector_data(sector_data),.sector_valid(sector_valid && demo_busy),.sector_end(sector_end && demo_busy),
            .busy(demo_busy),.pcm(demo_pcm),.sample_position(audio_position),.sample_advance(audio_advance),.underflow(demo_underflow));
    end else begin : test_media
        assign demo_sector_req=0;assign demo_sector_addr=0;assign demo_busy=0;
        assign demo_pcm=0;assign demo_underflow=0;assign audio_position=0;assign audio_advance=0;
    end endgenerate
    sd_card_top #(.SPI_LOW_SPEED_DIV(SPI_LOW_DIV),.SPI_HIGH_SPEED_DIV(0)) sd (
        .clk(sd_clk),.rst(!sd_rst_n),.SD_nCS(sd_cs),.SD_DCLK(sd_sck),.SD_MOSI(sd_mosi),.SD_MISO(sd_miso),
        .sd_init_done(sd_initialized),.sd_sec_read(sector_req),.sd_sec_read_addr(sector_addr),
        .sd_sec_read_data(sector_data),.sd_sec_read_data_valid(sector_valid),.sd_sec_read_end(sector_end),
        .sd_sec_write(1'b0),.sd_sec_write_addr(32'd0),.sd_sec_write_data(8'd0),.sd_sec_write_data_req(),.sd_sec_write_end());
    wire write_req,write_ack,write_valid;
    wire [23:0] write_rgb;
    bmp_read decoder(.clk(sd_clk),.rst(!sd_rst_n),.ready(load_ready),
        .scan_start(1'b0),.scan_start_sector(32'd0),.scan_max_sector(32'd0),.scan_target_count(3'd1),
        .scan_done(),.scan_found_valid(),.scan_found_sector(),.scan_found_total(),.state_code(),
        .load_start(load_start),.load_sector(load_sector),.sd_init_done(sd_initialized),.bmp_width(16'd640),.bmp_height(16'd480),
        .write_req(write_req),.write_req_ack(write_ack),.sd_sec_read(bmp_sector_req),.sd_sec_read_addr(bmp_sector_addr),
        .sd_sec_read_data(sector_data),.sd_sec_read_data_valid(sector_valid && !demo_busy),.sd_sec_read_end(sector_end && !demo_busy),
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
    wire [23:0] background_rgb;
    wire pixel_valid,init_done,refresh_busy,controller_busy;
    wire app_wr_en,app_rd_en,app_ref_req,rd_valid;
    wire [20:0] app_wr_addr,app_rd_addr;
    wire [31:0] app_wr_data,rd_data;
    wire [3:0] app_wr_dm;
    m2v_sdram_framebuffer #(.SDRAM_CLK_HZ(SDRAM_CLK_HZ)) framebuffer(.rst_n(rst_n),.write_clk(sd_clk),.mem_clk(mem_clk),.pix_clk(pix_clk),
        .write_req(write_req),.write_req_ack(write_ack),.write_valid(write_valid),.write_rgb(write_rgb),.write_done(write_done),
        .pix_frame_start(frame_start),.pix_de(de),.manual_next(manual_next),.auto_enable(auto_enable),.auto_tick(auto_tick),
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
    wire pcm_valid;
    m2v_game_scene #(.GAME_CLK_HZ(GAME_CLK_HZ),.LIFECYCLE(1),.INTRO_MS(INTRO_MS),.PRACTICE(PRACTICE),.EXTERNAL_PCM(FORMAL_MEDIA),.FORMAL_SONG(FORMAL_SONG),.AUTO_PLAY(AUTO_PLAY),.PREVIEW_MS(PREVIEW_MS),.MUSIC_VISUAL(MUSIC_VISUAL),
        .CORE_COLOR(CORE_COLOR),.SPECTRUM_COLOR(SPECTRUM_COLOR),
        .BAND0_SHIFT(BAND0_SHIFT),.BAND1_SHIFT(BAND1_SHIFT),.BAND2_SHIFT(BAND2_SHIFT),.BAND3_SHIFT(BAND3_SHIFT),
        .PEAK_SHIFT(PEAK_SHIFT),.VISUAL_ATTACK(VISUAL_ATTACK)) scene(
        .rst_n(rst_n),.game_clk(game_clk),.pix_clk(pix_clk),.enable(1'b0),.key_rise(key_rise),.auto_mode(auto_mode),
        .cmd_start(cmd_start),.cmd_next(cmd_next),.cmd_pause(cmd_pause),.pix_frame_start(frame_start),
        .pixel_x(pixel_x),.pixel_y(pixel_y),.background_rgb(pixel_valid ? background_rgb:24'd0),
        .audio_position(audio_position),.audio_advance(audio_advance),.demo_pcm(demo_pcm),.audio_take(audio_take),.audio_session_live(audio_session_live),
        .pixel_rgb(rgb),.pcm_valid(pcm_valid),.pcm_left(pcm_left),.pcm_right(pcm_right),
        .game_time_ms(game_time_ms),.game_ui_state(game_ui_state),.selected_song());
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
    m2v_hdmi_output hdmi(.rst_n(pix_rst_n),.pix_clk(pix_clk),.serial_clk(serial_clk),.vs(vs_aligned),.de(de_d),.rgb(rgb),
        .audio_valid(audio_valid),.audio_left(audio_left),.audio_right(audio_right),
        .d0(d0),.d1(d1),.d2(d2),.dc(dc),.c0(c0),.c1(c1),.c2(c2),.cc(cc),.locked(locked),
        .ddc_scl(ddc_scl),.ddc_sda(ddc_sda),.axis_user(axis_user),.axis_valid(axis_valid),
        .axis_last(axis_last),.axis_ready(axis_ready),.axis_data(axis_data));
endmodule
