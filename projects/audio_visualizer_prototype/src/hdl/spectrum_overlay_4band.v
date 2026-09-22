// Combinational 640x480 RGB565 overlay: four 120-pixel-wide bars, bottom aligned.
module spectrum_overlay_4band (
    input  wire       de,
    input  wire [9:0] pixel_x,
    input  wire [9:0] pixel_y,
    input  wire [7:0] level_0,
    input  wire [7:0] level_1,
    input  wire [7:0] level_2,
    input  wire [7:0] level_3,
    output reg        overlay_en,
    output reg [15:0] overlay_rgb565
);
    reg [7:0] selected_level;
    reg [15:0] selected_color;
    reg in_bar_region;

    always @(*) begin
        selected_level = 8'd0;
        selected_color = 16'h0000;
        in_bar_region = 1'b0;
        if ((pixel_x >= 10'd40) && (pixel_x < 10'd160)) begin
            selected_level = level_0;
            selected_color = 16'hf800;
            in_bar_region = 1'b1;
        end else if ((pixel_x >= 10'd180) && (pixel_x < 10'd300)) begin
            selected_level = level_1;
            selected_color = 16'hffe0;
            in_bar_region = 1'b1;
        end else if ((pixel_x >= 10'd320) && (pixel_x < 10'd440)) begin
            selected_level = level_2;
            selected_color = 16'h07e0;
            in_bar_region = 1'b1;
        end else if ((pixel_x >= 10'd460) && (pixel_x < 10'd580)) begin
            selected_level = level_3;
            selected_color = 16'h001f;
            in_bar_region = 1'b1;
        end

        // The visible chart is y=300..459; one level unit equals half a pixel.
        overlay_en = de && in_bar_region && (pixel_y >= 10'd300) &&
                     (pixel_y < 10'd460) && ((10'd460 - pixel_y) <= {1'b0, selected_level[7:1]});
        overlay_rgb565 = overlay_en ? selected_color : 16'h0000;
    end
endmodule
