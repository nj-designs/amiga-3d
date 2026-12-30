; ============================================================
; main.s - Filmation-style isometric engine for the Amiga 500
; 68000, OCS, PAL, 320x256, 16 colours, interleaved bitplanes
;
; Build:  make            (or: make run, to build and start FS-UAE)
; Run from the CLI/Shell.
;
; Joystick (port 2) moves, fire jumps, left mouse button quits.
;
; World axes: x runs down-right, y runs down-left, z runs up.
;   screen x = x - y + OX
;   screen y = (x + y)/2 - z + OY
; Keep all world coordinates even, so (x+y)/2 stays exact.
; ============================================================

; --- custom chip registers (offsets from $dff000) ---
DMACONR equ     $002
VPOSR   equ     $004
JOY1DAT equ     $00c
INTENAR equ     $01c
BLTCON0 equ     $040
BLTCON1 equ     $042
BLTAFWM equ     $044
BLTALWM equ     $046
BLTCPT  equ     $048
BLTBPT  equ     $04c
BLTAPT  equ     $050
BLTDPT  equ     $054
BLTSIZE equ     $058
BLTCMOD equ     $060
BLTBMOD equ     $062
BLTAMOD equ     $064
BLTDMOD equ     $066
COP1LC  equ     $080
COPJMP1 equ     $088
DMACON  equ     $096
INTENA  equ     $09a
INTREQ  equ     $09c
CIAAPRA equ     $bfe001

; --- screen ---
ROWB    equ     40                              ; bytes per row of one bitplane
PLANES  equ     4
LINEB   equ     160                             ; bytes per scanline, all planes
SCRSIZE equ     40960                           ; bytes per screen
SCRW    equ     320
SCRH    equ     256

; --- world ---
OX      equ     160                             ; screen position of world 0,0,0
OY      equ     88
ROOM    equ     128                             ; room is 128 x 128 units
SPEED   equ     2
JUMPLEN equ     12                              ; frames of upward movement

; --- object structure ---
o_x0    equ     0                               ; box minimum corner
o_y0    equ     2
o_z0    equ     4
o_x1    equ     6                               ; box maximum corner
o_y1    equ     8
o_z1    equ     10
o_gfx   equ     12                              ; image (32x32, 4 interleaved planes)
o_left  equ     16                              ; screen position of the image
o_top   equ     18
o_size  equ     20

NUMOBJ  equ     9                               ; entries in Objects, 32 at most

; OBJ x,y,z,image - a 16x16x16 cube
OBJ     macro
        dc.w    \1,\2,\3,\1+16,\2+16,\3+16
        dc.l    \4
        dc.w    0,0
        endm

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
;
; Screen: what the display hardware shows
; Work:   where dirty regions are rebuilt, out of sight
; Clean:  floor only, never changes after setup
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

        bsr     DrawFloor

        lea     Objects,a2                      ; work out every screen position
        moveq   #NUMOBJ-1,d7
.place:
        bsr     CalcPos
        move.w  d0,o_left(a2)
        move.w  d1,o_top(a2)
        lea     o_size(a2),a2
        dbf     d7,.place

        clr.w   RegX0                           ; first time: region = whole screen
        clr.w   RegY0
        move.w  #SCRW,RegX1
        move.w  #SCRH,RegY1
        bsr     BuildRegion
        move.w  #1,Moved

MainLoop:
        bsr     WaitVB
        tst.w   Moved
        beq     .still
        bsr     ShowRegion                      ; copy while the beam is off the picture
.still:
        bsr     MovePlayer
        tst.w   Moved
        beq     .nobuild
        bsr     BuildRegion
.nobuild:
        btst    #6,CIAAPRA                      ; left mouse button
        bne     MainLoop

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
; Movement and collision
; ============================================================
MovePlayer:
        lea     Player,a2
        clr.w   Moved
        move.w  JOY1DAT(a5),d4
        move.w  d4,d5
        lsr.w   #1,d5
        eor.w   d4,d5                           ; bit 0 = down, bit 8 = up

        moveq   #0,d0
        moveq   #0,d1
        moveq   #0,d2
        btst    #1,d4                           ; right: +x
        beq     .noright
        moveq   #SPEED,d0
.noright:
        btst    #9,d4                           ; left: -x
        beq     .noleft
        moveq   #-SPEED,d0
.noleft:
        tst.w   d0
        beq     .nox
        bsr     TryMove
.nox:
        moveq   #0,d0                           ; one axis at a time, so you
        moveq   #0,d1                           ; slide along things you hit
        btst    #0,d5                           ; down: +y
        beq     .nodown
        moveq   #SPEED,d1
.nodown:
        btst    #8,d5                           ; up: -y
        beq     .noup
        moveq   #-SPEED,d1
.noup:
        tst.w   d1
        beq     .noy
        bsr     TryMove
.noy:
        moveq   #0,d0
        moveq   #0,d1
        tst.w   Jump
        beq     .fall
        subq.w  #1,Jump
        moveq   #SPEED,d2
        bsr     TryMove
        tst.w   d3
        bne     .update
        clr.w   Jump                            ; hit something overhead
        bra     .update
.fall:
        moveq   #-SPEED,d2
        bsr     TryMove
        tst.w   d3
        bne     .update                         ; still falling
        btst    #7,CIAAPRA                      ; standing on something: fire jumps
        bne     .update
        move.w  #JUMPLEN,Jump

.update:
        tst.w   Moved
        beq     .done
        bsr     CalcPos                         ; d0,d1 = new screen position
        move.w  o_left(a2),d2                   ; d2,d3 = old one
        move.w  o_top(a2),d3
        move.w  d0,o_left(a2)
        move.w  d1,o_top(a2)
        cmp.w   d0,d2                           ; order so d0 <= d2 and d1 <= d3
        bge     .xok
        exg     d0,d2
.xok:
        cmp.w   d1,d3
        bge     .yok
        exg     d1,d3
.yok:
        and.w   #$fff0,d0                       ; round out to whole words
        add.w   #32+15,d2
        and.w   #$fff0,d2
        add.w   #32,d3
        move.w  d0,RegX0
        move.w  d1,RegY0
        move.w  d2,RegX1
        move.w  d3,RegY1
.done:
        rts

; Move object a2 by d0,d1,d2. Undone if it would hit something.
; Returns d3 = 1 if it moved, 0 if blocked.
TryMove:
        bsr     AddPos
        tst.w   o_x0(a2)
        bmi     .blocked
        tst.w   o_y0(a2)
        bmi     .blocked
        tst.w   o_z0(a2)
        bmi     .blocked
        cmp.w   #ROOM,o_x1(a2)
        bgt     .blocked
        cmp.w   #ROOM,o_y1(a2)
        bgt     .blocked

        lea     Objects,a1
        moveq   #NUMOBJ-1,d6
.test:
        cmp.l   a1,a2
        beq     .miss
        move.w  o_x0(a2),d3
        cmp.w   o_x1(a1),d3
        bge     .miss
        move.w  o_x1(a2),d3
        cmp.w   o_x0(a1),d3
        ble     .miss
        move.w  o_y0(a2),d3
        cmp.w   o_y1(a1),d3
        bge     .miss
        move.w  o_y1(a2),d3
        cmp.w   o_y0(a1),d3
        ble     .miss
        move.w  o_z0(a2),d3
        cmp.w   o_z1(a1),d3
        bge     .miss
        move.w  o_z1(a2),d3
        cmp.w   o_z0(a1),d3
        bgt     .blocked                        ; overlaps on all three axes
.miss:
        lea     o_size(a1),a1
        dbf     d6,.test
        move.w  #1,Moved
        moveq   #1,d3
        rts
.blocked:
        neg.w   d0
        neg.w   d1
        neg.w   d2
        bsr     AddPos
        moveq   #0,d3
        rts

AddPos:
        add.w   d0,o_x0(a2)
        add.w   d0,o_x1(a2)
        add.w   d1,o_y0(a2)
        add.w   d1,o_y1(a2)
        add.w   d2,o_z0(a2)
        add.w   d2,o_z1(a2)
        rts

; Object a2 -> d0,d1 = top left of its image on screen
CalcPos:
        move.w  o_x0(a2),d0
        move.w  d0,d1
        sub.w   o_y0(a2),d0
        add.w   #OX-16,d0
        add.w   o_y0(a2),d1
        asr.w   #1,d1
        sub.w   o_z0(a2),d1
        add.w   #OY-16,d1
        rts

; ============================================================
; Rebuild the dirty region in Work.
;
; Images are drawn whole, not clipped. They may spoil parts of
; Work outside the region, but that never shows: a region is
; always rebuilt from Clean before it is copied to the screen.
; ============================================================
BuildRegion:
        lea     Clean,a0
        lea     Work,a1
        bsr     CopyRegion

        ; collect the objects that touch the region
        lea     Objects,a2
        lea     DrawList,a3
        moveq   #0,d7                           ; d7 = how many are left to draw
        moveq   #NUMOBJ-1,d6
.collect:
        move.w  o_left(a2),d0
        cmp.w   RegX1,d0
        bge     .skip
        add.w   #32,d0
        cmp.w   RegX0,d0
        ble     .skip
        move.w  o_top(a2),d0
        cmp.w   RegY1,d0
        bge     .skip
        add.w   #32,d0
        cmp.w   RegY0,d0
        ble     .skip
        move.l  a2,(a3)+
        addq.w  #1,d7
.skip:
        lea     o_size(a2),a2
        dbf     d6,.collect

        ; repeatedly draw an object with nothing undrawn behind it
.next:
        tst.w   d7
        beq     .done
        lea     DrawList,a3
        move.w  d7,d6
        subq.w  #1,d6
.candidate:
        move.l  (a3)+,a2
        lea     DrawList,a4
        move.w  d7,d5
        subq.w  #1,d5
.compare:
        move.l  (a4)+,a0
        cmp.l   a2,a0
        beq     .fine
        move.w  o_x1(a0),d0                     ; is a0 behind a2 on any axis?
        cmp.w   o_x0(a2),d0
        ble     .behind
        move.w  o_y1(a0),d0
        cmp.w   o_y0(a2),d0
        ble     .behind
        move.w  o_z1(a0),d0
        cmp.w   o_z0(a2),d0
        bgt     .fine
.behind:
        move.w  o_x1(a2),d0                     ; if a2 is also behind a0 on another
        cmp.w   o_x0(a0),d0                     ; axis, they can't overlap on screen,
        ble     .fine                           ; so the order doesn't matter
        move.w  o_y1(a2),d0
        cmp.w   o_y0(a0),d0
        ble     .fine
        move.w  o_z1(a2),d0
        cmp.w   o_z0(a0),d0
        ble     .fine
        dbf     d6,.candidate                   ; a2 must wait: try the next one
        lea     DrawList+4,a3                   ; a cycle: just take the first
        bra     .pick
.fine:
        dbf     d5,.compare
.pick:
        move.l  -(a3),a2                        ; take it, fill the gap with the last
        subq.w  #1,d7
        move.w  d7,d0
        add.w   d0,d0
        add.w   d0,d0
        lea     DrawList,a4
        move.l  0(a4,d0.w),(a3)

        move.w  o_left(a2),d0
        move.w  o_top(a2),d1
        move.l  o_gfx(a2),a0
        lea     CubeMask,a1
        lea     Work,a4
        move.w  #32,d2
        bsr     DrawImage
        bra     .next
.done:
        rts

ShowRegion:
        lea     Work,a0
        lea     Screen,a1
        ; fall through

; Copy the region from screen a0 to screen a1
CopyRegion:
        move.w  RegY0,d0
        mulu    #LINEB,d0
        move.w  RegX0,d1
        lsr.w   #3,d1
        ext.l   d1
        add.l   d1,d0
        add.l   d0,a0
        add.l   d0,a1
        move.w  RegX1,d1
        sub.w   RegX0,d1
        lsr.w   #4,d1                           ; d1 = width in words
        moveq   #ROWB,d2
        sub.w   d1,d2
        sub.w   d1,d2                           ; d2 = modulo
        move.w  RegY1,d3
        sub.w   RegY0,d3
        lsl.w   #8,d3                           ; lines * PLANES * 64
        or.w    d1,d3                           ; (256 lines wraps to 0 = 1024 rows)
        bsr     WaitBlit
        move.l  #$09f00000,BLTCON0(a5)          ; D = A
        move.l  #$ffffffff,BLTAFWM(a5)
        move.w  d2,BLTAMOD(a5)
        move.w  d2,BLTDMOD(a5)
        move.l  a0,BLTAPT(a5)
        move.l  a1,BLTDPT(a5)
        move.w  d3,BLTSIZE(a5)
        rts

; Masked draw of a 32-pixel-wide image
; a0 = image, a1 = mask, a4 = screen, d0,d1 = x,y, d2 = height
; Uses d0-d3, a4
DrawImage:
        mulu    #LINEB,d1
        add.l   d1,a4
        move.w  d0,d3
        lsr.w   #4,d3
        add.w   d3,d3
        add.w   d3,a4
        and.w   #15,d0
        ror.w   #4,d0                           ; shift goes in the top 4 bits
        move.w  d0,d3
        or.w    #$0fca,d3                       ; D = (A and B) or (not A and C)
        lsl.w   #8,d2                           ; height * PLANES * 64
        addq.w  #3,d2                           ; 2 words + 1 for the shift
        bsr     WaitBlit
        move.w  d3,BLTCON0(a5)
        move.w  d0,BLTCON1(a5)
        move.l  #$ffff0000,BLTAFWM(a5)          ; mask off the extra word
        move.w  #ROWB-6,BLTCMOD(a5)
        move.w  #-2,BLTBMOD(a5)                 ; step back over the extra word
        move.w  #-2,BLTAMOD(a5)
        move.w  #ROWB-6,BLTDMOD(a5)
        move.l  a4,BLTCPT(a5)
        move.l  a0,BLTBPT(a5)
        move.l  a1,BLTAPT(a5)
        move.l  a4,BLTDPT(a5)
        move.w  d2,BLTSIZE(a5)
        rts

; Draw an 8x8 chequered floor into Clean
DrawFloor:
        moveq   #0,d6                           ; y
.row:
        moveq   #0,d5                           ; x
.tile:
        move.w  d5,d0
        sub.w   d6,d0
        add.w   #OX-16,d0
        move.w  d5,d1
        add.w   d6,d1
        lea     FloorA,a0
        btst    #4,d1
        beq     .even
        lea     FloorB,a0
.even:
        lsr.w   #1,d1
        add.w   #OY,d1
        lea     FloorMask,a1
        lea     Clean,a4
        moveq   #16,d2
        bsr     DrawImage
        add.w   #16,d5
        cmp.w   #ROOM,d5
        blt     .tile
        add.w   #16,d6
        cmp.w   #ROOM,d6
        blt     .row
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
Jump:
        dc.w    0
Moved:
        dc.w    0
RegX0:                                          ; dirty region: x0,y0 inclusive,
        dc.w    0                               ; x1,y1 exclusive, x word aligned
RegY0:
        dc.w    0
RegX1:
        dc.w    0
RegY1:
        dc.w    0
DrawList:
        dcb.l   32,0

; The level. Change NUMOBJ if you add or remove objects.
Objects:
Player:
        OBJ     64,96,0,PlayerGfx
        OBJ     32,32,0,CubeGfx
        OBJ     32,48,0,CubeGfx
        OBJ     32,32,16,CubeGfx
        OBJ     80,16,0,CubeGfx
        OBJ     96,16,0,CubeGfx
        OBJ     64,64,0,CubeGfx
        OBJ     96,64,32,CubeGfx
        OBJ     16,96,0,CubeGfx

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
        dc.w    $0180,$0112                     ; 0     background
        dc.w    $0182,$0346                     ; 1-2   floor
        dc.w    $0184,$0457
        dc.w    $0186,$0fff
        dc.w    $0188,$0eb4                     ; 4-7   cube: top, left, right, edge
        dc.w    $018a,$0b72
        dc.w    $018c,$0741
        dc.w    $018e,$0fe9
        dc.w    $0190,$05cd                     ; 8-11  player: top, left, right, edge
        dc.w    $0192,$028a
        dc.w    $0194,$0156
        dc.w    $0196,$0bff
        dc.w    $ffff,$fffe

; Images: one line per scanline, one long per bitplane
CubeGfx:
        dc.l    $00000000,$00000000,$0003c000,$00000000
        dc.l    $00000000,$00000000,$000ff000,$00000000
        dc.l    $00000000,$00000000,$003ffc00,$00000000
        dc.l    $00000000,$00000000,$00ffff00,$00000000
        dc.l    $00000000,$00000000,$03ffffc0,$00000000
        dc.l    $00000000,$00000000,$0ffffff0,$00000000
        dc.l    $00000000,$00000000,$3ffffffc,$00000000
        dc.l    $c0000003,$c0000003,$ffffffff,$00000000
        dc.l    $f000000c,$3000000f,$ffffffff,$00000000
        dc.l    $fc000030,$0c00003f,$ffffffff,$00000000
        dc.l    $ff0000c0,$030000ff,$ffffffff,$00000000
        dc.l    $ffc00300,$00c003ff,$ffffffff,$00000000
        dc.l    $fff00c00,$00300fff,$ffffffff,$00000000
        dc.l    $fffc3000,$000c3fff,$ffffffff,$00000000
        dc.l    $ffffc000,$0003ffff,$ffffffff,$00000000
        dc.l    $ffff0000,$0000ffff,$ffffffff,$00000000
        dc.l    $ffff0000,$0000ffff,$ffffffff,$00000000
        dc.l    $ffff0000,$0000ffff,$ffffffff,$00000000
        dc.l    $ffff0000,$0000ffff,$ffffffff,$00000000
        dc.l    $ffff0000,$0000ffff,$ffffffff,$00000000
        dc.l    $ffff0000,$0000ffff,$ffffffff,$00000000
        dc.l    $ffff0000,$0000ffff,$ffffffff,$00000000
        dc.l    $ffff0000,$0000ffff,$ffffffff,$00000000
        dc.l    $ffff0000,$0000ffff,$ffffffff,$00000000
        dc.l    $3fff0000,$0000fffc,$3ffffffc,$00000000
        dc.l    $0fff0000,$0000fff0,$0ffffff0,$00000000
        dc.l    $03ff0000,$0000ffc0,$03ffffc0,$00000000
        dc.l    $00ff0000,$0000ff00,$00ffff00,$00000000
        dc.l    $003f0000,$0000fc00,$003ffc00,$00000000
        dc.l    $000f0000,$0000f000,$000ff000,$00000000
        dc.l    $00030000,$0000c000,$0003c000,$00000000
        dc.l    $00000000,$00000000,$00000000,$00000000
PlayerGfx:
        dc.l    $00000000,$00000000,$00000000,$0003c000
        dc.l    $00000000,$00000000,$00000000,$000ff000
        dc.l    $00000000,$00000000,$00000000,$003ffc00
        dc.l    $00000000,$00000000,$00000000,$00ffff00
        dc.l    $00000000,$00000000,$00000000,$03ffffc0
        dc.l    $00000000,$00000000,$00000000,$0ffffff0
        dc.l    $00000000,$00000000,$00000000,$3ffffffc
        dc.l    $c0000003,$c0000003,$00000000,$ffffffff
        dc.l    $f000000c,$3000000f,$00000000,$ffffffff
        dc.l    $fc000030,$0c00003f,$00000000,$ffffffff
        dc.l    $ff0000c0,$030000ff,$00000000,$ffffffff
        dc.l    $ffc00300,$00c003ff,$00000000,$ffffffff
        dc.l    $fff00c00,$00300fff,$00000000,$ffffffff
        dc.l    $fffc3000,$000c3fff,$00000000,$ffffffff
        dc.l    $ffffc000,$0003ffff,$00000000,$ffffffff
        dc.l    $ffff0000,$0000ffff,$00000000,$ffffffff
        dc.l    $ffff0000,$0000ffff,$00000000,$ffffffff
        dc.l    $ffff0000,$0000ffff,$00000000,$ffffffff
        dc.l    $ffff0000,$0000ffff,$00000000,$ffffffff
        dc.l    $ffff0000,$0000ffff,$00000000,$ffffffff
        dc.l    $ffff0000,$0000ffff,$00000000,$ffffffff
        dc.l    $ffff0000,$0000ffff,$00000000,$ffffffff
        dc.l    $ffff0000,$0000ffff,$00000000,$ffffffff
        dc.l    $ffff0000,$0000ffff,$00000000,$ffffffff
        dc.l    $3fff0000,$0000fffc,$00000000,$3ffffffc
        dc.l    $0fff0000,$0000fff0,$00000000,$0ffffff0
        dc.l    $03ff0000,$0000ffc0,$00000000,$03ffffc0
        dc.l    $00ff0000,$0000ff00,$00000000,$00ffff00
        dc.l    $003f0000,$0000fc00,$00000000,$003ffc00
        dc.l    $000f0000,$0000f000,$00000000,$000ff000
        dc.l    $00030000,$0000c000,$00000000,$0003c000
        dc.l    $00000000,$00000000,$00000000,$00000000
FloorA:
        dc.l    $0003c000,$00000000,$00000000,$00000000
        dc.l    $000ff000,$00000000,$00000000,$00000000
        dc.l    $003ffc00,$00000000,$00000000,$00000000
        dc.l    $00ffff00,$00000000,$00000000,$00000000
        dc.l    $03ffffc0,$00000000,$00000000,$00000000
        dc.l    $0ffffff0,$00000000,$00000000,$00000000
        dc.l    $3ffffffc,$00000000,$00000000,$00000000
        dc.l    $ffffffff,$00000000,$00000000,$00000000
        dc.l    $3ffffffc,$00000000,$00000000,$00000000
        dc.l    $0ffffff0,$00000000,$00000000,$00000000
        dc.l    $03ffffc0,$00000000,$00000000,$00000000
        dc.l    $00ffff00,$00000000,$00000000,$00000000
        dc.l    $003ffc00,$00000000,$00000000,$00000000
        dc.l    $000ff000,$00000000,$00000000,$00000000
        dc.l    $0003c000,$00000000,$00000000,$00000000
        dc.l    $00000000,$00000000,$00000000,$00000000
FloorB:
        dc.l    $00000000,$0003c000,$00000000,$00000000
        dc.l    $00000000,$000ff000,$00000000,$00000000
        dc.l    $00000000,$003ffc00,$00000000,$00000000
        dc.l    $00000000,$00ffff00,$00000000,$00000000
        dc.l    $00000000,$03ffffc0,$00000000,$00000000
        dc.l    $00000000,$0ffffff0,$00000000,$00000000
        dc.l    $00000000,$3ffffffc,$00000000,$00000000
        dc.l    $00000000,$ffffffff,$00000000,$00000000
        dc.l    $00000000,$3ffffffc,$00000000,$00000000
        dc.l    $00000000,$0ffffff0,$00000000,$00000000
        dc.l    $00000000,$03ffffc0,$00000000,$00000000
        dc.l    $00000000,$00ffff00,$00000000,$00000000
        dc.l    $00000000,$003ffc00,$00000000,$00000000
        dc.l    $00000000,$000ff000,$00000000,$00000000
        dc.l    $00000000,$0003c000,$00000000,$00000000
        dc.l    $00000000,$00000000,$00000000,$00000000
; Masks: the same row repeated for each bitplane
CubeMask:
        dcb.l   4,$0003c000
        dcb.l   4,$000ff000
        dcb.l   4,$003ffc00
        dcb.l   4,$00ffff00
        dcb.l   4,$03ffffc0
        dcb.l   4,$0ffffff0
        dcb.l   4,$3ffffffc
        dcb.l   4,$ffffffff
        dcb.l   4,$ffffffff
        dcb.l   4,$ffffffff
        dcb.l   4,$ffffffff
        dcb.l   4,$ffffffff
        dcb.l   4,$ffffffff
        dcb.l   4,$ffffffff
        dcb.l   4,$ffffffff
        dcb.l   4,$ffffffff
        dcb.l   4,$ffffffff
        dcb.l   4,$ffffffff
        dcb.l   4,$ffffffff
        dcb.l   4,$ffffffff
        dcb.l   4,$ffffffff
        dcb.l   4,$ffffffff
        dcb.l   4,$ffffffff
        dcb.l   4,$ffffffff
        dcb.l   4,$3ffffffc
        dcb.l   4,$0ffffff0
        dcb.l   4,$03ffffc0
        dcb.l   4,$00ffff00
        dcb.l   4,$003ffc00
        dcb.l   4,$000ff000
        dcb.l   4,$0003c000
        dcb.l   4,$00000000
FloorMask:
        dcb.l   4,$0003c000
        dcb.l   4,$000ff000
        dcb.l   4,$003ffc00
        dcb.l   4,$00ffff00
        dcb.l   4,$03ffffc0
        dcb.l   4,$0ffffff0
        dcb.l   4,$3ffffffc
        dcb.l   4,$ffffffff
        dcb.l   4,$3ffffffc
        dcb.l   4,$0ffffff0
        dcb.l   4,$03ffffc0
        dcb.l   4,$00ffff00
        dcb.l   4,$003ffc00
        dcb.l   4,$000ff000
        dcb.l   4,$0003c000
        dcb.l   4,$00000000

; ============================================================
        section screens,bss_c

Screen:
        ds.b    SCRSIZE
Work:
        ds.b    SCRSIZE
Clean:
        ds.b    SCRSIZE

        end
