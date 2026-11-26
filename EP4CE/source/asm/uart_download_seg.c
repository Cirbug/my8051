/* Keil C51 equivalent of uart_download_seg.asm; EBF EP4CE10 Pro, CPU 25 MHz.
 * Build as a separate Small-model project and generate HEX for UART download.
 * The supplied --demo seg HEX is built from the assembly version.
 */
#include <REG51.H>
#include <intrins.h>

sbit SEG_SER   = P2^0;  /* R1  -> U24 DS */
sbit SEG_SHCP  = P2^1;  /* B1  -> both 595 shift clocks */
sbit SEG_STCP  = P2^2;  /* K9  -> both 595 latch clocks */
sbit SEG_BLANK = P2^3;  /* L11 -> both /OE; 1=blank, 0=display */

/* A B C D E F G DP = bit0..bit7. Common anode: 0 lights a segment. */
unsigned char code segments[6] = {0xC0,0xF9,0xA4,0xB0,0x99,0x92};

void shift_byte(unsigned char value)
{
    unsigned char bit_index;
    for (bit_index=0; bit_index<8; ++bit_index) {
        SEG_SER = (value & 0x80) != 0;
        _nop_();
        SEG_SHCP = 1;
        _nop_();
        SEG_SHCP = 0;
        value <<= 1;
    }
}

void main(void)
{
    unsigned char digit;
    volatile unsigned int delay;
    P2 = 0xF8;
    for (;;) {
        for (digit=0; digit<6; ++digit) {
            SEG_BLANK = 1;
            shift_byte((unsigned char)(1u << digit)); /* U25: digit first */
            shift_byte(segments[digit]);             /* U24: segment last */
            SEG_STCP = 1;
            _nop_();
            SEG_STCP = 0;
            SEG_BLANK = 0;
            for (delay=0; delay<250; ++delay) { _nop_(); }
            SEG_BLANK = 1;
        }
    }
}
