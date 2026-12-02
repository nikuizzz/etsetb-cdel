library ieee;
use ieee.std_logic_1164.all;
use ieee.numeric_std.all;

entity keypad_de2_i1 is
  port ( OSC_50    : in    std_logic;
         KEY       : in    std_logic_vector(3 downto 0);
         DPDT_SW        : in    std_logic_vector(17 downto 0); -- MODULE 3: new input, toggle switches of the DE2 board (name from DE2_pin_assignment.csv)
         COL       : in    std_logic_vector(3 downto 0);
         ROW       : out   std_logic_vector(3 downto 0);
         LED_GREEN : out   std_logic_vector(8 downto 0);
         LED_RED   : out   std_logic_vector(17 downto 0);
         HEX0, HEX1, HEX2, HEX3, HEX4, HEX5, HEX6, HEX7 : out std_logic_vector(6 downto 0);
         LCD_DATA  : inout std_logic_vector(7 downto 0);
         LCD_ON, LCD_BLON, LCD_EN, LCD_RW, LCD_RS : out std_logic );
end keypad_de2_i1;

architecture arc of keypad_de2_i1 is
  component part1
    port ( clk, nrst    : in  std_logic;
           col          : in  std_logic_vector(3 downto 0);
           key          : out std_logic;
           keycode, row : out std_logic_vector(3 downto 0));
  end component;

  component part2c
    port ( clk, nrst, key         : in  std_logic;
           keycode                : in  std_logic_vector(3 downto 0);
           sw                     : in  std_logic_vector(15 downto 0); -- MODULE 3: new port of part2c (secret sequence)
           good, bad1, bad2, bad3 : out std_logic;
           shift                  : out std_logic;
           clr                    : out std_logic;                -- MODULE 3 (i1): clear the digits shown
           msg                    : out integer range 0 to 9 );   -- MODULE 3 (i1): messages 6..9 added
  end component;

  component hex_disps
    port ( num0, num1, num2, num3, num4, num5, num6, num7 : in std_logic_vector (3 downto 0);
           HEX0, HEX1, HEX2, HEX3, HEX4, HEX5, HEX6, HEX7 : out std_logic_vector (6 downto 0));
  end component;

  component LCD_int_i1
    port ( clk, nrst                 : in    std_logic;
           DB_LCD                    : inout std_logic_vector (7 downto 0);
           LON, LEN, LWRN, LRS, busy : out   std_logic;
           run                       : in    std_logic;
           message                   : in    integer range 0 to 9;     -- MODULE 3 (i1)
           run2                      : in    std_logic;                       -- MODULE 3 (step 3): new port of LCD_int_i1, digits request
           digits                    : in    std_logic_vector(15 downto 0) ); -- MODULE 3 (step 3): new port of LCD_int_i1, digits to show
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
  signal clr_s   : std_logic;                     -- MODULE 3 (i1): clear request of the digits (from part2c)
  signal key_s, key_eff, good_s, bad1_s, bad2_s, bad3_s, shift_s : std_logic;
  signal keycode_s : std_logic_vector(3 downto 0);
  signal num     : std_logic_vector(15 downto 0);
  signal ndig    : integer range 0 to 4;
  signal msg, shown_msg : integer range 0 to 9;   -- MODULE 3 (i1): 10 messages
  signal run, busy  : std_logic;
  signal run2       : std_logic;                     -- MODULE 3 (step 3): digits request to the LCD (falls to ask, rises when busy)
  signal shown_num  : std_logic_vector(15 downto 0); -- MODULE 3 (step 3): digits currently shown on line 2 (F = empty)
begin
  nrst <= KEY(0);

  -- clocks: keypad/system = 50MHz/2^9 = 97.7 kHz, LCD = 50MHz/2^16 = 763 Hz
  cdiv   : clock_div port map ( clk => OSC_50, nrst => nrst, q => q );
  clklk  : CLK_LOCK  port map ( inclk => q(8),  outclk => sclk );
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

  -- part1 and part2c (part2 + LCD message output)
  key_eff <= key_s;
  p1 : part1  port map ( clk => sclk, nrst => nrst, col => COL, key => key_s,
                         keycode => keycode_s, row => ROW );
  p2 : part2c port map ( clk => sclk, nrst => nrst, key => key_eff, keycode => keycode_s,
                         sw => DPDT_SW(15 downto 0),  -- MODULE 3: secret sequence from switches SW15..SW0
                         good => good_s, bad1 => bad1_s, bad2 => bad2_s, bad3 => bad3_s,
                         shift => shift_s, clr => clr_s, msg => msg );

  -- LEDs with LED_RED mapped to blink when bad3_s = 1
  LED_GREEN <= (others => good_s);
  gen_led : for i in 0 to 5 generate
    LED_RED(i + 12) <= blink when bad3_s = '1' else bad1_s;
    LED_RED(i + 6)  <= blink when bad3_s = '1' else bad2_s;
    LED_RED(i)      <= blink when bad3_s = '1' else bad3_s;
  end generate;

  -- digits register: newest digit at the right, cleared by '*' (code E)
  process (sclk, nrst)
  begin
    if nrst = '0' then
      num <= x"FFFF"; ndig <= 0;
    elsif rising_edge(sclk) then
      if clr_s = '1' then                        -- MODULE 3 (i1): '*' or phase change of a code change
        num <= x"FFFF"; ndig <= 0;
      elsif shift_s = '1' and ndig < 4 then
        num <= num(11 downto 0) & keycode_s;
        ndig <= ndig + 1;
      end if;
    end if;
  end process;

  -- displays
  displays : hex_disps
    port map ( num0 => num(3 downto 0),   num1 => num(7 downto 4),
               num2 => num(11 downto 8),  num3 => num(15 downto 12),
               num4 => x"F", num5 => x"F", num6 => x"F", num7 => x"F",
               HEX0 => HEX0, HEX1 => HEX1, HEX2 => HEX2, HEX3 => HEX3,
               HEX4 => HEX4, HEX5 => HEX5, HEX6 => HEX6, HEX7 => HEX7 );

  -- improvement 2: LCD request. run falls (and stays low) until the LCD answers busy = '1'
  -- to acknowledge that it changes the message
  -- MODULE 3 (step 3): same handshake extended to a second request, run2, for the digits on line 2
  process (sclk, nrst)
  begin
    if nrst = '0' then
      shown_msg <= 0; run <= '1';
      run2 <= '1'; shown_num <= x"FFFF";                    -- MODULE 3 (step 3): no request, line 2 empty after reset
    elsif rising_edge(sclk) then
      if run = '1' and run2 = '1' then                      -- MODULE 3 (step 3): no request pending (was: if run = '1')
        if shown_msg /= msg and busy = '0' then
          run <= '0'; shown_msg <= msg;
          shown_num <= x"FFFF";                             -- MODULE 3 (step 3): the message starts with clear, so line 2 becomes empty
        elsif shown_num /= num and busy = '0' then          -- MODULE 3 (step 3): digits changed and LCD free
          run2 <= '0'; shown_num <= num;                    -- MODULE 3 (step 3): ask LCD_int_i1 to rewrite line 2
        end if;
      elsif busy = '1' then
        run <= '1';
        run2 <= '1';                                        -- MODULE 3 (step 3): request acknowledged, like run
      end if;
    end if;
  end process;

  lcd : LCD_int_i1
    port map ( clk => lclk, nrst => nrst, DB_LCD => LCD_DATA,
               LON => LCD_ON, LEN => LCD_EN, LWRN => LCD_RW, LRS => LCD_RS,
               busy => busy, run => run, message => msg,
               run2 => run2, digits => num );               -- MODULE 3 (step 3): digits request and digits register
  LCD_BLON <= '1';
end arc;