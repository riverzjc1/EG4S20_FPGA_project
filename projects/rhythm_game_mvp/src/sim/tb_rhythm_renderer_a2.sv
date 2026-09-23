`timescale 1ns/1ps
// Compare the optimized renderer with the pre-A2 source over every visible
// millisecond and the note's boundary rows. The legacy module is copied from
// the Git baseline into the ASCII ModelSim run directory by the test runner.
module tb_rhythm_renderer_a2;
    reg [9:0] pixel_x=0, pixel_y=0;
    reg [15:0] game_time_ms=0;
    reg [7:0] combo=0, judge_flash_ms=0;
    reg [3:0] note_active=4'hf;
    reg [1:0] judge_type=0, judge_lane=0;
    wire [7:0] new_r,new_g,new_b,old_r,old_g,old_b;
    wire [7:0] other_r,other_g,other_b,other_old_r,other_old_g,other_old_b;
    integer checks=0;
    integer t,lane,row,target,k;

    rhythm_renderer dut(.pixel_x(pixel_x),.pixel_y(pixel_y),.game_time_ms(game_time_ms),
        .combo(combo),.note_active(note_active),.judge_type(judge_type),
        .judge_lane(judge_lane),.judge_flash_ms(judge_flash_ms),
        .red(new_r),.green(new_g),.blue(new_b));
    rhythm_renderer_legacy reference(.pixel_x(pixel_x),.pixel_y(pixel_y),.game_time_ms(game_time_ms),
        .combo(combo),.note_active(note_active),.judge_type(judge_type),
        .judge_lane(judge_lane),.judge_flash_ms(judge_flash_ms),
        .red(old_r),.green(old_g),.blue(old_b));
    rhythm_renderer #(.JUDGE_Y(190),.APPROACH_MS(1000)) other(.pixel_x(pixel_x),.pixel_y(pixel_y),.game_time_ms(game_time_ms),
        .combo(combo),.note_active(note_active),.judge_type(judge_type),
        .judge_lane(judge_lane),.judge_flash_ms(judge_flash_ms),
        .red(other_r),.green(other_g),.blue(other_b));
    rhythm_renderer_legacy #(.JUDGE_Y(190),.APPROACH_MS(1000)) other_reference(.pixel_x(pixel_x),.pixel_y(pixel_y),.game_time_ms(game_time_ms),
        .combo(combo),.note_active(note_active),.judge_type(judge_type),
        .judge_lane(judge_lane),.judge_flash_ms(judge_flash_ms),
        .red(other_old_r),.green(other_old_g),.blue(other_old_b));

    task check(input integer ms,input integer x,input integer y);
        begin
            game_time_ms=ms; pixel_x=x; pixel_y=y;
            #1;
            if ({new_r,new_g,new_b} !== {old_r,old_g,old_b})
                $fatal(1,"A2 default mismatch t=%0d x=%0d y=%0d new=%h old=%h",ms,x,y,{new_r,new_g,new_b},{old_r,old_g,old_b});
            if ({other_r,other_g,other_b} !== {other_old_r,other_old_g,other_old_b})
                $fatal(1,"A2 parameter mismatch t=%0d x=%0d y=%0d",ms,x,y);
            checks=checks+1;
        end
    endtask

    initial begin
        for(t=0;t<=2600;t=t+1) begin
            for(lane=0;lane<4;lane=lane+1) begin
                target=1000+500*lane;
                row=198-((target-t)*198)/1200;
                for(k=-1;k<=12;k=k+1)
                    if(k==-1 || k==0 || k==11 || k==12)
                        if(row+k>=0 && row+k<240)
                            check(t,70+48*lane,row+k);
                check(t,70+48*lane,198);
            end
            check(t,0,0);
            check(t,260,10);
        end
        for(t=2601;t<65536;t=t+97) begin
            check(t,70,198);
            check(t,214,239);
        end
        combo=3; judge_flash_ms=12; judge_type=2; judge_lane=2;
        for(t=950;t<=1050;t=t+1) begin
            check(t,166,198);
            check(t,166,188);
        end
        $display("PASS: A2 renderer legacy equivalence checks=%0d",checks);
        $finish;
    end
endmodule
