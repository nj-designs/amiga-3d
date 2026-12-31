; Blitter routines for bobs.bin - 68000 / OCS, 320 wide, 4 INTERLEAVED bitplanes.
; One bitplane row = 40 bytes, one screen line = 160 bytes.
; Set BPL1MOD/BPL2MOD to 120 and point the four BPLxPT at
; Screen, Screen+40, Screen+80 and Screen+120.
; Own the blitter and enable blitter DMA first. There is no clipping: keep bobs
; fully on screen, and leave 2 spare bytes after the screen buffer.

SCR_ROW		equ	40
SCR_LINE	equ	160

		xdef	DrawBob,DrawTile,SetPalette

		section	bobcode,code

; DrawBob - masked, any x position
; in: d0.w=x  d1.w=y  d2.w=BOB_ number  a1=screen (chip)  a5=$dff000
; all registers preserved
DrawBob:
	movem.l	d0-d4/a0-a3,-(sp)
	lea	BobTable,a0
	lsl.w	#4,d2
	adda.w	d2,a0
	lea	BobData,a2
	movea.l	a2,a3
	adda.l	(a0),a2			; gfx
	adda.l	4(a0),a3		; mask
	add.w	12(a0),d0		; put back the trimmed margin
	add.w	14(a0),d1
	mulu	#SCR_LINE,d1
	adda.l	d1,a1
	move.w	d0,d2
	lsr.w	#4,d0
	add.w	d0,d0
	adda.w	d0,a1
	and.w	#15,d2
	ror.w	#4,d2			; shift into bits 12-15
	move.w	d2,d3
	or.w	#$0fca,d2		; use A,B,C,D: D = mask ? gfx : screen
	move.w	8(a0),d4
	addq.w	#1,d4			; one extra word for the shift
	move.w	#SCR_ROW,d1
	sub.w	d4,d1
	sub.w	d4,d1			; screen modulo
	move.w	10(a0),d0
	lsl.w	#8,d0			; (height*4)<<6
	or.w	d4,d0
	tst.w	2(a5)			; early Agnus busy-bit workaround
DB_wait:
	btst	#6,2(a5)
	bne.s	DB_wait
	move.w	d2,$40(a5)		; BLTCON0
	move.w	d3,$42(a5)		; BLTCON1
	move.l	#$ffff0000,$44(a5)	; BLTAFWM / BLTALWM
	move.w	d1,$60(a5)		; BLTCMOD
	move.w	#-2,$62(a5)		; BLTBMOD
	move.w	#-2,$64(a5)		; BLTAMOD
	move.w	d1,$66(a5)		; BLTDMOD
	move.l	a1,$48(a5)		; BLTCPT
	move.l	a2,$4c(a5)		; BLTBPT
	move.l	a3,$50(a5)		; BLTAPT
	move.l	a1,$54(a5)		; BLTDPT
	move.w	d0,$58(a5)		; BLTSIZE - starts the blit
	movem.l	(sp)+,d0-d4/a0-a3
	rts

; DrawTile - unmasked copy for terrain; x must be a multiple of 16.
; Same inputs as DrawBob.
DrawTile:
	movem.l	d0-d4/a0-a2,-(sp)
	lea	BobTable,a0
	lsl.w	#4,d2
	adda.w	d2,a0
	lea	BobData,a2
	adda.l	(a0),a2
	mulu	#SCR_LINE,d1
	adda.l	d1,a1
	lsr.w	#3,d0
	adda.w	d0,a1
	move.w	8(a0),d4
	move.w	#SCR_ROW,d1
	sub.w	d4,d1
	sub.w	d4,d1
	move.w	10(a0),d0
	lsl.w	#8,d0
	or.w	d4,d0
	tst.w	2(a5)
DT_wait:
	btst	#6,2(a5)
	bne.s	DT_wait
	move.l	#$09f00000,$40(a5)	; D = A, no shift
	move.l	#$ffffffff,$44(a5)
	move.w	#0,$64(a5)
	move.w	d1,$66(a5)
	move.l	a2,$50(a5)
	move.l	a1,$54(a5)
	move.w	d0,$58(a5)
	movem.l	(sp)+,d0-d4/a0-a2
	rts

; SetPalette - in: a5=$dff000
SetPalette:
	movem.l	d0/a0-a1,-(sp)
	lea	Palette,a0
	lea	$180(a5),a1
	moveq	#16-1,d0
SP_loop:
	move.w	(a0)+,(a1)+
	dbf	d0,SP_loop
	movem.l	(sp)+,d0/a0-a1
	rts

	include	"bobs.i"

		section	bobgfx,data_c	; must load into chip RAM
BobData:
	incbin	"bobs.bin"
