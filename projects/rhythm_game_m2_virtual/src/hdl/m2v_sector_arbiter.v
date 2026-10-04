// One sector at a time; queued requests cannot lose a pulse while the other
// client owns CMD17. PCM wins at every sector boundary, not every BMP frame.
module m2v_sector_arbiter(input wire clk,rst_n,
    input wire audio_req,bmp_req,sector_valid,sector_end,
    input wire [31:0] audio_addr,bmp_addr,
    output reg req,output reg [31:0] addr,
    output reg audio_owner,output reg busy);
    reg audio_pending,bmp_pending;
    // Official bmp_read holds its request high until sector_end. Queue only
    // the rising edge, otherwise the same sector is spuriously queued again.
    reg bmp_previous;
    wire bmp_new=bmp_req && !bmp_previous;
    reg [31:0] audio_saved,bmp_saved;
    always @(posedge clk or negedge rst_n)begin
        if(!rst_n)begin
            req<=0;addr<=0;audio_owner<=0;busy<=0;
            audio_pending<=0;bmp_pending<=0;audio_saved<=0;bmp_saved<=0;bmp_previous<=0;
        end else begin
            bmp_previous<=bmp_req;
            if(audio_req)begin audio_pending<=1;audio_saved<=audio_addr;end
            if(bmp_new)begin bmp_pending<=1;bmp_saved<=bmp_addr;end
            // sd_init_done rises before the official controller finishes
            // CMD16. Hold the selected request until its first payload byte
            // proves acceptance; a one-cycle pulse can otherwise be lost.
            if(busy)begin
                if(sector_valid)req<=0;
                if(sector_end)begin busy<=0;req<=0;end
            end
            else if(audio_pending || audio_req)begin
                req<=1;addr<=audio_req ? audio_addr:audio_saved;
                audio_owner<=1;busy<=1;audio_pending<=0;
            end else if(bmp_pending || bmp_new)begin
                req<=1;addr<=bmp_new ? bmp_addr:bmp_saved;
                audio_owner<=0;busy<=1;bmp_pending<=0;
            end else req<=0;
        end
    end
endmodule
