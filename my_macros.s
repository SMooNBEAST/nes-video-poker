;;
;;MooNBEAST
;;my macroses and RTS for NES gfx
;;
;;

;
; CURRENT CARD BYTE BITS
;-------------------------
; 00SSCCCC
; 00 - not used
; SS - Suits bit, 00=Spades,01=Hearts,10=Diamonds, 11=Cubs
; CCCC = Cards bit, values 0-12, from 0000=Deuce to 1100=ACE. Higher values=Joker (not implenmented)
;-------------------------
;
;6.03.25 - table by ChatGPT
;          2  3  4  5  6  7  8  9  10  J  Q  K  A  
;--------------------------------------------------------
; Spades   00 01 02 03 04 05 06 07 08 09 0A 0B 0C  
; Hearts   10 11 12 13 14 15 16 17 18 19 1A 1B 1C  
; Diamonds 20 21 22 23 24 25 26 27 28 29 2A 2B 2C  
; Clubs    30 31 32 33 34 35 36 37 38 39 3A 3B 3C  
;
; table_status byte - what to draw
; 
; 7 6 5 4 3 2 1 0
; F F F F F P P P
;
; [F]ace 5 bits: 0=draw back, 1=draw face; each bit represents if face or back should be shown 
; [P]osition 3 bits: represents position to draw, if value is 0x00-0x04 it is the number of position, numbers over 0x05 means do not draw
;
; Face (FFFFF) | Position (PPP) | Binary       | Hex  | Decimal
; ------------|-----------------|-------------|------|---------
; 00000      | 000 (0)          | 00000000    | 0x00 | 0
; 00000      | 001 (1)          | 00000001    | 0x01 | 1
; 00000      | 010 (2)          | 00000010    | 0x02 | 2
; 00000      | 011 (3)          | 00000011    | 0x03 | 3
; 00000      | 100 (4)          | 00000100    | 0x04 | 4
; 00000      | 101 (Do not draw)| 00000101    | 0x05 | 5
; 00000      | 110 (Do not draw)| 00000110    | 0x06 | 6
; 00000      | 111 (Do not draw)| 00000111    | 0x07 | 7
; 00001      | 000 (0)          | 00001000    | 0x08 | 8
; 00001      | 001 (1)          | 00001001    | 0x09 | 9
; 00001      | 010 (2)          | 00001010    | 0x0A | 10
; 00001      | 011 (3)          | 00001011    | 0x0B | 11
; 00001      | 100 (4)          | 00001100    | 0x0C | 12
; 00001      | 101 (Do not draw) | 00001101   | 0x0D | 13
; 00001      | 110 (Do not draw) | 00001110   | 0x0E | 14
; 00001      | 111 (Do not draw) | 00001111   | 0x0F | 15
; 11111      | 000 (0)           | 11111000   | 0xF8 | 248
; 11111      | 001 (1)           | 11111001   | 0xF9 | 249
; 11111      | 010 (2)           | 11111010   | 0xFA | 250
; 11111      | 011 (3)           | 11111011   | 0xFB | 251
; 11111      | 100 (4)           | 11111100   | 0xFC | 252
; 11111      | 101 (Do not draw) | 11111101   | 0xFD | 253
; 11111      | 110 (Do not draw) | 11111110   | 0xFE | 254
; 11111      | 111 (Do not draw) | 11111111   | 0xFF | 255


.proc GetFiveCards
     clc
     LDY #5
     LDX #0
set_table:
    LDA the_Deck,X 
    STA the_table,X
    INX
    CPX #5
    BCC set_table

    
    RTS
.endproc
;Shuffle Deck
.proc ShuffleDeck
    
    clc
    ldx #0
    ;tmp=$90
    stx tmp_tmp
@loop:
  ;Randomize
    jsr prng
  ;Range the random number in A
  jsr range_prng
  ;Ranged number in A
  
  TAY
  ;load deck_addr+random into A
  LDA the_Deck,y 
  STA tmp_tmp ; store random card to tmp for exchange later

    LDA the_Deck,x ; load ordinal value into A
  
  STA the_Deck,y ; store it in random positioon
    LDA tmp_tmp ;get temporary saved card in to A to
    STA the_Deck,x ; save to initial place

    INX
    CPX #52
    BNE @loop


    RTS
.endproc

; Generate 52 card deck 
; 00SSCCCC
.proc MakeDeck
    

    LDX #0 
    LDY #0 ;Ranks
    
    STX tmp_suit ;Suits
Suits_loop:
    
    LDA tmp_suit
    ; Shift the suit into bits 4-5 without allowing a stale carry to add a rank bit.
    ASL
    ASL
    ASL
    ASL
    STA tmp_tmp ;store as temp

Ranks_loop:
    ;
    TYA
    ORA tmp_tmp ;combine two bytes
    STA the_Deck,X
    
    INX
    INY
    CPY #13 ; repeat for each card
    BNE Ranks_loop
    LDY #0 ; reset Y
    INC tmp_suit ; next suit
    ;LDA tmp_suit
    ;CMP #4
    CPX #52
    BCC Suits_loop  ;repeat for each suit

End_loop: ;done generating 52 card deck
    RTS
.endproc


;; Add Suit and Rank to Upper and Lower parts of a card
;; tmpSR - 16 bytes constructed as RRRRSSSSSLSLSLSLRLRLRLRL

.proc Add_SR
; add specific Suite and Rank to the corners of an Empty Card 
; case ACE OF SPACES for checking
; ace and spades defined in mem
; todo: select card from a draw byte

   ; LDA #<deuces

    ;cur_card_to_draw
    ;LDA cur_card_to_draw
    ;jsr GetFiveCards
    
    LDA cur_card_to_draw
    ;jsr GetCardToDraw
    ;

    ;LDA #%00100011
    ;STA cur_card_to_draw
    AND #%00001111 ; A got card Rank
    ; offst=card*8 3 times arifmetic shift left
    
   
    ASL
    ASL
    ASL

    CLC
    ADC #<deuces ;low
    
    ;LDA #<deuces
    STA tmp_pointer

;    LDA #>kings ;seems doesn't matter?????? or not?!
    LDA #>deuces ; Hi; It DOES matter, add carry below
    ADC #$00 ;add carry?

    STA tmp_pointer+1
    LDY #0

    LDX #0
    ;jsr Fill_tmpSR

loop:
    LDA (tmp_pointer),Y
    STA tmp_SR,X
  
    INY
    INX
    CPY #4 ;upper Rank is ended? 
    BEQ add_more
    CPY #8 ;is source Rank data is ended?
    BCS end_rank    
    jmp loop
add_more:
    LDX #12 ;move pointer of a buffer to ? pos
    ;ldY #4
    jmp loop
end_rank:
    
;Suits set here
;
    
    LDA cur_card_to_draw
    ;MASK Suit
    AND #%00110000
    ;shift 1 times to have a offset to required suit CHR data; each suit CHR data is 8 bytes long
    LSR ; 0->0; 16->8; 32->16 ; 48->24
    CLC
    ADC #<spades ;add spades (which is the first data) addr+suit CHR offset
store_S_pointer:
    STA tmp_pointer
    

     LDA #>spades ; it's the same for any suit
     ADC #$00 ;add carry (for whatever reason)
    ;LDA #>hearts

    STA tmp_pointer+1
    ;jsr Fill_tmpSR
    
    LDX #4 ;counter for the first part

    LDY #0
    ;LDX tmp_pos
@loop1:
    LDA (tmp_pointer),Y
    STA tmp_SR,X
    
    INY
    INX
    
    CPY #8
    BNE @loop1

    ;load Suit to assign a color, load upper CHR of a rank
    LDY #0
    LDA (tmp_pointer),Y
    ;
    CMP #$2B ;Spades?
    BEQ blacks
    CMP #$33 ;Clubs?
    BEQ blacks
    ;if not any of above, so its red
    LDA #00
    STA cur_SR_color
    STA cur_SR_color_add1
    STA cur_SR_color_add2
    jmp finish_SR
blacks:
    LDA #$AA
    STA cur_SR_color
    LDA #$88
    STA cur_SR_color_add1
    LDA #$22
    STA cur_SR_color_add2
finish_SR:
    rts
.endproc

;; Make a Card
;; combine  empty card and rank/rank CHR data
;; tmp_card defined in ZP
.proc MakeCard


    LDA #<card
    STA world
    LDA #>card
    STA world+1

    LDY #0
@loop:
    LDA (world),Y 
    STA tmp_card,Y 
    INY
    CPY #40
    BNE @loop 

;
; URUR020304
; URUR070809 
; USUS121314
; USUS171819
; 202122LSLS
; 252627LSLS
; 303132LRLR
; 353637LRLR 


jsr Add_SR ;fill the tmp_SR with the actual data for a card to display

LDX #0
LDY #0
LDA #0
    clc

loop_SR:
    LDA tmp_SR,X
    STA tmp_card,Y

    INX ;advance by 2 in tmp_SR each iteration
    INX
    
    TYA
    ADC #5 ; +5 chars at a time to address card edges
    TAY

    CPX #8 ; does the first row bytes of tmp_SR is read?
    BEQ second_loop_init ;init second_loop to get the second row
    BCS second_loop ; if first raw is finished, do the 2ns raw
    jmp loop_SR
second_loop:    
    CPY #21 ; tmp_card position is 21 - just dunno why I switched from X to Y checks
    BEQ third_loop_init ; init for the lower part of a card
    BCS third_loop
    ;BNE loop_SR
    JMP loop_SR
second_loop_init:
    LDX #1 ;set tmp_SR position to 1
    LDY #1 ;set tmp_card position to 1 - it's the 2nd raw
    ;lda #0
    CLC ; adc needs that
    jmp loop_SR
third_loop_init: ;it should load Suit but now loads rank
    ;jmp finish_loop
    LDX #8 ; position in tmp_SR to start reading from
    LDY #23 ; position in tmp_card to write from tmp_SR
    lda #0 ;useless, del it
    CLC ; not useless
    jmp loop_SR
third_loop: 
    CPY #43 ; check if the 4th(3rd) row is finished Y=43 = 38+5
    BEQ last_row_init
    BCS last_row_loop
    jmp loop_SR
;add loop for the last row
last_row_init:
    LDY #24
    LDX #9
    CLC 
    jmp loop_SR

last_row_loop:
    CPY #39
    BCS finish_loop
    jmp loop_SR

finish_loop:    
rts
.endproc


; Show Card=Draw Card via PPU - called from NMI
; todo: Depending on Card Byte Value
; ref. p12 copybook, 29.01.24 blackbook
;

.proc ShowCard
;Called from NMI, just draws tmp_card which is made by MakeCard

    LDA #$21 ; $21XX to PPU $2006

    STA card_addrHi

    ;world is a 16bit addr pointer to casd data in memory
    LDA #<tmp_card
    STA world
    LDA #>tmp_card
    STA world+1



    ;;;;;
    LDA $2002             ; read PPU status to reset the high/low latch
    LDA card_addrHi ;Hi bytte > addr to write position on
    STA $2006
    LDA card_addrLo
    STA $2006;

    LDA #0 ;fix scroll
    STA $2005
    STA $2005

    LDX #$00
    LDY #$00
    CLC
ShowCard:
    LDA (world),Y ;indexed load to name
    

    STA $2007 ;commit a byte in PPU's RAM
    INY
    CPY #40
    
    BEQ ShowCardDone
    INX
    CPX #5
    BNE ShowCard
    LDX #0
    
    ;16bit addition

    LDA card_addrLo
    CLC
    ADC #32 ;ADD TO LOW WITH CARRY
    STA card_addrLo
    LDA card_addrHi
    ADC #$00 ;GET CARRY FROM LOW VAR ADC - SWEET!!
    STA card_addrHi
    STA $2006;
    LDA card_addrLo
    STA $2006;
    
    JMP ShowCard;
ShowCardDone:
   ; routine for setting color attr
   ;
   
; tokumaru: AA 0010NN11=23=Hi 11YYYXXX=Low
Coloring:

    LDA $2002;latch ?
    LDA #$23 ;high byte of 23dX - first attrib table
    STA $2006 ;
    
    ;calc low byte for a card, maybe off VBLANK?

    LDA #%11011000 ; 11YYYXXX; YYY(Hi 3 bits)=12(chr)=96(px)=011[00000]
    STA tmp_attr_pos
    LDA draw_card_x_pos
    CLC 
    ;ADC #1
    LSR ;shift 3 bits to XXX in a A
    LSR
    LSR
    LSR
    LSR 
    ORA tmp_attr_pos ; uOR to unite two bytes into 11YYYXXX
    STA $2006 ; write lower byte of a position

    
    ;CLC
    LDA draw_card_x_pos
    CMP #112
    BEQ fix_attr_3_n_5
    CMP #208 ; 5th card?
    BEQ fix_attr_3_n_5 
    
    LDA cur_SR_color ; black 3&5 cards are $88, all other are $AA
    jmp write_attr
fix_attr_3_n_5 : ; fix for positions 3 and 5
    LDA cur_SR_color ; if it's Zero=REDs, go on and write it
    BEQ write_attr
    LDA #$88 ; fix for attr at upper SR at positions 3 and 5
    
    jmp write_attr

write_attr:  
    STA $2007 ;
    ;load attribute for lower part of a card
    ;COLOR LOWER RIGHT PART
;;;;now set pallete for SR of the LOWER RIGHT PART of a card

    LDA #$23 ;high byte of 23dX - first attrib table
    STA $2006 ;

    LDA #%11100000 ; 11YYYXXX; YYY(Hi 3 bits)=16(chr)=128(px)=100[10000]
    STA tmp_attr_pos
    ;LDA cur_SR_color

    ;LDA cursor_x_pos
    LDA draw_card_x_pos
    CMP #16
    BEQ ok_not_forth_card
    
    LDA draw_card_x_pos
    CMP #64
    BNE ok_not_second_card 
   ; fix attribute issue on 2 and 4 lower SR
    LDA #$E2
    STA $2006
    ;LDA cur_SR_color
    LDA cur_SR_color_add1 ; black #2
    STA $2007
    LDA #$23
    STA $2006
    LDA #$E3
    STA $2006
    LDA cur_SR_color_add2 ; black #2
    STA $2007
    jmp fix_scroll
ok_not_second_card:
    CMP #160
    BNE ok_not_forth_card
    LDA #$E5
    STA $2006
    ;LDA #$88
    LDA cur_SR_color_add1
    STA $2007
    LDA #$23
    STA $2006
    LDA #$E6
    STA $2006
    ;LDA #$22
    LDA cur_SR_color_add2
    STA $2007
    jmp fix_scroll
ok_not_forth_card:
    ;LDA cursor_x_pos
    CLC 
    ADC #16 ;add some shift to be in right lower part
     
    LSR ;shift 3 bits to XXX in a A
    LSR
    LSR
    LSR
    LSR 
    ORA tmp_attr_pos ; OR to unite two bytes into 11YYYXXX
    STA $2006 ; 

   
    LDA cur_SR_color ; write attribute of a current Suite/Rank color
    ;STA $2007
    ;LDA cur_SR_color ;check for red color attitional attr addr 23E3 and 
    

write_attr1:  
    STA $2007 ;

 fix_scroll:   
    LDA #0 ;correct scroll
    STA $2005
    STA $2005

rts

.endproc

; Clear a Card 
.proc ClearCardOnPos
  LDA #$21
    STA card_addrHi
    

    ;16bot addr
    LDA #<deck
    STA world
    LDA #>deck
    STA world+1
    LDA $2002             ; read PPU status to reset the high/low latch
    
    LDA card_addrHi ;Hi bytte >
    STA $2006
    LDA card_addrLo
    STA $2006;

    LDA #0 ;correct scroll
    STA $2005
    STA $2005

    LDX #$00
    LDY #$00
    CLC
ClearCard:
    LDA $00 ;CHR 0
    STA $2007
    INY
    CPY #40
    
    BEQ ClearCardDone
    INX
    CPX #5
    BNE ClearCard
    LDX #0
    
    ;16bit addition

    LDA card_addrLo
    CLC
    ADC #32 ;ADD TO LOW WITH CARRY
    STA card_addrLo
    LDA card_addrHi
    ADC #$00 ;GET CARRY FROM LOW VAR ADC
    STA card_addrHi
    STA $2006;
    LDA card_addrLo
    STA $2006;
    
    JMP ClearCard;
ClearCardDone:
   
LDA #0 ;correct scroll
    STA $2005
    STA $2005

rts

.endproc

;returns attribute addrs depending on draws position. no calculations to speed up.
.proc GetColorAddrByPos
    LDA table_status
    AND #%00000111
    CMP #0
    BEQ @first_pos
    CMP #1
    BEQ @second_pos
    CMP #2
    BEQ @third_pos
    CMP #3
    BEQ @fourth_pos
    jmp @finish_

@first_pos:
    LDA #$D8
    RTS
@second_pos:
    LDA #$DA
    RTS
@third_pos:
    LDA #$DB
    RTS
@fourth_pos:
    LDA #$DD
    RTS
@finish_:

    LDA #$DE

RTS
.endproc

; Set Red Back
; calculation of addrs modified  see 4th try if needed
.proc SetCardRed
    LDA $2002;latch ?
    ;--upper part
    LDA #$23 ;high byte of 23dX - first attrib table
    STA $2006 ;
    
    jsr GetColorAddrByPos
    STA $2006 ; write lower byte of a position

    LDA #0;red or all the pallete 0
    STA $2007
    
    ;---lower part
    LDA #$23 ;high byte of 23dX - first attrib table
    STA $2006 ;
   
    jsr GetColorAddrByPos
    CLC 
    ADC #$9
    STA tmp_attr_pos
    STA $2006 ; 
    
    LDA #0 ; RED
    STA $2007
    
    ;lower mid part of attribs
    LDA #$23 ;high byte of 23dX - first attrib table
    STA $2006 ;
    jsr GetColorAddrByPos
    CLC 
    ADC #$8
    STA $2006
    
    LDA #0 ; RED CAN BE $22!!

    STA $2007
RTS
.endproc

;?
.proc MakeBack
    LDA #<deck
    STA world
    LDA #>deck
    STA world+1

    LDY #0

loop_back:
    LDA (world),Y 
    STA tmp_back,Y
    INY
    CPY #40
    BNE loop_back

    RTS
.endproc
; Draw a Card Face Down
; Draw BACK directly from NMI
.proc DrawCardsTableBuf
   
    LDA #$21
    STA card_addrHi
    

    ;16bot addr
    ;LDA #<deck
    ;STA world
    ;LDA #>deck
    ;STA world+1
    
    LDA $2002             ; read PPU status to reset the high/low latch
    
    LDA card_addrHi ;Hi bytte >
    STA $2006
    LDA card_addrLo
    STA $2006;

    ;LDA #0 ;correct scroll
    ;STA $2005
    ;STA $2005

    LDX #$00
    LDY #$00
    CLC
LoadDeck:
    LDA tmp_back, Y
    STA $2007
    INY
    CPY #40
    
    BEQ DeckDone
    INX
    CPX #5
    BNE LoadDeck
    LDX #0
    
    ;16bit addition

    LDA card_addrLo
    CLC
    ADC #32 ;ADD TO LOW WITH CARRY
    STA card_addrLo
    LDA card_addrHi
    ADC #$00 ;GET CARRY FROM LOW VAR ADC
    STA card_addrHi
    STA $2006;
    LDA card_addrLo
    STA $2006;
    
    JMP LoadDeck;
DeckDone:
   
    ;todo set 0 pallete - red for deck 
    jsr SetCardRed
    LDA #0 ;correct scroll
    STA $2005
    STA $2005

rts
.endproc


;Write text on x,y position - not mine fully - rewrite

.macro set_vram_text chr_x,chr_y, text
  lda $2002 ; PPU STAT REG
  lda #>($2000+chr_y*32+chr_x) ;Hi
  sta $2006 ; PPU_VRAM2
  lda #<($2000+chr_y*32+chr_x) ;Low byte
  sta $2006

  ;add fix SCROLL ISSSU

  ;SEC to fix Carry issues with extract
  sec
  ldx #0 ;from 0 character until #0 is found
:
    lda text,x
    cmp #0
    beq :+
    sbc #$30 ; CHAR-48 for ASCII conversion
    ;bmi :+
    sta $2007
    inx
    
    bne :-
:
.endmacro

.macro set_vram_chr chr_x1,chr_y1
  lda $2002 ; PPU STAT REG
  lda #>($2000+chr_y1*32+chr_x1) ;Hi

  sta $2006 ; PPU_VRAM2
  lda #<($2000+chr_y1*32+chr_x1) ;Low byte
  sta $2006
 
.endmacro

.proc clear_nametable
    lda PPU_STATUS ; reset address latch
    lda #$20 ; set PPU address to $2000
    sta PPU_VRAM_ADDRESS2
    lda #$00
    sta PPU_VRAM_ADDRESS2

    ; empty nametable
    lda #0
    ldy #30 ; clear 30 rows
    rowloop:
        ldx #32 ; 32 columns
        columnloop:
            sta PPU_VRAM_IO
            dex
            bne columnloop
        dey
        bne rowloop

    ; empty attribute table
    ldx #64 ; attribute table is 64 bytes
    loop:
        sta PPU_VRAM_IO
        dex
        bne loop
    rts
 .endproc



;;This is not mine routine, got crom C64 programming site\
;;https://github.com/Arlet/pseudo-random-number-generator/blob/main/6502/minimal-6502.asm
.proc prng
    CLC
    ;LDA #$41
    LDA #$0B
    ADC seed+0
    STA seed+0
    ADC seed+1
    STA seed+1
    ADC seed+2
    STA seed+2
    ADC seed+3
    STA seed+3
    ADC seed+4
    ASL
    ADC seed+3
    STA seed+4
    EOR seed+2
    RTS

.endproc

.proc range_prng
    SEC
Modulus:    SBC #52  ; memory addr B
        BCS Modulus
        ADC #52
    RTS
.endproc

;BACK! not DECK todo: rename
deck:
	.byte $bc,$bd,$bd,$bd,$be
	.byte $bf,$c0,$c0,$c0,$c1
	.byte $bf,$c0,$c0,$c0,$c1
	.byte $bf,$c0,$c0,$c0,$c1
	.byte $bf,$c0,$c0,$c0,$c1
	.byte $bf,$c0,$c0,$c0,$c1
	.byte $bf,$c0,$c0,$c0,$c1
	.byte $d0,$d1,$d1,$d1,$d2

test_card:
  .byte $8c,$8d,$d8,$d8,$d9
  .byte $8e,$8f,$d7,$d3,$da
  .byte $3b,$3c,$d7,$d3,$da
  .byte $3d,$3e,$d7,$d3,$da
  .byte $d6,$d3,$d7,$3f,$40
  .byte $d6,$d3,$d7,$41,$42
  .byte $d6,$d7,$d7,$90,$91
  .byte $db,$dc,$dc,$92,$93

card:
  .byte $00,$d8,$d8,$d8,$d9
  .byte $d6,$d3,$d7,$d3,$da
  .byte $d6,$d3,$d7,$d3,$da
  .byte $d6,$d3,$d7,$d3,$da
  .byte $d6,$d3,$d7,$d3,$da
  .byte $d6,$d3,$d7,$d3,$da
  .byte $d6,$d7,$d7,$d3,$da
  .byte $db,$dc,$dc,$dc,$00



  ;;
  ;---LEFTOVERS---
  ;;
;   LDA #<background
 ;   STA world
 ;   LDA #>background
 ;   STA world+1

;    ; setup address in PPU for nametable data
;    BIT $2002
;    LDA #$20
;    STA $2006
;    LDA #$00
;    STA $2006;
;
;    LDX #$00
;    LDY #$00
;LoadWorld:
;    LDA (world), Y
;    STA $2007
;    INY
;    CPX #$03
;    BNE :+
;    CPY #$C0
;    BEQ DoneLoadingWorld
;:
;    CPY #$00
;    BNE LoadWorld
;    INX
;    INC world+1
;    JMP LoadWorld;
;
;DoneLoadingWorld:
;    LDX #$00

spades:
    .byte $2b,$2c,$2d,$2e,$2f,$30,$31,$32
hearts:
    .byte $3b,$3c,$3d,$3e,$3f,$40,$41,$42
diamonds:
    .byte $43,$44,$45,$46,$47,$48,$49,$4a
clubs:
    .byte $33,$34,$35,$36,$37,$38,$39,$3a
jokers:
    .byte $b0,$b1,$b2,$b3,$d5,$b5,$b6,$b7
deuces:
    .byte $53,$54,$55,$56,$57,$58,$59,$5a
treys:
    .byte $5b,$5c,$5d,$5e,$5f,$60,$61,$62

fourniers:
    .byte $63,$64,$65,$66,$67,$68,$69,$6a

fives:
    .byte $6b,$6c,$6d,$73,$6e,$6f,$61,$62
sixs:
    .byte $70,$71,$72,$73,$74,$75,$76,$77

sevens:
    .byte $78,$79,$7a,$7b,$7c,$7d,$7e,$7f
eights:
    .byte $80,$81,$82,$5e,$83,$84,$76,$62
nines:
    .byte $85,$54,$86,$87,$88,$89,$8a,$8b
tens:
    .byte $8c,$8d,$8e,$8f,$90,$91,$92,$93
jacks:
    .byte $94,$95,$96,$97,$98,$99,$9a,$9b
queens:
    .byte $9c,$9d,$9e,$9f,$a0,$a1,$a2,$a3
kings:
    .byte $a4,$a5,$a6,$a7,$a8,$a9,$aa,$ab
ace:
    .byte $4b,$4c,$4d,$4e,$4f,$50,$51,$52
joker1:
    .byte $ac,$ad,$ae,$af,$b8,$b9,$ba,$bb
joker2:
    .byte $ac,$ad,$ae,$af,$b8,$b9,$ba,$bb
joker3:
    .byte $ac,$ad,$ae,$af,$b8,$b9,$ba,$bb


