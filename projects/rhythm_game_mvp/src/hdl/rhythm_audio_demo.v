// Small hardware-friendly PCM source: four 250 ms square-wave notes at 8-bit PCM.
module rhythm_audio_demo (
    input  wire       clk,
    input  wire       rst_n,
    output reg [7:0] pcm_u8
);
    reg [15:0] phase;
    reg [12:0] sample_index;
    reg [15:0] phase_step;

    always @(*) begin
        if      (sample_index < 13'd2000) phase_step = 16'd3604; // about 440 Hz
        else if (sample_index < 13'd4000) phase_step = 16'd4543; // about 554 Hz
        else if (sample_index < 13'd6000) phase_step = 16'd5407; // about 660 Hz
        else                               phase_step = 16'd7210; // about 880 Hz
    end

    always @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            phase        <= 0;
            sample_index <= 0;
            pcm_u8       <= 8'h80;
        end else begin
            phase        <= phase + phase_step;
            sample_index <= sample_index + 1'b1;
            pcm_u8       <= phase[15] ? 8'hC0 : 8'h40;
        end
    end
endmodule
