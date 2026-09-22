`timescale 1ns/1ps

module tb_m2v_framebuffer;
    localparam integer FRAME_WIDTH  = 640;
    localparam integer FRAME_HEIGHT = 480;
    reg clk = 1'b0;
    reg rst_n = 1'b0;
    reg manual_next = 1'b0;
    reg auto_enable = 1'b0;
    reg auto_tick = 1'b0;
    reg [9:0] pixel_x = 0;
    reg [9:0] pixel_y = 0;
    wire display_buffer;
    wire [18:0] pixel_addr;
    wire [23:0] pixel_rgb;
    integer frame_fd;
    integer file_fd;
    integer byte_value;
    integer blue_byte;
    integer green_byte;
    integer red_byte;
    integer row;
    integer col;
    integer x;
    integer y;
    reg [31:0] signature0;
    reg [31:0] signature1;

    assign pixel_addr = pixel_y * FRAME_WIDTH + pixel_x;
    always #5 clk = ~clk;

    m2v_frame_switcher u_switcher (
        .clk(clk), .rst_n(rst_n), .manual_next(manual_next),
        .auto_enable(auto_enable), .auto_tick(auto_tick), .display_buffer(display_buffer)
    );

    m2v_framebuffer u_framebuffer (
        .pixel_addr(pixel_addr), .display_buffer(display_buffer), .pixel_rgb(pixel_rgb)
    );

    task write_bmp_header;
        begin
            $fwrite(frame_fd, "BM");
            $fwrite(frame_fd, "%c%c%c%c", 8'h36, 8'h10, 8'h0E, 8'h00);
            $fwrite(frame_fd, "%c%c%c%c", 0,0,0,0);
            $fwrite(frame_fd, "%c%c%c%c", 8'h36,0,0,0);
            $fwrite(frame_fd, "%c%c%c%c", 8'h28,0,0,0);
            $fwrite(frame_fd, "%c%c%c%c", 8'h80,2,0,0);
            $fwrite(frame_fd, "%c%c%c%c", 8'h20,8'hFE,8'hFF,8'hFF);
            $fwrite(frame_fd, "%c%c", 1,0); $fwrite(frame_fd, "%c%c", 8'h18,0);
            $fwrite(frame_fd, "%c%c%c%c", 0,0,0,0);
            $fwrite(frame_fd, "%c%c%c%c", 0,8'h10,14,0);
            $fwrite(frame_fd, "%c%c%c%c%c%c%c%c%c%c%c%c%c%c%c%c", 0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0);
        end
    endtask

    task load_image0;
        begin
            file_fd = $fopen("../../assets/card_image_0.bmp", "rb");
            if (file_fd == 0) $fatal(1, "cannot open virtual TF image 0");
            signature0 = 0;
            for (col = 0; col < 54; col = col + 1) byte_value = $fgetc(file_fd);
            for (row = 0; row < FRAME_HEIGHT; row = row + 1)
                for (col = 0; col < FRAME_WIDTH; col = col + 1) begin
                    blue_byte = $fgetc(file_fd); green_byte = $fgetc(file_fd); red_byte = $fgetc(file_fd);
                    if ((blue_byte < 0) || (green_byte < 0) || (red_byte < 0)) $fatal(1, "truncated virtual TF image 0");
                    u_framebuffer.frame0[(FRAME_HEIGHT - 1 - row) * FRAME_WIDTH + col] = {red_byte[7:0], green_byte[7:0], blue_byte[7:0]};
                    signature0 = signature0 ^ {red_byte[7:0], green_byte[7:0], blue_byte[7:0]};
                end
            $fclose(file_fd);
        end
    endtask

    task load_image1;
        begin
            file_fd = $fopen("../../assets/card_image_1.bmp", "rb");
            if (file_fd == 0) $fatal(1, "cannot open virtual TF image 1");
            signature1 = 0;
            for (col = 0; col < 54; col = col + 1) byte_value = $fgetc(file_fd);
            for (row = 0; row < FRAME_HEIGHT; row = row + 1)
                for (col = 0; col < FRAME_WIDTH; col = col + 1) begin
                    blue_byte = $fgetc(file_fd); green_byte = $fgetc(file_fd); red_byte = $fgetc(file_fd);
                    if ((blue_byte < 0) || (green_byte < 0) || (red_byte < 0)) $fatal(1, "truncated virtual TF image 1");
                    u_framebuffer.frame1[(FRAME_HEIGHT - 1 - row) * FRAME_WIDTH + col] = {red_byte[7:0], green_byte[7:0], blue_byte[7:0]};
                    signature1 = signature1 ^ {red_byte[7:0], green_byte[7:0], blue_byte[7:0]};
                end
            $fclose(file_fd);
        end
    endtask

    task capture_frame;
        input [255:0] filename;
        begin
            frame_fd = $fopen(filename, "wb");
            if (frame_fd == 0) $fatal(1, "cannot create virtual display frame");
            write_bmp_header;
            for (y = 0; y < FRAME_HEIGHT; y = y + 1)
                for (x = 0; x < FRAME_WIDTH; x = x + 1) begin
                    pixel_x = x; pixel_y = y; #1;
                    if ((^pixel_rgb) === 1'bx) $fatal(1, "X pixel on virtual HDMI sink");
                    $fwrite(frame_fd, "%c%c%c", pixel_rgb[7:0], pixel_rgb[15:8], pixel_rgb[23:16]);
                end
            $fclose(frame_fd);
        end
    endtask

    task pulse_manual_next;
        begin
            @(negedge clk); manual_next = 1'b1;
            @(negedge clk); manual_next = 1'b0;
        end
    endtask

    task pulse_auto_tick;
        begin
            @(negedge clk); auto_tick = 1'b1;
            @(negedge clk); auto_tick = 1'b0;
        end
    endtask

    initial begin
        load_image0;
        load_image1;
        if (signature0 == signature1) $fatal(1, "virtual TF images are not distinguishable");
        repeat (2) @(posedge clk);
        rst_n = 1'b1;
        if (display_buffer !== 1'b0) $fatal(1, "first frame buffer is not selected after reset");
        capture_frame("artifacts/m2v_first_image.bmp");
        pulse_manual_next;
        if (display_buffer !== 1'b1) $fatal(1, "manual image switch failed");
        capture_frame("artifacts/m2v_manual_next.bmp");
        auto_enable = 1'b1;
        pulse_auto_tick;
        if (display_buffer !== 1'b0) $fatal(1, "automatic image switch failed");
        capture_frame("artifacts/m2v_auto_next.bmp");
        $display("PASS: M2-V1 virtual TF/BMP -> double SDRAM -> display, manual/auto switching");
        $finish;
    end
endmodule
