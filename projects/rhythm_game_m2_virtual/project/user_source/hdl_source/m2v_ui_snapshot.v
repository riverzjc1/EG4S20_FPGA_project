// Bundled-data mailbox. Both domains share reset assertion and release locally.
// Frame boundary consumes the previous reply and requests the next capture.
// Busy requests are ignored. Held data stays stable until the reply is consumed.
module m2v_ui_snapshot #(parameter FORMAL_CUES=0,COUNT_BITS=8,LIBRARY_ENABLE=0,EVENT_ENABLE=0,PIANO_ENABLE=0) (
    input wire src_clk, src_rst_n,
    input wire [2:0] src_ui_state,
    input wire src_selected_song,
    input wire [4:0] src_library_song,input wire [31:0] src_library_available,
    output wire [4:0] pix_library_song,output wire [31:0] pix_library_available,
    input wire [(PIANO_ENABLE ? 11:10)-1:0] src_visual,output wire [(PIANO_ENABLE ? 11:10)-1:0] pix_visual,
    input wire [15:0] src_time_ms,
    input wire [COUNT_BITS-1:0] src_perfect_count, src_good_count, src_miss_count, src_combo, src_max_combo,
    input wire [3:0] src_note_active,
    input wire [1:0] src_judge_type, src_judge_lane,
    input wire [7:0] src_judge_flash_ms,
    input wire [31:0] src_spectrum,
    input wire [120:0] src_cues,
    output wire [120:0] pix_cues,
    input wire pix_clk, pix_rst_n, pix_snapshot_request,
    output reg pix_snapshot_update,
    output wire [2:0] pix_ui_state,
    output wire pix_selected_song,
    output wire [15:0] pix_time_ms,
    output wire [COUNT_BITS-1:0] pix_perfect_count, pix_good_count, pix_miss_count, pix_combo, pix_max_combo,
    output wire [3:0] pix_note_active,
    output wire [1:0] pix_judge_type, pix_judge_lane,
    output wire [7:0] pix_judge_flash_ms,
    output wire [31:0] pix_spectrum
);
    reg [1:0] src_release, pix_release;
    wire common_rst_n = src_rst_n & pix_rst_n;
    always @(posedge src_clk or negedge common_rst_n)
        if (!common_rst_n) src_release <= 0;
        else src_release <= {src_release[0],1'b1};
    always @(posedge pix_clk or negedge common_rst_n)
        if (!common_rst_n) pix_release <= 0;
        else pix_release <= {pix_release[0],1'b1};
    reg req_toggle_pix, ack_toggle_src, busy_pix;
    reg [2:0] req_sync_src, ack_sync_pix;
    localparam BASE_BITS=68+5*COUNT_BITS;
    reg [BASE_BITS+167+PIANO_ENABLE:0] held_bundle, visible_bundle;
    // Append the new field: existing field offsets stay unchanged.
    wire [BASE_BITS+167+PIANO_ENABLE:0] source_bundle = {EVENT_ENABLE ? src_visual:10'd768,LIBRARY_ENABLE ? src_library_available:32'd0,LIBRARY_ENABLE ? src_library_song:5'd0,FORMAL_CUES ? src_cues:121'd0,src_max_combo,src_ui_state,src_selected_song,src_time_ms,
        src_perfect_count,src_good_count,src_miss_count,src_combo,
        src_note_active,src_judge_type,src_judge_lane,src_judge_flash_ms,src_spectrum};
    assign pix_cues=visible_bundle[BASE_BITS+120:BASE_BITS];
    assign pix_visual=visible_bundle[BASE_BITS+167+PIANO_ENABLE:BASE_BITS+158];
    assign {pix_library_available,pix_library_song}=visible_bundle[BASE_BITS+157:BASE_BITS+121];
    assign {pix_max_combo,pix_ui_state,pix_selected_song,pix_time_ms,pix_perfect_count,
        pix_good_count,pix_miss_count,pix_combo,pix_note_active,pix_judge_type,
        pix_judge_lane,pix_judge_flash_ms,pix_spectrum} = visible_bundle[BASE_BITS-1:0];
    always @(posedge src_clk or negedge common_rst_n) begin
        if (!common_rst_n) begin
            req_sync_src <= 0; ack_toggle_src <= 0; held_bundle <= 0;
        end else if (!src_release[1]) begin
            req_sync_src <= 0; ack_toggle_src <= 0; held_bundle <= 0;
        end else begin
            req_sync_src <= {req_sync_src[1:0],req_toggle_pix};
            if (req_sync_src[2] != ack_toggle_src) begin
                held_bundle <= source_bundle;
                ack_toggle_src <= req_sync_src[2];
            end
        end
    end
    always @(posedge pix_clk or negedge common_rst_n) begin
        if (!common_rst_n) begin
            req_toggle_pix <= 0; ack_sync_pix <= 0; busy_pix <= 0;
            visible_bundle <= 0; pix_snapshot_update <= 0;
        end else if (!pix_release[1]) begin
            req_toggle_pix <= 0; ack_sync_pix <= 0; busy_pix <= 0;
            visible_bundle <= 0; pix_snapshot_update <= 0;
        end else begin
            ack_sync_pix <= {ack_sync_pix[1:0],ack_toggle_src};
            pix_snapshot_update <= 0;
            if (pix_snapshot_request && (!busy_pix || ack_sync_pix[2]==req_toggle_pix)) begin
                if (busy_pix) begin
                    visible_bundle <= held_bundle;
                    pix_snapshot_update <= 1;
                end
                req_toggle_pix <= ~req_toggle_pix;
                busy_pix <= 1;
            end
        end
    end
endmodule
