# Module 3 - working notes

Quartus project: `cdel-module-3.qpf`. Only revision: **`module3`** (top-level entity `module3`, file `module3.vhd`, settings `module3.qsf`).
It contains the whole lab: the minimum features and all the improvements. The bitstream to program is `module3.sof`.

## History of the revisions
- Base = module-2 up to revision `keypad_de2_i3`; `part2b.vhd` and `LCD_int.vhd` are the partner's versions.
- Minimum version (Mandatory-2): former revision `keypad_de2`, see commit `60a3eb4` (removed since, everything it did is in `module3`).
- Integrated version: former revision `keypad_de2_i2` (lab mate's top-level + `serial_com`), renamed `module3` on December 16, 2026.
- The module-2 leftovers (revisions `keypad` and `cdel-module-3`) were removed. `part2.vhd` and `keypad.vhd` are still listed in `module3.qsf` but not used by `module3`.

## Minimum features (marked `-- MODULE 3` in the code)
- Secret sequence from the toggle switches: `part2b` port `sw(15 downto 0)`; digit 1 = SW15..12, 2 = SW11..8, 3 = SW7..4, 4 = SW3..0.
- LCD line 2 shows the typed digits: `LCD_int` ports `run2` (request, falling-edge handshake like `run`) and `digits(15 downto 0)` (F = empty -> space). States `addr1/addr2` set the DDRAM address 0x40. The top-level handshake handles `run` and `run2`.
- Top-level switch port is named `DPDT_SW` (not `SW`): it must match the names in `DE2_pin_assignments.csv` / .qsf, otherwise the switches get no pins.

## Improvements
- Cursor (lab mate): KEY(1) = left, KEY(2) = right; the digits are kept in a buffer in `part2b` and checked on `#`.
  `LCD_int` port `cursor` (0..3); after the 4 digits, states `addr3/addr4` put the blinking cursor at 0x40 + cursor.
- Code change (lab mate): `* old_code B new_code # new_code #` (B = ENTER). Messages 6..9 in `part2b` and `LCD_int`.
- Trick mode (lab mate): key A toggles it; line 2 then shows the secret code.
- RS-232 `serial_com.vhd` (us): sends the same message and digits as the LCD (`message => msg`, `digits => lcd_digits`). Each time message or digits change it sends one line: 16 characters of the message, a space, the 4 digits (space = empty), CR, LF.
  - Two processes: `tx` sends one character (10 bits), `itx` builds the 23-character line and gives the characters to `tx`.
  - Format 8N1 (1 start bit, 8 data bits LSB first, 1 stop bit, no parity), clock `sclk` (same clock as `part2b`, no synchroniser needed).
  - Bit rate = sclk / BIT_PERIOD. With sclk = q(10) = 50 MHz / 2^11 = 24.4 kHz and `BIT_PERIOD => 20`: 1221 bit/s (target 1200, error 1.7 %). **If sclk changes, change the generic `BIT_PERIOD` in the top level (= sclk / 1200).**
  - The table `MESSAGES` in `serial_com.vhd` must have the same texts as `LCD_int`: 1 Press * to start, 2 Enter PIN Code, 3 Right Code!, 4 Wrong Code!, 5 System Locked, 6 Enter new code, 7 Confirm new code, 8 Code changed!, 9 Codes differ!.
- `LCD_int.vhd`: the lab mate's version was not on Git, so it was completed by us (port `cursor`, `message` range 0 to 9, texts of messages 6..9, states `addr3/addr4`).

## Tests
- Quartus functional simulation of `serial_com` alone.
- On the board, full design (then revision `keypad_de2_i2`): OK. PC side: Arduino IDE Serial Monitor (any terminal works), 1200 baud, 8N1, USB-RS232 adapter on the DE-9 port.

## Still to do
- Reports: pre-lab (Mandatory-1 questions + Mandatory-2 design), improvements report, final report; zip of the project.
- Work on branches, merge into main when done.
