// Independent 8N1 UART for the hardware program downloader.
module download_uart #(
    parameter CLOCK_HZ = 50000000,
    parameter BAUD = 115200
) (
    input wire clk, input wire rst, input wire rx,
    output reg [7:0] rx_data, output reg rx_valid, output reg rx_error,
    input wire [7:0] tx_data, input wire tx_start,
    output wire tx, output reg tx_busy, output reg tx_done
);
localparam integer BIT_TICKS = (CLOCK_HZ + BAUD/2) / BAUD;
reg [1:0] rx_sync;
reg [1:0] rx_state;
reg [31:0] rx_ticks;
reg [2:0] rx_bit;
reg [7:0] rx_shift;
reg [31:0] tx_ticks;
reg [3:0] tx_bit;
reg [9:0] tx_shift;
assign tx = tx_busy ? tx_shift[0] : 1'b1;

always @(posedge clk) begin
    if (rst) begin
        rx_sync <= 2'b11;
        rx_state <= 0;
        rx_ticks <= 0;
        rx_bit <= 0;
        rx_shift <= 0;
        rx_data <= 0;
        rx_valid <= 0;
        rx_error <= 0;
    end else begin
        rx_sync <= {rx_sync[0], rx};
        rx_valid <= 0;
        rx_error <= 0;
        case (rx_state)
            0: if (!rx_sync[1]) begin
                rx_ticks <= BIT_TICKS/2 - 1;
                rx_state <= 1;
            end
            1: if (rx_ticks != 0) rx_ticks <= rx_ticks - 1;
               else if (!rx_sync[1]) begin
                   rx_ticks <= BIT_TICKS - 1;
                   rx_bit <= 0;
                   rx_state <= 2;
               end else rx_state <= 0; // Reject a short start glitch.
            2: if (rx_ticks != 0) rx_ticks <= rx_ticks - 1;
               else begin
                   rx_shift[rx_bit] <= rx_sync[1];
                   rx_ticks <= BIT_TICKS - 1;
                   if (rx_bit == 7) rx_state <= 3;
                   else rx_bit <= rx_bit + 1'b1;
               end
            3: if (rx_ticks != 0) rx_ticks <= rx_ticks - 1;
               else begin
                   rx_data <= rx_shift;
                   rx_valid <= rx_sync[1];
                   rx_error <= !rx_sync[1];
                   rx_state <= 0;
               end
        endcase
    end
end

always @(posedge clk) begin
    if (rst) begin
        tx_busy <= 0;
        tx_done <= 0;
        tx_ticks <= 0;
        tx_bit <= 0;
        tx_shift <= 10'h3ff;
    end else begin
        tx_done <= 0;
        if (!tx_busy) begin
            if (tx_start) begin
                tx_shift <= {1'b1, tx_data, 1'b0};
                tx_ticks <= BIT_TICKS - 1;
                tx_bit <= 0;
                tx_busy <= 1;
            end
        end else if (tx_ticks != 0) tx_ticks <= tx_ticks - 1;
        else if (tx_bit == 9) begin
            tx_busy <= 0;
            tx_done <= 1;
        end else begin
            tx_shift <= {1'b1, tx_shift[9:1]};
            tx_ticks <= BIT_TICKS - 1;
            tx_bit <= tx_bit + 1'b1;
        end
    end
end
endmodule
