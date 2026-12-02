-- SIMULATION-ONLY test wrapper for improvement 1 (blink), not used on the board.
-- Same logic as keypad_de2_i1.vhd (part2 + blink counter + red LED mux), but:
--   * part2 is driven directly by key/keycode (no keypad scanning),
--   * the blink counter limit is BLINK_MAX = 9 instead of 24999999
--     (blink toggles every 10 clock cycles instead of every 0.5 s at 50 MHz).
library ieee;
use ieee.std_logic_1164.all;

entity sim_i1 is
  port ( clk, nrst, key   : in  std_logic;
         keycode          : in  std_logic_vector(3 downto 0);
         good, bad1, bad2, bad3, blink_o : out std_logic;
         led_r_left, led_r_mid, led_r_right : out std_logic );
end sim_i1;

architecture arc of sim_i1 is
  component part2
    port ( clk, nrst, key : in std_logic; keycode : in std_logic_vector(3 downto 0);
           good, bad1, bad2, bad3, shift : out std_logic );
  end component;
  constant BLINK_MAX : integer := 9;   -- board: 24999999
  signal blink : std_logic;
  signal bcnt  : integer range 0 to BLINK_MAX;
  signal good_s, bad1_s, bad2_s, bad3_s, shift_s : std_logic;
begin
  process (clk, nrst)
  begin
    if nrst = '0' then bcnt <= 0; blink <= '0';
    elsif rising_edge(clk) then
      if bcnt = BLINK_MAX then bcnt <= 0; blink <= not blink;
      else bcnt <= bcnt + 1; end if;
    end if;
  end process;

  p2 : part2 port map ( clk => clk, nrst => nrst, key => key, keycode => keycode,
                        good => good_s, bad1 => bad1_s, bad2 => bad2_s,
                        bad3 => bad3_s, shift => shift_s );

  -- one LED of each group of 6 (same mux as keypad_de2_i1)
  led_r_left  <= blink when bad3_s = '1' else bad1_s;
  led_r_mid   <= blink when bad3_s = '1' else bad2_s;
  led_r_right <= blink when bad3_s = '1' else bad3_s;

  good <= good_s; bad1 <= bad1_s; bad2 <= bad2_s; bad3 <= bad3_s; blink_o <= blink;
end arc;
