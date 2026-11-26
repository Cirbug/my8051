# FPGA 内部 8051 数码管程序

本工程已从 LED 流水灯改为野火征途 Pro 的六位共阳数码管驱动，按 DIG1..DIG6
显示 012345。LED0 保持常亮，作为当前程序已运行的指示。

| 逻辑端口 | FPGA 引脚 | 数码管网络 |
|---|---|---|
| P2.0 | R1 | LEDSD_DS 串行数据 |
| P2.1 | B1 | LEDSD_SHCP 移位时钟 |
| P2.2 | K9 | LEDSD_STCP 锁存时钟 |
| P2.3 | L11 | LEDSD_BL 消隐，1=关、0=开 |

每位更新时先消隐，依次发送位选字节、段码字节，再锁存并使能显示。
U24 对应段码，U25 对应位选；两个字节均高位先发。
共阳段码 0 点亮；位选 1 选通。不是普中 P0 并行段码 + 译码器接法。

## 编译

用 Keil 打开本目录 `template.uvproj`，执行 Rebuild，生成 `template.hex`。
工程使用 Small 模型，代码地址限制为 0000H–3FFFH，CPU 时钟设置为 25 MHz。
也可从仓库根目录执行：

```powershell
python 数码管/build.py
# 如果 Keil 安装在其他位置：
python 数码管/build.py --keil "F:/Keil v5/C51"
```

`main.c` 使用 GBK 编码，兼容此电脑的 Keil C51 中文注释显示。

## 下载

FPGA 必须先通过 JTAG 下载支持这四个数码管引脚的新配置：
仓库根目录 `build/seg_fixed/8051_EP4CE_uart_seg.sof`。
仅支持串口下载、未接数码管引脚的旧 SOF 无法驱动显示。

J2、J3 各自装好跳帽，Type-C 数据线连接 J1，在仓库根目录执行：

```powershell
python EP4CE/tools/download_8051.py --list
python EP4CE/tools/download_8051.py --port COM18 --file "数码管/template.hex"
```

COM18 换成当前实际串口，不使用 STC/PZ-ISP 的 MCU 下载协议。
成功后应看到 LED0 常亮、六位数码管循环扫描显示。若 LED 仍在流水，说明这份程序
尚未运行；若 LED0 常亮但数码管不亮，需继续核对新 SOF 是否已配置和物理输出波形。

本程序只使用内部数据 RAM 和程序区，不使用 MOVX / xdata。
程序存于 FPGA 片内 RAM，断电后丢失；复位键会重新执行已下载程序。
原 main.c、Keil 工程及 HEX 备份保存在仓库根目录 `build/seg_keil_before/`。

## 离线验证

```powershell
python EP4CE/tools/test_uart_download.py --seg-only --seg-file "数码管/template.hex"
```

将本目录 C 程序实际编译得到的 HEX，通过串口下载到仿真中的真实 8051，
检查两片级联 74HC595 的位选、段码、消隐、复位及重新进入下载状态。
离线通过不代表实物显示已经验证。

2026-11-27：官方驱动 + K9/L11 引脚的独立 FPGA 测试已在实物显示“1”。
当前板卡不能使用 2023 原理图中 K1/P14 的数码管约束。

## 2026-11-27 实物验证通过

已通过 USB-Blaster 下载 K9/L11 引脚版本的 FPGA 配置，并通过 COM18 下载
本目录新的 140 字节 HEX（CRC32=3C6A6CBC），用户确认六位正常显示 012345。
C 驱动使用整字节写 P2，发送阶段依次输出数据、移位高、移位低，
锁存阶段输出 0CH → 08H → 00H。此前使用端口位指令的版本实物全黑，
整字节版本显示正常；端口位指令在内核上的具体故障原因尚未单独定位。
下载工具的 `--demo seg` 也已改为读取本目录这份实物验证过的 HEX。
本次只配置 FPGA RAM 和下载 8051 程序 RAM，没有固化 Flash。
