`timescale 1ns/1ps
module tb_m2v_s4_library_audio;
    reg sd_clk=0,game_clk=0,rst_n=0,live=0,playing=0;
    always #5 sd_clk=~sd_clk;initial begin #3;forever #10 game_clk=~game_clk;end
    reg [31:0] first=262160;reg [22:0] total=4320000;
    wire req,busy,tick,initialized,cs,sck,mosi,miso,dv,done,fault;
    wire [31:0] addr;wire [7:0] data;wire signed [23:0] pcm;wire [22:0] position;
    m2v_demo_audio #(.DYNAMIC_AUDIO(1),.SAMPLE_BITS(23),.SONG2_ENABLE(1)) dut(
        .dynamic_enable(1'b1),.dynamic_lba(first),.dynamic_samples(total),.rst_n(rst_n),.sd_clk(sd_clk),.game_clk(game_clk),
        .session_live(live),.media_ready(initialized),.take(tick),.song_select(1'b1),.intro_mode(1'b0),.menu_mode(1'b0),
        .sector_req(req),.sector_addr(addr),.sector_data(data),.sector_valid(dv),.sector_end(done),.busy(busy),
        .pcm(pcm),.sample_position(position),.sample_advance(),.primed(),.underflow(fault));
    m2v_pcm_sequence #(.CONTINUOUS(1)) clock_source(.clk(game_clk),.rst_n(rst_n),.enable(playing),.restart(!live),
        .sample_tick(tick),.sample_valid(),.sample_left(),.sample_right());
    sd_card_top #(.SPI_LOW_SPEED_DIV(0),.SPI_HIGH_SPEED_DIV(0)) reader(
        .clk(sd_clk),.rst(!rst_n),.SD_nCS(cs),.SD_DCLK(sck),.SD_MOSI(mosi),.SD_MISO(miso),.sd_init_done(initialized),
        .sd_sec_read(req),.sd_sec_read_addr(addr),.sd_sec_read_data(data),.sd_sec_read_data_valid(dv),.sd_sec_read_end(done),
        .sd_sec_write(1'b0),.sd_sec_write_addr(32'd0),.sd_sec_write_data(8'd0),.sd_sec_write_data_req(),.sd_sec_write_end());
    m2v_sd_card_model #(.SONG_LIBRARY(1),.TOKEN_DELAY(100)) card(.cs(cs),.sck(sck),.mosi(mosi),.miso(miso),.read_commands());
    integer checked=0,expected=0,slot=3,reads=0,saved;
    reg [23:0] correct;
    always @(posedge game_clk)if(live && playing && tick)begin
        correct=slot==3 ? {card.library_pcm3[expected*2+1],card.library_pcm3[expected*2],8'd0}:{card.library_pcm4[expected*2+1],card.library_pcm4[expected*2],8'd0};
        if(pcm!==correct)$fatal(1,"library PCM source/order %0d index=%0d got=%h expected=%h",slot,expected,pcm,correct);
        if(fault)$fatal(1,"library audio underflow");
        expected=expected+1;checked=checked+1;
    end
    always @(posedge sd_clk)if(req)begin
        if(addr<first || addr>=first+64)$fatal(1,"library PCM address %0d wanted %0d",addr,first);
        reads=reads+1;
    end
    task session(input integer song,input integer count);
        begin
            playing=0;live=0;wait(!busy);repeat(40)@(negedge game_clk);
            slot=song;first=song==3 ? 262160:327696;total=song==3 ? 4320000:4800000;
            repeat(40)@(negedge game_clk);expected=0;live=1;wait(dut.wbin>=768);playing=1;
            wait(expected>=count/2);@(negedge game_clk);playing=0;saved=position;
            repeat(5000)@(negedge game_clk);if(position!=saved)$fatal(1,"library audio pause");
            playing=1;wait(expected>=count);@(negedge game_clk);playing=0;live=0;
            wait(!busy);
        end
    endtask
    initial begin
        #103;rst_n=1;wait(initialized);repeat(5000)@(negedge sd_clk);
        session(3,1800);session(4,1800);session(3,600);session(4,600);
        $display("PASS: LIBRARY real SPI dynamic PCM03-04 samples=%0d reads=%0d pause/replay/source-CDC",checked,reads);$finish;
    end
    initial begin #500000000;$fatal(1,"library PCM timeout");end
endmodule
