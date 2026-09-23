// HX4S20C board bring-up adapter for the existing S4 core.
// TF card: one 640x480 RGB888 BMP starting at raw sector 0.
// KEY1 (A2) resets; KEY2 (B2) starts/pauses; KEY3 (C1) changes selection.
module m2v_board_smoke_top (
    input  wire clk,
    input  wire rst_n,
    input  wire key1,
    input  wire key2,
    output wire HDMI_CLK_P,
    output wire HDMI_D2_P,
    output wire HDMI_D1_P,
    output wire HDMI_D0_P,
    output wire HDMI_DDC_SCL,
    inout  wire HDMI_DDC_SDA,
    output wire sd_ncs,
    output wire sd_dclk,
    output wire sd_mosi,
    input  wire sd_miso
);
    wire sd_clk, mem_clk, mem_clk_shifted, pix_clk, serial_clk;
    sys_pll sys_pll_m0 (
        .refclk(clk), .reset(!rst_n),
        .clk0_out(sd_clk), .clk1_out(mem_clk), .clk2_out(mem_clk_shifted)
    );
    video_pll video_pll_m0 (
        .refclk(clk), .reset(!rst_n),
        .clk0_out(pix_clk), .clk1_out(serial_clk)
    );

    wire start_press, select_press;
    m2v_board_button start_button (
        .clk(clk), .rst_n(rst_n), .key_n(key1), .press(start_press)
    );
    m2v_board_button select_button (
        .clk(clk), .rst_n(rst_n), .key_n(key2), .press(select_press)
    );
    wire [2:0] game_ui_state;
    wire cmd_start = start_press && (game_ui_state == 3'd1 ||
                                     game_ui_state == 3'd2 ||
                                     game_ui_state == 3'd5);
    wire cmd_pause = start_press && (game_ui_state == 3'd3 ||
                                     game_ui_state == 3'd4);
    wire cmd_next = select_press && game_ui_state == 3'd2;

    wire sd_initialized, load_ready;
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
    wire [1:0] ba;
    wire [10:0] address;
    wire [3:0] dqm;
    wire [31:0] dq;
    m2v_system_top core (
        .rst_n(rst_n), .game_clk(clk), .sd_clk(sd_clk),
        .mem_clk(mem_clk), .mem_clk_shifted(mem_clk_shifted),
        .pix_clk(pix_clk), .serial_clk(serial_clk),
        .cmd_start(cmd_start), .cmd_next(cmd_next), .cmd_pause(cmd_pause),
        .key_rise(4'b0000), .load_start(load_start), .load_sector(32'd0),
        .load_ready(load_ready), .write_done(), .sd_initialized(sd_initialized),
        .manual_next(1'b0), .auto_enable(1'b0), .auto_tick(1'b0),
        .sd_cs(sd_ncs), .sd_sck(sd_dclk), .sd_mosi(sd_mosi), .sd_miso(sd_miso),
        .sdram_clk(sdram_clk), .ras_n(ras_n), .cas_n(cas_n), .we_n(we_n),
        .ba(ba), .address(address), .dqm(dqm), .dq(dq),
        .d0(HDMI_D0_P), .d1(HDMI_D1_P), .d2(HDMI_D2_P), .dc(HDMI_CLK_P),
        .ddc_scl(HDMI_DDC_SCL), .ddc_sda(HDMI_DDC_SDA),
        .game_ui_state(game_ui_state), .game_time_ms(),
        .display_valid(), .display_bank(),
        .write_overflow(), .read_underflow(), .protocol_error(),
        .audio_overflow()
    );
    EG_PHY_SDRAM_2M_32 memory (
        .clk(sdram_clk), .ras_n(ras_n), .cas_n(cas_n), .we_n(we_n),
        .addr(address), .ba(ba), .dq(dq), .cs_n(1'b0), .cke(1'b1),
        .dm0(dqm[0]), .dm1(dqm[1]), .dm2(dqm[2]), .dm3(dqm[3])
    );
endmodule

module m2v_board_button (
    input wire clk, rst_n, key_n,
    output reg press
);
    localparam [19:0] DEBOUNCE_LAST = 20'd999999; // 20 ms at 50 MHz
    reg [1:0] sync_key;
    reg stable_key;
    reg [19:0] stable_count;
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
