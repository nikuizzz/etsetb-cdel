library ieee;
use ieee.std_logic_1164.all;
use ieee.numeric_std.all;

entity serial_com is
  -- keypad's sclk: 50 MHZ / q(10) ~= 24414 Hz
  -- 24414 / 20 = 1220 Hz ~= 1200 bit/s (baud rate selected for the RS232 communication)
  generic ( BIT_PERIOD : integer := 20 );
  port ( clk, nrst : in  std_logic;
         message   : in  integer range 0 to 9;                 -- current LCD message
         digits    : in  std_logic_vector(15 downto 0);        -- current LCD digits
         UART_TXD  : out std_logic );                          -- RS232 output 
end serial_com;

architecture arc of serial_com is
  type msg_table is array (0 to 9) of string(1 to 16);
  constant MESSAGES : msg_table := ( "                ",
                                     "Press * to start",
                                     "Enter PIN Code  ",
                                     "Right Code!     ",
                                     "Wrong Code!     ",
                                     "System Locked   ",
                                     "Enter new code  ",
                                     "Confirm new code",
                                     "Code changed!   ",
                                     "Codes differ!   " );

  -- tx variables
  signal txd       : std_logic;                         -- value on the RS-232 line (1 = idle)
  signal tx_busy   : std_logic;
  signal tx_start  : std_logic;
  signal tx_data   : std_logic_vector(7 downto 0);
  signal frame     : std_logic_vector(9 downto 0);      -- stop bit & 8 data bits & start bit
  signal bit_timer : integer range 0 to BIT_PERIOD - 1;
  signal bit_i   : integer range 0 to 9;

  -- itx variables
  type itx_state_type is (idle, pick_tx_data, start_tx, wait_tx);
  signal itx_state   : itx_state_type;
  signal char_num    : integer range 0 to 23; -- index of the currently sent character (23 in total)
  signal last_msg    : integer range 0 to 9;
  signal last_digits : std_logic_vector(15 downto 0);
begin
  UART_TXD <= txd;

  -- tx: writing to RS232 pin through txd
  tx : process (clk, nrst)
  begin
    if nrst = '0' then
      txd <= '1'; 
      tx_busy <= '0'; 
      bit_timer <= 0; 
      bit_i <= 0; 
      frame <= (others => '1');

    elsif rising_edge(clk) then
      if tx_busy = '0' then
        if tx_start = '1' then
          frame <= '1' & tx_data & '0'; -- stop & data & start
          tx_busy <= '1';
          bit_timer <= 0;
          bit_i <= 0;
          txd <= '0'; -- '0' start bit
        end if;

      -- end of one bit reached, 
      elsif bit_timer = BIT_PERIOD - 1 then
        bit_timer <= 0;

        -- last bit? not busy anymore, txd = stop & idle bit
        if bit_i = 9 then
          tx_busy <= '0'; 
          txd <= '1';

        -- not last bit? advance to the next one
        else
          bit_i <= bit_i + 1; 
          txd <= frame(bit_i + 1);
        end if;

      else
        -- advancing the timer
        bit_timer <= bit_timer + 1;
      end if;

    end if;
  end process tx;

  -- itx (input tx) generates the input values that tx uses to send to through RS232
  itx : process (clk, nrst)
    variable digit : std_logic_vector(3 downto 0);
  begin
    if nrst = '0' then
      itx_state <= idle; 
      char_num <= 0; 
      tx_start <= '0'; 
      tx_data <= (others => '0');
      last_msg <= 0; 
      last_digits <= x"FFFF";
    elsif rising_edge(clk) then
      tx_start <= '0';
      
      case itx_state is
        -- Idle, waiting for any change
        when idle =>
          if message /= last_msg or digits /= last_digits then
            last_msg <= message; 
            last_digits <= digits;
            char_num <= 0;

            if message /= 0 then 
                itx_state <= pick_tx_data;
            end if;
          end if;

        -- Switching between the characters
        when pick_tx_data =>
          if char_num < 16 then
            tx_data <= std_logic_vector(to_unsigned(character'pos(MESSAGES(last_msg)(char_num + 1)), 8));
            
          elsif char_num = 16 then
            tx_data <= x"20"; -- space

          elsif char_num < 21 then
            case char_num is
              when 17     => digit := last_digits(15 downto 12);
              when 18     => digit := last_digits(11 downto 8);
              when 19     => digit := last_digits(7 downto 4);
              when others => digit := last_digits(3 downto 0);
            end case;

            if digit = x"F" then
              tx_data <= x"20"; -- space
            else
              -- converting binary digit to ascii
              tx_data <= x"3" & digit;
            end if;

          -- 21 & 22: CR LF
          elsif char_num = 21 then
            tx_data <= x"0D";
          elsif char_num = 22 then
            tx_data <= x"0A";
            
          end if;

          if char_num < 23 then -- advancing to the next character
            char_num <= char_num + 1;
            itx_state <= start_tx;
          else
            itx_state <= idle; -- we sent the whole message, coming back to idle
          end if;

        -- Start the transmission & go to wait mode
        when start_tx =>
          tx_start <= '1'; 
          itx_state <= wait_tx;

        -- Waiting until the next character is sent (tx_busy)
        when wait_tx =>
          -- we only send the next character when tx is not busy and its not currently sending tx_start
          if tx_busy = '0' and tx_start = '0' then 
            itx_state <= pick_tx_data; 
          end if;
      end case;
    end if;
  end process itx;

end arc;
