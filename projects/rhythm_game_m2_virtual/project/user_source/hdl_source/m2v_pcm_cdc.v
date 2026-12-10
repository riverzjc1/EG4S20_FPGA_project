// Stereo mailbox, source data held until the destination acknowledges it.
// At 48 kHz, even the 25 MHz destination has >500 cycles between samples.
module m2v_pcm_cdc (
    input wire rst_n,src_clk,dst_clk,src_valid,
    input wire [23:0] src_left,src_right,
    output reg dst_valid,
    output reg [23:0] dst_left,dst_right,
    output reg overflow
);
    reg [1:0] src_release,dst_release;
    reg req,ack;
    reg [2:0] req_sync,ack_sync;
    reg [47:0] held;
    always @(posedge src_clk or negedge rst_n)
        if(!rst_n)src_release<=0;else src_release<={src_release[0],1'b1};
    always @(posedge dst_clk or negedge rst_n)
        if(!rst_n)dst_release<=0;else dst_release<={dst_release[0],1'b1};
    always @(posedge src_clk or negedge rst_n)begin
        if(!rst_n)begin req<=0;ack_sync<=0;held<=0;overflow<=0;end
        else if(src_release[1])begin
            ack_sync<={ack_sync[1:0],ack};
            if(src_valid)begin
                if(req!=ack_sync[2])overflow<=1;
                else begin held<={src_right,src_left};req<=~req;end
            end
        end
    end
    always @(posedge dst_clk or negedge rst_n)begin
        if(!rst_n)begin req_sync<=0;ack<=0;dst_valid<=0;dst_left<=0;dst_right<=0;end
        else if(dst_release[1])begin
            req_sync<={req_sync[1:0],req};dst_valid<=0;
            if(req_sync[2]!=ack)begin
                {dst_right,dst_left}<=held;dst_valid<=1;ack<=req_sync[2];
            end
        end
    end
endmodule
