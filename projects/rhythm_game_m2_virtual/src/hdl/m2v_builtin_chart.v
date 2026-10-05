// Exact frozen Song01/02 sample timestamps, PC-packed without quantization.
// All frozen timestamps are multiples of16 and fit the 18-bit quotient.
// Round-robin read/tag cache mirrors the existing CUSTOM read-side contract.
module m2v_builtin_chart(input wire clk,rst_n,song,input wire [43:0] heads,
    output wire [91:0] targets,output wire [43:0] counts,output wire [3:0] valid);
    reg [17:0] memory[0:511];
    initial $readmemh("m2v_builtin_chart.hex",memory);
    reg [1:0] lane,lane_d;reg song_d;
    wire [10:0] head=heads[lane*11+:11];
    reg [10:0] head_d,tag[0:3];
    reg [17:0] data;
    reg [22:0] cached[0:3];
    reg [3:0] cached_song,cached_valid;
    always @(posedge clk)data<=memory[{song,lane,head[5:0]}];
    integer i;
    always @(posedge clk or negedge rst_n)
        if(!rst_n)begin
            lane<=0;lane_d<=0;song_d<=0;head_d<=0;cached_song<=0;cached_valid<=0;
            for(i=0;i<4;i=i+1)begin cached[i]<=0;tag[i]<=0;end
        end else begin
            lane<=lane+1'b1;lane_d<=lane;song_d<=song;head_d<=head;
            cached[lane_d]<={1'b0,data,4'd0};
            tag[lane_d]<=head_d;cached_song[lane_d]<=song_d;cached_valid[lane_d]<=1;
        end
    assign counts=song ? {11'd60,11'd62,11'd55,11'd49}:{11'd16,11'd14,11'd26,11'd28};
    genvar l;
    generate for(l=0;l<4;l=l+1)begin : lanes
        assign targets[l*23+:23]=cached[l];
        assign valid[l]=cached_valid[l] && cached_song[l]==song && tag[l]==heads[l*11+:11];
    end endgenerate
endmodule
