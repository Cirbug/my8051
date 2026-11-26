# 8051 串口程序下载

板卡：野火征途 Pro EP4CE10F17C8；输入时钟 E1 / 50 MHz。
串口下载器运行在 50 MHz；8051 与取指端口运行在二分频后的 **25 MHz**，
并在 SDC 中约束实际生成时钟，以满足内核 RAM 到 SFR 的时序。
板载 J1 Type-C → U8 CH340C → UART1：N6 为 FPGA RX，N5 为 FPGA TX。
J2、J3 **各自的 1、2 脚都要装跳帽**，使用支持数据传输的 USB 线。
此接口下载的是 8051 机器码，不是 FPGA 的 SOF 配置，也不兼容 STC 下载协议。

## 首次使用

1. Quartus 打开 `source/quartus_prj/8051_EP4CE.qpf`，完整编译。
2. 用 USB-Blaster / JTAG 下载新生成的 `output_files/8051_EP4CE.sof`。
   板载 CH340C 无法替代这次 FPGA 配置；JTAG 链路需先正常。
3. 开发板保持供电，用 USB 数据线连接 J1，安装 CH340 驱动。
4. 在仓库根目录的终端运行（把 COM6 换成实际串口）：

```powershell
python -m pip install -r EP4CE/tools/requirements.txt
python EP4CE/tools/download_8051.py --list
python EP4CE/tools/download_8051.py --port COM6 --demo led
```

接入板载六位数码管后，还可执行 `--demo seg` 下载显示 012345 的程序。
需要先更新包含数码管四个控制引脚的新 SOF；引脚映射和使用说明见
`SEGMENT_DISPLAY.md`。当前完整功能文件为仓库根目录的
`build/seg_fixed/8051_EP4CE_uart_seg.sof`。

看到 `Download verified by FPGA CRC32` 后，LED0 → LED1 → LED2 → LED3 循环。
没有下载时，FPGA 内原有 ROM 仍默认运行流水灯。
按板上复位键会重新运行最后下载的程序；程序 RAM 不会被此按键清除。
RAM 程序断电丢失。若 FPGA 配置尚未固化到配置 Flash，断电后也要重新下载 SOF。

## 下载自己的 C / 汇编程序

```powershell
python EP4CE/tools/download_8051.py --file your_program.hex --check
python EP4CE/tools/download_8051.py --port COM6 --file your_program.hex
# 也支持 SDCC .ihx 或从地址 0 开始的原始 .bin
```

- 程序地址范围为 **0000H–3FFFH（16 KiB）**，复位入口为 **0000H**。
- Keil 选择普通 8051 指令集、Small 内存模型、生成 Intel HEX，限制代码区到 0x4000 字节。
- 当前未接外部数据 RAM，避免使用 MOVX / xdata，也不要启用依赖外部 RAM 的启动代码。
- HEX 的地址空洞填 00H（NOP），超出本次镜像长度的取指返回 00H；不会执行旧镜像残留。
- P1.0..P1.3 对应 LED0..LED3，低电平点亮。
- 应用可通过内核 SBUF / SCON 使用同一组 UART1 引脚，但需自行按此内核的计时器实现
  配置波特率（本工程 CPU 时钟为 25 MHz）。不能直接套用 12T、11.0592 MHz 单片机的定时初值。
- 下载工具固定 **115200、8N1、无流控**；这个波特率独立于 8051 的定时器设置。
- 关闭占用该 COM 口的串口助手。重新下载无需按复位键。

## 下载和失败恢复

硬件下载器一直监视 RX。当收到保留序列 `MY8051!\n` 后暂停 CPU，接收程序长度。
合法长度回复 `R`，随后接收 payload 和 CRC32；通过后回复 `K`，回复发送完再释放 CPU。
错误时回复 `E`，CPU 保持复位，避免运行写了一半的程序。直接重新执行下载命令即可恢复。
进入下载后，接收间隔超过约 1 秒或出现串口帧错误同样会失败。
应用自己的输入协议应避开该保留序列。下载期间不要同时发送终端数据。
按复位键不会退出失败状态，需要完整重传成功或重新配置 FPGA。

协议（整数均为小端）：

1. PC → FPGA：8 字节 `MY8051!\n` + uint16 镜像长度（1..16384）。
2. FPGA → PC：`R`（准备好）或 `E`（拒绝）。
3. PC → FPGA：镜像内容 + uint32 CRC32，算法同 Python `zlib.crc32(payload)`。
4. FPGA → PC：`K`（已校验）或 `E`（失败）。

接收错误和 CRC 错误会阻止执行，但这不是保留旧镜像的双缓冲方案。
长度检查通过也不会写 FPGA 配置 Flash；初版只写片内 RAM。

## 离线验证

```powershell
python EP4CE/tools/test_uart_download.py
python -m unittest discover -s EP4CE/tools -p test_download_8051.py
```

HDL 仿真用加快的串口时序与缩短的超时验证下载、CRC 拒绝、中断重传、
未对齐取指、实际 8051 执行与按键复位。真实 50 MHz / 115200 链路还需上板验证。

## 本次离线验证结果（2026-11-25）

- 三组 HDL 仿真通过：真实 50 MHz/115200 的 UART（含 ±2% 速率偏差），
  程序 RAM 边界，以及含真实 8051 的完整下载/恢复流程。
- Python HEX 和下载握手测试通过；完整 Quartus 编译成功，0 个错误、182 个警告，
  无 Critical Warning。最差 setup slack 为 +7.863 ns，最差 hold slack 为 +0.144 ns，
  报告的 setup/hold/recovery/removal/pulse-width 余量均非负。
- 无未约束时钟；剩余无 I/O 延时约束的端口为工具保留的 JTAG TDI/TMS/TDO。
  UART 和按键按异步接口处理，LED/TX 按无外部同步捕获时钟的输出处理。
- 使用 4,891 / 10,320 个逻辑单元（47%）、167,168 / 423,936 存储位（39%）。
- 下载文件副本：仓库根目录 `build/uart_download/8051_EP4CE_uart_download.sof`。
  编译日志与校验记录也在该目录，旧 SOF 备份为 `before_uart_download.sof`。
- 本次 JTAG 探测返回 `No JTAG hardware available`，未进行 FPGA 下载、配置 Flash
  固化或真实串口下载，不能将上述离线结果当作上板成功。
