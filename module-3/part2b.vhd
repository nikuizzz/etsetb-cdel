--part2 with LCD message selection (improvement 2)
-- MODULE 3: secret sequence now configured with the toggle switches
library ieee;
use ieee.std_logic_1164.all;

entity part2b is
  port ( clk, nrst, key          : in  std_logic;
         keycode                 : in  std_logic_vector(3 downto 0);
         sw                      : in  std_logic_vector(15 downto 0); -- MODULE 3: new input, secret sequence set by the toggle switches (4 digits x 4 bits)
         good, bad1, bad2, bad3  : out std_logic;
         shift                   : out std_logic;
         msg                     : out integer range 0 to 5 );
end part2b;

architecture arc of part2b is
type     errcnt_mach is (err0, err1, err2, err3);
type     seqdet_mach is (waiting, start, now1ok, now1ko, now2ok, now2ko,
                         now3ok, now3ko, now4ok, now4ko, seqok, seqko);
signal   errcnt : errcnt_mach;
signal   seqdet : seqdet_mach;
signal   code1  : std_logic_vector(3 downto 0); -- MODULE 3: was constant x"1", now a signal driven by the switches
signal   code2  : std_logic_vector(3 downto 0); -- MODULE 3: was constant x"2", now a signal driven by the switches
signal   code3  : std_logic_vector(3 downto 0); -- MODULE 3: was constant x"4", now a signal driven by the switches
signal   code4  : std_logic_vector(3 downto 0); -- MODULE 3: was constant x"8", now a signal driven by the switches
signal   code   : std_logic_vector(3 downto 0);
signal   bcdind, astind, almind           : std_logic;
signal   detecok, detecko, bcd_ok, bcd_ko : std_logic;
signal   good_i, wrong                    : std_logic;
begin

--secret sequence from the toggle switches                -- MODULE 3: new block
code1 <= sw(15 downto 12);                                -- MODULE 3: 1st digit on SW15..SW12 (leftmost)
code2 <= sw(11 downto 8);                                 -- MODULE 3: 2nd digit on SW11..SW8
code3 <= sw(7 downto 4);                                  -- MODULE 3: 3rd digit on SW7..SW4
code4 <= sw(3 downto 0);                                  -- MODULE 3: 4th digit on SW3..SW0

--key type detection
bcdind <= key and (not keycode(3) or ((not keycode(2) and not keycode(1))));
astind <= '1' when (key = '1' and keycode = x"e") else '0';
almind <= '1' when (key = '1' and keycode = x"f") else '0';

--sequence detector FSM
seq_detector : process (clk, nrst)
begin
    if nrst = '0' then seqdet <= waiting; good_i <= '0';
    elsif clk'event and clk = '1' then
      case seqdet is
        when waiting => if astind = '1' then seqdet <= start; end if;
        when start  =>  good_i <= '0';
                        if    astind = '1' then seqdet <= start;
                        elsif bcd_ok = '1' then seqdet <= now1ok;
                        elsif bcd_ko = '1' then seqdet <= now1ko;
                        end if;
        when now1ok =>  if    astind = '1' then seqdet <= start;
                        elsif bcd_ok = '1' then seqdet <= now2ok;
                        elsif bcd_ko = '1' then seqdet <= now2ko;
                        end if;
        when now1ko =>  if    astind = '1' then seqdet <= start;
                        elsif bcdind = '1' then seqdet <= now2ko;
                        end if;
        when now2ok =>  if    astind = '1' then seqdet <= start;
                        elsif bcd_ok = '1' then seqdet <= now3ok;
                        elsif bcd_ko = '1' then seqdet <= now3ko;
                        end if;
        when now2ko =>  if    astind = '1' then seqdet <= start;
                        elsif bcdind = '1' then seqdet <= now3ko;
                        end if;
        when now3ok =>  if    astind = '1' then seqdet <= start;
                        elsif bcd_ok = '1' then seqdet <= now4ok;
                        elsif bcd_ko = '1' then seqdet <= now4ko;
                        end if;
        when now3ko =>  if    astind = '1' then seqdet <= start;
                        elsif bcdind = '1' then seqdet <= now4ko;
                        end if;
        when now4ok =>  if    astind = '1' then seqdet <= start;
                        elsif almind = '1' then seqdet <= seqok;
                        end if;
        when now4ko =>  if    astind = '1' then seqdet <= start;
                        elsif almind = '1' then seqdet <= seqko;
                        end if;
        when seqok =>   seqdet <= waiting; good_i <= '1';
        when seqko =>   if errcnt /= err3 then seqdet <= waiting; end if;
        when others =>  null;
      end case;
    end if;
end process seq_detector;
-- good is driven from internal signal bcs we couldn't use good (out) on line 135 otherwise
good <= good_i;

--code selection and detection
code_sel : with seqdet select
  code <= code1 when start,
          code2 when now1ok | now1ko,
          code3 when now2ok | now2ko,
          code4 when others;

bcd_ok  <= '1' when bcdind = '1' and code = keycode  else '0';
bcd_ko  <= '1' when bcdind = '1' and code /= keycode else '0';

detecok <= '1' when seqdet = now4ok and almind = '1' else '0';
detecko <= '1' when seqdet = now4ko and almind = '1' else '0';

--errors counter FSM
err_counter : process (clk, nrst)
begin
    if nrst = '0' then errcnt <= err0;
    elsif clk'event and clk = '1' then
      case errcnt is
        when err0 => if    detecko = '1' then errcnt <= err1;
                     elsif detecok = '1' then errcnt <= err0;
                     end if;
        when err1 => if    detecok = '1' then errcnt <= err0;
                     elsif detecko = '1' then errcnt <= err2;
                     end if;
        when err2 => if    detecok = '1' then errcnt <= err0;
                     elsif detecko = '1' then errcnt <= err3;
                     end if;
        when err3 => errcnt <= err3;
      end case;
    end if;
end process err_counter;

-- the wrong flag is set to 0 on start, set to 1 when seqko
wrong_reg : process (clk, nrst)
begin
    if nrst = '0' then wrong <= '0';
    elsif clk'event and clk = '1' then
      if    seqdet = seqko  then wrong <= '1';
      elsif seqdet = start  then wrong <= '0';
      end if;
    end if;
end process wrong_reg;

--output generation
bad1   <= '1' when errcnt /= err0 else '0';
bad2   <= '1' when errcnt = err2 or errcnt = err3 else '0';
bad3   <= '1' when errcnt = err3 else '0';
shift  <= '0' when (seqdet = waiting or seqdet = seqko) else bcdind;

--LCD message
msg <= 5 when errcnt = err3 else                                         -- System Locked
       3 when seqdet = seqok or (seqdet = waiting and good_i = '1') else -- Right code
       4 when seqdet = seqko or (seqdet = waiting and wrong = '1') else  -- Wrong code
       1 when seqdet = waiting else                                      -- Press * to start
       2;                                                                -- Enter PIN code

end arc;