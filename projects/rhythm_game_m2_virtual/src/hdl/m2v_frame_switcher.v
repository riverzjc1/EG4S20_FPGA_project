// Synthesizable selection policy shared by the virtual and later board top.
// Debouncing and the real one-second timer remain upstream responsibilities.
module m2v_frame_switcher (
    input  wire clk,
    input  wire rst_n,
    input  wire manual_next,
    input  wire auto_enable,
    input  wire auto_tick,
    output reg  display_buffer
);
    always @(posedge clk or negedge rst_n) begin
        if (!rst_n)
            display_buffer <= 1'b0;
        else if (manual_next || (auto_enable && auto_tick))
            display_buffer <= ~display_buffer;
    end
endmodule
