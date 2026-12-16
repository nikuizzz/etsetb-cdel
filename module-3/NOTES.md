# Module 3 - working notes

Quartus project: `cdel-module-3.qpf`. Current revision: **`keypad_de2`** (top-level entity `keypad_de2`, file `keypad_de2.vhd`).
Other revisions in the .qpf (`keypad`, `cdel-module-3`) are inherited from module 2 and not used.

## Origin of the files
- Base = module-2 up to revision `keypad_de2_i3` (i4, i5, `part2c/d`, `LCD_int_i4/i5`, sim files and the module-2 report material were NOT copied).
- Revisions i1/i2/i3 were merged into a single revision `keypad_de2` (no more `keypad_de2_i1/i2/i3`).
- `keypad_de2.vhd` = lab partner's top-level (formerly `keypad_de2_i2.vhd`), entity renamed to `keypad_de2`.
- `part2b.vhd` and `LCD_int.vhd` are the partner's versions and replace the module-2 ones.
- The module-2 project name `cdel-module-2` was renamed `cdel-module-3` (files and .qpf/.qsf contents).

## Changes already done (marked `-- MODULE 3` in the code)
- Secret sequence is no longer constant: `part2b` has a new port `sw(15 downto 0)`; digit 1 = SW15..12, 2 = SW11..8, 3 = SW7..4, 4 = SW3..0.
- LCD shows the typed digits on line 2: `LCD_int` has new ports `run2` (request, falling-edge handshake like `run`) and `digits(15 downto 0)` (F = empty -> space). New FSM states `addr1/addr2` set the DDRAM address 0x40. The top-level handshake handles `run` and `run2`.
- Top-level switch port is named `DPDT_SW` (not `SW`): it must match the names in `DE2_pin_assignments.csv` / .qsf, otherwise the switches get no pins.

## Integrated design: revision `keypad_de2_i2` (lab mate: trick, cursor, code change; us: serial_com)
- `keypad_de2_i2.vhd` is the working top-level of the lab mate (trick mode, cursor with KEY(1)/KEY(2), change of code) with the `serial_com` instance added. The old separate draft `keypad_de2_i1` (part2c, LCD_int_i1) was removed because the lab mate's `part2b`/`LCD_int` already do the code change.
- `serial_com.vhd` sends to the RS-232 port (UART_TXD pin already in the .qsf) the same message and digits as the LCD (`message => msg`, `digits => lcd_digits`). Each time message or digits change it sends one line: 16 characters of the message, a space, the 4 digits (space = empty), CR, LF.
- RS-232 format: 1 start bit, 8 data bits LSB first, 1 stop bit, no parity. It runs on `sclk` (no synchroniser needed): bit rate = sclk / BIT_PERIOD. With sclk = q(10) = 24.4 kHz and `BIT_PERIOD => 20`: 1221 bit/s (target 1200, error 1.7 %). **If sclk changes, change the generic `BIT_PERIOD` in the top level (= sclk / 1200).**
- The message texts in `serial_com` (index 1..9) must be the same as in `LCD_int`: 1 Press * to start, 2 Enter PIN Code, 3 Right Code!, 4 Wrong Code!, 5 System Locked, 6 Enter new code, 7 Confirm new code, 8 Code changed!, 9 Codes differ!. Messages 6..9 were chosen by us in a draft: if `LCD_int` of the lab mate uses other texts or numbers, update the table `MESSAGES` in `serial_com.vhd`.
- Tested: Quartus functional simulation of `serial_com` alone, and on the board with the full `keypad_de2_i2` revision (Arduino IDE Serial Monitor, 1200 baud, 8N1, USB-RS232 adapter): OK.
- `LCD_int.vhd` (the lab mate's version was not on Git) was completed by us: port `cursor` (0..3), `message` range 0 to 9, texts of messages 6..9 (same as `MESSAGES` in `serial_com`), new states `cur1/cur2` that put the blinking cursor on line 2 at 0x40 + cursor after the 4 digits are written.

## Pending (split decided with the lab partner)
- Code change + cursor: `part2b`, `LCD_int`, top-level (lab mate).
- RS-232: `serial_com.vhd` (the owner of this repo; first version done, see improvement 2). Interface:
  `clk, nrst : in; message : in integer range 0 to 9; digits : in std_logic_vector(15 downto 0); UART_TXD : out`.
  `message` range is now 0 to 9 (see improvement 1).
- Work on branches, merge into main when done.
