// 8051 test program ROM. Edit program_byte to change the program.
// Four consecutive bytes are returned per clock; the lowest address is [7:0].
module program_rom (
    input  wire        clk,
    input  wire        cpu_rst,
    input  wire [15:0] rom_addr,
    input  wire        rom_stb,
    input  wire        rom_cyc,
    output wire [31:0] rom_data,
    output wire        rom_ack
);

// Program byte table: address -> 8051 machine-code byte.
function [7:0] program_byte;
    input [15:0] addr;
    begin
        case (addr)
            // MOV P1, #00H
            16'h0000: program_byte = 8'h75;
            16'h0001: program_byte = 8'h90;
            16'h0002: program_byte = 8'h00;

            // SJMP $: jump to this instruction at address 0003H.
            16'h0003: program_byte = 8'h80;
            16'h0004: program_byte = 8'hFE;

            default: program_byte = 8'h00;
        endcase
    end
endfunction

reg [31:0] rom_data_r;
reg        rom_ack_r;

// Keep the original synchronous read and acknowledge timing.
always @(posedge clk or posedge cpu_rst) begin
    if (cpu_rst) begin
        rom_data_r <= 32'h00000000;
        rom_ack_r  <= 1'b0;
    end else begin
        rom_ack_r <= rom_stb && rom_cyc;

        if (rom_stb && rom_cyc) begin
            rom_data_r <= {
                program_byte(rom_addr + 16'd3),
                program_byte(rom_addr + 16'd2),
                program_byte(rom_addr + 16'd1),
                program_byte(rom_addr)
            };
        end
    end
end

assign rom_data = rom_data_r;
assign rom_ack  = rom_ack_r;

endmodule
