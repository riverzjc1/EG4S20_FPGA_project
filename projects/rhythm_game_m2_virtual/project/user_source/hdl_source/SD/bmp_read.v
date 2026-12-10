module bmp_read #(parameter ALLOW_DOWNSCALE2=0,ALLOW_INDEXED8=0,ALLOW_ZOOM=0,ENABLE_SCAN=1,ALLOW_QUAD=0)(
    input                       clk,
    input                       rst,
    output                      ready,

    // 上电扫描：从 scan_start_sector 开始，顺序寻找前 scan_target_count 张 BMP
    input                       scan_start,
    input  [31:0]               scan_start_sector,
    input  [31:0]               scan_max_sector,
    input  [2:0]                scan_target_count,
    output reg                  scan_done,
    output reg                  scan_found_valid,
    output reg [31:0]           scan_found_sector,
    output reg [2:0]            scan_found_total,

    // 按指定扇区加载一张图到 SDRAM
    input                       load_start,
    // Relative to full-image fit: 0=50%, 1=100%, 2=200%.
    input wire [1:0]             background_scale,
    input wire                  score_quad,
    input  [31:0]               load_sector,

    input                       sd_init_done,
    output reg [3:0]            state_code,
    input  [15:0]               bmp_width,
    input  [15:0]               bmp_height,

    output reg                  write_req,
    input                       write_req_ack,

    output reg                  sd_sec_read,
    output reg [31:0]           sd_sec_read_addr,
    input  [7:0]                sd_sec_read_data,
    input                       sd_sec_read_data_valid,
    input                       sd_sec_read_end,

    output reg                  bmp_data_wr_en,
    output wire [23:0]          bmp_data
);

localparam ST_IDLE      = 3'd0;
localparam ST_SCAN      = 3'd1;
localparam ST_LOAD_HDR  = 3'd2;
localparam ST_LOAD_WAIT = 3'd3;
localparam ST_LOAD_DATA = 3'd4;
localparam ST_PAD_HEAD  = 3'd5;
localparam ST_PAD_TAIL  = 3'd6;

reg [2:0]  state;
reg [9:0]  rd_cnt;

reg header_b,header_m;
reg [31:0] file_len;
reg [31:0] pixel_offset;
reg format24,format8,compression_bad;

reg [31:0] scan_sector;
reg [31:0] load_sector_latched;
reg [31:0] bmp_len_cnt;
reg [31:0] file_last_byte;
reg file_complete;
// Completion is tracked on byte acceptance, avoiding a wide magnitude
// comparison in the sector-request control path. file_len is stable in DATA.
always @(posedge clk or posedge rst) begin
    if(rst) begin file_last_byte<=32'hffffffff;file_complete<=1'b1;end
    else if(state!=ST_LOAD_DATA) begin
        file_last_byte<=file_len-32'd1;
        file_complete<=file_len==32'd0;
    end else if(sd_sec_read_data_valid) begin
        if(&bmp_len_cnt)file_complete<=file_len==32'd0;
        else if(bmp_len_cnt==file_last_byte)file_complete<=1'b1;
    end
end
reg [31:0] pixel_first_minus_one;
reg pixel_started;
// Track the pixel boundary on accepted bytes, including a 32-bit wrap.
always @(posedge clk or posedge rst) begin
    if(rst) begin pixel_first_minus_one<=32'd53;pixel_started<=0;end
    else if(state!=ST_LOAD_DATA) begin
        pixel_first_minus_one<=pixel_offset-32'd1;
        pixel_started<=pixel_offset==32'd0;
    end else if(sd_sec_read_data_valid) begin
        if(&bmp_len_cnt)pixel_started<=pixel_offset==32'd0;
        else if(bmp_len_cnt==pixel_first_minus_one)pixel_started<=1;
    end
end
reg [1:0]  bmp_byte_idx;

wire header_match_now;
reg header_match;
always @(posedge clk or posedge rst)
    if(rst) header_match<=1'b0;
    else header_match<=header_match_now;
wire bmp_data_valid;
reg pixel_started_pipe,file_remaining_pipe,valid_pipe,data_state_pipe;
reg [7:0] data_pipe;
// Compare the byte bounds separately from RGB assembly. Delay the byte and
// state alongside them so consecutive bytes and the last sector stay aligned.
always @(posedge clk or posedge rst) begin
    if(rst) begin
        pixel_started_pipe<=0;file_remaining_pipe<=0;valid_pipe<=0;
        data_state_pipe<=0;data_pipe<=0;
    end else begin
        pixel_started_pipe<=pixel_started;
        file_remaining_pipe<=!file_complete;
        valid_pipe<=sd_sec_read_data_valid;
        data_state_pipe<=state==ST_LOAD_DATA;
        data_pipe<=sd_sec_read_data;
    end
end
wire [31:0] file_sector_count;
wire [31:0] next_scan_sector_if_match;
wire [31:0] next_scan_sector_if_miss;

assign ready = (state == ST_IDLE);
// Integer nearest-neighbour reduction while streaming: no high-resolution
// framebuffer, extra memory bandwidth or PC-side resize is required.
(* syn_preserve=1 *) reg width_native,height_native,width_double,height_double;
wire scale2_now=ALLOW_DOWNSCALE2 && width_double && height_double;
wire indexed8_now=ALLOW_INDEXED8 && format8;
(* syn_preserve=1 *) reg scale2,indexed8;
(* syn_preserve=1 *) reg header_signature,header_geometry,header_format;
// Output geometry is fixed for a load (640 on this board). Derive the last
// column from that geometry instead of storing another copy of the header.
wire [10:0] source_last_x=(scale2 ? {bmp_width[9:0],1'b0}:bmp_width[10:0])-11'd1;
// SD delivers all 512 header bytes. Fields 0..33 settle hundreds of clocks
// before EOS and before pixel data, so these flags add no external latency.
// Keep wide header comparisons out of the 100 MHz pixel-enable path.
always @(posedge clk or posedge rst)
    if(rst)begin scale2<=0;indexed8<=0;header_signature<=0;header_geometry<=0;header_format<=0;
        end
    else begin
        scale2<=scale2_now;indexed8<=indexed8_now;
        header_signature<=header_b && header_m && !compression_bad;
        header_geometry<=(width_native && height_native) || (scale2_now && format24);
        header_format<=format24 || (indexed8_now && pixel_offset==1078);
    end
assign header_match_now=header_signature && header_geometry && header_format;
assign bmp_data_valid = valid_pipe && pixel_started_pipe && file_remaining_pipe;
assign file_sector_count = (file_len == 32'd0) ? 32'd1 : ((file_len + 32'd511) >> 9);
assign next_scan_sector_if_match = scan_sector + file_sector_count;
assign next_scan_sector_if_miss  = scan_sector + 32'd1;

always @(posedge clk or posedge rst) begin
    if (rst) begin
        rd_cnt <= 10'd0;
    end else if ((state == ST_SCAN) || (state == ST_LOAD_HDR)) begin
        if (sd_sec_read_data_valid)
            rd_cnt <= rd_cnt + 10'd1;
        else if (sd_sec_read_end)
            rd_cnt <= 10'd0;
    end else begin
        rd_cnt <= 10'd0;
    end
end

// Register only the header parser's inputs. Sector transactions contain
// all 512 bytes: fields 0..33 settle hundreds of clocks before sector-end.
// Byte counting, state/EOS and the pixel pipeline keep their original cycles.
reg header_valid_d;
reg [9:0] header_rd_cnt_d;
reg [7:0] header_data_d;
always @(posedge clk or posedge rst) begin
    if(rst) begin header_valid_d<=0;header_rd_cnt_d<=0;header_data_d<=0;end
    else begin
        header_valid_d<=((state==ST_SCAN) || (state==ST_LOAD_HDR)) && sd_sec_read_data_valid;
        header_rd_cnt_d<=rd_cnt;
        header_data_d<=sd_sec_read_data;
    end
end

// The board accepts 640/1280-wide images; an 11-bit column counter suffices.
// Source images accepted by this board have row widths divisible by four.
// Select the top/left pixel of each 2x2 block in display coordinates. BMP is
// bottom-up, hence odd source rows and even source columns are retained.
reg [10:0] source_x;
reg [9:0] source_row;
wire source_row_odd=source_row[0];
always @(posedge clk or posedge rst) begin
    if(rst)begin source_x<=0;source_row<=0;end
    else if(!data_state_pipe)begin source_x<=0;source_row<=0;end
    else if(bmp_data_valid && bmp_byte_idx==2)begin
        if(source_x==source_last_x)begin source_x<=0;source_row<=source_row+1'b1;end
        else source_x<=source_x+1'b1;
    end
end

// The same 1280x960 source produces three display sizes. No row RAM is
// needed: 50% keeps one sample per 4x4 and adds a centred black border;
// 100% keeps one per 2x2; 200% takes the central 640x480 at source precision.
// Native menu/score pages retain their geometry and the indexed path.
reg [1:0] scale_latched;
reg quad_latched;
always @(posedge clk or posedge rst)
    if(rst)begin scale_latched<=1;quad_latched<=0;end
    else if(ready && load_start)begin
        quad_latched<=ALLOW_QUAD && score_quad;
        scale_latched<=(ALLOW_QUAD && score_quad) ? background_scale:ALLOW_ZOOM && background_scale!=3 ? background_scale:2'd1;
    end
wire quad=ALLOW_QUAD && quad_latched && scale2;
wire shrink=ALLOW_ZOOM && !quad && scale2 && scale_latched==0;
wire enlarge=ALLOW_ZOOM && !quad && scale2 && scale_latched==2;
wire rgb_complete=data_state_pipe && bmp_data_valid && bmp_byte_idx==2 && !indexed8;
wire shrink_keep=source_row[1:0]==1 && source_x[1:0]==0;
wire enlarge_keep=source_row>=240 && source_row<720 && source_x>=320 && source_x<960;
wire quad_keep=((source_x>=640)==scale_latched[0]) && ((source_row<480)==scale_latched[1]);
wire keep_rgb=!scale2 || (quad ? quad_keep:shrink ? shrink_keep:enlarge ? enlarge_keep:(!source_x[0] && source_row_odd));
// Pace border writes at one pixel/32 SD clocks. This is below the existing
// SDRAM write budget and leaves time for display reads and refresh. Even a
// byte-every-clock source leaves >11k clocks between retained shrink rows.
reg [16:0] border_left;
reg [4:0] border_phase;
wire border_write=border_left!=0 && border_phase==0;
always @(posedge clk or posedge rst)
    if(rst)begin border_left<=0;border_phase<=0;end
    else begin
        border_phase<=border_left==0 ? 5'd0:border_phase+1'b1;
        if(state==ST_LOAD_WAIT && write_req_ack && shrink)begin
            border_left<=17'd76960;border_phase<=0; // 120 rows + 160 left pixels
        end else if(rgb_complete && shrink && shrink_keep && source_x==1276)begin
            border_left<=source_row==957 ? 17'd76960:17'd320;
            border_phase<=0;
        end else if(border_write)border_left<=border_left-1'b1;
    end

// Native 256-colour BMP: the palette precedes every pixel and is reloaded
// for each image. Reuse the original 32-bit SDRAM write stream unchanged.
wire [23:0] indexed_rgb;
wire indexed_valid;
generate if(ALLOW_INDEXED8)begin : indexed_bmp
    reg [10:0] prefix_count,prefix_pipe;
    reg [1:0] palette_phase;
    reg [7:0] palette_address;
    reg [23:0] palette_build;
    (* ram_style="bram" *) reg [23:0] palette[0:255];
    reg [23:0] palette_q;
    reg valid_q;
    wire palette_byte=data_state_pipe && valid_pipe && indexed8 && prefix_pipe>=54 && prefix_pipe<1078;
    always @(posedge clk or posedge rst)
        if(rst)begin prefix_count<=0;prefix_pipe<=0;palette_phase<=0;palette_address<=0;palette_build<=0;valid_q<=0;end
        else begin
            prefix_pipe<=prefix_count;
            valid_q<=data_state_pipe && bmp_data_valid && indexed8;
            if(state!=ST_LOAD_DATA)prefix_count<=0;
            else if(sd_sec_read_data_valid && prefix_count<1078)prefix_count<=prefix_count+1'b1;
            if(!data_state_pipe)begin palette_phase<=0;palette_address<=0;end
            else if(palette_byte)begin
                palette_phase<=palette_phase+1'b1;
                case(palette_phase)
                    0:palette_build[7:0]<=data_pipe;
                    1:palette_build[15:8]<=data_pipe;
                    2:palette_build[23:16]<=data_pipe;
                    3:palette_address<=palette_address+1'b1;
                endcase
            end
        end
    always @(posedge clk)begin
        if(palette_byte && palette_phase==3)palette[palette_address]<=palette_build;
        palette_q<=palette[data_pipe];
    end
    assign indexed_rgb=palette_q;
    assign indexed_valid=valid_q;
end else begin
    assign indexed_rgb=0;assign indexed_valid=0;
end endgenerate

// Only equality of these header fields is needed. Accumulate byte matches
// instead of storing 32-bit dimensions/compression and comparing afterwards.
// SD always completes 512 header bytes; all flags settle before sector-end.
always @(posedge clk or posedge rst) begin
    if(rst)begin
        header_b<=0;header_m<=0;file_len<=0;pixel_offset<=54;
        width_native<=0;width_double<=0;height_native<=0;height_double<=0;
        format24<=0;format8<=0;compression_bad<=0;
    end else if(header_valid_d)begin
        case(header_rd_cnt_d)
            0:header_b<=header_data_d=="B";
            1:header_m<=header_data_d=="M";
            2:file_len[7:0]<=header_data_d;3:file_len[15:8]<=header_data_d;
            4:file_len[23:16]<=header_data_d;5:file_len[31:24]<=header_data_d;
            10:pixel_offset[7:0]<=header_data_d;11:pixel_offset[15:8]<=header_data_d;
            12:pixel_offset[23:16]<=header_data_d;13:pixel_offset[31:24]<=header_data_d;
            18:begin
                width_native<=header_data_d==bmp_width[7:0];
                width_double<=header_data_d=={bmp_width[6:0],1'b0};
            end
            19:begin
                if(header_data_d!=bmp_width[15:8])width_native<=0;
                if(header_data_d!=bmp_width[14:7])width_double<=0;
            end
            20:begin
                if(header_data_d!=0)width_native<=0;
                if(header_data_d!={7'd0,bmp_width[15]})width_double<=0;
            end
            21:if(header_data_d!=0)begin width_native<=0;width_double<=0;end
            22:begin
                height_native<=header_data_d==bmp_height[7:0];
                height_double<=header_data_d=={bmp_height[6:0],1'b0};
            end
            23:begin
                if(header_data_d!=bmp_height[15:8])height_native<=0;
                if(header_data_d!=bmp_height[14:7])height_double<=0;
            end
            24:begin
                if(header_data_d!=0)height_native<=0;
                if(header_data_d!={7'd0,bmp_height[15]})height_double<=0;
            end
            25:if(header_data_d!=0)begin height_native<=0;height_double<=0;end
            28:begin format24<=header_data_d==24;format8<=header_data_d==8;end
            29:if(header_data_d!=0)begin format24<=0;format8<=0;end
            30:compression_bad<=|header_data_d;
            31,32,33:if(|header_data_d)compression_bad<=1;
            default:begin end
        endcase
    end
end

always @(posedge clk or posedge rst) begin
    if (rst) begin
        bmp_len_cnt <= 32'd0;
    end else if (state == ST_LOAD_DATA) begin
        if (sd_sec_read_data_valid)
            bmp_len_cnt <= bmp_len_cnt + 32'd1;
    end else begin
        bmp_len_cnt <= 32'd0;
    end
end

always @(posedge clk or posedge rst) begin
    if (rst) begin
        bmp_byte_idx <= 2'd0;
    end else if (data_state_pipe) begin
        if (bmp_data_valid)
            bmp_byte_idx <= (bmp_byte_idx == 2'd2) ? 2'd0 : (bmp_byte_idx + 2'd1);
    end else begin
        bmp_byte_idx <= 2'd0;
    end
end

// Keep one RGB assembly register. Border pixels mask its output instead
// of overwriting it, so concurrent skipped source bytes need no second copy.
reg [23:0] rgb_build;
reg border_pixel;
assign bmp_data=border_pixel ? 24'd0:rgb_build;
always @(posedge clk or posedge rst) begin
    if(rst)begin bmp_data_wr_en<=0;rgb_build<=0;border_pixel<=0;end
    else begin
        border_pixel<=border_write;
        if(indexed8)begin
            bmp_data_wr_en<=indexed_valid;rgb_build<=indexed_rgb;
        end else begin
            bmp_data_wr_en<=border_write || (rgb_complete && keep_rgb);
            if(data_state_pipe && bmp_data_valid)case(bmp_byte_idx)
                0:rgb_build[7:0]<=data_pipe;
                1:rgb_build[15:8]<=data_pipe;
                2:rgb_build[23:16]<=data_pipe;
                default:begin end
            endcase
        end
    end
end

always @(posedge clk or posedge rst) begin
    if (rst) begin
        state             <= ST_IDLE;
        state_code        <= 4'd0;
        sd_sec_read       <= 1'b0;
        sd_sec_read_addr  <= 32'd0;
        write_req         <= 1'b0;
        scan_done         <= 1'b0;
        scan_found_valid  <= 1'b0;
        scan_found_sector <= 32'd0;
        scan_found_total  <= 3'd0;
        scan_sector       <= 32'd0;
        load_sector_latched <= 32'd0;
    end else if (!sd_init_done) begin
        state             <= ST_IDLE;
        state_code        <= 4'd0;
        sd_sec_read       <= 1'b0;
        sd_sec_read_addr  <= 32'd0;
        write_req         <= 1'b0;
        scan_done         <= 1'b0;
        scan_found_valid  <= 1'b0;
        scan_found_sector <= 32'd0;
        scan_found_total  <= 3'd0;
        scan_sector       <= 32'd0;
        load_sector_latched <= 32'd0;
    end else begin
        scan_found_valid <= 1'b0;

        case (state)
            ST_IDLE: begin
                state_code  <= 4'd1;
                sd_sec_read <= 1'b0;
                write_req   <= 1'b0;

                if (ENABLE_SCAN && scan_start) begin
                    scan_done        <= 1'b0;
                    scan_found_total <= 3'd0;
                    scan_sector      <= scan_start_sector;
                    sd_sec_read_addr <= scan_start_sector;
                    state            <= ST_SCAN;
                end else if (load_start) begin
                    load_sector_latched <= load_sector;
                    sd_sec_read_addr    <= load_sector;
                    state               <= ST_LOAD_HDR;
                end
            end

            ST_SCAN: begin
                // Production loads by indexed LBA; compile out the unused scanner.
                if(!ENABLE_SCAN)state<=ST_IDLE;
                else begin
                state_code  <= 4'd2;
                sd_sec_read <= 1'b1;

                if (sd_sec_read_end) begin
                    sd_sec_read <= 1'b0;

                    if (header_match) begin
                        scan_found_valid  <= 1'b1;
                        scan_found_sector <= scan_sector;
                        scan_found_total  <= scan_found_total + 3'd1;

                        if ((scan_found_total + 3'd1 >= scan_target_count) || (next_scan_sector_if_match > scan_max_sector)) begin
                            scan_done        <= 1'b1;
                            state            <= ST_IDLE;
                            sd_sec_read_addr <= next_scan_sector_if_match;
                            scan_sector      <= next_scan_sector_if_match;
                        end else begin
                            sd_sec_read_addr <= next_scan_sector_if_match;
                            scan_sector      <= next_scan_sector_if_match;
                        end
                    end else begin
                        if (scan_sector >= scan_max_sector) begin
                            scan_done <= 1'b1;
                            state     <= ST_IDLE;
                        end else begin
                            sd_sec_read_addr <= next_scan_sector_if_miss;
                            scan_sector      <= next_scan_sector_if_miss;
                        end
                    end
                end
                end
            end

            ST_LOAD_HDR: begin
                state_code  <= 4'd2;
                sd_sec_read <= 1'b1;

                if (sd_sec_read_end) begin
                    sd_sec_read <= 1'b0;
                    if (header_match) begin
                        write_req        <= 1'b1;
                        sd_sec_read_addr <= load_sector_latched;
                        state            <= ST_LOAD_WAIT;
                    end else begin
                        state <= ST_IDLE;
                    end
                end
            end

            ST_LOAD_WAIT: begin
                state_code <= 4'd3;
                if (write_req_ack) begin
                    write_req <= 1'b0;
                    state     <= shrink ? ST_PAD_HEAD:ST_LOAD_DATA;
                end
            end

            ST_PAD_HEAD:if(border_left==0)state<=ST_LOAD_DATA;
            ST_PAD_TAIL:if(border_left==0)state<=ST_IDLE;

            ST_LOAD_DATA: begin
                state_code  <= 4'd4;
                sd_sec_read <= 1'b1;

                if (sd_sec_read_end) begin
                    sd_sec_read <= 1'b0;
                    if (file_complete) begin
                        state <= shrink ? ST_PAD_TAIL:ST_IDLE;
                    end else begin
                        sd_sec_read_addr <= sd_sec_read_addr + 32'd1;
                    end
                end
            end

            default: begin
                state       <= ST_IDLE;
                state_code  <= 4'd1;
                sd_sec_read <= 1'b0;
                write_req   <= 1'b0;
            end
        endcase
    end
end

endmodule
