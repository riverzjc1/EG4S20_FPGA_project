`timescale 1ns/1ps
module tb_m2v_sfx_delta;
    reg clk=0,rst_n=0;always #10 clk=~clk;
    reg [10:0] address=0;
    wire signed [15:0] sample;
    reg signed [15:0] frozen[0:2047],expected;
    m2v_sfx_rom dut(.clk(clk),.rst_n(rst_n),.address(address),.sample(sample));
    initial $readmemh("m2v_sfx.hex",frozen);
    always @(posedge clk)expected<=frozen[address];
    integer checks=0,i,j,seed=421;
    always @(posedge clk)begin
        #1;if(rst_n)begin
            if(sample!==expected)$fatal(1,"SFX PCM mismatch addr=%0d new=%0d old=%0d",address,sample,expected);
            checks=checks+1;
        end
    end
    initial begin
        repeat(4)@(negedge clk);rst_n=1;
        // Every sample, varied hold duration, and all clip restart boundaries.
        for(i=0;i<2048;i=i+1)begin address=i;repeat(1+i%7)@(negedge clk);end
        for(i=0;i<10000;i=i+1)begin
            j=$unsigned($random(seed))%11;
            if(j<3)address=j==0 ? 0:j==1 ? 1024:1536;
            else if(j<8 && address!=2047)address=address+1'b1;
            @(negedge clk);
        end
        address=0;rst_n=0;repeat(4)@(negedge clk);rst_n=1;repeat(4)@(negedge clk);
        $display("PASS: lossless SFX exact synchronous PCM checks=%0d",checks);$finish;
    end
endmodule
