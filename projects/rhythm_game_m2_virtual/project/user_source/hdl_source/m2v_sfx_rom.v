// Lossless DPCM of the frozen three SFX clips. Adjacent deltas fit signed8.
// Reads must hold, advance by one, or restart at 0/1024/1536 (the player contract).
// The output matches the former synchronous signed16 ROM on the same clock.
module m2v_sfx_rom(input wire clk,rst_n,input wire [10:0] address,
    output wire signed [15:0] sample);
    reg signed [7:0] deltas[0:2047];
    reg signed [7:0] delta_q;
    reg signed [15:0] previous;
    reg [10:0] address_seen;
    initial $readmemh("m2v_sfx_delta.hex",deltas);
    always @(posedge clk)delta_q<=deltas[address];
    always @(posedge clk or negedge rst_n)
        if(!rst_n)begin previous<=0;address_seen<=0;end
        else if(address!=address_seen)begin
            address_seen<=address;
            previous<=(address==0 || address==1024 || address==1536) ? 16'sd0:sample;
        end
    assign sample=previous+{{8{delta_q[7]}},delta_q};
endmodule
