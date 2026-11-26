`timescale 1ns/1ps
module tb_uart_download;
localparam BIT_TICKS=8;
reg clk=0, rst_n=0, uart_rx=1;
wire uart_tx;
wire [0:3] led;
always #5 clk=~clk;
fpga_top #(.CLOCK_HZ(800000), .DOWNLOAD_BAUD(100000),
           .DOWNLOAD_TIMEOUT(2000)) dut (
    .clk(clk), .rst_n(rst_n), .uart_rx(uart_rx), .uart_tx(uart_tx), .led(led)
);
reg [7:0] packet[0:16387];
reg [7:0] replies[0:31];
integer reply_count=0;
integer reply_read=0;
integer k,n;
reg [7:0] rx_byte;
reg [0:3] expected;

// Decode actual TX pin rather than relying on internal handshake signals.
initial forever begin
    @(negedge uart_tx);
    repeat(BIT_TICKS+BIT_TICKS/2) @(posedge clk);
    #1;
    for(k=0;k<8;k=k+1) begin
        rx_byte[k]=uart_tx;
        repeat(BIT_TICKS) @(posedge clk);
        #1;
    end
    if(uart_tx!==1'b1) $fatal(1,"Bad FPGA TX stop bit");
    replies[reply_count]=rx_byte;
    reply_count=reply_count+1;
end

task send_byte;
    input [7:0] b;
    integer j;
    begin
        @(negedge clk); uart_rx=0;
        repeat(BIT_TICKS) @(negedge clk);
        for(j=0;j<8;j=j+1) begin
            uart_rx=b[j]; repeat(BIT_TICKS) @(negedge clk);
        end
        uart_rx=1; repeat(BIT_TICKS) @(negedge clk);
    end
endtask
task expect_reply;
    input [7:0] b;
    begin
        wait(reply_count>reply_read);
        if(replies[reply_read]!==b)
            $fatal(1,"Reply %h expected %h",replies[reply_read],b);
        reply_read=reply_read+1;
        repeat(BIT_TICKS) @(negedge clk);
    end
endtask
task header;
    input [15:0] length;
    begin
        send_byte("M"); send_byte("Y"); send_byte("8"); send_byte("0");
        send_byte("5"); send_byte("1"); send_byte("!"); send_byte(8'h0a);
        send_byte(length[7:0]); send_byte(length[15:8]);
    end
endtask
task payload;
    input integer length;
    input bad_crc;
    integer j;
    begin
        for(j=0;j<length+4;j=j+1)
            send_byte(packet[j] ^ ((bad_crc && j==length) ? 8'h01 : 8'h00));
    end
endtask

initial begin
    repeat(300) @(negedge clk); rst_n=1;
    wait(dut.p1_out===8'hfe);
    $display("PASS default ROM executes on power-up");

    // Invalid zero and oversized lengths cannot write RAM or start an image.
    header(0); expect_reply("E");
    if(!dut.cpu_rst || dut.image_valid) $fatal(1,"zero length accepted");
    header(16385); expect_reply("E");
    if(!dut.cpu_rst || dut.image_valid) $fatal(1,"oversized image accepted");
    $display("PASS length rejection");

    $readmemh("demo_packet.hex",packet,0,27);
    header(24); expect_reply("R"); payload(24,1); expect_reply("E");
    if(!dut.cpu_rst || dut.image_valid) $fatal(1,"bad CRC released CPU");
    $display("PASS bad CRC stays in reset");

    // Recover after a failed transfer, then execute the real 8051 pipeline.
    header(24); expect_reply("R"); payload(24,0); expect_reply("K");
    wait(dut.p1_out===8'hfe);
    expected=4'b0111;
    for(n=0;n<9;n=n+1) begin
        #1;
        if(led!==expected) $fatal(1,"LED order %b expected %b",led,expected);
        @(dut.p1_out);
        expected={expected[3],expected[0:2]};
    end
    $display("PASS downloaded running light executes two wraps");
    @(negedge clk); rst_n=0;
    repeat(10) @(negedge clk); rst_n=1;
    wait(dut.p1_out===8'hfe);
    if(!dut.image_valid) $fatal(1,"button lost RAM image");
    $display("PASS reset preserves downloaded program");

    header(24); expect_reply("R"); send_byte(8'h74); send_byte(8'hfe);
    expect_reply("E");
    if(!dut.cpu_rst || dut.image_valid) $fatal(1,"timeout released CPU");
    $display("PASS truncated transfer times out safely");

    // Framing error must reject the current image.
    header(24); expect_reply("R");
    @(negedge clk); uart_rx=0;
    repeat(10*BIT_TICKS) @(negedge clk);
    uart_rx=1;
    expect_reply("E");
    if(!dut.cpu_rst || dut.image_valid) $fatal(1,"framing error released CPU");
    $display("PASS framing error rejection");

    // Maximum size plus a distinct program checks reload and the exact limit.
    $readmemh("max_packet.hex",packet);
    header(16384); expect_reply("R"); payload(16384,0); expect_reply("K");
    wait(dut.p1_out===8'hf5);
    if(dut.image_size!==16384) $fatal(1,"max size mismatch");
    $display("PASS 16 KiB reload executes new program");

    // A smaller replacement must not expose bytes from the previous image.
    $readmemh("short_packet.hex",packet,0,8);
    header(5); expect_reply("R"); payload(5,0); expect_reply("K");
    wait(dut.p1_out===8'hfa);
    if(dut.image_size!==5) $fatal(1,"short size mismatch");
    $display("PASS shorter replacement executes");
    $display("ALL UART DOWNLOAD TESTS PASSED");
    $finish;
end
initial begin #100000000; $fatal(1,"timeout state=%0d P1=%h",dut.u_loader.state,dut.p1_out); end
endmodule
