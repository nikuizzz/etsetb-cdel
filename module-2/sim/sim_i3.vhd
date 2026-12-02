-- SIMULATION-ONLY test wrapper for improvement 3 (trick mode), not used on the board.
-- Same logic as keypad_de2_i3.vhd (trick T flip-flop, key_eff mask, digit register,
-- display mux, part2b), driven directly by key/keycode (no keypad scanning, no LCD).
library ieee;
use ieee.std_logic_1164.all;

entity sim_i3 is
  port ( clk, nrst, key : in  std_logic;
         keycode        : in  std_logic_vector(3 downto 0);
         trick_o, key_eff_o, good, bad1, shift : out std_logic;
         display        : out std_logic_vector(15 downto 0);
         msg            : out integer range 0 to 5 );
end sim_i3;

architecture arc of sim_i3 is
  component part2b
    port ( clk, nrst, key : in std_logic; keycode : in std_logic_vector(3 downto 0);
           good, bad1, bad2, bad3, shift : out std_logic; msg : out integer range 0 to 5 );
  end component;
  signal trick, abcdind, key_eff, shift_s : std_logic;
  signal num  : std_logic_vector(15 downto 0);
  signal ndig : integer range 0 to 4;
begin
  abcdind <= '1' when key = '1' and (keycode = x"A" or keycode = x"B" or
                                     keycode = x"C" or keycode = x"D") else '0';
  process (clk, nrst)
  begin
    if nrst = '0' then trick <= '0';
    elsif rising_edge(clk) then
      if abcdind = '1' then trick <= not trick; end if;
    end if;
  end process;
  key_eff <= key and not trick;

  p2 : part2b port map ( clk => clk, nrst => nrst, key => key_eff, keycode => keycode,
                         good => good, bad1 => bad1, bad2 => open, bad3 => open,
                         shift => shift_s, msg => msg );

  process (clk, nrst)
  begin
    if nrst = '0' then num <= x"FFFF"; ndig <= 0;
    elsif rising_edge(clk) then
      if key_eff = '1' and keycode = x"E" then num <= x"FFFF"; ndig <= 0;
      elsif shift_s = '1' and ndig < 4 then
        num <= num(11 downto 0) & keycode; ndig <= ndig + 1;
      end if;
    end if;
  end process;

  display   <= x"1248" when trick = '1' else num;
  trick_o   <= trick; key_eff_o <= key_eff; shift <= shift_s;
end arc;
