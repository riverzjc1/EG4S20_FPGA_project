// Simulation-only behavioural equivalent of two SDRAM frame buffers.
// The memories are intentionally not reset: real image DMA fills a complete
// buffer before frame_switcher is allowed to display it.
module m2v_framebuffer #(
    parameter integer FRAME_WIDTH  = 640,
    parameter integer FRAME_HEIGHT = 480,
    parameter integer FRAME_PIXELS = FRAME_WIDTH * FRAME_HEIGHT
) (
    input  wire [18:0] pixel_addr,
    input  wire        display_buffer,
    output reg  [23:0] pixel_rgb
);
    reg [23:0] frame0 [0:FRAME_PIXELS-1];
    reg [23:0] frame1 [0:FRAME_PIXELS-1];

    always @(*) begin
        if (display_buffer)
            pixel_rgb = frame1[pixel_addr];
        else
            pixel_rgb = frame0[pixel_addr];
    end
endmodule
