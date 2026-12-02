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

## Improvement 1: change of code from the keypad (revision `keypad_de2_i1`)
Files: `keypad_de2_i1.vhd` (top), `part2c.vhd` (copy of part2b + code change), `LCD_int_i1.vhd` (copy of LCD_int + 4 messages). Base revision `keypad_de2` is untouched.
- Sequence: `*` old_code `A` (= ENTER) new_code `#` new_code `#`. Typed digits are shown on LCD line 2 as usual; the line is cleared at each phase change.
- If the old code is wrong, `A` behaves like `#` with a wrong code (error counter, LEDs, "Wrong Code!", lock after 3).
- `part2c`: new FSM states `cfgnew, cfgcnf, cfgok, cfgko`; new output `clr` (clear digits: `*` or phase change; the top-level uses it instead of testing key `*` itself); secret code now lives in a register `code_reg`: loaded from SW15..0 (synchronised) whenever a switch moves, overwritten by a successful change (last one wins).
- **LCD messages grow to 0..9** (`msg` / `message` ports are now `integer range 0 to 9`): 6 "Enter new code", 7 "Confirm new code", 8 "Code changed!", 9 "Codes differ!". `serial_com` must accept `message` 0 to 9 and send these texts too.
- Analysis & synthesis OK in Quartus 9.1 (no latches). Not simulated and not tested on the board yet.

## Pending (split decided with the lab partner)
- Code change + cursor: `part2b`, `LCD_int`, top-level (lab mate; code change first draft in `keypad_de2_i1`).
- RS-232: `serial_com.vhd` + separate file (the owner of this repo). Proposed interface:
  `clk, nrst : in; message : in integer range 0 to 5; digits : in std_logic_vector(15 downto 0); UART_TXD : out`.
  `message` range is now 0 to 9 (see improvement 1).
- Work on branches, merge into main when done.
