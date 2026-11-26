# EBF EP4CE10 Pro: schematic page 5, Y7 -> R159 -> E1 (50 MHz).
create_clock -name clk -period 20.000 [get_ports clk]
create_generated_clock -name cpu_clk -source [get_ports clk] -divide_by 2 [get_registers cpu_clk]
derive_clock_uncertainty
# Button and UART are asynchronous to clk. RX has a two-register synchronizer.
set_false_path -from [get_ports {rst_n uart_rx}]
# LEDs and serial TX have no external synchronous capture clock.
set_false_path -to [get_ports {uart_tx led[*] ledsd_ds ledsd_shcp ledsd_stcp ledsd_bl}]
