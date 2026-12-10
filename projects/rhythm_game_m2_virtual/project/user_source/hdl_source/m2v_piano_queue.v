// Single game-clock event queue, 512 entries packed into one BRAM32K.
// A 32-bit event is sample[22:0], pressed, note[6:0], reserved zero.
// Small ingress register bridges adjacent scanner events during word writes.
module m2v_piano_queue (
    input wire clk,rst_n,clear,
    input wire push,input wire [6:0] note,input wire pressed,input wire [22:0] timestamp,
    input wire pop,output reg valid,output reg [31:0] event_data,
    output wire empty,output reg overflow
);
    reg [9:0] wp,rp;
    reg [1:0] wstate,rstate;
    reg [31:0] ingress;
    reg ingress_valid;
    reg [15:0] low_word;
    wire [15:0] q;
    wire full=(wp[8:0]==rp[8:0]) && wp[9]!=rp[9];
    assign empty=wp==rp;
    m2v_bram32k memory(.clk_a(clk),.en_a(wstate!=0),.write_a(wstate!=0),
        .address_a({1'b0,wp[8:0],wstate==2}),.data_a(wstate==1 ? ingress[15:0]:ingress[31:16]),.q_a(),
        .clk_b(clk),.en_b(rstate==1 || rstate==2),.write_b(1'b0),
        .address_b({1'b0,rp[8:0],rstate==2}),.data_b(16'd0),.q_b(q));
    always @(posedge clk or negedge rst_n)
        if(!rst_n)begin wp<=0;rp<=0;wstate<=0;rstate<=0;ingress<=0;ingress_valid<=0;valid<=0;event_data<=0;low_word<=0;overflow<=0;end
        else if(clear)begin wp<=0;rp<=0;wstate<=0;rstate<=0;ingress_valid<=0;valid<=0;overflow<=0;end
        else begin
            valid<=0;
            if(push)begin
                if(wstate!=0 || ingress_valid || full)overflow<=1;
                else begin ingress<={timestamp,pressed,note,1'b0};ingress_valid<=1;end
            end
            case(wstate)
                0:if(ingress_valid && !full)begin wstate<=1;ingress_valid<=0;end
                1:wstate<=2;
                2:begin wp<=wp+1'b1;wstate<=0;end
                default:wstate<=0;
            endcase
            case(rstate)
                0:if(pop && !empty)rstate<=1;
                1:rstate<=2;
                2:begin low_word<=q;rstate<=3;end
                3:begin event_data<={q,low_word};valid<=1;rp<=rp+1'b1;rstate<=0;end
                default:rstate<=0;
            endcase
        end
endmodule
