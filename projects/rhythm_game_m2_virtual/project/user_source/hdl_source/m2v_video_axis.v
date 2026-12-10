// Registered 640-pixel stream. EOL accompanies the final valid pixel.
module m2v_video_axis (
    input wire clk,rst_n,vs,de,
    input wire [23:0] rgb,
    output reg user,valid,last,
    output wire sof_early,
    output reg [23:0] data
);
    reg vs_d,arm;
    reg [9:0] x;
    // Anlogic frame trigger must lead its first valid/data by one cycle.
    // Canonical AXIS user remains available separately for checking.
    assign sof_early=arm && de;
    always @(posedge clk or negedge rst_n) begin
        if(!rst_n) begin vs_d<=0;arm<=1;x<=0;user<=0;valid<=0;last<=0;data<=0;end
        else begin
            vs_d<=vs;user<=0;last<=0;valid<=de;data<=rgb;
            if(vs!=vs_d)arm<=1;
            if(de) begin
                user<=arm;arm<=0;
                last<=(x==639);
                x<=(x==639) ? 0 : x+1'b1;
            end else x<=0;
        end
    end
endmodule
