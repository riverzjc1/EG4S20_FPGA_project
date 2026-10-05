`timescale 1ns/1ps
module tb_m2v_m6_protocol;
    reg clk=0,rst_n=0,allow_upload=1;
    always #10 clk=~clk;
    reg [7:0] rx_data=0;
    reg rx_valid=0,rx_error=0;
    wire [7:0] tx_data;
    wire tx_valid,busy,valid,song,committed;
    wire [2:0] status;
    wire [10:0] note_count;
    wire [7:0] generation;
    reg [43:0] heads=0;
    wire [91:0] targets;
    wire [43:0] counts;
    wire [3:0] target_valid;
    m2v_custom_chart #(.TIMEOUT_CYCLES(1000)) dut(.package_mode(1'b0),.package_samples(23'd0),.*,.tx_ready(1'b1),.prepared());
    reg [7:0] bytes[0:6199],ack[0:9];
    integer ack_index=0,acks=0,read_acks=0,commits=0,checks=0;
    reg [15:0] ack_crc=16'hffff;
    function [15:0] crc_byte(input [15:0] c,input [7:0] d);
        reg [15:0] v;integer b;
        begin v=c^{d,8'd0};for(b=0;b<8;b=b+1)v=v[15] ? (v<<1)^16'h1021:v<<1;crc_byte=v;end
    endfunction
    always @(posedge clk)begin
        if(committed)commits=commits+1;
        if(tx_valid)begin
            ack[ack_index]=tx_data;
            if(ack_index<8)ack_crc=crc_byte(ack_crc,tx_data);
            if(ack_index==9)begin
                if(ack[0]!=8'h4d || ack[1]!=8'h36 || {ack[9],ack[8]}!=ack_crc)$fatal(1,"ACK framing/CRC");
                acks=acks+1;ack_index=0;ack_crc=16'hffff;
            end else ack_index=ack_index+1;
        end
    end
    task byte_send(input [7:0] value);
        begin @(negedge clk);rx_data=value;rx_valid=1;@(negedge clk);rx_valid=0;repeat(11)@(negedge clk);end
    endtask
    task expect_ack(input [7:0] code,input [7:0] reason);
        integer watchdog;
        begin
            watchdog=0;
            while(acks==read_acks && watchdog<1100)begin @(negedge clk);watchdog=watchdog+1;end
            if(acks!=read_acks+1 || ack[2]!=code || ack[3]!=reason)
                $fatal(1,"ACK expected %02x/%0d got %02x/%0d acks=%0d read=%0d state=%0d",code,reason,ack[2],ack[3],acks,read_acks,dut.state);
            read_acks=acks;checks=checks+1;repeat(4)@(negedge clk);
        end
    endtask
    task load(input string name,input integer size);
        begin $readmemh({name,".hex"},bytes,0,size-1);end
    endtask
    task range_send(input integer first,input integer last);
        integer i;begin for(i=first;i<=last;i=i+1)byte_send(bytes[i]);end
    endtask
    task command(input string value);
        integer i;begin for(i=0;i<4;i=i+1)byte_send(value[i]);end
    endtask
    task stage(input string name,input integer size);
        begin load(name,size);range_send(0,17);expect_ack(8'h10,0);range_send(18,size-1);expect_ack(8'h11,0);end
    endtask
    task good_upload(input string name,input integer size,input integer count,input integer gen);
        begin
            stage(name,size);command("CMIT");expect_ack(8'h12,0);
            if(!valid || note_count!=count || generation!=gen || commits!=gen)$fatal(1,"commit metadata %s",name);
        end
    endtask
    task bad_header(input string name,input integer size);
        begin load(name,size);range_send(0,17);expect_ack(8'he0,2);if(generation!=0)$fatal(1,"bad header commit");end
    endtask
    task bad_event(input string name,input integer size,input integer reason);
        begin
            load(name,size);range_send(0,17);expect_ack(8'h10,0);range_send(18,size-1);expect_ack(8'he0,reason);
            if(!valid || note_count!=4 || generation!=1)$fatal(1,"failure destroyed active bank %s",name);
            repeat(8)@(negedge clk);
            if(targets[22:0]!=96000 || counts[10:0]!=1)$fatal(1,"failure corrupted active data %s",name);
        end
    endtask
    initial begin
        repeat(4)@(negedge clk);rst_n=1;repeat(8)@(negedge clk);
        command("M6QS");expect_ack(8'h20,0);
        bad_header("empty",18);bad_header("over",18);bad_header("version",44);bad_header("song",44);bad_header("length",44);
        stage("min",26);
        if(valid)$fatal(1,"staging prematurely valid");
        command("ABRT");expect_ack(8'h13,0);if(valid)$fatal(1,"abort created slot");
        good_upload("min",26,1,1);
        repeat(8)@(negedge clk);if(targets[22:0]!=0 || !target_valid[0])$fatal(1,"minimum sample zero");
        // Reset drops CUSTOM, leaves the separately instantiated ROM untouched.
        rst_n=0;repeat(4)@(negedge clk);rst_n=1;commits=0;repeat(8)@(negedge clk);
        good_upload("a",44,4,1);
        repeat(8)@(negedge clk);
        if(target_valid!=15 || targets!={23'd384000,23'd288000,23'd192000,23'd96000})$fatal(1,"A read cache");
        bad_event("lane",44,3);bad_event("flags",44,3);bad_event("reverse",32,3);
        bad_event("repeat",32,3);bad_event("end",26,3);bad_event("high",26,3);bad_event("crc",44,4);
        load("a",44);range_send(0,7);expect_ack(8'he0,5); // half header
        load("a",44);range_send(0,17);expect_ack(8'h10,0);range_send(18,25);expect_ack(8'he0,5); // half payload
        stage("b",116);expect_ack(8'he0,5); // missing commit
        load("a",44);range_send(0,17);expect_ack(8'h10,0);
        rx_error=1;@(negedge clk);rx_error=0;expect_ack(8'he0,7);
        allow_upload=0;command("M6CT");expect_ack(8'he0,1);allow_upload=1;
        stage("b",116);
        if(note_count!=4 || targets[22:0]!=96000)$fatal(1,"staging overwrote A");
        command("NOPE");expect_ack(8'he0,6);
        stage("b",116);command("ABRT");expect_ack(8'h13,0);
        if(generation!=1 || note_count!=4)$fatal(1,"abort destroyed A");
        good_upload("b",116,16,2);
        repeat(8)@(negedge clk);if(targets[22:0]!=48000 || counts[10:0]!=4)$fatal(1,"B did not replace A");
        command("CMIT");expect_ack(8'he0,6);if(generation!=2 || commits!=2)$fatal(1,"duplicate commit");
        command("M6QS");expect_ack(8'h20,0);if({ack[5],ack[4]}!=16 || ack[7]!=2)$fatal(1,"query metadata");
        good_upload("n226",1376,226,3);
        good_upload("max",6164,1024,4);
        if(counts!={11'd256,11'd256,11'd256,11'd256})$fatal(1,"max lane count");
        good_upload("single",6164,1024,5);
        if(counts[10:0]!=1024)$fatal(1,"single lane count overflow");
        heads[10:0]=1023;repeat(8)@(negedge clk);
        if(!target_valid[0] || targets[22:0]!=48000+1023*4080)$fatal(1,"head 1023 data");
        heads[10:0]=1024;repeat(8)@(negedge clk);
        if(target_valid[0])$fatal(1,"head exhausted overflow");
        if(status!=3 || !valid || generation!=5)$fatal(1,"final state");
        $display("PASS: M6 protocol checks=%0d commits=%0d min/226/1024/singlelane CRC/abort/timeout/atomic preserve",checks,commits);
        $finish;
    end
    initial begin #100000000;$fatal(1,"protocol watchdog");end
endmodule
