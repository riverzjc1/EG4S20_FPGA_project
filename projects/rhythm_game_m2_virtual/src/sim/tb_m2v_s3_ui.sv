`timescale 1ns/1ps
// Pixel golden checks exercise the rendered digits, not just BCD internals.
module tb_m2v_s3_ui;
    reg clk=0,rst_n=0,update=0;
    always #20 clk=~clk;
    reg [9:0] x=0,y=0;
    reg [2:0] state=1;
    reg song=0;
    reg [7:0] p=0,g=0,m=0,c=0,max_c=0,flash=0;
    reg [1:0] judge=0;
    reg [15:0] time_ms=2000;
    reg [23:0] bg[0:307199];
    wire [23:0] rgb,art_rgb;
    m2v_ui_compositor #(.PRACTICE(1)) dut(.library_song(5'd0),.library_available(32'd0),
        .pix_clk(clk),.pix_rst_n(rst_n),.snapshot_update(update),
        .pixel_x(x),.pixel_y(y),.cues(121'd0),.background_rgb(bg[y*640+x]),.ui_state(state),
        .selected_song(song),.ui_time_ms(time_ms),.perfect_count(p),.good_count(g),
        .miss_count(m),.combo(c),.max_combo(max_c),.note_active(4'hf),
        .judge_type(judge),.judge_lane(2'd0),.judge_flash_ms(flash),
        .spectrum(32'h80604020),.pixel_rgb(rgb));
    m2v_ui_compositor #(.PRACTICE(1),.BAKED_LABELS(1)) art(.library_song(5'd0),.library_available(32'd0),
        .pix_clk(clk),.pix_rst_n(rst_n),.snapshot_update(update),
        .pixel_x(x),.pixel_y(y),.cues(121'd0),.background_rgb(bg[y*640+x]),.ui_state(state),
        .selected_song(song),.ui_time_ms(time_ms),.perfect_count(p),.good_count(g),
        .miss_count(m),.combo(c),.max_combo(max_c),.note_active(4'hf),
        .judge_type(judge),.judge_lane(2'd0),.judge_flash_ms(flash),
        .spectrum(32'd0),.pixel_rgb(art_rgb));

    function [63:0] golden_glyph(input integer ascii);
        case(ascii)
            48:golden_glyph=64'h708898a8c8887000;
            49:golden_glyph=64'h2060202020207000;
            50:golden_glyph=64'h708808102040f800;
            51:golden_glyph=64'hf00808700808f000;
            52:golden_glyph=64'h10305090f8101000;
            53:golden_glyph=64'hf88080f00808f000;
            54:golden_glyph=64'h708080f088887000;
            55:golden_glyph=64'hf808102040404000;
            56:golden_glyph=64'h7088887088887000;
            57:golden_glyph=64'h7088887808087000;
            80:golden_glyph=64'hf08888f080808000; // P
            69:golden_glyph=64'hf88080f08080f800; // E
            82:golden_glyph=64'hf08888f0a0908800; // R
            70:golden_glyph=64'hf88080f080808000; // F
            67:golden_glyph=64'h7880808080807800; // C
            84:golden_glyph=64'hf820202020202000; // T
            71:golden_glyph=64'h788080b888887000; // G
            79:golden_glyph=64'h7088888888887000; // O
            68:golden_glyph=64'hf08888888888f000; // D
            77:golden_glyph=64'h88d8a8a888888800; // M
            73:golden_glyph=64'hf82020202020f800; // I
            83:golden_glyph=64'h788080700808f000; // S
            87:golden_glyph=64'h888888a8a8d88800; // W
            85:golden_glyph=64'h8888888888887000; // U
            default:golden_glyph=0;
        endcase
    endfunction
    integer checks=0;
    task check_cell(input integer ascii,ox,oy,scale,input [23:0] color);
        integer a,b;
        reg [63:0] pattern;
        reg [23:0] expected;
        begin
            pattern=golden_glyph(ascii);
            for(b=0;b<8*scale;b=b+1) for(a=0;a<8*scale;a=a+1) begin
                x=ox+a;y=oy+b;#1;
                expected=pattern[63-(b/scale)*8-a/scale] ? color:24'h101a2d;
                if(rgb!==expected) $fatal(1,"UI glyph ascii=%0d at %0d,%0d got=%h expected=%h",ascii,x,y,rgb,expected);
                checks=checks+1;
            end
        end
    endtask
    task check_number(input integer value,ox,oy,scale,input [23:0] color);
        begin
            check_cell(value>=100 ? 48+value/100:32,ox,oy,scale,color);
            check_cell(value>=10 ? 48+(value/10)%10:32,ox+8*scale,oy,scale,color);
            check_cell(48+value%10,ox+16*scale,oy,scale,color);
        end
    endtask
    task check_word(input string word,input integer ox,oy,input [23:0] color);
        integer a;
        begin
            for(a=0;a<word.len();a=a+1) check_cell(word[a],ox+a*16,oy,2,color);
        end
    endtask
    task snapshot;
        begin
            @(negedge clk);update=1;
            @(negedge clk);update=0;
        end
    endtask
    task pixel(input integer ox,oy,input [23:0] expected);
        begin x=ox;y=oy;#1;if(rgb!==expected)$fatal(1,"UI key pixel %0d,%0d: %h != %h",x,y,rgb,expected);end
    endtask
    task capture(input string name);
        integer fd,a,b;
        begin
            fd=$fopen({name,".ppm"},"wb");
            if(!fd)$fatal(1,"UI capture open failed");
            $fwrite(fd,"P6\n640 480\n255\n");
            for(b=0;b<480;b=b+1)for(a=0;a<640;a=a+1)begin
                x=a;y=b;#1;
                if((^rgb)===1'bx)$fatal(1,"UI X pixel");
                $fwrite(fd,"%c%c%c",rgb[23:16],rgb[15:8],rgb[7:0]);
            end
            $fclose(fd);
        end
    endtask
    integer i,fd,b0,b1,b2,discard,row,col;
    initial begin
        fd=$fopen("ui_common_bg.bmp","rb");
        if(!fd)$fatal(1,"UI background missing");
        for(i=0;i<54;i=i+1)discard=$fgetc(fd);
        for(row=479;row>=0;row=row-1)for(col=0;col<640;col=col+1)begin
            b0=$fgetc(fd);b1=$fgetc(fd);b2=$fgetc(fd);
            if(b0<0 || b1<0 || b2<0)$fatal(1,"short UI BMP");
            bg[row*640+col]={b2[7:0],b1[7:0],b0[7:0]};
        end
        $fclose(fd);
        repeat(4)@(negedge clk);rst_n=1;
        snapshot;
        pixel(176,272,24'h6ef5ff);
        x=208;y=160;#1;
        if(art_rgb!==bg[y*640+x])$fatal(1,"baked TITLE label covered");
        capture("title");
        state=2;song=0;
        pixel(56,200,24'h6ef5ff);pixel(336,200,24'h7e91b5);
        pixel(112,256,24'h6ef5ff);pixel(392,256,24'h101a2d);
        capture("select_a");
        song=1;
        pixel(56,200,24'h7e91b5);pixel(336,200,24'h6ef5ff);
        pixel(112,256,24'h101a2d);pixel(392,256,24'h6ef5ff);
        capture("select_b");
        state=5;
        for(i=0;i<256;i=i+1)begin
            p=i;g=255-i;m=i^85;max_c=i^170;c=i;snapshot;
            check_number(i,400,144,4,24'h6ef5ff);
            check_number(255-i,400,200,4,24'hffd055);
            check_number(i^85,400,256,4,24'hff728b);
            check_number(i^170,400,312,4,24'he8faff);
            state=3;check_number(i,528,88,4,24'he8faff);state=5;
        end
        p=2;g=1;m=1;c=1;max_c=2;snapshot;
        capture("result");
        // Digits must hold until a new frame snapshot, even if inputs change.
        p=255;g=255;m=255;max_c=255;
        repeat(4)@(negedge clk);
        check_number(2,400,144,4,24'h6ef5ff);
        check_number(2,400,312,4,24'he8faff);
        state=3;judge=1;flash=180;
        x=128;y=16;#1;
        if(art_rgb!==bg[y*640+x])$fatal(1,"baked PLAY header covered");
        check_word("PERFECT",512,160,24'h6ef5ff);capture("play_perfect");
        judge=2;check_word("GOOD",512,160,24'hffd055);capture("play_good");
        judge=3;check_word("MISS",512,160,24'hff728b);capture("play_miss");
        flash=0;pixel(512,160,24'h101a2d);capture("play_idle");
        state=4;check_word("SW2 RESUME",216,224,24'he8faff);capture("pause");
        pixel(192,176,24'hffd055);
        // Pause is a local panel; the lower judge line and background remain.
        pixel(256,396,24'hffe057);
        x=20;y=240;#1;if(rgb!==bg[y*640+x])$fatal(1,"pause overcovered background");
        rst_n=0;state=5;repeat(3)@(negedge clk);
        check_number(0,400,144,4,24'h6ef5ff);
        check_number(0,400,312,4,24'he8faff);
        $display("PASS: S3 UI golden pixels=%0d, five counters 0..255, judgement words, cursor, pause, reset, BAKED_LABELS and 9 actual RTL frames",checks);
        $finish;
    end
endmodule
