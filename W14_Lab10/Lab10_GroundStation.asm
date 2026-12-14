; =============================================================================
;  CISP 310 - Lab 10: FLC-1 GROUND STATION (Final Integration)  (STUDENT STARTER)
;  File: Lab10_GroundStation.asm      Rover Telemetry Project, Part 10 of 10
;
;  MISSION: 69 raw bytes come in from the radio. A mission report goes out.
;
;  This file is two things:
;    1. A COMPONENT LIBRARY: one working procedure for each lab you have
;       done, labeled with the lab it came from. All of it is given.
;    2. The GROUND STATION (main). It finds sync, runs a loop over the eight
;       packet slots, and prints a summary. The loop's frame is given.
;
;  YOUR JOB: write the BODY of the scan loop, the part that decides what
;  happens to one packet. That is integration: calling the right parts, in
;  the right order, with values kept where the calls cannot destroy them.
;
;  Author:            Shea Fuller
;  Date:              12/10/26
;
;  ---------------------------------------------------------------------------
;  NOTES 1 - THE PACKET (8 bytes, the same layout since Lab 2)
;  ---------------------------------------------------------------------------
;      byte:     0      1     2       3    4       5    6       7
;               SYNC    ID   FLAGS   TEMP lo hi   BATT lo hi   CHECKSUM
;      slot 0:   A5     01    13      F2   FF      5E   0F      E9
;
;      SYNC      always A5h. Anything else is not the start of a packet.
;      ID        packet number, 1 to 8.
;      FLAGS     bit 2 (04h) = LOW BATTERY.
;      TEMP      SIGNED 16-bit, in tenths of a degree C. Lowest address holds
;                the lowest byte: F2 FF is FFF2h = -14 = -1.4 C.
;      BATT      UNSIGNED 16-bit, in millivolts: 5E 0F is 0F5Eh = 3934 mV.
;      CHECKSUM  chosen so that all 8 bytes add up to 00 (keeping only the
;                low byte of the sum).
;
;  ---------------------------------------------------------------------------
;  NOTES 2 - THE PIPELINE, AND WHERE EACH STAGE LIVES IN THIS FILE
;  ---------------------------------------------------------------------------
;      raw stream --> SYNC --> VALIDATE --> EXTRACT --> STATS   --> SUMMARY
;                                                   --> ALERTS  -->
;                                                   --> REPORT (one line each)
;
;      Stage       Done by (in this file)               Built in
;      ----------  -----------------------------------  -------------------
;      SYNC        FindFirstSync          (given)       Lab 8
;      VALIDATE    Pkt_IsValid            (given)       Lab 6
;      EXTRACT     Pkt_GetTemp, Pkt_GetBatt (given)     Labs 2 and 6
;      STATS       min / max / sum        YOUR LOOP     Lab 4
;      ALERTS      1 SHL CL, then OR      YOUR LOOP     Lab 7
;      REPORT      BuildReport + IntToDec (given)       Lab 8 (on Labs 3, 5)
;      SUMMARY     bit count + FPU mean   (given)       Labs 7 and 9
;
;  ---------------------------------------------------------------------------
;  NOTES 3 - THE CONTRACTS: what each library procedure needs and returns
;  ---------------------------------------------------------------------------
;  You do not need to read inside a procedure to use it. You need its
;  contract: what to pass in, what comes back, and what it may destroy.
;
;      Call                              Returns in EAX
;      --------------------------------  -----------------------------------
;      INVOKE Pkt_IsValid, esi           1 = good packet, 0 = reject it
;      INVOKE Pkt_GetTemp, esi           temperature, SIGNED, in tenths
;      INVOKE BuildReport, esi, ADDR reportBuf
;                                        length of the text it wrote into
;                                        reportBuf (you will not need it)
;      INVOKE printf, ADDR fmt, ...      (nothing you need)
;
;  THE RULE FOR EVERY CALL (Lab 5): after ANY INVOKE, assume EAX, ECX and
;  EDX hold garbage, except that EAX holds the return value. EBX, ESI, EDI
;  and EBP always come back unchanged.
;
;  ---------------------------------------------------------------------------
;  NOTES 4 - THE REGISTER PLAN FOR THE LOOP (given - do not change it)
;  ---------------------------------------------------------------------------
;      ESI = address of the current slot's 8 bytes    (survives every call)
;      EBX = slot number, 0 to 7                      (survives every call)
;      EAX, ECX, EDX = scratch: use them freely, but expect every INVOKE to
;                      destroy them
;
;  That is WHY the loop counter lives in EBX and not in ECX: your loop body
;  makes several calls, and ECX would not survive them.
;  NEVER write to ESI or EBX inside the body. The given code below the body
;  moves them to the next slot.
;
;  ---------------------------------------------------------------------------
;  NOTES 5 - THE SCAN LOOP BODY, IN PSEUDOCODE (this is what you write)
;  ---------------------------------------------------------------------------
;      ; ---- TODO 1: validate (Lab 6) ----------------------------------
;      valid = Pkt_IsValid(this slot)
;      if valid is 0:
;          rejectCount = rejectCount + 1
;          print "-- stream slot <EBX> REJECTED --"
;          go to scan_next                     ; skip the rest of the body
;      scan_ok:
;      validCount = validCount + 1
;
;      ; ---- TODO 2: extract and total (Labs 2, 6) ----------------------
;      temp = Pkt_GetTemp(this slot)
;      sumTemp = sumTemp + temp
;
;      ; ---- TODO 3: min / max (Lab 4) - temp is SIGNED -----------------
;      if temp < minTemp:  minTemp = temp
;      if temp > maxTemp:  maxTemp = temp
;
;      ; ---- TODO 4: low-battery alert (Lab 7) --------------------------
;      if the LOW-BATT bit is set in this slot's FLAGS byte:
;          alertMask = alertMask OR (1 SHL slot number)
;
;      ; ---- TODO 5: the report line (Lab 8) ----------------------------
;      BuildReport(this slot, reportBuf)
;      print reportBuf
;      reportCount = reportCount + 1
;
;  Every pseudocode line becomes one to four instructions. Each TODO gap in
;  main repeats its part of the pseudocode and lists the instructions and
;  labels you will need.
;
;  ---------------------------------------------------------------------------
;  NOTES 6 - HOW TO WORK: ONE TODO, THEN BUILD AND RUN
;  ---------------------------------------------------------------------------
;  Do TODO 1, 2, 3, 4, 5 in order. Build and run after each one. One or two
;  more of the 9 checks turn to PASS each time, and the handout shows the screen you
;  should see after every step.
;
;  WHY ONE AT A TIME: if you add one TODO and the program breaks, the bug is
;  in that TODO. If you add five and it breaks, it could be anywhere.
; =============================================================================

; ---- Assembler setup (given - same in every lab) ---------------------------
;  This is 32-bit code. In Visual Studio the platform box must say x86, not
;  x64. If the first errors you see point at the lines below, that is why.
.686                              ; allow Pentium Pro (32-bit) instructions
.model flat, stdcall              ; one 4 GB address space; procedures clean
                                  ;   up their own arguments (stdcall)
option casemap:none               ; names are case-sensitive, like C
.stack 4096                       ; 4 KB of stack - plenty for this program

includelib kernel32.lib           ; Windows
includelib msvcrt.lib             ; the C runtime: it starts first, calls main
includelib legacy_stdio_definitions.lib   ; where printf lives

printf PROTO C :PTR SBYTE, :VARARG    ; C function: format string, then values

; =====================================================================
;  SELF-CHECK HARNESS  (instructor-provided -- DO NOT EDIT)
;  You will learn how MACROs work in Chapter 6. Until then all you
;  need to know: mCHECK compares one of your results with the expected
;  value and prints PASS or FAIL. It destroys EAX, ECX, EDX.
; =====================================================================
CheckEq  PROTO C :PTR BYTE, :DWORD, :DWORD   ; name, your value, expected value
Summary  PROTO C                             ; prints the final PASS/FAIL count

;  What the macro does: it stores the check's name as text in .data, then
;  calls CheckEq with that name, your value, and the expected value.
;  (Comments that start with ;; stay here and are not copied into each use.)
mCHECK MACRO nameText:REQ, actualMem:REQ, expectedVal:REQ  ;; 3 arguments
    LOCAL nm                      ;; a private label for this check's name
    .data                         ;; switch to the data section ...
nm  BYTE nameText, 0              ;;   ... store the name as text
    .code                         ;; back to code
    INVOKE CheckEq, ADDR nm, actualMem, expectedVal   ;; compare and print
ENDM                              ;; end of the macro

; =============================================================================
.data                             ; ---- variables and constants start here ----
; ---- The raw downlink: 5 bytes of static, then the 8 packet slots (given) --
;  Layout of each packet is in NOTES 1. LOW = the low-battery flag is set.
;                sync  id   flags temp        batt       sum
stream      BYTE 7Eh, 00h, 33h, 90h, 41h                      ; radio static (offsets 0-4)
            BYTE 0A5h, 01h, 13h, 0F2h, 0FFh, 5Eh, 0Fh, 0E9h   ; slot 0: id 1, -1.4 C, 3934 mV
            BYTE 0A5h, 02h, 21h, 0D7h, 00h,  04h, 10h, 4Dh    ; slot 1: id 2, 21.5 C, 4100 mV
            BYTE 0A5h, 03h, 01h, 7Eh,  01h,  88h, 0Eh, 42h    ; slot 2: id 3, 38.2 C, 3720 mV
            BYTE 0A5h, 04h, 15h, 0B7h, 0FFh, 0EAh, 0Bh, 97h   ; slot 3: id 4, -7.3 C, 3050 mV, LOW
            BYTE 0A5h, 05h, 35h, 78h,  00h,  0AEh, 0Bh, 0F0h  ; slot 4: id 5, 12.0 C, 2990 mV, LOW
            BYTE 5Ah,  06h, 01h, 00h,  00h,  68h,  10h, 0DCh  ; slot 5: BAD - byte 0 is not A5h
            BYTE 0A5h, 07h, 09h, 0FFh, 00h,  28h, 0Fh, 16h    ; slot 6: BAD - sum is not 00
            BYTE 0A5h, 08h, 03h, 0C7h, 00h,  10h, 0Eh, 6Bh    ; slot 7: id 8, 19.9 C, 3600 mV
STREAM_LEN   EQU ($ - stream)    ; 5 static + 8 packets x 8 bytes = 69
NUM_PACKETS  EQU 8               ; slots to examine after sync
PACKET_SIZE  EQU 8               ; bytes in one packet
SYNC_BYTE    EQU 0A5h            ; every good packet starts with this byte
FLAG_LOWBATT EQU 04h             ; bit 2 of the flags byte = low battery

; ---- Report pieces (no terminators - copied by COUNT, as in Lab 8) ---------
sPKT        BYTE "PKT "          ; 4 bytes
sTEQ        BYTE " T="           ; 3 bytes
sBEQ        BYTE " B="           ; 3 bytes
reportBuf   BYTE 64 DUP(0)       ; the page BuildReport's pen writes on
lastExp     BYTE "PKT 08 T=19.9C B=3600mV", 0   ; slot 7's line: the LAST one the
                                 ;   loop writes, so reportBuf must hold it at the end

; ---- Constants for the FPU mean. The FPU cannot use immediate values, ------
;      so every constant it needs must live in memory.
rTen        REAL8 10.0           ; tenths of a degree -> degrees
rHundred    REAL8 100.0          ; degrees -> hundredths of a degree

; ---- Ground-station state ---------------------------------------------------
;  The arrow shows the value each one must hold when the program finishes.
streamOff   DWORD  0             ; (given) offset of the first sync byte -> 5
validCount  DWORD  0             ; TODO 1: packets that passed           -> 6
rejectCount DWORD  0             ; TODO 1: packets that failed           -> 2
sumTemp     SDWORD 0             ; TODO 2: total of the valid temps      -> 829
minTemp     SDWORD 7FFFFFFFh     ; TODO 3: coldest, in tenths            -> -73
                                 ;   starts at the LARGEST signed value so
                                 ;   the first real temperature beats it
maxTemp     SDWORD 80000000h     ; TODO 3: hottest, in tenths            -> 382
                                 ;   starts at the SMALLEST signed value
alertMask   DWORD  0             ; TODO 4: bit n = slot n is low battery -> 18h
reportCount DWORD  0             ; TODO 5: report lines printed          -> 6
alertCount  DWORD  0             ; (given) number of 1 bits in alertMask -> 2
avgC_x100   SDWORD 0             ; (given) mean temp, hundredths of a C  -> 1382
                                 ;   correct as soon as TODOs 1 and 2 work
lastRptOK   DWORD  0             ; (given) reportBuf holds slot 7's line? -> 1

; ---- Text for printf (given). 10 is the newline character. -----------------
fmtTitle    BYTE "=====================================",10   ; the banner:
            BYTE "  FLC-1 GROUND STATION  -  CISP 310",10      ;   three lines,
            BYTE "=====================================",10,10,0 ; then a blank line
fmtSync     BYTE "sync acquired at stream offset %u",10,10,0  ; %u = streamOff
fmtReport   BYTE "%s",10,0          ; print one string (reportBuf) + newline
fmtReject   BYTE "-- stream slot %u REJECTED --",10,0   ; %u = slot number
fmtStats    BYTE 10,"packets valid   : %u of %u  (%u rejected)",10  ; valid, 8, rejected
            BYTE "report lines    : %u",10                   ; reportCount
            BYTE "temp min/max    : %d / %d tenths C",10     ; %d = SIGNED
            BYTE "mean temp       : %d.%02u C",10            ; 13 . 82
            BYTE "low-batt alerts : %u  (bitmap 0x%02X)",10,10,0  ; count, mask in hex

; =============================================================================
.code                             ; ---- instructions start here ----

; #############################################################################
; ##                                                                         ##
; ##   COMPONENT LIBRARY (all given, all working)                            ##
; ##   One procedure per lab. Read the CONTRACT at the top of each one.     ##
; ##                                                                         ##
; #############################################################################

; ---------------------------------------------------------------------------
;  LIBRARY - Labs 2 and 6: the getters
;  CONTRACT: Pkt_GetTemp(pPkt) -> EAX = temperature, signed, tenths of a C
;            Pkt_GetBatt(pPkt) -> EAX = battery, unsigned, millivolts
;            Both keep EDX safe (USES edx). Nothing else is changed.
; ---------------------------------------------------------------------------
Pkt_GetTemp PROC USES edx, pPkt:PTR BYTE  ; in: packet address
    mov   edx, pPkt               ; EDX = address of the packet
    movsx eax, WORD PTR [edx+3]   ; bytes 3-4, SIGN-extended: temperature can
                                  ;   be negative, so MOVSX (not MOVZX)
    ret                           ; EAX = temperature in tenths of a degree
Pkt_GetTemp ENDP              ; end of Pkt_GetTemp

Pkt_GetBatt PROC USES edx, pPkt:PTR BYTE  ; in: packet address
    mov   edx, pPkt               ; EDX = address of the packet
    movzx eax, WORD PTR [edx+5]   ; bytes 5-6, ZERO-extended: millivolts are
                                  ;   never negative, so MOVZX
    ret                           ; EAX = battery in millivolts
Pkt_GetBatt ENDP              ; end of Pkt_GetBatt

; ---------------------------------------------------------------------------
;  LIBRARY - Lab 8: find the first sync byte
;  CONTRACT: FindFirstSync(pBuf, bufLen) -> EAX = offset of the first A5h,
;            or -1 if there is none. Keeps ECX and EDI safe.
;  This is your Lab 8 TODO 1, wrapped in a procedure.
; ---------------------------------------------------------------------------
FindFirstSync PROC USES ecx edi, pBuf:PTR BYTE, bufLen:DWORD  ; in: buffer, length
    mov  edi, pBuf                ; EDI = the haystack
    mov  ecx, bufLen              ; ECX = the patience (how many bytes)
    mov  al, SYNC_BYTE            ; AL  = the needle (A5h)
    cld                           ; forward. ALWAYS CLD first.
    repne scasb                   ; search; stops one PAST the match
    jne  ffs_none                 ; ZF = 0: ran out of bytes with no match
    mov  eax, bufLen              ; where ECX started
    sub  eax, ecx                 ; bytes examined
    dec  eax                      ; the match was the LAST one examined
    ret                           ; EAX = offset of the sync byte
ffs_none:                         ; no A5h anywhere in the buffer
    mov  eax, -1                  ; "not found"
    ret                           ; EAX = -1
FindFirstSync ENDP            ; end of FindFirstSync

; ---------------------------------------------------------------------------
;  LIBRARY - Lab 6: validate one packet
;  CONTRACT: Pkt_IsValid(pPkt) -> EAX = 1 if the packet is good, 0 if not.
;            Keeps ECX and EDX safe.
;  Two tests, in this order:
;      1. byte 0 must be the sync byte A5h
;      2. all 8 bytes must add up to 00 (only the low byte of the sum counts)
; ---------------------------------------------------------------------------
Pkt_IsValid PROC USES ecx edx, pPkt:PTR BYTE  ; in: packet address
    mov  edx, pPkt                ; EDX = address of the packet
    cmp  BYTE PTR [edx], SYNC_BYTE    ; test 1: is byte 0 the sync byte?
    jne  iv_bad                   ; no: reject, do not even look at the rest
    xor  eax, eax                 ; AL = running sum, starts at 0
    mov  ecx, PACKET_SIZE         ; ECX = 8 bytes to add
iv_sum:                           ; top of the add-up loop
    add  al, BYTE PTR [edx]       ; add one byte. AL is 8 bits, so anything
                                  ;   above FFh falls off: that IS "mod 256"
    inc  edx                      ; next byte
    loop iv_sum                   ; ECX = ECX - 1; repeat until ECX = 0
    test al, al                   ; test 2: did the 8 bytes add up to 00?
    jnz  iv_bad                   ; no: reject
    mov  eax, 1                   ; both tests passed: return 1 (valid)
    ret                           ; EAX = 1
iv_bad:                           ; either test failed
    xor  eax, eax                 ; return 0 (rejected)
    ret                           ; EAX = 0
Pkt_IsValid ENDP              ; end of Pkt_IsValid

; ---------------------------------------------------------------------------
;  LIBRARY - Lab 8 (built on Lab 3's divide and Lab 5's stack): IntToDec
;  CONTRACT: IntToDec(val, pBuf) -> writes val in decimal at pBuf,
;            EAX = number of characters written (a '-' counts).
;            Keeps EBX, ECX, EDX, EDI, ESI safe.
;  HOW: divide by 10 and the remainder is the last digit (Lab 3), but the
;  digits come out backwards. PUSH each one, then POP them in reading order
;  (Lab 5).
; ---------------------------------------------------------------------------
IntToDec PROC USES ebx ecx edx edi esi, val:SDWORD, pBuf:PTR BYTE  ; in: number, where
    mov  edi, pBuf                ; EDI = the pen (where the next char goes)
    mov  esi, edi                 ; ESI = where the pen started (for the count)
    mov  eax, val                 ; EAX = the number we are converting
    test eax, eax                 ; set the sign flag from EAX (changes nothing)
    jns  id_pos                   ; not negative? skip the sign code
    mov  BYTE PTR [edi], '-'      ; negative: write the sign ...
    inc  edi                      ;   ... move the pen past it ...
    neg  eax                      ;   ... and work with the positive value
id_pos:                           ; the number is now positive
    xor  ecx, ecx                 ; ECX = number of digits pushed so far (0)
    mov  ebx, 10                  ; EBX = the divisor (DIV cannot take a constant)
id_push:                          ; ---- loop 1: peel digits, push each one
    xor  edx, edx                 ; DIV divides EDX:EAX, so EDX must be 0
    div  ebx                      ; EAX = what is left, EDX = last digit
    add  edx, '0'                 ; digit 4 -> character '4' (34h)
    push edx                      ; digits come out backwards: park this one
    inc  ecx                      ; count it so the pop loop knows when to stop
    test eax, eax                 ; anything left to divide?
    jnz  id_push                  ; yes: go peel the next digit
id_pop:                           ; ---- loop 2: pop digits in reading order
    test ecx, ecx                 ; any digits still on the stack?
    jz   id_done                  ; no: finished
    pop  edx                      ; last one pushed = first digit of the number
    mov  BYTE PTR [edi], dl       ; DL, not EDX: a character is ONE byte
    inc  edi                      ; move the pen
    dec  ecx                      ; one fewer digit waiting
    jmp  id_pop                   ; back to check for more
id_done:                          ; all digits written
    mov  eax, edi                 ; where the pen ended ...
    sub  eax, esi                 ;   ... minus where it started = chars written
    ret                           ; USES restores EDI: the CALLER's pen has not
IntToDec ENDP                     ;   moved. EAX tells the caller how far to move it.

; ---------------------------------------------------------------------------
;  LIBRARY - Lab 8's pen, with Lab 3's split and Lab 5's LOCALs: BuildReport
;  CONTRACT: BuildReport(pPkt, pBuf) -> writes "PKT nn T=w.fC B=nnnnmV" and
;            a 0 terminator at pBuf, EAX = length of the text.
;            Keeps EBX, ECX, EDX, ESI, EDI safe.
;
;  HARVEST: pull the id, the temperature and the battery out of the packet
;  and PARK each one in a LOCAL. The pen below calls IntToDec twice, and a
;  value left in EAX, ECX or EDX may not survive a call. A LOCAL lives in
;  this procedure's own stack frame, addressed from EBP, where no call can
;  touch it. (This is the same rule your loop body follows: NOTES 3.)
; ---------------------------------------------------------------------------
BuildReport PROC USES ebx ecx edx esi edi, pPkt:PTR BYTE, pBuf:PTR BYTE  ; in: packet, where
    LOCAL idLoc:DWORD, wholeT:SDWORD, fracT:DWORD, battLoc:DWORD  ; 4 parking slots
    ; ---- harvest 1 of 3: the packet id ----------------------------------
    mov  edx, pPkt                ; EDX = address of the packet
    movzx eax, BYTE PTR [edx+1]   ; byte 1 = packet id (1 to 8), widened to 32 bits
    mov  idLoc, eax               ; park it
    ; ---- harvest 2 of 3: temperature, split as in Lab 3 -----------------
    INVOKE Pkt_GetTemp, pPkt      ; EAX = temperature in tenths (-14 for slot 0)
    cdq                           ; sign-extend EAX into EDX:EAX for IDIV
    mov  ebx, 10                  ; divisor (IDIV cannot take a constant)
    idiv ebx                      ; signed divide: EAX = whole degrees (-1),
                                  ;   EDX = remainder (-4)
    mov  wholeT, eax              ; park the whole degrees (keeps its sign)
    mov  eax, edx                 ; EAX = the remainder
    test eax, eax                 ; is the remainder negative?
    jns  br_fpos                  ; no: use it as it is
    neg  eax                      ; yes: -4 -> 4. The digit after the "." is
                                  ;   never printed with a minus sign.
br_fpos:                          ; EAX = tenths digit, 0 to 9
    mov  fracT, eax               ; park the tenths digit (0 to 9)
    ; ---- harvest 3 of 3: the battery ------------------------------------
    INVOKE Pkt_GetBatt, pPkt      ; EAX = battery in millivolts (3934)
    mov  battLoc, eax             ; park it
    ; ---- pen: "PKT 0n" ---------------------------------------------------
    mov  edi, pBuf                ; the pen starts at the top of the page
    mov  esi, OFFSET sPKT         ; text: ESI = address of "PKT " ...
    mov  ecx, 4                   ;   ... ECX = its length ...
    cld                           ;   ... forward ...
    rep  movsb                    ;   ... copy. EDI is now 4 bytes further on.
    mov  al, '0'                  ; one character: put it in AL ...
    stosb                         ;   ... and STOSB writes it and moves the pen
    mov  al, BYTE PTR idLoc       ; low byte of the parked id (1 to 8)
    or   al, 30h                  ; 1 -> '1'  (works for one digit: '0' is 30h)
    stosb                         ; write the id digit
    ; ---- pen: " T=" and the whole degrees ---------------------------------
    mov  esi, OFFSET sTEQ         ; ESI = address of " T="
    mov  ecx, 3                   ; 3 characters
    rep  movsb                    ; copy them; the pen moves itself
    INVOKE IntToDec, wholeT, edi  ; writes "-1" at the pen, returns EAX = 2
    add  edi, eax                 ; IntToDec gave EDI back unchanged: move the pen
    ; ---- pen: ".", the tenths digit, "C" ------------------------------------
    mov  al, '.'                  ; the decimal point ...
    stosb                         ;   ... written, pen moved
    mov  al, BYTE PTR fracT       ; the parked tenths digit (4 for slot 0)
    or   al, 30h                  ; 4 -> '4'
    stosb                         ; written, pen moved
    mov  al, 'C'                  ; the unit ...
    stosb                         ;   ... written, pen moved
    ; ---- pen: " B=" and the battery -----------------------------------------
    mov  esi, OFFSET sBEQ         ; ESI = address of " B="
    mov  ecx, 3                   ; 3 characters
    rep  movsb                    ; copy them; the pen moves itself
    INVOKE IntToDec, battLoc, edi ; writes "3934" at the pen, returns EAX = 4
    add  edi, eax                 ; move the pen past the digits
    ; ---- pen: "mV" and the terminator ----------------------------------------
    mov  al, 'm'                  ; "m" ...
    stosb                         ;   ... written, pen moved
    mov  al, 'V'                  ; "V" ...
    stosb                         ;   ... written, pen moved
    xor  al, al                   ; AL = 0 ...
    stosb                         ;   ... the terminator, so printf knows where
                                  ;   the report ends
    mov  eax, edi                 ; where the pen ended ...
    sub  eax, pBuf                ;   ... minus where it started ...
    dec  eax                      ;   ... not counting the terminator
    ret                           ; EAX = length of the report text
BuildReport ENDP              ; end of BuildReport

; #############################################################################
; ##                                                                         ##
; ##   THE GROUND STATION (main)                                             ##
; ##                                                                         ##
; #############################################################################

; =============================================================================
;  main - the C runtime calls this. "PROC C" = C calling convention.
;  USES ebx esi edi: main keeps the slot number in EBX and the packet address
;  in ESI across many calls. The runtime expects both back unchanged, so they
;  are saved and restored for us.
; =============================================================================
main PROC C USES ebx esi edi  ; the program starts here
    INVOKE printf, ADDR fmtTitle  ; print the banner

    ; ---- SYNC (given): skip the radio static -------------------------------
    INVOKE FindFirstSync, OFFSET stream, STREAM_LEN   ; EAX = offset of first A5h
    mov  streamOff, eax           ; remember it (5: the static is offsets 0-4)
    INVOKE printf, ADDR fmtSync, streamOff    ; show where sync was found

    ; ---- THE SCAN LOOP (frame given) ---------------------------------------
    ;  ESI walks down the stream one slot (8 bytes) at a time; EBX counts
    ;  slots 0 to 7 (NOTES 4). Both survive every INVOKE.
    mov  esi, OFFSET stream       ; ESI = address of the start of the stream
    add  esi, streamOff           ; skip the static: ESI -> slot 0
    xor  ebx, ebx                 ; EBX = slot number, starting at 0
scan_loop:                        ; top of the loop: one trip per slot
    ; =====================================================================
    ;  >>>>>>>>>>>>>>>  YOUR SCAN LOOP BODY STARTS HERE  <<<<<<<<<<<<<<<<<<
    ;  At this point: ESI = address of this slot, EBX = slot number.
    ;  Write TODO 1 to TODO 5 in order, building and running after each.
    ; =====================================================================

    ; -------------------------------------------------------------------
    ;  TODO 1 (7 lines + 1 label): validate the slot.          (Lab 6)
    ;
    ;      valid = Pkt_IsValid(this slot)
    ;      if valid is 0:
    ;          rejectCount = rejectCount + 1
    ;          print "-- stream slot <EBX> REJECTED --"
    ;          go to scan_next
    ;      scan_ok:
    ;      validCount = validCount + 1
    ;
    ;  YOU WILL NEED:  INVOKE  TEST  JNZ  INC  JMP
    ;  LABEL YOU WRITE:  scan_ok:   (scan_next: is given below the body)
    ;  THE PRINT:  INVOKE printf, ADDR fmtReject, ebx
    ;              fmtReject has one %u in it, and EBX is the slot number.
    ;  SHAPE: test the answer and JNZ (jump if not zero) to scan_ok. The
    ;  lines between that jump and scan_ok: run ONLY for a bad packet, and
    ;  the last of them must jump to scan_next, or a bad packet falls
    ;  through and gets counted as valid.
    ;
    ;  CHECKS THAT TURN TO PASS: validCount (6) and rejectCount (2).
    ; -------------------------------------------------------------------
    ; >>> TODO 1: write it between these two markers >>>
    INVOKE Pkt_IsValid, esi
    test eax, eax
    jnz  scan_ok
    inc  rejectCount
    INVOKE printf, ADDR fmtReject, ebx
    jmp  scan_next
scan_ok:
    inc  validCount
    ; <<< end TODO 1 <<<

    ; -------------------------------------------------------------------
    ;  TODO 2 (2 lines): extract the temperature and total it.  (Labs 2, 6)
    ;
    ;      temp = Pkt_GetTemp(this slot)
    ;      sumTemp = sumTemp + temp
    ;
    ;  YOU WILL NEED:  INVOKE  ADD
    ;  The answer comes back in EAX (NOTES 3). Leave it there: TODO 3
    ;  needs it. ADD does not change EAX when EAX is the SOURCE.
    ;
    ;  CHECKS THAT TURN TO PASS: sumTemp (829) and avgC_x100 (1382).
    ;  (The given FPU code after the loop computes the mean as soon as
    ;  sumTemp and validCount are right.)
    ; -------------------------------------------------------------------
    ; >>> TODO 2: write it between these two markers >>>
    INVOKE Pkt_GetTemp, esi
    add  sumTemp, eax
    ; <<< end TODO 2 <<<

    ; -------------------------------------------------------------------
    ;  TODO 3 (6 lines + 2 labels): coldest and hottest.        (Lab 4)
    ;
    ;      if temp < minTemp:  minTemp = temp
    ;      if temp > maxTemp:  maxTemp = temp
    ;
    ;  YOU WILL NEED:  CMP  MOV  and two SIGNED jumps
    ;  LABELS YOU WRITE:  min_ok:   max_ok:
    ;  SHAPE: assembly has no "if". You jump AROUND the MOV when the
    ;  condition is false. "if temp < minTemp" is false when temp is
    ;  greater than or equal, so: CMP, then JGE min_ok, then the MOV,
    ;  then min_ok:. The max is the mirror image with JLE.
    ;
    ;  WHY SIGNED (Lab 4): -73 is stored as FFFFFFB7h. An unsigned jump
    ;  (JAE, JBE) reads that as about 4.29 billion, so a negative reading
    ;  would never count as the coldest.
    ;
    ;  CHECKS THAT TURN TO PASS: minTemp (-73) and maxTemp (382).
    ; -------------------------------------------------------------------
    ; >>> TODO 3: write it between these two markers >>>
    cmp  eax, minTemp
    jge  min_ok
    mov  minTemp, eax
min_ok:
    cmp  eax, maxTemp
    jle  max_ok
    mov  maxTemp, eax
max_ok:
    ; <<< end TODO 3 <<<

    ; -------------------------------------------------------------------
    ;  TODO 4 (6 lines + 1 label): record a low-battery alert.  (Lab 7)
    ;
    ;      if the LOW-BATT bit is set in this slot's FLAGS byte:
    ;          alertMask = alertMask OR (1 SHL slot number)
    ;
    ;  YOU WILL NEED:  TEST  JZ  MOV  SHL  OR
    ;  LABEL YOU WRITE:  no_alert:
    ;  THE FLAGS BYTE:  BYTE PTR [esi+2]   (byte 2 of the packet, NOTES 1)
    ;  THE BIT:         FLAG_LOWBATT       (04h)
    ;  SHAPE: TEST the flags byte against FLAG_LOWBATT; if the result is
    ;  zero (JZ), jump to no_alert. Otherwise build 1 SHL slot in EAX and
    ;  OR it into alertMask.
    ;  TRAP 1: SHL takes a variable count ONLY in CL. Copy EBX into ECX
    ;          first. Do NOT shift EBX itself: it is the slot counter.
    ;  TRAP 2: OR, not MOV. MOV would erase the bits set for earlier slots.
    ;  EAX is free to use here: the temperature has already been used.
    ;
    ;  CHECK THAT TURNS TO PASS: alertMask (18h: slots 3 and 4).
    ; -------------------------------------------------------------------
    ; >>> TODO 4: write it between these two markers >>>
    test BYTE PTR [esi+2], FLAG_LOWBATT
    jz   no_alert
    mov  eax, 1
    mov  ecx, ebx
    shl  eax, cl
    or   alertMask, eax
no_alert:
    ; <<< end TODO 4 <<<

    ; -------------------------------------------------------------------
    ;  TODO 5 (3 lines): write and print this slot's report.    (Lab 8)
    ;
    ;      BuildReport(this slot, reportBuf)
    ;      print reportBuf
    ;      reportCount = reportCount + 1
    ;
    ;  YOU WILL NEED:  INVOKE  INVOKE  INC
    ;  THE CALLS:  BuildReport takes the slot address and ADDR reportBuf.
    ;              printf takes ADDR fmtReport and ADDR reportBuf.
    ;              (fmtReport is "%s" and a newline: print one string.)
    ;  After this TODO the body ends and the given code moves to the next
    ;  slot. Nothing jumps to scan_next here: the code simply falls into it.
    ;
    ;  CHECKS THAT TURN TO PASS: reportCount (6) and lastRptOK (1). The six
    ;  report lines appear on screen, in among the two REJECTED lines.
    ; -------------------------------------------------------------------
    ; >>> TODO 5: write it between these two markers >>>
    INVOKE BuildReport, esi, ADDR reportBuf
    INVOKE printf, ADDR fmtReport, ADDR reportBuf
    inc  reportCount
    ; <<< end TODO 5 <<<

    ; =====================================================================
    ;  >>>>>>>>>>>>>>>>  YOUR SCAN LOOP BODY ENDS HERE  <<<<<<<<<<<<<<<<<<<
    ; =====================================================================
scan_next:                        ; (given) every slot, good or bad, ends here
    add  esi, PACKET_SIZE         ; ESI -> next slot (8 bytes on)
    inc  ebx                      ; next slot number
    cmp  ebx, NUM_PACKETS         ; done all 8 slots?
    jl   scan_loop                ; no: go round again

    ; ---- SUMMARY 1 (given, Lab 7): count the alert bits ------------------
    ;  Shift alertMask right 32 times. Each shift drops one bit into the
    ;  carry flag, and ADC adds that carry to the count.
    mov  eax, alertMask           ; EAX = a copy of the bitmap we can destroy
    xor  ebx, ebx                 ; EBX = number of 1 bits found, starts at 0
                                  ;   (the loop is over, so EBX is free now)
    mov  ecx, 32                  ; 32 bits to look at
ac_loop:                          ; top of the bit-count loop
    shr  eax, 1                   ; lowest bit falls into the carry flag
    adc  ebx, 0                   ; EBX = EBX + 0 + carry (adds 1 if it was a 1)
    loop ac_loop                  ; ECX = ECX - 1; repeat until ECX = 0
    mov  alertCount, ebx          ; 18h = 0001 1000b -> 2 alerts

    ; ---- SUMMARY 2 (given, Lab 9): mean temperature on the FPU ------------
    ;  829 tenths / 6 packets = 138.1666... tenths = 13.8166... degrees.
    ;  We want hundredths, as an integer, correctly ROUNDED: 1382 (13.82 C).
    ;  Integer IDIV would throw the fraction away; FISTP rounds.
    ;  The letter I (FILD, FIDIV, FISTP) means the memory operand is an
    ;  integer; no I (FDIV, FMUL) means it is a REAL8.
    cmp  validCount, 0            ; no valid packets (body not written yet)?
    je   mean_done                ; then skip: dividing by 0 gives garbage
    fild  sumTemp                 ; ST(0) = 829.0   (integer -> real)
    fidiv validCount              ; ST(0) = 138.1666...  tenths of a degree
    fdiv  rTen                    ; ST(0) =  13.8166...  degrees
    fmul  rHundred                ; ST(0) = 1381.666...  hundredths of a degree
    fistp avgC_x100               ; round to 1382, store, pop: FPU stack empty
mean_done:                        ; (the mean is skipped or finished)

    ; ---- SUMMARY 3 (given): is the last report line right? ---------------
    ;  After the loop, reportBuf still holds the last line BuildReport wrote:
    ;  slot 7's. Compare it byte for byte with lastExp. REPE CMPSB walks two
    ;  strings side by side WHILE they are equal (Lab 8).
    mov  esi, OFFSET reportBuf    ; ESI = what your loop produced last
    mov  edi, OFFSET lastExp      ; EDI = what it should say
    mov  ecx, 24                  ; 23 characters + the terminator
    cld                           ; forward
    repe cmpsb                    ; compare while equal; ZF = 1 if all 24 matched
    mov  eax, 0                   ; MOV, not XOR: XOR would wipe out ZF
    sete al                       ; AL = 1 if ZF = 1 (equal), else 0
    mov  lastRptOK, eax           ; 1 = the last report line is exactly right

    ; ---- SUMMARY 4 (given): print the mission summary --------------------
    ;  Split 1382 into 13 and 82 so printf can show "13.82": Lab 3 again.
    mov  eax, avgC_x100           ; EAX = mean in hundredths (1382)
    cdq                           ; sign-extend into EDX:EAX for IDIV
    mov  ebx, 100                 ; divisor
    idiv ebx                      ; EAX = whole degrees (13), EDX = hundredths (82)
    ; print: valid, total slots, rejected, report lines, min, max,
    ;        mean whole, mean hundredths, alert count, alert bitmap
    INVOKE printf, ADDR fmtStats, validCount, NUM_PACKETS, rejectCount, \
           reportCount, minTemp, maxTemp, eax, edx, alertCount, alertMask ; \ = continued

    ; =====================================================================
    ;  SELF-CHECK (do not edit)
    ; =====================================================================
    mCHECK <"validCount">,  validCount,  6      ; TODO 1
    mCHECK <"rejectCount">, rejectCount, 2      ; TODO 1
    mCHECK <"sumTemp">,     sumTemp,     829    ; TODO 2
    mCHECK <"avgC_x100">,   avgC_x100,   1382   ; TODO 2 (via the given FPU code)
    mCHECK <"minTemp">,     minTemp,     -73    ; TODO 3
    mCHECK <"maxTemp">,     maxTemp,     382    ; TODO 3
    mCHECK <"alertMask">,   alertMask,   18h    ; TODO 4
    mCHECK <"reportCount">, reportCount, 6      ; TODO 5
    mCHECK <"lastRptOK">,   lastRptOK,   1      ; TODO 5
    INVOKE Summary                ; print "ALL 9 CHECKS PASSED" or the fail count

    xor  eax, eax                 ; return 0 to the C runtime: "no error"
    ret                           ; USES restores EBX, ESI, EDI first
main ENDP                     ; end of main

; =====================================================================
;  Self-check implementation (DO NOT EDIT below this line)
; =====================================================================
.data                             ; the checker's own variables
chkTotal  DWORD 0                 ; how many checks have run
chkFail   DWORD 0                 ; how many of them failed
fmtPass   BYTE "  PASS   %-22s  got %d (0x%08X)", 10, 0                  ; one PASS line
fmtFail   BYTE "* FAIL   %-22s  got %d (0x%08X), expected %d (0x%08X)", 10, 0  ; one FAIL
fmtAllOk  BYTE 10, ">>> ALL %d CHECKS PASSED -- lab complete!", 10, 0       ; the goal
fmtBad    BYTE 10, ">>> %d of %d checks failing -- keep going.", 10, 0      ; not yet

.code                             ; the checker's code
; CheckEq(name, actual, expected): print PASS if actual = expected, else FAIL
CheckEq PROC C pName:PTR BYTE, actualVal:DWORD, expectVal:DWORD  ; C convention
    inc  chkTotal                 ; one more check has run
    mov  eax, actualVal           ; EAX = the value your code produced
    cmp  eax, expectVal           ; is it the expected value?
    jne  ce_fail                  ; no: report a failure
    INVOKE printf, ADDR fmtPass, pName, eax, eax   ; yes: PASS, value in dec and hex
    ret                           ; done with this check
ce_fail:                          ; the values differ
    inc  chkFail                  ; count the failure
    INVOKE printf, ADDR fmtFail, pName, eax, eax, expectVal, expectVal  ; FAIL line
    ret                           ; done with this check
CheckEq ENDP                  ; end of CheckEq

; Summary(): print the last line of the run
Summary PROC C  ; C convention, no arguments
    mov  eax, chkFail             ; EAX = number of failed checks
    test eax, eax                 ; any failures?
    jnz  sm_bad                   ; yes: print how many
    INVOKE printf, ADDR fmtAllOk, chkTotal         ; no: everything passed
    ret                           ; done
sm_bad:                           ; at least one check failed
    INVOKE printf, ADDR fmtBad, chkFail, chkTotal  ; "n of 9 checks failing"
    ret                           ; done
Summary ENDP                  ; end of Summary

END                               ; end of the source file