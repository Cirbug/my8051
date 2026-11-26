// Four byte banks provide the CPU's unaligned four-byte instruction window.
// Reads are synchronous (one clock), matching program_rom's acknowledge timing.
module download_program_ram #(
    parameter ADDR_BITS = 14
) (
    input wire clk, input wire write_clk, input wire cpu_rst,
    input wire wr_en, input wire [15:0] wr_addr, input wire [7:0] wr_data,
    input wire [15:0] image_size,
    input wire [15:0] rom_addr, input wire rom_stb, input wire rom_cyc,
    output wire [31:0] rom_data, output reg rom_ack
);
localparam BANK_WORDS = 1 << (ADDR_BITS-2);
reg [7:0] bank0[0:BANK_WORDS-1];
reg [7:0] bank1[0:BANK_WORDS-1];
reg [7:0] bank2[0:BANK_WORDS-1];
reg [7:0] bank3[0:BANK_WORDS-1];
wire [16:0] a0={1'b0,rom_addr}, a1=a0+17'd1,
            a2=a0+17'd2, a3=a0+17'd3;
reg [7:0] q0,q1,q2,q3;
reg [1:0] lane;
reg [3:0] byte_valid;
reg [31:0] rotated;

// The CPU is held in reset during all writes, so no read/write collision
// can be acknowledged. These two clocks are related by a divide-by-two.
always @(posedge write_clk) begin
    if (wr_en && wr_addr < (1 << ADDR_BITS)) begin
        case(wr_addr[1:0])
            0: bank0[wr_addr[ADDR_BITS-1:2]] <= wr_data;
            1: bank1[wr_addr[ADDR_BITS-1:2]] <= wr_data;
            2: bank2[wr_addr[ADDR_BITS-1:2]] <= wr_data;
            3: bank3[wr_addr[ADDR_BITS-1:2]] <= wr_data;
        endcase
    end
end
always @(posedge clk) begin
    q0 <= bank0[a3[ADDR_BITS-1:2]];
    q1 <= bank1[a2[ADDR_BITS-1:2]];
    q2 <= bank2[a1[ADDR_BITS-1:2]];
    q3 <= bank3[a0[ADDR_BITS-1:2]];
    lane <= rom_addr[1:0];
    byte_valid <= {a3 < {1'b0,image_size}, a2 < {1'b0,image_size},
                   a1 < {1'b0,image_size}, a0 < {1'b0,image_size}};
end
always @(posedge clk or posedge cpu_rst) begin
    if(cpu_rst) rom_ack <= 0;
    else rom_ack <= rom_stb && rom_cyc;
end
always @* begin
    case(lane)
        0: rotated={q3,q2,q1,q0};
        1: rotated={q0,q3,q2,q1};
        2: rotated={q1,q0,q3,q2};
        3: rotated={q2,q1,q0,q3};
    endcase
end
assign rom_data = {byte_valid[3] ? rotated[31:24] : 8'h00,
                   byte_valid[2] ? rotated[23:16] : 8'h00,
                   byte_valid[1] ? rotated[15:8] : 8'h00,
                   byte_valid[0] ? rotated[7:0] : 8'h00};
endmodule
