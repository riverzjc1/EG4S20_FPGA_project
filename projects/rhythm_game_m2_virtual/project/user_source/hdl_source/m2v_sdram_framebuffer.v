// Fixed 640x480 RGB888 double buffer using the official SDRAM application port.
// Reuses the vendor Gray-pointer asynchronous FIFOs; no frame-sized on-chip RAM.
// pix_frame_start must occur at the START OF VERTICAL BLANK, before active video.
module m2v_sdram_framebuffer #(
    parameter MANAGE_REFRESH=1,ALLOW_BACK_REWRITE=0,
    parameter integer SDRAM_CLK_HZ=125_000_000
) (
    input wire rst_n, write_clk, mem_clk, pix_clk,
    input wire write_req, output wire write_req_ack,
    input wire write_valid, input wire [23:0] write_rgb,
    output reg write_done,
    input wire pix_frame_start, pix_de,
    input wire manual_next, auto_enable, auto_tick,
    output reg [23:0] pixel_rgb, output reg pixel_valid,
    output reg display_valid, display_bank,
    input wire init_done, refresh_busy, sdr_busy,
    output wire app_wr_en, output wire [20:0] app_wr_addr,
    output wire [31:0] app_wr_data, output wire [3:0] app_wr_dm,
    output wire app_rd_en, output wire [20:0] app_rd_addr,
    output wire app_ref_req,
    input wire rd_valid, input wire [31:0] rd_data,
    output reg write_overflow, read_underflow, protocol_error
);
    localparam [20:0] FRAME_WORDS=21'd307200, LAST_ROW=21'd306560;
    localparam [9:0] LINE_LAST=10'd639;
    localparam [6:0] BURST_WORDS=7'd64;
    localparam [8:0] READ_LOW=9'd256, READ_LIMIT=9'd447;
    // Two validated profiles: legacy 125 MHz simulation and 50 MHz board.
    localparam [4:0] GUARD_LAST=SDRAM_CLK_HZ==50_000_000 ? 5'd9 : 5'd23;
    localparam [11:0] REFRESH_DUE=SDRAM_CLK_HZ==50_000_000 ? 12'd499 : 12'd2499;
    localparam [2:0] IDLE=3'd0, WRITE=3'd1, READ=3'd2,
                     READ_DRAIN=3'd3, GUARD=3'd4,
                     REF_REQUEST=3'd5, REF_WAIT=3'd6, REF_DRAIN=3'd7;

    reg [1:0] mem_reset_pipe, write_reset_pipe, pix_reset_pipe;
    always @(posedge mem_clk or negedge rst_n)
        if (!rst_n) mem_reset_pipe<=0;
        else mem_reset_pipe<={mem_reset_pipe[0],1'b1};
    always @(posedge write_clk or negedge rst_n)
        if (!rst_n) write_reset_pipe<=0;
        else write_reset_pipe<={write_reset_pipe[0],1'b1};
    always @(posedge pix_clk or negedge rst_n)
        if (!rst_n) pix_reset_pipe<=0;
        else pix_reset_pipe<={pix_reset_pipe[0],1'b1};
    wire mem_rst_n=mem_reset_pipe[1];
    wire write_rst_n=write_reset_pipe[1];
    wire pix_rst_n=pix_reset_pipe[1];

    // Whole-frame write request/acknowledge. Completion is a separate toggle.
    reg [2:0] write_req_sync, done_ack_sync;
    reg write_ack_mem, write_done_toggle;
    reg [2:0] write_ack_sync, write_done_sync;
    reg write_ack_seen, write_done_seen, write_inflight;
    reg [18:0] incoming_count;
    assign write_req_ack=write_ack_sync[2];
    wire wf_full, wf_empty;
    wire [8:0] wf_count;
    wire [31:0] wf_data;
    wire wf_push=write_valid && write_inflight && incoming_count<FRAME_WORDS;

    always @(posedge write_clk or negedge write_rst_n) begin
        if (!write_rst_n) begin
            write_ack_sync<=0; write_done_sync<=0;
            write_ack_seen<=0; write_done_seen<=0;
            write_inflight<=0; incoming_count<=0;
            write_done<=0; write_overflow<=0;
        end else begin
            write_ack_sync<={write_ack_sync[1:0],write_ack_mem};
            write_done_sync<={write_done_sync[1:0],write_done_toggle};
            write_ack_seen<=write_ack_sync[2];
            write_done<=0;
            if (write_ack_sync[2] && !write_ack_seen) begin
                write_inflight<=1; incoming_count<=0;
            end
            if (write_valid) begin
                if (!write_inflight || incoming_count>=FRAME_WORDS || wf_full)
                    write_overflow<=1;
                else incoming_count<=incoming_count+1'b1;
            end
            if (write_done_sync[2]!=write_done_seen) begin
                write_done_seen<=write_done_sync[2];
                write_done<=1; write_inflight<=0;
                if (incoming_count!=FRAME_WORDS) write_overflow<=1;
            end
        end
    end

    // Both FIFOs have 9-bit pointers: usable capacity is 511, not 512 words.
    wfifo_32_32_512 u_write_fifo (
        .rst(~rst_n), .clkw(write_clk), .clkr(mem_clk),
        .we(wf_push), .di({write_rgb,8'h00}), .re(app_wr_en), .dout(wf_data),
        .full_flag(wf_full), .empty_flag(wf_empty), .rdusedw(wf_count),
        .wrusedw(), .valid(), .afull(), .aempty()
    );
    wire rf_full, rf_empty;
    wire [8:0] rf_count;
    wire [31:0] rf_data;
    reg [2:0] state, next_state;
    wire receiving=(state==READ || state==READ_DRAIN);
    wire [31:0] fifo_read_data;
    generate if (SDRAM_CLK_HZ==50_000_000) begin : slow_read_alignment
        // At 50 MHz/+8 ns, the vendor read-valid trails sampled data by a cycle.
        reg [31:0] read_sample_delayed;
        always @(posedge mem_clk) read_sample_delayed <= rd_data;
        assign fifo_read_data=read_sample_delayed;
    end else begin : legacy_read_alignment
        assign fifo_read_data=rd_data;
    end endgenerate
    // Keep the vendor FIFO in its default synchronous-read mode. TD maps
    // this form to BRAM; show-ahead mode expands the RAM into registers.
    rfifo_32_32_512 #(.SHOW_AHEAD_EN(1'b0)) u_read_fifo (
        .rst(~rst_n), .clkw(mem_clk), .clkr(pix_clk),
        .we(rd_valid && receiving), .di(fifo_read_data),
        .re(pix_de && display_valid), .dout(rf_data),
        .full_flag(rf_full), .empty_flag(rf_empty), .wrusedw(rf_count),
        .rdusedw(), .valid(), .afull(), .aempty()
    );

    // Frame and switch event toggles cross into mem_clk. The returned bundle
    // (front_valid/front_bank) stays fixed until the next frame transaction.
    reg frame_toggle_pix, switch_toggle_pix;
    reg [2:0] frame_sync, switch_sync, frame_ack_sync, frame_ack_return_sync;
    reg frame_seen, switch_seen, frame_pending, switch_pending;
    reg frame_ack_mem, frame_ack_seen;
    reg front_valid, front_bank;
    reg [1:0] buffer_ready;
    always @(posedge pix_clk or negedge pix_rst_n) begin
        if (!pix_rst_n) begin
            frame_toggle_pix<=0; switch_toggle_pix<=0;
            frame_ack_sync<=0; frame_ack_seen<=0;
            display_valid<=0; display_bank<=0;
            pixel_valid<=0;
            read_underflow<=0;
        end else begin
            if (pix_frame_start) frame_toggle_pix<=~frame_toggle_pix;
            if (manual_next || (auto_enable && auto_tick))
                switch_toggle_pix<=~switch_toggle_pix;
            frame_ack_sync<={frame_ack_sync[1:0],frame_ack_mem};
            if (frame_ack_sync[2]!=frame_ack_seen) begin
                frame_ack_seen<=frame_ack_sync[2];
                display_valid<=front_valid; display_bank<=front_bank;
                if (pix_de) read_underflow<=1; // commit arrived outside blanking
            end
            pixel_valid<=pix_de && display_valid;
            if (pix_de && display_valid && rf_empty) read_underflow<=1;
        end
    end

    // The default vendor FIFO is a synchronous-read BRAM: rf_data changes
    // immediately after the same pix_clk edge that accepts its read enable.
    // Do not add the old show-ahead register stage here, or the raster is
    // shifted by one pixel. The BRAM output itself is registered by the IP.
    always @(*) begin
        pixel_rgb=24'd0;
        if (pixel_valid) begin
            pixel_rgb=rf_data[31:8];
        end
    end

    reg writing, write_bank, final_write;
    reg [20:0] write_address, write_remaining, read_address, read_remaining;
    reg [9:0] write_x;
    reg [6:0] burst_count, return_count;
    reg [4:0] guard_count;
    reg [11:0] refresh_timer, refresh_watchdog;
    wire target_bank=front_valid ? ~front_bank : 1'b0;
    // The OP prefetcher may cancel a completed, unpublished back frame. A new
    // write can replace only that back bank, before a switch has been requested.
    wire back_available=!buffer_ready[target_bank] || (ALLOW_BACK_REWRITE && front_valid && !switch_pending);
    wire can_accept=init_done && write_req_sync[2] && !write_ack_mem && !writing && back_available &&
                    done_ack_sync[2]==write_done_toggle && frame_ack_return_sync[2]==frame_ack_mem;
    wire memory_available=init_done && !refresh_busy && !sdr_busy;
    wire read_possible=front_valid && read_remaining!=0 && rf_count<=READ_LIMIT;
    wire write_possible=writing && wf_count>=BURST_WORDS;
    wire start_refresh=MANAGE_REFRESH && state==IDLE && !frame_pending &&
                       memory_available && refresh_timer==REFRESH_DUE;
    wire start_read=state==IDLE && !frame_pending && memory_available &&
                    !start_refresh && read_possible && (rf_count<=READ_LOW || !write_possible);
    wire start_write=state==IDLE && !frame_pending && memory_available &&
                     !start_refresh && write_possible && !start_read;
    assign app_wr_en=(state==WRITE);
    assign app_wr_addr=write_address;
    assign app_wr_data=wf_data;
    assign app_wr_dm=4'b0000;
    assign app_rd_en=(state==READ);
    assign app_rd_addr=read_address;
    assign app_ref_req=(state==REF_REQUEST);

    always @(*) begin
        next_state=state;
        case (state)
            IDLE: if (start_refresh) next_state=REF_REQUEST;
                  else if (start_read) next_state=READ;
                  else if (start_write) next_state=WRITE;
            WRITE: if (burst_count==BURST_WORDS-1'b1) next_state=GUARD;
            READ: if (burst_count==BURST_WORDS-1'b1) next_state=READ_DRAIN;
            READ_DRAIN: if (return_count==BURST_WORDS-1'b1 && rd_valid) next_state=GUARD;
            GUARD: if (guard_count==GUARD_LAST) next_state=IDLE;
            REF_REQUEST: next_state=REF_WAIT;
            REF_WAIT: if (refresh_busy) next_state=REF_DRAIN;
            REF_DRAIN: if (!refresh_busy && !sdr_busy) next_state=GUARD;
            default: next_state=IDLE;
        endcase
    end
    always @(posedge mem_clk or negedge mem_rst_n) begin
        if (!mem_rst_n) state<=IDLE;
        else state<=next_state;
    end
    always @(posedge mem_clk or negedge mem_rst_n) begin
        if (!mem_rst_n) begin
            write_req_sync<=0; done_ack_sync<=0; write_ack_mem<=0; write_done_toggle<=0;
            frame_sync<=0; switch_sync<=0; frame_ack_return_sync<=0; frame_seen<=0; switch_seen<=0;
            frame_pending<=0; switch_pending<=0; frame_ack_mem<=0;
            front_valid<=0; front_bank<=0; buffer_ready<=0;
            writing<=0; write_bank<=0; final_write<=0;
            write_address<=0; write_remaining<=0; write_x<=0;
            read_address<=0; read_remaining<=0;
            burst_count<=0; return_count<=0; guard_count<=0; protocol_error<=0;
            refresh_timer<=0; refresh_watchdog<=0;
        end else begin
            write_req_sync<={write_req_sync[1:0],write_req};
            done_ack_sync<={done_ack_sync[1:0],write_done_seen};
            frame_sync<={frame_sync[1:0],frame_toggle_pix};
            frame_ack_return_sync<={frame_ack_return_sync[1:0],frame_ack_seen};
            switch_sync<={switch_sync[1:0],switch_toggle_pix};
            if (frame_sync[2]!=frame_seen) begin
                frame_seen<=frame_sync[2]; frame_pending<=1;
                if (frame_pending) protocol_error<=1;
            end
            if (switch_sync[2]!=switch_seen) begin
                switch_seen<=switch_sync[2]; switch_pending<=1;
            end
            if (write_ack_mem && !write_req_sync[2]) write_ack_mem<=0;
            if (!init_done || state==REF_REQUEST) refresh_timer<=0;
            else if (refresh_timer!=REFRESH_DUE) refresh_timer<=refresh_timer+1'b1;
            if (state==REF_WAIT || state==REF_DRAIN) begin
                refresh_watchdog<=refresh_watchdog+1'b1;
                if (refresh_watchdog==12'hfff) protocol_error<=1;
            end else refresh_watchdog<=0;
            if (rd_valid) begin
                if (!receiving || rf_full || return_count>=BURST_WORDS) protocol_error<=1;
                return_count<=return_count+1'b1;
            end
            if (state==IDLE) begin
                burst_count<=0; guard_count<=0; final_write<=0;
                // A frame transaction takes priority over memory traffic.
                // The preceding frame's complete stream must already be consumed.
                if (frame_pending) begin
                    frame_pending<=0; frame_ack_mem<=~frame_ack_mem;
                    if (read_remaining!=0 || rf_count!=0) protocol_error<=1;
                    if (!front_valid && buffer_ready[0]) begin
                        front_valid<=1; front_bank<=0;
                        read_address<=0; read_remaining<=FRAME_WORDS;
                    end else if (front_valid) begin
                        read_remaining<=FRAME_WORDS;
                        if (switch_pending && buffer_ready[~front_bank]) begin
                            buffer_ready[front_bank]<=0;
                            front_bank<=~front_bank; switch_pending<=0;
                            read_address<=front_bank ? 21'd0 : FRAME_WORDS;
                        end else read_address<=front_bank ? FRAME_WORDS : 21'd0;
                    end
                end else begin
                    if (can_accept) begin
                        write_ack_mem<=1; writing<=1; write_bank<=target_bank;
                        buffer_ready[target_bank]<=0;
                        write_remaining<=FRAME_WORDS; write_x<=0;
                        write_address<=(target_bank ? FRAME_WORDS : 21'd0)+LAST_ROW;
                    end
                    if (start_read) begin
                        return_count<=0; read_remaining<=read_remaining-BURST_WORDS;
                    end
                end
            end
            if (state==WRITE) begin
                if (wf_empty) protocol_error<=1;
                burst_count<=burst_count+1'b1;
                if (write_x==LINE_LAST) begin
                    write_x<=0; write_address<=write_address-21'd1279;
                end else begin
                    write_x<=write_x+1'b1; write_address<=write_address+1'b1;
                end
                if (burst_count==BURST_WORDS-1'b1) begin
                    write_remaining<=write_remaining-BURST_WORDS;
                    final_write<=(write_remaining==BURST_WORDS);
                    guard_count<=0;
                end
            end
            if (state==READ) begin
                burst_count<=burst_count+1'b1; read_address<=read_address+1'b1;
            end
            if (state==READ_DRAIN) guard_count<=0;
            if (state==REF_DRAIN) guard_count<=0;
            if (state==GUARD) begin
                guard_count<=guard_count+1'b1;
                if (guard_count==GUARD_LAST && final_write) begin
                    writing<=0; buffer_ready[write_bank]<=1;
                    write_done_toggle<=~write_done_toggle;
                end
            end
        end
    end
endmodule
