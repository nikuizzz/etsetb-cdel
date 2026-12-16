library ieee;
use ieee.std_logic_1164.all;
use ieee.numeric_std.all;

entity keypad_de2_i2 is
  port ( OSC_50    : in    std_logic;
         KEY       : in    std_logic_vector(3 downto 0);
         DPDT_SW   : in    std_logic_vector(17 downto 0); -- MODULE 3: new input, toggle switches of the DE2 board (named DPDT_SW in DE2_pin_assignments.csv, was: SW)
         COL       : in    std_logic_vector(3 downto 0);
         ROW       : out   std_logic_vector(3 downto 0);
         LED_GREEN : out   std_logic_vector(8 downto 0);
         LED_RED   : out   std_logic_vector(17 downto 0);
         HEX0, HEX1, HEX2, HEX3, HEX4, HEX5, HEX6, HEX7 : out std_logic_vector(6 downto 0);
         LCD_DATA  : inout std_logic_vector(7 downto 0);
         LCD_ON, LCD_BLON, LCD_EN, LCD_RW, LCD_RS : out std_logic;
         UART_TXD  : out   std_logic );                                -- MODULE 3 (serial): TX pin of the RS-232 port
end keypad_de2_i2;

architecture arc of keypad_de2_i2 is
  component part1
    port ( clk, nrst    : in  std_logic;
           col          : in  std_logic_vector(3 downto 0);
           key          : out std_logic;
           keycode, row : out std_logic_vector(3 downto 0));
  end component;

  component part2b
    port ( clk, nrst, key         : in  std_logic;
           keycode                : in  std_logic_vector(3 downto 0);
           sw                     : in  std_logic_vector(15 downto 0); -- MODULE 3: new port of part2b (secret sequence)
           good, bad1, bad2, bad3 : out std_logic;
           shift                  : out std_logic;
           mvl, mvr               : in  std_logic;                     -- MODULE 3 (cursor): new ports of part2b, move the cursor left / right
           cur_code               : out std_logic_vector(15 downto 0); -- MODULE 3 (code change): new port of part2b, code in use
           buf                    : out std_logic_vector(15 downto 0); -- MODULE 3 (cursor): new port of part2b, digits buffer
           cur                    : out integer range 0 to 3;          -- MODULE 3 (cursor): new port of part2b, cursor position
           msg                    : out integer range 0 to 9 );        -- MODULE 3 (code change): was 0 to 5
  end component;

  component hex_disps
    port ( num0, num1, num2, num3, num4, num5, num6, num7 : in std_logic_vector (3 downto 0);
           HEX0, HEX1, HEX2, HEX3, HEX4, HEX5, HEX6, HEX7 : out std_logic_vector (6 downto 0));
  end component;

  component LCD_int
    port ( clk, nrst                 : in    std_logic;
           DB_LCD                    : inout std_logic_vector (7 downto 0);
           LON, LEN, LWRN, LRS, busy : out   std_logic;
           run                       : in    std_logic;
           message                   : in    integer range 0 to 9;            -- MODULE 3 (code change): was 0 to 5
           run2                      : in    std_logic;                       -- MODULE 3 (step 3): new port of LCD_int, digits request
           digits                    : in    std_logic_vector(15 downto 0);   -- MODULE 3 (step 3): new port of LCD_int, digits to show
           cursor                    : in    integer range 0 to 3 );          -- MODULE 3 (cursor): new port of LCD_int, cursor position
  end component;

  component serial_com                                         -- MODULE 3 (serial): RS-232 transmitter
    generic ( BIT_PERIOD : integer := 20 );
    port ( clk, nrst : in  std_logic;
           message   : in  integer range 0 to 9;
           digits    : in  std_logic_vector(15 downto 0);
           UART_TXD  : out std_logic );
  end component;

  component clock_div
    port ( clk, nrst : in  std_logic;
           q         : out std_logic_vector(15 downto 0) );
  end component;

  component CLK_LOCK
    port ( inclk  : in  std_logic;
           outclk : out std_logic );
  end component;

  signal nrst, sclk, lclk : std_logic;
  signal q       : std_logic_vector(15 downto 0);
  signal blink   : std_logic;
  signal bcnt    : integer range 0 to 24999999;
  signal key_s, key_eff, good_s, bad1_s, bad2_s, bad3_s, shift_s : std_logic;
  signal keycode_s : std_logic_vector(3 downto 0);
  signal num     : std_logic_vector(15 downto 0);
  signal msg, shown_msg : integer range 0 to 9;          -- MODULE 3 (code change): was 0 to 5
  signal run, busy  : std_logic;
  signal run2       : std_logic;                     -- MODULE 3 (step 3): digits request to the LCD (falls to ask, rises when busy)
  signal shown_num  : std_logic_vector(15 downto 0); -- MODULE 3 (step 3): digits currently shown on line 2 (F = empty)
  signal trick      : std_logic;                     -- MODULE 3 (trick): '1' while the trick mode is on (toggled by key A)
  signal lcd_digits : std_logic_vector(15 downto 0); -- MODULE 3 (trick): digits sent to line 2 of the LCD (typed digits or secret sequence)
  signal mvl, mvr   : std_logic;                     -- MODULE 3 (cursor): one-clock pulses, left / right pushbutton pressed
  signal keys_s     : std_logic_vector(2 downto 1);  -- MODULE 3 (cursor): KEY(2..1) synchronised on sclk
  signal keys_d     : std_logic_vector(2 downto 1);  -- MODULE 3 (cursor): KEY(2..1) one clock before (edge detection)
  signal cur_s      : integer range 0 to 3;          -- MODULE 3 (cursor): cursor position, from part2b
  signal shown_cur  : integer range 0 to 3;          -- MODULE 3 (cursor): cursor position currently shown on the LCD
  signal need2      : std_logic;                     -- MODULE 3 (cursor): line 2 must be rewritten after a message (clear)
  signal cur_code_s : std_logic_vector(15 downto 0); -- MODULE 3 (code change): code in use, from part2b
begin
  nrst <= KEY(0);

  -- clocks: keypad/system = 50MHz/2^9 = 97.7 kHz, LCD = 50MHz/2^16 = 763 Hz
  cdiv   : clock_div port map ( clk => OSC_50, nrst => nrst, q => q );
  clklk  : CLK_LOCK  port map ( inclk => q(10), outclk => sclk ); -- MODULE 3: keypad clock 50MHz/2^11 = 24.4 kHz, as in the Module 2 report, avoids wrong row readings (was: q(8))
  clklk2 : CLK_LOCK  port map ( inclk => q(15), outclk => lclk );

  -- improvement 1: 1 Hz blink
  -- 50.000.000 / 24999999 = 0.5s to rise / fall => 1s total period
  process (OSC_50, nrst)
  begin
    if nrst = '0' then bcnt <= 0; blink <= '0';
    elsif rising_edge(OSC_50) then
      if bcnt = 24999999 then bcnt <= 0; blink <= not blink;
      else bcnt <= bcnt + 1; end if;
    end if;
  end process;

  -- part1 and part2b (part2 + LCD message output)
  key_eff <= key_s and not trick;  -- MODULE 3 (trick): keys ignored by part2b and the digits register while the trick mode is on (was: key_eff <= key_s)

  -- MODULE 3 (trick): key A toggles the trick mode
  process (sclk, nrst)
  begin
    if nrst = '0' then
      trick <= '0';                                   -- MODULE 3 (trick): trick mode off after reset
    elsif rising_edge(sclk) then
      if key_s = '1' and keycode_s = x"A" then        -- MODULE 3 (trick): key A pressed (key_s, not key_eff, so A works in both modes)
        trick <= not trick;                           -- MODULE 3 (trick): on <-> off
      end if;
    end if;
  end process;
  p1 : part1  port map ( clk => sclk, nrst => nrst, col => COL, key => key_s,
                         keycode => keycode_s, row => ROW );
  p2 : part2b port map ( clk => sclk, nrst => nrst, key => key_eff, keycode => keycode_s,
                         sw => DPDT_SW(15 downto 0),  -- MODULE 3: secret sequence from switches SW15..SW0 (port renamed DPDT_SW, was: SW)
                         good => good_s, bad1 => bad1_s, bad2 => bad2_s, bad3 => bad3_s,
                         shift => shift_s, msg => msg,
                         mvl => mvl, mvr => mvr,                       -- MODULE 3 (cursor): pushbuttons
                         cur_code => cur_code_s,                       -- MODULE 3 (code change): code in use
                         buf => num, cur => cur_s );                   -- MODULE 3 (cursor): digits buffer and cursor from part2b

  -- LEDs with LED_RED mapped to blink when bad3_s = 1
  LED_GREEN <= (others => good_s);
  gen_led : for i in 0 to 5 generate
    LED_RED(i + 12) <= blink when bad3_s = '1' else bad1_s;
    LED_RED(i + 6)  <= blink when bad3_s = '1' else bad2_s;
    LED_RED(i)      <= blink when bad3_s = '1' else bad3_s;
  end generate;

  -- MODULE 3 (cursor): digits register removed, num now comes from the buffer of part2b (port map above)

  -- MODULE 3 (cursor): pushbuttons KEY(1) = cursor left, KEY(2) = cursor right (active low, debounced on the board)
  process (sclk, nrst)
  begin
    if nrst = '0' then
      keys_s <= "11"; keys_d <= "11";                 -- MODULE 3 (cursor): buttons released
    elsif rising_edge(sclk) then
      keys_s <= KEY(2 downto 1);                      -- MODULE 3 (cursor): synchronisation on sclk
      keys_d <= keys_s;                               -- MODULE 3 (cursor): value one clock before
    end if;
  end process;
  mvl <= keys_d(1) and not keys_s(1) and not trick;   -- MODULE 3 (cursor): falling edge of KEY(1) = button pressed (ignored in trick mode)
  mvr <= keys_d(2) and not keys_s(2) and not trick;   -- MODULE 3 (cursor): falling edge of KEY(2) = button pressed (ignored in trick mode)

  -- displays
  displays : hex_disps
    port map ( num0 => num(3 downto 0),   num1 => num(7 downto 4),
               num2 => num(11 downto 8),  num3 => num(15 downto 12),
               num4 => x"F", num5 => x"F", num6 => x"F", num7 => x"F",
               HEX0 => HEX0, HEX1 => HEX1, HEX2 => HEX2, HEX3 => HEX3,
               HEX4 => HEX4, HEX5 => HEX5, HEX6 => HEX6, HEX7 => HEX7 );

  -- MODULE 3 (trick): line 2 shows the secret sequence in trick mode, the typed digits otherwise
  lcd_digits <= cur_code_s when trick = '1' else num; -- MODULE 3 (code change): code in use, switches or keypad (was: SW(15 downto 0))

  -- improvement 2: LCD request. run falls (and stays low) until the LCD answers busy = '1'
  -- to acknowledge that it changes the message
  -- MODULE 3 (step 3): same handshake extended to a second request, run2, for the digits on line 2
  process (sclk, nrst)
  begin
    if nrst = '0' then
      shown_msg <= 0; run <= '1';
      run2 <= '1'; shown_num <= x"FFFF";                    -- MODULE 3 (step 3): no request, line 2 empty after reset
      shown_cur <= 0; need2 <= '0';                         -- MODULE 3 (cursor)
    elsif rising_edge(sclk) then
      if run = '1' and run2 = '1' then                      -- MODULE 3 (step 3): no request pending (was: if run = '1')
        if shown_msg /= msg and busy = '0' then
          run <= '0'; shown_msg <= msg;
          need2 <= '1';                                     -- MODULE 3 (cursor): the message starts with clear, so line 2 (and the cursor) must be rewritten (was: shown_num <= x"FFFF")
        elsif (need2 = '1' or shown_num /= lcd_digits or shown_cur /= cur_s) and busy = '0' then -- MODULE 3 (cursor): also when the cursor moved or after a message
          run2 <= '0'; shown_num <= lcd_digits;             -- MODULE 3 (trick): ask LCD_int to rewrite line 2 (was: num)
          shown_cur <= cur_s; need2 <= '0';                 -- MODULE 3 (cursor): remember the cursor shown, request done
        end if;
      elsif busy = '1' then
        run <= '1';
        run2 <= '1';                                        -- MODULE 3 (step 3): request acknowledged, like run
      end if;
    end if;
  end process;

  lcd : LCD_int
    port map ( clk => lclk, nrst => nrst, DB_LCD => LCD_DATA,
               LON => LCD_ON, LEN => LCD_EN, LWRN => LCD_RW, LRS => LCD_RS,
               busy => busy, run => run, message => msg,
               run2 => run2, digits => lcd_digits,          -- MODULE 3 (trick): digits request, typed digits or secret sequence (was: num)
               cursor => cur_s );                           -- MODULE 3 (cursor): cursor position
  LCD_BLON <= '1';

  -- MODULE 3 (serial): the same message and digits as the LCD are sent to the PC
  -- sclk = q(10) = 24.4 kHz -> BIT_PERIOD = 20 gives 1221 bit/s (target 1200)
  serial : serial_com
    generic map ( BIT_PERIOD => 20 )
    port map ( clk => sclk, nrst => nrst, message => msg, digits => lcd_digits, UART_TXD => UART_TXD );
end arc;
