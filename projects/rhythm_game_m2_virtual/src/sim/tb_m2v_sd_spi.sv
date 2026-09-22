`timescale 1ns/1ps
// Minimal read-only SDHC-like SPI responder for exactly the commands used by
// the official controller. Not FAT, SDSC, CRC validation, or full SD compliance.
module tb_m2v_sd_spi;
    reg clk=0,rst=1,read_req=0,miso=1;
    always #10 clk=~clk;
    reg [31:0] address=7;
    wire cs,sck,mosi,initialized,valid,done;
    wire [7:0] data;
    reg [7:0] rx=0,tx=8'hff,command[0:5],queue[0:2047];
    integer bitpos=0,cmd_bytes=0,head=0,tail=0,acmd_attempts=0;
    integer i,received=0,read_commands=0,init_mask=0,transactions=0;
    reg [31:0] argument;
    sd_card_top #(.SPI_LOW_SPEED_DIV(2),.SPI_HIGH_SPEED_DIV(0)) dut(
        .clk(clk),.rst(rst),.SD_nCS(cs),.SD_DCLK(sck),.SD_MOSI(mosi),.SD_MISO(miso),
        .sd_init_done(initialized),.sd_sec_read(read_req),.sd_sec_read_addr(address),
        .sd_sec_read_data(data),.sd_sec_read_data_valid(valid),.sd_sec_read_end(done),
        .sd_sec_write(1'b0),.sd_sec_write_addr(32'd0),.sd_sec_write_data(8'd0),
        .sd_sec_write_data_req(),.sd_sec_write_end());

    task enqueue(input [7:0] value);
        begin
            if(tail>=2048) $fatal(1,"response queue overflow");
            queue[tail]=value; tail=tail+1;
        end
    endtask
    task respond;
        begin
            head=0; tail=0;
            argument={command[1],command[2],command[3],command[4]};
            enqueue(8'hff); enqueue(8'hff); // nonzero response latency
            case(command[0]&8'h3f)
                0: begin enqueue(1); init_mask=init_mask|1; end
                8: begin
                    if(argument!==32'h1aa) $fatal(1,"bad CMD8 argument");
                    enqueue(1); enqueue(0); enqueue(0); enqueue(1); enqueue(8'haa);
                    init_mask=init_mask|2;
                end
                55: begin enqueue(1); init_mask=init_mask|4; end
                41: begin
                    acmd_attempts=acmd_attempts+1;
                    if(acmd_attempts==1) enqueue(1); else enqueue(0);
                    init_mask=init_mask|8;
                end
                16: begin
                    if(argument!=512) $fatal(1,"bad block length");
                    enqueue(0); init_mask=init_mask|16;
                end
                17: begin
                    if(init_mask!=31) $fatal(1,"read before initialization");
                    if(argument!==address) $fatal(1,"sector address wrong");
                    read_commands=read_commands+1;
                    enqueue(0);
                    repeat(5) enqueue(8'hff); // delay the data token
                    enqueue(8'hfe);
                    for(i=0;i<512;i=i+1) enqueue((i ^ argument)&255);
                    enqueue(8'hff); enqueue(8'hff); // ignored CRC bytes
                end
                default: $fatal(1,"unexpected command %h",command[0]);
            endcase
        end
    endtask
    // SD samples MOSI on rising SCK; drives MISO on falling SCK.
    always @(posedge cs) begin
        bitpos=0; cmd_bytes=0; head=0; tail=0; rx=0; miso=1;
    end
    always @(negedge sck) if(!cs) begin
        if(bitpos==0) begin
            if(head<tail) begin tx=queue[head]; head=head+1; end
            else tx=8'hff;
        end
        miso=tx[7-bitpos];
    end
    always @(posedge sck) if(!cs) begin
        rx={rx[6:0],mosi};
        if(bitpos==7) begin
            bitpos=0;
            if(cmd_bytes!=0 || rx[7:6]==2'b01) begin
                command[cmd_bytes]=rx; cmd_bytes=cmd_bytes+1;
                if(cmd_bytes==6) begin respond; cmd_bytes=0; end
            end
        end else bitpos=bitpos+1;
    end
    always @(negedge clk) if(!rst && valid) begin
        if(received>=512 || data!==((received^address)&8'hff))
            $fatal(1,"SPI payload mismatch byte=%0d got=%h",received,data);
        received=received+1;
    end
    initial begin
        repeat(5) @(negedge clk); rst=0;
        wait(initialized);
        for(transactions=0;transactions<2;transactions=transactions+1) begin
            @(negedge clk); address=7+transactions; received=0; read_req=1;
            wait(done); @(negedge clk); read_req=0;
            if(received!=512) $fatal(1,"short SPI sector %0d",received);
            $display("PASS: SPI CMD17 sector=%0d bytes=%0d",address,received);
            repeat(20) @(negedge clk);
        end
        if(acmd_attempts<2 || read_commands!=2) $fatal(1,"retry/read coverage missing");
        $display("PASS: official SD SPI initialization retry, delayed token, two sectors");
        $finish;
    end
    initial begin #10_000_000; $fatal(1,"SD SPI timeout"); end
endmodule
