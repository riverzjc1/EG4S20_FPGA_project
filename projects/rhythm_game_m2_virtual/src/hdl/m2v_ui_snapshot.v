// Toggle/acknowledge CDC for a coherent game-domain UI snapshot.
// Source data is held stable until the next request, so it is safe for the
// pixel domain to sample the complete bundle after the acknowledge toggle.
module m2v_ui_snapshot (
    input  wire        src_clk,
    input  wire        src_rst_n,
    input  wire [2:0]  src_ui_state,
    input  wire        src_selected_song,
    input  wire [15:0] src_time_ms,
    input  wire [7:0]  src_perfect_count,
    input  wire [7:0]  src_good_count,
    input  wire [7:0]  src_miss_count,
    input  wire [7:0]  src_combo,
    input  wire        pix_clk,
    input  wire        pix_rst_n,
    input  wire        pix_snapshot_request,
    output reg         pix_snapshot_update,
    output reg  [2:0]  pix_ui_state,
    output reg         pix_selected_song,
    output reg  [15:0] pix_time_ms,
    output reg  [7:0]  pix_perfect_count,
    output reg  [7:0]  pix_good_count,
    output reg  [7:0]  pix_miss_count,
    output reg  [7:0]  pix_combo
);
    reg req_toggle_pix;
    reg [2:0] req_sync_src;
    reg req_seen_src;
    reg ack_toggle_src;
    reg [2:0] ack_sync_pix;
    reg ack_seen_pix;
    reg [2:0] held_ui_state;
    reg held_selected_song;
    reg [15:0] held_time_ms;
    reg [7:0] held_perfect_count;
    reg [7:0] held_good_count;
    reg [7:0] held_miss_count;
    reg [7:0] held_combo;

    always @(posedge src_clk or negedge src_rst_n) begin
        if (!src_rst_n) begin
            req_sync_src       <= 0;
            req_seen_src       <= 1'b0;
            ack_toggle_src     <= 1'b0;
            held_ui_state      <= 0;
            held_selected_song <= 1'b0;
            held_time_ms       <= 0;
            held_perfect_count <= 0;
            held_good_count    <= 0;
            held_miss_count    <= 0;
            held_combo         <= 0;
        end else begin
            req_sync_src <= {req_sync_src[1:0], req_toggle_pix};
            if (req_sync_src[2] != req_seen_src) begin
                req_seen_src       <= req_sync_src[2];
                held_ui_state      <= src_ui_state;
                held_selected_song <= src_selected_song;
                held_time_ms       <= src_time_ms;
                held_perfect_count <= src_perfect_count;
                held_good_count    <= src_good_count;
                held_miss_count    <= src_miss_count;
                held_combo         <= src_combo;
                ack_toggle_src     <= ~ack_toggle_src;
            end
        end
    end

    always @(posedge pix_clk or negedge pix_rst_n) begin
        if (!pix_rst_n) begin
            req_toggle_pix     <= 1'b0;
            ack_sync_pix       <= 0;
            ack_seen_pix       <= 1'b0;
            pix_snapshot_update <= 1'b0;
            pix_ui_state       <= 0;
            pix_selected_song  <= 1'b0;
            pix_time_ms        <= 0;
            pix_perfect_count  <= 0;
            pix_good_count     <= 0;
            pix_miss_count     <= 0;
            pix_combo          <= 0;
        end else begin
            ack_sync_pix <= {ack_sync_pix[1:0], ack_toggle_src};
            pix_snapshot_update <= 1'b0;
            if (pix_snapshot_request)
                req_toggle_pix <= ~req_toggle_pix;
            if (ack_sync_pix[2] != ack_seen_pix) begin
                ack_seen_pix        <= ack_sync_pix[2];
                pix_ui_state        <= held_ui_state;
                pix_selected_song   <= held_selected_song;
                pix_time_ms         <= held_time_ms;
                pix_perfect_count   <= held_perfect_count;
                pix_good_count      <= held_good_count;
                pix_miss_count      <= held_miss_count;
                pix_combo           <= held_combo;
                pix_snapshot_update <= 1'b1;
            end
        end
    end
endmodule
