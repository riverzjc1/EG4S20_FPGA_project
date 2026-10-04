// Implementation-only harness, NOT a downloadable HX4S20C board top.
// Control/status ports retain the S4 domain contracts; their package locations
// and external timing are not a board interface specification.
module m2v_sta_top (
    input wire clk, rst_n,
    input wire cmd_start, cmd_next, cmd_pause,
    input wire [3:0] key_rise,
    input wire load_start,
    input wire [31:0] load_sector,
    input wire manual_next, auto_enable, auto_tick,
    output wire load_ready, write_done, sd_initialized,
    output wire sd_cs, sd_sck, sd_mosi,
    input wire sd_miso,
    output wire d0, d1, d2, dc, ddc_scl,
    inout wire ddc_sda,
    output wire [2:0] game_ui_state,
    output wire [15:0] game_time_ms,
    output wire display_valid, display_bank,
    output wire write_overflow, read_underflow, protocol_error, audio_overflow
);
    wire sd_clk, mem_clk, mem_clk_shifted, pix_clk, serial_clk;
    sys_pll sys_pll_m0(.refclk(clk),.reset(!rst_n),
        .clk0_out(sd_clk),.clk1_out(mem_clk),.clk2_out(mem_clk_shifted));
    video_pll video_pll_m0(.refclk(clk),.reset(!rst_n),
        .clk0_out(pix_clk),.clk1_out(serial_clk));
    wire sdram_clk, ras_n, cas_n, we_n;
    wire [1:0] ba;
    wire [10:0] address;
    wire [3:0] dqm;
    wire [31:0] dq;
    m2v_system_top core (
        .uart_rx(1'b1),.uart_tx(),.upload_status(),
        .rst_n(rst_n),.game_clk(clk),.sd_clk(sd_clk),.mem_clk(mem_clk),
        .mem_clk_shifted(mem_clk_shifted),.pix_clk(pix_clk),.serial_clk(serial_clk),
        .cmd_start(cmd_start),.cmd_next(cmd_next),.cmd_pause(cmd_pause),.auto_mode(1'b0),.key_rise(key_rise),
        .load_start(load_start),.load_sector(load_sector),.load_ready(load_ready),
        .write_done(write_done),.sd_initialized(sd_initialized),
        .manual_next(manual_next),.auto_enable(auto_enable),.auto_tick(auto_tick),
        .sd_cs(sd_cs),.sd_sck(sd_sck),.sd_mosi(sd_mosi),.sd_miso(sd_miso),
        .sdram_clk(sdram_clk),.ras_n(ras_n),.cas_n(cas_n),.we_n(we_n),
        .ba(ba),.address(address),.dqm(dqm),.dq(dq),
        .d0(d0),.d1(d1),.d2(d2),.dc(dc),.ddc_scl(ddc_scl),.ddc_sda(ddc_sda),
        .game_ui_state(game_ui_state),.game_time_ms(game_time_ms),
        .display_valid(display_valid),.display_bank(display_bank),
        .write_overflow(write_overflow),.read_underflow(read_underflow),
        .protocol_error(protocol_error),.audio_overflow(audio_overflow));
    EG_PHY_SDRAM_2M_32 memory (
        .clk(sdram_clk),.ras_n(ras_n),.cas_n(cas_n),.we_n(we_n),
        .addr(address),.ba(ba),.dq(dq),.cs_n(1'b0),.cke(1'b1),
        .dm0(dqm[0]),.dm1(dqm[1]),.dm2(dqm[2]),.dm3(dqm[3]));
endmodule
