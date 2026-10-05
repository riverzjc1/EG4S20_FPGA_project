`timescale 1ns/1ps
module tb_m2v_song02_ui;
    reg clk=0,rst_n=0,update=0,selected=0;
    always #5 clk=~clk;
    reg [9:0] x=0,y=0;
    reg [2:0] state=3;
    wire [23:0] rgb;
    m2v_ui_compositor #(.FORMAL_SONG(1),.SONG2_ENABLE(1),.MUSIC_VISUAL(0)) dut(.library_song(5'd0),.library_available(32'd0),
        .pix_clk(clk),.pix_rst_n(rst_n),.snapshot_update(update),.pixel_x(x),.pixel_y(y),
        .background_rgb(24'h223344),.cues(121'd0),.ui_state(state),.selected_song(selected),
        .ui_time_ms(16'd0),.perfect_count(8'd60),.good_count(8'd0),.miss_count(8'd0),
        .combo(8'd60),.max_combo(8'd60),.note_active(4'd0),.judge_type(2'd0),
        .judge_lane(2'd0),.judge_flash_ms(8'd0),.spectrum(32'd0),.pixel_rgb(rgb));
    integer lane,xx,yy,checks=0;
    initial begin
        #23;rst_n=1;@(negedge clk);update=1;@(negedge clk);update=0;
        for(lane=0;lane<4;lane=lane+1)begin
            x=128+lane*128-33;y=390;#1;
            if(rgb==24'h0b1422)$fatal(1,"Song01 lost one of four key blocks");checks=checks+1;
        end
        selected=1;
        for(lane=1;lane<3;lane=lane+1)
            for(yy=384;yy<472;yy=yy+1)
                for(xx=128+lane*128-33;xx<128+lane*128+33;xx=xx+1)begin
                    x=xx;y=yy;#1;
                    if(rgb!=24'h0b1422)$fatal(1,"inactive Song02 middle key still rendered");checks=checks+1;
                end
        for(lane=0;lane<4;lane=lane+3)begin
            x=128+lane*128-33;y=390;#1;
            if(rgb==24'h0b1422)$fatal(1,"Song02 active outer key missing");checks=checks+1;
        end
        state=5;#1;
        if(dut.perfect_bcd!=12'h060 || dut.max_bcd!=12'h060)$fatal(1,"two-key result digits mismatch");
        $display("PASS: Song02 two-key UI preserves Song01 four blocks, hides two middle blocks, retains KEY1/KEY4 and result060 checks=%0d",checks);
        $finish;
    end
endmodule
