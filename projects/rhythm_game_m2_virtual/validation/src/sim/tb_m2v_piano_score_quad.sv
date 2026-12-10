`timescale 1ns/1ps
module tb_m2v_piano_score_quad;
reg clk=0,rst=1,start=0,ack=0,valid=0,eos=0;always #5 clk=~clk;
reg [7:0] b=0;wire ready,req,sdreq,wr;wire [31:0] addr;wire [23:0] rgb;
integer w=1280,h=960,length,pixels=0,scale=2;
reg [1:0] zoom=1,expected_zoom=1;
integer corrupt_offset=-1;reg [7:0] corrupt_byte=0;reg fixture=0;reg [7:0] image_bytes[0:3686453];integer fd;
bmp_read #(.ALLOW_QUAD(1),.ALLOW_ZOOM(1),.ALLOW_DOWNSCALE2(1)) dut(.clk(clk),.rst(rst),.ready(ready),.scan_start(1'b0),.scan_start_sector(32'd0),.scan_max_sector(32'd0),.scan_target_count(3'd1),
 .scan_done(),.scan_found_valid(),.scan_found_sector(),.scan_found_total(),.state_code(),.score_quad(1'b1),.background_scale(zoom),.load_start(start),.load_sector(32'd0),.sd_init_done(1'b1),.bmp_width(16'd640),.bmp_height(16'd480),
 .write_req(req),.write_req_ack(ack),.sd_sec_read(sdreq),.sd_sec_read_addr(addr),.sd_sec_read_data(b),.sd_sec_read_data_valid(valid),.sd_sec_read_end(eos),.bmp_data_wr_en(wr),.bmp_data(rgb));
function [7:0] byte_at;input integer n;integer offset,c,px,py;begin
 if(n==corrupt_offset)byte_at=corrupt_byte;
 else if(fixture && n<3686454)byte_at=image_bytes[n];
 else if(n>=54 && n<length)begin offset=n-54;c=offset%3;px=(offset/3)%w;py=(offset/3)/w;
 byte_at=c==0 ? (px^py):c==1 ? py:px;end
 else if(n>=2 && n<6)byte_at=length>>((n-2)*8);
 else if(n>=18 && n<22)byte_at=w>>((n-18)*8);
 else if(n>=22 && n<26)byte_at=h>>((n-22)*8);
 else case(n)0:byte_at="B";1:byte_at="M";10:byte_at=54;14:byte_at=40;26:byte_at=1;28:byte_at=24;default:byte_at=0;endcase
end endfunction
integer ex,ey;reg [23:0] expected;
always @(posedge clk)begin #1;if(wr)begin
 ex=(pixels%640)+(expected_zoom%2)*640;
 ey=(pixels/640)+(expected_zoom<2 ? 480:0);
 expected={8'(ex),8'(ey),8'(ex^ey)};
 if(pixels>=307200)$fatal(1,"Too many pixels");
 if(rgb!==expected)$fatal(1,"pixel %d got %h expected %h",pixels,rgb,expected);
 if(fixture)$fdisplay(fd,"%06x",rgb);
 pixels=pixels+1;
end end
task sector;input integer s;integer j;begin
 wait(sdreq);for(j=0;j<512;j=j+1)begin @(negedge clk);valid=1;b=byte_at(s*512+j);
 if(j%71==0)begin @(negedge clk);valid=0;@(negedge clk);end end
 @(negedge clk);valid=0;eos=1;@(negedge clk);eos=0;repeat(5)@(negedge clk);
end endtask
task image;input integer factor;integer s;begin
 scale=factor;expected_zoom=zoom;w=640*factor;h=480*factor;length=54+w*h*3;pixels=0;
 @(negedge clk);start=1;@(negedge clk);start=0;sector(0);wait(req);
 @(negedge clk);ack=1;@(negedge clk);ack=0;
 for(s=0;s<(length+511)/512;s=s+1)begin
   sector(s);
   if(s==20)zoom=expected_zoom==2 ? 0:2;
 end
 wait(ready);repeat(8)@(negedge clk);
 if(pixels!=307200)$fatal(1,"wrong output count %d",pixels);
 $display("PASS: %dx%d BMP -> 640x480 zoom=%0d exact %d pixels",w,h,expected_zoom,pixels);
end endtask
always @(posedge clk)if(dut.rgb_complete && dut.shrink && dut.shrink_keep && dut.border_left!=0)
 $fatal(1,"Border scheduler overlaps retained image pixel");
task reject(input integer offset,input reg [7:0] value);begin
 w=1280;h=960;length=3686454;pixels=0;corrupt_offset=offset;corrupt_byte=value;
 @(negedge clk);start=1;@(negedge clk);start=0;sector(0);repeat(12)@(negedge clk);
 if(!ready || req || pixels)$fatal(1,"Malformed header accepted byte %0d",offset);
 corrupt_offset=-1;
end endtask
initial begin repeat(5)@(negedge clk);rst=0;
 zoom=0;image(2);zoom=1;image(2);zoom=2;image(2);zoom=3;image(2);
 $display("PASS: four HD score quadrants, each 307200 exact pixels, including page3 and mid-load page changes");$finish;end
initial begin #300000000;$fatal(1,"timeout");end
endmodule
