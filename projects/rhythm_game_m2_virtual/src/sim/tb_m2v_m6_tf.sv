`timescale 1ns/1ps
module tb_m2v_m6_tf;
    // Faster baud divider for long integration regression. Separate UART TB
    // verifies production 50MHz/115200; every byte here still crosses pins.
    reg game_clk=0,pix_clk=0,rst_n=0,uart_rx=1;
    reg sd_clk=0;always #5 sd_clk=~sd_clk;
    always #10 game_clk=~game_clk;
    always #19 pix_clk=~pix_clk;
    reg cmd_start=0,cmd_next=0,cmd_pause=0,auto_mode=0;
    reg [3:0] key_rise=0;
    reg [22:0] audio_position=0;
    reg audio_advance=0;
    wire [2:0] game_ui_state,upload_status;
    wire uart_tx,selected_song;
    reg pix_frame_start=0;
    integer frame_cycles=0;
    always @(negedge pix_clk)begin
        frame_cycles=frame_cycles+1;pix_frame_start=frame_cycles%101==0;
    end
    wire boot_busy,boot_valid,boot_abort,tf_fault,prepared,committed,failed,idle,tf_req,tf_busy_sd,tf_recover;
    wire [7:0] boot_data;wire [31:0] tf_addr;
    reg [7:0] sector_data=0;reg sector_valid=0,sector_end=0,initialized=1;
    reg [7:0] card[0:16383];
    integer delay_div=0,index=0,base=0,reads=0;reg flight=0,absent=0,truncated=0;
    m2v_chart_tf #(.CLK_HZ(921600),.TIMEOUT_CYCLES(20000),.SD_TIMEOUT_CYCLES(30000)) loader(.capabilities(),.event_count(),.image_count(),.event_write(),.event_address(),.event_data(),.packet_samples(),.record_valid(),.audio_samples(),.audio_lba(),.load_start(1'b0),.load_package(1'b0),.header_only(1'b0),.load_slot_a(32'd0),.load_slot_b(32'd0),
        .rst_n(rst_n),.clk(game_clk),.sd_clk(sd_clk),.sd_initialized(initialized),
        .sector_data(sector_data),.sector_valid(sector_valid),.sector_end(sector_end),
        .sector_req(tf_req),.sector_addr(tf_addr),.busy_sd(tf_busy_sd),.sd_recover(tf_recover),
        .boot_busy(boot_busy),.fault(tf_fault),.boot_data(boot_data),.boot_valid(boot_valid),.boot_abort(boot_abort),
        .chart_prepared(prepared),.chart_committed(committed),.chart_failed(failed),.chart_idle(idle));
    // Deliberately faster than production SPI: verifies FIFO backpressure and
    // the parser's header ACK pause across unrelated clock phases.
    always @(negedge sd_clk)begin
        sector_valid=0;sector_end=0;
        if(!rst_n || tf_recover)begin flight=0;index=0;delay_div=0;end
        else if(!flight && tf_req && !absent)begin
            if(tf_addr<131072 || tf_addr>131103)$fatal(1,"TF out of reserved range");
            base=(tf_addr-131072)*512;flight=1;index=0;delay_div=0;reads=reads+1;
        end else if(flight)begin
            delay_div=delay_div+1;
            if(delay_div==8)begin
                delay_div=0;
                if(!truncated || index<120)begin sector_data=card[base+index];sector_valid=1;index=index+1;end
                if(index==512)begin sector_end=1;flight=0;end
            end
        end
    end
    m2v_game_scene #(.GAME_CLK_HZ(921600),.INTRO_MS(1),.LIFECYCLE(1),.FORMAL_SONG(1),.EXTERNAL_PCM(1),
        .SONG2_ENABLE(1),.SONG2_FORMAL(1),.SAMPLE_BITS(23),.COUNT_BITS(11),.CUSTOM_ENABLE(1),.TF_CUSTOM_ENABLE(1),.WATCH_ENABLE(1),.MUSIC_VISUAL(0)) dut(.library_capabilities(2'd3),.visual_state(8'd0),.library_selected(),.library_available(32'd3),.library_ready(1'b1),.package_mode(1'b0),.package_packet_samples(23'd0),.library_samples(23'd0),
        .rst_n(rst_n),.game_clk(game_clk),.pix_clk(pix_clk),.enable(1'b0),.key_rise(key_rise),
        .cmd_start(cmd_start),.cmd_next(cmd_next),.cmd_pause(cmd_pause),.auto_mode(auto_mode),
        .uart_rx(uart_rx),.tf_boot_busy(boot_busy),.tf_boot_valid(boot_valid),.tf_boot_abort(boot_abort),.tf_fault(tf_fault),.tf_boot_data(boot_data),.tf_prepared(prepared),.tf_committed(committed),.tf_failed(failed),.tf_idle(idle),.uart_tx(uart_tx),.upload_status(upload_status),.pix_frame_start(pix_frame_start),
        .pixel_x(10'd0),.pixel_y(10'd0),.background_rgb(24'h123456),.demo_pcm(24'd0),
        .audio_position(audio_position),.audio_advance(audio_advance),.audio_take(),.audio_session_live(),.menu_mode(),
        .pixel_rgb(),.pcm_valid(),.pcm_left(),.pcm_right(),.game_time_ms(),.game_ui_state(game_ui_state),.selected_song(selected_song));
    wire [7:0] peer_data;
    wire peer_valid;
    m2v_uart #(.CLK_HZ(921600)) peer(.clk(game_clk),.rst_n(rst_n),.rx(uart_tx),.rx_data(peer_data),.rx_valid(peer_valid),.rx_error(),
        .tx_data(8'd0),.tx_valid(1'b0),.tx_ready(),.tx());
    reg [7:0] bytes[0:6199],ack[0:9];
    integer ack_index=0,acks=0,read_acks=0,rounds=0,checks=0;
    reg [15:0] ack_crc=16'hffff;
    function [15:0] crc_byte(input [15:0] c,input [7:0] d);
        reg [15:0] v;integer b;
        begin v=c^{d,8'd0};for(b=0;b<8;b=b+1)v=v[15] ? (v<<1)^16'h1021:v<<1;crc_byte=v;end
    endfunction
    always @(posedge game_clk)if(peer_valid)begin
        ack[ack_index]=peer_data;
        if(ack_index<8)ack_crc=crc_byte(ack_crc,peer_data);
        if(ack_index==9)begin
            if({ack[9],ack[8]}!=ack_crc)$fatal(1,"serial ACK CRC");
            acks=acks+1;ack_index=0;ack_crc=16'hffff;
        end else ack_index=ack_index+1;
    end
    task byte_send(input [7:0] value);
        integer i;
        begin
            @(negedge game_clk);uart_rx=0;repeat(8)@(negedge game_clk);
            for(i=0;i<8;i=i+1)begin uart_rx=value[i];repeat(8)@(negedge game_clk);end
            uart_rx=1;repeat(10)@(negedge game_clk);
        end
    endtask
    task expect_ack(input [7:0] code,input [7:0] reason);
        integer watchdog;
        begin
            watchdog=0;
            while(acks==read_acks && watchdog<2000)begin @(negedge game_clk);watchdog=watchdog+1;end
            if(acks!=read_acks+1 || ack[2]!=code || ack[3]!=reason)$fatal(1,"serial ACK expected %02x/%0d got %02x/%0d",code,reason,ack[2],ack[3]);
            read_acks=acks;repeat(12)@(negedge game_clk);checks=checks+1;
        end
    endtask
    task command(input string value);
        integer i;begin for(i=0;i<4;i=i+1)byte_send(value[i]);end
    endtask
    task upload(input string name,input integer size,input bit good_crc);
        integer i;
        begin
            $readmemh({name,".hex"},bytes,0,size-1);
            for(i=0;i<18;i=i+1)byte_send(bytes[i]);expect_ack(8'h10,0);
            if(!dut.upload_busy)$fatal(1,"upload busy guard");
            // Starting/toggling while receiving must not escape SELECT.
            @(negedge game_clk);cmd_start=1;cmd_next=1;key_rise=1;
            @(negedge game_clk);cmd_start=0;cmd_next=0;key_rise=0;
            if(game_ui_state!=2)$fatal(1,"upload allowed start");
            for(i=18;i<size;i=i+1)byte_send(bytes[i]);
            if(good_crc)begin
                expect_ack(8'h11,0);command("CMIT");expect_ack(8'h12,0);
                if(!dut.use_custom)$fatal(1,"commit did not select CUSTOM");
            end else expect_ack(8'he0,4);
        end
    endtask
    task start;
        begin
            @(negedge game_clk);cmd_start=1;key_rise=2;
            @(negedge game_clk);cmd_start=0;key_rise=0;repeat(12)@(negedge game_clk);
            if(game_ui_state!=3 || dut.perfect_count!=0 || dut.good_count!=0 || dut.miss_count!=0)$fatal(1,"start/reset");
        end
    endtask
    task pause_check;
        reg [10:0] p,g,m,c;reg [43:0] h;
        begin
            p=dut.perfect_count;g=dut.good_count;m=dut.miss_count;c=dut.combo;h=dut.custom_heads;
            @(negedge game_clk);cmd_pause=1;@(negedge game_clk);cmd_pause=0;repeat(4)@(negedge game_clk);
            if(game_ui_state!=4)$fatal(1,"pause state");
            key_rise=15;repeat(12)@(negedge game_clk);key_rise=0;
            if(dut.perfect_count!=p || dut.good_count!=g || dut.miss_count!=m || dut.combo!=c || dut.custom_heads!=h)$fatal(1,"pause changed score/head");
            cmd_pause=1;@(negedge game_clk);cmd_pause=0;repeat(4)@(negedge game_clk);
            if(game_ui_state!=3)$fatal(1,"resume state");checks=checks+1;
        end
    endtask
    task result_check(input integer p,input integer g,input integer m,input integer maxc);
        begin
            @(negedge game_clk);audio_position=selected_song ? 4320000:1920000;
            repeat(12)@(negedge game_clk);
            if(game_ui_state!=5 || dut.perfect_count!=p || dut.good_count!=g || dut.miss_count!=m || dut.max_combo!=maxc)
                $fatal(1,"RESULT round=%0d P/G/M/MAX=%0d/%0d/%0d/%0d expected %0d/%0d/%0d/%0d",rounds,dut.perfect_count,dut.good_count,dut.miss_count,dut.max_combo,p,g,m,maxc);
            repeat(700)@(negedge game_clk);
            if(dut.pix_perfect!=p || dut.pix_good!=g || dut.pix_miss!=m || dut.pix_max_combo!=maxc)$fatal(1,"11-bit snapshot CDC");
            if(p==1024 && dut.legacy_display.u_compositor.perfect_bcd!=16'h1024)$fatal(1,"four-digit P display");
            if(g==1024 && dut.legacy_display.u_compositor.good_bcd!=16'h1024)$fatal(1,"four-digit G display");
            if(m==1024 && dut.legacy_display.u_compositor.miss_bcd!=16'h1024)$fatal(1,"four-digit M display");
            if(maxc==1024 && dut.legacy_display.u_compositor.max_bcd!=16'h1024)$fatal(1,"four-digit MAX display");
            @(negedge game_clk);cmd_start=1;@(negedge game_clk);cmd_start=0;audio_position=0;
            repeat(15)@(negedge game_clk);if(game_ui_state!=2)$fatal(1,"Replay SELECT");
            rounds=rounds+1;checks=checks+1;
        end
    endtask
    task play_file(input string name,input integer size,input integer count,input integer mode,input bit do_pause);
        integer i,lane,offset;
        reg [31:0] sample;
        begin
            $readmemh({name,".hex"},bytes,0,size-1);
            auto_mode=mode==0;start;
            for(i=0;i<count;i=i+1)begin
                sample={bytes[18+i*6+3],bytes[18+i*6+2],bytes[18+i*6+1],bytes[18+i*6]};
                lane=bytes[18+i*6+4];offset=mode==2 ? 4801:mode==3 ? 14401:0;
                @(negedge game_clk);audio_position=sample+offset;
                if(mode==0)begin audio_advance=1;end
                else if(mode!=3)key_rise=1<<lane;
                @(negedge game_clk);audio_advance=0;key_rise=0;repeat(12)@(negedge game_clk);
                if(do_pause && i==count/2)pause_check;
            end
            if(mode==0 || mode==1)result_check(count,0,0,count);
            else if(mode==2)result_check(0,count,0,count);
            else result_check(0,0,count,0);
        end
    endtask
    task play_builtin(input integer notes,input bit use_auto);
        integer n,l,chosen;
        reg [22:0] next_target;
        begin
            auto_mode=use_auto;start;
            for(n=0;n<notes;n=n+1)begin
                repeat(12)@(negedge game_clk);
                next_target=23'h7fffff;chosen=-1;
                for(l=0;l<4;l=l+1)
                    if(dut.song_game.engine.head[l]<dut.song_game.engine.count[l] &&
                       dut.song_game.engine.target[l]<next_target)begin
                        chosen=l;next_target=dut.song_game.engine.target[l];
                    end
                if(chosen<0)$fatal(1,"builtin ran out of notes %0d",n);
                audio_position=next_target;
                if(use_auto)audio_advance=1;else key_rise=1<<chosen;
                @(negedge game_clk);audio_advance=0;key_rise=0;
                if(n==notes/2)pause_check;
                // Automatic chords can consume >1 note on the same edge.
                if(use_auto)begin
                    repeat(12)@(negedge game_clk);n=dut.perfect_count-1;
                end
            end
            repeat(12)@(negedge game_clk);result_check(notes,0,0,notes);
        end
    endtask
    integer i,l;
    task header_crc_fix(input bit bank);
        integer j,start;reg [15:0] v;
        begin start=bank ? 8192:0;v=16'hffff;for(j=start;j<start+14;j=j+1)v=crc_byte(v,card[j]);card[start+14]=v[7:0];card[start+15]=v[15:8];end
    endtask
    task clear_card;
        begin for(i=0;i<16384;i=i+1)card[i]=8'hff;end
    endtask
    task record(input string name,input bit bank);
        begin $readmemh({"tf_",name,".hex"},card,bank ? 8192:0,bank ? 16383:8191);end
    endtask
    task cold_boot(input integer expected);
        integer watch;
        begin
            rst_n=0;cmd_start=0;cmd_next=0;cmd_pause=0;key_rise=0;audio_position=0;audio_advance=0;
            repeat(7)@(negedge game_clk);rst_n=1;watch=0;acks=0;read_acks=0;ack_index=0;ack_crc=16'hffff;
            while(boot_busy && watch<70000)begin @(negedge game_clk);watch=watch+1;end
            repeat(50)@(negedge game_clk);
            if(boot_busy || tf_busy_sd)$fatal(1,"TF boot deadlock state=%0d purpose=%0d last=%0d done=%0d remain=%0d idx=%0d pending=%0d",loader.state,loader.purpose,loader.last_seen,loader.sector_done_seen,loader.remaining,loader.packet_index,loader.read_pending);
            if(dut.custom_note_count!=expected || dut.custom_valid!=(expected!=0))$fatal(1,"TF restored %0d expected %0d status=%0d state=%0d",dut.custom_note_count,expected,dut.custom_chart.store_status,loader.state);
            cmd_start=1;@(negedge game_clk);cmd_start=0;repeat(15)@(negedge game_clk);
            if(game_ui_state!=2)$fatal(1,"TF SELECT %0d expectednotes=%0d busy=%0d storestate=%0d status=%0d boot=%0d",game_ui_state,expected,dut.upload_busy,dut.custom_chart.store.state,dut.custom_chart.store_status,boot_busy);
            if(expected!=0 && !dut.use_custom)$fatal(1,"TF target song selection");
            if(tf_fault && upload_status!=4)$fatal(1,"TF fallback must show FAIL while retaining old chart");
            checks=checks+1;
        end
    endtask
    initial begin
        clear_card;cold_boot(0);play_builtin(84,0);
        record("min",0);cold_boot(1);play_file("min",26,1,0,0);
        record("a",0);cold_boot(4);play_file("a",44,4,1,1);play_file("a",44,4,0,0);
        // New PC import replaces CUSTOM, UART remains usable and volatile.
        record("b",1);card[8192+8]=3; // recompute header CRC for sequence3
        begin : crcfix reg [15:0] v;v=16'hffff;for(i=8192;i<8206;i=i+1)v=crc_byte(v,card[i]);card[8206]=v[7:0];card[8207]=v[15:8];end
        cold_boot(16);play_file("b",116,16,0,1);
        upload("a",44,1);play_file("a",44,4,1,0);cold_boot(16);
        // Failed/torn newer imports preserve the old CUSTOM after cold boot.
        record("staging",1);cold_boot(4);
        record("crc",1);card[8192+8]=3;
        begin : crcfix2 reg [15:0] v;v=16'hffff;for(i=8192;i<8206;i=i+1)v=crc_byte(v,card[i]);card[8206]=v[7:0];card[8207]=v[15:8];end
        cold_boot(4);play_file("a",44,4,1,0);
        upload("a",44,1);if(upload_status!=3)$fatal(1,"UART success must clear old TF failure feedback");
        record("b",1);card[8192+14]=card[8192+14]^1;cold_boot(4);
        for(l=0;l<4;l=l+1)begin
            record("b",1);
            case(l)0:card[8192+4]=2;1:card[8192+5]=2;2:card[8192+7]=8'h80;3:card[8192+12]=1;endcase
            header_crc_fix(1);cold_boot(4);
        end
        record("b",1);card[8192+6]=120;header_crc_fix(1);cold_boot(4);
        record("b",1);card[8192+6]=112;header_crc_fix(1);cold_boot(4);
        record("b",1);card[8192+256]=8'h00;cold_boot(4);
        clear_card;record("lane",0);cold_boot(0);
        record("reverse",0);cold_boot(0);record("over",0);cold_boot(0);record("empty",0);cold_boot(0);
        record("n226",0);cold_boot(226);play_file("n226",1376,226,0,1);
        record("max",0);cold_boot(1024);play_file("max",6164,1024,0,1);
        record("single",0);cold_boot(1024);play_file("single",6164,1024,1,1);play_file("single",6164,1024,2,0);play_file("single",6164,1024,3,0);
        record("delete",1);cold_boot(0);play_builtin(84,1);
        cmd_next=1;@(negedge game_clk);cmd_next=0;repeat(15)@(negedge game_clk);play_builtin(226,0);
        clear_card;absent=1;cold_boot(0);absent=0;truncated=1;cold_boot(0);truncated=0;
        clear_card;record("a",0);cold_boot(4);play_file("a",44,4,0,1);
        $display("PASS: M6 TF coldboot/replace/delete/torn/CRC/grammar/timeout/FIFO CDC rounds=%0d checks=%0d reads=%0d Manual/Auto/Pause/Result/Replay/builtin/1024",rounds,checks,reads);
        $finish;
    end
    initial begin #200000000;$fatal(1,"game watchdog");end
endmodule
