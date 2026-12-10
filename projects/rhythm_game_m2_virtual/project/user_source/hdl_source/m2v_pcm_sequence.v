// Small synthesizable 48 kHz PCM producer for the HDMI-audio interface.
// It deliberately exposes sample_valid/data instead of modelling I2S or TMDS;
// the board adapter will hand this stream to the official HDMI audio path.
module m2v_pcm_sequence #(
    parameter integer CLK_FREQ_HZ      = 50_000_000,
    parameter integer SAMPLE_RATE_HZ   = 48_000,
    parameter integer NOTE_HOLD_SAMPLES = 24_000,
    parameter integer CONTINUOUS = 0,
    parameter signed [23:0] AMP        = 24'sd2_000_000
) (
    input  wire clk,
    input  wire rst_n,
    input  wire enable,
    input  wire restart,
    output wire sample_tick,
    output reg  sample_valid,
    output reg signed [23:0] sample_left,
    output reg signed [23:0] sample_right
);
    reg [31:0] sample_acc;
    reg [31:0] phase_acc;
    reg [2:0]  note_index;
    reg [31:0] note_sample_count;
    wire [31:0] next_sample_acc = sample_acc + SAMPLE_RATE_HZ;
    // The accumulator stays in [0, CLK_FREQ_HZ). Compare its threshold
    // directly so the sample pulse does not carry an adder into game logic.
    // Retain the original expression for deliberately oversampled test clocks.
    wire sample_due = CLK_FREQ_HZ >= SAMPLE_RATE_HZ ?
        (sample_acc >= CLK_FREQ_HZ-SAMPLE_RATE_HZ) : (next_sample_acc >= CLK_FREQ_HZ);
    assign sample_tick = enable && !restart && sample_due;

    function [31:0] phase_inc;
        input [2:0] index;
        begin
            case (index)
                3'd0: phase_inc = 32'd23409862; // C4
                3'd1: phase_inc = 32'd29494578; // E4
                3'd2: phase_inc = 32'd35075155; // G4
                default: phase_inc = 32'd46819716; // C5
            endcase
        end
    endfunction

    always @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            sample_valid      <= 1'b0;
            sample_left       <= 24'sd0;
            sample_right      <= 24'sd0;
            sample_acc        <= 0;
            phase_acc         <= 0;
            note_index        <= 0;
            note_sample_count <= 0;
        end else if (enable || CONTINUOUS) begin
            sample_valid <= 1'b0;
            if (sample_due) begin
                sample_acc   <= next_sample_acc - CLK_FREQ_HZ;
                sample_valid <= 1'b1;
                if(enable && !restart) phase_acc <= phase_acc + phase_inc(note_index);
                if(!enable || restart) begin
                    sample_left<=0;sample_right<=0;
                end else if (phase_acc[31]) begin
                    sample_left  <= AMP;
                    sample_right <= AMP;
                end else begin
                    sample_left  <= -AMP;
                    sample_right <= -AMP;
                end
                if(enable && !restart && note_sample_count == NOTE_HOLD_SAMPLES - 1) begin
                    note_sample_count <= 0;
                    if (note_index == 3'd3)
                        note_index <= 0;
                    else
                        note_index <= note_index + 1'b1;
                end else if(enable && !restart) begin
                    note_sample_count <= note_sample_count + 1'b1;
                end
            end else begin
                sample_acc <= next_sample_acc;
            end
            if(restart) begin phase_acc<=0;note_index<=0;note_sample_count<=0;end
        end else begin
            sample_valid <= 1'b0;
        end
    end
endmodule
