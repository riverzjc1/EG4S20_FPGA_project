// 115200 8N1. Two-flop RX synchronizer; sample each bit at its center.
module m2v_uart #(parameter integer CLK_HZ=50_000_000,BAUD=115200)(
    input wire clk,rst_n,rx,
    output reg [7:0] rx_data,output reg rx_valid,rx_error,
    input wire [7:0] tx_data,input wire tx_valid,
    output wire tx_ready,output wire tx
);
    localparam integer DIV=(CLK_HZ+BAUD/2)/BAUD;
    (* syn_preserve=1 *) reg [1:0] rx_sync;
    reg rx_last;
    reg [1:0] rx_state;
    reg [15:0] rx_count,tx_count;
    reg [2:0] rx_bit;
    reg [7:0] rx_shift;
    reg [9:0] tx_shift;
    reg [3:0] tx_bit;
    reg tx_busy;
    assign tx_ready=!tx_busy;
    assign tx=tx_busy ? tx_shift[0]:1'b1;
    always @(posedge clk or negedge rst_n)begin
        if(!rst_n)begin rx_sync<=2'b11;rx_last<=1;end
        else begin rx_sync<={rx_sync[0],rx};rx_last<=rx_sync[1];end
    end
    always @(posedge clk or negedge rst_n)begin
        if(!rst_n)begin rx_state<=0;rx_count<=0;rx_bit<=0;rx_shift<=0;rx_data<=0;rx_valid<=0;rx_error<=0;end
        else begin
            rx_valid<=0;rx_error<=0;
            case(rx_state)
                0:if(rx_last && !rx_sync[1])begin rx_state<=1;rx_count<=DIV/2-1;end
                1:if(rx_count!=0)rx_count<=rx_count-1'b1;
                  else if(rx_sync[1])rx_state<=0;
                  else begin rx_state<=2;rx_count<=DIV-1;rx_bit<=0;end
                2:if(rx_count!=0)rx_count<=rx_count-1'b1;
                  else begin
                      rx_shift[rx_bit]<=rx_sync[1];rx_count<=DIV-1;
                      if(rx_bit==7)rx_state<=3;else rx_bit<=rx_bit+1'b1;
                  end
                3:if(rx_count!=0)rx_count<=rx_count-1'b1;
                  else begin
                      rx_state<=0;
                      if(rx_sync[1])begin rx_data<=rx_shift;rx_valid<=1;end
                      else rx_error<=1;
                  end
                default:rx_state<=0;
            endcase
        end
    end
    always @(posedge clk or negedge rst_n)begin
        if(!rst_n)begin tx_busy<=0;tx_count<=0;tx_bit<=0;tx_shift<=10'h3ff;end
        else if(!tx_busy)begin
            if(tx_valid)begin tx_busy<=1;tx_shift<={1'b1,tx_data,1'b0};tx_count<=DIV-1;tx_bit<=0;end
        end else if(tx_count!=0)tx_count<=tx_count-1'b1;
        else begin
            tx_count<=DIV-1;tx_shift<={1'b1,tx_shift[9:1]};
            if(tx_bit==9)tx_busy<=0;else tx_bit<=tx_bit+1'b1;
        end
    end
endmodule
