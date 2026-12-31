; ============================================================
; main.s - jetman for the Amiga 500
; 68000, OCS, PAL, 320x256, 16 colours, interleaved bitplanes
;
; Build:  make            (or: make run, to build and start FS-UAE)
; Run from the CLI/Shell.
;
; Draws one bob from bobs.i in the middle of the screen.
; Left mouse button quits.
; ============================================================

        include "common/inc/amiga-hw.i"

; --- bob routines (drawbob.s) ---
        xref    DrawBob,DrawTile,SetPalette

; --- screen ---
ROWB    equ     40                              ; bytes per row of one bitplane
PLANES  equ     4
LINEB   equ     160                             ; bytes per scanline, all planes
SCRSIZE equ     40960                           ; bytes per screen

; --- the bob to show ---
BOBX    equ     152
BOBY    equ     112

; ============================================================
; Take over the machine, run the game, hand everything back
; ============================================================
        section code,code

Start:
        movem.l d0-d7/a0-a6,-(sp)
        move.l  4.w,a6
        lea     GfxName,a1
        jsr     -408(a6)                        ; OldOpenLibrary
        move.l  d0,GfxBase
        beq     .exit
        jsr     -132(a6)                        ; Forbid
        move.l  GfxBase,a6
        move.l  34(a6),OldView                  ; gb_ActiView
        sub.l   a1,a1
        jsr     -222(a6)                        ; LoadView(NULL)
        jsr     -270(a6)                        ; WaitTOF
        jsr     -270(a6)
        jsr     -456(a6)                        ; OwnBlitter
        jsr     -228(a6)                        ; WaitBlit

        lea     $dff000,a5
        move.w  INTENAR(a5),d0
        or.w    #$c000,d0
        move.w  d0,OldInt
        move.w  DMACONR(a5),d0
        or.w    #$8200,d0
        move.w  d0,OldDma
        move.w  #$7fff,INTENA(a5)
        bsr     WaitVB
        move.w  #$7fff,INTREQ(a5)
        move.w  #$7fff,DMACON(a5)

        bsr     Game

        bsr     WaitVB
        move.w  #$7fff,DMACON(a5)
        move.l  GfxBase,a6
        move.l  38(a6),COP1LC(a5)               ; gb_copinit
        move.w  d0,COPJMP1(a5)
        move.w  OldDma,DMACON(a5)
        move.w  #$7fff,INTREQ(a5)
        move.w  OldInt,INTENA(a5)
        move.l  OldView,a1
        jsr     -222(a6)                        ; LoadView
        jsr     -270(a6)                        ; WaitTOF
        jsr     -270(a6)
        jsr     -462(a6)                        ; DisownBlitter
        move.l  a6,a1
        move.l  4.w,a6
        jsr     -414(a6)                        ; CloseLibrary
        jsr     -138(a6)                        ; Permit
.exit:
        movem.l (sp)+,d0-d7/a0-a6
        moveq   #0,d0
        rts

; ============================================================
; Main program. a5 = $dff000 everywhere below.
; ============================================================
Game:
        lea     CopPlanes+2,a0                  ; put bitplane addresses in copper list
        move.l  #Screen,d0
        moveq   #PLANES-1,d1
.planes:
        move.w  d0,4(a0)                        ; low word
        swap    d0
        move.w  d0,(a0)                         ; high word
        swap    d0
        add.l   #ROWB,d0
        addq.l  #8,a0
        dbf     d1,.planes

        move.w  #$83c0,DMACON(a5)               ; master, bitplane, copper, blitter
        move.l  #CopList,COP1LC(a5)
        move.w  d0,COPJMP1(a5)
        jsr     SetPalette                      ; the 16 colours from bobs.i

        move.w  #BOBX,d0                        ; the screen starts clear: the
        move.w  #BOBY,d1                        ; system clears BSS when loading
        move.w  #BOB_FLY_1,d2
        lea     Screen,a1
        jsr     DrawBob                         ; jsr: drawbob.s is in another hunk
        bsr     WaitBlit

.wait:
        bsr     WaitVB
        btst    #6,CIAAPRA                      ; left mouse button
        bne     .wait
        rts

WaitBlit:
        tst.w   DMACONR(a5)                     ; dummy read for early Agnus chips
.wait:
        btst    #6,DMACONR(a5)
        bne     .wait
        rts

; Wait for line 300, just below the picture
WaitVB:
.leave:
        move.l  VPOSR(a5),d0
        and.l   #$1ff00,d0
        cmp.l   #300<<8,d0
        beq     .leave
.arrive:
        move.l  VPOSR(a5),d0
        and.l   #$1ff00,d0
        cmp.l   #300<<8,d0
        bne     .arrive
        rts

; ============================================================
        section vars,data

GfxName:
        dc.b    "graphics.library",0
        even
GfxBase:
        dc.l    0
OldView:
        dc.l    0
OldInt:
        dc.w    0
OldDma:
        dc.w    0

; For the BOB_ numbers. bobs.i also holds BobTable and Palette, so this
; adds an unused private copy of them; drawbob.s uses its own.
        include "bobs.i"

; ============================================================
        section chipdata,data_c

CopList:
        dc.w    $01fc,$0000                     ; normal fetch on AGA machines
        dc.w    $008e,$2c81                     ; DIWSTRT
        dc.w    $0090,$2cc1                     ; DIWSTOP
        dc.w    $0092,$0038                     ; DDFSTRT
        dc.w    $0094,$00d0                     ; DDFSTOP
        dc.w    $0100,$4200                     ; BPLCON0: 4 planes, colour
        dc.w    $0102,$0000
        dc.w    $0104,$0000
        dc.w    $0108,LINEB-ROWB                ; skip the other planes' rows
        dc.w    $010a,LINEB-ROWB
CopPlanes:
        dc.w    $00e0,0,$00e2,0
        dc.w    $00e4,0,$00e6,0
        dc.w    $00e8,0,$00ea,0
        dc.w    $00ec,0,$00ee,0
        dc.w    $ffff,$fffe

; ============================================================
        section screens,bss_c

Screen:
        ds.b    SCRSIZE
        ds.w    1                               ; DrawBob may write one word past

        end
