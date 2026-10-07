`timescale 1ns/1ps
// Control integration with a bounded-latency BMP writer. Actual SPI/SDRAM uses S4.
module tb_m2v_song02_op;
    reg clk=0,rst_n=0;always #10 clk=~clk;
    reg [2:0] ui=2;reg [22:0] pos=0;
    wire pv,pdue,bgv;wire [4:0] pi,bg;wire [7:0] executed;
    wire [31:0] committed;wire committed_valid;
    wire watching=ui==6 || ui==7;
    wire paused=ui==4 || ui==7;
    wire session=ui==3 || ui==4 || ui==6 || ui==7;
    reg legacy_mode=0;reg [31:0] legacy_sector=112640;
    wire [31:0] requested=legacy_mode ? legacy_sector:pv ? 147456+(pi+(watching ? 24:0))*1801:112640;
    wire accepted=pv && committed_valid && committed==requested;
    m2v_visual_events #(.BUILTIN_SCRIPT(1),.BACKGROUND_BITS(5)) events(
        .clk(clk),.rst_n(rst_n),.load_busy(1'b0),.selected_ready(1'b1),.builtin_script(1'b1),.prepare_accepted(accepted),
        .event_write(1'b0),.event_address(10'd0),.event_data(8'd0),.event_count(8'd48),.ui_state(ui),.sample_position(pos),
        .background_valid(bgv),.background_id(bg),.prepare_valid(pv),.prepare_id(pi),.prepare_due(pdue),
        .blackout(),.spectrum_mode(),.wave(),.executed_count(executed));
    reg decoder_ready=1,write_started=0,write_done=0,bank=0;
    wire load,switch_toggle,idle;wire [31:0] sector;wire [2:0] state;
    m2v_animation_loader #(.STATIC_SECTOR(112640),.DYNAMIC_STATIC(1),.DEADLINE_STATIC(1)) loader(
        .clk(clk),.rst_n(rst_n),.enable(1'b0),.paused(paused),.tick(1'b0),
        .static_sector(requested),.sequence_sector(32'd0),.static_prefetch(!legacy_mode),.static_due(!pv || pdue),
        .decoder_ready(decoder_ready),.write_started(write_started),.write_done(write_done),.display_valid(1'b1),.display_bank(bank),
        .load_start(load),.load_sector(sector),.switch_toggle(switch_toggle),.idle(idle),.current_frame(),.late_ticks(),.failed(),.state_debug(state),
        .committed_sector(committed),.committed_valid(committed_valid));
    reg toggle_seen=0;integer writer=0,delay_commit=0,loads=0,flips=0;
    always @(negedge clk)begin
        write_started=0;write_done=0;
        if(load)begin decoder_ready=0;writer=12;write_started=1;loads=loads+1;end
        if(writer>0)begin writer=writer-1;if(writer==0)begin write_done=1;decoder_ready=1;end end
        if(toggle_seen!=switch_toggle)begin toggle_seen=switch_toggle;delay_commit=4;end
        if(delay_commit>0)begin delay_commit=delay_commit-1;if(delay_commit==0)begin bank=~bank;flips=flips+1;end end
    end
    reg [7:0] script[0:1023];integer i,round,n,saved_flips,saved_exec;
    reg [22:0] deadline;reg [4:0] expected_id;
    task settle;begin repeat(80)@(negedge clk);end endtask
    initial begin
        $readmemh("song02_op_events.hex",script);
        repeat(4)@(negedge clk);rst_n=1;settle;
        for(round=0;round<3;round=round+1)begin
            ui=2;pos=0;settle;ui=round==1 ? 6:3;
            for(i=0;i<48;i=i+1)begin
                deadline={script[i*8+2][6:0],script[i*8+1],script[i*8]};expected_id=script[i*8+6];
                if(i!=0)begin
                    n=0;while((!pv || pi!=expected_id || state!=3) && n<400)begin @(negedge clk);n=n+1;end
                    // Repeated plates may already be committed, so no new LOAD is required.
                    if(!pv || pi!=expected_id)$fatal(1,"prefetch missing round=%0d event=%0d",round,i);
                    saved_flips=flips;pos=deadline-1;settle;
                    if(flips!=saved_flips || executed!=i)$fatal(1,"early commit/event before deadline");
                    if(i==4)begin
                        ui=round==1 ? 7:4;saved_exec=executed;pos=deadline;settle;
                        if(flips!=saved_flips || executed!=saved_exec)$fatal(1,"pause exposed prepared bank");
                        ui=round==1 ? 6:3;
                    end
                    pos=deadline;
                end
                n=0;while(executed!=i+1 && n<500)begin @(negedge clk);n=n+1;end
                if(executed!=i+1 || !bgv || bg!=expected_id)$fatal(1,"deadline/commit deadlock round=%0d event=%0d",round,i);
                if(committed!=147456+(expected_id+(round==1 ? 24:0))*1801)$fatal(1,"wrong mode asset address");
            end
            saved_exec=executed;settle;if(executed!=saved_exec)$fatal(1,"duplicate event");
            ui=5;settle;if(pv || bgv || executed)$fatal(1,"Result leaked script state");
        end
        // Every deadline already passed: do not consume a previous plate's ACK
        // when the next DUE instruction first advertises a different descriptor.
        ui=2;pos=0;settle;ui=3;pos=4320000;
        for(i=0;i<48;i=i+1)begin
            n=0;while(executed!=i+1 && n<500)begin @(negedge clk);n=n+1;end
            if(executed!=i+1 || committed!=147456+script[i*8+6]*1801)
                $fatal(1,"late fill consumed stale acknowledgement event=%0d",i);
        end
        // Cancel an already prepared future plate; it must never replace the front.
        ui=2;pos=0;settle;ui=3;wait(executed==1);wait(state==3 && !pdue);
        ui=2;settle;if(committed!=112640 || !idle)$fatal(1,"cancel did not restore static frame");
        // Enabling the feature must not change legacy songs' existing commit order.
        legacy_mode=1;legacy_sector=113000;wait(state==3);
        @(negedge clk);legacy_sector=114000;
        wait(committed==113000);wait(committed==114000);settle;
        $display("PASS: SONG02 OP all48 deadlines / PLAY / LISTEN / Pause / Replay / Result / second game / all48 late / cancellation / legacy commit order loads=%0d flips=%0d",loads,flips);$finish;
    end
    initial begin #5000000;$fatal(1,"OP watchdog");end
endmodule
