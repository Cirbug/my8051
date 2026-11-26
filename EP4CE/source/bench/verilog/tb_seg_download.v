`timescale 1ns/1ps
module tb_seg_download;
reg clk=0, rst_n=0, uart_rx=1;
wire uart_tx;
wire [0:3] led;
wire ds, shcp, stcp, blank;
always #10 clk=~clk;
// CPU has its real 25 MHz clock; only download baud is accelerated.
fpga_top #(.DOWNLOAD_BAUD(6250000)) dut (
 .clk(clk), .rst_n(rst_n), .uart_rx(uart_rx), .uart_tx(uart_tx), .led(led),
 .ledsd_ds(ds), .ledsd_shcp(shcp), .ledsd_stcp(stcp), .ledsd_bl(blank)
);
integer packet_length;
reg [7:0] packet[0:16387];
reg [15:0] shift_register=0, latch_register=0;
integer shifts=0, enabled=0, digit=0, latch_count=0;
reg have_latch=0;
time first_frame,last_frame;
function [7:0] segment;
 input integer n;
 begin case(n)
  0:segment=8'hc0; 1:segment=8'hf9; 2:segment=8'ha4;
  3:segment=8'hb0; 4:segment=8'h99; 5:segment=8'h92;
 endcase end
endfunction

// Two cascaded 74HC595s: first 8 bits end in U25, last 8 in U24.
always @(posedge shcp) if (!dut.cpu_rst) begin
 if(blank!==1) $fatal(1,"Shift while display enabled");
 shift_register={shift_register[14:0],ds};
 shifts=shifts+1;
end
always @(posedge stcp) if (!dut.cpu_rst) begin
 if(blank!==1 || shifts!=16) $fatal(1,"Latch blank=%b shifts=%0d",blank,shifts);
 latch_register=shift_register;
 shifts=0;
 have_latch=1;
 latch_count=latch_count+1;
end
always @(negedge blank) begin
 #2;
 if(!dut.cpu_rst) begin
  if(!have_latch) $fatal(1,"Enabled before valid latch");
  if($test$plusargs("STATIC_ONE")) begin
   if(latch_register!==16'h01f9) $fatal(1,"static DIG1 expected 01F9 got %h",latch_register);
  end else if(latch_register!=={(8'b1 << digit),segment(digit)})
   $fatal(1,"DIG%0d got %h expected select=%h segment=%h",digit+1,
          latch_register,(8'b1<<digit),segment(digit));
  if(digit==0) begin
   if(enabled==0) first_frame=$time;
   else begin
    if($time-last_frame > 20000000) $fatal(1,"Display refresh below 50 Hz");
    $display("frame period %0t (25MHz CPU)",$time-last_frame);
   end
   last_frame=$time;
  end
  $display("DIG%0d select=%h segments=%h",digit+1,latch_register[15:8],latch_register[7:0]);
  digit=(digit+1)%6;
  enabled=enabled+1;
  have_latch=0;
 end
end
always @(posedge dut.cpu_rst) begin
 #5;
 if(blank!==1) $fatal(1,"reset failed to blank display");
 shifts=0; have_latch=0; digit=0;
end

task send_byte;
 input [7:0] value;
 integer j;
 begin
  @(negedge clk); uart_rx=0;
  repeat(8) @(negedge clk);
  for(j=0;j<8;j=j+1) begin uart_rx=value[j]; repeat(8) @(negedge clk); end
  uart_rx=1; repeat(8) @(negedge clk);
 end
endtask
task header;
 input [15:0] length;
 begin
  send_byte("M");send_byte("Y");send_byte("8");send_byte("0");
  send_byte("5");send_byte("1");send_byte("!");send_byte(8'h0a);
  send_byte(length[7:0]);send_byte(length[15:8]);
 end
endtask
integer i;
initial begin
 if(!$value$plusargs("LENGTH=%d",packet_length)) $fatal(1,"Missing LENGTH");
 $readmemh("seg_packet.hex",packet,0,packet_length+3);
 repeat(300) @(negedge clk); rst_n=1;
 repeat(100) @(negedge clk);
 if(blank!==1) $fatal(1,"default LED program should leave display blank");
 header(packet_length);
 wait(dut.u_loader.state==4);
 for(i=0;i<packet_length+4;i=i+1) send_byte(packet[i]);
 wait(!dut.cpu_rst);
 if($test$plusargs("STATIC_ONE")) begin
  wait(enabled==1);
  wait(dut.p1_out===8'hfd);
  repeat(1000) @(negedge clk);
  if(blank!==0 || shifts!=0 || latch_count!=1) $fatal(1,"static output not held");
  $display("PASS STATIC DIG1=1, OE=0, 16 shifts + latch completed, P1=FD");
  $finish;
 end
 wait(enabled>=12);
 $display("PASS downloaded 8051 scans DIG1..6 with correct active-low segments");
 @(negedge clk); rst_n=0;
 repeat(10) @(negedge clk); rst_n=1;
 wait(enabled>=18);
 $display("PASS reset blanks display and restarts scan at DIG1");
 // Re-enter the downloader in the middle of display operation.
 header(0);
 wait(dut.cpu_rst);
 repeat(100) @(negedge clk);
 if(blank!==1) $fatal(1,"download mode did not blank display");
 $display("ALL SEGMENT DOWNLOAD TESTS PASSED");
 $finish;
end
initial begin #50000000; $fatal(1,"display test timeout state=%0d",dut.u_loader.state); end
endmodule
