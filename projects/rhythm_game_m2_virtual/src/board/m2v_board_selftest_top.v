// HX4S20C first-download check: one moving numeral on the six-digit display.
// Press board KEY1 after configuration to reset the pattern.
module m2v_board_selftest_top #(
    parameter integer STEP_CYCLES = 25_000_000
) (
    input wire clk,
    input wire rst_n,
    output reg [5:0] seg_sel,
    output reg [7:0] seg_data
);
    reg [24:0] count;
    reg [2:0] digit;
    always @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            count <= 25'd0;
            digit <= 3'd0;
        end else if (count == STEP_CYCLES - 1) begin
            count <= 25'd0;
            digit <= digit == 3'd5 ? 3'd0 : digit + 1'b1;
        end else begin
            count <= count + 1'b1;
        end
    end
    always @(*) begin
        seg_sel = 6'b111111;
        seg_data = 8'hff;
        case (digit)
            3'd0: begin seg_sel = 6'b111110; seg_data = 8'b11000000; end // 0
            3'd1: begin seg_sel = 6'b111101; seg_data = 8'b11111001; end // 1
            3'd2: begin seg_sel = 6'b111011; seg_data = 8'b10100100; end // 2
            3'd3: begin seg_sel = 6'b110111; seg_data = 8'b10110000; end // 3
            3'd4: begin seg_sel = 6'b101111; seg_data = 8'b10011001; end // 4
            3'd5: begin seg_sel = 6'b011111; seg_data = 8'b10010010; end // 5
            default: ;
        endcase
    end
endmodule
