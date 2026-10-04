`timescale 1ns/1ps
module tb_m2v_m6_uart;
    reg clk=0,rst_n=0,rx=1;
    always #10 clk=~clk;
    wire [7:0] rx_data,peer_data;
    wire rx_valid,rx_error,tx_ready,tx,peer_valid;
    reg [7:0] tx_data=0;
    reg tx_valid=0;
    integer received=0,errors=0,transmitted=0;
    reg [7:0] expected=0;
    m2v_uart dut(.*);
    m2v_uart peer(.clk(clk),.rst_n(rst_n),.rx(tx),.rx_data(peer_data),.rx_valid(peer_valid),.rx_error(),
        .tx_data(8'd0),.tx_valid(1'b0),.tx_ready(),.tx());
    always @(posedge clk)begin
        if(rx_valid)begin if(rx_data!=expected)$fatal(1,"RX expected %02x got %02x",expected,rx_data);received=received+1;end
        if(rx_error)errors=errors+1;
        if(peer_valid)begin if(peer_data!=tx_data)$fatal(1,"TX data");transmitted=transmitted+1;end
    end
    task serial_byte(input [7:0] value,input real bit_ns,input bit stop_ok);
        integer i;
        begin
            expected=value;@(negedge clk);rx=0;#(bit_ns);
            for(i=0;i<8;i=i+1)begin rx=value[i];#(bit_ns);end
            rx=stop_ok;#(bit_ns);rx=1;#(bit_ns);
        end
    endtask
    task tx_byte(input [7:0] value);
        integer old;
        begin
            old=transmitted;@(negedge clk);tx_data=value;tx_valid=1;
            @(negedge clk);tx_valid=0;
            wait(tx_ready);repeat(10)@(negedge clk);
            if(transmitted!=old+1)$fatal(1,"TX missing");
        end
    endtask
    initial begin
        repeat(4)@(negedge clk);rst_n=1;repeat(4)@(negedge clk);
        serial_byte(8'h00,8680,1);serial_byte(8'hff,8680,1);serial_byte(8'h55,8540,1);serial_byte(8'ha6,8820,1);
        if(received!=4)$fatal(1,"RX count");
        @(negedge clk);rx=0;#100;rx=1;#10000;
        if(received!=4 || errors!=0)$fatal(1,"start glitch");
        serial_byte(8'h38,8680,0);if(errors!=1 || received!=4)$fatal(1,"stop framing rejection");
        serial_byte(8'h19,8680,1);if(received!=5)$fatal(1,"framing recovery");
        tx_byte(8'h00);tx_byte(8'h55);tx_byte(8'hff);tx_byte(8'ha6);
        @(negedge clk);rx=0;#20000;rst_n=0;rx=1;repeat(5)@(negedge clk);rst_n=1;
        #100000;if(received!=5 || !tx_ready || tx!=1)$fatal(1,"mid-byte reset");
        $display("PASS: M6 UART actual 50MHz/115200 8N1 RX=%0d TX=%0d +/-1.6%% baud/glitch/frame/reset",received,transmitted);
        $finish;
    end
    initial begin #10000000;$fatal(1,"UART watchdog");end
endmodule
