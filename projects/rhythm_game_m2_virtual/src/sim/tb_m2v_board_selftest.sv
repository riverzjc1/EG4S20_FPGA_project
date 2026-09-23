`timescale 1ns/1ps
module tb_m2v_board_selftest;
    reg clk = 0, rst_n = 0;
    wire [5:0] seg_sel;
    wire [7:0] seg_data;
    always #10 clk = ~clk;
    m2v_board_selftest_top #(.STEP_CYCLES(4)) dut (
        .clk(clk), .rst_n(rst_n), .seg_sel(seg_sel), .seg_data(seg_data)
    );
    reg [5:0] expected_sel [0:5];
    reg [7:0] expected_data [0:5];
    integer i, j;
    initial begin
        expected_sel[0]=6'b111110; expected_data[0]=8'hc0;
        expected_sel[1]=6'b111101; expected_data[1]=8'hf9;
        expected_sel[2]=6'b111011; expected_data[2]=8'ha4;
        expected_sel[3]=6'b110111; expected_data[3]=8'hb0;
        expected_sel[4]=6'b101111; expected_data[4]=8'h99;
        expected_sel[5]=6'b011111; expected_data[5]=8'h92;
        repeat (2) @(negedge clk);
        rst_n = 1;
        for (i=0; i<2; i=i+1) begin
            for (j=0; j<6; j=j+1) begin
                if (seg_sel !== expected_sel[j] || seg_data !== expected_data[j])
                    $fatal(1,"SELFTEST_PATTERN step=%0d digit=%0d sel=%b data=%h",i,j,seg_sel,seg_data);
                repeat (4) @(negedge clk);
            end
        end
        $display("PASS: board selftest six digits and wraparound");
        $finish;
    end
endmodule
