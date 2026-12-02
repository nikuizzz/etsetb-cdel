-- MODULE 3 improvement: RS-232 serial communication (serial_com)
-- Sends to the PC the same messages and the same digits that are shown on the LCD.
--   * Line format (ASCII, 9600 baud, 8 data bits, no parity, 1 start bit, 1 stop bit):
--       - when the message changes:  "<text of the message>" CR LF
--       - when the digits change:    CR "<digits typed so far>"   (the line is rewritten as it grows)
--     If a digits line is still open when a new message must be sent, CR LF is sent first.
--   * Message numbers are the same as in LCD_int (0 = nothing):
--       1 Press * to start   2 Enter PIN Code   3 Right Code!   4 Wrong Code!   5 System Locked
--       6 Enter new code     7 Confirm new code 8 Code changed!  9 Codes differ!
--   * digits = same register as for the LCD (4 digits, newest on the right, F = empty).
-- clk is meant to be the 50 MHz clock of the board (CLKDIV = 50e6 / 9600 = 5208).
-- message and digits come from the keypad clock domain (sclk), so they are synchronised
-- (2 flip-flops) and only accepted when they have not changed for 16 cycles of clk.
library ieee;
use ieee.std_logic_1164.all;
use ieee.numeric_std.all;

entity serial_com is
  generic ( CLKDIV : integer := 5208 );                   -- clk cycles per bit (50 MHz / 9600 baud)
  port ( clk, nrst : in  std_logic;
         message   : in  integer range 0 to 9;            -- same msg as the LCD
         digits    : in  std_logic_vector(15 downto 0);   -- same digits register as the LCD
         UART_TXD  : out std_logic );                     -- TX pin of the RS-232 port
end serial_com;

architecture arc of serial_com is
  -- texts of the messages (16 characters, padded with spaces) and their real length
  type txt_array is array (0 to 9) of string(1 to 16);   -- index 0 = no message
  constant TXT : txt_array := ( "                ",
                                "Press * to start",
                                "Enter PIN Code  ",
                                "Right Code!     ",
                                "Wrong Code!     ",
                                "System Locked   ",
                                "Enter new code  ",
                                "Confirm new code",
                                "Code changed!   ",
                                "Codes differ!   " );
  type len_array is array (0 to 9) of integer range 0 to 16;
  constant LEN : len_array := ( 0, 16, 14, 11, 11, 13, 14, 16, 13, 13 );

  constant CR : std_logic_vector(7 downto 0) := x"0D";
  constant LF : std_logic_vector(7 downto 0) := x"0A";

  -- input synchronisation
  signal raw, s1, s2, prev : std_logic_vector(19 downto 0);   -- message (4 bits) & digits (16 bits)
  signal stable_cnt        : integer range 0 to 15;
  signal msg_st            : integer range 0 to 9;            -- message once stable
  signal dig_st            : std_logic_vector(15 downto 0);   -- digits once stable

  -- UART transmitter
  signal tx_start, busy, txd : std_logic;
  signal tx_data             : std_logic_vector(7 downto 0);
  signal baud_cnt            : integer range 0 to CLKDIV - 1;
  signal bitidx              : integer range 0 to 9;
  signal shreg               : std_logic_vector(9 downto 0);

  -- formatter
  type fmt_state is (f_idle, f_next, f_send, f_wait);
  signal fst        : fmt_state;
  signal kind       : std_logic;                              -- '0' = message line, '1' = digits
  signal pos        : integer range 0 to 21;                  -- position in the line being sent
  signal pre        : integer range 0 to 2;                   -- CR LF before the message if a digits line is open
  signal msg_snap   : integer range 0 to 9;
  signal dig_snap   : std_logic_vector(15 downto 0);
  signal sent_msg   : integer range 0 to 9;
  signal sent_dig   : std_logic_vector(15 downto 0);
  signal line_open  : std_logic;                              -- '1' = digits written on the line, no LF yet
begin

  UART_TXD <= txd;

  ---------------- synchroniser and stability filter ----------------
  raw <= std_logic_vector(to_unsigned(message, 4)) & digits;

  sync : process (clk, nrst)
  begin
    if nrst = '0' then
      s1 <= (others => '0'); s2 <= (others => '0'); prev <= (others => '0');
      stable_cnt <= 0; msg_st <= 0; dig_st <= x"FFFF";
    elsif rising_edge(clk) then
      s1 <= raw; s2 <= s1;
      if s2 /= prev then
        prev <= s2; stable_cnt <= 0;
      elsif stable_cnt < 15 then
        stable_cnt <= stable_cnt + 1;
      else
        if to_integer(unsigned(prev(19 downto 16))) <= 9 then
          msg_st <= to_integer(unsigned(prev(19 downto 16)));
        end if;
        dig_st <= prev(15 downto 0);
      end if;
    end if;
  end process sync;

  ---------------- UART transmitter (1 start, 8 data LSB first, 1 stop) ----------------
  uart_tx : process (clk, nrst)
  begin
    if nrst = '0' then
      txd <= '1'; busy <= '0'; baud_cnt <= 0; bitidx <= 0; shreg <= (others => '1');
    elsif rising_edge(clk) then
      if busy = '0' then
        if tx_start = '1' then
          shreg <= '1' & tx_data & '0';                      -- stop & data & start
          busy <= '1'; baud_cnt <= 0; bitidx <= 0;
          txd <= '0';                                        -- start bit
        end if;
      else
        if baud_cnt = CLKDIV - 1 then
          baud_cnt <= 0;
          if bitidx = 9 then                                 -- stop bit finished
            busy <= '0'; txd <= '1';
          else
            bitidx <= bitidx + 1;
            txd <= shreg(bitidx + 1);
          end if;
        else
          baud_cnt <= baud_cnt + 1;
        end if;
      end if;
    end if;
  end process uart_tx;

  ---------------- formatter: decides which character is sent next ----------------
  formatter : process (clk, nrst)
    variable c : character;
  begin
    if nrst = '0' then
      fst <= f_idle; kind <= '0'; pos <= 0; pre <= 0;
      msg_snap <= 0; dig_snap <= x"FFFF";
      sent_msg <= 0; sent_dig <= x"FFFF"; line_open <= '0';
      tx_start <= '0'; tx_data <= (others => '0');
    elsif rising_edge(clk) then
      tx_start <= '0';
      case fst is
        when f_idle =>
          if msg_st /= sent_msg then
            sent_msg <= msg_st;
            if msg_st /= 0 then                              -- message 0 = nothing to say
              kind <= '0'; msg_snap <= msg_st; pos <= 0;
              if line_open = '1' then pre <= 2; else pre <= 0; end if;
              fst <= f_next;
            end if;
          elsif dig_st /= sent_dig then
            sent_dig <= dig_st;
            if dig_st /= x"FFFF" then                        -- cleared digits: nothing to say
              kind <= '1'; dig_snap <= dig_st; pos <= 0; fst <= f_next;
            end if;
          end if;

        when f_next =>
          if kind = '0' then                                 -- message: [CR LF] text CR LF
            if pos < pre then
              if pos = 0 then tx_data <= CR; else tx_data <= LF; end if;
              fst <= f_send; pos <= pos + 1;
            elsif pos < pre + LEN(msg_snap) then
              c := TXT(msg_snap)(pos - pre + 1);
              tx_data <= std_logic_vector(to_unsigned(character'pos(c), 8));
              fst <= f_send; pos <= pos + 1;
            elsif pos = pre + LEN(msg_snap) then
              tx_data <= CR; fst <= f_send; pos <= pos + 1;
            elsif pos = pre + LEN(msg_snap) + 1 then
              tx_data <= LF; fst <= f_send; pos <= pos + 1;
              line_open <= '0';
            else
              fst <= f_idle;
            end if;
          else                                               -- digits: CR then the digits typed
            if pos = 0 then
              tx_data <= CR; fst <= f_send; pos <= 1;
              line_open <= '1';
            elsif pos <= 4 then
              case pos is
                when 1 => tx_data <= x"3" & dig_snap(15 downto 12);
                when 2 => tx_data <= x"3" & dig_snap(11 downto 8);
                when 3 => tx_data <= x"3" & dig_snap(7 downto 4);
                when others => tx_data <= x"3" & dig_snap(3 downto 0);
              end case;
              pos <= pos + 1;
              if (pos = 1 and dig_snap(15 downto 12) = x"F") or
                 (pos = 2 and dig_snap(11 downto 8)  = x"F") or
                 (pos = 3 and dig_snap(7 downto 4)   = x"F") or
                 (pos = 4 and dig_snap(3 downto 0)   = x"F") then
                fst <= f_next;                               -- empty position, nothing to send
              else
                fst <= f_send;
              end if;
            else
              fst <= f_idle;
            end if;
          end if;

        when f_send =>
          tx_start <= '1'; fst <= f_wait;

        when f_wait =>                                       -- busy rises the cycle after tx_start
          if busy = '0' and tx_start = '0' then fst <= f_next; end if;
      end case;
    end if;
  end process formatter;

end arc;
