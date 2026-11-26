; Keil A51: EBF EP4CE10 Pro six-digit common-anode display, 012345.
; CPU 25 MHz. U24 is the segment byte; U25 is the digit-select byte.
; Shift DIGIT FIRST, SEGMENT SECOND, both MSB first (16 clocks per latch).
; Segment mapping: bit0=A, bit1=B, ... bit6=G, bit7=DP (0=lit).
; Digit mapping: bit0=DIG1, ... bit5=DIG6 (1=selected).
; Physical left/right order follows the display's DIG1..DIG6 wiring.
$NOMOD51
P2      DATA 0A0H
SP      DATA 081H
SER     BIT  0A0H
SHCP    BIT  0A1H
STCP    BIT  0A2H
BLANK   BIT  0A3H

        CSEG AT 0000H
        LJMP START
        CSEG AT 0030H
START:  MOV SP,#05FH
        MOV P2,#0F8H       ; blank; DS, shift/latch clocks low
FRAME:  MOV R4,#0
SCAN:   SETB BLANK         ; disable both 595 outputs before shifting
        MOV DPTR,#SEGMENTS
        MOV A,R4
        MOVC A,@A+DPTR
        MOV R3,A
        MOV DPTR,#DIGITS
        MOV A,R4
        MOVC A,@A+DPTR
        LCALL SHIFT_BYTE   ; this byte travels through U24 into U25
        MOV A,R3
        LCALL SHIFT_BYTE   ; last byte stays in U24
        SETB STCP          ; latch both bytes together while blanked
        NOP
        CLR STCP
        CLR BLANK          ; enable selected digit
        MOV R6,#4
WAIT1:  MOV R7,#250
WAIT2:  DJNZ R7,WAIT2
        DJNZ R6,WAIT1
        SETB BLANK
        INC R4
        CJNE R4,#6,SCAN
        SJMP FRAME

SHIFT_BYTE:
        MOV R2,#8
SHIFT_BIT:
        RLC A              ; outgoing MSB -> carry
        MOV SER,C
        SETB SHCP          ; 595 samples DS on rising edge
        NOP
        CLR SHCP
        DJNZ R2,SHIFT_BIT
        RET

SEGMENTS: DB 0C0H,0F9H,0A4H,0B0H,099H,092H
DIGITS:   DB 001H,002H,004H,008H,010H,020H
        END
