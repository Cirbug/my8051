`timescale 1ns/1ps
module tb_download_program_ram;
reg clk=0, cpu_rst=1, wr_en=0, rom_stb=0;
reg [15:0] wr_addr=0, rom_addr=0, image_size=16384;
reg [7:0] wr_data=0;
wire [31:0] rom_data;
wire rom_ack;
integer i,j;
reg [31:0] expected;
always #5 clk=~clk;
download_program_ram dut (
 .clk(clk), .write_clk(clk), .cpu_rst(cpu_rst), .wr_en(wr_en), .wr_addr(wr_addr),
 .wr_data(wr_data), .image_size(image_size), .rom_addr(rom_addr),
 .rom_stb(rom_stb), .rom_cyc(rom_stb), .rom_data(rom_data), .rom_ack(rom_ack)
);
function [7:0] pattern;
 input integer addr;
 begin pattern=(addr*37) ^ (addr>>8); end
endfunction
task check;
 input [15:0] address;
 integer a;
 begin
  @(negedge clk); rom_addr=address; rom_stb=1;
  expected=0;
  for(j=0;j<4;j=j+1) begin
   a=address+j;
   if(a<image_size) expected[j*8+:8]=pattern(a);
  end
  @(posedge clk); #1;
  if(!rom_ack || rom_data!==expected)
   $fatal(1,"RAM at %h: %h expected %h ack=%b",address,rom_data,expected,rom_ack);
 end
endtask
initial begin
 for(i=0;i<16384;i=i+1) begin
  @(negedge clk); wr_en=1; wr_addr=i; wr_data=pattern(i);
 end
 @(negedge clk); wr_en=0; cpu_rst=0;
 for(i=0;i<40;i=i+1) check(i);
 for(i=16378;i<16388;i=i+1) check(i);
 check(16'hfffe); check(16'hffff);
 image_size=5;
 for(i=0;i<12;i=i+1) check(i);
 @(negedge clk); rom_stb=0;
 @(posedge clk); #1;
 if(rom_ack) $fatal(1,"ack stuck");
 $display("ALL PROGRAM RAM TESTS PASSED (unaligned, limit, short image, no wrap)");
 $finish;
end
endmodule
