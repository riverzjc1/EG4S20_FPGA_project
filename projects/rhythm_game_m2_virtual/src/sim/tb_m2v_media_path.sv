`timescale 1ns/1ps
// Simulation boundary: official BMP RTL, sector service model, clocked frame
// store, official raster timing. No SD SPI or SDRAM pin timing is claimed here.
module tb_m2v_media_path;
    localparam integer N = 640*480, BYTES = 54+N*3;
    reg clk=0, pix_clk=0, rst=1, video_rst=1;
    always #10 clk=~clk;
    always #20 pix_clk=~pix_clk; // official example's 25 MHz (~59.52 Hz)
    reg load_start=0, ack=0, valid=0, sec_end=0;
    reg [7:0] sec_data=0;
    reg [31:0] load_sector=0;
    wire ready, req, sec_req, wr;
    wire [31:0] sec_addr;
    wire [23:0] data;
    reg [7:0] card[0:2*BYTES-1];
    reg [23:0] frame0[0:N-1], frame1[0:N-1];
    integer write_count=0, bank=0, requests=0, fd, got, i, a, base, b;
    reg corrupt_header=0;
    wire hs, vs, de;
    wire pcm_valid;
    wire signed [23:0] pcm_l, pcm_r;
    integer cycles=0, samples=0, last_sample=-1;
    integer x, y, pixels, clocks, hs_low, vs_low, out_file, frames;
    reg selected=0;
    reg [23:0] read_pixel, expected;

    bmp_read dut(.clk(clk),.rst(rst),.ready(ready),
        .scan_start(1'b0),.scan_start_sector(32'd0),.scan_max_sector(32'd0),
        .scan_target_count(3'd1),.scan_done(),.scan_found_valid(),
        .scan_found_sector(),.scan_found_total(),.state_code(),
        .load_start(load_start),.load_abort(1'b0),.load_sector(load_sector),
        .sd_init_done(1'b1),.bmp_width(16'd640),.bmp_height(16'd480),
        .write_req(req),.write_req_ack(ack),.sd_sec_read(sec_req),
        .sd_sec_read_addr(sec_addr),.sd_sec_read_data(sec_data),
        .sd_sec_read_data_valid(valid),.sd_sec_read_end(sec_end),
        .bmp_data_wr_en(wr),.bmp_data(data));
    color_bar timing(.clk(pix_clk),.rst(video_rst),.hs(hs),.vs(vs),.de(de),
        .rgb_r(),.rgb_g(),.rgb_b());
    m2v_pcm_sequence pcm(.clk(clk),.rst_n(~rst),.enable(1'b1),
        .restart(1'b0), .sample_tick(), .sample_valid(pcm_valid),.sample_left(pcm_l),.sample_right(pcm_r));

    // Delay each sector and insert byte gaps. SD addresses are sector units.
    initial begin
        wait (!rst);
        forever begin
            wait(sec_req);
            a=sec_addr;
            if (a>=4096) begin base=BYTES; a=a-4096; end else base=0;
            requests=requests+1;
            repeat (3+(a%7)) @(negedge clk);
            for (b=0;b<512;b=b+1) begin
                @(negedge clk);
                valid=1;
                if ((a*512+b)<BYTES) sec_data=card[base+a*512+b];
                else sec_data=8'hff;
                if (corrupt_header && a==0 && b==0) sec_data=0;
                @(negedge clk); valid=0;
                if (b%31==0) repeat(2) @(negedge clk);
            end
            @(negedge clk); sec_end=1;
            @(negedge clk); sec_end=0;
            repeat(3) @(negedge clk);
        end
    end

    // Delayed admission by the frame writer (not per-pixel backpressure:
    // official bmp_read has no per-pixel ready input).
    initial begin
        forever begin
            wait(req); repeat(13) @(negedge clk); ack=1;
            @(negedge clk); ack=0; wait(!req);
        end
    end
    // Synchronous behavioural SDRAM write port, bottom-up BMP -> top-down RGB.
    always @(posedge clk) begin
        if (!rst && wr) begin
            if (write_count>=N) $fatal(1,"frame write overflow");
            if (data !== {card[bank*BYTES+54+3*write_count+2],
                          card[bank*BYTES+54+3*write_count+1],
                          card[bank*BYTES+54+3*write_count]})
                $fatal(1,"BMP decode mismatch bank=%0d pixel=%0d",bank,write_count);
            if(bank==0) frame0[(479-write_count/640)*640+write_count%640] <= data;
            else frame1[(479-write_count/640)*640+write_count%640] <= data;
            write_count <= write_count+1;
        end
    end
    // Check the running audio cadence throughout image loading and scanning.
    always @(negedge clk) if(!rst) begin
        cycles=cycles+1;
        if(pcm_valid) begin
            if(last_sample>=0 && cycles-last_sample!=1041 && cycles-last_sample!=1042)
                $fatal(1,"audio cadence invalid");
            if(pcm_l!==pcm_r || (^pcm_l)===1'bx) $fatal(1,"invalid PCM");
            last_sample=cycles; samples=samples+1;
        end
    end

    task load_frame(input integer which);
        begin
            @(negedge clk); bank=which; write_count=0;
            load_sector=which==0?0:4096; load_start=1;
            @(negedge clk); load_start=0;
            wait(!ready); wait(ready); @(negedge clk);
            if(write_count!=N) $fatal(1,"wrong decoded pixel count %0d",write_count);
            $display("PASS: official BMP bank=%0d decoded/checked pixels=%0d",bank,write_count);
        end
    endtask

    initial begin
        fd=$fopen("../../assets/card_image_0.bmp","rb");
        if(fd==0) $fatal(1,"missing image0");
        got=$fread(card,fd,0,BYTES); $fclose(fd);
        if(got!=BYTES) $fatal(1,"short image0");
        fd=$fopen("../../assets/card_image_1.bmp","rb");
        if(fd==0) $fatal(1,"missing image1");
        got=$fread(card,fd,BYTES,BYTES); $fclose(fd);
        if(got!=BYTES) $fatal(1,"short image1");
        repeat(4) @(negedge clk); rst=0;
        // Invalid signature must not start any frame write.
        corrupt_header=1; load_start=1;
        @(negedge clk); load_start=0;
        wait(!ready); wait(ready); @(negedge clk);
        if(write_count!=0 || req) $fatal(1,"invalid BMP accepted");
        corrupt_header=0;
        $display("PASS: invalid BMP signature rejected");
        load_frame(0); load_frame(1);
        @(negedge pix_clk); video_rst=0;
        // Two full frames, selecting only at the vsync boundary.
        @(negedge vs); @(negedge pix_clk);
        for(frames=0;frames<2;frames=frames+1) begin
            selected=frames; x=0; y=0; pixels=0; clocks=0; hs_low=0; vs_low=0;
            if(frames==0) out_file=$fopen("artifacts/media_frame0.ppm","wb");
            else out_file=$fopen("artifacts/media_frame1.ppm","wb");
            if(out_file==0) $fatal(1,"capture open failed");
            $fwrite(out_file,"P6\n640 480\n255\n");
            repeat(800*525) begin
                clocks=clocks+1;
                if(!hs) hs_low=hs_low+1;
                if(!vs) vs_low=vs_low+1;
                if(de) begin
                    // Behavioural array read at the pixel sampling edge (no
                    // SDRAM latency model); compare independent BMP bytes.
                    if(selected) read_pixel=frame1[y*640+x];
                    else read_pixel=frame0[y*640+x];
                    base=selected*BYTES+54+((479-y)*640+x)*3;
                    expected={card[base+2],card[base+1],card[base]};
                    if(read_pixel!==expected) $fatal(1,"scan mismatch (%0d,%0d)",x,y);
                    $fwrite(out_file,"%c%c%c",read_pixel[23:16],read_pixel[15:8],read_pixel[7:0]);
                    pixels=pixels+1;
                    if(x==639) begin x=0; y=y+1; end else x=x+1;
                end
                @(negedge pix_clk);
            end
            $fclose(out_file);
            if(pixels!=N || y!=480 || hs_low!=96*525 || vs_low!=2*800)
                $fatal(1,"raster mismatch pixels=%0d hs=%0d vs=%0d",pixels,hs_low,vs_low);
            $display("PASS: scan bank=%0d pixels=%0d total=%0d HS=%0d VS=%0d",selected,pixels,clocks,hs_low,vs_low);
        end
        if(samples<1000) $fatal(1,"insufficient concurrent audio");
        $display("PASS: media path sectors=%0d audio_samples=%0d",requests,samples);
        $finish;
    end
    initial begin #250_000_000; $fatal(1,"media path timeout"); end
endmodule

module tb_m2v_720_timing;
    reg clk=0, rst=1;
    always #6.734007 clk=~clk; // 74.25 MHz simulation clock, not a PLL proof
    wire hs,vs,de;
    integer n,pixels=0,hactive=0,vactive=0;
    color_bar #(.H_ACTIVE(1280),.H_FP(110),.H_SYNC(40),.H_BP(220),
        .V_ACTIVE(720),.V_FP(5),.V_SYNC(5),.V_BP(20),.HS_POL(1'b1),.VS_POL(1'b1))
        timing(.clk(clk),.rst(rst),.hs(hs),.vs(vs),.de(de),.rgb_r(),.rgb_g(),.rgb_b());
    initial begin
        repeat(4) @(negedge clk); rst=0;
        @(posedge vs); @(negedge clk);
        repeat(1650*750) begin
            if(de) pixels=pixels+1;
            if(hs) hactive=hactive+1;
            if(vs) vactive=vactive+1;
            @(negedge clk);
        end
        if(pixels!=1280*720 || hactive!=40*750 || vactive!=5*1650)
            $fatal(1,"720p geometry invalid");
        $display("PASS: 720p timing pixels=%0d total=1237500 HS=%0d VS=%0d",pixels,hactive,vactive);
        $finish;
    end
    initial begin #50_000_000; $fatal(1,"720p timeout"); end
endmodule
