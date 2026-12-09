--part2 with LCD message selection (improvement 2)
-- MODULE 3: secret sequence configured with the toggle switches
-- MODULE 3 (code change): secret sequence can also be changed with the keypad:
--                         * old_code B new_code # new_code #   (B = ENTER)
-- MODULE 3 (cursor): the 4 digits are stored in a buffer that can be edited with a
--                    cursor (moved with 2 pushbuttons) and are checked only on '#'
library ieee;
use ieee.std_logic_1164.all;

entity part2b is
  port ( clk, nrst, key          : in  std_logic;
         keycode                 : in  std_logic_vector(3 downto 0);
         sw                      : in  std_logic_vector(15 downto 0); -- MODULE 3: new input, secret sequence set by the toggle switches (4 digits x 4 bits)
         mvl, mvr                : in  std_logic;                     -- MODULE 3 (cursor): one-clock pulses, move the cursor left / right (pushbuttons)
         good, bad1, bad2, bad3  : out std_logic;
         shift                   : out std_logic;
         cur_code                : out std_logic_vector(15 downto 0); -- MODULE 3 (code change): secret sequence in use (for the trick mode)
         buf                     : out std_logic_vector(15 downto 0); -- MODULE 3 (cursor): the 4 digits being typed (F = empty), replaces the num register of the top level
         cur                     : out integer range 0 to 3;          -- MODULE 3 (cursor): cursor position (0 = leftmost digit)
         msg                     : out integer range 0 to 9 );        -- MODULE 3 (code change): 4 new messages (was: 0 to 5)
end part2b;

architecture arc of part2b is
type     errcnt_mach is (err0, err1, err2, err3);
type     seqdet_mach is (waiting, start, entry, seqok, seqko,           -- MODULE 3 (cursor): now1ok..now4ko replaced by entry (digits checked on '#')
                         cfg1, cfg2, cfgok, cfgfail);                   -- MODULE 3 (code change): new code, confirmation, result
signal   errcnt : errcnt_mach;
signal   seqdet : seqdet_mach;
-- MODULE 3 (cursor): code1..code4, code, bcd_ok and bcd_ko removed (the digits are no longer checked one by one)
signal   bcdind, astind, almind           : std_logic;
signal   detecok, detecko                 : std_logic;
signal   good_i, wrong                    : std_logic;
signal   entind                           : std_logic;                     -- MODULE 3 (code change): key B (ENTER) pressed
signal   code_reg                         : std_logic_vector(15 downto 0); -- MODULE 3 (code change): register holding the secret sequence
signal   sw_d                             : std_logic_vector(15 downto 0); -- MODULE 3 (code change): switches one clock before (change detection)
signal   init                             : std_logic;                     -- MODULE 3 (code change): '1' after reset, to load the switches once
signal   newc1                            : std_logic_vector(15 downto 0); -- MODULE 3 (code change): new code, 1st entry
signal   chg_ok, chg_ko                   : std_logic;                     -- MODULE 3 (code change): result of the last change (for the message)
signal   buf_i                            : std_logic_vector(15 downto 0); -- MODULE 3 (cursor): digits buffer (internal copy of buf)
signal   cur_i                            : integer range 0 to 3;          -- MODULE 3 (cursor): cursor position (internal copy of cur)
signal   full                             : std_logic;                     -- MODULE 3 (cursor): '1' when the 4 digits are typed (no F left)
signal   editing                          : std_logic;                     -- MODULE 3 (cursor): '1' in the states where digits can be typed
signal   clrbuf                           : std_logic;                     -- MODULE 3 (cursor): '1' when the buffer must be emptied
begin

--secret sequence register                                 -- MODULE 3 (code change): replaces the direct link to the switches
-- loaded from the switches after reset and each time a switch moves,
-- loaded from the keypad when a code change succeeds (the last action wins)
code_register : process (clk, nrst)
begin
    if nrst = '0' then code_reg <= x"0000"; sw_d <= x"0000"; init <= '1'; -- MODULE 3 (code change): init = 1 forces a load from the switches
    elsif clk'event and clk = '1' then
      sw_d <= sw;                                          -- MODULE 3 (code change): memorise the switches
      if init = '1' or sw /= sw_d then                     -- MODULE 3 (code change): after reset, or a switch has moved
        code_reg <= sw; init <= '0';                       -- MODULE 3 (code change): the code is the one of the switches
      elsif seqdet = cfgok then                            -- MODULE 3 (code change): code change confirmed
        code_reg <= newc1;                                 -- MODULE 3 (code change): the code is the new one
      end if;
    end if;
end process code_register;
cur_code <= code_reg;                                      -- MODULE 3 (code change): code in use, to the top level

--key type detection
bcdind <= key and (not keycode(3) or ((not keycode(2) and not keycode(1))));
astind <= '1' when (key = '1' and keycode = x"e") else '0';
almind <= '1' when (key = '1' and keycode = x"f") else '0';
entind <= '1' when (key = '1' and keycode = x"b") else '0'; -- MODULE 3 (code change): B = ENTER

-- MODULE 3 (cursor): digits buffer and cursor
full <= '1' when buf_i(15 downto 12) /= x"F" and buf_i(11 downto 8) /= x"F" and   -- MODULE 3 (cursor): every position
                 buf_i(7 downto 4)   /= x"F" and buf_i(3 downto 0)  /= x"F"        -- MODULE 3 (cursor): holds a digit
        else '0';
editing <= '1' when seqdet = entry or seqdet = cfg1 or seqdet = cfg2 else '0';     -- MODULE 3 (cursor): states where the buffer can be edited
clrbuf  <= '1' when seqdet = start or seqdet = cfgok or seqdet = cfgfail or        -- MODULE 3 (cursor): new sequence, or end of a code change
                    (seqdet = entry and entind = '1' and full = '1' and buf_i = code_reg) or -- MODULE 3 (cursor): new code entry starts
                    (seqdet = cfg1 and almind = '1' and full = '1')                  -- MODULE 3 (cursor): confirmation entry starts
           else '0';

buffer_reg : process (clk, nrst)                                                   -- MODULE 3 (cursor): new process
begin
    if nrst = '0' then buf_i <= x"FFFF"; cur_i <= 0;                               -- MODULE 3 (cursor): empty buffer, cursor on the left
    elsif clk'event and clk = '1' then
      if clrbuf = '1' then
        buf_i <= x"FFFF"; cur_i <= 0;                                              -- MODULE 3 (cursor): empty the buffer
      elsif editing = '1' then
        if bcdind = '1' then                                                       -- MODULE 3 (cursor): a digit is written at the cursor position
          case cur_i is
            when 0      => buf_i(15 downto 12) <= keycode;
            when 1      => buf_i(11 downto 8)  <= keycode;
            when 2      => buf_i(7 downto 4)   <= keycode;
            when others => buf_i(3 downto 0)   <= keycode;
          end case;
          if cur_i < 3 then cur_i <= cur_i + 1; end if;                            -- MODULE 3 (cursor): then the cursor moves right
        elsif mvl = '1' and cur_i > 0 then cur_i <= cur_i - 1;                     -- MODULE 3 (cursor): left pushbutton
        elsif mvr = '1' and cur_i < 3 then cur_i <= cur_i + 1;                     -- MODULE 3 (cursor): right pushbutton
        end if;
      end if;
    end if;
end process buffer_reg;
buf <= buf_i;                                                                      -- MODULE 3 (cursor): to the top level (displays and LCD)
cur <= cur_i;                                                                      -- MODULE 3 (cursor): to the top level (LCD cursor)

--sequence detector FSM
seq_detector : process (clk, nrst)
begin
    if nrst = '0' then seqdet <= waiting; good_i <= '0';
    elsif clk'event and clk = '1' then
      case seqdet is
        when waiting => if astind = '1' then seqdet <= start; end if;
        when start  =>  good_i <= '0';
                        seqdet <= entry;                                           -- MODULE 3 (cursor): start only empties the buffer (clrbuf), then entry
        when entry  =>  if    astind = '1' then seqdet <= start;                   -- MODULE 3 (cursor): '*' restarts the sequence
                        elsif almind = '1' and full = '1' then                     -- MODULE 3 (cursor): '#' with 4 digits: check the whole buffer
                          if buf_i = code_reg then seqdet <= seqok;                -- MODULE 3 (cursor): right sequence
                          else seqdet <= seqko; end if;                            -- MODULE 3 (cursor): wrong sequence
                        elsif entind = '1' and full = '1' then                     -- MODULE 3 (code change): ENTER with 4 digits (old code)
                          if buf_i = code_reg then seqdet <= cfg1;                 -- MODULE 3 (code change): right old code -> type the new code
                          else seqdet <= seqko; end if;                            -- MODULE 3 (code change): wrong old code = wrong sequence
                        end if;
        when seqok =>   seqdet <= waiting; good_i <= '1';
        when seqko =>   if errcnt /= err3 then seqdet <= waiting; end if;
        -------- code change --------                                             -- MODULE 3 (code change): new block
        when cfg1   =>  if    astind = '1' then seqdet <= start;                  -- MODULE 3 (code change): '*' cancels
                        elsif almind = '1' and full = '1' then                    -- MODULE 3 (cursor): '#' with 4 digits ends the 1st entry
                          newc1 <= buf_i; seqdet <= cfg2;                         -- MODULE 3 (cursor): keep the new code, then confirmation
                        end if;
        when cfg2   =>  if    astind = '1' then seqdet <= start;                  -- MODULE 3 (code change): '*' cancels
                        elsif almind = '1' and full = '1' then                    -- MODULE 3 (cursor): '#' with 4 digits ends the confirmation
                          if buf_i = newc1 then seqdet <= cfgok;                  -- MODULE 3 (code change): same code twice -> accepted
                          else seqdet <= cfgfail; end if;                         -- MODULE 3 (code change): different -> failed
                        end if;
        when cfgok   => seqdet <= waiting;                                        -- MODULE 3 (code change): code_reg is loaded during this state
        when cfgfail => seqdet <= waiting;                                        -- MODULE 3 (code change): the code does not change
        when others =>  null;
      end case;
    end if;
end process seq_detector;
-- good is driven from internal signal bcs we couldn't use good (out) on line 135 otherwise
good <= good_i;

-- MODULE 3 (cursor): the sequence is checked on '#' (or ENTER) with the whole buffer (was: digit by digit, states now4ok / now4ko)
detecok <= '1' when seqdet = entry and (almind = '1' or entind = '1') and full = '1' and buf_i = code_reg  else '0';
detecko <= '1' when seqdet = entry and (almind = '1' or entind = '1') and full = '1' and buf_i /= code_reg else '0';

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

-- MODULE 3 (code change): result flags of the last code change, cleared on start (same idea as wrong)
chg_reg : process (clk, nrst)
begin
    if nrst = '0' then chg_ok <= '0'; chg_ko <= '0';
    elsif clk'event and clk = '1' then
      if    seqdet = cfgok   then chg_ok <= '1'; chg_ko <= '0';
      elsif seqdet = cfgfail then chg_ok <= '0'; chg_ko <= '1';
      elsif seqdet = start   then chg_ok <= '0'; chg_ko <= '0';
      end if;
    end if;
end process chg_reg;

--output generation
bad1   <= '1' when errcnt /= err0 else '0';
bad2   <= '1' when errcnt = err2 or errcnt = err3 else '0';
bad3   <= '1' when errcnt = err3 else '0';
shift  <= bcdind when editing = '1' else '0';                                       -- MODULE 3 (cursor): a digit is accepted (was: '0' in waiting / seqko)

--LCD message
msg <= 5 when errcnt = err3 else                                         -- System Locked
       6 when seqdet = cfg1 else                                         -- MODULE 3 (code change): New code:
       7 when seqdet = cfg2 else                                         -- MODULE 3 (code change): Confirm code:
       8 when seqdet = cfgok or (seqdet = waiting and chg_ok = '1') else  -- MODULE 3 (code change): Code changed
       9 when seqdet = cfgfail or (seqdet = waiting and chg_ko = '1') else -- MODULE 3 (code change): Code not changed
       3 when seqdet = seqok or (seqdet = waiting and good_i = '1') else -- Right code
       4 when seqdet = seqko or (seqdet = waiting and wrong = '1') else  -- Wrong code
       1 when seqdet = waiting else                                      -- Press * to start
       2;                                                                -- Enter PIN code

end arc;
