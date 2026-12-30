| Test ROM for the NanoPort network card, 68000 code. Walks the autoconfig chain
| like expansion.library, then sends frames which the test bench returns.
| Success writes $1234 to $10000 like the smoke ROM, a failure stops with the
| stage in $10002 and expected/read values in $10004/$10008.
 .equ BOARDS,0x10010           | boards found, for debugging
 .equ STAGE,0x10002
 .org 0
 .long 0x00010000,0x00f80008
 move.b #3,0xbfe201
 move.b #2,0xbfe001            | overlay off
 move.w #0x7fff,0xdff09a
 lea 0xe80000,%a2
 lea BOARDS,%a3
 suba.l %a5,%a5                | card base
 move.l #0x00e90000,%d5        | next Zorro II IO board
 move.w #0x4000,%d6            | next Zorro III board
 move.w #1,STAGE
 moveq #7,%d7
cfg: moveq #0,%d2
 bsr rdreg
 move.b %d0,%d3                | er_Type
 cmp.b #0xff,%d3
 beq cfgend
 tst.b %d3
 beq cfgend
 moveq #4,%d2
 bsr rdreg
 not.b %d0
 move.b %d3,(%a3)+
 move.b %d0,(%a3)+             | product
 move.b %d0,%d4
 moveq #0x14,%d2
 bsr rdreg
 not.b %d0
 move.b %d0,(%a3)+             | manufacturer, low byte
 clr.b (%a3)+
 move.b %d3,%d1
 and.b #0xc0,%d1
 cmp.b #0x80,%d1
 beq z3
 btst #5,%d3
 beq io
 move.b #0x00,0x4a(%a2)        | RAM at $200000
 move.b #0x20,0x48(%a2)
 bra next
io: cmp.b #0x4e,%d4
 bne 1f
 cmp.b #0xdb,%d0
 bne 1f
 move.l %d5,%a5
1: move.l %d5,%d0
 swap %d0
 move.b %d0,%d1
 lsl.b #4,%d1
 move.b %d1,0x4a(%a2)
 move.b %d0,0x48(%a2)
 add.l #0x10000,%d5
 bra next
z3: move.b #0x00,0x48(%a2)
 move.w %d6,0x44(%a2)
 add.w #0x100,%d6
next: dbra %d7,cfg
cfgend:
 move.w #2,STAGE
 move.l %a5,%d0
 beq fail
 lea 0x7000(%a5),%a4
 lea 0x5000(%a4),%a4           | registers at $C000
 moveq #0,%d0
 move.w (%a4),%d0
 move.l #0x4e50,%d1            | ID
 bsr check
 move.w 0x16(%a4),%d0
 move.l #0x2101,%d1            | VERSION
 bsr check
 move.w #3,STAGE
 move.w #0x81,0xc(%a4)         | online, empty rings
 move.w #1,0xa(%a4)            | INT2 while frames are pending
 move.w 0xc(%a4),%d0
 moveq #1,%d1
 bsr check
 moveq #0,%d2                  | frame count, uses all slots of both rings
frame: move.w #4,STAGE
 move.l %d2,%d0
 and.w #1,%d0
 lsl.w #8,%d0
 lsl.w #3,%d0
 lea 0x7000(%a5),%a1
 lea 0x1000(%a1),%a1           | TX slots at $8000
 lea 0(%a1,%d0.w),%a1
 move.w #1514,(%a1)+
 move.b #0x12,(%a1)+           | byte lanes
 move.b #0x34,(%a1)+
 move.w #377,%d1               | (1514-2)/4-1
 bsr seed
1: move.l %d0,(%a1)+
 rol.l #3,%d0
 addq.l #1,%d0
 dbra %d1,1b
 move.w #0,8(%a4)              | TXGO
 move.l #20000,%d1
2: subq.l #1,%d1
 beq 3f
 move.w 2(%a4),%d0
 and.w #0xf,%d0
 beq 2b
3: move.w #5,STAGE
 moveq #0,%d0
 move.w 2(%a4),%d0
 and.w #0x400f,%d0
 move.l #0x4001,%d1            | online, exactly one frame pending
 bsr check
 move.w #6,STAGE
 moveq #0,%d0
 move.w 0xdff01e,%d0
 and.w #8,%d0
 moveq #8,%d1                  | INT2 at Paula
 bsr check
 move.w #7,STAGE
 move.l %d2,%d0
 and.w #3,%d0
 lsl.w #8,%d0
 lsl.w #3,%d0
 lea 0(%a5,%d0.w),%a0
 move.l (%a0)+,%d0
 move.l #(1514<<16)+0x1234,%d1
 bsr check
 move.w #377,%d3
 bsr seed
 move.l %d0,%d1
4: move.l (%a0)+,%d0
 bsr check
 rol.l #3,%d1
 addq.l #1,%d1
 dbra %d3,4b
 move.w #0,6(%a4)              | RXACK
 addq.l #1,%d2
 cmp.l #9,%d2
 bne frame
 move.w #8,STAGE
 moveq #0,%d0
 move.w 2(%a4),%d0
 move.l #0x4020,%d1            | all TX slots free, nothing pending
 bsr check
 move.w #0x1234,0x10000
stop: bra stop
seed: move.l %d2,%d0
 add.l #0x89abcdef,%d0
 rts
check: cmp.l %d0,%d1
 beq 1f
fail: move.l %d1,0x10004
 move.l %d0,0x10008
 bra stop
1: rts
| register d2 -> d0, two nibbles
rdreg: move.b (%a2,%d2.w),%d0
 and.b #0xf0,%d0
 move.b 2(%a2,%d2.w),%d1
 lsr.b #4,%d1
 or.b %d1,%d0
 rts
