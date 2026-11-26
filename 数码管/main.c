/*
 * 野火征途 Pro EP4CE10 FPGA 内部 8051：六位共阳数码管显示 012345。
 * CPU 时钟 25 MHz，程序通过自定义串口下载器写入程序 RAM。
 * 需要先下载包含数码管接口的 FPGA SOF。
 * P2.0 -> R1  LEDSD_DS：串行数据
 * P2.1 -> B1  LEDSD_SHCP：移位时钟
 * P2.2 -> K9  LEDSD_STCP：锁存时钟
 * P2.3 -> L11 LEDSD_BL：1 消隐，0 显示
 * U24 段选，U25 位选；先发位选字节，再发段码字节，均高位在前。
 * LED0 常亮表示已经进入本程序；不再运行 LED 流水灯。
 */
#include <REG51.H>
#include <intrins.h>

typedef unsigned char u8;
typedef unsigned int u16;

sbit SEG_SER   = P2^0;
sbit SEG_SHCP  = P2^1;
sbit SEG_STCP  = P2^2;
sbit SEG_BLANK = P2^3;

/* bit0..bit7 对应 A,B,C,D,E,F,G,DP；共阳：0 点亮，1 熄灭。 */
u8 code segment_code[6] = {0xC0,0xF9,0xA4,0xB0,0x99,0x92};
/* DIG1..DIG6 各自高电平选通。 */
u8 code digit_select[6] = {0x01,0x02,0x04,0x08,0x10,0x20};

void hc595_send_byte(u8 value)
{
    u8 bit_index;
    u8 pins;
    for (bit_index=0; bit_index<8; ++bit_index) {
        /* 整字节写 P2，不使用 MOV bit,C / SETB / CLR 端口位指令。 */
        pins = 0x08 | ((value & 0x80) ? 0x01 : 0x00);
        P2 = pins;
        _nop_();
        P2 = pins | 0x02;
        _nop_();
        P2 = pins;
        value <<= 1;
    }
}

void display_digit(u8 select, u8 segments)
{
    P2 = 0x08;              /* 移位和切位时消隐，避免串亮 */
    hc595_send_byte(select); /* 先发的字节经过 U24 进入 U25 */
    hc595_send_byte(segments); /* 后发字节留在 U24 */
    P2 = 0x0C;              /* 两片同时锁存，消隐保持为 1 */
    _nop_();
    P2 = 0x08;
    P2 = 0x00;              /* 使能显示，三个串行控制信号为低 */
}

void main(void)
{
    u8 digit;
    volatile u16 delay;
    P2 = 0xF8;              /* 初始消隐，三个控制信号为低 */
    P1 = 0xFE;              /* LED0 常亮，指示本程序正在运行 */
    for (;;) {
        for (digit=0; digit<6; ++digit) {
            display_digit(digit_select[digit], segment_code[digit]);
            /* 软件延时随内核和编译优化变化，非标准 12T 单片机延时。 */
            for (delay=0; delay<250; ++delay) { _nop_(); }
            P2 = 0x08;
        }
    }
}
