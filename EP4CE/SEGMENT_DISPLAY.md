# 8051 驱动板载六位数码管

适用：野火征途 Pro EP4CE10F17C8、U22 FJ3661BH 共阳数码管、
U24/U25 两片级联 74HC595。四条控制线按官方 16/17 章例程及 2020 版 Pro 原理图接入。
**2026-11-27 已上板确认本板锁存为 K9，使能为 L11**；2023 版原理图的 K1/P14
不适用于当前实物，此前全黑由这两个引脚不匹配造成。

| 8051 GPIO | 顶层端口 / 板上网络 | FPGA 引脚 | 作用 |
|---|---|---|---|
| P2.0 | ledsd_ds / LEDSD_DS | R1 | 串行数据，先发高位 |
| P2.1 | ledsd_shcp / LEDSD_SHCP | B1 | 移位时钟，上升沿采样 |
| P2.2 | ledsd_stcp / LEDSD_STCP | K9 | 锁存时钟，上升沿同时更新两片输出 |
| P2.3 | ledsd_bl / LEDSD_BL | L11 | 两片 /OE，1=消隐，0=显示 |

这些是 8051 的逻辑 P2 位到 FPGA 物理引脚的映射，不是把全部 P2 总线引出。
GPIO 复位为 FFH；顶层还会在 CPU 复位或暂停下载时强制拉高消隐。
没有下载数码管程序时，原有默认流水灯程序继续运行，数码管保持关闭。

## 先更新 FPGA，再串口下载 8051 程序

1. 用 Quartus Programmer / USB-Blaster 下载本次生成的
   `build/seg_fixed/8051_EP4CE_uart_seg.sof`（路径相对仓库根目录）。
   之前仅支持 LED/串口的 SOF 没有数码管引脚，必须更新一次。
2. 板载 J2、J3 各装好跳帽，USB 数据线连接 J1 Type-C。
3. 从仓库根目录执行以下命令，将 COM18 替换成实际端口：

```powershell
python EP4CE/tools/download_8051.py --list
python EP4CE/tools/download_8051.py --port COM18 --demo seg
```

该演示按 DIG1..DIG6 循环显示 0、1、2、3、4、5；实际左右顺序以上板观察为准。
可通过修改段码表或位选表改变排列。下载成功后无需 FPGA 自动扫描模块，
扫描、移位与锁存都由真实 8051 程序的软件指令完成。
按复位键重新启动同一个 RAM 程序；断电后要重新下载程序。
本次没有固化 FPGA 配置 Flash。

如果需要恢复流水灯：

```powershell
python EP4CE/tools/download_8051.py --port COM18 --demo led
```

## 怎样写自己的显示程序

- 可直接下载的例程：`source/asm/hex/uart_download_seg.hex`。
- 该 HEX 的源代码：`source/asm/uart_download_seg.asm`（Keil A51）。
- C51 参考实现：`source/asm/uart_download_seg.c`。可在独立 Keil 工程选择 Small
  模型、标准 8051 指令集，生成 HEX 后用 `--file` 下载。C 版通过编译，
  本次完整内核仿真验证的是汇编版生成的 HEX。

```c
sbit SEG_SER   = P2^0;
sbit SEG_SHCP  = P2^1;
sbit SEG_STCP  = P2^2;
sbit SEG_BLANK = P2^3;
```

更新一位的顺序为：

1. `SEG_BLANK=1`，禁止两片输出，避免换位时串亮。
2. 先移入 8 位位选，再移入 8 位段码，两个字节均 MSB 先发。
3. STCP 产生一次上升沿，同时锁存位选和段码。
4. `SEG_BLANK=0`，点亮本位，短暂延时后消隐，再切到下一位。

U24 的串行输出送入 U25，所以最先发送的位选字节最后进入 U25；
最后发送的段码字节停在 U24。每次锁存前必须恰好发送 16 个移位时钟。

段码 bit0..bit7 对应 A、B、C、D、E、F、G、DP，**0 点亮、1 熄灭**。
0..5 的段码为 C0、F9、A4、B0、99、92；位选 bit0..bit5 对应 DIG1..DIG6，
**1 选通、0 关闭**，依次使用 01、02、04、08、10、20。
不要同时选通多位显示不同内容。

`.DOC/7-动态数码管实验/main.c` 是普中另一种硬件：P0 并行段码、P2.2..P2.4
译码选择八位共阴数码管。它不能直接驱动本板的六位共阳 + 74HC595 电路，
需要用上述串行驱动替换其 `smg_display()`，并更新段码极性。

## 构建与验证

```powershell
# 默认使用 F:/Keil v5/C51/BIN；其他位置可传 --keil
python EP4CE/tools/build_seg_demo.py
python EP4CE/tools/download_8051.py --demo seg --check
python EP4CE/tools/test_uart_download.py --seg-only
```

验证使用真实 25 MHz 8051 内核，通过串口下载 HEX，模拟两片级联 74HC595，
检查每次 16 位移位、锁存前消隐、六位位选/段码、循环、复位重启和下载时消隐。
汇编版完整帧周期约 1.01344 ms（仿真）；显示物理亮度和左右顺序还需上板确认。

本次 Quartus 全流程编译和时序检查通过，未进行硬件编程或物理显示验证。
当前 SOF 和详细验证记录位于仓库根目录 `build/seg_download/`；
原 SOF 备份为其中的 `before_seg_download.sof`。

## 2026-11-27 更新：主工程实物显示通过

本板引脚为 R1/B1/K9/L11。新版 `数码管/main.c` 使用整字节写 P2，
编译得到 `数码管/template.hex`（140 字节，CRC32=3C6A6CBC），
已下载到实物并由用户确认显示 012345、LED0 常亮。
先前端口位操作版本虽通过 RTL 仿真，但在实物未能显示；该差异的内核原因尚未定位。
`--demo seg` 现读取这份 C51 HEX；上面旧汇编例程的构建流程仅作参考，
当前推荐使用 `python 数码管/build.py` 生成实物验证版本。
当前主工程 SOF 为 `build/seg_fixed/8051_EP4CE_uart_seg.sof`，本次未固化 Flash。
