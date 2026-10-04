`timescale 1ns/1ps
// Final formal-media path, real SD SPI, official SDRAM controller/reference RAM.
module tb_m2v_s4_m1_media #(parameter FORMAL_SONG=0,parameter FULLSCREEN=0);
    reg game_clk=0,sd_clk=0,mem_clk=0,pix_clk=0,serial_clk=0,shifted=0,rst_n=0;
    always #10 game_clk=~game_clk;
    always #5 sd_clk=~sd_clk;
    always #10 mem_clk=~mem_clk;
    always #4 serial_clk=~serial_clk;
    initial begin #3;forever #20 pix_clk=~pix_clk;end
    always @(mem_clk)shifted<=#8 mem_clk;
    reg start=0,pause=0,load=0;
    wire ready,written,initialized,cs,sck,mosi,miso;
    wire sdram_clk,ras,cas,we;wire [1:0] ba;wire [10:0] address;wire [3:0] dqm;wire [31:0] dq;
    wire [2:0] state;wire [15:0] ms;wire displayed,wo,ru,pe,ao;
    tri1 sda;
    m2v_system_top #(.SDRAM_CLK_HZ(50000000),.PRACTICE(1),.FORMAL_MEDIA(1),.FORMAL_SONG(FORMAL_SONG),.INTRO_MS(1),.SPI_LOW_DIV(0)) dut(
        .uart_rx(1'b1),.uart_tx(),.upload_status(),
        .auto_mode(1'b0),
        .rst_n(rst_n),.game_clk(game_clk),.sd_clk(sd_clk),.mem_clk(mem_clk),.mem_clk_shifted(shifted),
        .pix_clk(pix_clk),.serial_clk(serial_clk),.cmd_start(start),.cmd_next(1'b0),.cmd_pause(pause),.key_rise(4'd0),
        .load_start(load),.load_sector(32'd4096),.load_ready(ready),.write_done(written),.sd_initialized(initialized),
        .manual_next(1'b0),.auto_enable(1'b0),.auto_tick(1'b0),.sd_cs(cs),.sd_sck(sck),.sd_mosi(mosi),.sd_miso(miso),
        .sdram_clk(sdram_clk),.ras_n(ras),.cas_n(cas),.we_n(we),.ba(ba),.address(address),.dqm(dqm),.dq(dq),
        .d0(),.d1(),.d2(),.dc(),.ddc_scl(),.ddc_sda(sda),.game_ui_state(state),.game_time_ms(ms),
        .display_valid(displayed),.display_bank(),.write_overflow(wo),.read_underflow(ru),.protocol_error(pe),.audio_overflow(ao));
    m2v_sd_card_model #(.FORMAL_MEDIA(1),.FULLSCREEN(FULLSCREEN)) card(.cs(cs),.sck(sck),.mosi(mosi),.miso(miso),.read_commands());
    IS42s32200 memory(.Dq(dq),.Addr(address),.Ba(ba),.Clk(sdram_clk),.Cke(1'b1),.Cs_n(1'b0),.Ras_n(ras),.Cas_n(cas),.We_n(we),.Dqm(dqm));
    integer writes=0,pixels=0,samples=0,offset,saved,saved_ms;
    reg monitor_audio=0;
    reg [23:0] expected;
    always @(posedge sd_clk)if(rst_n && dut.write_valid)begin
        offset=54+writes*3;
        if(dut.write_rgb!=={card.image[offset+2],card.image[offset+1],card.image[offset]})$fatal(1,"M1 formal BMP decode");
        writes=writes+1;
    end
    always @(posedge pix_clk)begin
        #2;
        if(rst_n && dut.pixel_valid)begin
            offset=54+((479-dut.pixel_y)*640+dut.pixel_x)*3;
            expected={card.image[offset+2],card.image[offset+1],card.image[offset]};
            if(dut.background_rgb!==expected)$fatal(1,"M1 formal SDRAM pixel");
            pixels=pixels+1;
        end
    end
    always @(posedge game_clk)if(rst_n)begin
        if(wo||ru||pe||ao)$fatal(1,"M1 sticky fault");
        if(monitor_audio && dut.audio_take)begin
            if(dut.demo_pcm!=={card.pcm[samples*2+1],card.pcm[samples*2],8'b0})$fatal(1,"M1 SPI PCM order %0d",samples);
            samples=samples+1;
        end
    end
    task command(input integer p);
        begin @(negedge game_clk);if(p)pause=1;else start=1;
            @(negedge game_clk);pause=0;start=0;end
    endtask
    initial begin
        #203;rst_n=1;wait(initialized && ready);@(negedge sd_clk);load=1;@(negedge sd_clk);load=0;
        wait(written);if(writes!=307200)$fatal(1,"M1 BMP short");
        wait(displayed && state==1);command(0);wait(state==2);
        wait(dut.formal_media.audio.wbin>=768);monitor_audio=1;command(0);
        wait(samples==600);command(1);wait(state==4);@(negedge game_clk);
        saved=samples;saved_ms=ms;
        repeat(20000)@(negedge game_clk);
        if(samples!=saved||ms!=saved_ms)$fatal(1,"M1 pause drift");
        command(1);wait(samples>=1200 && pixels>=307200);monitor_audio=0;
        $display("INFO: formal_song=%0d fullscreen=%0d",FORMAL_SONG,FULLSCREEN);
        $display("PASS: M1 real SPI formal BMP/SDRAM/PCM writes=%0d pixels=%0d samples=%0d sectors=%0d pause/resume",writes,pixels,samples,card.read_commands);$finish;
    end
    initial begin #1000000000;$fatal(1,"M1 media timeout");end
endmodule
