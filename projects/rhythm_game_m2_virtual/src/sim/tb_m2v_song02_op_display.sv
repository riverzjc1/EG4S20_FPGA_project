`timescale 1ns/1ps
// Capture the actual four-clock RTL overlay on the native RGB888 card plates.
module tb_m2v_song02_op_display;
    reg clk=0,rst=0,update=0,de=0;always #5 clk=~clk;
    reg [9:0] x=639,y=479;reg [2:0] state=3;
    reg [120:0] cues=0;
    reg [1:0] judgement=1;reg [7:0] flash=160;
    reg [7:0] media[0:5532671];integer fd,n,offset;
    reg [23:0] bg;wire [23:0] actual;
    always @(*)begin
        offset=(state==6 || state==7 ? 3*922112:0)+54+((479-y)*640+x)*3;
        bg={media[offset+2],media[offset+1],media[offset]};
    end
    m2v_asset_compositor #(.SONG2_OP(1),.EVENT_ENABLE(1),.CLEAN_SELECT(1)) dut(
        .visual_state(10'd768),.pix_clk(clk),.pix_rst_n(rst),.snapshot_update(update),
        .pixel_x(x),.pixel_y(y),.background_rgb(bg),.cues(cues),.ui_state(state),
        .selected_song(1'b1),.library_song(5'd1),.library_available(32'h1f),
        .perfect_count(11'd126),.good_count(11'd0),.miss_count(11'd0),.combo(11'd126),.max_combo(11'd126),
        .note_active(4'd0),.judge_type(judgement),.judge_flash_ms(flash),.spectrum(32'h0000c840),.pixel_rgb(actual));
    reg [23:0] bg0,bg1,bg2,bg3;
    reg [9:0] x0,x1,x2,x3,y0,y1,y2,y3;reg [3:0] valid=0;
    integer capture_file=0,checks=0,frame=0,xx,yy;
    always @(posedge clk)begin
        bg0<=bg;bg1<=bg0;bg2<=bg1;bg3<=bg2;valid<={valid[2:0],de};
        x0<=x;x1<=x0;x2<=x1;x3<=x2;y0<=y;y1<=y0;y2<=y1;y3<=y2;
        #1;if(rst && valid[3])begin
            if(state==6 && !(y3>=456 && y3<472) && actual!==bg3)
                $fatal(1,"OP LISTEN modified native art xy=%0d,%0d",x3,y3);
            if(state==3 && x3==128 && y3==343 && actual!==24'hffd384)
                $fatal(1,"OP note ribbon absent");
            if((state==4 || state==7) && x3==230 && y3==200 && actual!==24'h101a2d)
                $fatal(1,"OP pause panel absent");
            // Four nibbles are the existing live M4 representation, not four bytes.
            if(x3==256 && y3==470 && actual!==24'hffb74d)
                $fatal(1,"OP M4 band mapping");
            if(capture_file!=0)$fwrite(capture_file,"%c%c%c",actual[23:16],actual[15:8],actual[7:0]);
            checks=checks+1;
        end
    end
    task raster;
        begin
            capture_file=$fopen($sformatf("op_rtl_%0d.ppm",frame),"wb");
            if(capture_file==0)$fatal(1,"capture open");
            $fwrite(capture_file,"P6\n640 480\n255\n");
            @(negedge clk);de=0;x=639;y=479;update=1;
            @(negedge clk);update=0;repeat(80)@(negedge clk);
            for(yy=0;yy<480;yy=yy+1)begin
                for(xx=0;xx<640;xx=xx+1)begin x=xx;y=yy;de=1;@(negedge clk);end
                de=0;repeat(80)@(negedge clk);
            end
            repeat(4)@(negedge clk);$fclose(capture_file);capture_file=0;frame=frame+1;
        end
    endtask
    initial begin
        fd=$fopen("op_media.bin","rb");if(fd==0)$fatal(1,"missing media");
        n=$fread(media,fd);$fclose(fd);if(n!=5532672)$fatal(1,"partial media");
        repeat(4)@(negedge clk);rst=1;
        cues[31:0]=32'h171b1915;cues[120]=1;state=3;raster();
        cues[120]=0;cues[119:112]=100;judgement=2;raster();
        state=4;raster();state=6;raster();state=7;raster();
        $display("PASS: OP DISPLAY native640x480 PLAY Manual Auto Pause LISTEN M4 frames=%0d pixels=%0d",frame,checks);$finish;
    end
endmodule
