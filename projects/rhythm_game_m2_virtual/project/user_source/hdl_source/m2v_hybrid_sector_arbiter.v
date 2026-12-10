// PCM first at each sector boundary; alternate BMP and local patch if both wait.
module m2v_hybrid_sector_arbiter(input wire clk,rst_n,
 input wire audio_req,bmp_req,local_req,sector_valid,sector_end,
 input wire [31:0] audio_addr,bmp_addr,local_addr,
 output reg req,output reg [31:0] addr,output reg [1:0] owner);
 reg busy,ap,bp,lp,bmp_previous,prefer_local;
 reg [31:0] asaved,bsaved,lsaved;
 wire bn=bmp_req && !bmp_previous;
 always @(posedge clk or negedge rst_n)begin
  if(!rst_n)begin req<=0;addr<=0;owner<=0;busy<=0;ap<=0;bp<=0;lp<=0;
   bmp_previous<=0;prefer_local<=1;asaved<=0;bsaved<=0;lsaved<=0;end
  else begin
   bmp_previous<=bmp_req;
   if(audio_req)begin ap<=1;asaved<=audio_addr;end
   if(bn)begin bp<=1;bsaved<=bmp_addr;end
   if(local_req)begin lp<=1;lsaved<=local_addr;end
   if(busy)begin
    if(sector_valid)req<=0;
    if(sector_end)begin busy<=0;req<=0;end
   end else if(ap || audio_req)begin
    req<=1;addr<=audio_req ? audio_addr:asaved;owner<=1;busy<=1;ap<=0;
   end else if((lp || local_req) && (prefer_local || !(bp || bn)))begin
    req<=1;addr<=local_req ? local_addr:lsaved;owner<=2;busy<=1;lp<=0;prefer_local<=0;
   end else if(bp || bn)begin
    req<=1;addr<=bn ? bmp_addr:bsaved;owner<=0;busy<=1;bp<=0;prefer_local<=1;
   end else req<=0;
  end
 end
endmodule
