`timescale 1ns/1ps
module tb_m2v_board_status;
    reg clk=0,rst_n=0;
    wire [5:0] seg_sel;
    wire [7:0] seg_data;
    always #10 clk=~clk;
    m2v_board_status #(.SCAN_TICKS(2)) dut (
        .upload_status(3'd0),
        .clk(clk),.rst_n(rst_n),
        .sd_ready(1'b1),.load_started(1'b0),.image_written(1'b1),
        .display_ready(1'b0),.fault(1'b1),.ui_state(3'd3),
        .seg_sel(seg_sel),.seg_data(seg_data)
    );
    reg [5:0] expected_sel [0:5];
    reg [7:0] expected_data [0:5];
    integer i;
    initial begin
        expected_sel[0]=6'b111110; expected_data[0]=8'hf9;
        expected_sel[1]=6'b111101; expected_data[1]=8'hc0;
        expected_sel[2]=6'b111011; expected_data[2]=8'hf9;
        expected_sel[3]=6'b110111; expected_data[3]=8'hc0;
        expected_sel[4]=6'b101111; expected_data[4]=8'hf9;
        expected_sel[5]=6'b011111; expected_data[5]=8'hb0;
        repeat(2) @(negedge clk);
        rst_n=1;
        for(i=0;i<12;i=i+1) begin
            if(seg_sel !== expected_sel[i%6] || seg_data !== expected_data[i%6])
                $fatal(1,"BOARD_STATUS digit=%0d sel=%b data=%h",i,seg_sel,seg_data);
            repeat(2) @(negedge clk);
        end
        $display("PASS: board status digits and wraparound");
        $finish;
    end
endmodule
