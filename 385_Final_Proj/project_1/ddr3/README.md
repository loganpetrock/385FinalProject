# DDR3 cartridge-ROM foundation

The current hardware still uses `Test_ROM` for `0x0000-0x7FFF`. Do not replace
that verified path until the interactive keyboard checkpoint passes on the
board and the exact DDR3 device/pin configuration has been confirmed.

`gb_cartridge_rom_bridge.sv` defines the controller-independent boundary for a
future cartridge ROM implementation:

- CPU side: one level-held read address, returned byte, ready, and error.
- Controller side: decoupled request valid/ready plus response valid/data/error.
- One request may be outstanding at a time.
- A held CPU cycle generates exactly one external request.
- Returned data remains stable until the CPU leaves that read cycle.
- Cancellation before acceptance, reset, back-to-back addresses, and a late
  response are defined and covered by simulation.

The 24-bit ROM address is intentionally wider than the CPU address. A future
MBC0/MBC1 mapper must translate the Game Boy `0x0000-0x7FFF` window into this
physical cartridge address before the bridge.

Run the foundation regression from `cpu_test`:

```text
run_cartridge_rom_bridge_test.bat
```

## Urbana-board controller choice

Use a generated **MIG 7 Series native User Interface (UI)** controller for the
Game Boy design. Do not use the MicroBlaze/AXI configuration from the general
DDR3 introduction, and do not make the separately supplied custom PHY the main
integration path. The native UI is the course-supported RTL route and already
matches the supplied `rtl_ddr3_top.sv` example.

The two course handouts describe different configurations on purpose:

- MicroBlaze/AXI example: AXI enabled, 4:1 PHY/controller ratio, nominal
  83.33 MHz AXI clock.
- Direct RTL example: AXI disabled, native UI enabled, 2:1 ratio, nominal
  166.7 MHz `ui_clk`. This is the configuration to use here.

## Confirmed MIG settings

These values come from the direct-RTL handout and supplied example:

- FPGA: `xc7s50csga324-2` (the current project already targets this part).
- Memory: 64M x 16 (1 Gibit), x16 data width, 1.35 V DDR3.
- MIG memory part shown by the course setup: `MT41K64M16XX-125`.
- Memory clock period: 3000 ps (nominal 333.33 MHz).
- PHY/controller ratio: 2:1.
- Bank machines: 2.
- UI widths: 27-bit word address, 64-bit read/write data, 8-bit write mask.
- Burst length: BL8, or 8 x 16-bit words = 128 bits. Each request therefore
  returns two 64-bit UI beats, and `app_addr[2:0]` must be zero.
- MIG input clock setting: 9750 ps (102.564 MHz expected). The board oscillator
  supplied on N15 is actually 100 MHz, so the generated clocks run slightly
  below their nominal rates.
- System clock: differential, selected on C1/B1 during MIG fixed-pin planning.
- Reference clock: `No Buffer`; `clk_ref_i` must be 200 MHz. Generate it from
  the existing 100 MHz N15 board clock with `ddr_ref_clk_wiz`. Do not connect
  N15 directly to `clk_ref_i`; the MIG example simulation confirms a 200 MHz
  reference is required for IDELAY calibration.
- `sys_rst`: active high; the existing reset pushbutton is on J2.
- Fixed pinout: validate using the direct-RTL `urbana_ddr3.xdc` when generating
  the MIG. The MIG owns the DDR pin constraints after generation.
- Wait for `init_calib_complete` and for `ui_clk_sync_rst` to deassert before
  allowing any ROM request to reach the controller.

The comment at the top of one supplied XDC names `MT41K256M16XX-15E`, while
the handout, MIG setup screenshot, and stated 64M x 16 capacity identify the
1-Gibit device above. Treat that XDC comment as stale metadata; do not select a
different device from it.

## Top-level clock and constraint rule

Do not import the supplied XDC wholesale into the current project. Its signal
names belong to the example top and would collide with the current N15 clock
and J2 reset constraints. The eventual combined top should:

1. Keep one N15 top-level 100 MHz clock port for the existing design and the
   input of `ddr_ref_clk_wiz`; feed that wizard's 200 MHz output to MIG
   `clk_ref_i`.
2. Add only the new C1/B1 differential MIG system-clock ports and DDR3 pins.
3. Keep one J2 reset port and route its active-high form to MIG `sys_rst`.
4. copy/rename only the DDR3 constraints that the generated MIG does not
   already provide, checking for duplicate package-pin assignments.

## Adapter behavior required for cartridge reads

The supplied `ram_reader.sv` is a teaching example, not a safe drop-in adapter.
In particular, it can leave `app_en` asserted after a command handshake and it
does not tag or serialize address changes while a read is outstanding. Our
adapter must instead:

- accept exactly one bridge request and align its byte address to a 16-byte
  burst;
- assert `app_en` with read command `3'b001` until one `app_rdy` handshake,
  then deassert it immediately;
- collect exactly two `app_rd_data_valid` beats and use
  `app_rd_data_end` to identify completion;
- select the requested byte from the completed 128-bit burst;
- return exactly one response, holding it until the CPU side accepts it;
- safely cross requests and responses between the CPU clock and `ui_clk`;
- discard or report responses cleanly across reset/calibration loss; and
- optionally cache the last 16-byte burst, because sequential CPU instruction
  fetches otherwise waste most of each DDR3 transaction.

Beat and byte ordering must be verified with a known 16-byte hardware pattern
before a ROM image is trusted; it should not be inferred from the SD-card
example's display ordering.

## Verified checkpoint (2026-12-02)

The controller-independent bridge and native-UI subsystem now exist and are
verified in simulation. `tb_gb_ddr3_rom_subsystem.sv` uses asynchronous CPU/UI
clocks, randomized command backpressure and read latency, and checks burst
alignment, all sixteen cached bytes, malformed responses, calibration loss,
and recovery. Run it from `cpu_test` with:

```text
run_ddr3_rom_subsystem_test.bat
```

The regression passes. Standalone synthesis of `gb_ddr3_rom_subsystem` reports
WNS `+2.217 ns`, TNS `0`, 141 LUTs, 434 flip-flops, and only recognized
single-bit synchronizers in the CDC report. Reports are in `ddr3/reports`.

`gb_ddr3_mig_wrapper.sv` joins the subsystem to the generated MIG and the
100-to-200 MHz reference-clock wizard. The checked-in XCI files and generation
scripts make both IP blocks reproducible.

The standalone hardware checkpoint is
`ddr3/hardware_test/gb_ddr3_memory_test_top.sv`. It writes a known 128-bit
pattern to DDR address zero, reads it back, and reports the result on LEDs. The
build completed through route and bitstream generation with zero DRC errors and
post-route WNS `+0.571 ns`:

```text
cpu_test\build_ddr3_memory_test_bitstream.bat
```

Generated bitstream:

```text
ddr3\hardware_test\output\gb_ddr3_memory_test_top.bit
```

Vivado 2022.2 generates an invalid all-zero internal CS map when CS is disabled
(the Urbana DRAM CS# pin is tied low on the PCB). It aliases internal phases and
also marks a nonexistent input lane as used. `apply_urbana_mig_workaround.tcl`
corrects only those two generated parameters before synthesis; global DRC
severity is not weakened. Keep this workaround in both regeneration and build
flows unless a future Vivado version produces a valid no-CS map itself.

## Board test

Program the standalone bitstream, release BTN0 (connected to FPGA package pin
J2), and read LEDs:

- LED0: MIG calibration complete; must turn on.
- LED1: 200 MHz reference clock locked; must turn on.
- LED2: write/read test finished; must turn on after calibration.
- LED3: test passed; must turn on.
- LED4: test or protocol error; must stay off.

Hardware acceptance passed on the Urbana board on 2026-12-02. With BTN0
released, LEDs 0, 1, 2, and 3 turned on and LED4 stayed off. Pressing BTN0
cleared the clock/test indicators; after release, the reference clock relocked,
DDR3 recalibrated, and the write/read test returned to the same passing pattern.
This confirms both the external DRAM interface and a clean reset-cycle rerun.

## ROM-image loading foundation

`gb_mig_rom_loader.sv` now accepts a sequential byte stream, packs it into the
MIG's 16-byte transactions, and masks the unused bytes in the final partial
transaction. `gb_ddr3_rom_image_controller.sv` owns the MIG UI while loading,
then hands it atomically to the cached CPU reader. The CPU-facing DDR-ready
signal stays low until both calibration and the complete ROM image are ready.

The loader input is intentionally source-independent. The same ready/valid
byte stream can later come from an SD-card reader, UART receiver, or a small
BRAM-backed test source without changing the DDR3 controller or CPU reader.
Loading starts at DDR byte address zero and supports one image per reset.

The focused regression streams a 35-byte image through randomized MIG
backpressure, checks three DDR write commands and the final byte mask, and then
reads every byte through the cached CPU path:

```text
cpu_test\run_ddr3_rom_image_controller_test.bat
cpu_test\run_ddr3_rom_image_controller_synth.bat
```

Both checks pass. The simulation loaded a 35-byte image into three DDR bursts,
preserved the thirteen masked bytes in the final burst, and read every image
byte back through the cached CPU path. Out-of-context synthesis reports setup
WNS `+2.116 ns`, TNS `0`, 411 LUTs, and 608 flip-flops. The CDC report contains
38 recognized synchronizers and no critical findings. The synthesis-only
pre-placement hold estimate is `-0.001 ns`; final hold closure must be checked
after placement and routing of the combined top.

## PC-installed ROM and CPU integration (updated 2026-12-05)

The DDR source is generated from a flat ROM binary on the development PC:

- `cpu_test/install_ddr_rom.ps1` accepts a 1-to-32-KiB flat binary and updates
  both `Test_ROM/test_program.coe` and `gb_checkpoint_rom_source.sv`.
- After MIG calibration, `gb_checkpoint_rom_source.sv` streams the installed
  bytes into DDR3 without an SD card or runtime host connection.
- `gb_ddr3_mig_wrapper` selects this source when
  `USE_CHECKPOINT_ROM_SOURCE=1`.
- `Memory_Wrapper`, `CPU_top`, `gb_cpu_wrapper`, and `gb_cpu_ppu_top` select
  the external cartridge handshake when `USE_EXTERNAL_CARTRIDGE=1`. Their
  default remains the proven `Test_ROM` BRAM path.
- `gb_cpu_ppu_ddr3_core.sv` joins the CPU/PPU and MIG wrapper and keeps the
  CPU/PPU in reset until calibration and the full ROM load are complete.

Run the focused checks with:

```text
cpu_test\run_ddr3_checkpoint_rom_test.bat
cpu_test\run_memory_wrapper_external_cartridge_test.bat
cpu_test\run_cpu_ppu_ddr3_core_structure_test.bat
cpu_test\run_cpu_ppu_integration_test.bat
cpu_test\run_mig_wrapper_synth.bat
```

The variable-length regression verifies every installed byte, final-burst
masking, DDR writes, and cached CPU reads. With the 203-byte Target Chase ROM,
it checks 13 DDR write bursts and 13 cached read bursts. The CPU/PPU regression
executes the same ROM through the BRAM fallback and verifies player movement,
target collection/relocation, and final rendered pixels.

## Remaining integration sequence

The original interactive DDR3 checkpoint and the PC-installed Target Chase
build passed board acceptance on 2026-12-05. After reprogramming, the user
confirmed the HDMI display and game image were working on the connected
monitor. The next functional work is Game Boy Color ROM compatibility and only
the hardware required by a selected legal test or homebrew ROM; SD-card loading
is not part of this path.

## Combined USB/HDMI/DDR3 target (2026-12-03)

`gb_usb_ddr3_top` now joins the hardware-proven USB keyboard and HDMI pipeline
to `gb_cpu_ppu_ddr3_core`. It is registered as separate Vivado source,
constraint, synthesis, and implementation sets so `gb_usb_top` remains an
unchanged BRAM-ROM fallback.

Build and program it with:

```text
cpu_test\build_combined_ddr3_bitstream.bat
cpu_test\program_combined_ddr3.bat
```

The complete design synthesizes, places, routes, and generates a bitstream.
After marking the independently clocked CPU and MIG UI domains asynchronous,
post-route setup WNS is `+0.655 ns`, TNS is zero, hold slack is `+0.053 ns`,
and DRC reports zero errors. Resource use is 8,151 LUTs (25.00%), 7,763 registers
(11.91%), 24 BRAM tiles (32%), and 3 DSPs (2.5%). The verified MicroBlaze USB
firmware is embedded in:

```text
project_1.runs\combined_ddr3_impl_1\gb_usb_ddr3_top_with_usb.bit
```

LED meanings for this target are:

- LED0: DDR-backed cartridge image is available to the CPU.
- LED1: checkpoint ROM load completed.
- LED2: ROM load error; must remain off.
- LED3: HDMI clock generator locked.
- LED4: reset button is currently asserted.

The earlier interactive image and the new Target Chase bitstream both passed
board acceptance on 2026-12-05. The Target Chase build was programmed again,
and the user confirmed that its HDMI display and game output were working.

### Game Boy Color demo over UART

Connect the Urbana programming USB cable, USB keyboard, and HDMI monitor.
For audio, use the board's 3.5 mm jack and leave SW0 and SW1 off to hear the
game. From `385_Final_Proj/project_1`, build and program, then send a local ROM:

```powershell
& .\cpu_test\build_combined_ddr3_bitstream.bat
& .\cpu_test\program_combined_ddr3.bat
powershell -ExecutionPolicy Bypass -File .\cpu_test\send_uart_rom.ps1 -RomPath 'C:\ROMs\game.gbc' -Port COM4
```

Use your ROM's path and the COM port assigned to the Urbana. After programming, the
display can stay blank while DDR3 waits for the ROM. LED1 indicates a completed
load and LED2 indicates a load error. To switch games, reset the Urbana with
BTN0, release it, and send the next ROM.

The PC sends the ROM over UART into DDR3. MicroBlaze handles USB input. Use
the arrow keys or WASD for the D-pad, C or Space for A, V or X for B, Enter
for Start, and right Shift for Select.

The combined build supports standard MBC1, MBC3, MBC5, and ROM-only
cartridges. Header flags select monochrome or color mode. The board runs
all four Game Boy audio channels through stereo PWM. Cartridge RAM and
the MBC3 clock state are volatile across power cycles.

For demo acceptance, check Mario World 1-1 for clean scrolling and tiles
after a power-up, responsive controls, and audible music and effects. Start
a new game in Zelda after the intro. In Pokémon Gold, check audio and
confirm that the Pokégear clock advances past a minute boundary.

## Raw SD-card ROM source foundation (2026-12-03)

`gb_sdcard_rom_source.sv` adapts the course-provided XESS `SdCardCtrl` to the
ready/valid byte stream already accepted by `gb_mig_rom_loader`. It waits for
MIG calibration and SD initialization, pulses the loader start exactly once,
reads consecutive 512-byte SDHC sectors beginning at sector zero, honors loader
backpressure, and marks the exact final byte. Controller errors are latched for
the future board top to display.

Run its focused regression with:

```text
cpu_test\run_sdcard_rom_source_test.bat
```

The regression passes for two sectors (1,024 bytes), including rotating loader
backpressure, byte ordering, sector advancement, and the final-byte marker.
An out-of-context synthesis check using the actual supplied `Common.vhd` and
`SDCard.vhd` also completes with zero errors and zero critical warnings. The
adapter plus controller uses 253 LUTs and 200 registers for a 1,024-byte test
configuration.

This is deliberately a raw-sector interface, not a FAT filesystem reader. A
ROM image must occupy complete 512-byte sectors starting at sector zero, and
`ROM_BYTES` must be set to its padded byte count. Preparing removable media is
kept outside the automated scripts so a wrong disk cannot be overwritten.

The supplied course constraint file identifies the Urbana microSD SPI pins:

- `sd_miso`: M16, LVCMOS33
- `sd_cs`: N18, LVCMOS33
- `sd_mosi`: P17, LVCMOS33
- `sd_sclk`: P18, LVCMOS33

The adapter is not yet instantiated by `gb_usb_ddr3_top`; the existing
timing-clean embedded checkpoint source remains the default. The next SD step
is to import the course VHDL dependencies (`Common.vhd` and `SDCard.vhd`) into
their own source set, add an SD-enabled wrapper/top with the four pins above,
and repeat simulation, synthesis, implementation, and board acceptance without
changing the proven fallback target.
