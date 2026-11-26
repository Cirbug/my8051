; Same image as download_8051.py --demo led. Standard 8051 instructions.
; Active-low LEDs: P1.0..P1.3 -> L7, M6, P3, N3.
        ORG 0000H
        MOV A,#0FEH
LOOP:   MOV P1,A
        MOV R5,#20
D1:     MOV R6,#250
D2:     MOV R7,#250
D3:     DJNZ R7,D3
        DJNZ R6,D2
        DJNZ R5,D1
        RL A
        CJNE A,#0EFH,LOOP
        MOV A,#0FEH
        SJMP LOOP
        END
