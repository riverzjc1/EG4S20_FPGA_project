`timescale 1ns/1ps

// Open-source timing block from DEMO/31_hdmi_tx_display_A.
// This test intentionally excludes the encrypted TMDS transmitter.
module tb_vga_disp;
    reg clk25m;
    reg reset_n;
    wire vga_en;
    wire vga_hsync;
    wire vga_vsync;
    wire [11:0] vga_d;

    integer hsync_edges;
    integer vsync_edges;
    reg hsync_d;
    reg vsync_d;

    vga_disp dut (
        .clk25M    (clk25m),
        .reset_n   (reset_n),
        .VGA_EN    (vga_en),
        .VGA_HSYNC (vga_hsync),
        .VGA_VSYNC (vga_vsync),
        .VGA_D     (vga_d)
    );

    initial begin
        clk25m = 1'b0;
        reset_n = 1'b0;
        hsync_edges = 0;
        vsync_edges = 0;
        hsync_d = 1'b1;
        vsync_d = 1'b1;
        #100 reset_n = 1'b1;
    end

    always #20 clk25m = ~clk25m; // 25 MHz pixel clock

    always @(posedge clk25m) begin
        hsync_d <= vga_hsync;
        vsync_d <= vga_vsync;
        if (hsync_d != vga_hsync)
            hsync_edges <= hsync_edges + 1;
        if (vsync_d != vga_vsync)
            vsync_edges <= vsync_edges + 1;
    end

    initial begin
        // More than one 640x480 frame at the implemented ~16.85 ms period.
        #35_000_000;
        if (hsync_edges < 1700 || vsync_edges < 4) begin
            $display("FAIL: incomplete VGA timing, HS=%0d VS=%0d", hsync_edges, vsync_edges);
            $fatal(1);
        end
        $display("PASS: VGA timing, HS=%0d VS=%0d last_RGB444=%h", hsync_edges, vsync_edges, vga_d);
        $finish;
    end
endmodule
