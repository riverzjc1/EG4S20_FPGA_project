`timescale 1ns/1ps
// Recover boundaries from the serial clock lane; compare public TMDS words.
module m2v_hdmi_serial_check(
    input wire rst_n,pix_clk,serial_clk,d0,d1,d2,dc,
    input wire [9:0] c0,c1,c2,cc,
    output integer checked=0
);
    reg [39:0] expected[0:31];
    integer produced=0,consumed=0,bit_count=0,i,match_count;
    reg [9:0] s0=0,s1=0,s2=0,sc=0;
    reg aligned=0,locked=0;
    always @(negedge pix_clk)if(rst_n)begin
        expected[produced%32]={cc,c2,c1,c0};produced=produced+1;
    end else produced=0;
    always @(serial_clk)begin
        #0.5;
        if(!rst_n)begin aligned=0;locked=0;bit_count=0;consumed=0;s0=0;s1=0;s2=0;sc=0;end
        else begin
            s0={d0,s0[9:1]};s1={d1,s1[9:1]};s2={d2,s2[9:1]};sc={dc,sc[9:1]};
            if(!aligned)begin
                if(sc===cc && cc!=0 && (^cc)!==1'bx)begin aligned=1;bit_count=0;end
            end else begin
                bit_count=bit_count+1;
                if(bit_count==10)begin
                    bit_count=0;
                    if(sc!==cc)$fatal(1,"S4_SERIAL_CLOCK");
                    if(!locked && produced>8)begin
                        match_count=0;
                        for(i=produced-8;i<produced;i=i+1)
                            if(expected[i%32]==={sc,s2,s1,s0})begin consumed=i;match_count=match_count+1;end
                        if(match_count==1)locked=1;
                    end
                    if(locked)begin
                        if(consumed>=produced || expected[consumed%32]!=={sc,s2,s1,s0})
                            $fatal(1,"S4_SERIAL_WORD: index=%0d produced=%0d got=%h expected=%h",consumed,produced,{sc,s2,s1,s0},expected[consumed%32]);
                        consumed=consumed+1;checked=checked+1;
                    end
                end
            end
        end
    end
endmodule

