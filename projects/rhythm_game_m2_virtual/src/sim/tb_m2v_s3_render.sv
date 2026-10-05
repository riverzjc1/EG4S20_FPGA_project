`timescale 1ns/1ps
module tb_m2v_s3_render;
    reg [9:0] x=0,y=0;
    reg [15:0] t=0;
    reg [3:0] active=15;
    reg [1:0] judge=0,lane=0;
    reg [7:0] flash=0;
    reg [31:0] bands=0;
    wire [23:0] rgb;
    m2v_ui_compositor dut(.library_song(5'd0),.library_available(32'd0),.pix_clk(1'b0),.pix_rst_n(1'b0),.snapshot_update(1'b0),.max_combo(8'd0),.pixel_x(x),.pixel_y(y),.cues(121'd0),.background_rgb(24'h123456),
        .ui_state(3'd3),.selected_song(1'b0),.ui_time_ms(t),.perfect_count(8'd0),
        .good_count(8'd0),.miss_count(8'd0),.combo(8'd0),.note_active(active),
        .judge_type(judge),.judge_lane(lane),.judge_flash_ms(flash),.spectrum(bands),.pixel_rgb(rgb));
    integer i,j,ny; reg [23:0] color[0:3];
    initial begin
        color[0]=24'hff648a;color[1]=24'hffb74d;color[2]=24'h5ce1e6;color[3]=24'haa8cff;
        for(i=0;i<4;i=i+1) begin
            for(j=-50;j<=76;j=j+25) begin
                t=1000+i*500+j;active=15;
                ny=198-((-j)*198)/1200;
                x=160+i*96;y=2*(ny+2);#1;
                if(rgb!==color[i]) $fatal(1,"unjudged note invisible lane=%0d delta=%0d got=%h",i,j,rgb);
                active=15 & ~(1<<i);#1;
                if(rgb===color[i] || (^rgb)===1'bx) $fatal(1,"judged note still visible");
            end
            bands=32'hf0c08040;x=160+i*96;y=470;#1;
            if(rgb!==color[i]) $fatal(1,"spectrum bar color");
            y=440;#1;if(rgb!==24'h123456) $fatal(1,"spectrum height");
        end
        $display("PASS: S3 compositor note removal including late windows, four spectrum bars and transparent background");$finish;
    end
endmodule
