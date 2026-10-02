`timescale 1ns/1ps
module tb_fa303_led;
    reg clk=0, rst_n=0;
    wire led;
    LED_Run #(.SET_TIME_1S(7)) dut(.CLK_50M(clk),.RST_N(rst_n),.LED1(led));
    always #10 clk=~clk;
    integer i;
    initial begin
        // Vendor counter toggles after SET_TIME_1S+1 clocks; preserve that behavior.
        repeat(2) @(negedge clk);
        if(led!==0) $fatal(1,"LED_RESET");
        rst_n=1;
        for(i=1;i<=40;i=i+1) begin
            @(posedge clk); #1;
            if(led!==((i/8)%2)) $fatal(1,"LED_TOGGLE i=%0d",i);
        end
        @(negedge clk); #3; rst_n=0; #1;
        if(led!==0) $fatal(1,"LED_ASYNC_RESET");
        repeat(2) @(negedge clk); rst_n=1;
        repeat(8) @(posedge clk); #1;
        if(led!==1) $fatal(1,"LED_RESTART");
        $display("PASS: FA303 original LED RTL reset, five toggles and restart");
        $finish;
    end
    initial begin #5000; $fatal(1,"TIMEOUT"); end
endmodule
