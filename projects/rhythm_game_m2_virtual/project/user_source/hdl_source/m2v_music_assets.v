// Common column -> row profile -> material texture reader. Theme is a ROM
// page address; there is no Song01/Song02 drawing implementation. All fixed
// silhouettes, stretched sprites, tip reconstruction and material colors
// are PC-baked assets. Three-clock pixel latency, no TF/SDRAM bandwidth added.
module m2v_music_assets #(parameter INTRO_VISUAL=1)(
    input wire pix_clk,rst_n,snapshot_update,
    input wire [9:0] pixel_x,pixel_y,input wire [31:0] levels,
    input wire [2:0] ui_state,input wire selected_song,
    output wire visible,output wire [23:0] rgb
);
    (* rom_style="bram" *) reg [35:0] columns[0:511];
    (* rom_style="bram" *) reg [6:0] profiles[0:2047];
    (* rom_style="bram" *) reg [3:0] materials[0:4095];
    (* rom_style="none" *) reg [23:0] colors[0:127];
    (* rom_style="none" *) reg [62:0] intro_rows[0:127];
    initial begin
        `include "music_columns_init.vh"
        `include "music_profiles_init.vh"
        `include "music_material_pixels_init.vh"
        `include "music_palette_init.vh"
        `include "music_intro_rows_init.vh"
    end
    reg [15:0] fine_levels;
    always @(posedge pix_clk or negedge rst_n)
        if(!rst_n)fine_levels<=0;else if(snapshot_update)fine_levels<=levels[15:0];
    wire [9:0] dx=pixel_x>=320 ? pixel_x-10'd320:10'd320-pixel_x;
    wire [9:0] dy=pixel_y>=232 ? pixel_y-10'd232:10'd232-pixel_y;
    reg [35:0] column_q;reg [6:0] profile_q;reg [3:0] material_q;
    reg [9:0] x0,y0,dx0,dy0;reg [15:0] energy0;reg [2:0] state0;
    reg theme0,theme1,theme2,left0;
    wire energy_indexed=column_q[35];
    wire [7:0] top=energy_indexed ? column_q[23:16]:column_q[7:0];
    wire [9:0] local_y=y0-{2'd0,top};
    wire [1:0] band=energy_indexed ? column_q[33:32]:left0 ? column_q[22:21]:column_q[24:23];
    wire [3:0] energy=energy0[band*4+:4];
    wire [4:0] source_x=energy_indexed ? (left0 ? 5'd15-{1'b0,column_q[31:28]}:{1'b0,column_q[31:28]}):
                                              (left0 ? 5'd23-column_q[20:16]:column_q[20:16]);
    wire [4:0] energy_row={1'b0,column_q[27:24]}+{1'b0,energy};
    wire [10:0] profile_address=energy_indexed ? {energy_row,local_y[5:0]}:
        {3'd0,column_q[15:8]}+local_y[7:0];
    wire scene_active=state0==3 || state0==4 || state0==6 || state0==7;
    wire texture_valid=scene_active && dx0<256 && column_q[34] && y0>=top &&
        (energy_indexed ? local_y<64:local_y<{3'd0,column_q[31:25]});
    wire [1:0] tier=energy_indexed ? (energy>=9 ? 2'd2:energy>=5 ? 2'd1:2'd0):
                                                   (energy>=8 ? 2'd2:energy>=4 ? 2'd1:2'd0);
    wire shoulder=scene_active && energy_indexed && dx0>=67 && dx0<=222 && y0>=column_q[7:0] && y0<={2'd0,column_q[15:8]}+1'b1;
    wire [23:0] shoulder_rgb=y0=={2'd0,column_q[15:8]}+1'b1 ? 24'hc99c53:24'hfff0c5;
    reg texture1,texture2,shoulder1,shoulder2;
    reg [4:0] sx1,sx2;reg [1:0] tier1,tier2;reg [23:0] shoulder_color1,shoulder_color2;

    wire [62:0] intro= intro_rows[dy0[6:0]];
    function stroke;
        input [16:0] shape;input [9:0] position;input [3:0] amplitude;
        begin stroke=shape[16] &&
            ((position=={3'd0,shape[6:0]} && amplitude>=shape[11:8]) ||
             (shape[7] && position=={3'd0,shape[6:0]}+1'b1 && amplitude>=shape[15:12]));
        end
    endfunction
    wire halo=dy0<=57 && dx0>={4'd0,intro[5:0]} && dx0<={4'd0,intro[11:6]};
    // Axis strokes use the selected energy as a sprite extent address.
    wire horizontal=dy0<=1 && dx0>=61 && dx0<(10'd63+{5'd0,energy0[3:0],1'b0});
    wire vertical=dx0<=1 && dy0>=61 && dy0<(10'd63+{5'd0,energy0[15:12],1'b0});
    wire spokes=dy0<128 && (horizontal || vertical || stroke(intro[28:12],dx0,energy0[11:8]) ||
        stroke(intro[45:29],dx0,energy0[7:4]) || stroke(intro[62:46],dx0,energy0[7:4]));
    // The MODE_MENU compositor covers INTRO with an opaque TF loading page.
    // A constant zero removes its hidden decoration while legacy users keep it.
    wire intro_valid=INTRO_VISUAL && state0==0 && (halo || spokes);
    wire [23:0] intro_rgb=spokes ? (theme0 ? 24'hffe097:24'h8bfce3):(theme0 ? 24'hb9a268:24'h529c96);
    reg intro1,intro2;reg [23:0] intro_color1,intro_color2;
    always @(posedge pix_clk)begin
        column_q<=columns[{selected_song,dx[7:0]}];
        profile_q<=profiles[profile_address];material_q<=materials[{profile_q,sx1}];
    end
    always @(posedge pix_clk or negedge rst_n)
        if(!rst_n)begin
            x0<=0;y0<=0;dx0<=0;dy0<=0;energy0<=0;state0<=0;theme0<=0;theme1<=0;theme2<=0;left0<=0;
            texture1<=0;texture2<=0;shoulder1<=0;shoulder2<=0;sx1<=0;sx2<=0;tier1<=0;tier2<=0;
            shoulder_color1<=0;shoulder_color2<=0;intro1<=0;intro2<=0;intro_color1<=0;intro_color2<=0;
        end else begin
            x0<=pixel_x;y0<=pixel_y;dx0<=dx;dy0<=dy;energy0<=fine_levels;state0<=ui_state;theme0<=selected_song;left0<=pixel_x<320;
            theme1<=theme0;theme2<=theme1;texture1<=texture_valid;texture2<=texture1;
            sx1<=source_x;sx2<=sx1;tier1<=tier;tier2<=tier1;
            shoulder1<=shoulder;shoulder2<=shoulder1;shoulder_color1<=shoulder_rgb;shoulder_color2<=shoulder_color1;
            intro1<=intro_valid;intro2<=intro1;intro_color1<=intro_rgb;intro_color2<=intro_color1;
        end
    wire [3:0] index=material_q;
    assign visible=intro2 || shoulder2 || (texture2 && index!=0);
    assign rgb=intro2 ? intro_color2:shoulder2 ? shoulder_color2:colors[{theme2,tier2,index}];
endmodule
