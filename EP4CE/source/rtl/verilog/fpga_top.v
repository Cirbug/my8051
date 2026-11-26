module fpga_top #(
    parameter CLOCK_HZ = 50000000,
    parameter DOWNLOAD_BAUD = 115200,
    parameter DOWNLOAD_TIMEOUT = CLOCK_HZ
)(
	input wire clk,
	input wire rst_n,
	input wire uart_rx,
	output wire uart_tx,
	output wire [0:3] led,
    output wire ledsd_ds,
    output wire ledsd_shcp,
    output wire ledsd_stcp,
    output wire ledsd_bl

);

//1.复位
// FPGA configuration initializes this counter. The reset button resets only
// the CPU, so a successfully downloaded RAM image survives button presses.
reg [7:0] power_count = 0;
wire power_rst = !(&power_count);
always @(posedge clk)
    if (power_rst) power_count <= power_count + 1'b1;
// Keep UART at the board's 50 MHz. The existing CPU datapath uses 25 MHz
// to meet its RAM-to-SFR setup timing; this is a real generated clock.
reg cpu_clk = 0;
always @(posedge clk) cpu_clk <= ~cpu_clk;
wire loader_hold;
wire cpu_reset_request = !rst_n | power_rst | loader_hold;
reg [1:0] rst_sync = 2'b11;
 always@(posedge cpu_clk or posedge cpu_reset_request)begin
	if (cpu_reset_request)
		rst_sync <= 2'b11;
	else
		rst_sync <= {rst_sync[0],1'b0};
	end
	wire cpu_rst;
	assign cpu_rst = rst_sync[1];
	
	
//2 ROM
wire [15:0] rom_addr;
wire [31:0]	rom_data;
wire rom_ack;
wire rom_stb;
wire rom_cyc;
//无rom
//assign rom_data = 32'h00000000;
//assign rom_ack = 1'b0;

//3gpio 
  wire [7:0] p1_out;
  wire [7:0] p2_out;
  wire cpu_txd;

  // Keep led[0] connected to P1.0 with the ascending LED bus.
  assign led = {p1_out[0], p1_out[1], p1_out[2], p1_out[3]};
  // EBF Pro: U24 (segments) -> U25 (digit commons), both 74HC595.
  // P2.3 is active-high blank / active-low output enable.
  assign ledsd_ds   = p2_out[0];
  assign ledsd_shcp = p2_out[1];
  assign ledsd_stcp = p2_out[2];
  assign ledsd_bl   = cpu_rst | p2_out[3];
  //assign led = cpu_rst;
  //assign led = 1'b0;
// 4.实例化 8051 内核
// 适用于当前 UART、T0/T1/T2、P0~P3 开启的配置
    oc8051_top u_cpu (
        .wb_clk_i (cpu_clk),
        .wb_rst_i (cpu_rst),

        // 程序存储器接口
        .wbi_adr_o (rom_addr),
        .wbi_dat_i (rom_data),
        .wbi_ack_i (rom_ack),
        .wbi_stb_o (rom_stb),
        .wbi_cyc_o (rom_cyc),
        .wbi_err_i (1'b0),

        // 选择外部程序存储器接口
        // “外部”指内核模块之外，ROM 仍可在 FPGA 内
        .ea_in    (1'b0),

        // 外部数据存储器：当前不使用
        // 测试程序暂时不要使用 MOVX
        .wbd_dat_i (8'h00),
        .wbd_ack_i (1'b0),
        .wbd_err_i (1'b0),
        .wbd_dat_o (),
        .wbd_adr_o (),
        .wbd_we_o  (),
        .wbd_stb_o (),
        .wbd_cyc_o (),

        // 外部中断：高电平表示未触发
        .int0_i (1'b1),
        .int1_i (1'b1),

        // GPIO：未接外部输入的端口先固定为高
        .p0_i (8'hFF),
        .p1_i (p1_out),
        .p2_i (p2_out),
        .p3_i ({7'h7F, uart_rx}),

        .p0_o (),
        .p1_o (p1_out),
        .p2_o (p2_out),
        .p3_o (),

        // The application UART shares the pins after the hardware loader exits.
        .rxd_i (uart_rx),
        .txd_o (cpu_txd),

        // 外部计数输入暂不使用
        .t0_i   (1'b1),
        .t1_i   (1'b1),
        .t2_i   (1'b1),
        .t2ex_i (1'b1)
    );
	 
	 
	 
	 //
	 // 独立的测试程序 ROM
// ROM 已移到 program_rom.v；保留同名连线便于现有探针引用。
wire [31:0] rom_data_r;
wire        rom_ack_r;
wire loader_tx, loader_tx_busy, image_valid;
wire [15:0] image_size, program_wr_addr;
wire [7:0] program_wr_data;
wire program_wr_en;
wire [31:0] ram_data;
wire ram_ack;

uart_program_loader #(
    .CLOCK_HZ(CLOCK_HZ), .BAUD(DOWNLOAD_BAUD),
    .PROGRAM_BYTES(16384), .TIMEOUT_CYCLES(DOWNLOAD_TIMEOUT)
) u_loader (
    .clk(clk), .rst(power_rst), .rx(uart_rx), .tx(loader_tx),
    .tx_busy(loader_tx_busy), .cpu_hold(loader_hold),
    .image_valid(image_valid), .image_size(image_size),
    .wr_en(program_wr_en), .wr_addr(program_wr_addr), .wr_data(program_wr_data)
);

download_program_ram u_program_ram (
    .clk(cpu_clk), .write_clk(clk), .cpu_rst(cpu_rst),
    .wr_en(program_wr_en), .wr_addr(program_wr_addr), .wr_data(program_wr_data),
    .image_size(image_size), .rom_addr(rom_addr),
    .rom_stb(rom_stb), .rom_cyc(rom_cyc),
    .rom_data(ram_data), .rom_ack(ram_ack)
);

assign uart_tx = (loader_hold || loader_tx_busy) ? loader_tx : cpu_txd;

program_rom u_program_rom (
    .clk      (cpu_clk),
    .cpu_rst  (cpu_rst),
    .rom_addr (rom_addr),
    .rom_stb  (rom_stb),
    .rom_cyc  (rom_cyc),
    .rom_data (rom_data_r),
    .rom_ack  (rom_ack_r)
);

assign rom_data = image_valid ? ram_data : rom_data_r;
assign rom_ack  = image_valid ? ram_ack : rom_ack_r;

endmodule

	
	
	
	
	
	
	
	
	
	
	
	
	
	
	
