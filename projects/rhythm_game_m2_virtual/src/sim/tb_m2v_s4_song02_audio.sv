`timescale 1ns/1ps
module tb_m2v_s4_song02_audio;
    reg sd_clk=0,game_clk=0,rst_n=0,live=0,playing=0,media_ready=0;
    always #5 sd_clk=~sd_clk;
    initial begin #3;forever #10 game_clk=~game_clk;end
    wire req,busy,tick,valid;wire [31:0] addr;wire signed [23:0] pcm;
    wire [7:0] data;wire dv,done,initialized,cs,sck,mosi,miso;
    wire fault;
    m2v_demo_audio #(.SAMPLE_COUNT(1800),.SAMPLE_BITS(23),.SONG2_ENABLE(1),.SONG2_SAMPLES(1800)) dut(.dynamic_enable(1'b0),.dynamic_lba(32'd0),.dynamic_samples(23'd0),.menu_mode(1'b0),.intro_mode(1'b0),
        .rst_n(rst_n),.sd_clk(sd_clk),.game_clk(game_clk),.session_live(live),.media_ready(media_ready),
        .take(tick),.sector_req(req),.sector_addr(addr),.sector_data(data),
        .sector_valid(dv),.sector_end(done),.busy(busy),.sample_position(),.sample_advance(),.pcm(pcm),.song_select(1'b1),.primed(),.underflow(fault));
    m2v_pcm_sequence #(.CONTINUOUS(1)) clock_source(.clk(game_clk),.rst_n(rst_n),
        .enable(playing),.restart(!live),.sample_tick(tick),.sample_valid(valid),.sample_left(),.sample_right());
    reg [15:0] samples[0:1919999];
    integer fd,n,i,base,reads=0,expected=0,checks=0,saved;
    reg [7:0] lo,hi;
    initial begin
        fd=$fopen("../assets/songs/song02_v10/audio/song02_48k_mono_s16le.pcm","rb");if(!fd)$fatal(1,"demo asset missing");
        for(i=0;i<1800;i=i+1)begin lo=$fgetc(fd);hi=$fgetc(fd);samples[i]={hi,lo};end
        $fclose(fd);
    end
    // Final registered FIFO admission tested against the real CMD17 SPI RTL.
    sd_card_top #(.SPI_LOW_SPEED_DIV(0),.SPI_HIGH_SPEED_DIV(0)) reader(
        .clk(sd_clk),.rst(!rst_n),.SD_nCS(cs),.SD_DCLK(sck),.SD_MOSI(mosi),.SD_MISO(miso),
        .sd_init_done(initialized),.sd_sec_read(req),.sd_sec_read_addr(addr),
        .sd_sec_read_data(data),.sd_sec_read_data_valid(dv),.sd_sec_read_end(done),
        .sd_sec_write(1'b0),.sd_sec_write_addr(32'd0),.sd_sec_write_data(8'd0),
        .sd_sec_write_data_req(),.sd_sec_write_end());
    m2v_sd_card_model #(.FORMAL_MEDIA(1),.FULLSCREEN(1),.TOKEN_DELAY(100),.SONG2_SUPPORT(1)) card(
        .cs(cs),.sck(sck),.mosi(mosi),.miso(miso),.read_commands());
    always @(posedge sd_clk)if(req)begin
        if(addr<32768 || addr>=32776)$fatal(1,"Song02 native LBA mismatch %0d",addr);
        reads=reads+1;
    end
    always @(posedge game_clk)if(rst_n && live && tick)begin
        if(expected<1800)begin
            if(pcm!=={samples[expected],8'b0})$fatal(1,"PCM order/sign expected index=%0d got=%h",expected,pcm);
            expected=expected+1;checks=checks+1;
        end else if(pcm!==0)$fatal(1,"PCM end must be silent");
        if(fault)$fatal(1,"FIFO underflow");
    end
    initial begin
        #103;rst_n=1;wait(initialized);
        // Vendor init flag rises at CMD41, before CMD16 accepts a pulsed read.
        // Production waits for the completed BMP; emulate that settled bus here.
        repeat(5000)@(negedge sd_clk);media_ready=1;live=1;
        wait(dut.wbin>=768);@(negedge game_clk);playing=1;
        wait(expected==1100);@(negedge game_clk);playing=0;saved=dut.rbin;
        repeat(5000)@(negedge game_clk);
        if(dut.rbin!=saved || expected!=1100)$fatal(1,"pause position drift");
        playing=1;wait(expected==1800);repeat(6000)@(negedge game_clk);playing=0;
        // Session restart even when an SD sector is in flight must drain it.
        live=0;repeat(100)@(negedge game_clk);expected=0;live=1;
        wait(dut.wbin>=768);playing=1;wait(expected==300);wait(busy);@(negedge game_clk);playing=0;
        live=0;wait(!busy);repeat(20)@(negedge game_clk);
        expected=0;live=1;wait(dut.wbin>=768);playing=1;wait(expected==600);playing=0;
        #100;
        if(fault)$fatal(1,"sticky fault");
        $display("PASS: Song02 real SPI runtime-selected audio FIFO checked=%0d sectors=%0d pause/wrap/end/restart",checks,reads);$finish;
    end
    initial begin #100000000;
        $display("INFO: M5 native progress initialized=%0d reads=%0d checked=%0d position=%0d",initialized,reads,checks,dut.played);
        #900000000;$fatal(1,"M5 native audio timeout");end
endmodule
