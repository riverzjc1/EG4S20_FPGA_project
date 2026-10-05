`timescale 1ns/1ps
module tb_m2v_demo_audio;
    reg sd_clk=0,game_clk=0,rst_n=0,live=0,playing=0;
    always #5 sd_clk=~sd_clk;
    initial begin #3;forever #10 game_clk=~game_clk;end
    wire req,busy,tick,valid;wire [31:0] addr;wire signed [23:0] pcm;
    reg [7:0] data=0;reg dv=0,done=0;
    wire fault;
    m2v_demo_audio #(.SAMPLE_COUNT(1800)) dut(.dynamic_enable(1'b0),.dynamic_lba(32'd0),.dynamic_samples(23'd0),.menu_mode(1'b0),.intro_mode(1'b0),
        .rst_n(rst_n),.sd_clk(sd_clk),.game_clk(game_clk),.session_live(live),.media_ready(1'b1),
        .take(tick),.sector_req(req),.sector_addr(addr),.sector_data(data),
        .sector_valid(dv),.sector_end(done),.busy(busy),.sample_position(),.sample_advance(),.pcm(pcm),.song_select(1'b0),.primed(),.underflow(fault));
    m2v_pcm_sequence #(.CONTINUOUS(1)) clock_source(.clk(game_clk),.rst_n(rst_n),
        .enable(playing),.restart(!live),.sample_tick(tick),.sample_valid(valid),.sample_left(),.sample_right());
    reg [15:0] samples[0:1919999];
    integer fd,n,i,base,reads=0,expected=0,checks=0,saved;
    reg [7:0] lo,hi;
    initial begin
        fd=$fopen("demo.pcm","rb");if(!fd)$fatal(1,"demo asset missing");
        for(i=0;i<1800;i=i+1)begin lo=$fgetc(fd);hi=$fgetc(fd);samples[i]={hi,lo};end
        $fclose(fd);
    end
    // Variable response latency and byte spacing, then a long but bounded stall.
    always begin
        @(posedge sd_clk);
        if(req)begin
            base=(addr-8192)*256;reads=reads+1;
            repeat(reads%3==0 ? 60000:37)@(negedge sd_clk);
            for(n=0;n<512;n=n+1)begin
                data=base+n/2<1800 ? (n%2 ? samples[base+n/2][15:8]:samples[base+n/2][7:0]):0;
                dv=1;@(negedge sd_clk);dv=0;repeat(16)@(negedge sd_clk);
            end
            done=1;@(negedge sd_clk);done=0;
        end
    end
    always @(posedge game_clk)if(rst_n && live && tick)begin
        if(expected<1800)begin
            if(pcm!=={samples[expected],8'b0})$fatal(1,"PCM order/sign expected index=%0d got=%h",expected,pcm);
            expected=expected+1;checks=checks+1;
        end else if(pcm!==0)$fatal(1,"PCM end must be silent");
        if(fault)$fatal(1,"FIFO underflow");
    end
    initial begin
        #103;rst_n=1;live=1;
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
        $display("PASS: M1 Demo PCM actual master conversion checked=%0d sectors=%0d pause/wrap/end/restart",checks,reads);$finish;
    end
    initial begin #100000000;$fatal(1,"timeout");end
endmodule
