`timescale 1ns/1ps
module tb_m2v_s3_spectrum;
    reg clk=0,rst_n=0,valid=0;
    reg signed [15:0] sample=0;
    wire [7:0] l0,l1,l2,l3;wire frame_valid;
    always #10 clk=~clk;
    pcm_spectrum_4band dut(.clk(clk),.rst_n(rst_n),.pcm_sample(sample),.sample_valid(valid),
        .level_0(l0),.level_1(l1),.level_2(l2),.level_3(l3),.frame_valid(frame_valid));
    longint signed a[0:3],b[0:3],n[0:3],coeff[0:3],mag;
    integer i,j,block,k,expected[0:3];
    reg [31:0] old_levels;
    initial begin
        coeff[0]=32610;coeff[1]=32138;coeff[2]=30273;coeff[3]=23170;
        repeat(4) @(negedge clk);rst_n=1;
        for(block=0;block<6;block=block+1) begin
            for(j=0;j<4;j=j+1) begin a[j]=0;b[j]=0;end
            old_levels={l3,l2,l1,l0};
            for(i=0;i<64;i=i+1) begin
                @(negedge clk);valid=1;
                k=block==0 ? 0 : (1 << ((block-1)%4));
                sample=block==5 ? (i%2 ? -32768 : 32767) : $rtoi(1000.0*$sin(6.283185307179586*k*i/64.0));
                for(j=0;j<4;j=j+1) begin
                    n[j]=sample+((a[j]*coeff[j])>>>14)-b[j];
                    mag=(n[j]<0 ? -n[j]:n[j])+(a[j]<0 ? -a[j]:a[j]);
                    expected[j]=mag>522239 ? 255 : mag>>11;
                    b[j]=a[j];a[j]=n[j];
                end
                @(posedge clk);#1;
                if(frame_valid!==(i==63)) $fatal(1,"spectrum block boundary");
                if(i<63 && {l3,l2,l1,l0}!==old_levels) $fatal(1,"partial spectrum update");
                @(negedge clk);valid=0;
                repeat(i%3+1) @(negedge clk);
            end
            if(l0!==expected[0] || l1!==expected[1] || l2!==expected[2] || l3!==expected[3])
                $fatal(1,"spectrum reference mismatch block=%0d",block);
            if(block==0 && {l3,l2,l1,l0}!=0) $fatal(1,"silence spectrum");
            if(block>0 && block<5) begin
                for(j=0;j<4;j=j+1) if(j!=block-1 && expected[j]>=expected[block-1]) $fatal(1,"wrong dominant band");
            end
        end
        $display("PASS: S3 spectrum silence, four bins, full-scale alternating PCM, gaps and 64-sample atomic outputs");$finish;
    end
endmodule
