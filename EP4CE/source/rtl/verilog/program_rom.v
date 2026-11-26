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
            // Active-low LEDs: P1 = FE, FD, FB, F7, then repeat.
            // 0000: MOV A,#0FEH
            16'h0000: program_byte = 8'h74;
            16'h0001: program_byte = 8'hFE;
            // 0002: MOV P1,A
            16'h0002: program_byte = 8'hF5;
            16'h0003: program_byte = 8'h90;
            // Three nested delay loops; duration depends on CPU clock/CPI.
            // 0004: MOV R5,#20
            16'h0004: program_byte = 8'h7D;
            16'h0005: program_byte = 8'd20;
            // 0006: MOV R6,#250
            16'h0006: program_byte = 8'h7E;
            16'h0007: program_byte = 8'd250;
            // 0008: MOV R7,#250
            16'h0008: program_byte = 8'h7F;
            16'h0009: program_byte = 8'd250;
            // 000A: DJNZ R7,000A
            16'h000A: program_byte = 8'hDF;
            16'h000B: program_byte = 8'hFE;
            // 000C: DJNZ R6,0008
            16'h000C: program_byte = 8'hDE;
            16'h000D: program_byte = 8'hFA;
            // 000E: DJNZ R5,0006
            16'h000E: program_byte = 8'hDD;
            16'h000F: program_byte = 8'hF6;
            // 0010: RL A
            16'h0010: program_byte = 8'h23;
            // 0011: CJNE A,#0EFH,0002
            16'h0011: program_byte = 8'hB4;
            16'h0012: program_byte = 8'hEF;
            16'h0013: program_byte = 8'hEE;
            // 0014: MOV A,#0FEH; SJMP 0002
            16'h0014: program_byte = 8'h74;
            16'h0015: program_byte = 8'hFE;
            16'h0016: program_byte = 8'h80;
            16'h0017: program_byte = 8'hEA;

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
