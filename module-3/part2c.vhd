--part2 with LCD message selection (improvement 2)
-- MODULE 3: secret sequence now configured with the toggle switches
-- MODULE 3 improvement 1: the secret sequence can also be changed from the keypad:
--   <*> old_code <A = ENTER> new_code <#> new_code <#>
library ieee;
use ieee.std_logic_1164.all;

entity part2c is
  port ( clk, nrst, key          : in  std_logic;
         keycode                 : in  std_logic_vector(3 downto 0);
         sw                      : in  std_logic_vector(15 downto 0); -- MODULE 3: new input, secret sequence set by the toggle switches (4 digits x 4 bits)
         good, bad1, bad2, bad3  : out std_logic;
         shift                   : out std_logic;
         clr                     : out std_logic;                     -- MODULE 3 (i1): clear the digits shown ('*', or phase change of a code change)
         msg                     : out integer range 0 to 9 );        -- MODULE 3 (i1): 4 new messages (6..9)
end part2c;

architecture arc of part2c is
type     errcnt_mach is (err0, err1, err2, err3);
type     seqdet_mach is (waiting, start, now1ok, now1ko, now2ok, now2ko,
                         now3ok, now3ko, now4ok, now4ko, seqok, seqko,
                         cfgnew, cfgcnf, cfgok, cfgko);                     -- MODULE 3 (i1): code change states
signal   errcnt : errcnt_mach;
signal   seqdet : seqdet_mach;
signal   code_reg : std_logic_vector(15 downto 0);  -- MODULE 3 (i1): current secret sequence (loaded from the switches, or changed by the keypad)
signal   sw_s1, sw_s2, sw_prev : std_logic_vector(15 downto 0); -- MODULE 3 (i1): switches synchronised (2 FF) + previous value
signal   newc, cnfc : std_logic_vector(15 downto 0); -- MODULE 3 (i1): new code and its confirmation
signal   ncnt   : integer range 0 to 4;              -- MODULE 3 (i1): digits received in the current code change phase
signal   enterind, endind : std_logic;               -- MODULE 3 (i1): ENTER key (A), end of sequence key (# or A)
signal   chg_ok, chg_ko : std_logic;                 -- MODULE 3 (i1): result of the last code change (kept for the LCD message)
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
code1 <= code_reg(15 downto 12);                          -- MODULE 3 (i1): 1st digit (leftmost)
code2 <= code_reg(11 downto 8);                           -- MODULE 3 (i1): 2nd digit
code3 <= code_reg(7 downto 4);                            -- MODULE 3 (i1): 3rd digit
code4 <= code_reg(3 downto 0);                            -- MODULE 3 (i1): 4th digit

-- MODULE 3 (i1): the secret sequence register.
-- Loaded from SW15..SW0 each time a switch is moved (as in the minimum features) and
-- replaced by the new code when a code change succeeds (the last one to act wins).
code_register : process (clk, nrst)
begin
    if nrst = '0' then
      code_reg <= (others => '0'); sw_s1 <= (others => '0');
      sw_s2 <= (others => '0'); sw_prev <= (others => '0');
    elsif clk'event and clk = '1' then
      sw_s1 <= sw; sw_s2 <= sw_s1; sw_prev <= sw_s2;      -- synchroniser (the switches are asynchronous)
      if sw_s2 /= sw_prev then code_reg <= sw_s2;
      elsif seqdet = cfgok then code_reg <= newc;
      end if;
    end if;
end process code_register;

--key type detection
bcdind <= key and (not keycode(3) or ((not keycode(2) and not keycode(1))));
astind <= '1' when (key = '1' and keycode = x"e") else '0';
almind <= '1' when (key = '1' and keycode = x"f") else '0';
enterind <= '1' when (key = '1' and keycode = x"a") else '0';   -- MODULE 3 (i1): ENTER key = A
endind <= almind or enterind;                                    -- MODULE 3 (i1): after the 4 digits, # (check) or A (change code)

--sequence detector FSM
seq_detector : process (clk, nrst)
begin
    if nrst = '0' then seqdet <= waiting; good_i <= '0'; chg_ok <= '0'; chg_ko <= '0';
    elsif clk'event and clk = '1' then
      case seqdet is
        when waiting => if astind = '1' then seqdet <= start; end if;
        when start  =>  good_i <= '0'; chg_ok <= '0'; chg_ko <= '0';   -- MODULE 3 (i1): chg flags cleared too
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
                        elsif enterind = '1' then seqdet <= cfgnew;      -- MODULE 3 (i1): old code ok + ENTER -> change code
                        end if;
        when now4ko =>  if    astind = '1' then seqdet <= start;
                        elsif endind = '1' then seqdet <= seqko;         -- MODULE 3 (i1): wrong old code + ENTER = wrong code too
                        end if;
        when seqok =>   seqdet <= waiting; good_i <= '1';
        when seqko =>   if errcnt /= err3 then seqdet <= waiting; end if;
        -- MODULE 3 (i1): code change. 4 digits of the new code, '#', 4 digits again, '#'
        when cfgnew =>  if    astind = '1' then seqdet <= start;
                        elsif almind = '1' and ncnt = 4 then seqdet <= cfgcnf;
                        end if;
        when cfgcnf =>  if    astind = '1' then seqdet <= start;
                        elsif almind = '1' and ncnt = 4 then
                          if cnfc = newc then seqdet <= cfgok; else seqdet <= cfgko; end if;
                        end if;
        when cfgok =>   seqdet <= waiting; chg_ok <= '1';
        when cfgko =>   seqdet <= waiting; chg_ko <= '1';
      end case;
    end if;
end process seq_detector;
-- good is driven from internal signal bcs we couldn't use good (out) on line 135 otherwise
good <= good_i;

-- MODULE 3 (i1): capture of the digits of the new code and of its confirmation
newcode_capture : process (clk, nrst)
begin
    if nrst = '0' then ncnt <= 0; newc <= (others => '0'); cnfc <= (others => '0');
    elsif clk'event and clk = '1' then
      case seqdet is
        when cfgnew => if bcdind = '1' and ncnt < 4 then
                         newc <= newc(11 downto 0) & keycode; ncnt <= ncnt + 1;
                       elsif almind = '1' and ncnt = 4 then ncnt <= 0;
                       end if;
        when cfgcnf => if bcdind = '1' and ncnt < 4 then
                         cnfc <= cnfc(11 downto 0) & keycode; ncnt <= ncnt + 1;
                       elsif almind = '1' and ncnt = 4 then ncnt <= 0;
                       end if;
        when others => ncnt <= 0;
      end case;
    end if;
end process newcode_capture;

--code selection and detection
code_sel : with seqdet select
  code <= code1 when start,
          code2 when now1ok | now1ko,
          code3 when now2ok | now2ko,
          code4 when others;

bcd_ok  <= '1' when bcdind = '1' and code = keycode  else '0';
bcd_ko  <= '1' when bcdind = '1' and code /= keycode else '0';

detecok <= '1' when seqdet = now4ok and endind = '1' else '0';   -- MODULE 3 (i1): A (ENTER) is an attempt too
detecko <= '1' when seqdet = now4ko and endind = '1' else '0';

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
shift  <= '0' when (seqdet = waiting or seqdet = seqko or seqdet = cfgok or seqdet = cfgko) else bcdind;
-- MODULE 3 (i1): clear the digits on '*' (as before) and when a phase of the code change ends
clr    <= '1' when key = '1' and (keycode = x"e" or
                                  (seqdet = now4ok and enterind = '1') or
                                  ((seqdet = cfgnew or seqdet = cfgcnf) and almind = '1' and ncnt = 4)) else '0';

--LCD message
msg <= 5 when errcnt = err3 else                                         -- System Locked
       6 when seqdet = cfgnew else                                       -- MODULE 3 (i1): Enter new code
       7 when seqdet = cfgcnf else                                       -- MODULE 3 (i1): Confirm new code
       8 when seqdet = cfgok or (seqdet = waiting and chg_ok = '1') else -- MODULE 3 (i1): Code changed!
       9 when seqdet = cfgko or (seqdet = waiting and chg_ko = '1') else -- MODULE 3 (i1): Codes differ!
       3 when seqdet = seqok or (seqdet = waiting and good_i = '1') else -- Right code
       4 when seqdet = seqko or (seqdet = waiting and wrong = '1') else  -- Wrong code
       1 when seqdet = waiting else                                      -- Press * to start
       2;                                                                -- Enter PIN code

end arc;