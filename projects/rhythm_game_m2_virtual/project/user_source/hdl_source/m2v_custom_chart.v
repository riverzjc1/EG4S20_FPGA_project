// M6 v1: chronological wire events -> lane-contiguous, double-bank BRAM.
// The committed bank and metadata change ONLY after CRC validation + CMIT.
// No memory reset, asynchronous read, or PLAY-side write port.
module m2v_custom_chart #(
    parameter integer CLK_HZ=50_000_000,TIMEOUT_CYCLES=CLK_HZ*2,
    parameter integer SONG1_SAMPLES=1920000,SONG2_SAMPLES=4320000,LIBRARY_ENABLE=0
)(
    input wire clk,rst_n,allow_upload,
    input wire package_mode,input wire [22:0] package_samples,
    input wire [7:0] rx_data,input wire rx_valid,rx_error,
    output wire [7:0] tx_data,output wire tx_valid,input wire tx_ready,
    input wire [43:0] heads,
    output wire [91:0] targets,output wire [43:0] counts,
    output wire [3:0] target_valid,
    output reg valid,song,output reg [10:0] note_count,
    output reg [2:0] status,output wire busy,output reg committed,
    output wire prepared,output reg [7:0] generation
);
    localparam [3:0] IDLE=0,HEADER=1,HEADER_CHECK=2,HEADER_ACK=3,
        PAYLOAD=4,CRC_LO=5,CRC_HI=6,READY_ACK=7,COMMAND=8;
    localparam integer TIMER_BITS=$clog2(TIMEOUT_CYCLES+1);
    reg [3:0] state;
    reg [TIMER_BITS-1:0] timeout_count;
    reg [31:0] magic_shift;
    reg [3:0] header_index;
    reg [2:0] event_index;
    reg [1:0] command_index;
    reg header_bad,stage_song,active_bank;
    reg [15:0] stage_count,payload_length;
    reg [15:0] stage_counts[0:3];
    reg [10:0] stage_base[0:3],seen[0:3],active_counts[0:3],active_base[0:3];
    reg [22:0] lane_last[0:3];
    reg [31:0] event_sample,last_sample,command_shift;
    reg [7:0] event_lane,crc_low;
    reg [10:0] received;
    reg [15:0] crc;
    reg wr_en;
    reg [10:0] wr_addr;
    reg [22:0] wr_data;
    reg [22:0] memory[0:2047];
    reg [1:0] read_lane,read_lane_d;
    wire [10:0] read_head=heads[read_lane*11+:11];
    wire [10:0] read_offset=active_base[read_lane]+read_head;
    wire [10:0] read_addr={active_bank,read_offset[9:0]};
    reg [22:0] read_data,cached_target[0:3];
    reg [10:0] read_head_d,cached_head[0:3];
    reg read_bank_d;
    reg [3:0] cached_bank,cached_valid;
    // Single synchronous BRAM read plus independent synchronous write.
    always @(posedge clk)begin
        if(wr_en)memory[wr_addr]<=wr_data;
        read_data<=memory[read_addr];
    end
    integer n;
    always @(posedge clk or negedge rst_n)begin
        if(!rst_n)begin
            read_lane<=0;read_lane_d<=0;read_head_d<=0;read_bank_d<=0;cached_bank<=0;cached_valid<=0;
            for(n=0;n<4;n=n+1)begin cached_target[n]<=0;cached_head[n]<=0;end
        end else begin
            read_lane<=read_lane+1'b1;read_lane_d<=read_lane;
            read_head_d<=read_head;read_bank_d<=active_bank;
            cached_target[read_lane_d]<=read_data;cached_head[read_lane_d]<=read_head_d;
            cached_bank[read_lane_d]<=read_bank_d;cached_valid[read_lane_d]<=1;
        end
    end
    genvar l;
    generate for(l=0;l<4;l=l+1)begin : output_lanes
        assign targets[l*23+:23]=cached_target[l];
        assign counts[l*11+:11]=active_counts[l];
        assign target_valid[l]=valid && cached_valid[l] && cached_bank[l]==active_bank &&
            cached_head[l]==heads[l*11+:11] && heads[l*11+:11]<active_counts[l];
    end endgenerate
    function [15:0] crc_byte;
        input [15:0] c;input [7:0] d;
        reg [15:0] v;integer b;
        begin
            v=c^{d,8'd0};
            for(b=0;b<8;b=b+1)v=v[15] ? (v<<1)^16'h1021:v<<1;
            crc_byte=v;
        end
    endfunction
    localparam [15:0] MAGIC_CRC=crc_byte(crc_byte(crc_byte(crc_byte(16'hffff,8'h4d),8'h36),8'h43),8'h54);
    reg [63:0] ack_header;
    reg ack_active;
    reg [3:0] ack_index;
    reg [15:0] ack_crc;
    assign tx_valid=ack_active;
    assign tx_data=ack_index<8 ? ack_header[7:0]:ack_index==8 ? ack_crc[7:0]:ack_crc[15:8];
    assign busy=state!=IDLE || ack_active;
    assign prepared=state==COMMAND;
    task reply;
        input [7:0] code,reason;input [15:0] count_value;input song_value;input [7:0] gen;
        begin
            ack_header<={gen,{7'd0,song_value},count_value,reason,code,8'h36,8'h4d};
            ack_crc<=16'hffff;ack_index<=0;ack_active<=1;
        end
    endtask
    task reject;
        input [7:0] reason;
        begin
            state<=IDLE;magic_shift<=0;status<=4;
            // Host waits for ACK before sending the next phase. Never tear an
            // ACK already on the wire, even for hostile early command bytes.
            if(!ack_active)reply(8'he0,reason,{5'd0,note_count},song,generation);
        end
    endtask
    wire [17:0] lane_sum={2'd0,stage_counts[0]}+stage_counts[1]+stage_counts[2]+stage_counts[3];
    wire [31:0] limit_value=(LIBRARY_ENABLE && package_mode ? {9'd0,package_samples}:(stage_song ? SONG2_SAMPLES:SONG1_SAMPLES))-14401;
    wire [31:0] song_limit;
    generate if(LIBRARY_ENABLE)begin : registered_duration_limit
        reg [31:0] limit_d;
        // Header ACK completes before PAYLOAD. The checked packet duration
        // stays fixed throughout the transaction, away from event validation.
        always @(posedge clk or negedge rst_n)
            if(!rst_n)limit_d<=0;
            else if(state==HEADER_CHECK)limit_d<=limit_value;
        assign song_limit=limit_d;
    end else begin
        assign song_limit=limit_value;
    end endgenerate
    wire [1:0] lane=event_lane[1:0];
    wire [10:0] write_offset=stage_base[lane]+seen[lane];
    integer i;
    always @(posedge clk or negedge rst_n)begin
        if(!rst_n)begin
            state<=IDLE;timeout_count<=0;magic_shift<=0;header_index<=0;event_index<=0;command_index<=0;
            header_bad<=0;stage_song<=0;active_bank<=0;stage_count<=0;payload_length<=0;
            event_sample<=0;last_sample<=0;command_shift<=0;event_lane<=0;crc_low<=0;received<=0;crc<=16'hffff;
            wr_en<=0;wr_addr<=0;wr_data<=0;valid<=0;song<=0;note_count<=0;status<=0;committed<=0;generation<=0;
            ack_header<=0;ack_active<=0;ack_index<=0;ack_crc<=16'hffff;
            for(i=0;i<4;i=i+1)begin stage_counts[i]<=0;stage_base[i]<=0;seen[i]<=0;lane_last[i]<=0;active_counts[i]<=0;active_base[i]<=0;end
        end else begin
            wr_en<=0;committed<=0;
            if(ack_active && tx_ready)begin
                if(ack_index<8)begin ack_crc<=crc_byte(ack_crc,tx_data);ack_header<=ack_header>>8;end
                if(ack_index==9)ack_active<=0;else ack_index<=ack_index+1'b1;
            end
            if(state==IDLE || rx_valid)timeout_count<=0;
            else if(timeout_count<TIMEOUT_CYCLES-1)timeout_count<=timeout_count+1'b1;
            if(rx_error)reject(7);
            else if(state!=IDLE && timeout_count==TIMEOUT_CYCLES-1)reject(5);
            else if(state!=IDLE && !allow_upload)reject(1);
            else case(state)
                IDLE:if(rx_valid && !ack_active)begin
                    magic_shift<={rx_data,magic_shift[31:8]};
                    if({rx_data,magic_shift[31:8]}==32'h5443364d)begin // M6CT
                        magic_shift<=0;
                        if(!allow_upload)reject(1);
                        else begin
                            state<=HEADER;status<=1;header_index<=0;header_bad<=0;crc<=MAGIC_CRC;
                            received<=0;last_sample<=0;event_index<=0;
                            for(i=0;i<4;i=i+1)begin stage_counts[i]<=0;seen[i]<=0;lane_last[i]<=0;end
                        end
                    end else if({rx_data,magic_shift[31:8]}==32'h5351364d)begin // M6QS
                        magic_shift<=0;reply(8'h20,0,{5'd0,note_count},song,generation);
                    end else if({rx_data,magic_shift[31:8]}==32'h54494d43 ||
                                {rx_data,magic_shift[31:8]}==32'h54524241)reject(6); // No prepared transaction.
                end
                HEADER:if(rx_valid)begin
                    crc<=crc_byte(crc,rx_data);header_index<=header_index+1'b1;
                    case(header_index)
                        0:if(rx_data!=1)header_bad<=1;
                        1:begin stage_song<=rx_data[0];if(rx_data>1)header_bad<=1;end
                        2:stage_count[7:0]<=rx_data;
                        3:stage_count[15:8]<=rx_data;
                        4:payload_length[7:0]<=rx_data;
                        5:payload_length[15:8]<=rx_data;
                        6:stage_counts[0][7:0]<=rx_data;
                        7:stage_counts[0][15:8]<=rx_data;
                        8:stage_counts[1][7:0]<=rx_data;
                        9:stage_counts[1][15:8]<=rx_data;
                        10:stage_counts[2][7:0]<=rx_data;
                        11:stage_counts[2][15:8]<=rx_data;
                        12:stage_counts[3][7:0]<=rx_data;
                        13:begin stage_counts[3][15:8]<=rx_data;state<=HEADER_CHECK;end
                        default:header_bad<=1;
                    endcase
                end
                HEADER_CHECK:begin
                    if(header_bad || stage_count==0 || stage_count>1024 || lane_sum!=stage_count ||
                        payload_length!=stage_count*6 || stage_counts[0]>1024 || stage_counts[1]>1024 ||
                        stage_counts[2]>1024 || stage_counts[3]>1024)reject(2);
                    else begin
                        stage_base[0]<=0;stage_base[1]<=stage_counts[0];
                        stage_base[2]<=stage_counts[0]+stage_counts[1];
                        stage_base[3]<=stage_counts[0]+stage_counts[1]+stage_counts[2];
                        reply(8'h10,0,{5'd0,note_count},song,generation);state<=HEADER_ACK;
                    end
                end
                HEADER_ACK:if(!ack_active)state<=PAYLOAD;
                PAYLOAD:if(rx_valid)begin
                    crc<=crc_byte(crc,rx_data);
                    case(event_index)
                        0:event_sample[7:0]<=rx_data;
                        1:event_sample[15:8]<=rx_data;
                        2:event_sample[23:16]<=rx_data;
                        3:event_sample[31:24]<=rx_data;
                        4:event_lane<=rx_data;
                        5:begin
                            if(rx_data!=0 || event_lane>3 || event_sample>song_limit || event_sample<last_sample ||
                                seen[lane]>=stage_counts[lane] || (seen[lane]!=0 && event_sample<=lane_last[lane]))reject(3);
                            else begin
                                wr_en<=1;wr_addr<={~active_bank,write_offset[9:0]};wr_data<=event_sample[22:0];
                                seen[lane]<=seen[lane]+1'b1;lane_last[lane]<=event_sample[22:0];last_sample<=event_sample;
                                received<=received+1'b1;
                                if(received==stage_count-1'b1)state<=CRC_LO;
                            end
                        end
                        default:reject(3);
                    endcase
                    event_index<=event_index==5 ? 0:event_index+1'b1;
                end
                CRC_LO:if(rx_valid)begin crc_low<=rx_data;state<=CRC_HI;end
                CRC_HI:if(rx_valid)begin
                    if({rx_data,crc_low}!=crc)reject(4);
                    else if(seen[0]!=stage_counts[0] || seen[1]!=stage_counts[1] || seen[2]!=stage_counts[2] || seen[3]!=stage_counts[3])reject(3);
                    else begin reply(8'h11,0,{5'd0,note_count},song,generation);state<=READY_ACK;status<=2;command_index<=0;command_shift<=0;end
                end
                READY_ACK:if(!ack_active)state<=COMMAND;
                COMMAND:if(rx_valid)begin
                    command_shift<={rx_data,command_shift[31:8]};command_index<=command_index+1'b1;
                    if(command_index==3)begin
                        if({rx_data,command_shift[31:8]}==32'h54494d43)begin // CMIT
                            active_bank<=~active_bank;valid<=1;song<=stage_song;note_count<=stage_count[10:0];
                            for(i=0;i<4;i=i+1)begin active_counts[i]<=stage_counts[i][10:0];active_base[i]<=stage_base[i];end
                            generation<=generation+1'b1;committed<=1;status<=3;state<=IDLE;magic_shift<=0;
                            reply(8'h12,0,stage_count,stage_song,generation+1'b1);
                        end else if({rx_data,command_shift[31:8]}==32'h54524241)begin // ABRT
                            state<=IDLE;magic_shift<=0;status<=5;reply(8'h13,0,{5'd0,note_count},song,generation);
                        end else reject(6);
                    end
                end
                default:reject(6);
            endcase
        end
    end
endmodule
