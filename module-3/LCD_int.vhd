library ieee;
use ieee.std_logic_1164.all;
use ieee.std_logic_arith.all;
use ieee.std_logic_unsigned.all;
use std.textio.all;

entity LCD_int is
   port( clk, nrst			       	: in std_logic;
         DB_LCD 					: inout std_logic_vector (7 downto 0);
    	 LON, LEN, LWRN, LRS, busy 	: out std_logic;
    	 run						: in std_logic;
    	 message 					: in integer range 0 to 9;           -- MODULE 3 (code change): messages 6..9 added (was: 0 to 5)
    	 run2						: in std_logic;                      -- MODULE 3: request to (re)write the digits on line 2 (active on falling edge, like run)
    	 digits						: in std_logic_vector(15 downto 0);  -- MODULE 3: the 4 digits to show (num register of the top level, F = empty)
    	 cursor						: in integer range 0 to 3 );         -- MODULE 3 (cursor): position of the cursor on line 2 (0 = leftmost digit)
end LCD_int;

architecture behaviour of LCD_int is

   type lcd_machine is ( delay, set1, set2, onoff1, onoff2, mode1, mode2,
						waiting, clear1, clear2, char1, char2, read1, read2,
						addr1, addr2,                               -- MODULE 3: new states, "set DDRAM address" command (go to line 2)
						addr3, addr4 );                               -- MODULE 3 (cursor): new states, "set DDRAM address" command (put the cursor on its digit)
   signal lcd_st 	: lcd_machine;
   signal lcdctrl 	: std_logic_vector(2 downto 0);
   signal data		: std_logic_vector(7 downto 0);
   signal ch		: character;
   signal add	  	: integer range 144 downto 0;                -- MODULE 3 (code change): 9 messages of 16 characters (was: 80 downto 0)
   signal counter   : integer range 16 downto 0;
   signal run_d     : std_logic;
   signal go        : std_logic_vector (1 downto 0);
   signal run2_d    : std_logic;                     -- MODULE 3: run2 delayed by one clock (edge detection, as run_d)
   signal go2       : std_logic_vector (1 downto 0); -- MODULE 3: "01" = falling edge of run2
   signal line2     : std_logic;                     -- MODULE 3: '1' while writing the digits on line 2, '0' while writing a message
   signal nib       : std_logic_vector(3 downto 0);  -- MODULE 3: digit currently written (4 bits)
   signal ddata     : std_logic_vector(7 downto 0);  -- MODULE 3: ASCII code of that digit
   signal curaddr   : std_logic_vector(7 downto 0);  -- MODULE 3 (cursor): "set DDRAM address" command, 0x40 + cursor

begin

--D-TYPE FLIP FLOP
FFD:process (clk,nrst)
    begin
    if nrst ='0' then run_d <= '1'; run2_d <= '1';   -- MODULE 3: run2_d reset like run_d
     elsif clk'event and clk='1' then
         run_d <= run;
         run2_d <= run2;                             -- MODULE 3: delay run2 by one clock
	 end if;
end process FFD;
go <= run & run_d;
go2 <= run2 & run2_d;                                -- MODULE 3: falling edge detection of run2

--LCD CONTROL STATE MACHINE
  LCD_FSM : process (clk, nrst)
  begin
    if nrst='0' then lcd_st <= delay;
    elsif clk'event and clk='1' then
      case lcd_st is
		--------Setting---------------
        when delay  => lcd_st <= set1; add <= 0; counter <= 0; line2 <= '0'; -- MODULE 3: line2 initialised
        when set1   => lcd_st <= set2;
        when set2   => lcd_st <= onoff1;
        when onoff1 => lcd_st <= onoff2;
        when onoff2 => lcd_st <= mode1;
        when mode1  => lcd_st <= mode2;
        when mode2  => lcd_st <= waiting;
	    when waiting => if go = "01" then
	                       line2 <= '0';                                     -- MODULE 3: a message is written (line 1)
					       if message = 1  then
						      lcd_st <= clear1; add <= 0; 	 -- Message 1
	                       elsif message = 2 then
							  lcd_st <= clear1; add <= 16;   -- Message 2
					       elsif message = 3 then
							  lcd_st <= clear1; add <= 32; 	 -- Message 3
					       elsif message = 4 then
							  lcd_st <= clear1; add <= 48;	 -- Message 4
					       elsif message = 5 then
							  lcd_st <= clear1; add <= 64; 	 -- Message 5
					       elsif message = 6 then
							  lcd_st <= clear1; add <= 80; 	 -- Message 6   MODULE 3 (code change)
					       elsif message = 7 then
							  lcd_st <= clear1; add <= 96; 	 -- Message 7   MODULE 3 (code change)
					       elsif message = 8 then
							  lcd_st <= clear1; add <= 112; 	 -- Message 8   MODULE 3 (code change)
					       elsif message = 9 then
							  lcd_st <= clear1; add <= 128; 	 -- Message 9   MODULE 3 (code change)
						   else
							  lcd_st <= waiting;
						   end if;
					    elsif go2 = "01" then                                -- MODULE 3: digits request
					       lcd_st <= addr1; line2 <= '1'; counter <= 0;      -- MODULE 3: go to line 2, start with the 1st digit
					    else lcd_st <= waiting;
					    end if;
	    -------- Digits on line 2 ---------------                             -- MODULE 3: new block
        when addr1  => lcd_st <= addr2;                                      -- MODULE 3: set DDRAM address, first half
        when addr2  => lcd_st <= char1;                                      -- MODULE 3: second half, then write the characters (no clear)
	    -------- Message Display Routine---------------
        when clear1 => lcd_st <= clear2;
        when clear2 => lcd_st <= char1;
        when char1  => lcd_st <= char2;
        when char2  => lcd_st <= read1;
        when read1  => if DB_LCD(7)='1' then
							lcd_st <= read2;
						elsif line2 = '1' and counter = 3 then                 -- MODULE 3 (cursor): 4 digits written (was: or-ed with counter = 16)
							lcd_st <= addr3;                                     -- MODULE 3 (cursor): then put the cursor on its digit (was: waiting)
							counter <= 0;
						elsif counter = 16 then                                -- end of a message
							lcd_st <= waiting;
							counter <= 0;
						else
							lcd_st <= char1;
							counter <= counter+1;
							add <= add+1;
						end if;
        when read2  => if DB_LCD(7)='1' then
							lcd_st <= read1;
						elsif line2 = '1' and counter = 3 then                 -- MODULE 3 (cursor): 4 digits written (was: or-ed with counter = 16)
							lcd_st <= addr3;                                     -- MODULE 3 (cursor): then put the cursor on its digit (was: waiting)
							counter <= 0;
						elsif counter = 16 then                                -- end of a message
							lcd_st <= waiting;
							counter <= 0;
						else
							lcd_st <= char1;
							counter <= counter+1;
							add <= add+1;
							end if;
	    -------- Cursor on line 2 ---------------                             -- MODULE 3 (cursor): new block
        when addr3   => lcd_st <= addr4;                                       -- MODULE 3 (cursor): set DDRAM address 0x40 + cursor, first half
        when addr4   => lcd_st <= waiting;                                    -- MODULE 3 (cursor): second half, the blinking cursor is now on its digit
     end case;
    end if;
  end process LCD_FSM;

with lcd_st select
    busy <= '0' when waiting,
		    '1' when others;

---------------LCD CONTROL LINES---------------
LRS  <= lcdctrl(2);
LWRN <= lcdctrl(1);
LEN  <= lcdctrl(0);
LON  <= '1';

with lcd_st select
	lcdctrl <= "001" when set1|onoff1|mode1|clear1|addr1|addr3,      -- MODULE 3: addr1 and addr3 are commands, like clear1
			"000" when set2|onoff2|mode2|clear2|addr2|addr4,         -- MODULE 3: addr2 and addr4 are commands, like clear2
			"101" when char1,
			"100" when char2,
			"010" when read1,
			"011" when read2,
			"000" when others;

----------------DATA BUS CONTROL---------------
with lcd_st select
	DB_LCD <= data when char1|char2,
		"ZZZZZZZZ" when read1|read2,
		"001111XX" when set1|set2,
 		"00001111" when onoff1|onoff2,
		"00000001" when clear1|clear2,
		"00000110" when mode1|mode2,
		"11000000" when addr1|addr2,                                 -- MODULE 3: set DDRAM address 0x40 = beginning of line 2
		curaddr    when addr3|addr4,                                   -- MODULE 3 (cursor): set DDRAM address 0x40 + cursor
		"00000010" when others;

-- MODULE 3 (cursor): "set DDRAM address" command = 1 + 7-bit address; line 2 starts at 0x40, so 0xC0 + cursor
curaddr <= "110000" & conv_std_logic_vector(cursor, 2);

-- MODULE 3: choice of the digit to write (counter 0 = leftmost = oldest digit)
nib <= digits(15 downto 12) when counter = 0 else                    -- MODULE 3: 1st digit
       digits(11 downto 8)  when counter = 1 else                    -- MODULE 3: 2nd digit
       digits(7 downto 4)   when counter = 2 else                    -- MODULE 3: 3rd digit
       digits(3 downto 0);                                           -- MODULE 3: 4th digit
ddata <= x"20" when nib = x"F" else x"3" & nib;                      -- MODULE 3: F (empty) -> space, else ASCII '0'..'9' = 0x30 + digit

data  <=  ddata when line2 = '1' else                                -- MODULE 3: digits on line 2
          conv_std_logic_vector(character'pos(ch),8);                -- unchanged: message characters

---------------LCD MESSAGES---------------
with add select
 ch <=	'P' when 0,  ------MESSAGE 1 "Press * to start"
		'r' when 1,
		'e' when 2,
		's' when 3,
		's' when 4,
		' ' when 5,
		'*' when 6,
		' ' when 7,
		't' when 8,
		'o' when 9,
		' ' when 10,
		's' when 11,
		't' when 12,
		'a' when 13,
		'r' when 14,
		't' when 15,
		'E' when 16,  -----MESSAGE 2 "Enter PIN Code"
		'n' when 17,
		't' when 18,
		'e' when 19,
		'r' when 20,
		' ' when 21,
		'P' when 22,
		'I' when 23,
		'N' when 24,
		' ' when 25,
		'C' when 26,
		'o' when 27,
		'd' when 28,
		'e' when 29,
		' ' when 30 to 31,
		'R' when 32,  -----MESSAGE 3 "Right Code!"
		'i' when 33,
		'g' when 34,
		'h' when 35,
		't' when 36,
		' ' when 37,
		'C' when 38,
		'o' when 39,
		'd' when 40,
		'e' when 41,
		'!' when 42,
		' ' when 43 to 47,
		'W' when 48,  -----MESSAGE 4 "Wrong Code!"
		'r' when 49,
		'o' when 50,
		'n' when 51,
		'g' when 52,
		' ' when 53,
		'C' when 54,
		'o' when 55,
		'd' when 56,
		'e' when 57,
		'!' when 58,
		' ' when 59 to 63,
		'S' when 64,  -----MESSAGE 5 "System Locked"
		'y' when 65,
		's' when 66,
		't' when 67,
		'e' when 68,
		'm' when 69,
		' ' when 70,
		'L' when 71,
		'o' when 72,
		'c' when 73,
		'k' when 74,
		'e' when 75,
		'd' when 76,
		' ' when 77 to 79,
		'E' when 80,  -----MESSAGE 6 "Enter new code"    -- MODULE 3 (code change)
		'n' when 81,
		't' when 82,
		'e' when 83,
		'r' when 84,
		' ' when 85,
		'n' when 86,
		'e' when 87,
		'w' when 88,
		' ' when 89,
		'c' when 90,
		'o' when 91,
		'd' when 92,
		'e' when 93,
		' ' when 94 to 95,
		'C' when 96,  -----MESSAGE 7 "Confirm new code"    -- MODULE 3 (code change)
		'o' when 97,
		'n' when 98,
		'f' when 99,
		'i' when 100,
		'r' when 101,
		'm' when 102,
		' ' when 103,
		'n' when 104,
		'e' when 105,
		'w' when 106,
		' ' when 107,
		'c' when 108,
		'o' when 109,
		'd' when 110,
		'e' when 111,
		'C' when 112,  -----MESSAGE 8 "Code changed!"    -- MODULE 3 (code change)
		'o' when 113,
		'd' when 114,
		'e' when 115,
		' ' when 116,
		'c' when 117,
		'h' when 118,
		'a' when 119,
		'n' when 120,
		'g' when 121,
		'e' when 122,
		'd' when 123,
		'!' when 124,
		' ' when 125 to 127,
		'C' when 128,  -----MESSAGE 9 "Codes differ!"    -- MODULE 3 (code change)
		'o' when 129,
		'd' when 130,
		'e' when 131,
		's' when 132,
		' ' when 133,
		'd' when 134,
		'i' when 135,
		'f' when 136,
		'f' when 137,
		'e' when 138,
		'r' when 139,
		'!' when 140,
		' ' when 141 to 143,
	    ' ' when others;
end behaviour;
