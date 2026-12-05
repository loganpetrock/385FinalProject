# Next CPU/PPU/keyboard and DDR3 checkpoint

## Partner A: interactive test ROM

Partner A owns the program that proves the CPU, PPU, memory map, and JOYP input
work together. The ROM should:

1. start directly at address `0x0000` without depending on the Nintendo boot
   ROM;
2. initialize visible tile data and a 20-by-18 background map;
3. repeatedly poll JOYP at `0xFF00`, selecting directions with `0x20` and
   buttons with `0x10`;
4. make every input visibly distinguishable on the HDMI picture:
   W/up arrow = Up, A/left arrow = Left, S/down arrow = Down,
   D/right arrow = Right, C = A, V = B, Enter = Start, and
   either Shift key = Select;
5. stay in a main loop rather than using `HALT` when interrupts are not
   configured; and
6. use only instructions already supported by the current SM83/T80 path.

Deliver the assembly source, raw ROM binary, COE for the current `Test_ROM`,
the exact image byte count, and a short expected-screen/input checklist.

## Partner B: integration and board acceptance

Partner B first proves the ROM through the already working BRAM path:

1. install the COE and regenerate/check the `Test_ROM` output products;
2. run the CPU/PPU and CPU/PPU/HDMI regressions with the new expectations;
3. connect `gb_keyboard_mapper` to the final board top instead of the current
   `8'hFF` no-buttons constant;
4. synthesize/implement the HDMI top and confirm timing still passes; and
5. on hardware, check the complete key map and the expected visual response.

Once that passes, Partner B supplies the same raw ROM bytes to the DDR loader
and repeats the test. Matching BRAM and DDR behavior is the acceptance test for
the cartridge-memory switchover.

## DDR3 work that can proceed independently

The MIG configuration, cached read path, sequential byte loader, UI ownership
handoff, standalone hardware memory test, and focused regressions are present.
The standalone DDR3 board test passed on 2026-12-02, including a BTN0 reset
cycle: LEDs 0-3 returned on and LED4 remained off. The remaining order is:

1. use the checkpoint ROM as the first concrete loader byte source;
2. add the raw SD-card source for larger images; and
3. add a selectable DDR cartridge port to `CPU_top` while retaining
   `Test_ROM` as the regression fallback, then build the combined DDR/HDMI top.

The ROM-image-controller simulation and synthesis checks now pass. Synthesis
reports setup WNS `+2.116 ns` with no critical CDC findings.

## Current DDR3 status (2026-12-03)

The embedded 160-byte checkpoint ROM is now integrated into the complete
USB/HDMI/DDR3 target. The combined bitstream builds with post-route WNS
`+0.676 ns`, zero TNS, positive hold slack, and zero DRC errors. Board
acceptance passed on 2026-12-05: the expected LED states and HDMI image matched,
all eight keyboard mappings worked, and BTN0 reload/recalibration succeeded.

The next larger-ROM layer is also started. `gb_sdcard_rom_source.sv` converts
the course `SdCardCtrl` four-phase byte interface into the DDR loader stream,
and its two-sector backpressure regression passes. It remains intentionally
separate from the proven top until the supplied `Common.vhd`/`SDCard.vhd` files
and the four Urbana SD pins are added to a dedicated SD-enabled build target.
