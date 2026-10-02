`timescale 1ns/1ps
// Ideal diode network: digital logic validation, not analog threshold validation.
module tb_piano25_scan;
    localparam ROW=16, GAP=4, DB=3, FRAME=5*(ROW+GAP);
    reg clk=0; always #10 clk=~clk;
    reg rst_n=0;
    wire [4:0] row;
    reg [4:0] col;
    reg [24:0] keys=0;
    wire [24:0] pressed, down, up;
    integer map [0:24];
    integer presses[0:24], releases[0:24];
    integer i,j,r,c,lows,checks=0,cycles=0,break_run=0,drive_run=0,last_row=-1,current_row;
    reg [24:0] last_down=0,last_up=0;
    piano25_scan_io #(.ROW_CYCLES(ROW),.BREAK_CYCLES(GAP),.DEBOUNCE_SCANS(DB)) dut
        (.clk(clk),.rst_n(rst_n),.row(row),.col(col),.pressed(pressed),.press_pulse(down),.release_pulse(up));
    always @(*) begin
        col=5'b11111;
        for (r=0;r<5;r=r+1)
            if (row[r]===1'b0)
                for (c=0;c<5;c=c+1) if (keys[map[r*5+c]]) col[c]=0;
    end
    always @(negedge clk) begin
        cycles=cycles+1; lows=0; current_row=-1;
        for (i=0;i<5;i=i+1) begin
            if (row[i]===1'b0) begin lows=lows+1; current_row=i; end
            else if (row[i]!==1'bz) $fatal(1,"Row driven high/unknown");
        end
        if (lows>1) $fatal(1,"Multiple rows driven");
        if (!rst_n && lows!=0) $fatal(1,"Reset rows not high impedance");
        if (rst_n && lows==0) begin
            if (drive_run!=0 && drive_run!=ROW) $fatal(1,"Bad drive duration %d",drive_run);
            break_run=break_run+1; drive_run=0;
        end else if (rst_n) begin
            if (drive_run==0) begin
                if (break_run<GAP) $fatal(1,"Insufficient break");
                if (last_row>=0 && current_row!=(last_row+1)%5) $fatal(1,"Bad row sequence");
                last_row=current_row; break_run=0;
            end
            drive_run=drive_run+1;
        end else begin drive_run=0;break_run=0;last_row=-1;end
        if ((down & up)!=0 || (down & last_down)!=0 || (up & last_up)!=0) $fatal(1,"Invalid event pulse");
        if ((down & ~pressed)!=0 || (up & pressed)!=0) $fatal(1,"Event/state mismatch");
        for (i=0;i<25;i=i+1) begin
            if (down[i]) presses[i]=presses[i]+1;
            if (up[i]) releases[i]=releases[i]+1;
        end
        last_down=down; last_up=up;
    end
    task wait_cycles(input integer count);
        begin repeat(count) @(negedge clk); #1; end
    endtask
    task expect_state(input reg [24:0] expected);
        begin
            wait_cycles((DB+2)*FRAME);
            if (pressed!==expected) $fatal(1,"State mismatch expected %h actual %h",expected,pressed);
            checks=checks+1;
        end
    endtask
    initial begin
        map[0]=0;map[1]=2;map[2]=4;map[3]=1;map[4]=3;
        map[5]=5;map[6]=7;map[7]=9;map[8]=6;map[9]=8;
        map[10]=11;map[11]=12;map[12]=14;map[13]=10;map[14]=13;
        map[15]=16;map[16]=17;map[17]=19;map[18]=15;map[19]=18;
        map[20]=21;map[21]=23;map[22]=24;map[23]=20;map[24]=22;
        for (j=0;j<25;j=j+1) begin presses[j]=0;releases[j]=0;end
        wait_cycles(8); rst_n=1; expect_state(0);
        for (j=0;j<25;j=j+1) begin
            keys=25'b1<<j; expect_state(keys);
            wait_cycles(5*FRAME);
            if (presses[j]!=1) $fatal(1,"Held key re-emitted %d",j);
            keys=0;expect_state(0);
            if (releases[j]!=1) $fatal(1,"Missing release %d",j);
        end
        // Three corners of a row/column rectangle: fourth must remain absent.
        keys=(25'b1<<map[0]) | (25'b1<<map[1]) | (25'b1<<map[5]); expect_state(keys);
        keys=0;expect_state(0);
        // Same column in every row, then all keys and simultaneous release.
        for (j=0;j<5;j=j+1) keys[map[j*5]]=1;
        expect_state(keys);keys=25'h1ffffff;expect_state(keys);keys=0;expect_state(0);
        // A short pulse cannot span three observations of one key.
        keys=25'h12345;wait_cycles(FRAME/2);keys=0;expect_state(0);
        for (j=0;j<25;j=j+1)
            if (presses[j]!=releases[j]) $fatal(1,"Bounce caused extra event");
        // Deterministic mixed chords.
        for (j=0;j<24;j=j+1) begin keys=((25'h13579b*j) ^ (25'h76543<< (j%4)));expect_state(keys);end
        keys=0;expect_state(0);
        keys=25'h104101;expect_state(keys);
        // Assert between edges, retain keys through reset, release asynchronously.
        #3;rst_n=0;#1;
        if (row!==5'bzzzzz) $fatal(1,"Asynchronous reset did not release IO");
        wait_cycles(5);if (pressed!==0) $fatal(1,"Reset state not cleared");
        rst_n=1;expect_state(keys);keys=0;expect_state(0);
        $display("PIANO25_SCAN_PASS checks=%0d cycles=%0d all25_mapping chords bounce reset highZ verified",checks,cycles);
        $finish;
    end
    initial begin #10000000; $fatal(1,"Timeout"); end
endmodule
