-- MODULE 3 improvement: RS-232 serial communication (serial_com)
-- Sends to the PC the same message and the same digits that are shown on the LCD.
-- Each time the message or the digits change, one text line is sent:
--     16 characters of the message, a space, the 4 digits (space = empty), CR, LF
--     e.g.  "Enter PIN Code   12  "  (+ CR LF)
-- RS-232 format: 1 start bit, 8 data bits (LSB first), 1 stop bit, no parity.
-- clk must be the keypad clock sclk, the same clock as part2b, so message and digits can be
-- read directly (no synchroniser needed).
-- Bit rate = sclk / CLKDIV. Default CLKDIV = 20 for sclk = q(10) = 50 MHz / 2^11 = 24.41 kHz:
--   24414 / 20 = 1221 bit/s (target 1200, error 1.7 %, fine: the PC samples in the middle of each bit).
-- If sclk changes, change CLKDIV (generic map in the top level): CLKDIV = sclk / 1200.
library ieee;
use ieee.std_logic_1164.all;
use ieee.numeric_std.all;

entity serial_com is
  generic ( CLKDIV : integer := 20 );                      -- clk cycles per bit
  port ( clk, nrst : in  std_logic;
         message   : in  integer range 0 to 9;             -- same msg as the LCD
         digits    : in  std_logic_vector(15 downto 0);    -- same digits register as the LCD (F = empty)
         UART_TXD  : out std_logic );                      -- TX pin of the RS-232 port
end serial_com;

architecture arc of serial_com is
  -- texts of the messages, same as LCD_int (index 0 = no message)
  type txt_array is array (0 to 9) of string(1 to 16);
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

  -- parallel to serial converter
  signal txd, busy, tx_start : std_logic;
  signal tx_data  : std_logic_vector(7 downto 0);
  signal shreg    : std_logic_vector(9 downto 0);      -- stop & data & start
  signal baud_cnt : integer range 0 to CLKDIV - 1;
  signal bitidx   : integer range 0 to 9;

  -- line sender
  type fmt_state is (f_idle, f_next, f_send, f_wait);
  signal fst      : fmt_state;
  signal pos      : integer range 0 to 23;             -- character of the line being sent
  signal msg_snap, sent_msg : integer range 0 to 9;
  signal dig_snap, sent_dig : std_logic_vector(15 downto 0);
begin
  UART_TXD <= txd;

  ---------------- parallel to serial converter ----------------
  uart_tx : process (clk, nrst)
  begin
    if nrst = '0' then
      txd <= '1'; busy <= '0'; baud_cnt <= 0; bitidx <= 0; shreg <= (others => '1');
    elsif rising_edge(clk) then
      if busy = '0' then
        if tx_start = '1' then
          shreg <= '1' & tx_data & '0';
          busy <= '1'; baud_cnt <= 0; bitidx <= 0;
          txd <= '0';                                  -- start bit
        end if;
      elsif baud_cnt = CLKDIV - 1 then                 -- end of one bit
        baud_cnt <= 0;
        if bitidx = 9 then busy <= '0'; txd <= '1';    -- end of the stop bit
        else bitidx <= bitidx + 1; txd <= shreg(bitidx + 1);
        end if;
      else
        baud_cnt <= baud_cnt + 1;
      end if;
    end if;
  end process uart_tx;

  ---------------- line sender ----------------
  sender : process (clk, nrst)
    variable nib : std_logic_vector(3 downto 0);
  begin
    if nrst = '0' then
      fst <= f_idle; pos <= 0; tx_start <= '0'; tx_data <= (others => '0');
      msg_snap <= 0; dig_snap <= x"FFFF"; sent_msg <= 0; sent_dig <= x"FFFF";
    elsif rising_edge(clk) then
      tx_start <= '0';
      case fst is
        when f_idle =>                                 -- wait for a change of message or digits
          if message /= sent_msg or digits /= sent_dig then
            sent_msg <= message; sent_dig <= digits;
            msg_snap <= message; dig_snap <= digits; pos <= 0;
            if message /= 0 then fst <= f_next; end if;
          end if;

        when f_next =>                                 -- choose the next character of the line
          if pos = 23 then
            fst <= f_idle;
          else
            if pos < 16 then
              tx_data <= std_logic_vector(to_unsigned(character'pos(TXT(msg_snap)(pos + 1)), 8));
            elsif pos = 16 then
              tx_data <= x"20";                        -- space
            elsif pos < 21 then                        -- the 4 digits, leftmost first
              case pos is
                when 17     => nib := dig_snap(15 downto 12);
                when 18     => nib := dig_snap(11 downto 8);
                when 19     => nib := dig_snap(7 downto 4);
                when others => nib := dig_snap(3 downto 0);
              end case;
              if nib = x"F" then tx_data <= x"20"; else tx_data <= x"3" & nib; end if;
            elsif pos = 21 then
              tx_data <= x"0D";                        -- CR
            else
              tx_data <= x"0A";                        -- LF
            end if;
            pos <= pos + 1; fst <= f_send;
          end if;

        when f_send =>                                 -- one pulse to the converter
          tx_start <= '1'; fst <= f_wait;

        when f_wait =>                                 -- wait until the character is sent
          if busy = '0' and tx_start = '0' then fst <= f_next; end if;
      end case;
    end if;
  end process sender;
end arc;
