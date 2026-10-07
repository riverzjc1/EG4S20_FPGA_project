`timescale 1ns/1ps
module tb_m2v_song02_loader;
    reg clk=0,rst_n=0,paused=0,reject=0;
    always #5 clk=~clk;
    reg [31:0] selected_sector=4096;
    reg ready=1,started=0,done=0,bank=0;
    wire load,idle,request,failed;
    wire [31:0] sector;
    wire [7:0] current;
    wire [2:0] state;
    m2v_animation_loader #(.DYNAMIC_STATIC(1)) dut(.static_prefetch(1'b0),.static_due(1'b1),.committed_sector(),.committed_valid(),
        .clk(clk),.rst_n(rst_n),.enable(1'b0),.paused(paused),.tick(1'b0),
        .sequence_sector(32'd16384),.static_sector(selected_sector),.decoder_ready(ready),.write_started(started),.write_done(done),
        .display_valid(1'b1),.display_bank(bank),.load_start(load),.load_sector(sector),
        .switch_toggle(request),.idle(idle),.current_frame(current),.late_ticks(),.failed(failed),.state_debug(state));
    integer work_cycles=0,frames=0,loads=0,commits=0;
    always @(posedge clk)begin
        started<=0;done<=0;frames<=frames+1;
        if(load)begin
            loads<=loads+1;ready<=0;work_cycles<=8;started<=!reject;
            if(loads==0 && sector!=24576)$fatal(1,"prepared Song02 sector lost");
            if(loads==1 && sector!=4096)$fatal(1,"restore Song01 sector lost");
        end else if(work_cycles!=0)begin
            work_cycles<=work_cycles-1;
            if(work_cycles==1)begin ready<=1;done<=!reject;end
        end
        if(state==4 && frames%17==0)begin
            if(work_cycles!=0 || !ready)$fatal(1,"partial frame commit");
            bank<=!bank;commits<=commits+1;
        end
    end
    initial begin
        #23;rst_n=1;wait(idle);
        @(negedge clk);selected_sector=24576;wait(load);
        repeat(3)@(negedge clk);selected_sector=4096;
        wait(loads==2);wait(idle);
        if(dut.current_static!=4096 || commits!=2)$fatal(1,"rapid selection lost restoration");
        @(negedge clk);selected_sector=24576;wait(load);
        @(negedge clk);paused=1;wait(state==3);
        repeat(30)@(negedge clk);
        if(commits!=2 || idle || dut.current_static!=4096)$fatal(1,"paused background leaked");
        paused=0;wait(idle);
        if(dut.current_static!=24576 || commits!=3)$fatal(1,"background resume failed");
        @(negedge clk);reject=1;selected_sector=4096;wait(failed);wait(idle);
        if(commits!=3)$fatal(1,"invalid background changed display bank");
        $display("PASS: Song02 dynamic background rapid SELECT/prepare/blank/pause/resume/missing complete-frame fallback loads=%0d commits=%0d",loads,commits);
        $finish;
    end
    initial begin #100000;$fatal(1,"Song02 loader timeout");end
endmodule
