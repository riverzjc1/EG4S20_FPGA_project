`timescale 1ns/1ps
module tb_m2v_s4_pcm_cdc;
    reg src_clk=0,dst_clk=0,rst_n=0,src_valid=0,run_dst=1;
    reg [23:0] left=0,right=0;
    wire valid,overflow;wire [23:0] out_left,out_right;
    always #10 src_clk=~src_clk;
    initial begin #7;forever begin #17;if(run_dst)dst_clk=~dst_clk;end end
    m2v_pcm_cdc dut(.rst_n(rst_n),.src_clk(src_clk),.dst_clk(dst_clk),.src_valid(src_valid),.src_left(left),.src_right(right),
        .dst_valid(valid),.dst_left(out_left),.dst_right(out_right),.overflow(overflow));
    reg [47:0] expected[0:511];integer sent=0,received=0,i;
    always @(negedge dst_clk)if(rst_n && valid)begin
        if(received>=sent || {out_right,out_left}!==expected[received])$fatal(1,"S4_CDC_MIX_LOSS_DUPLICATE");
        received=received+1;
    end
    task send(input integer value,input integer accepted);
        begin
            @(negedge src_clk);left=24'hf00000+value;right=24'h123456^value;src_valid=1;
            if(accepted)begin expected[sent]={right,left};sent=sent+1;end
            @(negedge src_clk);src_valid=0;
        end
    endtask
    initial begin
        repeat(5)@(negedge src_clk);rst_n=1;repeat(10)@(negedge src_clk);
        for(i=0;i<200;i=i+1)begin send(i,1);repeat(30)@(negedge src_clk);end
        wait(received==200);if(overflow)$fatal(1,"S4_CDC_FALSE_OVERFLOW");
        // A stopped destination must preserve the first word and reject a second.
        @(negedge dst_clk);run_dst=0;send(200,1);send(201,0);
        repeat(10)@(negedge src_clk);if(!overflow)$fatal(1,"S4_CDC_OVERFLOW_NOT_DETECTED");
        run_dst=1;wait(received==201);
        @(negedge src_clk);rst_n=0;repeat(5)@(negedge src_clk);sent=0;received=0;rst_n=1;
        repeat(10)@(negedge src_clk);if(overflow)$fatal(1,"S4_CDC_RESET");
        for(i=0;i<50;i=i+1)begin send(300+i,1);repeat(30)@(negedge src_clk);end
        wait(received==50);
        $display("PASS: S4 stereo CDC 251 samples, stopped-clock overflow detected, reset recovery");$finish;
    end
    initial begin #1_000_000;$fatal(1,"S4_CDC_TIMEOUT");end
endmodule
