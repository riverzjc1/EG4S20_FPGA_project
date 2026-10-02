// Standalone X4 extension. 50 MHz only; do not replace the game top-level.
module piano25_scan #(
    parameter integer ROW_CYCLES = 10000,
    parameter integer BREAK_CYCLES = 200,
    parameter integer DEBOUNCE_SCANS = 10
)(
    input wire clk, input wire rst_n, input wire [4:0] col,
    output reg [4:0] row_low,
    output reg [24:0] pressed, press_pulse, release_pulse
);
    localparam BREAK = 1'b0, DRIVE = 1'b1;
    localparam integer MAX_CYCLES = ROW_CYCLES > BREAK_CYCLES ? ROW_CYCLES : BREAK_CYCLES;
    localparam integer TIMER_W = MAX_CYCLES > 1 ? $clog2(MAX_CYCLES) : 1;
    localparam integer DB_W = DEBOUNCE_SCANS > 1 ? $clog2(DEBOUNCE_SCANS+1) : 1;
    (* async_reg = "true" *) reg [4:0] col_meta, col_sync;
    reg state;
    reg [2:0] scan_row;
    reg [TIMER_W-1:0] timer;
    reg [DB_W-1:0] stable_count [0:24];
    integer c, k;

    // Columns: white0, white1, white2, black0, black1 on every module.
    function integer note_bit;
        input integer matrix_bit;
        begin
            case (matrix_bit)
                0: note_bit=0;   1: note_bit=2;   2: note_bit=4;   3: note_bit=1;   4: note_bit=3;
                5: note_bit=5;   6: note_bit=7;   7: note_bit=9;   8: note_bit=6;   9: note_bit=8;
               10: note_bit=11; 11: note_bit=12; 12: note_bit=14; 13: note_bit=10; 14: note_bit=13;
               15: note_bit=16; 16: note_bit=17; 17: note_bit=19; 18: note_bit=15; 19: note_bit=18;
               20: note_bit=21; 21: note_bit=23; 22: note_bit=24; 23: note_bit=20; 24: note_bit=22;
               default: note_bit=0;
            endcase
        end
    endfunction

    always @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin col_meta<=5'b11111; col_sync<=5'b11111; end
        else begin col_meta<=col; col_sync<=col_meta; end
    end
    always @(*) begin
        row_low=5'b00000;
        if (rst_n && state==DRIVE && scan_row<5) row_low[scan_row]=1'b1;
    end
    always @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            state<=BREAK; scan_row<=0; timer<=0;
            pressed<=0; press_pulse<=0; release_pulse<=0;
            for (k=0;k<25;k=k+1) stable_count[k]<=0;
        end else begin
            press_pulse<=0; release_pulse<=0;
            case (state)
                BREAK: begin
                    if (timer==BREAK_CYCLES-1) begin timer<=0; state<=DRIVE; end
                    else timer<=timer+1'b1;
                end
                DRIVE: begin
                    if (timer==ROW_CYCLES-1) begin
                        timer<=0; state<=BREAK;
                        scan_row<=scan_row==4 ? 0 : scan_row+1'b1;
                        for (c=0;c<5;c=c+1) begin
                            // Constant 25-entry note map; all stored state uses <=.
                            if (!col_sync[c] == pressed[note_bit(scan_row*5+c)])
                                stable_count[note_bit(scan_row*5+c)]<=0;
                            else if (stable_count[note_bit(scan_row*5+c)]==DEBOUNCE_SCANS-1) begin
                                stable_count[note_bit(scan_row*5+c)]<=0;
                                pressed[note_bit(scan_row*5+c)]<=!col_sync[c];
                                press_pulse[note_bit(scan_row*5+c)]<=!col_sync[c];
                                release_pulse[note_bit(scan_row*5+c)]<=col_sync[c];
                            end else stable_count[note_bit(scan_row*5+c)]<=stable_count[note_bit(scan_row*5+c)]+1'b1;
                        end
                    end else timer<=timer+1'b1;
                end
                default: begin state<=BREAK; scan_row<=0; timer<=0; end
            endcase
        end
    end
    // synthesis translate_off
    initial begin
        if (ROW_CYCLES<4 || BREAK_CYCLES<1 || DEBOUNCE_SCANS<1)
            $fatal(1,"Invalid scanner parameters");
    end
    // synthesis translate_on
endmodule

module piano25_scan_io #(
    parameter integer ROW_CYCLES=10000,
    parameter integer BREAK_CYCLES=200,
    parameter integer DEBOUNCE_SCANS=10
)(
    input wire clk, input wire rst_n,
    inout wire [4:0] row, input wire [4:0] col,
    output wire [24:0] pressed, press_pulse, release_pulse
);
    (* async_reg = "true" *) reg [1:0] reset_release;
    wire [4:0] row_low;
    always @(posedge clk or negedge rst_n) begin
        if (!rst_n) reset_release<=2'b00;
        else reset_release<={reset_release[0],1'b1};
    end
    genvar r;
    generate for (r=0;r<5;r=r+1) begin : open_drain
        assign row[r]=(rst_n && reset_release[1] && row_low[r]) ? 1'b0 : 1'bz;
    end endgenerate
    piano25_scan #(.ROW_CYCLES(ROW_CYCLES),.BREAK_CYCLES(BREAK_CYCLES),.DEBOUNCE_SCANS(DEBOUNCE_SCANS))
        core(.clk(clk),.rst_n(reset_release[1]),.col(col),.row_low(row_low),
             .pressed(pressed),.press_pulse(press_pulse),.release_pulse(release_pulse));
endmodule
