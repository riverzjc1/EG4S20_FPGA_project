`timescale 1ns/1ps
module tb_m2v_song02_wide_player;
    reg clk=0,rst_n=0;
    always #10 clk=~clk;
    reg [22:0] pos=0;
    reg [3:0] keys=0;
    wire [7:0] perfect,good,miss,max_combo;
    m2v_song_game #(.SAMPLE_BITS(23),.SONG2_ENABLE(1)) dut(
        .custom_mode(1'b0),.custom_targets(92'd0),.custom_counts(44'd0),.custom_target_valid(4'd0),.custom_heads(),
        .clk(clk),.rst_n(rst_n),.enable(1'b1),.advance(1'b0),
        .sample_position(pos),.song_select(1'b1),.key_rise(keys),.auto_mode(1'b0),
        .game_time_ms(),.perfect_count(perfect),.good_count(good),.miss_count(miss),
        .combo(),.max_combo(max_combo),.judge_type(),.judge_lane(),.judge_flash_ms(),.cues(),.auto_keys());
    integer n,lane,offset,p=0,g=0,m=0,checks=0;
    reg [22:0] target;
    initial begin
        repeat(3)@(negedge clk);rst_n=1;
        // Walk each real ROM entry without rewriting internal heads. Include
        // signed early/late limits after the old 21-bit sample boundary.
        for(n=0;n<60;n=n+1)begin
                @(negedge clk);
                lane=(dut.target[0]<=dut.target[3]) ? 0:3;
                target=dut.target[lane];
                case(n%6)
                    0:offset=-4800;
                    1:offset=4800;
                    2:offset=-14400;
                    3:offset=14400;
                    4:offset=0;
                    5:offset=14401;
                endcase
                pos=target+offset;keys=(n%6==5) ? 0:(1<<lane);
                @(negedge clk);keys=0;
                if(n%6==5)m=m+1;
                else if(n%6==2 || n%6==3)g=g+1;
                else p=p+1;
                if(perfect!=p || good!=g || miss!=m)
                    $fatal(1,"wide signed judgement target=%0d offset=%0d P/G/M=%0d/%0d/%0d expected=%0d/%0d/%0d",target,offset,perfect,good,miss,p,g,m);
                checks=checks+1;
        end
        if(dut.head[0]!=30 || dut.head[3]!=30 || dut.head[1]!=0 || dut.head[2]!=0)
            $fatal(1,"wide head accounting");
        $display("PASS: M3 Song02 23-bit manual signed limits checks=%0d P=%0d G=%0d M=%0d",checks,p,g,m);
        $finish;
    end
endmodule
