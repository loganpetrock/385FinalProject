# Next playable-game checkpoint

## Current state

The complete USB keyboard, HDMI, CPU/PPU, and DDR3 target now contains the
203-byte Target Chase ROM installed from the PC. Automated verification passes:

- the CPU initializes red-player and green-target tiles plus the 18-row map;
- WASD/arrow input moves the player one tile per press;
- reaching the target relocates it;
- the PPU renders the expected red and green pixels;
- all 203 ROM bytes load into DDR3 and read back through the cached CPU path;
- the routed design meets timing with setup WNS `+0.655 ns`, hold slack
  `+0.053 ns`, and zero DRC errors; and
- the USB-firmware-inserted bitstream programs successfully.

## Hardware acceptance

Board acceptance passed on 2026-12-05. After reprogramming the combined target,
the user confirmed that the HDMI display and Target Chase image/game were
working on the connected monitor.

## PC ROM workflow

`cpu_test/install_ddr_rom.ps1` embeds a flat binary of 1 to 32768 bytes into
the tracked Test_ROM COE and synthesizable DDR preload source. Rebuild and
reprogram after installing a different ROM. This is intentionally a build-time
workflow, not a live serial transfer.

## Next work: Game Boy Color ROM compatibility

Use PC-installed ROM images and keep SD-card work out of this branch. Cartridge
header inspection and explicit compatibility reporting are now available. Next,
select a small legal CGB test or homebrew ROM and implement its missing
dependencies in measured steps: correct CPU timing and interrupts, cartridge
banking, CGB memory/register banking, LCD timing/registers, palettes, sprites,
and DMA. Arbitrary commercial Game Boy Color ROMs are not yet expected to run.

Inspect a candidate image before trying to install it:

```powershell
powershell -ExecutionPolicy Bypass `
  -File cpu_test\inspect_gb_rom.ps1 `
  -RomPath C:\path\to\candidate.gbc
```

The report identifies the CGB flag, mapper, declared ROM/RAM sizes, logo and
header-checksum validity, current loader capacity, and unimplemented hardware
dependencies. Use legal homebrew/test ROMs or a cartridge dump you are allowed
to use.

Two licensed targets are checked into `roms/legal_targets`:

1. `libbet.gb` is the first playable goal. It is a valid 32 KiB ROM-only game
   with no cartridge RAM and supports both DMG and CGB hardware.
2. `cgb-acid2.gbc` is the later CGB PPU correctness test. It is also a valid
   32 KiB ROM-only image, so failures will describe CPU/PPU/I/O compatibility
   rather than missing mapper hardware.

## User-supplied commercial targets

Locally supplied ROMs are extracted into the git-ignored
`roms/user_supplied` directory and must never be committed. Header inspection
confirmed valid images for Oracle of Ages (1 MiB, MBC5), Super Mario Bros.
Deluxe (1 MiB, MBC5), and Pokemon Gold (2 MiB, MBC3 with RTC). Zelda and Mario
share the nearer MBC5 path, so implement that before Pokemon's MBC3/RTC path.

`gb_uart_rom_source.sv` and `cpu_test/send_uart_rom.ps1` define the digital-only
PC loading protocol: `GBRM`, a 32-bit little-endian byte count, then up to 8 MiB
of ROM data at 1,000,000 baud. Its focused regression verifies framing,
backpressure, byte ordering, and final-byte signaling. It still needs to be
wired into the combined DDR3 target before board upload can begin.

`gb_mbc5_mapper.sv` now implements the full 9-bit ROM-bank register, four-bit
RAM-bank register, RAM enable control, fixed/switchable ROM windows, and
external-RAM address qualification. It is enabled on the DDR3 CPU path and its
standalone and Memory_Wrapper integration regressions pass. Cartridge RAM still
needs a backing store before Zelda or Mario can save progress.
