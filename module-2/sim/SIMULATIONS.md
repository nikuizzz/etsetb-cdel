# Module 2, 3.5 improvements: simulations

All files are in `module-2/sim/`, a separate Quartus project (`sim.qpf`) with one revision per improvement. The board revisions (`keypad_de2_i*`) are not changed.

## Method (to explain in the report)

- At the board level, the keypad is checked every 1024 cycles of `sclk = q[10]`. That is 41.9 ms, about 2 million cycles of the 50 MHz clock for each key press. A .vwf also cannot make `COL` react to `ROW`. Simulating the DE2 top level is therefore impractical.
- Each improvement is simulated in the module that contains its logic. The `key`/`keycode` inputs are driven directly, as part1 delivers them: `key` = 1 for one clock cycle, with `keycode` stable. part1 and the keypad scanning are already covered by the 3.1 / 3.3 simulations.
- Functional simulation, 1 MHz clock (1 us per cycle). Inputs change on the falling edges. One key press every 6 us. `nrst` = 0 for the first 2 us.
- Key codes: digits 0-9, A = 10, B = 11, C = 12, D = 13, `*` = 14 (E), `#` = 15 (F).
- i2, i4 and i5 simulate the real VHDL files (`part2b`, `part2c`, `part2d`) unchanged. i1 and i3 have their logic in the top-level file, so they use small simulation-only wrappers (`sim_i1.vhd`, `sim_i3.vhd`). Each wrapper copies the logic of the top-level file and leaves out the keypad, clocks and LCD.
- The stimuli come from `gen_vwf.py`. `dump_vwf.py <file.vwf> sig1,sig2,...` prints the simulated values as a table.

How to reproduce (Quartus 9.1): open `sim/sim.qpf`, choose the revision (e.g. `sim_i5`), then Processing > Generate Functional Simulation Netlist, then Start Simulation. The .vwf files already contain the results (they were overwritten by the simulator), so opening them is enough for the screenshots.

## Improvement 1: blink (`sim_i1`, `sim_i1.vhd` + `part2.vhd`)

Wrapper: `part2` + the blink counter + the red LED mux of `keypad_de2_i1`. The only change: the counter limit is 9 instead of 24,999,999, so `blink` toggles every 10 cycles (10 us) instead of every 0.5 s.

Stimulus: three wrong codes `* 1 2 4 9 #`.

What to see:
- 32 us: bad1 = 1. 68 us: bad2 = 1. 104 us: bad3 = 1 (locked).
- Before 104 us, `blink` is already toggling, but the LEDs follow bad1/bad2/bad3 (led_r_left = bad1, led_r_mid = bad2, led_r_right = 0).
- From 104 us on, all three LED groups are equal to `blink` (period 20 us here, 1 s on the board).

## Improvement 2: LCD message (`sim_i2`, `part2b.vhd`)

Stimulus: right code `*1248#`, wrong code `*1249#`, then two more wrong codes.

| Time | Event | msg |
|---|---|---|
| 0 | waiting after reset | 1 "Press * to start" |
| 2 us | `*` | 2 "Enter PIN Code" |
| 32 us | `#` after 1 2 4 8 | 3 "Right Code!" (good = 1 at 33 us), kept in waiting |
| 44 us | `*` | 2 (good back to 0) |
| 74 us | `#` after 1 2 4 9 | 4 "Wrong Code!", bad1 = 1 |
| 116 us | 2nd wrong code | 4, bad2 = 1 |
| 152 us | 3rd wrong code | 5 "System Locked", bad3 = 1 |

`shift` = 1 for one cycle on each digit typed after `*`. The run/busy handshake with `LCD_int` is not simulated: it needs the LCD controller's answer and was checked on the board.

## Improvement 3: trick mode (`sim_i3`, `sim_i3.vhd` + `part2b.vhd`)

Wrapper: trick flip-flop, `key_eff` mask, digit register `num` and display mux of `keypad_de2_i3`.

Stimulus: `* 1 2`, `A`, `* 1 2 4 8 #`, `B`, `3 4`, `* 1 2 4 8 #`.

- 2-14 us: digits shift into the display: FFF1, then FF12 (F = blank).
- 20 us `A`: trick = 1, display = 1248, `key_eff` stays 0.
- 26-56 us: `* 1 2 4 8 #` is ignored (key_eff = 0, shift = 0, good stays 0, msg stays 2).
- 62 us `B`: trick = 0, the display shows the stored digits again (FF12). Any of A-D toggles.
- 68-74 us: normal operation continues (F123, 1234).
- 80-110 us: `* 1 2 4 8 #` gives good = 1 and msg = 3.

## Improvement 4: trick logic in part2c + message 6 (`sim_i4`, `part2c.vhd`)

Stimulus: `* 1`, `A`, `2 * 9 #`, `B`, `C`, `* 1 2 4 8 #`, `D`, `* 1 2 4 8 #`.

- 14 us `A`: trick = 1, msg = 6 "Trick mode on". 20-38 us: keys ignored (shift = 0, no error).
- 44 us `B`: trick = 0, msg back to 2. 50 us `C`: trick = 1 again.
- 56-86 us: the right code is ignored while tricking (good stays 0).
- 92 us `D`: trick = 0. 98-128 us: the right code is accepted, msg = 3, good = 1 at 129 us.

## Improvement 5: code configuration (`sim_i5`, `part2d.vhd`)

| Time | Event | Result |
|---|---|---|
| 2-32 us | `* 1 2 4 8 #` | good = 1, msg 3 |
| 38 us | `C` (good = 1) | config mode, msg 8 "Configuration on"; `clrnum` pulse (half a cycle, see the waveform) |
| 44-62 us | `5 6 7 9` | digits stored (shift = 1 on each) |
| 68 us | `#` | msg 7 "Config. applied", `correct_code` = 1248 -> **5679** at 69 us |
| 74-104 us | `* 5 6 7 9 #` | new code accepted: msg 3, good = 1 |
| 114-144 us | `* 1 2 4 8 #` | old code refused: msg 4, bad1 = 1 |
| 154-184 us | `* 5 6 7 9 #` | right code: bad1 back to 0 (error counter reset), good = 1 |
| 190 us | `C` | config mode again (msg 8, clrnum pulse) |
| 196-214 us | `1 2 3 #` (3 digits) | msg 6 "Must be 4 digits" |
| 220 us | `*` | configuration restarts (msg 8) |
| 226-250 us | `1 2 3 4` then `*` | cancelled: msg 2, `correct_code` stays 5679 |
| 256-268 us | `B`, `C`, `D` | no effect (trick only on A, C only works after a right code) |
| 274 us | `A` | trick = 1, msg 9 "Trick mode on"; `* 5 6 7 9 #` ignored |
| 316 us | `A` | trick = 0, msg 2 |

The new code is held in registers, so KEY0 (nrst) brings `correct_code` back to 1248. The simulation shows this at 0 us.
