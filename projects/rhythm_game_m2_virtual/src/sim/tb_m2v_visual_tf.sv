`timescale 1ns/1ps
module tb_m2v_visual_tf;
    reg clk=0,sd=0,rst=0,start=0;always #10 clk=~clk;always #5 sd=~sd;
    reg [7:0] card[0:16383],data=0;reg valid=0,done=0;
    wire req,busy,busy_sd,recover,fault,record_valid,bv,abort,prepared,committed,idle;
    wire [31:0] addr,audio_lba;wire [22:0] samples,packet_samples;
    wire [7:0] bd,event_count,event_data;wire [2:0] images,status;wire [1:0] caps;
    wire ew;wire [9:0] ea;wire store_busy,chart_valid;wire [10:0] notes;
    wire [43:0] counts;wire [91:0] targets;wire [3:0] target_valid;
    m2v_chart_tf #(.LIBRARY_ENABLE(1),.EVENT_ENABLE(1),.BOOT_AUTOSTART(0),.TIMEOUT_CYCLES(20000),.SD_TIMEOUT_CYCLES(30000)) loader(
        .rst_n(rst),.clk(clk),.sd_clk(sd),.sd_initialized(1'b1),.sector_data(data),.sector_valid(valid),.sector_end(done),
        .sector_req(req),.sector_addr(addr),.busy_sd(busy_sd),.sd_recover(recover),.boot_busy(busy),.fault(fault),
        .boot_data(bd),.boot_valid(bv),.boot_abort(abort),.chart_prepared(prepared),.chart_committed(committed),.chart_failed(status==4),.chart_idle(!store_busy),
        .load_start(start),.load_package(1'b1),.header_only(1'b0),.load_slot_a(32'd262144),.load_slot_b(32'd294912),
        .packet_samples(packet_samples),.record_valid(record_valid),.audio_samples(samples),.audio_lba(audio_lba),
        .capabilities(caps),.event_count(event_count),.image_count(images),.event_write(ew),.event_address(ea),.event_data(event_data));
    m2v_custom_chart #(.LIBRARY_ENABLE(1)) store(.clk(clk),.rst_n(rst),.allow_upload(busy),.package_mode(1'b1),.package_samples(packet_samples),
        .rx_data(bd),.rx_valid(bv),.rx_error(abort),.tx_data(),.tx_valid(),.tx_ready(1'b1),.heads(44'd0),
        .targets(targets),.counts(counts),.target_valid(target_valid),.valid(chart_valid),.song(),.note_count(notes),.status(status),.busy(store_busy),.committed(committed),.prepared(prepared),.generation());
    reg [2:0] ui=2;reg [22:0] pos=0;wire bg_valid,blackout;wire [2:0] bg;wire [7:0] executed;
    m2v_visual_events player(.builtin_script(1'b0),.prepare_accepted(1'b1),.prepare_valid(),.prepare_id(),.prepare_due(),.clk(clk),.rst_n(rst),.load_busy(busy),.selected_ready(record_valid),
        .event_write(ew),.event_address(ea),.event_data(event_data),.event_count(event_count),.ui_state(ui),.sample_position(pos),
        .background_valid(bg_valid),.background_id(bg),.blackout(blackout),.spectrum_mode(),.wave(),.executed_count(executed));
    integer index=0,base=0,divider=0,reads=0,rounds=0,commits=0;reg flight=0,truncated=0;
    always @(posedge clk)if(committed)commits=commits+1;
    always @(negedge sd)begin
        valid=0;done=0;
        if(!rst || recover)flight=0;
        else if(!flight && req)begin
            if(addr>=262144 && addr<262160)base=(addr-262144)*512;
            else if(addr>=294912 && addr<294928)base=8192+(addr-294912)*512;
            else $fatal(1,"event metadata escaped bank %0d",addr);
            index=0;divider=0;flight=1;reads=reads+1;
        end else if(flight)begin
            divider=divider+1;
            if(divider==8)begin
                divider=0;
                if(!truncated || base%8192<6656 || index<120)begin data=card[base+index];valid=1;index=index+1;end
                if(index==512)begin done=1;flight=0;end
            end
        end
    end
    function [15:0] crc_byte(input [15:0] c,input [7:0] d);
        reg [15:0] v;integer b;
        begin v=c^{d,8'd0};for(b=0;b<8;b=b+1)v=v[15] ? (v<<1)^16'h1021:v<<1;crc_byte=v;end
    endfunction
    task header_b;integer n;reg [15:0] c;
        begin card[8200]=2;c=16'hffff;for(n=8192;n<8206;n=n+1)c=crc_byte(c,card[n]);card[8206]=c;card[8207]=c>>8;end
    endtask
    task load(input bit expect_fault,input bit expect_valid);integer watchdog;
        begin
            ui=2;pos=0;@(negedge clk);start=1;repeat(8)@(negedge clk);start=0;watchdog=0;
            while(busy && watchdog<100000)begin @(negedge clk);watchdog=watchdog+1;end
            repeat(32)@(negedge clk);
            if(busy || fault!=expect_fault || record_valid!=expect_valid)$fatal(1,"visual TF round%0d state%0d fault%0d valid%0d",rounds,loader.state,fault,record_valid);
            rounds=rounds+1;
        end
    endtask
    task copy_b;integer n;begin for(n=0;n<8192;n=n+1)card[n+8192]=card[n];header_b;end endtask
    integer i,n,saved;reg [15:0] c;
    initial begin
        for(i=0;i<16384;i=i+1)card[i]=8'hff;
        $readmemh("visual.hex",card,0,8191);repeat(5)@(negedge clk);rst=1;repeat(12)@(negedge clk);
        load(0,1);if(notes!=1 || caps!=3 || images!=3 || event_count!=8 || audio_lba!=262160)$fatal(1,"metadata/chart mismatch");
        ui=6;pos=239999;repeat(300)@(negedge clk);if(bg!=2 || executed!=8)$fatal(1,"TF to player end-to-end");
        copy_b;load(0,1);if(audio_lba!=294928)$fatal(1,"new bank not selected");
        card[8192+6656]^=1;saved=commits;load(1,1);
        if(audio_lba!=262160 || commits!=saved+1)$fatal(1,"bad event CRC committed chart or failed fallback");
        copy_b;card[8192+6656+4]=5;
        c=16'hffff;for(n=8192+6656;n<8192+6656+64;n=n+1)c=crc_byte(c,card[n]);card[8232]=c;card[8233]=c>>8;
        c=16'hffff;for(n=8224;n<8254;n=n+1)c=crc_byte(c,card[n]);card[8254]=c;card[8255]=c>>8;
        load(1,1);if(audio_lba!=262160)$fatal(1,"syntactically invalid but CRC-correct event accepted");
        copy_b;card[8229]=7;load(1,1);if(caps!=3)$fatal(1,"bad capability leaked");
        $readmemh("listen.hex",card,8192,16383);header_b;saved=commits;load(0,1);
        if(caps!=2 || commits!=saved || audio_lba!=294928)$fatal(1,"LISTEN-only tried to commit nonexistent PLAY chart");
        ui=6;pos=239999;repeat(300)@(negedge clk);if(bg!=2 || executed!=8)$fatal(1,"LISTEN-only events missing");
        $readmemh("empty_event.hex",card,8192,16383);header_b;load(0,1);if(event_count!=0)$fatal(1,"optional empty events");
        copy_b;card[8208]=8'hff;load(1,1);if(audio_lba!=262160)$fatal(1,"uncommitted bank selected");
        for(i=8192;i<16384;i=i+1)card[i]=8'hff;
        saved=commits;truncated=1;load(1,0);truncated=0;
        if(commits!=saved || !chart_valid || notes!=1)$fatal(1,"half event packet modified committed chart");
        load(0,1);
        $display("PASS: VISUAL TF rounds=%0d sectors=%0d real FIFO / chart staging / EVENT CRC grammar / matching bank fallback / LISTEN-only / timeout / recovery",rounds,reads);$finish;
    end
endmodule
