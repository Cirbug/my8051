; Diagnosis only: hold DIG1 at "1" (two segments), no multiplexing.
; Writes full P2 bytes to avoid any reliance on port bit read-modify-write.
; P1=FE while starting; P1=FD only AFTER both bytes and latch are complete.
$NOMOD51
P1 DATA 090H
P2 DATA 0A0H
SP DATA 081H
        CSEG AT 0000H
        MOV SP,#05FH
        MOV P1,#0FEH
        MOV P2,#008H
        MOV R5,#001H
        LCALL SEND_BYTE
        MOV R5,#0F9H
        LCALL SEND_BYTE
        MOV P2,#00CH
        NOP
        MOV P2,#008H
        NOP
        MOV P2,#000H
        MOV P1,#0FDH
HOLD:   SJMP HOLD
SEND_BYTE:
        MOV R2,#8
NEXT:   MOV A,R5
        RL A
        MOV R5,A
        ANL A,#001H
        ORL A,#008H
        MOV P2,A
        NOP
        ORL A,#002H
        MOV P2,A
        NOP
        ANL A,#0FDH
        MOV P2,A
        DJNZ R2,NEXT
        RET
        END
