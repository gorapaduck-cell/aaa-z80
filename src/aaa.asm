; =====================================================================
;  AAA  -  plain-English command processor for CP/M (Z80)
;  A>AAA <sentence>  does one job and goes back to CP/M,  A>AAA  alone talks
;  sentence -> 2-bit neural net (what to do) + rules (which files)
;  build:  sjasmplus aaa.asm
; =====================================================================
        output "AAA.COM"
        org 100h

BDOS    equ 5
DMA     equ 80h
NREC    equ 64              ; copy buffer = 64 records = 8 KB
SPECSZ  equ 24
MAXN    equ 4
MAXM    equ 64
S_DRV   equ 0
S_KIND  equ 1               ; 0 pattern, 1 category pattern, 2 bare word
S_TO    equ 2
S_FCB   equ 3
S_RAW   equ 14

C_LIST  equ 0
C_FIND  equ 1
C_SHOW  equ 2
C_COPY  equ 3
C_REN   equ 4
C_ERA   equ 5
C_MOVE  equ 6
C_RUN   equ 7
C_HELP  equ 8
C_QUIT  equ 9
C_UNK   equ 10
C_CLEAR equ 11

; ---------------------------------------------------------------- start
start:  ld (OLDSP),sp            ; CP/M's own stack: going back is a plain RET
        ld sp,STACKTOP
        ld c,25
        call bdos
        ld (CURDRV),a
        ld c,32
        ld e,0FFh
        call bdos
        ld (CURUSR),a
        ld hl,(6)               ; random seed: kept 16 bytes under the CCP
        ld de,-0810h
        add hl,de
        ld (SEEDP),hl
        ld e,(hl)
        inc hl
        ld d,(hl)
        ld a,r
        xor e
        ld e,a
        or d
        jr nz,.sd
        inc e
.sd:    ld (SEED),de
        xor a
        ld (LASTN),a
        ld (ONESHOT),a
        ld a,(DMA)              ; A>AAA <sentence>: do it once, then back to CP/M
        or a
        jr z,.banner
        ld a,1
        ld (ONESHOT),a
        ld a,(DMA)
        ld (LBLEN),a
        ld c,a
        ld b,0
        ld hl,DMA+1
        ld de,LTXT
        ldir
        jr do_line
.banner:
        ld hl,M_BANNER
        call puts
main:   ld hl,M_PROMPT
        call puts
        ld de,LBUF
        ld a,126
        ld (de),a
        ld c,10
        call bdos
        call crlf
do_line:
        ld a,(LBLEN)
        ld l,a
        ld h,0
        ld de,LTXT
        add hl,de
        ld (hl),0
        xor a
        ld (DEBUG),a
        ld hl,LTXT
.sk:    ld a,(hl)
        cp ' '
        jr nz,.nsp
        inc hl
        jr .sk
.nsp:   cp '#'
        jr nz,.nodbg
        ld a,1
        ld (DEBUG),a
        inc hl
.nodbg: ld de,WORDS
        call tokenize
        ld hl,WORDS
        ld (WPTR),hl
segloop:
        ld hl,(WPTR)
        ld a,(hl)
        or a
        jr nz,.more
        ld a,(ONESHOT)
        or a
        jp z,main
        jp leave
.more:  call take_segment
        call do_segment
        jr segloop

; ---------------------------------------------------------------- tokenizer
; HL = text, DE = word list out (words 0-terminated, list ends with empty word)
tokenize:
.skip:  ld a,(hl)
        or a
        jr z,.end
        cp ';'
        jr nz,.ns
        inc hl
        push hl
        ld hl,W_THEN
        call strcpy
        pop hl
        jr .skip
.ns:    call is_sep
        jr nz,.word
        inc hl
        jr .skip
.word:  ld (WSTART),de
        ld b,0
.wc:    ld a,(hl)
        or a
        jr z,.wend
        cp ';'
        jr z,.wend
        call is_sep
        jr z,.wend
        inc hl
        cp 27h
        jr z,.wc
        call upcase
        ld c,a
        ld a,b
        cp 16
        jr nc,.wc
        ld a,c
        ld (de),a
        inc de
        inc b
        jr .wc
.wend:  ld a,b
        or a
        jr z,.skip
.strip: dec de
        ld a,(de)
        cp '.'
        jr z,.cut
        cp '?'
        jr nz,.keep
        push hl                 ; '?' at the end: keep only inside a file pattern
        push de
        ld hl,(WSTART)
        ld c,b
        dec c
        jr z,.qno
.qs:    ld a,(hl)
        cp '.'
        jr z,.qyes
        cp '*'
        jr z,.qyes
        inc hl
        dec c
        jr nz,.qs
.qno:   pop de
        pop hl
        jr .cut
.qyes:  pop de
        pop hl
        jr .keep
.cut:   dec b
        jr z,.skip
        jr .strip
.keep:  inc de
        xor a
        ld (de),a
        inc de
        jr .skip
.end:   xor a
        ld (de),a
        ret

is_sep: cp ' '
        ret z
        cp 9
        ret z
        cp ','
        ret z
        cp '!'
        ret z
        cp '"'
        ret z
        cp '('
        ret z
        cp ')'
        ret

upcase: cp 'a'
        ret c
        cp 'z'+1
        ret nc
        sub 20h
        ret

; copy 0-terminated string HL -> DE, DE ends past the 0
strcpy: ld a,(hl)
        ld (de),a
        inc hl
        inc de
        or a
        jr nz,strcpy
        ret

; Z if strings HL and DE are equal (both kept)
streq:  push hl
        push de
.l:     ld a,(de)
        cp (hl)
        jr nz,.x
        inc hl
        inc de
        or a
        jr nz,.l
.x:     pop de
        pop hl
        ret

; Z if word HL is in list DE (A = index); HL kept
inlist: ld c,0
.l:     ld a,(de)
        or a
        jr z,.nf
        call streq
        jr z,.f
.sk:    ld a,(de)
        inc de
        or a
        jr nz,.sk
        inc c
        jr .l
.nf:    inc a
        ret
.f:     ld a,c
        cp a
        ret

skipword:
        ld a,(hl)
        inc hl
        or a
        jr nz,skipword
        ret

; A = index, HL = list of strings -> HL = that string
nthstr: or a
        ret z
        ld b,a
.l:     call skipword
        djnz .l
        ret

; ---------------------------------------------------------------- segments
; cut the word list at THEN / AND <verb> / AFTER THAT
take_segment:
        ld hl,(WPTR)
        ld de,SEGW
.lp:    ld a,(hl)
        or a
        jr z,.done
        push de
        ld de,W_THEN
        call streq
        pop de
        jr z,.cut
        push de
        ld de,W_AND
        call streq
        pop de
        jr nz,.nand
        push hl
        push de
        call skipword
        ld de,VERBS
        call inlist
        pop de
        pop hl
        jr z,.cut
        jr .copy
.nand:  push de
        ld de,W_AFTER
        call streq
        pop de
        jr nz,.copy
        push hl
        push de
        call skipword
        ld de,W_THAT
        call streq
        pop de
        pop hl
        jr nz,.copy
        call skipword
        jr .cut
.copy:  push de                  ; "AAA" typed out of habit: ignore it
        ld de,W_AAA
        call streq
        pop de
        jr z,.skipw
        call strcpy
        jr .lp
.skipw: call skipword
        jr .lp
.cut:   call skipword
.done:  xor a
        ld (de),a
        ld (WPTR),hl
        ret

do_segment:
        ld a,(SEGW)
        or a
        ret z
        call build_text
        call classify
        ld a,(DEBUG)
        or a
        jp nz,show_debug
        call parse_segment
        call near_cmd           ; one word like "dur" / "cls"
        ld a,(TOPI)             ; small talk: just answer
        cp C_UNK
        jp z,cmd_unknown
        cp 12
        jp nc,cmd_chat
        ld a,(AMBIG)
        or a
        jr z,.go
.ask:   ld hl,M_DIDYOU
        call puts
        ld a,(TOPI)
        ld hl,PHRASES
        call nthstr
        call puts
        ld hl,M_Q
        call ask_yn
        jr z,.go
        ld hl,M_SAYAGAIN
        jp puts
.go:    ld a,(TOPI)
        add a,a
        ld l,a
        ld h,0
        ld de,DISPATCH
        add hl,de
        ld a,(hl)
        inc hl
        ld h,(hl)
        ld l,a
        jp (hl)

DISPATCH:
        dw cmd_list,cmd_find,cmd_show,cmd_copy,cmd_rename,cmd_erase
        dw cmd_move,cmd_run,cmd_help,cmd_quit,cmd_unknown,cmd_clear

; one word: is it a command, or one letter away from one? (beats the net)
near_cmd:
        ld hl,SEGW
        call skipword
        ld a,(hl)
        or a
        ret nz                  ; more than one word
        ld hl,SEGW
        call strlen
        cp 3                    ; 1-2 letters: only an exact command ("ls")
        ld a,0
        jr nc,.n3
        inc a
.n3:    ld (TMPB),a
        ld de,NEARCMDS
.l:     ld a,(de)
        or a
        jr z,.prog
        ld a,(TMPB)
        or a
        jr z,.nr
        call streq
        jr .chk
.nr:    call near
.chk:   jr z,.hit
.sk:    ld a,(de)
        inc de
        or a
        jr nz,.sk
        inc de                  ; skip the class byte
        jr .l
.hit:   ld a,(de)
        inc de
        or a
        jr nz,.hit
        ld a,(de)
        ld (TOPI),a
        xor a
        ld (AMBIG),a
        ld (NNAMES),a           ; the word was the command, not a file name
        ret
.prog:  ld a,(NNAMES)           ; a program with that name? run it
        cp 1
        jr nz,.q
        call set_src_other
        xor a
        ld (FINDMODE),a
        ld (SKIPCAT),a
        call resolve
        jr c,.q
        call pick_prog
        ld a,C_RUN
        jr z,.set
        ld a,(NMATCH)           ; a plain file with that name: show it
        or a
        ld a,C_SHOW
        jr nz,.set
.q:     ld a,(TOPI)             ; never leave on a word we don't know
        cp C_QUIT
        ret nz
        ld a,C_UNK
.set:   ld (TOPI),a
        xor a
        ld (AMBIG),a
        ret

strlen: push hl
        ld c,0
.l:     ld a,(hl)
        or a
        jr z,.e
        inc hl
        inc c
        jr .l
.e:     pop hl
        ld a,c
        ret

; Z if word HL equals DE or is one letter off (changed, added or missing)
near:   push hl
        push de
.w:     ld a,(de)
        cp (hl)
        jr nz,.diff
        or a
        jr z,.yes
        inc hl
        inc de
        jr .w
.diff:  ld a,(hl)                ; two letters swapped ("dri")
        or a
        jr z,.nsw
        ld c,a
        ld a,(de)
        or a
        jr z,.nsw
        inc de
        ld a,(de)
        dec de
        cp c
        jr nz,.nsw
        inc hl
        ld a,(hl)
        dec hl
        ld c,a
        ld a,(de)
        cp c
        jr nz,.nsw
        push hl
        push de
        inc hl
        inc hl
        inc de
        inc de
        call streq
        pop de
        pop hl
        jr z,.yes
.nsw:   push hl
        push de
        inc hl
        inc de
        call streq              ; changed letter
        pop de
        pop hl
        jr z,.yes
        push hl
        inc hl
        call streq              ; extra letter in the word
        pop hl
        jr z,.yes
        ld a,(hl)
        or a
        jr z,.d2
        ld a,(de)
        or a
        jr z,.no
.d2:    inc de
        call streq              ; missing letter
        jr z,.yes
.no:    pop de
        pop hl
        or 1
        ret
.yes:   pop de
        pop hl
        cp a
        ret

build_text:
        ld hl,SEGW
        ld de,SEGT
.w:     ld a,(hl)
        or a
        jr z,.end
.c:     ld a,(hl)
        inc hl
        or a
        jr z,.sp
        ld (de),a
        inc de
        jr .c
.sp:    ld a,' '
        ld (de),a
        inc de
        jr .w
.end:   ld (de),a
        ret

; ---------------------------------------------------------------- neural net
charcode:                       ; A = char -> A = code 0..31
        cp 'A'
        jr c,.nl
        cp 'Z'+1
        jr nc,.z
        sub '@'
        ret
.nl:    cp '0'
        jr c,.p
        cp '9'+1
        jr nc,.p2
        ld a,27
        ret
.p2:    cp ':'
        jr nz,.p3
        ld a,30
        ret
.p3:    cp '='
        jr nz,.p4
        ld a,31
        ret
.p4:    cp '?'
        jr nz,.z
        ld a,29
        ret
.p:     cp '.'
        jr nz,.p5
        ld a,28
        ret
.p5:    cp '*'
        jr nz,.z
        ld a,29
        ret
.z:     xor a
        ret

classify:
        ld hl,SEGT
        ld de,CODEBUF
        xor a
        ld (de),a
        inc de
.c:     ld a,(hl)
        or a
        jr z,.cend
        inc hl
        call charcode
        or a
        jr nz,.st
        dec de
        ld a,(de)
        inc de
        or a
        jr z,.c
        xor a
.st:    ld (de),a
        inc de
        jr .c
.cend:  dec de
        ld a,(de)
        or a
        jr nz,.nz
        push hl
        ld hl,CODEBUF
        or a
        sbc hl,de
        pop hl
        jr z,.nz
        jr .fin
.nz:    inc de
.fin:   xor a
        ld (de),a
        inc de
        ld hl,CODEBUF
        ex de,hl
        or a
        sbc hl,de
        ld a,l
        ld (NCODE),a
        ld hl,B1                ; hidden accumulators start at the biases
        ld de,ACC
        ld bc,NHID*2
        ldir
        ; ---- trigrams
        ld hl,CODEBUF
        ld (CPTR),hl
        ld a,(NCODE)
        sub 2
        jr z,.words
        ld b,a
.tri:   push bc
        ld hl,(CPTR)
        ld a,(hl)
        inc hl
        ld (CPTR),hl
        ld de,TA
        call tlook
        ld (HACC),de
        ld hl,(CPTR)
        ld a,(hl)
        ld de,TB
        call tlook
        call hxor
        ld hl,(CPTR)
        inc hl
        ld a,(hl)
        ld de,TC
        call tlook
        call hxor
        ld hl,(HACC)
        call addbucket
        pop bc
        djnz .tri
        ; ---- whole words
.words: ld hl,0
        ld (HACC),hl
        ld hl,CODEBUF+1
        ld a,(NCODE)
        dec a
        ld b,a
.w:     push bc
        ld a,(hl)
        inc hl
        push hl
        or a
        jr nz,.wch
        ld hl,(HACC)
        ld a,h
        or l
        call nz,addbucket
        ld hl,0
        ld (HACC),hl
        jr .wnx
.wch:   ld de,TD
        call tlook
        ld hl,(HACC)
        call rotl
        call rotl
        call rotl
        ld (HACC),hl
        call hxor
.wnx:   pop hl
        pop bc
        djnz .w
        ; ---- hidden = clamp(acc, 0, 127)
        ld hl,ACC
        ld de,HID
        ld b,NHID
.h:     ld a,(hl)
        inc hl
        ld c,(hl)
        inc hl
        bit 7,c
        jr nz,.hz
        inc c
        dec c
        jr nz,.hm
        cp 128
        jr c,.hs
.hm:    ld a,127
        jr .hs
.hz:    xor a
.hs:    ld (de),a
        inc de
        djnz .h
        ; ---- outputs (24-bit) = B2 + sum h * W2
        ld hl,B2
        ld de,OUTS
        ld bc,NCLS*3
        ldir
        ld ix,W2
        ld iy,HID
        ld a,NHID
        ld (CNT1),a
.j:     ld a,(iy+0)
        inc iy
        ld (HVAL),a
        ld hl,OUTS
        ld (OPTR),hl
        ld a,NCLS
        ld (CNT2),a
.k:     ld a,(ix+0)
        inc ix
        ld (WSIGN),a
        bit 7,a
        jr z,.k1
        neg
.k1:    ld c,a
        ld a,(HVAL)
        ld e,a
        ld a,c
        call mul8
        ex de,hl
        ld hl,(OPTR)
        ld a,(WSIGN)
        bit 7,a
        jr nz,.sub
        ld a,(hl)
        add a,e
        ld (hl),a
        inc hl
        ld a,(hl)
        adc a,d
        ld (hl),a
        inc hl
        ld a,(hl)
        adc a,0
        ld (hl),a
        inc hl
        jr .kn
.sub:   ld a,(hl)
        sub e
        ld (hl),a
        inc hl
        ld a,(hl)
        sbc a,d
        ld (hl),a
        inc hl
        ld a,(hl)
        sbc a,0
        ld (hl),a
        inc hl
.kn:    ld (OPTR),hl
        ld hl,CNT2
        dec (hl)
        jr nz,.k
        ld hl,CNT1
        dec (hl)
        jr nz,.j
        ; ---- best and second best
        xor a
        ld (TOPI),a
        ld c,1
.t:     push bc
        ld a,c
        call outp
        push hl
        ld a,(TOPI)
        call outp
        ex de,hl
        pop hl                  ; HL = candidate, DE = best
        call cmp24
        pop bc
        jr c,.tn
        jr z,.tn
        ld a,c
        ld (TOPI),a
.tn:    inc c
        ld a,c
        cp NCLS
        jr c,.t
        ld a,(TOPI)
        or a
        ld a,0
        jr nz,.s0
        inc a
.s0:    ld (SECI),a
        ld c,0
.s:     ld a,(TOPI)
        cp c
        jr z,.sn
        push bc
        ld a,c
        call outp
        push hl
        ld a,(SECI)
        call outp
        ex de,hl
        pop hl
        call cmp24
        pop bc
        jr c,.sn
        jr z,.sn
        ld a,c
        ld (SECI),a
.sn:    inc c
        ld a,c
        cp NCLS
        jr c,.s
        ; ---- margin = best - second ; ambiguous if < MARGIN
        ld a,(TOPI)
        call outp
        push hl
        ld a,(SECI)
        call outp
        pop de                  ; HL = second, DE = best
        ld a,(de)
        sub (hl)
        ld c,a
        inc hl
        inc de
        ld a,(de)
        sbc a,(hl)
        ld b,a
        inc hl
        inc de
        ld a,(de)
        sbc a,(hl)              ; A:B:C = margin
        ld h,a
        ld a,c
        sub MARGIN & 255
        ld a,b
        sbc a,(MARGIN >> 8) & 255
        ld a,h
        sbc a,(MARGIN >> 16) & 255
        ld a,0
        rla
        ld (AMBIG),a
        ret

outp:   ld l,a                  ; HL = OUTS + 3*A
        ld h,0
        ld e,l
        ld d,h
        add hl,hl
        add hl,de
        ld de,OUTS
        add hl,de
        ret

; signed 24-bit compare (HL) vs (DE): C if HL<DE, Z if equal
cmp24:  inc hl
        inc hl
        inc de
        inc de
        ld a,(de)
        xor 80h
        ld c,a
        ld a,(hl)
        xor 80h
        cp c
        ret nz
        dec hl
        dec de
        ld a,(de)
        ld c,a
        ld a,(hl)
        cp c
        ret nz
        dec hl
        dec de
        ld a,(de)
        ld c,a
        ld a,(hl)
        cp c
        ret

tlook:  ld l,a                  ; DE = table DE [A]
        ld h,0
        add hl,hl
        add hl,de
        ld e,(hl)
        inc hl
        ld d,(hl)
        ret

hxor:   ld hl,(HACC)            ; HACC ^= DE
        ld a,l
        xor e
        ld l,a
        ld a,h
        xor d
        ld h,a
        ld (HACC),hl
        ret

rotl:   add hl,hl
        ret nc
        inc l
        ret

mul8:   ld d,0                  ; HL = A * E
        ld hl,0
        ld b,8
.l:     add hl,hl
        rla
        jr nc,.n
        add hl,de
.n:     djnz .l
        ret

; add row (HL & 1023) of the 2-bit weights to ACC
addbucket:
        ld a,h
        and 3
        ld h,a
        add hl,hl               ; row = bucket * NHID/4 bytes
        add hl,hl
        add hl,hl
        add hl,hl               ; (x16: NHID = 64, checked at the end)
        ld de,W1
        add hl,de
        ld ix,ACC
        ld b,NHID/4
.by:    ld c,(hl)
        inc hl
        push hl
        ld d,4
.w:     ld a,c
        and 3
        add a,a
        add a,LUT & 255
        ld l,a
        ld h,LUT >> 8
        ld a,(ix+0)
        add a,(hl)
        ld (ix+0),a
        inc hl
        ld a,(ix+1)
        adc a,(hl)
        ld (ix+1),a
        inc ix
        inc ix
        srl c
        srl c
        dec d
        jr nz,.w
        pop hl
        djnz .by
        ret

show_debug:
        ld a,(TOPI)
        ld hl,CLSNAMES
        call nthstr
        call puts
        ld a,(AMBIG)
        or a
        jr z,.n
        ld a,'?'
        call putc
.n:     ld b,0
.l:     push bc
        ld a,' '
        call putc
        ld a,b
        call outp
        inc hl
        inc hl
        ld a,(hl)
        call phex
        dec hl
        ld a,(hl)
        call phex
        dec hl
        ld a,(hl)
        call phex
        pop bc
        inc b
        ld a,b
        cp NCLS
        jr c,.l
        jp crlf

phex:   push af
        rrca
        rrca
        rrca
        rrca
        call .d
        pop af
.d:     and 15
        add a,'0'
        cp '9'+1
        jr c,.p
        add a,7
.p:     jp putc

; ---------------------------------------------------------------- understanding the words
parse_segment:
        xor a
        ld (NNAMES),a
        ld (DTO),a
        ld (DFROM),a
        ld (DAT),a
        ld (LASTPREP),a
        ld (PRON),a
        ld (SAWALL),a
        ld hl,SEGW
        call parse_words
        ld a,(NNAMES)
        or a
        jr nz,.save
        ld a,(PRON)
        or a
        jr z,.all
        ld a,(LASTN)
        or a
        jr z,.all
        ld (NNAMES),a
        ld hl,LASTNAMES
        ld de,NAMES
        ld bc,MAXN*SPECSZ
        ldir
        ret
.all:   ld a,(SAWALL)
        or a
        ret z
        jp add_allspec
.save:  ld (LASTN),a
        ld hl,NAMES
        ld de,LASTNAMES
        ld bc,MAXN*SPECSZ
        ldir
        ret

parse_words:
        ld de,EMPTY
        ld (PREVW),de
.lp:    ld a,(hl)
        or a
        ret z
        ld (CURW),hl
        push hl
        call skipword
        ld (NEXTW),hl
        pop hl
        call parse_one
        ld hl,(CURW)
        ld (PREVW),hl
        ld hl,(NEXTW)
        jr .lp

parse_one:
        ld de,PREP_TO
        call inlist
        ld a,1
        jr z,.prep
        ld de,PREP_FROM
        call inlist
        ld a,2
        jr z,.prep
        ld de,PREP_AT
        call inlist
        ld a,3
        jr z,.prep
        ld de,PRONOUNS
        call inlist
        jr nz,.p4
        ld a,1
        ld (PRON),a
        ret
.prep:  ld (LASTPREP),a
        ret
.p4:    ld de,ALLWORDS
        call inlist
        jr nz,.p5
        ld a,1
        ld (SAWALL),a
        ret
.p5:    ld de,W_OTHER
        call streq
        jr nz,.p6
        ld hl,(NEXTW)
        ld de,DRIVEWORDS
        call inlist
        ret nz
        ld a,(CURDRV)
        or a
        ld a,2
        jr z,.oth
        ld a,1
.oth:   jp assign_drive
.p6:    ld a,(hl)               ; single letter = drive?
        call isdrvl
        jr nc,.p7
        inc hl
        ld a,(hl)
        dec hl
        or a
        jr nz,.p7
        ld a,(hl)
        cp 'I'
        ret z
        cp 'A'
        jr z,.la
        sub '@'
        jp assign_drive
.la:    call a_is_drive
        ret nz
        ld a,1
        jp assign_drive
.p7:    ld a,'='                ; REN NEW=OLD / PIP B:=X
        call strchr
        jr nz,.p8
        push de
        ld de,TMPW1
.cl:    ld a,(hl)
        cp '='
        jr z,.cle
        ld (de),a
        inc hl
        inc de
        jr .cl
.cle:   xor a
        ld (de),a
        pop hl
        inc hl
        ld de,TMPW2
        call strcpy
        ld hl,TMPW2
        call add_token
        ld hl,TMPW1
        jp add_token
.p8:    call category
        jr nz,.p9
        jp add_extspec
.p9:    call has_pat
        jr z,.name
        push hl                 ; "X:" or "X:NAME"
        inc hl
        ld a,(hl)
        pop hl
        cp ':'
        jr z,.name
        ld de,STOPWORDS
        call inlist
        ret z
.name:  jp add_token

; carry if A is a drive letter A..P
isdrvl: cp 'A'
        ccf
        ret nc
        cp 'P'+1
        ret

; Z if character A occurs in HL (DE = where); HL kept
strchr: ld c,a
        ld d,h
        ld e,l
.l:     ld a,(de)
        or a
        jr z,.n
        cp c
        ret z
        inc de
        jr .l
.n:     inc a
        ret

; Z if HL contains . * or ?
has_pat:
        push hl
.l:     ld a,(hl)
        inc hl
        or a
        jr z,.n
        cp '.'
        jr z,.y
        cp '*'
        jr z,.y
        cp '?'
        jr nz,.l
.y:     pop hl
        cp a
        ret
.n:     pop hl
        inc a
        ret

; is a lone "A" a drive?  Z = yes
a_is_drive:
        ld hl,(PREVW)           ; a lone answer "a"
        ld a,(hl)
        or a
        jr nz,.n1
        ld hl,(NEXTW)
        ld a,(hl)
        or a
        ret z
.n1:    ld hl,(NEXTW)
        ld de,DRIVEWORDS
        call inlist
        jr nz,.nodw
        ld hl,(PREVW)
        ld de,W_THE
        jp streq
.nodw:  ld hl,(NEXTW)
        ld de,ANEXT
        call inlist
        jr z,.no
        ld hl,(PREVW)
        ld de,APREV
        jp inlist
.no:    or 1
        ret

assign_drive:                   ; A = drive 1..16
        ld c,a
        ld a,(LASTPREP)
        cp 1
        jr z,.to
        cp 2
        jr z,.fr
        ld a,c
        ld (DAT),a
        ret
.to:    ld a,c
        ld (DTO),a
        ret
.fr:    ld a,c
        ld (DFROM),a
        ret

; word HL a file-kind word ("text files", "backups") ?  Z, DE = 3-letter type
category:
        ld de,CATSOLO
        call inlist
        jr nz,.need
        ld de,CATSOLO_EXT
        jr .ext
.need:  ld de,CATNEED
        call inlist
        ret nz
        ld (TMPB),a
        push hl
        ld hl,(NEXTW)
        ld de,KINDWORDS
        call inlist
        pop hl
        ret nz
        ld a,(TMPB)
        ld de,CATNEED_EXT
.ext:   ld c,a
        add a,a
        add a,c
        ld c,a
        ld b,0
        ex de,hl
        add hl,bc
        ex de,hl
        cp a
        ret

; IX = new spec (cleared), remembers whether it came after TO / AS
new_spec:
        push hl
        push bc
        ld a,(NNAMES)
        ld l,a
        inc a
        ld (NNAMES),a
        call spec_hl
        push hl
        pop ix
        ld b,SPECSZ
.z:     ld (hl),0
        inc hl
        djnz .z
        ld a,(LASTPREP)
        cp 1
        jr nz,.n
        ld (ix+S_TO),1
.n:     pop bc
        pop hl
        ret

spec_hl:                        ; L = index -> HL = NAMES + 24*L
        ld h,0
        add hl,hl
        add hl,hl
        add hl,hl
        ld b,h
        ld c,l
        add hl,hl
        add hl,bc
        ld bc,NAMES
        add hl,bc
        ret

spec_ix:                        ; A = index -> IX
        push hl
        push bc
        ld l,a
        call spec_hl
        push hl
        pop ix
        pop bc
        pop hl
        ret

add_extspec:                    ; DE = 3-letter type
        ld a,(NNAMES)
        cp MAXN
        ret nc
        call new_spec
        ld (ix+S_KIND),1
        push de
        call fill_q8
        pop hl
        ld bc,3
        ldir
        ret

add_allspec:
        ld a,(NNAMES)
        cp MAXN
        ret nc
        call new_spec
        ld (ix+S_KIND),1
        call fill_q8
        ld a,'?'
        ld (de),a
        inc de
        ld (de),a
        inc de
        ld (de),a
        ret

fill_q8:                        ; spec name = ????????, DE -> type field
        push ix
        pop de
        inc de
        inc de
        inc de
        ld b,8
        ld a,'?'
.l:     ld (de),a
        inc de
        djnz .l
        ret

; a word that should be a file name (or "B:" drive)
add_token:
        ld a,(hl)
        or a
        ret z
        ld c,0
        call isdrvl
        jr nc,.nod
        inc hl
        ld a,(hl)
        dec hl
        cp ':'
        jr nz,.nod
        ld a,(hl)
        sub '@'
        ld c,a
        inc hl
        inc hl
        ld a,(hl)
        or a
        jr nz,.nod
        ld a,c
        jp assign_drive
.nod:   push hl
        call valid_name
        pop hl
        ret nz
        ld a,(NNAMES)
        cp MAXN
        ret nc
        call new_spec
        ld (ix+S_DRV),c
        call has_pat
        jr z,.pat
        ld (ix+S_KIND),2
        push ix
        pop de
        push hl
        ld hl,S_RAW
        add hl,de
        ex de,hl
        pop hl
        ld b,8
.r:     ld a,(hl)
        or a
        jr z,.re
        ld (de),a
        inc hl
        inc de
        djnz .r
.re:    xor a
        ld (de),a
        push ix                 ; name = raw padded, type = ???
        pop hl
        ld de,S_RAW
        add hl,de
        push ix
        pop de
        inc de
        inc de
        inc de
        ld b,8
.f:     ld a,(hl)
        or a
        jr z,.sp
        inc hl
        jr .pu
.sp:    ld a,' '
.pu:    ld (de),a
        inc de
        djnz .f
        ld a,'?'
        ld (de),a
        inc de
        ld (de),a
        inc de
        ld (de),a
        ret
.pat:   ld (ix+S_KIND),0
        ; fall through

; HL = "NAME.TYP" pattern -> IX+S_FCB (11 bytes, * becomes ?)
fcb_pat:
        push ix
        pop de
        inc de
        inc de
        inc de
        push de
        ld b,11
        ld a,' '
.f:     ld (de),a
        inc de
        djnz .f
        pop de
        ld a,(hl)
        cp '.'
        jr nz,.nm
        ld b,8                  ; ".BAK" = any name
        ld a,'?'
.q:     ld (de),a
        inc de
        djnz .q
        jr .dot
.nm:    ld b,8
.n:     ld a,(hl)
        or a
        jr z,.noext
        cp '.'
        jr z,.todot
        inc hl
        inc b
        dec b
        jr z,.n
        cp '*'
        jr z,.star
        ld (de),a
        inc de
        dec b
        jr .n
.star:  ld a,'?'
.st:    ld (de),a
        inc de
        djnz .st
        jr .n
.noext: call .extpos
        ld a,'?'
        ld (de),a
        inc de
        ld (de),a
        inc de
        ld (de),a
        ret
.todot: call .extpos
.dot:   inc hl
        ld b,3
.e:     ld a,(hl)
        or a
        ret z
        inc hl
        cp '*'
        jr z,.es
        cp '.'
        jr z,.e
        ld (de),a
        inc de
        djnz .e
        ret
.es:    ld a,'?'
.esl:   ld (de),a
        inc de
        djnz .esl
        ret
.extpos:
        push ix
        pop de
        push hl
        ld hl,S_FCB+8
        add hl,de
        ex de,hl
        pop hl
        ret

; Z if HL is made only of file-name characters
valid_name:
.l:     ld a,(hl)
        inc hl
        or a
        ret z
        cp 'A'
        jr c,.nl
        cp 'Z'+1
        jr c,.l
        cp '_'
        jr z,.l
        jr .bad
.nl:    cp '0'
        jr c,.sym
        cp '9'+1
        jr c,.l
        cp ':'
        jr z,.l
        cp '?'
        jr z,.l
        jr .bad
.sym:   ld de,OKSYM
.s:     ld b,a
        ld a,(de)
        or a
        jr z,.bad
        cp b
        ld a,b
        jr z,.l
        inc de
        jr .s
.bad:   or 1
        ret
OKSYM:  db "$-_#!&.*%",0

; ---------------------------------------------------------------- finding files
set_src_copy:                   ; FROM, else (TO and AT ? AT), else current
        ld a,(DFROM)
        or a
        jr nz,set_src
        ld a,(DTO)
        or a
        jr z,set_cur
        ld a,(DAT)
        or a
        jr nz,set_src
        jr set_cur
set_src_other:
        ld a,(DAT)
        or a
        jr nz,set_src
        ld a,(DTO)
        or a
        jr nz,set_src
        ld a,(DFROM)
        or a
        jr nz,set_src
set_cur:
        ld a,(CURDRV)
        inc a
set_src:
        ld (SRCDEF),a
        ret

; NZ if drive A (1..16) exists - asks the BIOS quietly
drive_ok:
        dec a
        ld c,a
        ld e,0
        call bios_sel
        ld a,h
        or l
        push af
        ld a,(CURDRV)
        ld c,a
        ld e,1
        call bios_sel
        pop af
        ret
bios_sel:
        push ix
        push iy
        push de
        ld hl,(1)
        ld de,24
        add hl,de
        pop de
        call .jp
        pop iy
        pop ix
        ret
.jp:    jp (hl)

; all specs -> MATCH list.  C = a drive does not exist (already said)
resolve:
        xor a
        ld (NMATCH),a
        ld a,(NNAMES)
        or a
        ret z
        ld b,a
        ld ix,NAMES
.l:     push bc
        ld a,(SKIPCAT)
        or a
        jr z,.do
        ld a,(ix+S_KIND)
        cp 1
        jr z,.nx
.do:    ld a,(ix+S_DRV)
        or a
        jr nz,.hd
        ld a,(SRCDEF)
.hd:    ld (SCAND),a
        call drive_ok
        jr nz,.ok
        pop bc
        ld a,(SCAND)
        jp no_drive
.ok:    call collect_spec
.nx:    ld de,SPECSZ
        add ix,de
        pop bc
        djnz .l
        or a
        ret

no_drive:                       ; A = drive 1..16
        push af
        ld hl,M_NODRV
        call puts
        pop af
        call pdrv
        ld hl,M_DOTNL
        call puts
        scf
        ret

collect_spec:                   ; IX spec, SCAND drive
        ld a,(NMATCH)
        ld (NM0),a
        ld a,(ix+S_KIND)
        cp 2
        jr z,.bare
        call .tpat
        jp scan
.bare:  push ix
        pop hl
        ld de,S_RAW
        add hl,de
        ld de,TSUB
        call strcpy
        ld hl,TSUB
        ld c,0
.ln:    ld a,(hl)
        or a
        jr z,.lnd
        inc hl
        inc c
        jr .ln
.lnd:   ld a,c
        ld (TSUBLEN),a
        dec hl
        ld a,(hl)
        cp 'S'
        ld a,0
        jr nz,.ns
        ld a,c
        cp 2
        ld a,0
        jr c,.ns
        inc a
.ns:    ld (ENDS),a
        ld a,(FINDMODE)
        or a
        jr nz,.sub
        call .tpat              ; 1) NAME.*
        call scan
        call .got
        ret nz
        ld a,(ENDS)             ; 2) LETTERS -> LETTER.*
        or a
        jr z,.sub
        ld a,(TSUBLEN)
        ld e,a
        ld d,0
        ld hl,TPAT-1
        add hl,de
        ld (hl),' '
        call scan
        call .got
        ret nz
.sub:   ld a,1                  ; 3) name contains the word
        ld (TMODE),a
        call scan
        call .got
        ret nz
        ld a,(ENDS)
        or a
        ret z
        ld hl,TSUBLEN
        dec (hl)
        call scan
        ret
.got:   ld a,(NM0)
        ld c,a
        ld a,(NMATCH)
        cp c
        ret
.tpat:  push ix
        pop hl
        ld de,S_FCB
        add hl,de
        ld de,TPAT
        ld bc,11
        ldir
        xor a
        ld (TMODE),a
        ret

; walk the directory of SCAND, keep entries that pass test_cand
scan:   ld de,DMA
        ld c,26
        call bdos
        ld hl,SFCB
        ld a,(SCAND)
        ld (hl),a
        inc hl
        ld b,11
        ld a,'?'
.q:     ld (hl),a
        inc hl
        djnz .q
        ld b,24
        xor a
.z:     ld (hl),a
        inc hl
        djnz .z
        ld c,17
.nx:    ld de,SFCB
        call bdos
        cp 0FFh
        ret z
        add a,a
        add a,a
        add a,a
        add a,a
        add a,a
        ld l,a
        ld h,0
        ld de,DMA
        add hl,de
        ld a,(CURUSR)
        cp (hl)
        jr nz,.cont
        inc hl
        ld de,CAND
        ld b,11
.cp:    ld a,(hl)
        and 7Fh
        ld (de),a
        inc hl
        inc de
        djnz .cp
        call test_cand
        call z,add_match
.cont:  ld c,18
        jr .nx

test_cand:
        ld a,(TMODE)
        or a
        jr nz,.sub
        ld hl,TPAT
        ld de,CAND
        ld b,11
.l:     ld a,(hl)
        cp '?'
        jr z,.ok
        ex de,hl
        cp (hl)
        ex de,hl
        ret nz
.ok:    inc hl
        inc de
        djnz .l
        xor a
        ret
.sub:   ld a,(TSUBLEN)
        ld c,a
        ld a,9
        sub c
        jr z,.no
        jr c,.no
        ld b,a
        ld hl,CAND
.pos:   push hl
        push bc
        ld de,TSUB
        ld b,c
.c:     ld a,(de)
        cp (hl)
        jr nz,.nm
        inc hl
        inc de
        djnz .c
        pop bc
        pop hl
        xor a
        ret
.nm:    pop bc
        pop hl
        inc hl
        djnz .pos
.no:    or 1
        ret

add_match:                      ; SCAND + CAND, no doubles
        ld a,(NMATCH)
        cp MAXM
        ret nc
        or a
        jr z,.add
        ld b,a
        ld hl,MATCH
.d:     push hl
        push bc
        ld a,(SCAND)
        cp (hl)
        jr nz,.dn
        inc hl
        ld de,CAND
        ld b,11
.dc:    ld a,(de)
        cp (hl)
        jr nz,.dn
        inc hl
        inc de
        djnz .dc
        pop bc
        pop hl
        ret
.dn:    pop bc
        pop hl
        ld de,12
        add hl,de
        djnz .d
.add:   ld a,(NMATCH)
        call match_hl
        ld a,(SCAND)
        ld (hl),a
        inc hl
        ex de,hl
        ld hl,CAND
        ld bc,11
        ldir
        ld hl,NMATCH
        inc (hl)
        ret

match_hl:                       ; A = index -> HL = MATCH + 12*A
        ld l,a
        ld h,0
        add hl,hl
        add hl,hl
        ld d,h
        ld e,l
        add hl,hl
        add hl,de
        ld de,MATCH
        add hl,de
        ret

; ask for missing file names. HL = question. C = still none
need_names:
        ld a,(NNAMES)
        or a
        ret nz
        call ask_line
        call parse_words
        ld a,(NNAMES)
        or a
        ret nz
        ld a,(SAWALL)
        or a
        jr z,.none
        call add_allspec
        or a
        ret
.none:  ld hl,M_NEVERMIND
        call puts
        scf
        ret

ask_line:
        call puts
        ld de,LBUF2
        ld a,60
        ld (de),a
        ld c,10
        call bdos
        call crlf
        ld a,(LBUF2+1)
        ld l,a
        ld h,0
        ld de,LBUF2+2
        add hl,de
        ld (hl),0
        ld hl,LBUF2+2
        ld de,WORDS2
        call tokenize
        ld hl,WORDS2
        ret

say_nomatch:
        ld hl,M_CANTFIND
        call puts
        ld ix,NAMES
        call pspec
        ld hl,M_DOTNL
        jp puts

pspec:                          ; print a spec the way the user said it
        ld a,(ix+S_DRV)
        or a
        call nz,pdrv
        ld a,(ix+S_KIND)
        cp 2
        jr nz,.p
        push ix
        pop hl
        ld de,S_RAW
        add hl,de
        jp puts
.p:     push ix
        pop hl
        ld de,S_FCB
        add hl,de
        jp pname

; ---------------------------------------------------------------- commands
cmd_unknown:
        ld a,C_UNK
        jr cmd_chat0
cmd_chat:
        ld a,(TOPI)
cmd_chat0:
        call reply
        ret

; print one answer of class A, picked at random
reply:  add a,a
        ld l,a
        ld h,0
        ld de,REPTAB
        add hl,de
        ld a,(hl)
        inc hl
        ld h,(hl)
        ld l,a
        or h
        ret z
        ld b,(hl)
        inc hl
        push hl
        push bc
        call rand
        pop bc
.m:     cp b
        jr c,.ok
        sub b
        jr .m
.ok:    pop hl
        call nthstr
        push hl
        ld hl,M_2SP
        call puts
        pop hl
.p:     ld a,(hl)
        or a
        jp z,crlf
        inc hl
        cp 4
        jr nc,.ch
        push hl
        call special
        pop hl
        jr .p
.ch:    call putc
        jr .p

special:                        ; 1 dice, 2 number 1-10, 3 heads/tails
        cp 3
        jr z,.coin
        ld b,6
        cp 1
        jr z,.n
        ld b,10
.n:     push bc
        call rand
        pop bc
.m:     cp b
        jr c,.o
        sub b
        jr .m
.o:     inc a
        jp pdec
.coin:  call rand
        rra
        ld hl,M_HEADS
        jp c,puts
        ld hl,M_TAILS
        jp puts

; 16-bit xorshift; the seed lives just under the CCP so it survives between runs
rand:   ld hl,(SEED)
        ld a,h
        rra
        ld a,l
        rra
        xor h
        ld h,a
        ld a,l
        rra
        ld a,h
        rra
        xor l
        ld l,a
        xor h
        ld h,a
        ld (SEED),hl
        ex de,hl
        ld hl,(SEEDP)
        ld (hl),e
        inc hl
        ld (hl),d
        ld a,d
        ret

cmd_clear:
        ld hl,M_CLS
        jp puts

cmd_help:
        ld hl,M_HELP
        jp puts

cmd_quit:
        ld a,C_QUIT
        call reply
leave:  ld sp,(OLDSP)           ; back to the A> prompt without a restart
        ret

cmd_list:
        call set_src_other
        ld a,(NNAMES)
        or a
        call z,add_allspec
        xor a
        ld (FINDMODE),a
        ld (SKIPCAT),a
        call resolve
        ret c
        ld a,(NMATCH)
        or a
        jr nz,.some
        ld hl,M_NOFILES
        call puts
        ld a,(SCAND)
        call pdrv
        ld hl,M_DOTNL
        jp puts
.some:  ld hl,M_2SP
        call puts
        ld a,(NMATCH)
        call pfiles
        ld hl,M_ON
        call puts
        ld a,(MATCH)
        call pdrv
        call crlf
        xor a
        jp pcols

cmd_find:
        ld a,(NNAMES)           ; nothing named to look for: just list
        or a
        jp z,cmd_list
        ld a,1
        ld (FINDMODE),a
        xor a
        ld (NMATCH),a
        ld a,(NNAMES)
        ld b,a
        ld ix,NAMES
.sp:    push bc
        ld a,(ix+S_DRV)
        or a
        jr z,.alld
        ld (SCAND),a
        call drive_ok
        call nz,collect_spec
        jr .nx
.alld:  ld a,1
.dl:    ld (SCAND),a
        call drive_ok
        call nz,collect_spec
        ld a,(SCAND)
        inc a
        cp 17
        jr c,.dl
.nx:    ld de,SPECSZ
        add ix,de
        pop bc
        djnz .sp
        ld a,(NMATCH)
        or a
        jp z,say_nomatch
        ld a,1
        call pcols
        ld hl,M_FOUND
        call puts
        ld a,(NMATCH)
        call pfiles
        ld hl,M_DOTNL
        jp puts

cmd_show:
        ld hl,M_ASKSHOW
        call need_names
        ret c
        call set_src_other
        xor a
        ld (FINDMODE),a
        ld (SKIPCAT),a
        call resolve
        ret c
        ld a,(NMATCH)
        or a
        jp z,say_nomatch
        ld hl,MATCH
        call is_prog
        jr nz,.text
        ld hl,M_ISPROG
        call ask_yn
        ret nz
        ld hl,MATCH
        jp run_entry
.text:  ld hl,MATCH
        call type_file
        ld a,(NMATCH)
        cp 2
        ret c
        ld hl,M_ANDMORE1
        call puts
        ld a,(NMATCH)
        dec a
        call pdec
        ld hl,M_ANDMORE2
        jp puts

; Z if entry HL is a .COM file
is_prog:
        ld de,9
        add hl,de
        ld de,T_COM
        ld b,3
.l:     ld a,(de)
        cp (hl)
        ret nz
        inc hl
        inc de
        djnz .l
        ret

is_bas: ld de,9
        add hl,de
        ld de,T_BAS
        ld b,3
        jr is_prog.l

type_file:
        ld de,FCB1
        call setfcb
        ld de,FCB1
        ld c,15
        call bdos
        inc a
        jr nz,.ok
        ld hl,M_CANTOPEN
        jp puts
.ok:    xor a
        ld (LINES),a
.rec:   ld de,DMA
        ld c,26
        call bdos
        ld de,FCB1
        ld c,20
        call bdos
        or a
        jr nz,.eof
        ld hl,DMA
        ld b,128
.ch:    ld a,(hl)
        cp 1Ah
        jr z,.eof
        call putc
        cp 10
        jr nz,.nx
        push hl
        push bc
        ld hl,LINES
        inc (hl)
        ld a,(hl)
        cp 22
        jr c,.nl
        ld (hl),0
        ld hl,M_MORE
        call puts
        ld c,1
        call bdos
        call upcase
        push af
        ld hl,M_UNMORE
        call puts
        pop af
        cp 'Q'
        jr nz,.nl
        pop bc
        pop hl
        ret
.nl:    pop bc
        pop hl
.nx:    inc hl
        djnz .ch
        jr .rec
.eof:   jp crlf

; ---- copy and move
cmd_move:
        ld a,1
        ld hl,M_ASKMOVE
        jr copymove
cmd_copy:
        xor a
        ld hl,M_ASKCOPY
copymove:
        ld (MOVEF),a
        call need_names
        ret c
        xor a
        ld (DMODE),a
        ld a,(NNAMES)           ; "copy X to Y" / "copy X as Y": last name is the new name
        cp 2
        jr c,.nodn
        dec a
        call spec_ix
        ld a,(ix+S_TO)
        or a
        jr z,.nodn
        ld a,(ix+S_KIND)
        cp 1
        jr z,.nodn
        or a
        jr nz,.dn
        call spec_hasq
        jr z,.nodn
.dn:    ld (DESTIX),ix
        ld a,1
        ld (DMODE),a
        ld hl,NNAMES
        dec (hl)
.nodn:  call set_src_copy
        xor a
        ld (FINDMODE),a
        ld (SKIPCAT),a
        call resolve
        ret c
        ld a,(NMATCH)
        or a
        jp z,say_nomatch
        ld a,(DMODE)
        or a
        jr nz,.named
        ld a,(DTO)
        or a
        jr nz,.dd
        ld a,(DAT)
        or a
        jr nz,.dd
        ld a,(MOVEF)            ; one file, no place given: make NAME.BAK
        or a
        jr nz,.askd
        ld a,(NMATCH)
        cp 1
        jr nz,.askd
        ld a,2
        ld (DMODE),a
        jr .go
.askd:  ld a,1
        ld (LASTPREP),a
        ld hl,M_WHICHDRV
        call ask_line
        call parse_words
        ld a,(DTO)
        or a
        jr nz,.dd
        ld hl,M_NEVERMIND
        jp puts
.dd:    ld (DDRV),a
        call drive_ok
        jr nz,.go
        ld a,(DDRV)
        jp no_drive
.named: ld a,(NMATCH)
        cp 2
        jr c,.go
        ld hl,M_ONENAME
        jp puts
.go:    ld a,(MOVEF)
        or a
        jr z,.run
        ld a,1
        call pcols
        ld hl,M_MOVEQ1
        call puts
        ld a,(NMATCH)
        call pfiles
        ld hl,M_Q
        call ask_yn
        jr z,.run
        ld hl,M_NOTHING
        jp puts
.run:   xor a
        ld (DONE),a
        ld (IDX),a
.each:  ld a,(IDX)
        call match_hl
        push hl
        ld de,FCB1
        call setfcb
        pop hl
        call make_dest
        ld hl,FCB1              ; same file?
        ld de,FCB2
        ld b,12
.sc:    ld a,(de)
        cp (hl)
        jr nz,.diff
        inc hl
        inc de
        djnz .sc
        ld hl,M_2SP
        call puts
        ld hl,FCB1
        call pfcb
        ld hl,M_ALREADY
        call puts
        jr .next
.diff:  ld hl,M_2SP
        call puts
        ld hl,FCB1
        call pfcb
        ld a,15
        call pad
        ld hl,M_ARROW
        call puts
        ld hl,FCB2
        call pfcb
        ld a,15
        call pad
        call copy_file
        or a
        jr nz,.res
        ld a,(MOVEF)
        or a
        jr z,.ok
        call fcb1_clear
        ld de,FCB1
        ld c,19
        call bdos
.ok:    ld hl,DONE
        inc (hl)
        xor a
.res:   ld hl,RESULTS
        call nthstr
        call puts
.next:  ld hl,IDX
        inc (hl)
        ld a,(NMATCH)
        cp (hl)
        jp nz,.each
        ld hl,M_2SP
        call puts
        ld a,(DONE)
        call pfiles
        ld hl,M_COPIED
        ld a,(MOVEF)
        or a
        jr z,.pr
        ld hl,M_MOVED
.pr:    jp puts

; FCB2 = where FCB1 goes (DMODE 0 = drive DDRV, 1 = new name, 2 = .BAK)
make_dest:
        ld hl,FCB1
        ld de,FCB2
        ld bc,12
        ldir
        ld a,(DMODE)
        or a
        jr nz,.m1
        ld a,(DDRV)
        ld (FCB2),a
        jr .clr
.m1:    cp 2
        jr nz,.m2
        ld hl,T_BAK
        ld de,FCB2+9
        ld bc,3
        ldir
        jr .clr
.m2:    ld ix,(DESTIX)
        ld a,(ix+S_DRV)
        or a
        jr nz,.hd
        ld a,(DTO)
        or a
        jr z,.nd
.hd:    ld (FCB2),a
.nd:    call newname
.clr:   ld hl,FCB2
        jp fcb_clear

; FCB2 name from spec IX (a bare word keeps the old type)
newname:
        push ix
        pop hl
        ld de,S_FCB
        add hl,de
        ld de,FCB2+1
        ld bc,8
        ldir
        ld a,(ix+S_KIND)
        cp 2
        ret z
        ld bc,3
        ldir
        ret

; Z if the spec's file name has a wildcard
spec_hasq:
        push ix
        pop hl
        ld de,S_FCB
        add hl,de
        ld b,11
.l:     ld a,(hl)
        cp '?'
        ret z
        inc hl
        djnz .l
        or 1
        ret

; copy FCB1 -> FCB2.  A: 0 ok, 1 skipped, 2 disk full, 3 can't read
copy_file:
        call fcb1_clear
        ld de,FCB1
        ld c,15
        call bdos
        inc a
        ld a,3
        ret z
        ld hl,FCB2
        ld de,FCBT
        ld bc,36
        ldir
        ld de,FCBT
        ld c,15
        call bdos
        inc a
        jr z,.make
        ld hl,M_REPLACE
        call ask_yn
        ld a,1
        ret nz
        ld hl,M_2SP3
        call puts
        ld de,FCB2
        ld c,19
        call bdos
.make:  ld hl,FCB2
        call fcb_clear
        ld de,FCB2
        ld c,22
        call bdos
        inc a
        ld a,2
        ret z
.loop:  ld hl,BIGBUF
        ld (BPTR),hl
        xor a
        ld (NR),a
        ld (EOFF),a
.rd:    ld de,(BPTR)
        ld c,26
        call bdos
        ld de,FCB1
        ld c,20
        call bdos
        or a
        jr nz,.eof
        ld hl,(BPTR)
        ld de,128
        add hl,de
        ld (BPTR),hl
        ld hl,NR
        inc (hl)
        ld a,(hl)
        cp NREC
        jr c,.rd
        jr .wr
.eof:   ld a,1
        ld (EOFF),a
.wr:    ld a,(NR)
        or a
        jr z,.wd
        ld hl,BIGBUF
        ld (BPTR),hl
.w:     ld de,(BPTR)
        ld c,26
        call bdos
        ld de,FCB2
        ld c,21
        call bdos
        or a
        jr nz,.full
        ld hl,(BPTR)
        ld de,128
        add hl,de
        ld (BPTR),hl
        ld hl,NR
        dec (hl)
        jr nz,.w
.wd:    ld a,(EOFF)
        or a
        jr z,.loop
        ld de,FCB2
        ld c,16
        call bdos
        call dma80
        xor a
        ret
.full:  ld de,FCB2
        ld c,16
        call bdos
        ld de,FCB2
        ld c,19
        call bdos
        call dma80
        ld a,2
        ret

dma80:  ld de,DMA
        ld c,26
        jp bdos

; ---- rename
cmd_rename:
        ld hl,M_ASKREN
        call need_names
        ret c
        ld a,(NNAMES)
        cp 2
        jr nc,.two
        ld hl,M_NEWNAME
        call puts
        ld ix,NAMES
        call pspec
        ld a,1
        ld (LASTPREP),a
        ld hl,M_QSP
        call ask_line
        call parse_words
        ld a,(NNAMES)
        cp 2
        jr nc,.two
        ld hl,M_NEVERMIND
        jp puts
.two:   dec a
        call spec_ix
        ld (DESTIX),ix
        ld a,(ix+S_KIND)
        cp 2
        jr z,.nq
        call spec_hasq
        jr nz,.nq
        ld hl,M_NOWILD
        jp puts
.nq:    ld a,1
        ld (NNAMES),a
        call set_src_other
        xor a
        ld (FINDMODE),a
        ld (SKIPCAT),a
        call resolve
        ret c
        ld a,(NMATCH)
        or a
        jp z,say_nomatch
        cp 2
        jr c,.one
        ld hl,M_JUSTONE
        jp puts
.one:   ld hl,MATCH
        ld de,FCB1
        call setfcb
        ld hl,FCB1
        ld de,FCB2
        ld bc,12
        ldir
        ld ix,(DESTIX)
        call newname
        ld hl,FCB2
        call fcb_clear
        ld hl,FCB2
        ld de,FCBT
        ld bc,36
        ldir
        ld de,FCBT
        ld c,15
        call bdos
        inc a
        jr z,.free
        ld hl,M_2SP
        call puts
        ld hl,FCB2
        call pfcb
        ld hl,M_EXISTS
        jp puts
.free:  ld hl,FCB1
        ld de,RFCB
        ld bc,16
        ldir
        xor a
        ld (de),a
        inc de
        ld hl,FCB2+1
        ld bc,11
        ldir
        ld de,RFCB
        ld c,23
        call bdos
        inc a
        jr nz,.done
        ld hl,M_CANTOPEN
        jp puts
.done:  ld hl,M_2SP
        call puts
        ld hl,FCB1
        call pfcb
        ld hl,M_ISNOW
        call puts
        ld hl,FCB2
        call pfcb
        ld hl,M_DOTNL
        jp puts

; ---- erase
cmd_erase:
        ld hl,M_ASKERA
        call need_names
        ret c
        call set_src_other
        xor a
        ld (FINDMODE),a
        ld (SKIPCAT),a
        call resolve
        ret c
        ld a,(NMATCH)
        or a
        jp z,say_nomatch
        ld a,1
        call pcols
        ld hl,M_ERAQ
        call puts
        ld a,(NMATCH)
        call pfiles
        ld hl,M_Q
        call ask_yn
        jr z,.go
        ld hl,M_NOTHING
        jp puts
.go:    xor a
        ld (IDX),a
.l:     ld a,(IDX)
        call match_hl
        ld de,FCB1
        call setfcb
        ld de,FCB1
        ld c,19
        call bdos
        ld hl,IDX
        inc (hl)
        ld a,(NMATCH)
        cp (hl)
        jr nz,.l
        ld hl,M_2SP
        call puts
        ld a,(NMATCH)
        call pfiles
        ld hl,M_ERASED
        jp puts

; ---- run
cmd_run:
        ld hl,M_ASKRUN
        call need_names
        ret c
        call set_src_other
        xor a
        ld (FINDMODE),a
        ld a,1                  ; first the names, then "basic programs" etc.
        ld (SKIPCAT),a
        call resolve
        ret c
        call pick_prog
        jr z,.got
        xor a
        ld (SKIPCAT),a
        call resolve
        ret c
        call pick_prog
        jr z,.got
        ld a,(NMATCH)           ; found something, but not a program: offer to show it
        or a
        jr z,.none
        ld hl,M_2SP
        call puts
        ld hl,MATCH
        call pentry
        ld hl,M_NOTPROG
        call ask_yn
        ret nz
        ld hl,MATCH
        jp type_file
.none:  ld hl,M_NOPROG
        call puts
        ld ix,NAMES
        call pspec
        ld hl,M_DOTNL
        jp puts
.got:   ; fall into run_entry with HL

; HL = match entry of a .COM or .BAS file: write $$$.SUB and leave
run_entry:
        ld (RUNENT),hl
        push hl
        call is_bas
        pop hl
        ld de,CMDBUF+1
        jr nz,.com
        push hl                 ; BASIC: needs MBASIC.COM
        call find_mbasic
        pop hl
        jr z,.mb
        ld hl,M_NOMBASIC
        jp puts
.mb:    ld de,CMDBUF+1
        ld a,(MBDRV)
        add a,'@'
        ld (de),a
        inc de
        ld a,':'
        ld (de),a
        inc de
        push hl
        ld hl,W_MBASIC
        call strcpy
        dec de
        ld a,' '
        ld (de),a
        inc de
        pop hl
.com:   ld a,(hl)               ; D:NAME
        add a,'@'
        ld (de),a
        inc de
        ld a,':'
        ld (de),a
        inc de
        inc hl
        ld b,8
.n:     ld a,(hl)
        inc hl
        cp ' '
        jr z,.ns
        ld (de),a
        inc de
.ns:    djnz .n
        ld hl,CMDBUF+1
        ex de,hl
        or a
        sbc hl,de
        ld a,l
        ld (CMDBUF),a
        ; second line: TEST09 + what was left of the sentence
        ld hl,W_SELF
        ld de,TAILBUF+1
        call strcpy
        dec de
        ld hl,(WPTR)
.rw:    ld a,(hl)
        or a
        jr z,.rwe
        push hl
        ld hl,TAILBUF+110
        or a
        sbc hl,de
        pop hl
        jr c,.rwe
        ld a,' '
        ld (de),a
        inc de
        call strcpy
        dec de
        jr .rw
.rwe:   ld hl,TAILBUF+1
        ex de,hl
        or a
        sbc hl,de
        ld a,l
        ld (TAILBUF),a
        ; $$$.SUB on A: (last record runs first)
        ld hl,SUBFCB0
        ld de,FCBT
        ld bc,12
        ldir
        ld hl,FCBT
        call fcb_clear
        ld de,FCBT
        ld c,19
        call bdos
        ld de,FCBT
        ld c,22
        call bdos
        inc a
        jr z,.fail
        ld a,(ONESHOT)          ; one-shot and nothing left: just go back to CP/M afterwards
        or a
        jr z,.back
        ld a,(TAILBUF)
        cp 4
        jr c,.noback
.back:  ld hl,TAILBUF
        call subrec
        jr nz,.fail
.noback:
        ld hl,CMDBUF
        call subrec
        jr nz,.fail
        ld de,FCBT
        ld c,16
        call bdos
        ld hl,M_START
        call puts
        ld hl,(RUNENT)
        call pentry
        ld hl,M_DOTS
        call puts
        jp 0
.fail:  ld hl,M_SUBFAIL
        jp puts

subrec:                         ; write one 128-byte record from HL (length-prefixed)
        push hl
        ld hl,RECBUF
        ld b,128
.z:     ld (hl),0
        inc hl
        djnz .z
        pop hl
        ld c,(hl)
        ld b,0
        inc bc
        ld de,RECBUF
        ldir
        ld de,RECBUF
        ld c,26
        call bdos
        ld de,FCBT
        ld c,21
        call bdos
        push af
        call dma80
        pop af
        or a
        ret

; Z: HL = first .COM in MATCH, else first .BAS
pick_prog:
        ld a,(NMATCH)
        or a
        jr z,.no
        ld c,0
.l:     ld a,c
        call match_hl
        push hl
        push bc
        call is_prog
        pop bc
        pop hl
        ret z
        inc c
        ld a,(NMATCH)
        cp c
        jr nz,.l
        ld c,0
.b:     ld a,c
        call match_hl
        push hl
        push bc
        call is_bas
        pop bc
        pop hl
        ret z
        inc c
        ld a,(NMATCH)
        cp c
        jr nz,.b
.no:    or 1
        ret

find_mbasic:                    ; Z, MBDRV = drive of MBASIC.COM (current, then A:)
        ld hl,MBPAT
        ld de,TPAT
        ld bc,11
        ldir
        xor a
        ld (TMODE),a
        ld a,(NMATCH)
        push af
        ld a,(CURDRV)
        inc a
        call .try
        jr z,.yes
        ld a,1
        call .try
.yes:   pop bc
        push af
        ld a,b
        ld (NMATCH),a
        pop af
        ret
.try:   ld (SCAND),a
        ld (MBDRV),a
        ld a,(NMATCH)
        ld c,a
        push bc
        ld a,MAXM-1             ; room for one test entry
        ld (NMATCH),a
        call scan
        pop bc
        ld a,(NMATCH)
        cp MAXM
        ld a,c
        ld (NMATCH),a
        ret

; ---------------------------------------------------------------- FCB helpers
setfcb:                         ; HL = match entry -> DE = FCB (cleared)
        push de
        ld bc,12
        ldir
        pop hl
fcb_clear:                      ; zero bytes 12..35 of FCB HL
        ld de,12
        add hl,de
        ld b,24
.z:     ld (hl),0
        inc hl
        djnz .z
        ret
fcb1_clear:
        ld hl,FCB1
        jr fcb_clear

; ---------------------------------------------------------------- output
bdos:   push ix
        push iy
        call BDOS
        pop iy
        pop ix
        ret

putc:   push af
        push bc
        push de
        push hl
        ld e,a
        ld c,2
        call bdos
        pop hl
        pop de
        pop bc
        pop af
        ret

puts:   ld a,(hl)
        or a
        ret z
        call putc
        inc hl
        jr puts

crlf:   ld a,13
        call putc
        ld a,10
        jp putc

pdrv:   add a,'@'               ; A = 1..16 -> "B:"
        call putc
        ld a,':'
        jp putc

; HL -> 11 name bytes, prints NAME.TYP ; C = chars printed
pname:  ld c,0
        ld b,8
.n:     ld a,(hl)
        inc hl
        cp ' '
        jr z,.ns
        call putc
        inc c
.ns:    djnz .n
        ld a,(hl)
        cp ' '
        ret z
        ld a,'.'
        call putc
        inc c
        ld b,3
.e:     ld a,(hl)
        inc hl
        cp ' '
        jr z,.es
        call putc
        inc c
.es:    djnz .e
        ret

pentry:                         ; HL -> drive + name ; C = chars
pfcb:   ld a,(hl)
        inc hl
        call pdrv
        call pname
        inc c
        inc c
        ret

; print the MATCH list in columns. A = 1: with drive
pcols:  ld (WITHD),a
        xor a
        ld (IDX),a
        ld (COL),a
.l:     ld a,(COL)
        or a
        jr nz,.nc
        ld hl,M_2SP
        call puts
.nc:    ld a,(IDX)
        call match_hl
        ld a,(WITHD)
        or a
        jr z,.nd
        call pentry
        ld a,16
        jr .pad
.nd:    inc hl
        call pname
        ld a,14
.pad:   sub c
        ld b,a
.sp:    ld a,' '
        call putc
        djnz .sp
        ld hl,COL
        inc (hl)
        ld a,(hl)
        cp 4
        jr c,.nx
        ld (hl),0
        call crlf
.nx:    ld hl,IDX
        inc (hl)
        ld a,(NMATCH)
        cp (hl)
        jr nz,.l
        ld a,(COL)
        or a
        call nz,crlf
        ret

pad:    sub c                   ; spaces up to column A (C = printed)
        ret c
        ret z
        ld b,a
.l:     ld a,' '
        call putc
        djnz .l
        ret

pdec:   ld e,0                  ; A = 0..255
        ld b,100
        call .d
        ld b,10
        call .d
        add a,'0'
        jp putc
.d:     ld c,'0'
.l:     cp b
        jr c,.o
        sub b
        inc c
        jr .l
.o:     ld d,a
        ld a,c
        cp '0'
        jr nz,.pr
        ld a,e
        or a
        ld a,d
        ret z
        ld a,'0'
.pr:    call putc
        ld e,1
        ld a,d
        ret

pfiles: push af                 ; "N file" / "N files"
        call pdec
        ld hl,M_FILE
        call puts
        pop af
        cp 1
        ret z
        ld a,'s'
        jp putc

; HL = question; Z = yes
ask_yn: call puts
        ld hl,M_YN
.ask:   call puts
        ld de,YNBUF
        ld a,8
        ld (de),a
        ld c,10
        call bdos
        call crlf
        ld hl,M_YORN
        ld a,(YNBUF+1)
        or a
        jr z,.ask
        ld a,(YNBUF+2)
        call upcase
        cp 'Y'
        ret z
        cp 'N'
        jr nz,.ask
        or a
        ret

; ---------------------------------------------------------------- words
W_THEN: db "THEN",0
W_AND:  db "AND",0
W_AFTER: db "AFTER",0
W_THAT: db "THAT",0
W_THE:  db "THE",0
W_OTHER: db "OTHER",0
W_MBASIC: db "MBASIC",0
W_SELF: db "AAA",0
W_AAA:  db "AAA",0
EMPTY:  db 0
VERBS:  db "LIST",0,"FIND",0,"SHOW",0,"TYPE",0,"DISPLAY",0,"COPY",0,"RENAME",0,"ERASE",0
        db "DELETE",0,"REMOVE",0,"MOVE",0,"RUN",0,"START",0,"PLAY",0,"LAUNCH",0,"OPEN",0
        db "PRINT",0,"SEARCH",0,"LOOK",0,"DIR",0,"ERA",0,"REN",0,"PUT",0,"TRANSFER",0
        db "QUIT",0,"EXIT",0,"READ",0,"BACK",0,"MAKE",0,"GET",0,"LOAD",0,"EXECUTE",0,0
PREP_TO: db "TO",0,"ONTO",0,"INTO",0,"OVER",0,"AS",0,0
PREP_FROM: db "FROM",0,"OFF",0,0
PREP_AT: db "ON",0,"IN",0,"OF",0,"AT",0,0
PRONOUNS: db "IT",0,"THEM",0,"THAT",0,"THOSE",0,"THESE",0,0
ALLWORDS: db "ALL",0,"EVERY",0,"EVERYTHING",0,0
DRIVEWORDS: db "DRIVE",0,"DISK",0,"FLOPPY",0,"DISKETTE",0,"ONE",0,0
APREV:  db "TO",0,"ONTO",0,"INTO",0,"OVER",0,"FROM",0,"OFF",0,"ON",0,"IN",0,"AT",0
        db "DRIVE",0,"DISK",0,"FLOPPY",0,"DIR",0,"LS",0,"CATALOG",0,"OF",0,0
ANEXT:  db "FILE",0,"FILES",0,"COPY",0,"BACKUP",0,"PROGRAM",0,"GAME",0,"NEW",0,"LIST",0
        db "FEW",0,"SPARE",0,"NAME",0,"LOT",0,0
CATSOLO: db "DOCUMENTS",0,"DOCS",0,"BACKUPS",0,"PROGRAMS",0,"TEXTS",0,0
CATSOLO_EXT: db "DOCDOCBAKCOMTXT"
CATNEED: db "TEXT",0,"TXT",0,"BASIC",0,"BAS",0,"DATA",0,"DAT",0,"TEMP",0,"ASM",0
        db "ASSEMBLY",0,"COM",0,"DOC",0,"SUB",0,"BAK",0,"BACKUP",0,0
CATNEED_EXT: db "TXTTXTBASBASDATDAT$$$ASMASMCOMDOCSUBBAKBAK"
KINDWORDS: db "FILE",0,"FILES",0,"PROGRAM",0,"PROGRAMS",0,"GAME",0,"GAMES",0,"ONES",0
        db "DOCUMENTS",0,"COPIES",0,0
NEARCMDS:
        db "DIR",0,C_LIST,"LS",0,C_LIST,"LIST",0,C_LIST,"TYPE",0,C_SHOW,"SHOW",0,C_SHOW,"ERA",0,C_ERA
        db "ERASE",0,C_ERA,"DELETE",0,C_ERA,"REN",0,C_REN,"RENAME",0,C_REN,"COPY",0,C_COPY
        db "MOVE",0,C_MOVE,"FIND",0,C_FIND,"CLS",0,C_CLEAR,"CLEAR",0,C_CLEAR,"HELP",0,C_HELP
        db "BYE",0,C_QUIT,"QUIT",0,C_QUIT,"EXIT",0,C_QUIT,"GOODBYE",0,C_QUIT,"LEAVE",0,C_QUIT
        db "STOP",0,C_QUIT,"END",0,C_QUIT,"CLOSE",0,C_QUIT,"DONE",0,C_QUIT,"CYA",0,C_QUIT
        db "FINISH",0,C_QUIT,"HELLO",0,C_GREET,"HI",0,C_GREET,"HEY",0,C_GREET,"MENU",0,C_HELP
        db "COMMANDS",0,C_HELP,"EXAMPLES",0,C_HELP,"MANUAL",0,C_HELP,"INSTRUCTIONS",0,C_HELP,0
T_COM:  db "COM"
T_BAS:  db "BAS"
T_BAK:  db "BAK"
MBPAT:  db "MBASIC  COM"
SUBFCB0: db 1,"$$$     SUB"

PHRASES: db "list the files",0,"find a file",0,"show a file",0,"copy files",0
        db "rename a file",0,"erase files",0,"move files",0,"run a program",0
        db "see the help",0,"quit",0,0,"clear the screen",0
RESULTS: db "done",13,10,0,"kept the old one",13,10,0,"disk full",13,10,0,"can't read it",13,10,0

M_BANNER:
        db 13,10,"AAA  plain-English commands for CP/M",13,10
        db "Z80 / 2-bit neural net, 1024 x 64 x 66",13,10,13,10
        db "Say what you want, or just talk.  HELP shows examples, BYE leaves.",13,10,0
M_PROMPT: db 13,10,">> ",0
M_HELP: db 13,10,"  At the A> prompt put AAA in front:  AAA copy my text files to b",13,10
        db "  AAA alone starts a conversation.  Say it in plain English, for example:",13,10,13,10
        db "    what's on drive b             find startrek",13,10
        db "    show me readme.txt            copy my text files to b",13,10
        db "    rename notes.txt to old.txt   get rid of the backups",13,10
        db "    move letter.txt to b          play guess",13,10
        db "    copy notes.txt to b, then show it",13,10,13,10
        db "  Or just talk:  how are you,  tell me a joke,  flip a coin,  what is a z80",13,10,13,10
        db "  Erasing and moving always ask first.  BYE goes back to CP/M.",13,10,0
M_CLS:  db 27,"[2J",27,"[H",0
M_HEADS: db "heads",0
M_TAILS: db "tails",0
M_UNKNOWN: db "  Sorry, I don't understand that.  Type HELP for examples.",13,10,0
M_DIDYOU: db "  Did you mean: ",0
M_Q:    db "?",0
M_QSP:  db "? ",0
M_YN:   db " (Y/N) ",0
M_YORN: db "  Please answer Y or N: ",0
M_SAYAGAIN: db "  OK.  Please say it another way.",13,10,0
M_NEVERMIND: db "  OK, never mind.",13,10,0
M_NODRV: db "  There is no drive ",0
M_DOTNL: db ".",13,10,0
M_2SP:  db "  ",0
M_2SP3: db "  ",0
M_ON:   db " on ",0
M_FILE: db " file",0
M_NOFILES: db "  No files on ",0
M_FOUND: db "  Found ",0
M_CANTFIND: db "  I can't find ",0
M_CANTOPEN: db "  I can't open that file.",13,10,0
M_ASKFIND: db "  What should I look for? ",0
M_ASKSHOW: db "  Which file? ",0
M_ASKCOPY: db "  Copy which files? ",0
M_ASKMOVE: db "  Move which files? ",0
M_ASKERA: db "  Erase which files? ",0
M_ASKREN: db "  Rename which file? ",0
M_ASKRUN: db "  Run which program? ",0
M_WHICHDRV: db "  To which drive? ",0
M_NEWNAME: db "  New name for ",0
M_ISPROG: db "  That is a program.  Run it?",0
M_ANDMORE1: db "  (",0
M_ANDMORE2: db " more matched; this was the first.)",13,10,0
M_MORE: db "-- more --  (Q stops) ",0
M_UNMORE: db 13,"                         ",13,0
M_ONENAME: db "  That is more than one file; I can only copy one to a new name.",13,10,0
M_MOVEQ1: db "  Move ",0
M_NOTHING: db "  OK, nothing changed.",13,10,0
M_ALREADY: db "  is already there.",13,10,0
M_ARROW: db "-> ",0
M_REPLACE: db "is already there.  Replace it?",0
M_COPIED: db " copied.",13,10,0
M_MOVED: db " moved.",13,10,0
M_NOWILD: db "  A new name can't have * or ? in it.",13,10,0
M_JUSTONE: db "  That matches more than one file.  Please name just one.",13,10,0
M_EXISTS: db " already exists.",13,10,0
M_ISNOW: db " is now ",0
M_ERAQ: db "  Erase ",0
M_ERASED: db " erased.",13,10,0
M_NOTPROG: db " is not a program.  Show it instead?",0
M_NOPROG: db "  I can't find a program called ",0
M_NOMBASIC: db "  I need MBASIC.COM to run a BASIC program.",13,10,0
M_START: db "  Starting ",0
M_DOTS: db " ...",13,10,0
M_SUBFAIL: db "  I couldn't write $$$.SUB on A:.",13,10,0

        include "words.inc"

        align 8
LUT:    dw -3,-1,1,3

        include "model.inc"

progend:

; ---------------------------------------------------------------- variables (not stored in the .COM)
CURDRV  equ progend
CURUSR  equ CURDRV+1
LASTN   equ CURUSR+1
DEBUG   equ LASTN+1
NNAMES  equ DEBUG+1
DTO     equ NNAMES+1
DFROM   equ DTO+1
DAT     equ DFROM+1
LASTPREP equ DAT+1
PRON    equ LASTPREP+1
SAWALL  equ PRON+1
TOPI    equ SAWALL+1
SECI    equ TOPI+1
AMBIG   equ SECI+1
NCODE   equ AMBIG+1
CNT1    equ NCODE+1
CNT2    equ CNT1+1
HVAL    equ CNT2+1
WSIGN   equ HVAL+1
TMPB    equ WSIGN+1
SRCDEF  equ TMPB+1
SCAND   equ SRCDEF+1
NMATCH  equ SCAND+1
NM0     equ NMATCH+1
TMODE   equ NM0+1
TSUBLEN equ TMODE+1
ENDS    equ TSUBLEN+1
FINDMODE equ ENDS+1
SKIPCAT equ FINDMODE+1
MOVEF   equ SKIPCAT+1
DMODE   equ MOVEF+1
DDRV    equ DMODE+1
DONE    equ DDRV+1
IDX     equ DONE+1
COL     equ IDX+1
WITHD   equ COL+1
LINES   equ WITHD+1
NR      equ LINES+1
EOFF    equ NR+1
MBDRV   equ EOFF+1
ONESHOT equ MBDRV+1
WPTR    equ ONESHOT+1
WSTART  equ WPTR+2
CPTR    equ WSTART+2
HACC    equ CPTR+2
OPTR    equ HACC+2
PREVW   equ OPTR+2
CURW    equ PREVW+2
NEXTW   equ CURW+2
DESTIX  equ NEXTW+2
BPTR    equ DESTIX+2
RUNENT  equ BPTR+2
QPTR    equ RUNENT+2
OLDSP   equ QPTR+2
SEED    equ OLDSP+2
SEEDP   equ SEED+2
YNBUF   equ SEEDP+2
ACC     equ YNBUF+12
HID     equ ACC+NHID*2
OUTS    equ HID+NHID
TPAT    equ OUTS+NCLS*3
CAND    equ TPAT+11
TSUB    equ CAND+11
TMPW1   equ TSUB+10
TMPW2   equ TMPW1+20
LBUF    equ TMPW2+20
LBLEN   equ LBUF+1
LTXT    equ LBUF+2
LBUF2   equ LTXT+130
WORDS2  equ LBUF2+66
WORDS   equ WORDS2+160
SEGW    equ WORDS+400
SEGT    equ SEGW+300
CODEBUF equ SEGT+300
NAMES   equ CODEBUF+300
LASTNAMES equ NAMES+MAXN*SPECSZ
MATCH   equ LASTNAMES+MAXN*SPECSZ
SFCB    equ MATCH+MAXM*12
FCB1    equ SFCB+36
FCB2    equ FCB1+36
FCBT    equ FCB2+36
RFCB    equ FCBT+36
CMDBUF  equ RFCB+36
TAILBUF equ CMDBUF+64
RECBUF  equ TAILBUF+130
STACKLO equ RECBUF+128
STACKTOP equ STACKLO+256
BIGBUF  equ STACKTOP
MEMEND  equ BIGBUF+NREC*128
        assert MEMEND < 0E3F0h
        assert NHID == 64
