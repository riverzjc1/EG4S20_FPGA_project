`timescale 1ns/1ps

// Validation wrapper for the vendor HDMI colour-bar example.
// It replaces the stale supplied testbench, which instantiates an undefined
// module named "hdmi_display".  The DUT itself remains unmodified.
module tb_hdmi_tx_display;
    reg sys_clk;
    reg sys_rst_n;

    wire hdmi_clk_p;
    wire hdmi_d2_p;
    wire hdmi_d1_p;
    wire hdmi_d0_p;
    wire vga_hs;
    wire vga_vs;
    wire [7:0] vga_r;
    wire [7:0] vga_g;
    wire [7:0] vga_b;

    integer hsync_edges;
    integer vsync_edges;
    reg hsync_d;
    reg vsync_d;

    initial begin
        sys_clk    = 1'b0;
        sys_rst_n  = 1'b0;
        hsync_edges = 0;
        vsync_edges = 0;
        hsync_d = 1'b0;
        vsync_d = 1'b0;
        #200 sys_rst_n = 1'b1;
    end

    always #10 sys_clk = ~sys_clk;  // 50 MHz input clock

    always @(posedge sys_clk) begin
        hsync_d <= vga_hs;
        vsync_d <= vga_vs;
        if (hsync_d != vga_hs)
            hsync_edges <= hsync_edges + 1;
        if (vsync_d != vga_vs)
            vsync_edges <= vsync_edges + 1;
    end

    hdmi_tx_display dut (
        .sys_clk     (sys_clk),
        .sys_rst_n   (sys_rst_n),
        .HDMI_CLK_P  (hdmi_clk_p),
        .HDMI_D2_P   (hdmi_d2_p),
        .HDMI_D1_P   (hdmi_d1_p),
        .HDMI_D0_P   (hdmi_d0_p),
        .HDMI_CLK_P1 (),
        .HDMI_D2_P1  (),
        .HDMI_D1_P1  (),
        .HDMI_D0_P1  (),
        .VGA_HS      (vga_hs),
        .VGA_VS      (vga_vs),
        .VGA_R       (vga_r),
        .VGA_G       (vga_g),
        .VGA_B       (vga_b)
    );

    // EG4 primitive models reference the root-level /glbl/gsrn signal.
    glbl glbl();

    initial begin
        // 20 ms covers a complete 640x480@60 frame after reset release.
        #20_000_000;
        if (hsync_edges < 900 || vsync_edges < 2) begin
            $display("FAIL: insufficient sync activity: HS=%0d VS=%0d", hsync_edges, vsync_edges);
            $fatal(1);
        end
        $display("PASS: HDMI colour-bar timing active: HS=%0d VS=%0d RGB=%h", hsync_edges, vsync_edges, {vga_r, vga_g, vga_b});
        $finish;
    end
endmodule
