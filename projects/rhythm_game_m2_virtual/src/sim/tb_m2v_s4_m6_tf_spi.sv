`timescale 1ns/1ps
module tb_m2v_s4_m6_tf_spi;
    reg clk=0,sd_clk=0,rst_n=0;
    always #10 clk=~clk;always #5 sd_clk=~sd_clk;
    wire initialized,req,valid_data,sector_end,cs,sck,mosi,miso,busy_sd,recover;
    wire [31:0] address;wire [7:0] data,boot_data;
    wire boot_busy,boot_valid,boot_abort,fault,prepared,committed,idle,chart_valid,song;
    wire [2:0] status;wire busy;wire [10:0] notes;
    wire [91:0] targets;wire [43:0] counts;wire [3:0] target_valid;
    integer reads,bytes=0;
    m2v_chart_tf loader(.capabilities(),.event_count(),.image_count(),.event_write(),.event_address(),.event_data(),.packet_samples(),.record_valid(),.audio_samples(),.audio_lba(),.load_start(1'b0),.load_package(1'b0),.header_only(1'b0),.load_slot_a(32'd0),.load_slot_b(32'd0),.rst_n(rst_n),.clk(clk),.sd_clk(sd_clk),.sd_initialized(initialized),
        .sector_data(data),.sector_valid(valid_data),.sector_end(sector_end),.sector_req(req),.sector_addr(address),
        .busy_sd(busy_sd),.sd_recover(recover),.boot_busy(boot_busy),.fault(fault),.boot_data(boot_data),
        .boot_valid(boot_valid),.boot_abort(boot_abort),.chart_prepared(prepared),.chart_committed(committed),.chart_failed(status==4),.chart_idle(!busy));
    m2v_custom_chart store(.package_mode(1'b0),.package_samples(23'd0),.clk(clk),.rst_n(rst_n),.allow_upload(boot_busy),.rx_data(boot_data),
        .rx_valid(boot_valid),.rx_error(boot_abort),.tx_data(),.tx_valid(),.tx_ready(1'b1),.heads(44'd0),
        .targets(targets),.counts(counts),.target_valid(target_valid),.valid(chart_valid),.song(song),
        .note_count(notes),.status(status),.busy(busy),.committed(committed),.generation(),.prepared(prepared));
    sd_card_top #(.SPI_LOW_SPEED_DIV(0),.SPI_HIGH_SPEED_DIV(0)) sd(.clk(sd_clk),.rst(!rst_n || recover),
        .SD_nCS(cs),.SD_DCLK(sck),.SD_MOSI(mosi),.SD_MISO(miso),.sd_init_done(initialized),
        .sd_sec_read(req),.sd_sec_read_addr(address),.sd_sec_read_data(data),.sd_sec_read_data_valid(valid_data),.sd_sec_read_end(sector_end),
        .sd_sec_write(1'b0),.sd_sec_write_addr(32'd0),.sd_sec_write_data(8'd0),.sd_sec_write_data_req(),.sd_sec_write_end());
    m2v_sd_card_model #(.TF_CUSTOM(1),.FORMAL_MEDIA(1)) card(.cs(cs),.sck(sck),.mosi(mosi),.miso(miso),.read_commands(reads));
    always @(posedge sd_clk)if(valid_data)bytes=bytes+1;
    always #1000000 $display("INFO: TF SPI init=%0d reads=%0d bytes=%0d req=%0d state=%0d purpose=%0d index=%0d remain=%0d status=%0d last=%0d done=%0d flight=%0d",initialized,reads,bytes,req,loader.state,loader.purpose,loader.byte_index,loader.remaining,status,loader.last_seen,loader.sector_done_seen,loader.flight);
    initial begin
        #203;rst_n=1;wait(!boot_busy);repeat(50)@(negedge clk);
        if(fault || !chart_valid || notes!=4 || !song || counts!={11'd1,11'd1,11'd1,11'd1} || target_valid!=15)
            $fatal(1,"TF actual SPI restore fault=%0d valid=%0d count=%0d song=%0d",fault,chart_valid,notes,song);
        if(targets!={23'd5440,23'd3840,23'd2240,23'd640})$fatal(1,"TF actual SPI targets");
        if(reads!=3 || bytes!=1536 || busy_sd)$fatal(1,"TF exact sector transaction");
        $display("PASS: M6 TF real SPI CMD17 -> async FIFO -> production parser CRC/atomic CUSTOM4 sectors=%0d bytes=%0d",reads,bytes);$finish;
    end
    initial begin #20000000;$fatal(1,"TF SPI watchdog");end
endmodule
