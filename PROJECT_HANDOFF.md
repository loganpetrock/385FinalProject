# ECE 385 Final Project: migration and continuation handoff

Last updated: 2026-11-20 (America/Chicago)

This file is the durable handoff for continuing the project on a different
computer and in a new Codex chat. It deliberately separates what has actually
been implemented and verified from what is still only a planned final-system
connection.

## 1. Executive summary

The repository currently contains three substantial checkpoint subsystems:

1. A T80/GBse-based Game Boy/SM83-compatible CPU path with a SystemVerilog
   wrapper, memory map, BRAM-backed test ROM/RAM, cartridge-read wait control,
   and a self-checking end-to-end CPU simulation.
2. A 1280x720 HDMI path that generates a test pattern using a 74.25 MHz pixel
   clock, 5x serializer clock, video timing, and a packaged HDMI transmitter.
3. A MicroBlaze/MAX3421E USB-host keyboard path imported from the completed Lab
   6 work, including its block design, Vitis C sources, constraints, hex-display
   output, and a known-good versioned MicroBlaze ELF.

There is also a **combined HDMI + USB checkpoint target** called
`gb_usb_top`. It produces one bitstream in which the HDMI test pattern and the
live USB keyboard firmware run at the same time. This is an integration/demo
checkpoint, not the finished Game Boy.

The largest remaining task is the real final-system integration: connect the
CPU/memory path to a Game Boy PPU or equivalent pixel producer, connect that
producer through the framebuffer/scaler to HDMI, map USB HID keyboard reports
to Game Boy joypad inputs, load an actual ROM through the intended cartridge
storage path, and verify the full design on hardware.

## 2. Canonical repository state

- Remote: `https://github.com/loganpetrock/385FinalProject.git`
- Main branch: `main`
- FPGA part: `xc7s50csga324-2`
- Project file: `385_Final_Proj/project_1/project_1.xpr`
- Tool version used for all recent reproducibility work: **Vivado 2022.2**
- Windows tool path on the old PC: `C:\Xilinx\Vivado\2022.2\bin`

At the time this handoff was prepared, `main` and `origin/main` initially both
pointed to `12fe29e` (`Make checkpoint builds and CPU verification
reproducible`). A final handoff commit is intended to contain this document and
the last portability/test-runner changes, and then be pushed to `origin/main`.
On the new PC, use `git log -1 --oneline` and `git status --short --branch` to
confirm that the final handoff commit was fetched and the checkout is clean.

The repository intentionally does **not** version Vivado generated directories
or bitstreams. The following are ignored and should be regenerated locally:

- `.Xil/`
- `*.cache/`, `*.gen/`, `*.runs/`, `*.sim/`, `*.hw/`, `*.ip_user_files/`
- `*.bit`, `*.dcp`, `*.wdb`, logs, journals, and backup files

One important exception is
`385_Final_Proj/project_1/usb_input/firmware/mb_usb.elf`. That known-good ELF is
intentionally tracked so a fresh clone can build a complete HDMI+USB bitstream
without first reconstructing the Vitis workspace.

The full `C:\dev\385FinalProject` ZIP in Google Drive is a useful secondary
backup. It includes generated Vivado state, reports, bitstreams, and simulation
artifacts that Git intentionally omits. Treat GitHub as the canonical source
and the ZIP as recovery/reference material, not as a directory to overwrite a
fresh clone blindly.

## 3. Repository layout

### `385_Final_CPU/T80/`

This is the VHDL T80 CPU implementation and Game Boy-oriented `GBse` wrapper.
The actively used compile order is:

1. `T80_Pack.vhd`
2. `T80_ALU.vhd`
3. `T80_MCode.vhd`
4. `T80_Reg.vhd`
5. `T80.vhd`
6. `GBse.vhd`

Other T80 variants are present but are not part of the current CPU regression.

### `385_Final_Proj/ip_repo/hdmi_tx_1.0/`

This is the packaged HDMI transmitter IP used by `hdmi_tx_0`. It contains the
TMDS encoder and 10:1 serializer sources. It is tracked so the video project is
not dependent on an external copy of the Lab 6 IP repository.

### `385_Final_Proj/project_1/project_1.srcs/sources_1/`

This is the principal Game Boy/HDMI source set. Important sources are:

- `new/sm83_wrapper.sv`: translates the active-low VHDL `GBse` bus signals to
  active-high SystemVerilog bus strobes.
- `new/CPU_top.sv`: current CPU checkpoint top, joining the CPU wrapper,
  `Memory_Wrapper`, and `Latency_Controller`.
- `new/Memory_Wrapper.sv`: address decoding and BRAM interfaces.
- `new/Latency_Controller.sv`: combinational active-low WAIT generation for
  cartridge-ROM reads while external/read data is not ready.
- `new/gb_framebuffer.sv`: dual-clock 160x144 RGB555 framebuffer primitive.
- `new/video_timing_720p.sv`: 1280x720 timing generator.
- `new/test_pattern.sv`: eight-color test pattern.
- `new/video_top.sv`: timing plus test-pattern composition.
- `new/gb_hdmi_top.sv`: clock wizard, video source, and HDMI transmitter top.
- `ip/OAM`, `ip/VRAM`, `ip/WRAM`: memory-generator IP definitions.
- `ip/Test_ROM`: CPU checkpoint ROM IP and `test_program.coe`.
- `ip/clk_wiz_0` and `ip/hdmi_tx_0`: video clock and HDMI IP instances.

### Simulation sources

The self-checking testbenches are under
`385_Final_Proj/project_1/project_1.srcs/sim_1/new/`:

- `tb_sm83_wrapper.sv`
- `task3_tb.sv` for the memory map
- `Latency_Controller_tb.sv`
- `CPU_top_tb.sv` for the end-to-end CPU checkpoint
- `tb_gb_framebuffer.sv`
- `tb_test_pattern.sv`
- `tb_video_timing_720p.sv`
- `tb_video_top.sv`

### USB source set and software

`project_1.srcs/usb_sources/` contains:

- `new/usb_input_top.sv`
- `new/hex_driver.sv`
- the tracked `mb_block.bd` MicroBlaze block design
- the tracked `.xci` definitions for MicroBlaze, local BRAM, AXI GPIO, AXI SPI,
  AXI UART Lite, AXI timer, interrupt controller, clocks/resets, and interconnect

`project_1/usb_input/software/` contains the Vitis application sources,
including the MAX3421E and lightweight USB/HID stack. `lw_usb_main.c` initializes
the USB host, polls a keyboard, emits status/keycodes over UART, and writes the
keyboard report to GPIOs used by the eight hexadecimal displays.

### Combined source set

- `project_1.srcs/combined_sources/new/gb_usb_top.sv` instantiates
  `gb_hdmi_top` and `usb_input_top` side by side.
- `project_1.srcs/combined_constrs/new/gb_usb_top.xdc` combines the clock,
  reset, HDMI, UART, MAX3421E SPI/interrupt/reset, and hex-display pins.

Again, `gb_usb_top` currently displays the HDMI color bars. It does not
instantiate `CPU_top`, a PPU, or a Game Boy framebuffer output path.

## 4. Vivado target/run organization

The project deliberately keeps multiple targets in one `.xpr`:

| Purpose | Source set | Constraint set | Synthesis | Implementation | Top |
| --- | --- | --- | --- | --- | --- |
| HDMI checkpoint | `sources_1` | `constrs_1` | `synth_1` | `impl_1` | `gb_hdmi_top` in the canonical project |
| USB checkpoint | `usb_sources` | `usb_constrs` | `usb_synth_1` | `usb_impl_1` | `usb_input_top` |
| HDMI + USB checkpoint | `combined_sources` | `combined_constrs` | `combined_synth_1` | `combined_impl_1` | `gb_usb_top` |
| CPU synthesis verification | relevant CPU sources | verification constraints/run | `cpu_verify_synth` | none required | `CPU_top` |

Do not assume whichever top Vivado last displayed in the GUI is the intended
final top. Vivado rewrites `.xpr` metadata when runs or simulation are opened.
The final product will need a new/updated top that intentionally combines the
Game Boy data path, controls, and HDMI output.

## 5. Completed work and verification evidence

### 5.1 CPU wrapper and CPU checkpoint

The VHDL `GBse` core is wrapped by `sm83_wrapper.sv`. The wrapper:

- supplies inactive NMI and bus-request inputs;
- passes clock enable, WAIT, reset, and interrupt inputs;
- exposes a clean 16-bit address and 8-bit data bus;
- converts `MREQ_n`, `IORQ_n`, `RD_n`, `WR_n`, `M1_n`, and `HALT_n` into
  active-high SystemVerilog outputs;
- exposes the Game Boy STOP state.

`CPU_top.sv` ties this wrapper to the memory and wait-state logic. At the
checkpoint level, clock enable is always asserted and interrupts are disabled.

The end-to-end test uses `cpu_test/cpu_bram_models.sv` in place of generated
BRAM simulation products. This is important for reproducibility: the regression
does not rely on a machine-specific `project_1.gen` directory.

Run from PowerShell:

```powershell
& .\385_Final_Proj\project_1\cpu_test\run_cpu_test.bat
```

The last successfully executed snapshot on the old PC with Vivado 2022.2
reported:

```text
PASS: ROM bytes, ROM stall/resume, WRAM write/readback, and loop observed (88 cycles)
```

This result was observed on 2026-11-20. The runner compiles the VHDL files, the
BRAM models, CPU/memory/wait RTL, and `CPU_top_tb.sv`, then elaborates and runs
XSim. The runner recreates its dedicated generated work directory before
compiling, which prevents stale XSim objects from contaminating a repeat run.

During final handoff validation later that day, a clean elaboration exposed an
**old-PC host-tool failure**: both `C:\MinGW\bin\gcc.exe` and Vivado 2022.2's
bundled MinGW GCC aborted with Windows `Illegal System DLL Relocation`, after
which `xelab` reported `XSIM 43-3409` while compiling generated `xsim_1.c`.
VHDL/SystemVerilog analysis and static elaboration completed before the host C
compiler failed. This is an old-PC Windows/GCC runtime problem rather than an
RTL assertion failure, but it means the final clean runner invocation on that
machine could not reproduce the earlier PASS. Run this regression first on the
new PC and retain its clean log as the new baseline.

What this proves:

- the CPU reads the expected test-ROM instruction bytes;
- the cartridge-ROM WAIT path stalls and resumes the CPU;
- the test program writes a value to WRAM and reads it back;
- execution reaches the intended loop.

What it does **not** prove:

- complete SM83/Game Boy CPU instruction compatibility;
- booting a commercial ROM;
- interrupts, timers, DMA, MBC behavior, or all memory-mapped I/O;
- a real DDR3 cartridge-ROM interface;
- hardware operation of this CPU subsystem on the FPGA board.

### 5.2 Memory map checkpoint

`Memory_Wrapper.sv` currently decodes:

- `0x0000-0x7FFF`: cartridge/test ROM window (`Test_ROM` in the checkpoint)
- `0x8000-0x9FFF`: VRAM
- `0xC000-0xDFFF`: WRAM
- `0xFE00-0xFE9F`: OAM
- `0xFF00-0xFF7F`: I/O-register array
- `0xFF80-0xFFFE`: high RAM
- `0xFFFF`: interrupt-enable register

The testbench was strengthened to check region boundaries, holes/unmapped
addresses, read/write behavior, and DDR-ready latency behavior.

Important incompleteness:

- `0xA000-0xBFFF` external cartridge RAM is not implemented.
- echo RAM, unusable areas, and many real Game Boy register semantics are not
  implemented.
- the ROM window is still backed by a small test BRAM, not a ROM-loader/DDR3
  subsystem.
- the first BRAM ports contain explicit `tbd` placeholders and are not yet
  connected to a PPU or other system master.
- the I/O and HRAM arrays do not implement a full reset initialization model.

### 5.3 Latency controller

The wait controller asserts active-low WAIT only for qualified memory reads in
`0x0000-0x7FFF` when `ddr_ready_i` is low. It is combinational so WAIT is valid
before the edge on which T80 samples it. Writes and unrelated bus activity are
not stalled.

The current `Memory_Wrapper` creates a two-register simulated-ready response;
that is a checkpoint stand-in, not an actual DDR3 controller handshake. The
contract documented in `Latency_Controller.sv` is that the future external
bridge must generate requests, handle any clock-domain crossing, associate
ready with the current request, and keep returned data stable when ready is
asserted.

### 5.4 Framebuffer and HDMI

`gb_framebuffer.sv` implements a 160x144, 15-bit RGB555, dual-clock framebuffer
with one write port and one registered video read port. A testbench exists for
it. It is not yet instantiated in `gb_hdmi_top`; the active HDMI path uses the
test-pattern generator.

The HDMI checkpoint includes:

- standard 1280x720 timing;
- a 74.25 MHz pixel clock and 371.25 MHz 5x serializer clock generated from the
  board's 100 MHz clock;
- an eight-color pattern;
- the packaged TMDS transmitter and physical HDMI constraints.

The timing/test-pattern path and HDMI synthesis/implementation were verified in
the checkpoint commits. Preserve the clock wizard and HDMI IP definitions;
both are tracked and should regenerate their products on a new machine.

### 5.5 USB keyboard subsystem

The Lab 6 MicroBlaze/MAX3421E design was imported as an isolated source set so
it would not replace the Game Boy/HDMI target. The recorded physical-board test
reached all of the following:

- MAX3421E revision register reported `0x19`;
- the Logitech keyboard enumerated;
- the USB state reached `USB_STATE_RUNNING`;
- current HID report/keycodes were available to UART and the hex displays.

The versioned firmware is:

`385_Final_Proj/project_1/usb_input/firmware/mb_usb.elf`

Recorded SHA-256:

```text
2AC4EC041E01CA6464EE72A8D21D0AFCFDDC4B8218193FC61AD782721B85BFAC
```

Verify it on the new PC with:

```powershell
Get-FileHash .\385_Final_Proj\project_1\usb_input\firmware\mb_usb.elf -Algorithm SHA256
```

The C sources are tracked, but the original Vitis workspace and generated BSP
are not required for the default combined build because the ELF is tracked.
If the firmware must be changed, recreate/import a Vitis platform from the
Vivado hardware export and rebuild the application from `usb_input/software/`.

### 5.6 Combined HDMI + live USB bitstream

The combined design was successfully synthesized, placed, routed, and written
for `xc7s50csga324-2`. The last retained implementation report showed:

- routing completed successfully;
- all user-specified timing constraints met;
- routed estimated WNS approximately `+2.659 ns` and TNS `0.000 ns`;
- 2,856 slice LUTs used (8.76%);
- 3,016 slice registers used (4.63%);
- base bitstream and memory-map metadata generated;
- the known-good MicroBlaze ELF embedded with `updatemem`.

As part of the final handoff on 2026-11-20, this was repeated from a staged
**source-only copy** containing tracked repository files plus the pending build
script fix—no `.gen`, `.runs`, cache, or old bitstream. Vivado regenerated the
MicroBlaze block design and all out-of-context IP, completed the combined run in
about four minutes with zero failed routes and the same `+2.659 ns` WNS, wrote
the base bitstream, and successfully created `gb_usb_top_with_usb.bit` with the
tracked ELF. This directly verifies that the Git source set is sufficient for
the combined checkpoint build on Vivado 2022.2.

The correct image to program is:

```text
385_Final_Proj/project_1/project_1.runs/combined_impl_1/gb_usb_top_with_usb.bit
```

Do **not** use `gb_usb_top.bit` for the demo. The base bitstream has only the
unprogrammed/bootloop BRAM content. `gb_usb_top_with_usb.bit` is the image after
the USB application has been inserted.

The old-PC reports contained non-fatal warnings worth remembering:

- the combined run reported a block-design memory-map/BMM duplication critical
  warning, but completed with zero errors and generated the bitstream;
- configuration properties `CFGBVS` and `CONFIG_VOLTAGE` were not explicitly
  set;
- a standalone USB run reported that clock `clk_100` overrides clock `Clk`;
- the power report warned that asserted high-fanout resets can make estimated
  power inaccurate.

These warnings did not block the checkpoint, but should be cleaned up before
calling the final implementation sign-off complete.

## 6. Rebuilding on the new Windows PC

### 6.1 Minimum setup

1. Install Git.
2. Install Xilinx Vivado **2022.2**, including support for the Spartan-7
   `xc7s50` device.
3. Install the FPGA board cable drivers.
4. Clone the repository to any reasonable local path. The committed paths are
   intended to be project-relative; do not recreate `C:\dev\...` merely to make
   them work.
5. Open a normal PowerShell terminal in the clone.

Vitis 2022.2 is only needed immediately if changing/rebuilding the MicroBlaze
application. Vivado alone plus the tracked ELF is sufficient for the default
combined bitstream.

### 6.2 First checkout checks

```powershell
git switch main
git pull --ff-only origin main
git status --short --branch
git log -5 --oneline --decorate
```

Expected: clean `main`, tracking `origin/main`, with the handoff commit above
`12fe29e`.

Confirm the important tracked assets exist:

```powershell
Test-Path .\385_Final_Proj\project_1\project_1.xpr
Test-Path .\385_Final_Proj\project_1\project_1.srcs\usb_sources\bd\mb_block\mb_block.bd
Test-Path .\385_Final_Proj\project_1\usb_input\firmware\mb_usb.elf
Test-Path .\385_Final_CPU\T80\GBse.vhd
```

All four should print `True`.

### 6.3 Run the CPU regression first

If Vivado is installed somewhere other than `C:\Xilinx\Vivado\2022.2`, update
the `VIVADO_BIN` line in `cpu_test/run_cpu_test.bat`, or invoke the underlying
tools from an initialized Vivado shell.

```powershell
& .\385_Final_Proj\project_1\cpu_test\run_cpu_test.bat
```

Require the exact PASS message before making integration changes. This gives a
fast baseline that the VHDL/SystemVerilog mixed-language toolchain and CPU path
survived the move.

### 6.4 Build the combined checkpoint from a fresh clone

Run from the repository root:

```powershell
& C:\Xilinx\Vivado\2022.2\bin\vivado.bat `
  -mode batch `
  -source .\385_Final_Proj\project_1\usb_input\build_combined.tcl
```

The build script:

1. opens `project_1.xpr`;
2. enables memory-map generation;
3. disables automatic incremental checkpoints;
4. generates the MicroBlaze block-design products omitted from Git;
5. resets and builds `combined_impl_1` through `write_bitstream`;
6. checks that the run status is exactly `write_bitstream Complete!`;
7. runs the Vivado `updatemem` utility;
8. produces `gb_usb_top_with_usb.bit`.

To test a newly built firmware ELF instead of the tracked one:

```powershell
& C:\Xilinx\Vivado\2022.2\bin\vivado.bat `
  -mode batch `
  -source .\385_Final_Proj\project_1\usb_input\build_combined.tcl `
  -tclargs C:\absolute\path\to\replacement.elf
```

### 6.5 Programming/checkpoint smoke test

Program `gb_usb_top_with_usb.bit`. Expected checkpoint behavior:

- monitor locks to a 720p HDMI signal and shows the color-bar test pattern;
- MAX3421E/USB host initializes;
- a supported USB keyboard enumerates;
- pressing keys changes the HID keycodes displayed on the eight hex digits;
- UART output can be used for USB enumeration/debug status.

If HDMI works but keys do not, first make sure the firmware-inserted bitstream
was programmed. Then check MAX3421E power/cabling, UART output, revision `0x19`,
and whether the state reaches `USB_STATE_RUNNING`.

## 7. What was local-only on the old PC

The generated directories in the ZIP may be useful for reports or forensic
comparison, but they should not be copied over a clean project unless a
specific problem requires it. They include:

- successful combined bitstreams and routed reports under
  `project_1.runs/combined_impl_1/`;
- standalone USB and HDMI implementation products;
- generated block-design output under `project_1.gen/`;
- XSim compiled libraries and wave/debug products;
- local Vivado journals/logs;
- a temporary `tmp/cpu-demo-check` simulation compilation.

The temporary `tmp/` tree contains compiled simulator objects only—no unique
RTL, firmware source, constraint, or IP definition. It should not be committed.

The `.xpr` file was locally rewritten by Vivado while verifying CPU synthesis.
That rewrite mainly added generated run-directory metadata, reordered block
design entries, incremented a simulator-launch counter, and temporarily changed
the default `sources_1` top to `CPU_top`. Those are not new design sources and
should not replace the canonical multi-target project configuration merely
because Vivado serialized them during a local run.

## 8. Recommended next steps, in order

### Phase 0: establish the new machine baseline

1. Fetch the final `main`.
2. Verify the ELF hash.
3. Run the CPU regression and require the known PASS result.
4. Run the fresh combined build.
5. Program the board and repeat the HDMI+keyboard smoke test.
6. Save the new run's timing/utilization summary and note any differences from
   Vivado 2022.2 on the old PC.

Do not begin major RTL integration until these checks pass; otherwise a tool or
project-regeneration problem can be confused with a new logic bug.

### Phase 1: define the real final top-level architecture

Create a deliberate final top instead of continuing to overload checkpoint
tops. A sensible hierarchy is:

```text
final_top
|-- clock/reset generation
|-- CPU/SM83 core
|-- memory/interconnect and cartridge ROM bridge
|-- timers/interrupts/joypad I/O
|-- PPU or selected Game Boy video core
|-- 160x144 RGB555 framebuffer
|-- scaler/compositor into 1280x720 timing
|-- HDMI transmitter
`-- USB keyboard subsystem and HID-to-joypad mapper
```

Keep `gb_hdmi_top`, `usb_input_top`, and `gb_usb_top` intact as known-good
checkpoints while the final top is brought up. Add a new source set/run if that
reduces risk.

### Phase 2: decide and implement the PPU strategy

There is currently no PPU in this repository. This is the largest functional
gap. Decide whether to:

- implement the required Game Boy PPU subset in-house;
- integrate a course/team-provided PPU;
- integrate an allowed open-source core with license/provenance documented.

The PPU needs access to VRAM, OAM, LCD registers, DMA/interrupt behavior, and a
pixel/frame interface. The unused first ports of the VRAM/OAM BRAMs were left as
future connection points but require a careful dual-port ownership and clocking
design.

### Phase 3: replace the test pattern with framebuffer video

The existing framebuffer is 160x144 RGB555 while the HDMI timing is 1280x720.
A natural integer scale is 5x, producing 800x720 pixels centered horizontally
with 240-pixel black borders on each side. Implement and test:

- mapping active 720p coordinates to Game Boy coordinates;
- accounting for the framebuffer's registered one-cycle read latency;
- RGB555-to-HDMI RGB conversion;
- blanking/border behavior;
- clock-domain crossing or true dual-port BRAM inference between PPU and video
  clocks;
- frame coherency/tearing policy (single buffer versus double buffer).

Add a self-checking scaler/compositor testbench before hardware testing.

### Phase 4: turn USB reports into Game Boy controls

The current MicroBlaze firmware sends reports to GPIO used for the hex display.
Define a stable hardware interface for eight Game Boy buttons: Right, Left, Up,
Down, A, B, Select, Start. Then:

1. choose keyboard mappings;
2. change firmware or add a hardware decoder to output an 8-bit button bitmap;
3. synchronize that bitmap into the CPU/system clock domain;
4. implement the Game Boy `P1/JOYP` register at `0xFF00`, including row-select
   semantics and active-low button bits;
5. implement/request the joypad interrupt behavior if required.

Keep UART status during bring-up; it is the easiest way to distinguish USB
enumeration problems from joypad-register problems.

### Phase 5: implement the real cartridge-ROM path

The present ROM is only a small BRAM test program. Decide how a ROM enters the
system (pre-initialized BRAM for a small test ROM, DDR3, UART/USB loading, or
another course-approved method). For DDR3:

- define request, address, data, ready/valid, and error behavior;
- bridge clock domains safely;
- hold returned data stable through CPU resume;
- ensure each CPU read creates exactly one external request;
- handle back-to-back and cancelled/reset transactions;
- add a behavioral memory/latency model and randomized-delay tests.

Then implement the required cartridge/MBC behavior for the selected ROM. Do
not assume all games fit the simple `0x0000-0x7FFF` flat mapping.

### Phase 6: complete Game Boy I/O needed by the selected ROM

At minimum, audit and implement what the chosen demo ROM actually uses:

- interrupt flag/enable and CPU interrupt wiring;
- divider/timer registers;
- LCD/PPU registers and VBlank/STAT interrupts;
- OAM DMA;
- joypad register;
- boot-ROM/cartridge entry assumptions;
- serial/sound behavior if the ROM depends on it (or safe stubs if allowed).

Use a small diagnostic/homebrew ROM before a commercial game. Add assertions
or a bus trace so instruction address, reads/writes, interrupt events, and PPU
state can be correlated when execution stalls.

### Phase 7: system verification and hardware sign-off

Build verification upward:

1. preserve all current unit tests;
2. add tests for the scaler and joypad register;
3. add PPU/memory arbitration tests;
4. add a system simulation that boots a tiny diagnostic ROM;
5. synthesize the final top and review CDC, DRC, unconstrained paths, timing,
   and utilization;
6. eliminate or explicitly justify the existing clock/BMM/configuration
   warnings;
7. perform board tests in stages: HDMI, USB, CPU bus trace, framebuffer, then
   full ROM;
8. save a known-good final bitstream, ROM/firmware hashes, exact commit ID, and
   programming instructions.

## 9. Known risks and traps

- **Checkpoint naming can mislead.** `gb_usb_top` means HDMI+USB, not a complete
  Game Boy.
- **The base combined bitstream lacks running USB firmware.** Program the
  `_with_usb.bit` file.
- **Vivado generated products are not portable source.** Regenerate them from
  `.xci`/`.bd`; use the ZIP only as backup/reference.
- **Opening/saving the project can create a huge `.xpr` diff.** Review semantic
  changes; do not commit path/run-order churn blindly.
- **Current CPU success uses a synthetic test ROM.** It is an integration smoke
  test, not broad CPU validation.
- **The memory wrapper is incomplete.** Several Game Boy address regions and
  peripheral semantics are absent.
- **The latency path is simulated.** No real DDR3 bridge is connected yet.
- **The framebuffer is disconnected from HDMI.** The live video still comes
  from `test_pattern.sv`.
- **No PPU exists in the repo.** This must be resolved early.
- **USB/Vitis regeneration can be time-consuming.** Preserve the tracked
  known-good ELF until a replacement is verified on hardware.
- **Tool-version drift is risky.** Start with Vivado/Vitis 2022.2; upgrade only
  deliberately and commit IP upgrades separately.

## 10. Suggested prompt for the first new Codex chat

Paste the following after cloning and opening the repository:

```text
Read PROJECT_HANDOFF.md completely, then inspect git status, the last five
commits, project_1.xpr, the CPU regression runner, and the USB combined-build
script. Do not assume generated Vivado directories are source. First help me
verify the fresh-PC baseline: CPU regression, combined HDMI+USB build, and the
expected firmware-inserted bitstream. After that, continue from the ordered
next steps in the handoff, preserving the existing checkpoint targets.
```

## 11. Short continuity checklist

- [ ] Final handoff commit exists on `origin/main`.
- [ ] Fresh checkout is clean.
- [ ] Vivado 2022.2 and Spartan-7 device support are installed.
- [ ] `mb_usb.elf` SHA-256 matches the recorded value.
- [ ] CPU regression prints the 88-cycle PASS message.
- [ ] Fresh combined build creates `gb_usb_top_with_usb.bit`.
- [ ] Hardware shows 720p color bars and live keyboard keycodes.
- [ ] Final top-level architecture is agreed before modifying checkpoint tops.
- [ ] PPU strategy is selected.
- [ ] Framebuffer/scaler is connected to HDMI.
- [ ] HID input is mapped to the JOYP register.
- [ ] Real ROM storage/latency/MBC path is implemented.
- [ ] Required timers, interrupts, DMA, and LCD behavior are implemented.
- [ ] Final timing/DRC/CDC and board validation are complete.

