// Six active-low seven-segment status digits for HX4S20C bring-up.
// Electrical digit indices 0..5: SD, load, write, display, error, UI.
module m2v_board_status #(
    parameter integer SCAN_TICKS = 8192,CUSTOM_ENABLE=0
) (
    input wire clk, rst_n,
    input wire sd_ready, load_started, image_written, display_ready, fault,
    input wire [2:0] ui_state,
    input wire [2:0] upload_status,
    output reg [5:0] seg_sel,
    output reg [7:0] seg_data
);
    reg [12:0] scan_count;
    reg [2:0] digit;
    reg [2:0] value;
    always @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            scan_count <= 13'd0;
            digit <= 3'd0;
        end else if (scan_count == SCAN_TICKS - 1) begin
            scan_count <= 13'd0;
            digit <= digit == 3'd5 ? 3'd0 : digit + 1'b1;
        end else begin
            scan_count <= scan_count + 1'b1;
        end
    end
    always @(*) begin
        case (digit)
            3'd0: value = {2'b00, sd_ready};
            3'd1: value = {2'b00, load_started};
            3'd2: value = {2'b00, image_written};
            3'd3: value = {2'b00, display_ready};
            3'd4: value = (CUSTOM_ENABLE && ui_state==2) ? upload_status:{2'b00, fault};
            3'd5: value = ui_state;
            default: value = 3'd0;
        endcase
        seg_sel = ~(6'b000001 << digit);
        case (value)
            3'd0: seg_data = 8'hc0;
            3'd1: seg_data = 8'hf9;
            3'd2: seg_data = 8'ha4;
            3'd3: seg_data = 8'hb0;
            3'd4: seg_data = 8'h99;
            3'd5: seg_data = 8'h92;
            default: seg_data = 8'hff;
        endcase
    end
endmodule
