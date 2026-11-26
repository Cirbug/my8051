`timescale 1ns/1ps
module tb_download_uart;
reg clk=0,rst=1,rx=1,tx_start=0;
reg [7:0] tx_data=0;
wire [7:0] rx_data;
wire rx_valid,rx_error,tx,tx_busy,tx_done;
always #10 clk=~clk; // Actual 50 MHz input.
download_uart dut(.clk(clk),.rst(rst),.rx(rx),.rx_data(rx_data),
 .rx_valid(rx_valid),.rx_error(rx_error),.tx_data(tx_data),
 .tx_start(tx_start),.tx(tx),.tx_busy(tx_busy),.tx_done(tx_done));
integer received=0,errors=0;
reg [7:0] expected;
always @(posedge clk) begin
 if(rx_valid) begin
  if(rx_data!==expected) $fatal(1,"115200 RX %h expected %h",rx_data,expected);
  received=received+1;
 end
 if(rx_error) errors=errors+1;
end
task send;
 input [7:0] value;
 input integer bit_ns;
 input stop;
 integer j;
 begin
  expected=value;
  #137; rx=0; #(bit_ns);
  for(j=0;j<8;j=j+1) begin rx=value[j]; #(bit_ns); end
  rx=stop; #(bit_ns); rx=1; #(bit_ns);
 end
endtask
integer j;
reg [7:0] captured;
initial begin
 repeat(10) @(negedge clk); rst=0;
 send(8'h00,8681,1); send(8'hff,8681,1);
 send(8'ha5,8507,1); send(8'h5a,8854,1); // +/-2% baud mismatch.
 if(received!=4) $fatal(1,"RX missing bytes");
 rx=0; #1000; rx=1; #20000;
 if(received!=4 || errors!=0) $fatal(1,"short start glitch accepted");
 send(8'h35,8681,0);
 if(received!=4 || errors!=1) $fatal(1,"stop-bit error not reported");
 @(negedge clk); tx_data=8'h96; tx_start=1;
 @(negedge clk); tx_start=0;
 // Start already asserted; sample at the nominal host bit centres.
 #13020;
 for(j=0;j<8;j=j+1) begin captured[j]=tx; #8681; end
 if(captured!==8'h96 || tx!==1) $fatal(1,"115200 TX corrupt");
 wait(tx_done); #1;
 if(tx_busy) $fatal(1,"TX remains busy");
 $display("ALL 50MHz/115200 UART TESTS PASSED (+/-2%%, glitch, framing, TX)");
 $finish;
end
initial begin #2000000; $fatal(1,"UART test timeout"); end
endmodule
