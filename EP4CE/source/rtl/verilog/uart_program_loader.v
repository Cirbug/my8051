// Packet: "MY8051!\n", uint16 LE length, wait 'R', bytes, uint32 LE CRC32.
// CRC32 is the standard reflected CRC used by Python zlib.crc32 (payload only).
// 'K' commits the image and starts the CPU after the reply finishes. 'E' fails.
module uart_program_loader #(
    parameter CLOCK_HZ = 50000000,
    parameter BAUD = 115200,
    parameter PROGRAM_BYTES = 16384,
    parameter TIMEOUT_CYCLES = CLOCK_HZ
) (
    input wire clk, input wire rst, input wire rx,
    output wire tx, output wire tx_busy,
    output reg cpu_hold, output reg image_valid,
    output reg [15:0] image_size,
    output reg wr_en, output reg [15:0] wr_addr, output reg [7:0] wr_data
);
wire [7:0] rx_data;
wire rx_valid, rx_error, tx_done;
reg [7:0] tx_data;
reg tx_start;
download_uart #(.CLOCK_HZ(CLOCK_HZ), .BAUD(BAUD)) u_uart (
    .clk(clk), .rst(rst), .rx(rx), .rx_data(rx_data),
    .rx_valid(rx_valid), .rx_error(rx_error),
    .tx_data(tx_data), .tx_start(tx_start), .tx(tx),
    .tx_busy(tx_busy), .tx_done(tx_done)
);
localparam SYNC=0, LEN_LO=1, LEN_HI=2, READY=3, DATA=4,
           CRC=5, REPLY=6;
reg [2:0] state;
reg [2:0] magic_pos;
reg [15:0] length, offset;
reg [31:0] crc_acc, crc_received;
reg [1:0] crc_pos;
reg [31:0] idle_cycles;
reg reply_success;

function [7:0] magic_byte;
    input [2:0] pos;
    begin
        case(pos)
            0: magic_byte=8'h4d; 1: magic_byte=8'h59;
            2: magic_byte=8'h38; 3: magic_byte=8'h30;
            4: magic_byte=8'h35; 5: magic_byte=8'h31;
            6: magic_byte=8'h21; 7: magic_byte=8'h0a;
        endcase
    end
endfunction
function [31:0] crc_byte;
    input [31:0] old_crc;
    input [7:0] data;
    reg [31:0] c;
    integer i;
    begin
        c=old_crc ^ {24'b0,data};
        for(i=0;i<8;i=i+1)
            if(c[0]) c=(c>>1)^32'hedb88320;
            else c=c>>1;
        crc_byte=c;
    end
endfunction

always @(posedge clk) begin
    if (rst) begin
        state <= SYNC;
        magic_pos <= 0;
        cpu_hold <= 0;
        image_valid <= 0;
        image_size <= 0;
        wr_en <= 0; wr_addr <= 0; wr_data <= 0;
        tx_data <= 0; tx_start <= 0;
        length <= 0; offset <= 0;
        crc_acc <= 32'hffffffff;
        crc_received <= 0; crc_pos <= 0;
        idle_cycles <= 0; reply_success <= 0;
    end else begin
        wr_en <= 0;
        tx_start <= 0;
        if (rx_valid || (state == SYNC && magic_pos == 0) ||
            state == REPLY || state == READY)
            idle_cycles <= 0;
        else idle_cycles <= idle_cycles + 1'b1;

        // Drop stale partial magic without disturbing a running application.
        if (state == SYNC) begin
            if (rx_valid) begin
                if (rx_data == magic_byte(magic_pos)) begin
                    if (magic_pos == 7) begin
                        state <= LEN_LO;
                        magic_pos <= 0;
                        cpu_hold <= 1;
                        image_valid <= 0;
                    end else magic_pos <= magic_pos + 1'b1;
                end else magic_pos <= (rx_data == 8'h4d) ? 1 : 0;
            end
            if (rx_error || idle_cycles >= TIMEOUT_CYCLES-1) magic_pos <= 0;
        end else if ((rx_error || idle_cycles >= TIMEOUT_CYCLES-1) &&
                     state != REPLY && state != READY) begin
            // RAM may be partially overwritten: never run a failed image.
            tx_data <= 8'h45;
            tx_start <= 1;
            reply_success <= 0;
            state <= REPLY;
        end else case (state)
            LEN_LO: if (rx_valid) begin
                length[7:0] <= rx_data;
                state <= LEN_HI;
            end
            LEN_HI: if (rx_valid) begin
                length[15:8] <= rx_data;
                offset <= 0;
                crc_acc <= 32'hffffffff;
                crc_received <= 0;
                crc_pos <= 0;
                if ({rx_data,length[7:0]} == 0 ||
                    {rx_data,length[7:0]} > PROGRAM_BYTES) begin
                    tx_data <= 8'h45;
                    reply_success <= 0;
                    state <= REPLY;
                end else begin
                    tx_data <= 8'h52;
                    state <= READY;
                end
                tx_start <= 1;
            end
            READY: if (tx_done) state <= DATA;
            DATA: if (rx_valid) begin
                wr_en <= 1;
                wr_addr <= offset;
                wr_data <= rx_data;
                crc_acc <= crc_byte(crc_acc,rx_data);
                offset <= offset + 1'b1;
                if (offset == length-1'b1) state <= CRC;
            end
            CRC: if (rx_valid) begin
                crc_received <= {rx_data,crc_received[31:8]};
                crc_pos <= crc_pos + 1'b1;
                if (crc_pos == 3) begin
                    if ({rx_data,crc_received[31:8]} == ~crc_acc) begin
                        image_size <= length;
                        image_valid <= 1;
                        reply_success <= 1;
                        tx_data <= 8'h4b;
                    end else begin
                        reply_success <= 0;
                        tx_data <= 8'h45;
                    end
                    tx_start <= 1;
                    state <= REPLY;
                end
            end
            REPLY: if (tx_done) begin
                if (reply_success) cpu_hold <= 0;
                state <= SYNC;
                magic_pos <= 0;
            end
            default: state <= SYNC;
        endcase
    end
end
endmodule
