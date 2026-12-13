;5th MooNBEAST's try
;trying to escape tearing and move out Joysticks the code from NMI
; 03.03.24 - I've escaped tearing by double write to SCROLL REG after writing to $2006
;          - Draw deck routine is also shrinked
; 11.03.24 - routines for combining a card from Suit and Rank (SR) data; no palette attrib data for pallets yet
; 14.03.24 - attributes to display a correct color of card added; todo: fix deck
; 17.03.24 - Added MakeDeck routine to generate consecutive deck of 52 cards.  
;          - Card's byte is 00SSCCCC bits
;          - fix for Hi byte Rank offset
; 18.03.24 - fix for attributes/palletes for all cards and backs
;          - backs on position 5 and 3 may corrupt lower RANK of black cards, but it won't happen during game
;          - time to move on to game logic
; 21.03.24 - dealing backs completed. some attr adr code is cut to make it faster by fixed values
; ..24--5.08.25 - Various attempts to fix and improve my code, which still should only show the random cards correctly. 
;
; 12.12.26 - yesterday, asked Codex to fix my issues and add all the logic I wanted. It was completed for a day.


; Define PPU Registers
PPU_CONTROL = $2000 ; PPU Control Register 1 (Write)
PPU_MASK = $2001 ; PPU Control Register 2 (Write)
PPU_STATUS = $2002; PPU Status Register (Read)
PPU_SPRRAM_ADDRESS = $2003 ; PPU SPR-RAM Address Register (Write)
PPU_SPRRAM_IO = $2004 ; PPU SPR-RAM I/O Register (Write)
PPU_VRAM_ADDRESS1 = $2005 ; PPU VRAM Address Register 1 (Write)
PPU_VRAM_ADDRESS2 = $2006 ; PPU VRAM Address Register 2 (Write)
PPU_VRAM_IO = $2007 ; VRAM I/O Register (Read/Write)
SPRITE_DMA = $4014 ; Sprite DMA Register
NAME_TABLE_0_ADDRESS    = $2000
WIN_FANFARE_JACKS = 0
WIN_FANFARE_HIGH_HAND = 1
WIN_FANFARE_SHORT = 2
WIN_FANFARE_LONG = 3
WIN_FANFARE_ROYAL_SEQUENCE = 4
debug = 0 ; normal category-specific fanfare routing 1,2 - music debug


  

;.include "macros.s"
.include "my_macros.s"


text_to_draw:
	.asciiz   "VIDEO POKER;BY;MOONBEAST"
text_wins:
  .asciiz   "WINS"
text_game:
  .asciiz   "GAME"
  text_over:
  .asciiz   "OVER"
text_coins:
  .asciiz "COINS"
text_bet:
  .asciiz "BET"
text_paytable_title:
  .asciiz "VIDEO POKER PAYOUT TABLE"
text_paytable_wager_header:
  .asciiz "WAGER"
text_paytable_jacks:
  .asciiz "JACKS OR BETTER"
text_paytable_two_pair:
  .asciiz "TWO PAIR"
text_paytable_three_kind:
  .asciiz "THREE OF A KIND"
text_paytable_straight:
  .asciiz "STRAIGHT"
text_paytable_flush:
  .asciiz "FLUSH"
text_paytable_full_house:
  .asciiz "FULL HOUSE"
text_paytable_four_kind:
  .asciiz "FOUR OF A KIND"
text_paytable_straight_flush:
  .asciiz "STRAIGHT FLUSH"
text_paytable_royal_flush:
  .asciiz "ROYAL FLUSH"

text_options:
  .asciiz    "OPTIONS"

; Write an ASCII label into the right-hand nametable ($2400/$2C00 aliases).
.macro set_vram_text_at page_base, chr_x, chr_y, text
.local loop, end, space, store
  lda $2002
  lda #>(page_base+chr_y*32+chr_x)
  sta $2006
  lda #<(page_base+chr_y*32+chr_x)
  sta $2006
  ldx #0
loop:
  lda text,x
  cmp #0
  beq end
  cmp #$20 ; a space in this CHR set is tile $00
  beq space
  sec
  sbc #$30
  jmp store
space:
  lda #$00
store:
  sta $2007
  inx
  bne loop
end:
.endmacro



.segment "HEADER"
  ; .byte "NES", $1A      ; iNES header identifier
  .byte $4E, $45, $53, $1A
  .byte 2               ; 2x 16KB PRG code
  .byte 1               ; 1x  8KB CHR data
  .byte $01, $00        ; mapper 0, vertical mirroring

.segment "ZEROPAGE"
	seed: .res 5       ; five-byte PRNG state seeded from reset timing
	world: .res 2
	attribs: .res 2
  ; NMI increments FrameCounter; frame_seen lets the main loop process once per frame.
  FrameCounter: .res 1
  frame_seen: .res 1
  ; ReadJoypad0 result and newly pressed edges (current buttons minus previous frame).
  previous_buttons: .res 1
  pressed_buttons: .res 1
  ; Bits 0-4 hold A-selected card positions; cursor_index is the current 0-4 position.
  selected_cards: .res 1
  cursor_index: .res 1
  ; Main prepares a card at draw_index; NMI consumes it only when draw_pending is set.
  draw_index: .res 1
  draw_pending: .res 1
  ; Bit mask of hand positions that should be redrawn after B; held positions are clear.
  redraw_mask: .res 1
  ; 0 = hand awaits its free hold draw; 1 = next B starts a paid hand (also startup state).
  hand_stage: .res 1
  ; Nonzero makes NMI draw tmp_back instead of the face currently in tmp_card.
  face_down_mode: .res 1
  ; 0 = normal play, 1 = opening backs, 2 = opening face cards.
  opening_deal_phase: .res 1
  ; Set after a zero-balance hand ends; blocks card input until a new paid hand.
  game_over: .res 1
  game_over_blink_timer: .res 1
  game_over_visible: .res 1
  game_over_dirty: .res 1
  ; Latches the WINNER message until the next paid hand begins.
  winner_message_active: .res 1
  winner_blink_timer: .res 1
  winner_red: .res 1 ; 0 = white, 1 = bright red
  ; Prompt state for the non-terminal locked-input state (PLACE BET).
  place_bet_active: .res 1
  place_bet_visible: .res 1
  place_bet_blink_timer: .res 1
  ; X coordinate of the card currently being drawn, used for its palette attributes.
  draw_card_x_pos: .res 1
  ; OAM scratch used to place one H hold marker in the center above each selected card.
  marker_oam_offset: .res 1
  marker_card_index: .res 1
  marker_x_pos: .res 1
  marker_y_pos: .res 1
  marker_bit: .res 1
  ; Scratch state for replacing unheld cards while avoiding the held card values.
  hand_index: .res 1
  replacement_index: .res 1
  candidate_card: .res 1
  check_index: .res 1
  check_mask: .res 1
  ; Unsigned 16-bit balance (low byte first), limited by game logic to 0-9999.
  current_coins: .res 2
  ; Unpacked decimal digits, thousands to ones; NMI adds one to get tiles $01-$0A.
  coin_digits: .res 4
  ; Working copy used to convert current_coins to decimal without changing the balance.
  coins_work: .res 2
  ; Set after balance conversions; NMI updates COINS and WAGER together in vblank.
  balances_dirty: .res 1
  ; Current stake and balance are unsigned 16-bit values, low byte first.
  wager_current: .res 2
  ; Unpacked wager digits and scratch copy for decimal display conversion.
  wager_digits: .res 4
  wager_work: .res 2
  ; Zero-page pointer used by NMI when drawing the selected win label.
  win_label_ptr: .res 2
  win_label_dirty: .res 1

  card_addrHi: .res 1
  card_addrLo: .res 1  


  x_deck_pos: .res 2 ;probably not used, todo: check
  y_deck_pos: .res 2 ;probably not used, todo: check 
  y_deck_pos_init: .res 2
  y_pos: .res 2
  cursor_x_pos: .res 1 ;position of underline card's selector, used in calculation of card position
  joy_data: .res 1 ; var for joy data to save cpu cycles

  tmp_card: .res 40 ; temporary CHR data
  tmp_back: .res 40 ; temp back
  tmp_SR: .res 16 ; temp Suit and Rank data
  tmp_pointer: .res 2 ; pointer for any use
  tmp_attr_pos: .res 1
  cur_SR_color: .res 1
  cur_SR_color_add1: .res 1
  cur_SR_color_add2: .res 1

  cur_card_to_draw: .res 1
  tmp_tmp: .res 1
  tmp_suit: .res 1

  the_Deck: .res 54
  the_table: .res 6
  table_status: .res 1

.segment "BSS"
  ; Shows GOOD LUCK from the paid deal until the hand's final draw completes.
  good_luck_active: .res 1
  ; The idle shuffler exchanges four cards per frame until B freezes the deck.
  shuffle_index: .res 1
  shuffle_card_temp: .res 1
  ; Frames to wait after each rendered card (~100 ms at 60 Hz).
  card_delay_timer: .res 1
  ; Frame count and macro step for the Noise-only card-deal effect.
  card_sound_timer: .res 1
  card_sound_step: .res 1
  ; Shared Pulse 1/2 timer/step for button clicks and coin notes.
  button_sound_timer: .res 1
  button_sound_step: .res 1
  ; 0 = generic button sound, 1 = coin melody.
  ; Both effects use the same Pulse channels.
  button_sound_type: .res 1
  ; 16-bit frame timer/step support the approximately 4.6-second long fanfare.
  win_sound_timer: .res 2
  win_sound_step: .res 2
  ; Fanfare ID selected from the final poker category.
  win_sound_type: .res 1
  ; Phase counter for the Royal Flush short/current/long sequence.
  royal_fanfare_phase: .res 1
  ; RAM pointer used to call the selected fanfare start/update handler.
  win_fanfare_ptr: .res 2
  ; Current low root held by Triangle during the higher-hand fanfare.
  win_high_bass_group: .res 1
  ; One-shot GAME OVER effect: 153 frames (~2.55 s) with a falling pitch/fade.
  game_over_sound_timer: .res 1
  game_over_sound_step: .res 1
  ; Winnings and scratch state for evaluating the final five-card poker hand.
  player_wins: .res 2
  win_digits: .res 5
  win_work: .res 2
  hand_category: .res 1
  rank_counts: .res 13
  eval_index: .res 1
  first_suit: .res 1
  flush_flag: .res 1
  straight_flag: .res 1
  pair_count: .res 1
  three_kind_flag: .res 1
  four_kind_flag: .res 1
  distinct_count: .res 1
  sequence_start: .res 1
  sequence_rank: .res 1
  sequence_length: .res 1
  bet_credits: .res 1
  payout_index: .res 1
  ; Decimal payouts for categories 1-9, four digits each, based on wager_current.
  payout_digits: .res 36
  payout_work: .res 2
  payout_row: .res 1
  payout_bet_offset: .res 1
  payout_out_index: .res 1
  payouts_dirty: .res 1
  ; Snapshot of the stake charged at the start of the active hand.
  hand_wager: .res 2
  ; Page 0 is the game, page 1 is the payout table; scroll is pixels 0-248.
  page_mode: .res 1
  page_transition: .res 1 ; 0 idle, 1 scrolling to payout, 2 scrolling back
  page_scroll_x: .res 1
  ppu_ctrl_shadow: .res 1
  payout_draw_row: .res 1 ; NMI scratch for writing the 9 payout rows
  payout_leading_zero: .res 1
  ; Tracks the payout row whose attribute palette follows the blinking winner.
  payout_highlight_dirty: .res 1
  payout_highlight_row: .res 1 ; hand category currently highlighted, 0 = none
  payout_highlight_category: .res 1
  payout_highlight_palette: .res 1
  payout_highlight_y: .res 1
  payout_highlight_addr: .res 1

.segment "VECTORS"
  ;; When an NMI happens (once per frame if enabled) the label nmi:
  .addr nmi
  ;; When the processor first turns on or is reset, it will jump to the label reset:
  .addr reset
  ;; External interrupt IRQ (unused)
  .addr 0

.segment "CHARS"
  .incbin "cards.chr"

.debuginfo      + 

; "nes" linker config requires a STARTUP section, even if it's empty
.segment "STARTUP"

; Main code segment for the program
.segment "CODE"

reset:
  sei		; disable IRQs
  cld		; disable decimal mode
  ldx #$40
  stx $4017	; disable APU frame IRQ
  ldx #$ff 	; Set up stack
  txs		;  .
  inx		; now X = 0 for clearing PPU registers
  stx $2000	; disable NMI
  stx $2001 	; disable rendering
  stx $4010 	; disable DMC IRQs

;; first wait for vblank to make sure PPU is ready
  ldy #0 ; count reset-to-vblank timing as the initial PRNG entropy
vblankwait1:
  iny
  bit $2002
  bpl vblankwait1

;; Cleast all 7 pages of memory from $0000-$07FF
clear_memory:
  lda #$00
  sta $0000, x
  sta $0100, x
  sta $0200, x
  sta $0300, x
  sta $0400, x
  sta $0500, x
  sta $0600, x
  sta $0700, x
  inx
  bne clear_memory

  ; Spread the varying vblank-wait count across the PRNG state after RAM clear.
  sty seed
  tya
  eor #$A5
  sta seed+1
  clc
  adc #$3D
  sta seed+2
  eor #$C7
  sta seed+3
  lda seed
  asl
  eor seed+3
  sta seed+4

; Hide every sprite before writing the cursor and card markers.
  ldx #0
  lda #$F8
hide_oam:
  sta $0200,x
  inx
  inx
  inx
  inx
  bne hide_oam

;; second wait for vblank, PPU is ready after this
vblankwait2:
  bit $2002
  bpl vblankwait2

load_palettes:
	lda	$2002		; read PPU status to reset the high/low latch
	lda	#$3f
	sta	$2006
	lda	#$00
	sta	$2006

	ldx #0 ; transfer the 32 bytes to VRAM
@loop:
	lda palette, x
	sta $2007
	inx
	cpx #32
	bcc @loop
	

	

enable_rendering:


jsr clear_nametable
jsr InitPayoutPage


;todo - write subroutine instad of macros
set_vram_text 1,25, text_coins
; $2B3C mirrors $233C in the main nametable (row 25, column 28).
set_vram_text_at $2800,28,25,text_bet
set_vram_text 27,2, text_wins




;SetAttributes:
 ;read PPU STATUS to rest what?
 LDA $2002
 LDA #$23 ;high byte of 23c0 - first attrib table
 STA $2006 ;
 LDA #$C0
 STA $2006 ; ?
 

;Load Attribute Table for whole screen
    LDA #<attribute
    STA attribs+0
    LDA #>attribute
    STA attribs+1
    LDY #0
    ; THE ISSUE WAS MiSSING ADDRESS OF FIRST ATTRIB TABLE!!
loop:
		lda (attribs),Y 
		lda #0 ; don't forget to remove!! all the attribs=0
        sta $2007
		iny
		cpy #64
		bne loop
    
;Jump to display sprites 2*8,18*8+n, $0B '-', +48 from each other
  clc
  
  ;lda #200
  ;lda #152
  ;lda #104
  ;lda #56
  lda #16
  sta cursor_x_pos
  jsr show_cursor

 





  
	  ;PPUCTRL ($2000)
  ;76543210
  ;| ||||||
  ;| ||||++- Base nametable address
  ;| ||||    (0 = $2000; 1 = $2400; 2 = $2800; 3 = $2C00)
  ;| |||+--- VRAM address increment per CPU read/write of PPUDATA
  ;| |||     (0: increment by 1, going across; 1: increment by 32, going down)
  ;| ||+---- Sprite pattern table address for 8x8 sprites (0: $0000; 1: $1000)
  ;| |+----- Background pattern table address (0: $0000; 1: $1000)
  ;| +------ Sprite size (0: 8x8; 1: 8x16)
  ;|    
  ;+-------- Generate an NMI at the start of the
  ;          vertical blanking interval vblank (0: off; 1: on)

; Begin with five card backs; the first paid B press deals the opening hand.
jsr MakeBack
jsr MakeDeck ; prepare one deck; it will shuffle continuously while waiting for B
lda #0
sta FrameCounter
sta frame_seen
sta previous_buttons
sta selected_cards
sta cursor_index
sta draw_index
sta draw_pending
sta card_delay_timer
sta shuffle_index
sta shuffle_card_temp
sta card_sound_timer
sta card_sound_step
sta button_sound_timer
sta button_sound_step
sta button_sound_type
sta win_sound_timer
sta win_sound_timer+1
sta win_sound_step
sta win_sound_step+1
sta win_sound_type
sta win_high_bass_group
sta game_over_sound_timer
sta game_over_sound_step
sta game_over
sta opening_deal_phase
sta game_over_blink_timer
sta game_over_visible
sta game_over_dirty
sta winner_message_active
sta winner_blink_timer
sta winner_red
sta payout_highlight_dirty
sta payout_highlight_row
sta good_luck_active
sta place_bet_active
sta place_bet_visible
sta place_bet_blink_timer
sta page_mode
sta page_transition
sta page_scroll_x
sta hand_wager
sta hand_wager+1
lda #$1F
sta redraw_mask
lda #$80
sta ppu_ctrl_shadow
lda #1
sta hand_stage
sta face_down_mode
; Start with ten coins and prepare the initial four-digit display (0010).
lda #10
sta current_coins
lda #0
sta current_coins+1
jsr UpdateCoinDigits
lda #0
sta wager_current
sta wager_current+1
jsr UpdateWagerDigits
jsr UpdatePayoutDigits
lda #0
sta player_wins
sta player_wins+1
jsr UpdateWinDigits
lda #1
sta balances_dirty

 lda ppu_ctrl_shadow ; Enable NMI and start on game nametable 0
  sta $2000

;!! SET THE CORRECT SCROLL VALUE AFTER SPECIFYING 
;!! NAMETABLE ADDR/PATTERN ADDR
;!! https://forums.nesdev.org/viewtopic.php?t=17446

LDA #0
STA $2005
STA $2005
  
LDA #%00011110 ; enable sprites, enable background

  ;
;7  bit  0
;---- ----
;BGRs bMmG
;|||| ||||
;|||| |||+- Greyscale (0: normal color, 1: produce a greyscale display)
;|||| ||+-- 1: Show background in leftmost 8 pixels of screen, 0: Hide
;|||| |+--- 1: Show sprites in leftmost 8 pixels of screen, 0: Hide
;|||| +---- 1: Show background
;|||+------ 1: Show sprites

  sta $2001





; Deal each card through the NMI draw queue, one card per frame.
main_loop:
@wait_frame:
  lda FrameCounter
  cmp frame_seen
  beq @wait_frame
  sta frame_seen
  jsr AdvancePayoutScroll

  ; The NMI starts a 6-frame pause after each card is drawn.
  lda card_delay_timer
  beq @skip_card_delay_tick
  dec card_delay_timer
@skip_card_delay_tick:

  ; Advance one step through the compressed four-frame Noise macros.
  lda card_sound_timer
  beq @skip_card_sound_tick
  dec card_sound_timer
  beq @stop_card_sound
  inc card_sound_step
  jsr UpdateCardDealNoise
  jmp @skip_card_sound_tick
@stop_card_sound:
  jsr UpdateAPUChannels ; preserve Pulse channels if the button sound is active
@skip_card_sound_tick:

  ; Advance the shared two-pulse effect; coin mode uses the same timer/mask.
  lda button_sound_timer
  beq @skip_button_sound_tick
  dec button_sound_timer
  beq @stop_button_sound
  inc button_sound_step
  lda button_sound_type
  bne @update_coin_sound
  jsr UpdateControllerSoundFrame
  jmp @skip_button_sound_tick
@update_coin_sound:
  jsr UpdateCoinSoundFrame
  jmp @skip_button_sound_tick
@stop_button_sound:
  lda #0
  sta button_sound_type
  jsr UpdateAPUChannels ; preserve Noise if a card is being dealt
@skip_button_sound_tick:

  ; Advance the win fanfare once per frame.
  lda win_sound_timer
  ora win_sound_timer+1
  beq @skip_win_sound_tick
  sec
  lda win_sound_timer
  sbc #1
  sta win_sound_timer
  lda win_sound_timer+1
  sbc #0
  sta win_sound_timer+1
  lda win_sound_timer
  ora win_sound_timer+1
  beq @stop_win_sound
  inc win_sound_step
  bne :+
  inc win_sound_step+1
:
  jsr UpdateWinFanfareFrame
  jmp @skip_win_sound_tick
@stop_win_sound:
  jsr UpdateAPUChannels
@skip_win_sound_tick:

  ; GAME OVER uses a descending two-pulse tone with a fading Noise layer.
  lda game_over_sound_timer
  beq @skip_game_over_sound_tick
  dec game_over_sound_timer
  beq @stop_game_over_sound
  inc game_over_sound_step
  jsr UpdateGameOverSoundFrame
  jmp @skip_game_over_sound_tick
@stop_game_over_sound:
  jsr UpdateAPUChannels
@skip_game_over_sound_tick:

  ; Toggle the GAME OVER message every half second while the terminal state is set.
  lda game_over
  beq @skip_game_over_blink
  inc game_over_blink_timer
  lda game_over_blink_timer
  cmp #30
  bcc @skip_game_over_blink
  lda #0
  sta game_over_blink_timer
  lda game_over_visible
  eor #1
  sta game_over_visible
  lda #1
  sta game_over_dirty
@skip_game_over_blink:

  ; Alternate WINNER between white and red every 30 frames while it is latched.
  lda winner_message_active
  beq @skip_winner_blink
  inc winner_blink_timer
  lda winner_blink_timer
  cmp #30
  bcc @skip_winner_blink
  lda #0
  sta winner_blink_timer
  lda winner_red
  eor #1
  sta winner_red
  lda #1
  sta game_over_dirty
  sta payout_highlight_dirty
@skip_winner_blink:

  ; Show PLACE BET while input is locked outside GAME OVER. Ignore the brief
  ; card-animation lock so the prompt appears only after the draw is complete.
  jsr UpdatePlaceBetPrompt

  jsr ReadJoypad0
  sta joy_data
  lda previous_buttons
  eor #$FF
  and joy_data
  sta pressed_buttons
  lda joy_data
  sta previous_buttons

  ; Shuffle while waiting for either draw, but freeze the deck on the B edge.
  lda pressed_buttons
  and #$40
  bne @skip_idle_shuffle
  lda opening_deal_phase
  bne @skip_idle_shuffle
  lda draw_pending
  bne @skip_idle_shuffle
  lda card_delay_timer
  bne @skip_idle_shuffle
  lda draw_index
  cmp #5
  bcc @skip_idle_shuffle
  lda page_mode
  ora page_transition
  bne @skip_idle_shuffle
  jsr ShuffleDeckStep
@skip_idle_shuffle:

  ; Play the controller effect for any new button press except Left and Right.
  lda game_over_sound_timer
  bne @skip_button_sound_start ; preserve the GAME OVER sound while it fades
  lda button_sound_type
  bne @skip_button_sound_start ; do not replace the coin melody with a button tone
  lda win_sound_timer
  ora win_sound_timer+1
  bne @skip_button_sound_start ; let the fanfare finish without button SFX
  lda pressed_buttons
  and #$FC ; bits 0-1 are Right/Left
  beq @skip_button_sound_start
  lda pressed_buttons
  and #$20 ; SELECT starts the coin cue below, so don't start a click first
  bne @skip_button_sound_start
  jsr PlayControllerSound
@skip_button_sound_start:

  ; START slides the payout page in or restores the exact game nametable.
  lda pressed_buttons
  and #$10
  beq @after_start
  lda page_transition
  bne @after_start ; ignore START while the page is moving
  lda page_mode
  bne @start_return_to_game
  lda #1
  sta page_transition
  sta payout_highlight_dirty
  jsr hide_all_cursors
  jmp @after_start
@start_return_to_game:
  lda #2
  sta page_transition
  lda #$F8 ; start at pixel 248, one tile before the payout page
  sta page_scroll_x
  lda #$80 ; base nametable 0, then scroll back toward the game
  sta ppu_ctrl_shadow
@after_start:

  ; UP/DOWN adjust the selected stake. Coins are charged when a new hand starts.
  lda pressed_buttons
  and #$08
  beq @check_wager_down
  jsr IncreaseWager
@check_wager_down:
  lda pressed_buttons
  and #$04
  beq @check_game_controls
  jsr DecreaseWager

@check_game_controls:
  ; Payout view and transitions accept wager/coin input only, never card input.
  lda page_mode
  ora page_transition
  bne @check_select
  ; Once the empty-balance hand is over, only wager and coin inputs remain active.
  lda game_over
  beq @check_wager_for_cards
  jmp @check_select
@check_wager_for_cards:
  ; A zero wager disables card navigation and HOLD. UP/DOWN and SELECT remain
  ; available so the player can set a wager or add coins.
  lda wager_current
  ora wager_current+1
  bne @check_card_state
  jmp @check_select
@check_card_state:
  ; Keep cursor movement and HOLD disabled until the two opening passes end.
  lda opening_deal_phase
  bne @check_select
  lda card_delay_timer
  bne @check_select
  ; Face-down cards or a completed second deal disable navigation and HOLD.
  lda face_down_mode
  bne @check_select
  lda hand_stage
  bne @check_select
  ; Also wait until the current five-card draw queue has finished.
  lda draw_pending
  bne @check_select
  lda draw_index
  cmp #5
  bcc @check_select
@controls_enabled:
  ; Right (bit 0) and left (bit 1) move between the five cards.
  lda pressed_buttons
  and #$01
  beq @check_left
  lda cursor_index
  cmp #4
  beq @check_left
  inc cursor_index
  lda cursor_x_pos
  clc
  adc #48
  sta cursor_x_pos
  jsr show_cursor

@check_left:
  lda pressed_buttons
  and #$02
  beq @check_a
  lda cursor_index
  beq @check_a
  dec cursor_index
  lda cursor_x_pos
  sec
  sbc #48
  sta cursor_x_pos
  jsr show_cursor

@check_a:
  lda pressed_buttons
  and #$80
  beq @check_select
  lda #1
  ldx cursor_index
@make_selection_mask:
  cpx #0
  beq @toggle_selection
  asl
  dex
  jmp @make_selection_mask
@toggle_selection:
  eor selected_cards
  sta selected_cards
  jsr show_selected_lines

@check_select:
  lda pressed_buttons
  and #$20
  beq @check_b
  jsr PlayCoinSound ; play on the SELECT edge, even when the balance is capped
  ; Coins can be topped up to 9999; wager is not deducted until a new deal.
  lda current_coins+1
  cmp #$27
  bcc @add_coin
  bne @check_b
  lda current_coins
  cmp #$0F
  bcs @check_b
@add_coin:
  inc current_coins
  bne @coin_added
  inc current_coins+1
@coin_added:
  jsr UpdateCoinDigits
  lda #1
  sta balances_dirty
  jsr RefreshCursorVisibility

@check_b:
  lda page_mode
  ora page_transition
  beq @check_b_pressed
  jmp @prepare_card
@check_b_pressed:
  lda pressed_buttons
  and #$40
  bne @button_b
  jmp @prepare_card
@button_b:
  ; Ignore B until both the opening backs and face-up cards have been drawn.
  lda opening_deal_phase
  beq @check_b_wager
  jmp @prepare_card
@check_b_wager:
  ; Do not allow a new deal while a card is being drawn or in its pause.
  lda draw_pending
  beq @b_queue_clear
  jmp @prepare_card
@b_queue_clear:
  lda draw_index
  cmp #5
  bcs @b_cards_complete
  jmp @prepare_card
@b_cards_complete:
  lda card_delay_timer
  beq @b_delay_complete
  jmp @prepare_card
@b_delay_complete:
  ; The free hold draw uses the hand's saved wager, so it can proceed even if
  ; WAGER was changed to zero while viewing the payout page.
  lda hand_stage
  beq @check_b_balance
  ; B cannot start a paid hand until a nonzero wager is selected.
  lda wager_current
  ora wager_current+1
  bne @check_b_balance
  jmp @prepare_card
@check_b_balance:
  ; Finish the active paid hand even if its wager used the last coin.
  lda current_coins
  ora current_coins+1
  bne @coins_available
  lda game_over
  bne @deal_backs
  lda hand_stage
  beq @free_hold_draw

@deal_backs:
  ; With no coins, deal five face-down backs and hide both cursor rows.
  jsr MakeBack
  lda #0
  sta selected_cards
  lda #1
  sta hand_stage
  sta face_down_mode
  lda #0
  sta opening_deal_phase
  lda #$1F
  sta redraw_mask
  jsr hide_all_cursors
  jsr SetGameOver
  jmp @queue_hand

@coins_available:
  lda hand_stage
  beq @free_hold_draw
  jmp @start_new_hand

@free_hold_draw:
  ; Step 2 is the free draw: replace only unheld cards from the current hand.
  lda selected_cards
  eor #$FF
  and #$1F
  sta redraw_mask
  jsr ReplaceUnheldCards
  jsr show_selected_lines
  lda #1
  sta hand_stage
  jsr ScoreHandAndPay
  ; End GOOD LUCK when the hand resolves; the winner or next-bet status follows.
  lda #0
  sta good_luck_active
  lda #1
  sta game_over_dirty
  ; Once the hand is complete, the next wager cannot exceed the remaining coins.
  ; Keep the active wager intact until this point because it determines payout.
  jsr ClampWagerToCoins
  ; Keep the active game alive through the final draw; end it only if the
  ; completed hand still leaves the player with no coins.
  lda current_coins
  ora current_coins+1
  bne @queue_completed_hand
  jsr SetGameOver
@queue_completed_hand:
  jmp @queue_hand

@start_new_hand:
  ; Step 1 charges the selected wager. Do nothing if the balance is too small.
  lda current_coins+1
  cmp wager_current+1
  bcs @wager_high_sufficient
  jmp @prepare_card
@wager_high_sufficient:
  bne @wager_affordable
  lda current_coins
  cmp wager_current
  bcs @wager_affordable
  jmp @prepare_card
@wager_affordable:
  ; Snapshot the stake so payout-page edits apply only to the next hand.
  lda wager_current
  sta hand_wager
  lda wager_current+1
  sta hand_wager+1
  ; Starting another paid hand clears the terminal state and hides its label.
  lda game_over
  beq @pay_wager
  lda #0
  sta game_over
  sta game_over_visible
  sta game_over_blink_timer
  lda #1
  sta game_over_dirty
@pay_wager:
  lda #0
  sta button_sound_timer
  sta button_sound_step
  sta button_sound_type
  sta player_wins
  sta player_wins+1
  sta winner_message_active
  sta winner_blink_timer
  sta winner_red
  sta payout_highlight_dirty
  sta place_bet_active
  sta place_bet_visible
  sta place_bet_blink_timer
  lda #1
  sta good_luck_active
  lda #0
  sta win_sound_timer
  sta win_sound_timer+1
  sta win_sound_step
  sta win_sound_step+1
  sta game_over_sound_timer
  sta game_over_sound_step
  jsr UpdateAPUChannels ; stop any previous fanfare or GAME OVER sound
  lda #1
  sta game_over_dirty
  jsr UpdateWinDigits
  lda #0
  sta hand_category
  jsr SetWinningName
  sec
  lda current_coins
  sbc hand_wager
  sta current_coins
  lda current_coins+1
  sbc hand_wager+1
  sta current_coins+1
  jsr UpdateCoinDigits
  lda #1
  sta balances_dirty

  ; Reset holds so all five positions are dealt again.
  lda #0
  sta selected_cards
  sta hand_stage
  lda #1
  sta face_down_mode
  sta opening_deal_phase
  jsr MakeBack
  jsr hide_all_cursors
  ; Input stays locked through the back pass and the face-up opening deal.
  lda #$1F
  sta redraw_mask
  ; The idle shuffler froze the deck on B; deal the first five cards from it.
  jsr GetFiveCards

@queue_hand:
  lda #0
  sta draw_index
  sta draw_pending

@prepare_card:
  lda draw_pending
  bne @next_frame
  lda card_delay_timer
  bne @next_frame
@find_draw_slot:
  lda draw_index
  cmp #5
  bcc @draw_slot_available
  lda opening_deal_phase
  cmp #1
  beq @begin_opening_faces
  cmp #2
  beq @finish_opening_deal
  jmp @next_frame
@begin_opening_faces:
  ; All five backs are visible; now reveal the pre-generated random hand.
  lda #2
  sta opening_deal_phase
  lda #0
  sta draw_index
  sta draw_pending
  sta face_down_mode
  lda #$1F
  sta redraw_mask
  jmp @prepare_card
@finish_opening_deal:
  ; The five faces are visible; normal card selection can begin next frame.
  lda #0
  sta opening_deal_phase
  jsr show_cursor
  jmp @next_frame
@draw_slot_available:
  lda #1
  ldx draw_index
@make_draw_mask:
  cpx #0
  beq @check_draw_mask
  asl
  dex
  jmp @make_draw_mask
@check_draw_mask:
  and redraw_mask
  bne @make_card
  inc draw_index
  jmp @find_draw_slot
@make_card:
  lda face_down_mode
  bne @queue_card
  ldy draw_index
  lda the_table,y
  sta cur_card_to_draw
  jsr MakeCard
@queue_card:
  lda #1
  sta draw_pending
  ; Start the deal sound now, before NMI renders this card.
  lda game_over_sound_timer
  bne @skip_card_deal_sound ; do not let card SFX replace the GAME OVER Noise layer
  jsr PlayCardDealSound
@skip_card_deal_sound:

@next_frame:
  jmp main_loop

card_draw_addr:
  .byte $82,$88,$8E,$94,$9A
card_draw_x:
  .byte 16,64,112,160,208

; Keep the deck moving during the wait for a paid deal. Four swaps per frame
; cycle through all 52 positions in about thirteen frames; pressing B freezes it.
.proc ShuffleDeckStep
  jsr ShuffleDeckOneSwap
  jsr ShuffleDeckOneSwap
  jsr ShuffleDeckOneSwap
  jsr ShuffleDeckOneSwap
  rts
.endproc

.proc ShuffleDeckOneSwap
  jsr prng
  jsr range_prng ; returns a card index from 0 through 51
  tay
  ldx shuffle_index
  lda the_Deck,y
  sta shuffle_card_temp
  lda the_Deck,x
  sta the_Deck,y
  lda shuffle_card_temp
  sta the_Deck,x
  inc shuffle_index
  lda shuffle_index
  cmp #52
  bcc @done
  lda #0
  sta shuffle_index
@done:
  rts
.endproc

.proc ReplaceUnheldCards
  ; Use the continually shuffled deck frozen by the player's B press.
  lda #0
  sta replacement_index
  sta hand_index
@hand:
  lda hand_index
  cmp #5
  beq @done

  lda #1
  ldx hand_index
@make_hand_mask:
  cpx #0
  beq @check_hand
  asl
  dex
  jmp @make_hand_mask
@check_hand:
  and selected_cards
  bne @next_hand

@next_candidate:
  ldy replacement_index
  lda the_Deck,y
  sta candidate_card
  inc replacement_index
  lda #1
  sta check_mask
  lda #0
  sta check_index
@check_held:
  lda selected_cards
  and check_mask
  beq @next_held
  ldy check_index
  lda the_table,y
  cmp candidate_card
  beq @next_candidate
@next_held:
  asl check_mask
  inc check_index
  lda check_index
  cmp #5
  bne @check_held

  ldy hand_index
  lda candidate_card
  sta the_table,y
@next_hand:
  inc hand_index
  jmp @hand
@done:
  rts
.endproc

; Convert the binary balance to four decimal digits for the screen display.
.proc UpdateCoinDigits
  lda current_coins
  sta coins_work
  lda current_coins+1
  sta coins_work+1
  lda #0
  sta coin_digits
  sta coin_digits+1
  sta coin_digits+2

@thousands:
  lda coins_work+1
  cmp #$03
  bcc @hundreds
  bne @subtract_thousand
  lda coins_work
  cmp #$E8 ; 1000 = $03E8
  bcc @hundreds
@subtract_thousand:
  sec
  lda coins_work
  sbc #$E8
  sta coins_work
  lda coins_work+1
  sbc #$03
  sta coins_work+1
  inc coin_digits
  jmp @thousands

@hundreds:
  lda coins_work+1
  bne @subtract_hundred
  lda coins_work
  cmp #$64 ; 100
  bcc @tens
@subtract_hundred:
  sec
  lda coins_work
  sbc #$64
  sta coins_work
  lda coins_work+1
  sbc #0
  sta coins_work+1
  inc coin_digits+1
  jmp @hundreds

@tens:
  lda coins_work+1
  bne @subtract_ten
  lda coins_work
  cmp #$0A
  bcc @ones
@subtract_ten:
  sec
  lda coins_work
  sbc #$0A
  sta coins_work
  lda coins_work+1
  sbc #0
  sta coins_work+1
  inc coin_digits+2
  jmp @tens

@ones:
  lda coins_work
  sta coin_digits+3
  rts
.endproc

; Convert wager_current to four decimal digits for the WAGER display.
.proc UpdateWagerDigits
  lda wager_current
  sta wager_work
  lda wager_current+1
  sta wager_work+1
  lda #0
  sta wager_digits
  sta wager_digits+1
  sta wager_digits+2

@thousands:
  lda wager_work+1
  cmp #$03
  bcc @hundreds
  bne @subtract_thousand
  lda wager_work
  cmp #$E8
  bcc @hundreds
@subtract_thousand:
  sec
  lda wager_work
  sbc #$E8
  sta wager_work
  lda wager_work+1
  sbc #$03
  sta wager_work+1
  inc wager_digits
  jmp @thousands

@hundreds:
  lda wager_work+1
  bne @subtract_hundred
  lda wager_work
  cmp #$64
  bcc @tens
@subtract_hundred:
  sec
  lda wager_work
  sbc #$64
  sta wager_work
  lda wager_work+1
  sbc #0
  sta wager_work+1
  inc wager_digits+1
  jmp @hundreds

@tens:
  lda wager_work+1
  bne @subtract_ten
  lda wager_work
  cmp #$0A
  bcc @ones
@subtract_ten:
  sec
  lda wager_work
  sbc #$0A
  sta wager_work
  lda wager_work+1
  sbc #0
  sta wager_work+1
  inc wager_digits+2
  jmp @tens

@ones:
  lda wager_work
  sta wager_digits+3
  rts
.endproc

; Convert the 16-bit player_wins amount to five leading-zero decimal digits.
.proc UpdateWinDigits
  lda player_wins
  sta win_work
  lda player_wins+1
  sta win_work+1
  lda #0
  sta win_digits
  sta win_digits+1
  sta win_digits+2
  sta win_digits+3

@ten_thousands:
  lda win_work+1
  cmp #$27
  bcc @thousands
  bne @subtract_ten_thousand
  lda win_work
  cmp #$10 ; 10000 = $2710
  bcc @thousands
@subtract_ten_thousand:
  sec
  lda win_work
  sbc #$10
  sta win_work
  lda win_work+1
  sbc #$27
  sta win_work+1
  inc win_digits
  jmp @ten_thousands

@thousands:
  lda win_work+1
  cmp #$03
  bcc @hundreds
  bne @subtract_thousand
  lda win_work
  cmp #$E8 ; 1000 = $03E8
  bcc @hundreds
@subtract_thousand:
  sec
  lda win_work
  sbc #$E8
  sta win_work
  lda win_work+1
  sbc #$03
  sta win_work+1
  inc win_digits+1
  jmp @thousands

@hundreds:
  lda win_work+1
  bne @subtract_hundred
  lda win_work
  cmp #$64
  bcc @tens
@subtract_hundred:
  sec
  lda win_work
  sbc #$64
  sta win_work
  lda win_work+1
  sbc #0
  sta win_work+1
  inc win_digits+2
  jmp @hundreds

@tens:
  lda win_work+1
  bne @subtract_ten
  lda win_work
  cmp #$0A
  bcc @ones
@subtract_ten:
  sec
  lda win_work
  sbc #$0A
  sta win_work
  lda win_work+1
  sbc #0
  sta win_work+1
  inc win_digits+3
  jmp @tens

@ones:
  lda win_work
  sta win_digits+4
  rts
.endproc

; Clear the right-page alias ($2C00) and lay out the payout list in descending order.
; The yellow title is at row 3; row 4 stays blank, and the first hand marker
; ($E0) is at PPU $2CE4. Hand rows are two tile rows apart so one payout row
; can blink independently within the PPU's 2x2-tile attribute grid.
.proc InitPayoutPage
  lda $2002
  lda #$2C
  sta $2006
  lda #$00
  sta $2006
  lda #0
  ldx #4 ; clear all 1024 bytes: 960 name-table tiles plus 64 attributes
@clear_page:
  ldy #0
@clear_byte:
  sta $2007
  iny
  bne @clear_byte
  dex
  bne @clear_page

  ; Leave one extra row above the title and a blank row below it.
  set_vram_text_at $2C00,4,3,text_paytable_title
  ; $2F37 is the right-page alias for $2737 (row 25, column 23).
  set_vram_text_at $2C00,23,25,text_paytable_wager_header
  ; Palette 3 is yellow. Apply it to the title's tile row (row 3).
  lda $2002
  lda #$2F
  sta $2006
  lda #$C1 ; mirrored attribute columns covering tile columns 4 through 27
  sta $2006
  lda #$F0 ; palette 3 in the lower half (tile rows 2-3)
  ldx #6
@title_palette:
  sta $2007
  dex
  bne @title_palette
  ; A full tile-$DF rule followed by a blank tile row separates the title
  ; from the first hand.
  lda $2002
  lda #$2C
  sta $2006
  lda #$A0 ; row 5, column 0 in the right-page nametable
  sta $2006
  lda #$DF
  ldx #32
@write_payout_rule:
  sta $2007
  dex
  bne @write_payout_rule
  ; Place the $E0 marker at column 4, then print the hand name from column 5.
  lda $2002
  lda #$2C
  sta card_addrHi
  lda #$E4
  sta card_addrLo
  ldx #9
@write_payout_markers:
  lda $2002
  lda card_addrHi
  sta $2006
  lda card_addrLo
  sta $2006
  lda #$E0
  sta $2007
  clc
  lda card_addrLo
  adc #$40 ; leave a blank tile row for independent row coloring
  sta card_addrLo
  lda card_addrHi
  adc #0
  sta card_addrHi
  dex
  bne @write_payout_markers
  set_vram_text_at $2C00,5,7,text_paytable_royal_flush
  set_vram_text_at $2C00,5,9,text_paytable_straight_flush
  set_vram_text_at $2C00,5,11,text_paytable_four_kind
  set_vram_text_at $2C00,5,13,text_paytable_full_house
  set_vram_text_at $2C00,5,15,text_paytable_flush
  set_vram_text_at $2C00,5,17,text_paytable_straight
  set_vram_text_at $2C00,5,19,text_paytable_three_kind
  set_vram_text_at $2C00,5,21,text_paytable_two_pair
  set_vram_text_at $2C00,5,23,text_paytable_jacks
  rts
.endproc

; Recompute the nine displayed awards from the selected 1-5 coin wager.
.proc UpdatePayoutDigits
  lda wager_current+1
  bne @clear_all
  lda wager_current
  beq @clear_all
  cmp #6
  bcs @clear_all
  sec
  sbc #1
  asl
  sta payout_bet_offset ; word-table column offset: 0, 2, 4, 6, or 8

  lda #0
  sta payout_row ; output rows 0 through 8, in descending payout order
  lda #0
  sta payout_out_index
@category:
  ; Find table offset: category*10 + bet-column offset.
  ldx payout_row
  lda payout_category_order,x
  asl
  sta payout_index ; category*2
  asl
  asl ; category*8
  clc
  adc payout_index ; category*10
  clc
  adc payout_bet_offset
  tax
  lda jacks_better_payouts,x
  sta payout_work
  lda jacks_better_payouts+1,x
  sta payout_work+1
  jsr ConvertPayoutDigits
  clc
  lda payout_out_index
  adc #4
  sta payout_out_index
  inc payout_row
  lda payout_row
  cmp #9
  bne @category
  jmp @mark_dirty

@clear_all:
  lda #0
  ldy #0
@clear_digits:
  sta payout_digits,y
  iny
  cpy #36
  bne @clear_digits
@mark_dirty:
  lda #0
  sta payout_draw_row
  lda #1
  sta payouts_dirty
  rts
.endproc

; Update the payout row's attribute palette to follow the white/red WINNER blink.
; Category IDs are evaluated in normal order; display rows are reversed.
.proc UpdatePayoutHighlight
  lda #0
  sta payout_highlight_dirty

  ; Clear the old highlighted row before applying the current winner row.
  lda payout_highlight_row
  beq @current_winner
  sta payout_highlight_category
  lda #0
  sta payout_highlight_palette
  jsr WritePayoutHighlightAttributes

@current_winner:
  lda winner_message_active
  beq @no_current_winner
  lda hand_category
  beq @no_current_winner
  sta payout_highlight_category
  lda winner_red
  sta payout_highlight_palette
  jsr WritePayoutHighlightAttributes
  lda hand_category
  sta payout_highlight_row
  rts

@no_current_winner:
  lda #0
  sta payout_highlight_row
  rts
.endproc

; Set one two-tile-high payout row to palette 1 (red) or palette 0 (white).
; Rows are spaced by two tiles so the attribute grid can color them separately.
.proc WritePayoutHighlightAttributes
  ; Display row y = 25 - 2*category (Royal Flush is category 9 at row 7).
  lda payout_highlight_category
  asl
  sta payout_highlight_y
  lda #25
  sec
  sbc payout_highlight_y
  sta payout_highlight_y

  ; Attribute table row offset is (tile_y / 4) * 8; x=4 starts at column 1.
  asl
  and #$F8
  clc
  adc #$C1
  sta payout_highlight_addr
  lda #$2F
  sta $2006
  lda payout_highlight_addr
  sta $2006

  lda #0 ; palette 0 restores the normal white text
  ldy payout_highlight_palette
  beq @write_attributes
  lda payout_highlight_y
  and #$02
  beq @top_half
  lda #$50 ; palette 1 in both lower quadrants
  bne @write_attributes
@top_half:
  lda #$05 ; palette 1 in both upper quadrants
@write_attributes:
  ldx #6 ; attribute columns for tile columns 4 through 27
@attribute_loop:
  sta $2007
  dex
  bne @attribute_loop
  rts
.endproc

; Convert payout_work (0-4000) to four unpacked decimal digits at the current
; payout_out_index. These bytes become digit tiles $01-$0A in NMI.
.proc ConvertPayoutDigits
  ldy payout_out_index
  lda #0
  sta payout_digits,y
@thousands:
  lda payout_work+1
  cmp #$03
  bcc @hundreds
  bne @subtract_thousand
  lda payout_work
  cmp #$E8
  bcc @hundreds
@subtract_thousand:
  sec
  lda payout_work
  sbc #$E8
  sta payout_work
  lda payout_work+1
  sbc #$03
  sta payout_work+1
  lda payout_digits,y
  clc
  adc #1
  sta payout_digits,y
  jmp @thousands

@hundreds:
  iny
  lda #0
  sta payout_digits,y
@hundreds_loop:
  lda payout_work+1
  bne @subtract_hundred
  lda payout_work
  cmp #$64
  bcc @tens
@subtract_hundred:
  sec
  lda payout_work
  sbc #$64
  sta payout_work
  lda payout_work+1
  sbc #0
  sta payout_work+1
  lda payout_digits,y
  clc
  adc #1
  sta payout_digits,y
  jmp @hundreds_loop

@tens:
  iny
  lda #0
  sta payout_digits,y
@tens_loop:
  lda payout_work+1
  bne @subtract_ten
  lda payout_work
  cmp #$0A
  bcc @ones
@subtract_ten:
  sec
  lda payout_work
  sbc #$0A
  sta payout_work
  lda payout_work+1
  sbc #0
  sta payout_work+1
  lda payout_digits,y
  clc
  adc #1
  sta payout_digits,y
  jmp @tens_loop

@ones:
  iny
  lda payout_work
  sta payout_digits,y
  rts
.endproc

; Evaluate five cards encoded as 00SSCCCC: ranks 0-12 (2 through Ace), suits 0-3.
; Categories: 0 none, 1 Jacks+, 2 two pair, 3 trips, 4 straight, 5 flush,
; 6 full house, 7 four of a kind, 8 straight flush, 9 royal flush.
.proc EvaluateHand
  lda #0
  sta hand_category
  sta pair_count
  sta three_kind_flag
  sta four_kind_flag
  sta distinct_count
  sta straight_flag
  sta eval_index
  ldx #0
@clear_counts:
  sta rank_counts,x
  inx
  cpx #13
  bne @clear_counts

  lda #1
  sta flush_flag
@count_cards:
  ldy eval_index
  lda the_table,y
  and #$0F
  tax
  inc rank_counts,x

  ldy eval_index
  lda the_table,y
  lsr
  lsr
  lsr
  lsr
  and #$03
  ldy eval_index
  beq @first_suit
  cmp first_suit
  beq @next_card
  lda #0
  sta flush_flag
  jmp @next_card
@first_suit:
  sta first_suit
@next_card:
  inc eval_index
  lda eval_index
  cmp #5
  bcc @count_cards

  ldx #0
@scan_ranks:
  lda rank_counts,x
  beq @next_rank
  inc distinct_count
  cmp #4
  beq @mark_four
  cmp #3
  beq @mark_three
  cmp #2
  beq @mark_pair
  jmp @next_rank
@mark_four:
  lda #1
  sta four_kind_flag
  jmp @next_rank
@mark_three:
  lda #1
  sta three_kind_flag
  jmp @next_rank
@mark_pair:
  inc pair_count
@next_rank:
  inx
  cpx #13
  bne @scan_ranks

  ; Search for five consecutive ranks, then the Ace-low A-2-3-4-5 wheel.
  lda distinct_count
  cmp #5
  bne @classify
  lda #0
  sta sequence_start
@straight_start:
  lda sequence_start
  cmp #9
  bcs @wheel
  sta sequence_rank
  lda #0
  sta sequence_length
@straight_scan:
  ldx sequence_rank
  lda rank_counts,x
  beq @next_straight_start
  inc sequence_rank
  inc sequence_length
  lda sequence_length
  cmp #5
  bne @straight_scan
  lda #1
  sta straight_flag
  jmp @classify
@next_straight_start:
  inc sequence_start
  jmp @straight_start
@wheel:
  lda rank_counts+12
  beq @classify
  lda rank_counts
  beq @classify
  lda rank_counts+1
  beq @classify
  lda rank_counts+2
  beq @classify
  lda rank_counts+3
  beq @classify
  lda #1
  sta straight_flag

@classify:
  lda straight_flag
  beq @check_four
  lda flush_flag
  beq @set_straight
  ; A royal flush is the suited 10-J-Q-K-A sequence (ranks 8 through 12).
  lda rank_counts+8
  beq @set_straight_flush
  lda rank_counts+9
  beq @set_straight_flush
  lda rank_counts+10
  beq @set_straight_flush
  lda rank_counts+11
  beq @set_straight_flush
  lda rank_counts+12
  beq @set_straight_flush
  lda #9
  sta hand_category
  rts
@set_straight_flush:
  lda #8
  sta hand_category
  rts
@set_straight:
  lda #4
  sta hand_category
  rts

@check_four:
  lda four_kind_flag
  beq @check_full_house
  lda #7
  sta hand_category
  rts
@check_full_house:
  lda three_kind_flag
  beq @check_flush
  lda pair_count
  beq @check_flush
  lda #6
  sta hand_category
  rts
@check_flush:
  lda flush_flag
  beq @check_straight
  lda #5
  sta hand_category
  rts
@check_straight:
  lda straight_flag
  beq @check_trips
  lda #4
  sta hand_category
  rts
@check_trips:
  lda three_kind_flag
  beq @check_two_pair
  lda #3
  sta hand_category
  rts
@check_two_pair:
  lda pair_count
  cmp #2
  bcc @check_high_pair
  lda #2
  sta hand_category
  rts
@check_high_pair:
  lda rank_counts+9
  cmp #2
  bcs @set_high_pair
  lda rank_counts+10
  cmp #2
  bcs @set_high_pair
  lda rank_counts+11
  cmp #2
  bcs @set_high_pair
  lda rank_counts+12
  cmp #2
  bcc @no_win
@set_high_pair:
  lda #1
  sta hand_category
  rts
@no_win:
  lda #0
  sta hand_category
  rts
.endproc

; Set player_wins from the IGT 9/6 Jacks or Better table, then add it to coins.
; hand_wager is the stake saved when this paid hand began.
.proc ScoreHandAndPay
  lda #0
  sta player_wins
  sta player_wins+1
  jsr EvaluateHand
  lda hand_category
  bne @has_win
  jsr SetWinningName
  rts
@has_win:

  ; Use the active hand's saved 1-5 credit wager for its payout.
  lda hand_wager+1
  beq :+
  jmp @done
:
  lda hand_wager
  sta bet_credits
  lda bet_credits
  beq @done

  ; Payout table has ten-byte rows (five 16-bit values), indexed by category.
  lda hand_category
  sta payout_index
  asl
  asl
  clc
  adc payout_index ; category * 5
  asl               ; category * 10
  sta payout_index
  lda bet_credits
  sec
  sbc #1
  asl
  clc
  adc payout_index
  tax
  lda jacks_better_payouts,x
  sta player_wins
  lda jacks_better_payouts+1,x
  sta player_wins+1
  jsr UpdateWinDigits
  jsr SetWinningName
  lda #0
  sta winner_blink_timer
  sta winner_red
  lda #1
  sta winner_message_active
  sta game_over_dirty
  sta payout_highlight_dirty
  jsr PlayWinFanfare

  ; Keep the existing 9999-coin balance limit when applying the win.
  clc
  lda current_coins
  adc player_wins
  sta coins_work
  lda current_coins+1
  adc player_wins+1
  sta coins_work+1
  cmp #$27
  bcc @store_balance
  bne @max_balance
  lda coins_work
  cmp #$0F
  bcc @store_balance
@max_balance:
  lda #$0F
  sta current_coins
  lda #$27
  sta current_coins+1
  jmp @refresh_balance
@store_balance:
  lda coins_work
  sta current_coins
  lda coins_work+1
  sta current_coins+1
@refresh_balance:
  jsr UpdateCoinDigits
  lda #1
  sta balances_dirty
@done:
  rts
.endproc

; Full-pay 9/6 Jacks or Better table; one wager coin equals one IGT credit.
; Column is the bet in credits; category row order matches EvaluateHand.
jacks_better_payouts:
  .word 0,0,0,0,0                         ; no winning hand
  .word 1,2,3,4,5                         ; Jacks or Better
  .word 2,4,6,8,10                        ; two pair
  .word 3,6,9,12,15                       ; three of a kind
  .word 4,8,12,16,20                      ; straight
  .word 6,12,18,24,30                     ; flush
  .word 9,18,27,36,45                     ; full house
  .word 25,50,75,100,125                 ; four of a kind
  .word 50,100,150,200,250               ; straight flush
  .word 250,500,750,1000,4000            ; royal flush (max-bet bonus)

; Display order: Royal Flush down to Jacks or Better. The hand evaluator and
; payout matrix keep their original category IDs, so map each display row.
payout_category_order:
  .byte 9,8,7,6,5,4,3,2,1

; NMI destinations for awards at column 24, on payout rows 7, 9, ..., 23.
payout_value_addr_high:
  .byte $2C,$2D,$2D,$2D,$2D,$2E,$2E,$2E,$2E
payout_value_addr_low:
  .byte $F8,$38,$78,$B8,$F8,$38,$78,$B8,$F8

; Name strings use character tiles directly: $00 is a space and $FF ends the string.
winning_name_pointers:
  .word winning_name_empty
  .word winning_name_jacks
  .word winning_name_two_pair
  .word winning_name_three_kind
  .word winning_name_straight
  .word winning_name_flush
  .word winning_name_full_house
  .word winning_name_four_kind
  .word winning_name_straight_flush
  .word winning_name_royal_flush
winning_name_empty:         .byte $FF
winning_name_jacks:         .byte $1A,$11,$13,$1B,$23,0,$1F,$22,0,$12,$15,$24,$24,$15,$22,$FF ; JACKS OR BETTER
winning_name_two_pair:      .byte $24,$27,$1F,0,$20,$11,$19,$22,$FF ; TWO PAIR
winning_name_three_kind:    .byte $24,$18,$22,$15,$15,0,$1F,$16,0,$11,0,$1B,$19,$1E,$14,$FF ; THREE OF A KIND
winning_name_straight:      .byte $23,$24,$22,$11,$19,$17,$18,$24,$FF ; STRAIGHT
winning_name_flush:         .byte $16,$1C,$25,$23,$18,$FF ; FLUSH
winning_name_full_house:    .byte $16,$25,$1C,$1C,0,$18,$1F,$25,$23,$15,$FF ; FULL HOUSE
winning_name_four_kind:     .byte $16,$1F,$25,$22,0,$1F,$16,0,$11,0,$1B,$19,$1E,$14,$FF ; FOUR OF A KIND
winning_name_straight_flush:.byte $23,$24,$22,$11,$19,$17,$18,$24,0,$16,$1C,$25,$23,$18,$FF ; STRAIGHT FLUSH
winning_name_royal_flush:   .byte $22,$1F,$29,$11,$1C,0,$16,$1C,$25,$23,$18,$FF ; ROYAL FLUSH

.proc SetWinningName
  lda hand_category
  asl
  tax
  lda winning_name_pointers,x
  sta win_label_ptr
  lda winning_name_pointers+1,x
  sta win_label_ptr+1
  lda #1
  sta win_label_dirty
  rts
.endproc

.proc SetGameOver
  lda game_over
  bne @done
  lda #1
  sta game_over
  sta game_over_visible
  sta game_over_dirty
  lda #0
  sta game_over_blink_timer
  jsr PlayGameOverSound
@done:
  rts
.endproc

; Blink PLACE BET while the cursor is locked, unless the card queue is active.
; GAME OVER takes precedence and is rendered by the same status-message NMI path.
.proc UpdatePlaceBetPrompt
  lda game_over
  bne @hide_prompt
  lda winner_message_active
  bne @hide_prompt
  lda opening_deal_phase
  bne @hide_prompt
  lda card_delay_timer
  bne @hide_prompt
  lda draw_pending
  bne @hide_prompt
  lda draw_index
  cmp #5
  bcc @hide_prompt
  lda face_down_mode
  bne @show_prompt
  lda hand_stage
  beq @hide_prompt
@show_prompt:
  lda place_bet_active
  bne @tick_prompt
  lda #1
  sta place_bet_active
  sta place_bet_visible
  sta game_over_dirty
  lda #0
  sta place_bet_blink_timer
  rts
@tick_prompt:
  inc place_bet_blink_timer
  lda place_bet_blink_timer
  cmp #30
  bcc @done
  lda #0
  sta place_bet_blink_timer
  lda place_bet_visible
  eor #1
  sta place_bet_visible
  lda #1
  sta game_over_dirty
@done:
  rts
@hide_prompt:
  lda place_bet_active
  beq @done
  lda #0
  sta place_bet_active
  sta place_bet_visible
  sta place_bet_blink_timer
  lda #1
  sta game_over_dirty
  rts
.endproc

; Lower an unaffordable wager to the current balance and refresh its display.
.proc ClampWagerToCoins
  lda wager_current+1
  cmp current_coins+1
  bcc @done ; wager is below the coin balance
  bne @clamp ; high byte is greater
  lda wager_current
  cmp current_coins
  bcc @done
  beq @done ; equal balances need no change
@clamp:
  lda current_coins
  sta wager_current
  lda current_coins+1
  sta wager_current+1
  jsr UpdateWagerDigits
  jsr UpdatePayoutDigits
  lda #1
  sta balances_dirty
@done:
  rts
.endproc

; Increase the wager by one, up to five credits and the available coin balance.
.proc IncreaseWager
  ; Usually lock WAGER during a hand. The payout page can edit the next wager;
  ; hand_wager preserves the amount already committed to the active hand.
  lda hand_stage
  bne @can_change
  lda page_mode
  beq @done
  lda page_transition
  bne @done
@can_change:
  clc
  lda wager_current
  adc #1
  sta wager_work
  lda wager_current+1
  adc #0
  sta wager_work+1

  ; The standard IGT pay table has five bet columns, numbered one through five.
  lda wager_work+1
  bne @done
  lda wager_work
  cmp #6
  bcs @done

  ; Refuse a stake larger than the available coin balance.
  lda current_coins+1
  cmp wager_work+1
  bcc @done
  bne @apply
  lda current_coins
  cmp wager_work
  bcc @done
@apply:
  lda wager_work
  sta wager_current
  lda wager_work+1
  sta wager_current+1
  jsr UpdateWagerDigits
  jsr UpdatePayoutDigits
  lda #1
  sta balances_dirty
@done:
  rts
.endproc

; Reduce the selected wager by one. Coins remain unchanged until a deal.
.proc DecreaseWager
  ; Allow payout-page edits during a hand; hand_wager remains the active stake.
  lda hand_stage
  bne @can_change
  lda page_mode
  beq @done
  lda page_transition
  bne @done
@can_change:
  lda wager_current+1
  bne @can_refund
  lda wager_current
  cmp #1
  bcc @done
@can_refund:
  sec
  lda wager_current
  sbc #1
  sta wager_current
  lda wager_current+1
  sbc #0
  sta wager_current+1
  jsr UpdateWagerDigits
  jsr UpdatePayoutDigits
  lda #1
  sta balances_dirty
@done:
  rts
.endproc

; Refresh OAM after a balance change: hide cursors for face-down cards;
; otherwise preserve HOLD markers and show the lower cursor when input is ready.
.proc RefreshCursorVisibility
  ; The OAM cursors are screen-space sprites, so keep them hidden on the table
  ; page and throughout the slide animation.
  lda page_mode
  ora page_transition
  bne @hide_all
  lda face_down_mode
  bne @hide_all
  lda opening_deal_phase
  bne @hide_all
  jsr show_selected_lines
  lda hand_stage
  bne @hide_bottom
  lda card_delay_timer
  bne @hide_bottom
  lda draw_pending
  bne @hide_bottom
  lda draw_index
  cmp #5
  bcc @hide_bottom
  jsr show_cursor
  rts
@hide_bottom:
  jsr hide_bottom_cursor
  rts
@hide_all:
  jsr hide_all_cursors
  rts
.endproc

; Advance the horizontal nametable offset by one tile per frame. The two
; vertically mirrored nametables form adjacent game and payout pages.
.proc AdvancePayoutScroll
  lda page_transition
  cmp #1
  beq @to_payout
  cmp #2
  beq @to_game
  rts

@to_payout:
  lda page_scroll_x
  clc
  adc #8
  sta page_scroll_x
  bcc @done
  ; Pixel offset 256 is represented as nametable 1 with scroll zero.
  lda #0
  sta page_scroll_x
  lda #$81
  sta ppu_ctrl_shadow
  lda #1
  sta page_mode
  lda #0
  sta page_transition
  rts

@to_game:
  lda page_scroll_x
  sec
  sbc #8
  sta page_scroll_x
  bne @done
  lda #0
  sta page_mode
  sta page_transition
  lda #$80
  sta ppu_ctrl_shadow
  jsr RefreshCursorVisibility
@done:
  rts
.endproc

;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;
;
; NMI ROUTINE
;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;

nmi:
pha         ; back up registers (important)
     txa
     pha
     tya
     pha
  ; Copy the prepared sprite page to PPU OAM at the start of every frame.
  lda	#$00		; set the low byte (00) of the RAM address
	sta	$2003
	lda	#$02		; set the high byte (02) of the RAM address 
	sta	$4014		; start the transfer
  ; Main prepares both digit arrays and sets one flag. NMI writes the pair
  ; together so coins and wager cannot be shown from different input updates.
  ; Restore scroll after using $2006 to set each PPU destination.
  lda balances_dirty
  beq @try_payout_table
  lda $2002
  lda #$23
  sta $2006
  lda #$42
  sta $2006
  ldx #0
@coin_digit:
  lda coin_digits,x
  clc
  adc #1 ; tile $01 is zero, tile $0A is nine
  sta $2007
  inx
  cpx #4
  bne @coin_digit
  lda $2002
  lda #$23
  sta $2006
  lda #$5B
  sta $2006
  ldx #0
@wager_digit:
  lda wager_digits,x
  clc
  adc #1 ; tile $01 is zero, tile $0A is nine
  sta $2007
  inx
  cpx #4
  bne @wager_digit
  lda $2002
  lda #$20
  sta $2006
  lda #$7A ; row 3, column 26: PPU address $207A
  sta $2006
  ldx #0
  ldy #0 ; becomes nonzero after the first significant winnings digit
@player_wins_digit:
  lda win_digits,x
  bne @significant_win_digit
  cpy #0
  bne @write_win_digit
  cpx #4 ; show a single zero when winnings are exactly zero
  beq @write_win_digit
  lda #0 ; tile $00 is blank, so suppress leading zeroes
  sta $2007
  jmp @next_win_digit
@significant_win_digit:
  ldy #1
@write_win_digit:
  clc
  adc #1 ; tile $01 is zero, tile $0A is nine
  sta $2007
@next_win_digit:
  inx
  cpx #5
  bne @player_wins_digit
  lda #0
  sta balances_dirty
  sta $2005
  sta $2005 ; restore scroll after writing through $2006
  jmp @nmi_done

@try_payout_table:
  ; Keep hidden-table writes out of ordinary gameplay frames. During a slide
  ; or while the table is open, update only one row per NMI to protect vblank.
  lda page_mode
  ora page_transition
  bne :+
  jmp @try_game_over
:
  lda payout_highlight_dirty
  beq @check_payout_digits
  jsr UpdatePayoutHighlight
@check_payout_digits:
  lda payouts_dirty
  beq @try_game_over
@draw_payout_table:
  ; Show the current wager at PPU $2F5B on the payout page.
  lda $2002
  lda #$2F
  sta $2006
  lda #$5B ; row 26, column 27 on the payout page
  sta $2006
  lda wager_current
  clc
  adc #1
  sta $2007

@write_payout_row:
  ldx payout_draw_row
  lda payout_value_addr_high,x
  sta $2006
  lda payout_value_addr_low,x
  sta $2006
  txa
  asl
  asl ; four decimal digits per payout row
  tay
  lda #0
  sta payout_leading_zero
  ldx #0
@payout_digit:
  lda payout_digits,y
  bne @payout_nonzero
  lda payout_leading_zero
  bne @write_payout_digit
  cpx #3
  beq @write_payout_digit ; show one zero for a zero payout
  lda #0 ; tile $00 is blank: suppress leading zeroes
  sta $2007
  jmp @next_payout_digit
@payout_nonzero:
  lda #1
  sta payout_leading_zero
  lda payout_digits,y
@write_payout_digit:
  clc
  adc #1 ; digit 0 maps to tile $01
  sta $2007
@next_payout_digit:
  iny
  inx
  cpx #4
  bne @payout_digit
  inc payout_draw_row
  lda payout_draw_row
  cmp #9
  bcc @payout_row_done
  lda #0
  sta payout_draw_row
  sta payouts_dirty
@payout_row_done:
  lda #0
  sta $2005
  sta $2005
  jmp @nmi_done

@try_game_over:
  ; Draw the active status message (GAME OVER, PLAYER WINS, or PLACE BET).
  lda game_over_dirty
  bne @status_message_dirty
  jmp @try_win_label
@status_message_dirty:
  lda #0
  sta game_over_dirty
  lda game_over
  beq @status_not_game_over
  lda game_over_visible
  bne @show_game_over
  jmp @clear_status_message
@show_game_over:
  jmp @draw_game_over
@status_not_game_over:
  lda winner_message_active
  beq @check_good_luck
  jmp @draw_player_wins
@check_good_luck:
  lda good_luck_active
  beq @check_place_bet
  jmp @draw_good_luck
@check_place_bet:
  lda place_bet_active
  bne @check_place_bet_visible
  jmp @clear_status_message
@check_place_bet_visible:
  lda place_bet_visible
  bne @show_place_bet
  jmp @clear_status_message
@show_place_bet:
  jmp @draw_place_bet

@draw_player_wins:
  lda winner_red
  beq @draw_winner_white
  jsr SetStatusRedAttributes
  jmp @write_winner_text
@draw_winner_white:
  jsr SetStatusWhiteAttributes
@write_winner_text:
  jsr SetStatusFirstLine
  lda #$27 ; W
  sta $2007
  lda #$19 ; I
  sta $2007
  lda #$1E ; N
  sta $2007
  lda #$1E ; N
  sta $2007
  lda #$15 ; E
  sta $2007
  lda #$22 ; R
  sta $2007
  ; Remove the trailing part of the previous PLAYER WINS label.
  lda #0
  ldx #5
@clear_winner_tail:
  sta $2007
  dex
  bne @clear_winner_tail
  ; Clear the second line so BET or OVER cannot remain below WINNER.
  jsr SetStatusSecondLine
  lda #0
  ldx #4
@clear_winner_second_line:
  sta $2007
  dex
  bne @clear_winner_second_line
  jmp @restore_game_over_scroll

@draw_good_luck:
  jsr SetStatusWhiteAttributes
  jsr SetStatusFirstLine
  lda #$17 ; G
  sta $2007
  lda #$1F ; O
  sta $2007
  sta $2007
  lda #$14 ; D
  sta $2007
  ; Clear the rest of the longer PLAYER WINS line.
  lda #0
  ldx #7
@clear_good_luck_tail:
  sta $2007
  dex
  bne @clear_good_luck_tail
  jsr SetStatusSecondLine
  lda #$1C ; L
  sta $2007
  lda #$25 ; U
  sta $2007
  lda #$13 ; C
  sta $2007
  lda #$1B ; K
  sta $2007
  jmp @restore_game_over_scroll

@draw_place_bet:
  jsr SetStatusWhiteAttributes
  jsr SetStatusFirstLine
  ; PLACE at PPU $2041.
  lda #$20 ; P
  sta $2007
  lda #$1C ; L
  sta $2007
  lda #$11 ; A
  sta $2007
  lda #$13 ; C
  sta $2007
  lda #$15 ; E
  sta $2007
  ; Erase the rest of the longer PLAYER WINS line.
  lda #0
  ldx #6
@clear_place_bet_tail:
  sta $2007
  dex
  bne @clear_place_bet_tail
  ; BET at PPU $2081.
  jsr SetStatusSecondLine
  lda #$12 ; B
  sta $2007
  lda #$15 ; E
  sta $2007
  lda #$24 ; T
  sta $2007
  lda #0 ; erase the fourth character left by OVER
  sta $2007
  jmp @restore_game_over_scroll
@draw_game_over:
  jsr SetStatusWhiteAttributes
  jsr SetStatusFirstLine
  lda #$17 ; G
  sta $2007
  lda #$11 ; A
  sta $2007
  lda #$1D ; M
  sta $2007
  lda #$15 ; E
  sta $2007
  lda #0 ; erase trailing characters left by PLAYER WINS
  ldx #7
@clear_game_over_tail:
  sta $2007
  dex
  bne @clear_game_over_tail
  jsr SetStatusSecondLine
  lda #$1F ; O
  sta $2007
  lda #$26 ; V
  sta $2007
  lda #$15 ; E
  sta $2007
  lda #$22 ; R
  sta $2007
  jmp @restore_game_over_scroll
@clear_status_message:
  jsr SetStatusWhiteAttributes
  jsr SetStatusFirstLine
  lda #0
  ldx #11
@clear_status_first_line:
  sta $2007
  dex
  bne @clear_status_first_line
  jsr SetStatusSecondLine
  lda #0
  ldx #4
@clear_status_second_line:
  sta $2007
  dex
  bne @clear_status_second_line
@restore_game_over_scroll:
  lda #0
  sta $2005
  sta $2005
  jmp @nmi_done

@try_win_label:
  ; Copy the selected tile string at $2102 and set palette 3 for yellow text.
  lda win_label_dirty
  bne @write_win_label
  jmp @try_card
@write_win_label:
  lda #0
  sta win_label_dirty
  lda $2002
  lda #$21
  sta $2006
  lda #$02
  sta $2006
  ldy #0
  ldx #15
@write_win_name:
  lda (win_label_ptr),y
  cmp #$FF
  beq @blank_win_name
  sta $2007
  iny
  dex
  bne @write_win_name
  jmp @set_win_name_palette
@blank_win_name:
  lda #0
@clear_win_name:
  sta $2007
  dex
  bne @clear_win_name

@set_win_name_palette:
  ; Attribute bytes $23D0-$23D4 cover the top half of the label row.
  lda $2002
  lda #$23
  sta $2006
  lda #$D0
  sta $2006
  lda player_wins
  ora player_wins+1
  beq @restore_win_name_palette
  lda #$0C ; palette 3 on columns 2-3
  sta $2007
  lda #$0F ; palette 3 on columns 4-15
  sta $2007
  sta $2007
  sta $2007
  lda #$03 ; palette 3 on columns 16-17
  sta $2007
  ; Palette 3 is already yellow from the startup palette upload. Avoid
  ; addressing $3Fxx here: that also changes PPU nametable scroll state.
  jmp @restore_win_name_scroll
@restore_win_name_palette:
  lda #0
  ldx #5
@clear_win_name_palette:
  sta $2007
  dex
  bne @clear_win_name_palette
@restore_win_name_scroll:
  lda #0
  sta $2005
  sta $2005
  jmp @nmi_done

@try_card:
  ; MakeCard has filled tmp_card in the main loop. ShowCard writes it at the
  ; position selected by draw_index, then NMI releases the buffer for reuse.
  lda draw_pending
  beq @nmi_done
  lda #$21
  sta card_addrHi
  ldy draw_index
  lda card_draw_addr,y
  sta card_addrLo
  lda face_down_mode
  beq @draw_face
  lda draw_index
  sta table_status
  jsr DrawCardsTableBuf
  jmp @card_drawn
@draw_face:
  lda card_draw_x,y
  sta draw_card_x_pos
  jsr ShowCard
@card_drawn:
  lda #0
  sta draw_pending
  lda #6 ; about 100 ms at 60 Hz before the next card can be queued
  sta card_delay_timer
  inc draw_index

@nmi_done:
  ; Apply the current horizontal nametable scroll after any $2006 updates.
  lda $2002
  lda ppu_ctrl_shadow
  sta $2000
  lda page_scroll_x
  sta $2005
  lda #0
  sta $2005
  inc FrameCounter


   pla            ; restore regs and exit
   tay
   pla
   tax
   pla
rti




; Palette 1 is the bright-red text palette reserved for PLAYER WINS.
.proc SetStatusRedAttributes
  lda $2002
  lda #$23
  sta $2006
  lda #$C0
  sta $2006
  lda #$50 ; palette 1 for columns 0-11 on tile row 2
  sta $2007
  sta $2007
  sta $2007
  rts
.endproc

; Restore the default white palette for all status messages except a win.
.proc SetStatusWhiteAttributes
  lda $2002
  lda #$23
  sta $2006
  lda #$C0
  sta $2006
  lda #0
  sta $2007
  sta $2007
  sta $2007
  rts
.endproc

.proc SetStatusFirstLine
  lda $2002
  lda #$20
  sta $2006
  lda #$41 ; PPU $2041
  sta $2006
  rts
.endproc

.proc SetStatusSecondLine
  lda $2002
  lda #$20
  sta $2006
  lda #$81 ; PPU $2081
  sta $2006
  rts
.endproc

; "Noise Body" volume macro from the FamiTracker export.
card_deal_noise_volume_sequence:
  .byte 14,8,2,0 ; sampled across the original 15-step envelope

; Fixed arpeggio macro on Noise, written directly as the APU period index.
card_deal_noise_period_sequence:
  .byte 11,8,5,4 ; sampled across the original 15-step pitch envelope

; Apply the current Noise volume macro and fixed noise-pitch macro.
.proc UpdateCardDealNoise
  ldx card_sound_step
  lda card_deal_noise_volume_sequence,x
  ora #$30 ; halt length counter and use constant volume
  sta $400C
  lda card_deal_noise_period_sequence,x
  sta $400E ; noise mode 0, selected period from the export's fixed arp
  rts
.endproc

; Start only the Noise "Noise Body" layer from the exported effect.
.proc PlayCardDealSound
  lda #0
  sta card_sound_step
  lda #4 ; finish the compressed Noise envelope in about 4 frames
  sta card_sound_timer
  jsr UpdateAPUChannels ; include Pulse channels if the button sound is active
  jsr UpdateCardDealNoise ; begin with noise volume 14 and period 11
  lda #0
  sta $400F ; reset the Noise length/envelope state
  rts
.endproc

; Pulse 1 decay shaped after sfx12.wav, extended by one frame.
button_pulse1_volume_sequence:
  .byte 10,12,10,8,5,0

; A quieter second voice fills out the tone without changing Pulse 1.
button_pulse2_volume_sequence:
  .byte 5,6,5,4,2,0

; Update the original ~1.13 kHz Pulse 1 and its quarter-tone-lower partner.
.proc UpdateControllerSoundFrame
  ldx button_sound_step
  lda button_pulse1_volume_sequence,x
  ora #$70 ; 25% duty, constant volume, length counter halted
  sta $4000
  lda button_pulse2_volume_sequence,x
  ora #$B0 ; 50% duty, quieter second voice
  sta $4004
  rts
.endproc

; Paired coin melody transcribed from coin_single_track.mid.
; Timed to 8, 3, and 4 NTSC frames (~250 ms total at 60 Hz).
coin_pulse1_low:  .byte $64,$5E,$3E ; C#6, D6, A6
coin_pulse1_high: .byte $00,$00,$00
coin_pulse2_low:  .byte $7E,$70,$64 ; A5, B5, C#6
coin_pulse2_high: .byte $00,$00,$00

.proc UpdateCoinSoundFrame
  lda button_sound_step
  beq @first_note
  cmp #8
  beq @second_note
  cmp #11
  beq @third_note
  rts ; hold the current notes until the MIDI event boundary
@first_note:
  ldx #0
  jmp @write_note
@second_note:
  ldx #1
  jmp @write_note
@third_note:
  ldx #2
@write_note:
  lda coin_pulse1_low,x
  sta $4002
  lda coin_pulse1_high,x
  sta $4003
  lda coin_pulse2_low,x
  sta $4006
  lda coin_pulse2_high,x
  sta $4007
@done:
  rts
.endproc

; SELECT plays only the coin melody, replacing any shorter Pulse effect.
.proc PlayCoinSound
  lda #0
  sta button_sound_timer
  sta button_sound_step
  sta button_sound_type
  sta win_sound_timer
  sta win_sound_timer+1
  sta win_sound_step
  sta win_sound_step+1
  sta game_over_sound_timer
  sta game_over_sound_step
  jsr StartCoinSound
  rts
.endproc

; Start the 250 ms MIDI-derived coin phrase directly on SELECT.
.proc StartCoinSound
  lda #0
  sta button_sound_step
  lda #15 ; 8 + 3 + 4 frames, about 250 ms at 60 Hz
  sta button_sound_timer
  lda #1
  sta button_sound_type
  jsr UpdateAPUChannels
  ldx #0 ; set the coin melody's initial Pulse volume
  lda button_pulse1_volume_sequence,x
  ora #$70
  sta $4000
  lda button_pulse2_volume_sequence,x
  ora #$B0
  sta $4004
  jsr UpdateCoinSoundFrame ; start on C#6 over A5
  rts
.endproc

; Rebuild the APU enable mask so the button tone and card noise can overlap.
.proc UpdateAPUChannels
  lda #0
  ldx card_sound_timer
  beq @check_button_sound
  ora #$08 ; Noise for the card-deal sound
@check_button_sound:
  ldx button_sound_timer
  beq @check_win_sound
  ora #$03 ; Pulse 1 and Pulse 2 for eligible controller buttons
@check_win_sound:
  ldx win_sound_timer
  bne @win_sound_active
  ldx win_sound_timer+1
  beq @check_game_over_sound
@win_sound_active:
  ora #$07 ; Pulse 1, Pulse 2, and Triangle for the win fanfare
@check_game_over_sound:
  ldx game_over_sound_timer
  beq @write_enable_mask
  ora #$0B ; Pulse 1, Pulse 2, and Noise for the GAME OVER effect
@write_enable_mask:
  sta $4015
  rts
.endproc

; A slow chromatic descent gives the reference's sustained, falling failure tone.
; One semitone is held for eight frames; the last column reaches silence.
game_over_pulse1_volume:
  .byte 12,12,11,10,9,8,7,6,5,5,4,4,3,3,2,2,1,1,1,0
game_over_pulse2_volume:
  .byte 4,4,4,3,3,3,2,2,2,2,1,1,1,1,1,0,0,0,0,0
game_over_noise_volume:
  .byte 12,11,10,9,8,7,6,5,4,3,2,1,0,0,0,0,0,0,0,0
game_over_noise_period:
  .byte 4,4,5,5,6,6,7,7,8,8,9,9,10,10,11,11,12,12,13,13

; Descending pulse periods, starting at A4 and ending near D3 (NTSC timer values).
game_over_pulse1_period_low:
  .byte $FD,$0C,$1C,$2D,$3F,$52,$67,$7C,$93,$AB,$C4,$DF,$FB,$1A,$3A,$5C,$80,$A6,$CE,$F9
game_over_pulse1_period_high:
  .byte $00,$01,$01,$01,$01,$01,$01,$01,$01,$01,$01,$01,$01,$02,$02,$02,$02,$02,$02,$02
; The quieter second pulse follows the same notes one octave lower.
game_over_pulse2_period_low:
  .byte $FB,$1A,$3A,$5C,$80,$A6,$CE,$F9,$26,$56,$89,$BF,$F8,$34,$74,$B8,$00,$4D,$9D,$F3
game_over_pulse2_period_high:
  .byte $01,$02,$02,$02,$02,$02,$02,$02,$03,$03,$03,$03,$03,$04,$04,$04,$05,$05,$05,$05

; Update the fade each frame and change both pitches every eight frames.
.proc UpdateGameOverSoundFrame
  lda game_over_sound_step
  lsr
  lsr
  lsr ; divide frame count by eight to select the current note/envelope step
  tax
  lda game_over_pulse1_volume,x
  ora #$70 ; Pulse 1: 25% duty, constant volume
  sta $4000
  lda game_over_pulse2_volume,x
  ora #$B0 ; Pulse 2: 50% duty, constant volume
  sta $4004
  lda game_over_noise_volume,x
  ora #$30 ; Noise: halt length counter and use constant volume
  sta $400C
  lda game_over_noise_period,x
  sta $400E

  lda game_over_sound_step
  and #$07
  bne @done ; avoid restarting the pulse waveform on every frame
  lda game_over_sound_step
  lsr
  lsr
  lsr
  tax
  lda game_over_pulse1_period_low,x
  sta $4002
  lda game_over_pulse1_period_high,x
  sta $4003
  lda game_over_pulse2_period_low,x
  sta $4006
  lda game_over_pulse2_period_high,x
  sta $4007
@done:
  rts
.endproc

; Start the one-shot GAME OVER effect and take priority over short SFX.
.proc PlayGameOverSound
  lda #0
  sta card_sound_timer
  sta card_sound_step
  sta button_sound_timer
  sta button_sound_step
  sta button_sound_type
  sta win_sound_timer
  sta win_sound_timer+1
  sta win_sound_step
  sta win_sound_step+1
  sta game_over_sound_step
  lda #153 ; about 2.55 seconds at 60 Hz
  sta game_over_sound_timer
  jsr UpdateAPUChannels
  lda #0
  sta $4001 ; disable pulse hardware sweeps
  sta $4005
  lda #$7C ; initial Pulse 1 volume 12
  sta $4000
  lda #$B4 ; initial Pulse 2 volume 4
  sta $4004
  lda #$3C ; initial Noise volume 12
  sta $400C
  lda #4
  sta $400E ; white noise, medium-high rate for the attack
  lda #0
  sta $400F ; reset the Noise length/envelope state
  jsr UpdateGameOverSoundFrame ; start on the first descending tone
  rts
.endproc

; Category IDs: Jacks keeps its phrase unless a debug mode overrides it;
; Two Pair/Trips use short, Straight-Full House use current, Four Kind+ long,
; and Royal Flush plays short, current, then long.
win_fanfare_by_category:
  .byte WIN_FANFARE_JACKS
.if debug = 2
  .byte WIN_FANFARE_ROYAL_SEQUENCE ; debug: audition the Royal sequence on Jacks
.else
.if debug = 1
  .byte WIN_FANFARE_LONG ; debug: use Jacks or Better to audition fanfare_long
.else
  .byte WIN_FANFARE_JACKS
.endif
.endif
  .byte WIN_FANFARE_SHORT,WIN_FANFARE_SHORT
  .byte WIN_FANFARE_HIGH_HAND,WIN_FANFARE_HIGH_HAND,WIN_FANFARE_HIGH_HAND
  .byte WIN_FANFARE_LONG,WIN_FANFARE_LONG,WIN_FANFARE_ROYAL_SEQUENCE
win_fanfare_lengths:
  .word 105,108,56,276,440 ; original, current, short, long, Royal sequence
win_fanfare_start_handlers:
  .word StartJacksWinFanfare,StartHighHandWinFanfare
  .word StartShortWinFanfare,StartLongWinFanfare,StartRoyalWinFanfare
win_fanfare_update_handlers:
  .word UpdateJacksWinFanfare,UpdateHighHandWinFanfare
  .word UpdateShortWinFanfare,UpdateLongWinFanfare,UpdateRoyalWinFanfare

; Both handler tables share this indirect-call trampoline.
.proc CallWinFanfareHandler
  jmp (win_fanfare_ptr)
.endproc

.proc DispatchWinFanfareStart
  lda win_sound_type
  asl
  tax
  lda win_fanfare_start_handlers,x
  sta win_fanfare_ptr
  lda win_fanfare_start_handlers+1,x
  sta win_fanfare_ptr+1
  jsr CallWinFanfareHandler
  rts
.endproc

.proc UpdateWinFanfareFrame
  lda win_sound_type
  asl
  tax
  lda win_fanfare_update_handlers,x
  sta win_fanfare_ptr
  lda win_fanfare_update_handlers+1,x
  sta win_fanfare_ptr+1
  jsr CallWinFanfareHandler
  rts
.endproc

win_fanfare_pulse1_low: .byte $D5,$A9,$8E,$6A,$7E,$64,$86,$70 ; C5,E5,G5,C6,A5,C#6,G#5,B5
win_fanfare_pulse1_high:.byte $00,$00,$00,$00,$00,$00,$00,$00
win_fanfare_pulse2_low: .byte $1C,$1C,$A9,$8E,$C9,$7E,$E1,$86 ; G4,G4,E5,G5,C#5,A5,B4,G#5
win_fanfare_pulse2_high:.byte $01,$01,$00,$00,$00,$00,$00,$00
win_fanfare_triangle_low: .byte $AB,$AB,$AB,$AB,$5C,$5C,$A6,$A6 ; C3,C3,C3,C3,F#2,F#2,E2,E2
win_fanfare_triangle_high:.byte $01,$01,$01,$01,$02,$02,$02,$02

; High-hand motif: G5 x5, A5, B5, with the requested third below on Pulse 2.
high_hand_pulse1_low:  .byte $8E,$8E,$8E,$8E,$8E,$7E,$70
high_hand_pulse1_high: .byte $00,$00,$00,$00,$00,$00,$00
high_hand_pulse2_low:  .byte $A9,$A9,$A9,$A9,$A9,$96,$86 ; E5 x5, F#5, G#5
high_hand_pulse2_high: .byte $00,$00,$00,$00,$00,$00,$00
high_hand_bass_group:  .byte 0,0,0,0,0,1,2 ; C, C, C, C, C, D, E
; Hold a low Triangle root so the bottom voice reads as bass, not a fast arpeggio.
high_hand_triangle_low:  .byte $56,$F9,$A6 ; C2, D2, E2
high_hand_triangle_high: .byte $03,$02,$02

; fanfare_short MIDI: five C-major triad hits, C-sharp major, then C major.
; The three voices use Pulse 1, Pulse 2, and Triangle timer periods.
short_win_pulse1_low:  .byte $8E,$8E,$8E,$8E,$8E,$86,$8E ; G5, G#5
short_win_pulse1_high: .byte $00,$00,$00,$00,$00,$00,$00
short_win_pulse2_low:  .byte $A9,$A9,$A9,$A9,$A9,$9F,$A9 ; E5, F5
short_win_pulse2_high: .byte $00,$00,$00,$00,$00,$00,$00
short_win_triangle_low:  .byte $6A,$6A,$6A,$6A,$6A,$64,$6A ; C5, C#5
short_win_triangle_high: .byte $00,$00,$00,$00,$00,$00,$00
short_win_event_frames: .byte 9,12,15,18,30,43

; fanfare_long MIDI, arranged as the original nine note/chord events.
; Triangle doubles the lowest voice one octave down as the bass line.
long_win_pulse1_low:  .byte $AB,$52,$1C,$D5,$E1,$D5,$D5,$D5,$D5 ; C4,E4,G4,C5,B4...
long_win_pulse1_high: .byte $01,$01,$01,$00,$00,$00,$00,$00,$00
long_win_pulse2_low:  .byte $00,$00,$52,$1C,$1C,$1C,$1C,$1C,$1C ; E4/G4 chord voice
long_win_pulse2_high: .byte $00,$00,$01,$01,$01,$01,$01,$01,$01
long_win_triangle_low:  .byte $AB,$52,$52,$52,$3F,$52,$52,$52,$52 ; C3,E3,E3,E3,F3...
long_win_triangle_high: .byte $01,$01,$01,$01,$01,$01,$01,$01,$01
long_win_pulse2_enabled: .byte 0,0,1,1,1,1,1,1,1
long_win_triangle_enabled: .byte 1,1,1,1,1,1,1,1,1
long_win_event_frames: .byte 35,58,69,104,138,161,173,184,196,207,219
long_win_event_notes:  .byte 1,2,3,4,5,$FF,6,$FF,7,$FF,8 ; $FF marks rests

; Last six frames fade both pulse voices to silence.
win_fanfare_fade_pulse1: .byte 8,7,6,4,2,0
win_fanfare_fade_pulse2: .byte 6,5,4,3,1,0

; Load harmonized note X into the two pulse channels and Triangle.
.proc SetWinFanfareChord
  lda win_fanfare_pulse1_low,x
  sta $4002
  lda win_fanfare_pulse1_high,x
  sta $4003
  lda win_fanfare_pulse2_low,x
  sta $4006
  lda win_fanfare_pulse2_high,x
  sta $4007
  lda win_fanfare_triangle_low,x
  sta $400A
  lda win_fanfare_triangle_high,x
  sta $400B
  rts
.endproc

; Start handlers share the same Pulse/Triangle volume, duty, and channel setup.
.proc StartJacksWinFanfare
  ldx #0
  jsr SetWinFanfareChord
  rts
.endproc

.proc SetHighHandWinChord
  lda high_hand_pulse1_low,x
  sta $4002
  lda high_hand_pulse1_high,x
  sta $4003
  lda high_hand_pulse2_low,x
  sta $4006
  lda high_hand_pulse2_high,x
  sta $4007
  lda high_hand_bass_group,x
  cmp win_high_bass_group
  beq @done ; keep the same bass root sustained through repeated G5 notes
  sta win_high_bass_group
  jsr SetHighHandBassNote
@done:
  rts
.endproc

.proc SetHighHandBassNote
  ; One Triangle note is held until the chord root changes.
  ldx win_high_bass_group
  lda high_hand_triangle_low,x
  sta $400A
  lda high_hand_triangle_high,x
  sta $400B
  rts
.endproc

.proc StartHighHandWinFanfare
  lda #$FF ; force the initial C2 root to be written
  sta win_high_bass_group
  ldx #0
  jsr SetHighHandWinChord
  rts
.endproc

.proc SetShortWinChord
  lda short_win_pulse1_low,x
  sta $4002
  lda short_win_pulse1_high,x
  sta $4003
  lda short_win_pulse2_low,x
  sta $4006
  lda short_win_pulse2_high,x
  sta $4007
  lda short_win_triangle_low,x
  sta $400A
  lda short_win_triangle_high,x
  sta $400B
  rts
.endproc

.proc StartShortWinFanfare
  ldx #0
  jsr SetShortWinChord
  rts
.endproc

.proc SetLongWinChord
  ; Put the highest MIDI note on Pulse 1, the middle voice on Pulse 2,
  ; and the lowest voice on Triangle, preserving the shared fanfare timbre.
  lda #$78
  sta $4000
  lda long_win_pulse1_low,x
  sta $4002
  lda long_win_pulse1_high,x
  sta $4003
  lda long_win_pulse2_enabled,x
  beq @mute_pulse2
  lda #$B6
  bne @set_pulse2_volume
@mute_pulse2:
  lda #$B0
@set_pulse2_volume:
  sta $4004
  lda long_win_pulse2_low,x
  sta $4006
  lda long_win_pulse2_high,x
  sta $4007
  lda long_win_triangle_enabled,x
  beq @mute_triangle
  lda #$FF
  sta $4008
  lda long_win_triangle_low,x
  sta $400A
  lda long_win_triangle_high,x
  sta $400B
  rts
@mute_triangle:
  lda #0
  sta $4008
  lda long_win_triangle_low,x
  sta $400A
  lda long_win_triangle_high,x
  sta $400B
  rts
.endproc

.proc StartLongWinFanfare
  ldx #0
  jsr SetLongWinChord
  rts
.endproc

.proc StartRoyalWinFanfare
  lda #0
  sta royal_fanfare_phase
  jsr StartShortWinFanfare
  rts
.endproc

.proc SilenceLongWinFanfare
  lda #$70
  sta $4000
  lda #$B0
  sta $4004
  lda #0
  sta $4008
  rts
.endproc

; Advance the original shorter fanfare at its note boundaries and fade.
.proc UpdateJacksWinFanfare
  lda win_sound_step
  cmp #27
  bne @event_two
  ldx #1
  jsr SetWinFanfareChord
  jmp @check_fade
@event_two:
  cmp #35
  bne @event_three
  ldx #2
  jsr SetWinFanfareChord
  jmp @check_fade
@event_three:
  cmp #43
  bne @event_four
  ldx #3
  jsr SetWinFanfareChord
  jmp @check_fade
@event_four:
  cmp #51
  bne @event_five
  ldx #4
  jsr SetWinFanfareChord
  jmp @check_fade
@event_five:
  cmp #60
  bne @event_six
  ldx #5
  jsr SetWinFanfareChord
  jmp @check_fade
@event_six:
  cmp #68
  bne @event_seven
  ldx #6
  jsr SetWinFanfareChord
  jmp @check_fade
@event_seven:
  cmp #86
  bne @check_fade
  ldx #7
  jsr SetWinFanfareChord
@check_fade:
  lda win_sound_step
  cmp #99
  bcc @done
  sec
  sbc #99
  tax
  lda win_fanfare_fade_pulse1,x
  ora #$70 ; keep Pulse 1 duty and constant-volume settings
  sta $4000
  lda win_fanfare_fade_pulse2,x
  ora #$B0 ; keep Pulse 2 duty and constant-volume settings
  sta $4004
@done:
  rts
.endproc

; Rhythm: eighth, three triplet sixteenths, two eighths, final quarter.
; The five G/E/C notes repeat at 18, 6, 6, 6, and 18 frames; A/F#/D and
; B/G#/E then last 18 and 36 frames respectively (108 frames total).
.proc UpdateHighHandWinFanfare
  lda win_sound_step
  cmp #18
  bne @event_three
  ldx #1
  jsr SetHighHandWinChord
  jmp @fade
@event_three:
  cmp #24
  bne @event_four
  ldx #2
  jsr SetHighHandWinChord
  jmp @fade
@event_four:
  cmp #30
  bne @event_five
  ldx #3
  jsr SetHighHandWinChord
  jmp @fade
@event_five:
  cmp #36
  bne @event_six
  ldx #4
  jsr SetHighHandWinChord
  jmp @fade
@event_six:
  cmp #54
  bne @event_seven
  ldx #5
  jsr SetHighHandWinChord
  jmp @fade
@event_seven:
  cmp #72
  bne @fade
  ldx #6
  jsr SetHighHandWinChord

@fade:
  ; Keep the shared Pulse 1/2 settings and fade over the final six frames.
  lda win_sound_step
  cmp #102
  bcc @done
  sec
  sbc #102
  tax
  lda win_fanfare_fade_pulse1,x
  ora #$70
  sta $4000
  lda win_fanfare_fade_pulse2,x
  ora #$B0
  sta $4004
@done:
  rts
.endproc

; Schedule the short MIDI phrase at its converted ~60 Hz frame boundaries.
.proc UpdateShortWinFanfare
  ldx #0
@find_event:
  lda win_sound_step
  cmp short_win_event_frames,x
  beq @set_event
  inx
  cpx #6
  bne @find_event
  jmp @fade
@set_event:
  inx ; event 0 starts in StartShortWinFanfare at step 0
  jsr SetShortWinChord
@fade:
  lda win_sound_step
  cmp #50 ; fade the last six frames of the ~930 ms MIDI phrase
  bcc @done
  sec
  sbc #50
  tax
  lda win_fanfare_fade_pulse1,x
  ora #$70
  sta $4000
  lda win_fanfare_fade_pulse2,x
  ora #$B0
  sta $4004
@done:
  rts
.endproc

; Schedule the long MIDI phrase, including its three short silences.
.proc UpdateLongWinFanfare
  lda win_sound_step+1
  bne @fade ; all note events occur before the 8-bit step rolls over
  ldx #0
@find_event:
  lda win_sound_step
  cmp long_win_event_frames,x
  beq @apply_event
  inx
  cpx #11
  bne @find_event
  jmp @fade
@apply_event:
  lda long_win_event_notes,x
  cmp #$FF
  beq @rest
  tax
  jsr SetLongWinChord
  jmp @fade
@rest:
  jsr SilenceLongWinFanfare
@fade:
  ; The 16-bit step reaches 1:14 at frame 270 (276 frames total).
  lda win_sound_step+1
  beq @done
  lda win_sound_step
  cmp #14
  bcc @done
  sec
  sbc #14
  tax
  lda win_fanfare_fade_pulse1,x
  ora #$70
  sta $4000
  lda win_fanfare_fade_pulse2,x
  ora #$B0
  sta $4004
@done:
  rts
.endproc

; Royal Flush chains short MIDI, current high-hand phrase, then long MIDI.
; The main 16-bit timer spans 440 frames; win_sound_step restarts per segment.
.proc UpdateRoyalWinFanfare
  lda royal_fanfare_phase
  beq @short_phrase
  cmp #1
  beq @current_phrase
  jmp UpdateLongWinFanfare

@short_phrase:
  lda win_sound_step+1
  bne @start_current
  lda win_sound_step
  cmp #56
  bcs @start_current
  jmp UpdateShortWinFanfare

@start_current:
  lda #1
  sta royal_fanfare_phase
  lda #0
  sta win_sound_step
  sta win_sound_step+1
  ; The short phrase fades out, so restore the shared pulse levels here.
  lda #$78
  sta $4000
  lda #$B6
  sta $4004
  lda #$FF
  sta $4008
  jsr StartHighHandWinFanfare
  rts

@current_phrase:
  lda win_sound_step+1
  bne @start_long
  lda win_sound_step
  cmp #108
  bcs @start_long
  jmp UpdateHighHandWinFanfare

@start_long:
  lda #2
  sta royal_fanfare_phase
  lda #0
  sta win_sound_step
  sta win_sound_step+1
  jsr StartLongWinFanfare
  rts
.endproc

; Start the 105-frame fanfare and replace any brief controller-button sound.
.proc PlayWinFanfare
  lda #0
  sta button_sound_timer
  sta button_sound_step
  sta button_sound_type
  sta win_sound_step
  sta win_sound_step+1
  lda hand_category
  tax
  lda win_fanfare_by_category,x
  sta win_sound_type
  asl
  tax ; each fanfare duration is a 16-bit word
  lda win_fanfare_lengths,x
  sta win_sound_timer
  lda win_fanfare_lengths+1,x
  sta win_sound_timer+1
  jsr UpdateAPUChannels

  lda #0
  sta $4001 ; disable both pulse hardware sweeps
  sta $4005
  lda #$FF
  sta $4008 ; keep the Triangle linear counter active
  lda #$78 ; Pulse 1: 25% duty, constant volume 8
  sta $4000
  lda #$B6 ; Pulse 2: 50% duty, constant volume 6
  sta $4004
  jsr DispatchWinFanfareStart
  rts
.endproc

; Start/retrigger the two-pulse tone for any eligible button.
.proc PlayControllerSound
  lda #0
  sta button_sound_step
  sta button_sound_type
  lda #6 ; six frames, about 100 ms at 60 Hz
  sta button_sound_timer
  jsr UpdateAPUChannels
  lda #0
  sta $4001 ; disable hardware sweep for a steady tone
  sta $4005
  lda #$62 ; timer period 98 -> approximately 1.13 kHz on NTSC
  sta $4002
  lda #0
  sta $4003
  lda #$65 ; period 101 -> about a quarter-tone below Pulse 1
  sta $4006
  lda #0
  sta $4007
  jsr UpdateControllerSoundFrame
  rts
.endproc

; Compose the moving underline from five copies of sprite tile $DF.
.proc show_cursor
  ldx #0
  clc
:
  lda #156 ; sprite Y coord
  sta $0200,x   ; put sprite Y pixels down
  
  
 lda cursor_x_pos
  sta $0203,x   ; put sprite X pixels from the right
  lda #$DF
  sta $0201,x   ; tile number 
  lda #0
  sta $0202,x   ; color = 0, no flipping
     lda cursor_x_pos
         adc #8

  sta cursor_x_pos

  inx
  inx
  inx
  inx
 
  cpx #20
  bne :-
  
  lda cursor_x_pos
  sec
  sbc #40 ; set cursor X position to first sprite of a line '_'

  sta cursor_x_pos
    rts
.endproc

; Hide the five OAM sprites used for card-selection markers (sprite entries 5-9).
; Show an H (tile $18) above each held card; hide markers for unselected cards.
.proc show_selected_lines
  lda #20
  sta marker_oam_offset
  lda #0
  sta marker_card_index
  lda #32
  sta marker_x_pos
  lda #1
  sta marker_bit
@card:
  lda selected_cards
  and marker_bit
  beq @hidden
  lda #88
  bne @set_y
@hidden:
  lda #$F8
@set_y:
  sta marker_y_pos
  ldx marker_oam_offset
  lda marker_y_pos
  sta $0200,x
  lda #$18
  sta $0201,x
  lda #0
  sta $0202,x
  lda marker_x_pos
  sta $0203,x
  lda marker_oam_offset
  clc
  adc #4
  sta marker_oam_offset
  lda marker_x_pos
  clc
  adc #48
  sta marker_x_pos
  asl marker_bit
  inc marker_card_index
  lda marker_card_index
  cmp #5
  bne @card
  rts
.endproc

; Hide only the moving underline while leaving selected-card H markers intact.
.proc hide_bottom_cursor
  ldx #0
  lda #$F8
@hide_bottom:
  sta $0200,x
  inx
  inx
  inx
  inx
  cpx #20
  bne @hide_bottom
  rts
.endproc

.proc hide_card_markers
  ldx #20
  lda #$F8
@hide_marker:
  sta $0200,x
  inx
  inx
  inx
  inx
  cpx #40
  bne @hide_marker
  rts
.endproc

; Hide both the moving underline (entries 0-4) and card markers (entries 5-9).
.proc hide_all_cursors
  ldx #0
  lda #$F8
@hide_cursor:
  sta $0200,x
  inx
  inx
  inx
  inx
  cpx #40
  bne @hide_cursor
  rts
.endproc

.proc ReadJoypad0
;get from 8bitworkshop book by Hugh
;for checking buttons
;return staus in Accum
  ;ask for joysticks data
    lda #1
    sta $4016
    lda #0
    sta $4016
  ;-done
;from 8-bit IDE
ldx #8 ; loop over 8 bits
:
pha
lda $4016 
lsr
pla
; save A (result)
; load controller state
; bit 0 -> carry
; restore A (result)
rol ; carry -> bit 0 of result
dex ;X=X-1
bne :- ; repeat if X is 0
rts


.endproc




palette:
	;; Background palette

.byte $11,$30,$15,$30
.byte $11,$16,$16,$16 ; palette 1: bright red for PLAYER WINS
.byte $11,$30,$0f,$30
.byte $11,$28,$28,$28 ; palette 3 uses yellow for all non-background label pixels

.byte $11,$30,$15,$30
.byte $11,$29,$15,$30
.byte $11,$30,$0f,$30
.byte $11,$0f,$0f,$0f


attribute:
	;.byte $08,$0a,$0a,$aa,$aa,$1a,$aa,$2a,$00,$00,$4a,$0a,$02,$85,$0a,$44
	;.byte $00,$44,$aa,$22,$00,$00,$00,$00,$10,$00,$aa,$66,$55,$55,$55,$55
	;.byte $80,$a0,$aa,$a0,$a5,$65,$15,$0a,$88,$aa,$aa,$20,$96,$04,$62,$50
	;.byte $00,$04,$01,$40,$84,$a8,$a6,$a5,$0a,$0a,$0a,$0a,$0a,$0a,$0a,$0a

CardsOnTable:
    .byte $e0,$e0,$e0,$e0,$e0,$e0,$e0,$e0,$e0,$e0,$e0,$e0,$e0,$e0,$e0,$e0,$e0,$e0,$e0,$e0,$e0,$e0,$e0,$e0,$e0,$e0,$e0,$e0,$e0,$e0,$e0,$e0
    .byte $e0,$e0,$e0,$e0,$e0,$e0,$e0,$e0,$e0,$e0,$e0,$e0,$e0,$e0,$e0,$e0,$e0,$e0,$e0,$e0,$e0,$e0,$e0,$e0,$e0,$e0,$e0,$e0,$e0,$e0,$e0,$e0
    .byte $e0,$e0,$e0,$e0,$e0,$e0,$e0,$e0,$e0,$e0,$e0,$e0,$e0,$e0,$e0,$e0,$e0,$e0,$e0,$e0,$e0,$e0,$e0,$e0,$e0,$e0,$e0,$e0,$e0,$e0,$e0,$e0
    .byte $e0,$e0,$e0,$e0,$e0,$e0,$e0,$e0,$e0,$e0,$e0,$e0,$e0,$e0,$e0,$e0,$e0,$e0,$e0,$e0,$e0,$e0,$e0,$e0,$e0,$e0,$e0,$e0,$e0,$e0,$e0,$e0
    .byte $e0,$e0,$e0,$e0,$e0,$e0,$e0,$e0,$e0,$e0,$e0,$e0,$e0,$e0,$e0,$e0,$e0,$e0,$e0,$e0,$e0,$e0,$e0,$e0,$e0,$e0,$e0,$e0,$e0,$e0,$e0,$e0
    .byte $e0,$e0,$e0,$e0,$e0,$e0,$e0,$e0,$e0,$e0,$e0,$e0,$e0,$e0,$e0,$e0,$e0,$e0,$e0,$e0,$e0,$e0,$e0,$e0,$e0,$e0,$e0,$e0,$e0,$e0,$e0,$e0
    .byte $e0,$e0,$e0,$e0,$e0,$e0,$e0,$e0,$e0,$e0,$e0,$e0,$e0,$e0,$e0,$e0,$e0,$e0,$e0,$e0,$e0,$e0,$e0,$e0,$e0,$e0,$e0,$e0,$e0,$e0,$e0,$e0
    .byte $e0,$e0,$e0,$e0,$e0,$e0,$e0,$e0,$e0,$e0,$e0,$e0,$e0,$e0,$e0,$e0,$e0,$e0,$e0,$e0,$e0,$e0,$e0,$e0,$e0,$e0,$e0,$e0,$e0,$e0,$e0,$e0


background:
	;background data here inc file?
