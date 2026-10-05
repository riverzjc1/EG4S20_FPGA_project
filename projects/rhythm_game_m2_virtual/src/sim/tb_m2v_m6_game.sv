`timescale 1ns/1ps
module tb_m2v_m6_game;
    // Faster baud divider for long integration regression. Separate UART TB
    // verifies production 50MHz/115200; every byte here still crosses pins.
    reg game_clk=0,pix_clk=0,rst_n=0,uart_rx=1;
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
    m2v_game_scene #(.GAME_CLK_HZ(921600),.INTRO_MS(1),.LIFECYCLE(1),.FORMAL_SONG(1),.EXTERNAL_PCM(1),
        .SONG2_ENABLE(1),.SONG2_FORMAL(1),.SAMPLE_BITS(23),.COUNT_BITS(11),.CUSTOM_ENABLE(1),.WATCH_ENABLE(1),.MUSIC_VISUAL(0)) dut(.library_capabilities(2'd3),.visual_state(8'd0),.library_selected(),.library_available(32'd3),.library_ready(1'b1),.package_mode(1'b0),.package_packet_samples(23'd0),.library_samples(23'd0),
        .rst_n(rst_n),.game_clk(game_clk),.pix_clk(pix_clk),.enable(1'b0),.key_rise(key_rise),
        .cmd_start(cmd_start),.cmd_next(cmd_next),.cmd_pause(cmd_pause),.auto_mode(auto_mode),
        .uart_rx(uart_rx),.tf_boot_busy(1'b0),.tf_boot_valid(1'b0),.tf_boot_abort(1'b0),.tf_fault(1'b0),.tf_boot_data(8'd0),.tf_prepared(),.tf_committed(),.tf_failed(),.tf_idle(),.uart_tx(uart_tx),.upload_status(upload_status),.pix_frame_start(pix_frame_start),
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
    reg [22:0] target;
    initial begin
        repeat(5)@(negedge game_clk);rst_n=1;repeat(12)@(negedge game_clk);
        if(game_ui_state!=1)$fatal(1,"TITLE");
        cmd_start=1;@(negedge game_clk);cmd_start=0;repeat(8)@(negedge game_clk);
        upload("min",26,1);play_file("min",26,1,0,0);
        upload("a",44,1);
        // Manual PERFECT/GOOD/MISS and a held position during Pause.
        auto_mode=0;start;
        for(i=0;i<4;i=i+1)begin
            @(negedge game_clk);audio_position=96000+i*96000+(i==1 ? 4801:i==2 ? 14401:0);
            key_rise=i==2 ? 0:1<<i;
            @(negedge game_clk);key_rise=0;repeat(12)@(negedge game_clk);
            if(i==1)pause_check;
        end
        result_check(2,1,1,2);
        // SW3 Live Auto after a manual first hit, including a paused toggle.
        auto_mode=0;start;audio_position=96000;key_rise=1;@(negedge game_clk);key_rise=0;repeat(12)@(negedge game_clk);
        cmd_pause=1;@(negedge game_clk);cmd_pause=0;repeat(4)@(negedge game_clk);auto_mode=1;repeat(4)@(negedge game_clk);
        cmd_pause=1;@(negedge game_clk);cmd_pause=0;repeat(4)@(negedge game_clk);
        for(i=1;i<4;i=i+1)begin audio_position=96000+i*96000;audio_advance=1;@(negedge game_clk);audio_advance=0;repeat(12)@(negedge game_clk);end
        result_check(4,0,0,4);play_file("a",44,4,0,1); // second game
        upload("crc",44,0);if(dut.custom_note_count!=4 || !dut.use_custom)$fatal(1,"CRC failure lost old selection");
        play_file("a",44,4,1,0);
        upload("b",116,1);play_file("b",116,16,0,1);play_file("b",116,16,1,0);
        upload("n226",1376,1);if(!selected_song)$fatal(1,"metadata target song not selected");play_file("n226",1376,226,0,1);
        upload("max",6164,1);play_file("max",6164,1024,0,1);
        upload("single",6164,1);play_file("single",6164,1024,1,1);play_file("single",6164,1024,2,0);play_file("single",6164,1024,3,0);
        // Built-in charts remain directly reachable without reset/download.
        @(negedge game_clk);key_rise=1;@(negedge game_clk);key_rise=0;repeat(4)@(negedge game_clk);
        if(dut.use_custom)$fatal(1,"KEY1 builtin toggle");
        play_builtin(226,1);play_builtin(226,0);
        cmd_next=1;@(negedge game_clk);cmd_next=0;repeat(8)@(negedge game_clk);
        if(selected_song || dut.use_custom)$fatal(1,"KEY4 builtin Song01");
        play_builtin(84,0);play_builtin(84,1);
        $display("PASS: M6 UART->BRAM->PLAY rounds=%0d checks=%0d Manual/LiveAuto/Pause/Result/Replay/226/1024/P/G/M/MAX/CDC/builtin preserve",rounds,checks);
        $finish;
    end
    initial begin #200000000;$fatal(1,"game watchdog");end
endmodule
