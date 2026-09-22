`timescale 1ns/1ps
`include "global_def.v"
// Official lab_ex5 controller + unmodified APUG011 IS42s32200 reference model.
// This checks the pin-level functional/timing model, not routed FPGA timing.
module tb_official_sdram_probe #(parameter real SDR_PHASE_NS = 4.0);
    reg clk = 0;
    always #4 clk = ~clk;
    reg clk_sft = 0;
    // Transport delay: a phase beyond half a period must not filter pulses.
    always @(clk) clk_sft <= #(SDR_PHASE_NS) clk;
    reg rst = 1;
    reg wr_en = 0, rd_en = 0;
    reg [20:0] wr_addr = 0, rd_addr = 0;
    reg [3:0] wr_dm = 0;
    reg [31:0] wr_data = 0;
    wire init_done, refresh_busy, busy, rd_valid;
    wire [31:0] rd_data;
    wire mem_clk, ras_n, cas_n, we_n;
    wire [1:0] ba;
    wire [10:0] addr;
    wire [3:0] dqm;
    wire [31:0] dq;
    integer writes = 0, reads = 0, refreshes = 0, modes = 0;
    integer read_commands = 0, write_commands = 0, activates = 0, precharges = 0;
    reg [10:0] mode_word;
    reg [31:0] expected [0:2097151];
    integer got = 0, expected_count = 0;
    reg [20:0] expected_base;
    reg checking = 0;
    always @(posedge mem_clk) if ($test$plusargs("trace") && init_done && (wr_en || rd_en || checking))
        $display("TRACE: %0t CMD=%b ba=%h addr=%h dm=%h dq=%h appwr=%b apprd=%b valid=%b data=%h",$time,{ras_n,cas_n,we_n},ba,addr,dqm,dq,wr_en,rd_en,rd_valid,rd_data);

    sdr_as_ram #(.self_refresh_open(1)) dut (
        .Sdr_clk(clk), .Sdr_clk_sft(clk_sft), .Rst(rst),
        .Sdr_init_done(init_done), .Sdr_init_ref_vld(refresh_busy), .Sdr_busy(busy),
        .App_ref_req(1'b0), .App_wr_en(wr_en), .App_wr_addr(wr_addr),
        .App_wr_dm(wr_dm), .App_wr_din(wr_data), .App_rd_en(rd_en), .App_rd_addr(rd_addr),
        .Sdr_rd_en(rd_valid), .Sdr_rd_dout(rd_data), .SDRAM_CLK(mem_clk),
        .SDR_RAS(ras_n), .SDR_CAS(cas_n), .SDR_WE(we_n), .SDR_BA(ba),
        .SDR_ADDR(addr), .SDR_DM(dqm), .SDR_DQ(dq)
    );
    IS42s32200 memory (
        .Dq(dq), .Addr(addr), .Ba(ba), .Clk(mem_clk), .Cke(1'b1),
        .Cs_n(1'b0), .Ras_n(ras_n), .Cas_n(cas_n), .We_n(we_n), .Dqm(dqm)
    );
    always @(posedge mem_clk) if (!rst) begin
        case ({ras_n, cas_n, we_n})
            3'b001: begin refreshes = refreshes + 1; if (!init_done) $display("INFO: init REFRESH at %0t",$time); end
            3'b000: begin modes = modes + 1; mode_word=addr; $display("INFO: MRS=%h at %0t",addr,$time); end
            3'b010: begin precharges=precharges+1; if (!init_done) $display("INFO: init PRECHARGE addr=%h at %0t",addr,$time); end
            3'b011: activates = activates + 1;
            3'b101: read_commands = read_commands + 1;
            3'b100: write_commands = write_commands + 1;
        endcase
    end
    // Observe settled output after the controller's active edge.
    always @(posedge clk) begin
        #1;
        if (!rst && rd_valid) begin
            if ($test$plusargs("trace")) $display("TRACE: response %0t beat=%0d data=%h",$time,got,rd_data);
            if (!checking || got >= expected_count) $fatal(1,"unexpected read response %h",rd_data);
            if (rd_data !== expected[expected_base+got])
                $fatal(1,"read mismatch address=%h beat=%0d got=%h expected=%h",expected_base+got,got,rd_data,expected[expected_base+got]);
            got = got + 1;
            reads = reads + 1;
        end
    end
    task await_idle;
        begin
            @(negedge clk);
            while (!init_done || refresh_busy || busy) @(negedge clk);
        end
    endtask
    task write_burst(input [20:0] base, input integer count, input [31:0] seed, input [3:0] mask);
        integer j,b;
        reg [31:0] value;
        begin
            if (base[1:0]!=0 || count%4!=0 || base+count>2097152) $fatal(1,"invalid test burst");
            await_idle();
            for (j=0;j<count;j=j+1) begin
                value=seed ^ (32'h10204081*j);
                wr_en=1; wr_addr=base+j; wr_data=value; wr_dm=mask;
                for(b=0;b<4;b=b+1)
                    if (!mask[b]) expected[base+j][8*b+:8]=value[8*b+:8];
                writes=writes+1;
                @(negedge clk);
            end
            wr_en=0; wr_dm=0; // DQM also gates reads; release the write mask in idle.
            repeat(24) @(negedge clk);
        end
    endtask
    task read_burst(input [20:0] base, input integer count);
        integer j;
        begin
            await_idle(); got=0; expected_count=count; expected_base=base; checking=1;
            for (j=0;j<count;j=j+1) begin rd_en=1; rd_addr=base+j; @(negedge clk); end
            rd_en=0;
            wait(got==count); repeat(24) @(negedge clk); checking=0;
        end
    endtask
    integer i;
    integer before_refresh;
    reg [20:0] boundary [0:7];
    initial begin
        $display("INFO: 125 MHz SDRAM clock phase delay=%0.3f ns",SDR_PHASE_NS);
        $display("INFO: SELF_REFRESH_INTERVAL=%0d expected=3906",`SELF_REFRESH_INTERVAL);
        repeat(16) @(negedge clk); rst=0;
        wait(init_done); repeat(24) @(negedge clk);
        if(modes!=1 || mode_word!==11'h032 || precharges<1 || $time<200000)
            $fatal(1,"unexpected initialization modes=%0d mode=%h precharges=%0d",modes,mode_word,precharges);
        // Report the actual official sequence. This model does not enforce a
        // minimum pre-MRS refresh count; do not call this a datasheet init audit.
        $display("INFO: initialization refresh count=%0d (not a power-up spec certification)",refreshes);
        $display("PASS: controller initialization modes=%0d refreshes=%0d",modes,refreshes);
        write_burst(21'd0,4,32'h55aa0ff0,4'b0000);
        if ($test$plusargs("inject_bad_expected")) expected[0]=expected[0]^32'd1;
        read_burst(21'd0,4);
        before_refresh=refreshes;
        repeat(10000) @(negedge clk);
        if(refreshes<=before_refresh) $fatal(1,"no automatic refresh");
        read_burst(21'd0,4);
        $display("PASS: idle automatic refresh and readback");
        boundary[0]=0; boundary[1]=252; boundary[2]=256; boundary[3]=508;
        boundary[4]=512; boundary[5]=768; boundary[6]=1020; boundary[7]=21'h1ffffc;
        // Keep all written ranges alive until every boundary has been written;
        // independent re-reads then detect bank/row aliasing.
        for(i=0;i<8;i=i+1) write_burst(boundary[i],4,32'ha55a0000^boundary[i],0);
        for(i=7;i>=0;i=i-1) read_burst(boundary[i],4);
        write_burst(21'd248,16,32'hffffffff,0); read_burst(21'd248,16);
        write_burst(21'd1016,16,32'h00000000,0); read_burst(21'd1016,16);
        $display("PASS: all four banks, bank/row boundaries, final address, alias checks");
        for(i=0;i<16;i=i+1) begin
            write_burst(21'd4096,4,32'h11223344,0);
            write_burst(21'd4096,4,32'hfedcba98,i[3:0]);
            read_burst(21'd4096,4);
        end
        $display("PASS: all 16 byte masks including fully masked writes");
        before_refresh=refreshes;
        write_burst(21'd8192,8192,32'hc0decafe,0);
        repeat(10000) @(negedge clk);
        if(refreshes<=before_refresh) $fatal(1,"no refresh following long write");
        before_refresh=refreshes;
        read_burst(21'd8192,8192);
        repeat(10000) @(negedge clk);
        if(refreshes<=before_refresh) $fatal(1,"no refresh following long read");
        read_burst(21'd8192,4); read_burst(21'd16380,4);
        $display("PASS: 8192-word streams spanning refresh intervals and retained data");
        @(negedge clk); rst=1;
        repeat(16) @(negedge clk); rst=0;
        wait(init_done); repeat(24) @(negedge clk);
        if(modes!=2) $fatal(1,"reset did not reinitialize controller");
        write_burst(21'd0,4,32'h1234abcd,0); read_burst(21'd0,4);
        $display("PASS: reset/reinitialize/write/read");
        $display("PASS: official SDRAM controller/reference model writes=%0d reads=%0d refreshes=%0d ACT=%0d RD=%0d WR=%0d",writes,reads,refreshes,activates,read_commands,write_commands);
        $finish;
    end
    initial begin #5_000_000; $fatal(1,"SDRAM probe timeout"); end
endmodule
